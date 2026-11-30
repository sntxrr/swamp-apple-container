# @sntxrr/apple-container

Manage Linux containers on a Mac with [Apple's `container`
CLI](https://github.com/apple/container).

## Requirements

- Apple silicon and macOS 26 or later
- Apple's CLI on the machine running swamp: `brew install container`

Written against CLI 1.7.1.

## Usage

```bash
swamp extension pull @sntxrr/apple-container
swamp model create @sntxrr/apple-container mac

swamp model method run mac systemStart
swamp model method run mac ensure \
  --input name=web \
  --input image=docker.io/library/nginx:1.29-alpine \
  --input 'ports:json=["127.0.0.1:8080:80"]'
swamp model method run mac sync
```

Under launchd or cron, set the CLI's full path:

```bash
swamp model create @sntxrr/apple-container mac \
  --global-arg binary=/opt/homebrew/bin/container
```

## Methods

| Method | What it does |
|---|---|
| `status` | Record whether the service runs. Stopped is a result, not an error. |
| `systemStart`, `systemStop` | Start or stop the service. Stop refuses while containers run, unless `force`. |
| `sync` | Record containers, images, volumes, networks and disk usage. |
| `ensure` | Create and start a container, or do nothing if it already matches. |
| `stop`, `remove` | Both idempotent. `remove` needs `force` if running, `allowUnmanaged` if this model did not create it. |
| `exec` | Run an argument list in a container and store the output. |
| `logs`, `stats` | Store recent log lines, or one resource sample. |
| `pull` | Pull an image. Records `unchanged` when its digest and platforms did not change. |
| `ensureVolume`, `removeVolume` | Removing needs `confirm` to repeat the name. |
| `ensureNetwork`, `removeNetwork` | User-defined networks. |
| `pruneContainers` | Delete stopped containers. Dry run unless `apply`. A partial prune is recorded, then fails. |

## How `ensure` decides

A hash of the spec is stored in a label on the container.

- **Same hash:** start it if stopped, otherwise do nothing.
- **Different hash, or a changed secret value:** fail, unless `replace` is
  `drift` or `always`. The replacement is first created as a stopped copy, so a
  bad image, network or option fails while the old container still runs.
  Replacing loses the root filesystem; named volumes survive.
- **No label:** fail. A container made by something else is never changed.

After starting, it waits `settleSeconds` and fails if the container has exited.

Secret values are compared with the running container in memory, and are not
hashed or stored. An existing volume or network is matched by name only. Apple's
CLI has no restart policy; schedule `ensure` instead.

## Example: a swamp serve worker

`ensure` can run a [remote execution
worker](https://swamp-club.com/manual) for `swamp serve` on a Mac. The worker
dials home, so pass its tokens as `secretEnv` from a vault:

```yaml
task:
  type: behavior
  behavior: mac
  methodName: ensure
  inputs:
    name: swamp-worker
    image: swamp-worker:demo # Debian slim + swamp; swamp needs glibc
    init: true # otherwise swamp is PID 1 and never reaps step processes
    env:
      # The Mac as containers see it: the first address of the default
      # network's subnet, as `container network list` prints it.
      SWAMP_ORCHESTRATOR_URL: wss://<host-address>:9090
    secretEnv:
      SWAMP_WORKER_TOKEN: ${{ vault.get(demo, WORKER_TOKEN) }}
      SWAMP_SERVER_TOKEN: ${{ vault.get(demo, SERVER_TOKEN) }}
```

The enrollment token binds to a machine id inside the container, so a
container replaced by `replace: drift` needs a new token. Full demo, with TLS,
token auth and label placement:
[demo/remote-worker](https://github.com/sntxrr/swamp-apple-container/tree/main/demo/remote-worker)
· [video](https://www.youtube.com/watch?v=iwRLGNUK5Vo).

## What is and is not stored

`container list` and `inspect` print each container's environment and
arguments. This model stores neither, nor label values or host mount paths.

`secretEnv` values are sensitive, travel through the CLI's environment instead
of its argv, and are redacted from captured output and errors. The container
itself still holds them: anyone who can run `container inspect` can read them.

`exec` and `logs` store what the container prints, for 7 days, up to 64 KiB;
`truncated` says when more was printed. The CLI's output is read up to 16 MiB
per stream; a listing larger than that fails rather than being cut. A failed `exec`
stores nothing unless `allowFailure` is set; its output is in the error.

On timeout, `exec` sends SIGTERM to the command. Each command also gets a
`SWAMP_EXEC_ID` variable, used to find it again. One that ignores it is killed
if the container has `sh` and `grep`; otherwise the error says it may still run.

## Not included

Image build, push and registry login (see `@swamp/container-image`), `container
machine`, `container cluster`, and deleting images.
