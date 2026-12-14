# Portainer CE with Docker for RouterOS

Portainer Community Edition bundled with its own Docker engine, for MikroTik RouterOS containers.

Inspired by `mikrotik/portainer-with-docker`, which has not been rebuilt since January 2026. This image adds:

- a weekly rebuild that picks up Alpine and Docker security fixes;
- Dependabot pull requests for Portainer patch releases (2.45.x);
- a clean shutdown: on stop, Portainer exits first, then dockerd stops the inner containers gracefully;
- a CI smoke test that starts the image, runs an inner container and checks the shutdown;
- the Portainer, Alpine and Docker versions in each build summary.

## Image

```
ghcr.io/maschellings/mikrotik-portainer-docker:latest
ghcr.io/maschellings/mikrotik-portainer-docker:2.45.5
ghcr.io/maschellings/mikrotik-portainer-docker:2.45.5-YYYYMMDD
```

Platforms: `linux/arm64`, `linux/amd64`.

## Storage

Mount two folders from the router disk:

| Path in the container | Content |
|---|---|
| `/data` | Portainer database, keys and certificates |
| `/var/lib/docker` | Inner Docker images, containers and volumes |

With `/var/lib/docker` mounted, the inner containers and their volumes survive an image update.

## Settings

| Variable | Default | Meaning |
|---|---|---|
| `DOCKER_WAIT` | `60` | Seconds to wait for dockerd at start |
| `STOP_WAIT` | `60` | Seconds to wait for dockerd at stop before killing it |

The inner Docker uses `fuse-overlayfs` and rotates container logs (3 files of 10 MB).

## runc without libpathrs

RouterOS runs containers on an old kernel (Linux 5.6 on RouterOS 7.25). Since runc 1.5, the official and Alpine runc binaries use libpathrs, which calls `faccessat2` (Linux 5.8). On 5.6 it gets `ENOSYS`, retries without end and crashes with a stack overflow, so no inner container can start. crun, the other common runtime, fails too on RouterOS because the `io` cgroup controller is not available.

The image therefore builds runc from the official source without the `libpathrs` build tag, so runc uses its pure Go implementation, which works on 5.6.

- The build takes the latest release of the `RUNC_BRANCH` line (`1.6` today), release candidates excluded, so patch releases arrive with the weekly rebuild.
- The exact version, commit, source and Go version are written to `/usr/share/runc-build-source` in the image and shown in the build summary.
- Moving to a new line (1.7 and later) is a manual change of `RUNC_BRANCH` in a pull request. Test it on the router first: CI runs on a recent kernel and cannot catch a regression specific to 5.6.

## Updating Portainer

- Patch releases: merge the Dependabot pull request, the image is rebuilt and pushed. Dependabot also follows the `golang` image used to build runc.
- New LTS line: change the `FROM` tag in the `Dockerfile` after reading the release notes. Portainer migrates its database forward but cannot go back, so keep a copy of `/data` first.

GitHub disables scheduled workflows after 60 days without activity in the repository. It sends an email beforehand; re-enable the workflow from the Actions tab.

## License

Copyright (c) 2026 Marc-Antoine Schellings.

The files of this repository are licensed under the Mozilla Public License 2.0, see [LICENSE](LICENSE). Modified versions of these files that are distributed, including inside a published image, must be made available under the same license with this notice kept.

The published image also contains Portainer CE (zlib license), the Docker engine (Apache 2.0) and Alpine Linux packages, which remain under their own licenses.
