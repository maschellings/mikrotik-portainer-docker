# syntax=docker/dockerfile:1
# Copyright (c) 2026 Marc-Antoine Schellings
#
# This Source Code Form is subject to the terms of the Mozilla Public
# License, v. 2.0. If a copy of the MPL was not distributed with this
# file, You can obtain one at https://mozilla.org/MPL/2.0/.
#
# Portainer CE with its own Docker engine, for RouterOS containers.
FROM portainer/portainer-ce:2.45.5-alpine

# Security fixes for the Alpine base, then the Docker engine.
RUN apk upgrade --no-cache \
 && apk add --no-cache docker fuse-overlayfs

COPY --chmod=0755 entrypoint.sh /usr/local/bin/entrypoint.sh
COPY daemon.json /etc/docker/daemon.json

ENTRYPOINT ["/usr/local/bin/entrypoint.sh"]
CMD ["/portainer"]

HEALTHCHECK --interval=30s --timeout=5s --retries=3 \
  CMD wget -q --spider http://127.0.0.1:9000/api/system/status || exit 1
