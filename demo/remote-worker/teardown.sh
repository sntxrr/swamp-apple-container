#!/usr/bin/env bash
# Undo setup.sh: stop serve, remove the worker container, delete the demo repo.
# --images also deletes the swamp-worker:demo image.
set -euo pipefail

TMP="${TMPDIR:-/tmp}"
DEMO_DIR="${SWAMP_DEMO_DIR:-${TMP%/}/swamp-worker-demo}"
case "$DEMO_DIR" in */swamp-worker-demo) ;; *) echo "refusing to delete $DEMO_DIR" >&2; exit 1 ;; esac

if [ -f "$DEMO_DIR/serve.pid" ]; then
  pid="$(cat "$DEMO_DIR/serve.pid")"
  if kill "$pid" 2>/dev/null; then
    for _ in $(seq 1 20); do kill -0 "$pid" 2>/dev/null || break; sleep 0.5; done
    echo "stopped serve ($pid)"
  fi
fi
if container inspect swamp-worker >/dev/null 2>&1; then
  container rm --force swamp-worker >/dev/null && echo "removed container swamp-worker"
fi
if [ "${1:-}" = "--images" ]; then
  container image delete swamp-worker:demo >/dev/null 2>&1 && echo "deleted image swamp-worker:demo" || true
fi
rm -rf "$DEMO_DIR" && echo "deleted $DEMO_DIR"
