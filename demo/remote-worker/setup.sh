#!/usr/bin/env bash
# Prepare the remote-worker demo: a throwaway swamp repo with a swamp serve on
# this Mac (TLS + token auth), bound only to Apple container's host bridge.
#
# It prints no secret. Tokens go to a local_encryption vault through a pipe,
# and the admin token to a mode-600 file. Everything lives in $SWAMP_DEMO_DIR;
# teardown.sh removes it.
set -euo pipefail

HERE="$(cd "$(dirname "$0")" && pwd)"
TMP="${TMPDIR:-/tmp}"
DEMO_DIR="${SWAMP_DEMO_DIR:-${TMP%/}/swamp-worker-demo}"
ADDR=192.168.64.1 # the host on Apple container's default network
PORT=9090
SERVE="https://$ADDR:$PORT"

die() { echo "setup: $*" >&2; exit 1; }
step() { echo "==> $*"; }
for bin in container swamp openssl python3 curl; do
  command -v "$bin" >/dev/null || die "$bin not found"
done
[ ! -e "$DEMO_DIR" ] || die "$DEMO_DIR exists; run teardown.sh first"

SWAMP_VERSION="$(swamp --version | awk '{print $2}')"
token_of() { python3 -c 'import json,sys; sys.stdout.write(json.load(sys.stdin)["token"])'; }

step "Apple container service"
container system status >/dev/null 2>&1 || container system start

step "Worker image (swamp $SWAMP_VERSION, same as this Mac)"
# Not --quiet: with CLI 1.7.1 it never returns.
container build --progress plain --build-arg "SWAMP_VERSION=$SWAMP_VERSION" \
  -t swamp-worker:demo "$HERE" 2>&1 | tail -1

# The bridge exists while any container runs; the build leaves the builder up.
ifconfig bridge100 2>/dev/null | grep -q "inet $ADDR " ||
  die "$ADDR is not on bridge100; start any container and re-run"

step "Swamp repo in $DEMO_DIR"
mkdir -p "$DEMO_DIR" && cd "$DEMO_DIR"
swamp init >/dev/null
swamp extension pull @sntxrr/apple-container >/dev/null
swamp model create @sntxrr/apple-container mac \
  --global-arg "binary=$(command -v container)" >/dev/null
mkdir -p workflows && cp "$HERE"/workflows/*.yaml workflows/
for wf in worker-up hello-container; do
  swamp workflow validate "$wf" >/dev/null || die "workflow $wf is invalid"
done
swamp vault create local_encryption demo >/dev/null

step "Throwaway CA and serve certificate (7 days)"
umask 077
mkdir -p tls ca
openssl req -x509 -newkey ec -pkeyopt ec_paramgen_curve:P-256 -nodes -days 7 \
  -subj "/CN=swamp worker demo CA" -keyout tls/ca.key -out tls/ca.pem 2>/dev/null
openssl req -newkey ec -pkeyopt ec_paramgen_curve:P-256 -nodes \
  -subj "/CN=$ADDR" -keyout tls/serve.key -out tls/serve.csr 2>/dev/null
openssl x509 -req -in tls/serve.csr -CA tls/ca.pem -CAkey tls/ca.key \
  -CAcreateserial -days 7 -out tls/serve.pem \
  -extfile <(printf 'subjectAltName=IP:%s\nextendedKeyUsage=serverAuth\n' "$ADDR") 2>/dev/null
rm -f tls/serve.csr tls/ca.srl
cp tls/ca.pem ca/ca.pem && chmod 755 ca && chmod 644 ca/ca.pem # only the CA is mounted

step "Tokens (into the demo vault; never printed)"
# Enrolls one machine, for 2h; every worker it enrolls carries the label.
swamp worker token create mac-worker --duration 2h \
  --label runtime=apple-container --json >/dev/null
swamp worker token reveal mac-worker --json | token_of |
  swamp vault put demo WORKER_TOKEN >/dev/null
# Authenticates the worker's WebSocket to a token-mode serve.
swamp access token mint mac-worker-conn --principal worker:mac-worker \
  --duration 1d --json >/dev/null
swamp access token reveal mac-worker-conn --json | token_of |
  swamp vault put demo SERVER_TOKEN >/dev/null
# For the CLI on this Mac.
swamp access token mint demo-admin --principal user:demo --duration 1d --json >/dev/null
swamp access token reveal demo-admin --json | token_of > tls/admin.token

step "swamp serve on $SERVE"
nohup swamp serve --host "$ADDR" --port "$PORT" \
  --cert-file tls/serve.pem --key-file tls/serve.key \
  --auth-mode token --admins user:demo >serve.log 2>&1 &
echo $! >serve.pid
for _ in $(seq 1 60); do
  code="$(curl -s -o /dev/null -w '%{http_code}' --max-time 2 \
    --cacert tls/ca.pem "$SERVE/ready" || true)"
  [ "$code" = 200 ] && break
  kill -0 "$(cat serve.pid)" 2>/dev/null || { tail -5 serve.log >&2; die "serve exited"; }
  sleep 1
done
[ "$code" = 200 ] || die "serve not ready (HTTP $code); see $DEMO_DIR/serve.log"

cat >demo.env <<EOF
export SWAMP_DEMO_DIR="$DEMO_DIR"
export SERVE="$SERVE"
export SWAMP_CA_CERT="$DEMO_DIR/tls/ca.pem"
export SWAMP_SERVER_TOKEN_FILE="$DEMO_DIR/tls/admin.token"
EOF
step "Ready. cd \"$DEMO_DIR\" && source demo.env"
