#!/bin/sh
# Copyright (c) 2026 Marc-Antoine Schellings
#
# This Source Code Form is subject to the terms of the Mozilla Public
# License, v. 2.0. If a copy of the MPL was not distributed with this
# file, You can obtain one at https://mozilla.org/MPL/2.0/.
#
# Init for Portainer with its own Docker engine.
# Stays as PID 1 for the whole life of the container:
#   start  : clean stale runtime files, start dockerd, wait for its API,
#            then start the command given as arguments (Portainer);
#   stop   : on SIGTERM or SIGINT, stop the command first, then dockerd,
#            so that the inner containers are shut down gracefully;
#   crash  : if the command exits by itself, dockerd is stopped too and
#            the container exits with the command's status.

DOCKER_WAIT="${DOCKER_WAIT:-60}"
STOP_WAIT="${STOP_WAIT:-60}"

log() {
    echo "[init] $*"
}

running() {
    pgrep -x "$1" >/dev/null 2>&1
}

engine_up() {
    docker info >/dev/null 2>&1
}

# Wait until "$1" (a PID) is gone, at most "$2" seconds. Returns 1 on timeout.
wait_gone() {
    n=0
    while kill -0 "$1" 2>/dev/null; do
        [ "$n" -ge "$2" ] && return 1
        n=$((n + 1))
        sleep 1
    done
    return 0
}

clean_stale() {
    running dockerd || rm -f /var/run/docker.pid /var/run/docker.sock
    running containerd || rm -f /var/run/docker/containerd/containerd.pid
}

start_engine() {
    if running dockerd; then
        log "engine: dockerd is already running, reusing it"
    else
        log "engine: launching dockerd"
        dockerd &
    fi
    ENGINE_PID="$(pgrep -x dockerd | head -n 1)"

    n=0
    while ! engine_up; do
        if [ "$n" -ge "$DOCKER_WAIT" ]; then
            log "engine: no answer after ${DOCKER_WAIT}s, giving up"
            exit 1
        fi
        n=$((n + 1))
        sleep 1
    done
    log "engine: up after ${n}s, version $(docker version --format '{{.Server.Version}}' 2>/dev/null)"
}

stop_engine() {
    [ -n "$ENGINE_PID" ] || return 0
    log "engine: asking dockerd to shut down"
    kill -TERM "$ENGINE_PID" 2>/dev/null
    if ! wait_gone "$ENGINE_PID" "$STOP_WAIT"; then
        log "engine: still alive after ${STOP_WAIT}s, forcing it"
        kill -KILL "$ENGINE_PID" 2>/dev/null
    fi
    log "engine: stopped"
}

shutdown() {
    log "stop: signal received"
    if [ -n "$APP_PID" ]; then
        kill -TERM "$APP_PID" 2>/dev/null
        wait "$APP_PID" 2>/dev/null
        log "stop: $APP_NAME ended"
    fi
    stop_engine
    exit 0
}

APP_NAME="$1"
APP_PID=""
ENGINE_PID=""
trap shutdown TERM INT

clean_stale
start_engine

log "app: launching $*"
"$@" &
APP_PID=$!

# "wait" returns early when a trapped signal arrives; shutdown() then exits.
wait "$APP_PID"
STATUS=$?
log "app: exited on its own with status $STATUS"
stop_engine
exit "$STATUS"
