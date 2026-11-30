# Demo: a swamp serve worker in an Apple container

A Linux swamp worker, run on a Mac by `@sntxrr/apple-container`, enrolls with a
`swamp serve` on the same Mac and executes a workflow step that serve places on
it by label.

![demo](demo.gif)

## What it shows

1. `swamp serve` runs with TLS and token auth, and has no workers.
2. [`worker-up`](workflows/workflow-worker-up.yaml) calls the extension's
   `ensure` to start the worker container. The enrollment token and the
   server token come from a vault as `secretEnv`, so they never reach argv and
   are never stored.
3. The worker enrolls as `mac-worker`, `linux/aarch64`, with the label
   `runtime=apple-container`. The token binds that label, so a worker holding
   another token cannot claim it.
4. [`hello-container`](workflows/workflow-hello-container.yaml) selects
   `runtime=apple-container`. Serve dispatches its step to the container,
   which prints its hostname, user, kernel and OS.

## Run it

Requires Apple silicon, macOS 26, `brew install container`, swamp, and
`brew install vhs` to record.

```bash
./setup.sh                                   # about a minute on first build
cd "${TMPDIR%/}/swamp-worker-demo" && source demo.env

swamp worker list --server "$SERVE"          # no workers
swamp workflow run worker-up                 # local: starts the container
swamp worker list --server "$SERVE"          # mac-worker, idle
swamp workflow run hello-container --server "$SERVE"

cd - && ./teardown.sh                        # --images also deletes the image
```

To re-record: `vhs demo.tape`. It runs setup and teardown hidden, so no token
or local path is recorded.

## How it is wired

| Piece | Choice | Why |
|---|---|---|
| Image | [`Containerfile`](Containerfile): Debian slim, swamp from its install script, non-root user | swamp needs glibc; the version is pinned to the host's |
| Network | serve binds `192.168.64.1`, the Mac's address on Apple container's default network | reachable from containers, not from the LAN |
| TLS | a throwaway CA and serve certificate, valid 7 days; only the CA is mounted, read-only | serve refuses an off-loopback bind without TLS |
| Auth | `--auth-mode token`; an admin token for the CLI, a `worker:` token for the worker's connection | serve refuses an off-loopback bind without auth |
| Enrollment | `swamp worker token create --duration 2h --label runtime=apple-container` | one machine, short-lived, label bound by the token |
| Init | `init: true` in `ensure` | the worker otherwise runs as PID 1 and never reaps step processes |

## Limits

- **A replaced container is a new machine.** The enrollment token binds to a
  machine id kept in the worker's cache directory, which is inside the
  container. Re-running `worker-up` after a spec change (`replace: drift`)
  makes a container that the single-enrollment token refuses. Run `setup.sh`
  again, or create the token with `--max-enrollments`.
- **The bridge must exist.** `192.168.64.1` exists only while some container
  runs. The image build leaves Apple's builder running, which covers the demo;
  `setup.sh` stops if the address is missing.
- `container build --quiet` never returns with CLI 1.7.1, so `setup.sh` uses
  `--progress plain`.
