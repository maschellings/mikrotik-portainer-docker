# syntax=docker/dockerfile:1
# Copyright (c) 2026 Marc-Antoine Schellings
#
# This Source Code Form is subject to the terms of the Mozilla Public
# License, v. 2.0. If a copy of the MPL was not distributed with this
# file, You can obtain one at https://mozilla.org/MPL/2.0/.
#
# Portainer CE with its own Docker engine, for RouterOS containers.

# ---------------------------------------------------------------------
# runc built from source, without libpathrs.
# RouterOS runs containers on Linux 5.6. libpathrs, used by runc 1.5 and
# later when built with the "libpathrs" tag (the default, also in the
# official and Alpine binaries), calls faccessat2 (Linux 5.8). On 5.6 it
# gets ENOSYS, retries without end and overflows its stack, so runc
# exits with status 2 and no inner container can start. Without that
# tag, runc uses its pure Go implementation, which works on 5.6.
# Tested on a CCR2116 with RouterOS 7.25.3.
#
# The build takes the latest release of the RUNC_BRANCH line (release
# candidates excluded), so patch releases arrive with the weekly
# rebuild. Moving to a new line is a manual change, tested on the
# router first: CI runs on a recent kernel and cannot catch a
# regression specific to 5.6.
# ---------------------------------------------------------------------
FROM golang:1.27-alpine AS runc-build
ARG RUNC_BRANCH=1.6
ARG RUNC_REPO=https://github.com/opencontainers/runc.git
RUN apk add --no-cache git gcc musl-dev libseccomp-dev libseccomp-static
RUN set -eu; \
    version=$(git ls-remote --tags --refs "$RUNC_REPO" "v${RUNC_BRANCH}.*" \
      | sed -n "s|.*refs/tags/v\(${RUNC_BRANCH}\.[0-9][0-9]*\)\$|\1|p" \
      | sort -t. -k1,1n -k2,2n -k3,3n | tail -n 1); \
    test -n "$version"; \
    git clone -q --depth 1 --branch "v${version}" "$RUNC_REPO" /src; \
    cd /src; mkdir -p /out; \
    commit=$(git rev-parse HEAD); \
    CGO_ENABLED=1 go build -trimpath -mod=vendor \
      -tags "seccomp netgo osusergo" \
      -ldflags "-s -w -X main.version=${version} -X main.gitCommit=${commit} -extldflags -static" \
      -o /out/runc .; \
    if /out/runc --version | grep -q libpathrs; then echo "libpathrs is linked" >&2; exit 1; fi; \
    printf 'runc %s\ncommit %s\nsource %s\nbuilt with %s, tags: seccomp netgo osusergo (no libpathrs)\n' \
      "$version" "$commit" "$RUNC_REPO" "$(go version)" > /out/runc-build-source; \
    cat /out/runc-build-source

# ---------------------------------------------------------------------
FROM portainer/portainer-ce:2.45.5-alpine

# Security fixes for the Alpine base, then the Docker engine.
RUN apk upgrade --no-cache \
 && apk add --no-cache docker fuse-overlayfs

# Replace the runc of the Alpine package (built with libpathrs).
ARG RUNC_BRANCH=1.6
COPY --from=runc-build /out/runc /usr/bin/runc
COPY --from=runc-build /out/runc-build-source /usr/share/runc-build-source
RUN runc --version | grep -q "^runc version ${RUNC_BRANCH}\." \
 && ! runc --version | grep -q libpathrs

COPY --chmod=0755 entrypoint.sh /usr/local/bin/entrypoint.sh
COPY daemon.json /etc/docker/daemon.json

ENTRYPOINT ["/usr/local/bin/entrypoint.sh"]
CMD ["/portainer"]

HEALTHCHECK --interval=30s --timeout=5s --retries=3 \
  CMD wget -q --spider http://127.0.0.1:9000/api/system/status || exit 1
