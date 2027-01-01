# Pipeline file

The file `.buildyard/pipeline.yml` defines the steps of a build, their order and the sandbox of each step. `buildyard run`, `buildyard local` and a Buildyard server read the same file. The path is fixed: a file named `pipeline.yaml` is not read.

This page describes Buildyard 0.6.0.

- [Quick start](#quick-start)
- [All properties](#all-properties)
- [Pipeline properties](#pipeline-properties): [`steps`](#steps), [`concurrency`](#concurrency), [`image`](#image), [`env`](#env), [`isolation`](#isolation)
- [Commands and order](#commands-and-order): [`key`](#key), [`label`](#label), [`run`](#run), [`depends_on`](#depends_on), [`soft_fail`](#soft_fail), [`branches`](#branches)
- [Files between steps and builds](#files-between-steps-and-builds): [`outputs`](#outputs), [`cache`](#cache)
- [Limits](#limits): [`timeout`](#timeout), [`memory`](#memory), [`cpus`](#cpus), [`disk`](#disk), [`network`](#network)
- [Where a step runs](#where-a-step-runs): [`sandbox`](#sandbox), [`queue`](#queue), [`system`](#system)
- [Deployments](#deployments): [`environment`](#environment), [`secrets`](#secrets), [`approval`](#approval)
- [Validation](#validation)
- [Failure codes](#failure-codes)

## Quick start

```yaml
# .buildyard/pipeline.yml
concurrency: 2               # up to two steps at the same time
image: node:24               # for every step that names no image
steps:
  - key: test
    run: [npm ci, npm test]
    cache: [npm]             # kept between builds
    depends_on: []           # starts at once
  - key: build
    run: [npm ci, npm run build]
    cache: [npm]
    outputs: [dist]          # handed to the steps that depend on this one
    depends_on: []
  - key: size
    run: du -sh dist
    depends_on: [test, build]
```

```sh
buildyard validate           # checks the file, runs nothing
buildyard run                # runs the pipeline
buildyard run size           # runs one step and everything it depends on
```

## All properties

At the top of the file:

| Property | Type | Default | Description |
|---|---|---|---|
| [`steps`](#steps) | list of steps | required | The steps, 1 to 100 |
| [`concurrency`](#concurrency) | number, 1 to 20 | `1` | How many steps of a build run at the same time |
| [`image`](#image) | text | none | Container image for steps without their own |
| [`env`](#env) | map | none | Environment variables for every step |
| [`isolation`](#isolation) | `container`, `gvisor` | `container` | Minimum isolation for every step |

In a step:

| Property | Type | Default | Description |
|---|---|---|---|
| [`key`](#key) | text | required | Unique name of the step |
| [`run`](#run) | text or list | required | Shell commands |
| [`label`](#label) | text | the `key` | Name on the build page |
| [`image`](#image) | text | `image` of the file | Container image |
| [`depends_on`](#depends_on) | list of keys | the step before | What the step waits for. Required when `concurrency` is 2 or more |
| [`env`](#env) | map | none | Environment variables |
| [`soft_fail`](#soft_fail) | `true`, `false` | `false` | A failure does not fail the build |
| [`branches`](#branches) | list | every branch | Branches on which the step runs |
| [`outputs`](#outputs) | list of paths | none | Files for the steps that depend on this one |
| [`cache`](#cache) | list of presets and paths | none | Folders kept between builds |
| [`timeout`](#timeout) | minutes, 1 to 1440 | `60` | Time limit of the commands |
| [`memory`](#memory) | size | `2g` | Memory limit |
| [`cpus`](#cpus) | number, 1 to 256 | `2` | CPU limit |
| [`disk`](#disk) | size | `20g` | Disk space limit |
| [`network`](#network) | `full`, `none` | `full` | Network access |
| [`isolation`](#isolation) | `container`, `gvisor` | `isolation` of the file | Minimum isolation |
| [`sandbox`](#sandbox) | `host` | a container | Runs the step without a sandbox |
| [`queue`](#queue) | text | queue of the pipeline | Which runners take the step |
| [`system`](#system) | text | any Linux | Operating system and architecture |
| [`environment`](#environment) | text | none | Environment that a deployment needs |
| [`secrets`](#secrets) | list of names | none | Variables that must be in the environment |
| [`approval`](#approval) | `required` | none | A person must approve the step |

Sizes are a whole number with `m` for MiB or `g` for GiB, in lower case: `512m`, `4g`.

Buildyard has no property for triggers. A server starts a build for each push that its webhook receives, on every branch, and for each build that somebody starts on the page. Pushed tags start none. Use [`branches`](#branches) to limit a step.

## Pipeline properties

### `steps`

The list of steps, in the order in which the build page shows them. A file needs at least one step and can have at most 100.

### `concurrency`

The maximum number of steps of one build that run at the same time, from `1` to `20`. Defaults to `1`.

The value also decides how the order of the steps is defined:

| `concurrency` | Order | `depends_on` |
|---|---|---|
| `1` | File order. Each step waits for the one before | Not allowed |
| `2` to `20` | Defined by `depends_on` | Required in every step, `[]` for none |

```yaml
image: alpine:3.22
concurrency: 3
steps:
  - key: lint
    run: ./lint.sh
    depends_on: []
  - key: test
    run: ./test.sh
    depends_on: []
  - key: package
    run: ./package.sh
    depends_on: [lint, test]
```

On a server, the number of available runners is a second limit: each runner runs one step at a time.

### `image`

The container image of a step. `image` at the top of the file applies to every step without its own. A step that has neither is an error, unless it uses [`sandbox: host`](#sandbox).

```yaml
image: node:24
steps:
  - key: test
    run: npm test
  - key: docs
    image: python:3.13-slim
    run: python build_docs.py
```

- The image must contain `/bin/sh`. Its entrypoint is replaced.
- An image that is already on the machine is not pulled again. With a tag that moves, such as `latest`, machines can therefore use different versions. Use a precise tag or a digest.
- For a private registry, run `docker login` on the machine that runs the steps.

### `env`

Environment variables as a map. Variables in a step are added to those at the top of the file and replace those with the same name.

```yaml
image: node:24
env:
  NODE_ENV: test
  LOG_LEVEL: info
steps:
  - key: test
    run: npm test
    env:
      LOG_LEVEL: debug       # NODE_ENV is still test
```

Names consist of letters, digits and `_`, and do not start with a digit. Values are passed on as text and are not expanded: `$HOME` in a value stays `$HOME`.

Buildyard sets `CI=true` in every step, and `HOME=/root` in a container. It sets no variables with the branch or the commit.

> Do not put credentials into `env`: the file is in your repository, and values of `env` are not masked in logs. Use an [`environment`](#environment).

### `isolation`

The minimum isolation between a step and the machine.

| Value | Requires |
|---|---|
| `container` (default) | Docker |
| `gvisor` | Docker with [gVisor](https://gvisor.dev) as the runtime `runsc` |

A machine with gVisor uses it for every step, also without this property. `isolation: gvisor` makes it a requirement: `buildyard run` fails the step with `sandbox_denied` on a machine without gVisor, and a server gives the step only to runners that have it.

A step can raise the isolation of the file, but not lower it. It cannot be combined with `sandbox: host`.

```yaml
- key: untrusted
  run: ./run-plugins.sh
  isolation: gvisor
```

## Commands and order

### `key`

The unique name of the step. It is required. `depends_on`, the command line and log files refer to it. A key has up to 60 lower case letters, digits, `-` and `_`, and starts with a letter or a digit.

Caches belong to the key. A renamed step starts with empty caches.

### `label`

The name of the step on the pages of the server. Defaults to the `key`. `buildyard run` always prints the `key`.

```yaml
- key: e2e
  label: End-to-end tests
  run: npm run e2e
```

### `run`

The commands, as one text or as a list. It is required.

```yaml
- key: test
  run:
    - npm ci
    - cd packages/api
    - npm test               # runs in packages/api
```

- All commands of a step run in one `/bin/sh`, so `cd` and variables stay in effect for the next command.
- The first command with an exit status other than `0` ends the step (`set -e`). Within a pipe, only the status of the last program counts.
- They start in `/work`, which contains the code, and run as root inside of the container. Standard input is empty and there is no terminal.
- Each entry of the list is one command in the failure report. A list therefore reports more precisely what failed than one text with several lines.

Use a block for shell syntax that spans several lines:

```yaml
- key: check
  run: |
    for file in scripts/*.sh; do
      sh -n "$file"
    done
```

Quote a command that contains a colon followed by a space, because YAML otherwise reads it as a map:

```yaml
- key: greet
  run:
    - 'echo "status: ok"'
```

**What is in `/work`:** a server checks out the commit with the last 50 commits of its history. `buildyard run` copies your files as they are, with uncommitted changes and new files but without ignored ones, and without the folder `.git`. With `--clean` it copies the last commit.

### `depends_on`

The keys of the steps that must end before this one starts. With a [`concurrency`](#concurrency) of 2 or more, every step must have it, and `[]` starts the step at once. With a `concurrency` of `1` it is an error.

| A step in `depends_on` | This step |
|---|---|
| passed | starts when all others allow it |
| failed | is skipped |
| failed, with `soft_fail: true` | starts |
| skipped by `branches` | starts |
| skipped for another reason | is skipped |

A failure only affects the steps behind it. Steps that do not depend on the failed one continue.

Unknown keys, a step that depends on itself, and cycles are errors.

### `soft_fail`

With `soft_fail: true`, a failure of the step does not fail the build, and the steps that depend on it still run. Defaults to `false`.

```yaml
- key: audit
  run: npm audit
  soft_fail: true
```

> In 0.2.0, `buildyard run` failed such steps with `sandbox_start` if the step before them has `outputs`. Later versions run them.

### `branches`

The branches on which the step runs. Without it, the step runs on every branch.

```yaml
- key: publish
  run: ./publish.sh
  branches: [main, release/*]
```

An entry is the exact name of a branch, or a prefix followed by `*`. `release/*` matches `release/1` and `release/1/fix`. A `*` in any other place has no special meaning. Exclusions are not supported.

A step that is skipped for its branch does not hold up the steps that depend on it. `buildyard run` uses the branch that is checked out.

## Files between steps and builds

Each step has its own file system. Files of one step are in another one only through `outputs`, and remain for the next build only through `cache`.

| | `outputs` | `cache` |
|---|---|---|
| Goes to | steps of the same build that depend on this one | the same step in later builds |
| Use it for | results: programs, packages, reports | what can be made again: downloads, compiler output |
| Missing | fails the step | the step runs with an empty folder |

### `outputs`

Files and folders in `/work` that are copied to the steps that depend on this one, to the same path.

```yaml
image: node:24
concurrency: 2
steps:
  - key: build
    run: [npm ci, npm run build]
    outputs: [dist, reports/size.json]
    depends_on: []
  - key: check
    run: ls dist reports/size.json
    depends_on: [build]
```

- Paths are relative to `/work` and must stay inside of it. Patterns such as `dist/*.js` are not supported: name the folder.
- Only direct dependencies hand over their outputs. If `c` depends on `b` and `b` on `a`, `c` gets the outputs of `a` only with `a` in its own `depends_on`. With `concurrency: 1`, a step gets the outputs of the step before it.
- Outputs are copied only after all commands passed. After a soft failure, or when `branches` skipped the step, the steps behind it run without them. A path that does not exist fails the step with `output_missing`.
- On a server, the outputs of a step can have up to 50 MiB, compressed. They are deleted about a day after the build ended and cannot be downloaded from the page.

### `cache`

Folders that stay on the machine between builds. An entry is a preset or a path.

```yaml
- key: test
  run: [npm ci, npm test]
  cache: [npm, ~/.cache/ms-playwright]
```

| Preset | Folders |
|---|---|
| `blood` | `~/.cache/blood`, `/work/.blood` |
| `npm` | `~/.npm` |
| `pnpm` | `~/.local/share/pnpm/store` |
| `cargo` | `/usr/local/cargo/registry`, `/usr/local/cargo/git`, `/work/target` |
| `go` | `/go/pkg/mod`, `~/.cache/go-build` |
| `pip` | `~/.cache/pip` |
| `uv` | `~/.cache/uv` |

A path can start with `~/` for the home folder `/root`, with `/` for a full path, or with neither for a folder in `/work`. Name folders, not files. `/`, `/work` itself and `/buildyard` are not allowed.

- **Each step has its own caches.** Two steps with `cache: [npm]` do not share a folder, so they can run at the same time.
- **Each machine has its own caches.** Runners do not exchange them.
- **Branches are separate on a server.** A build of another branch never writes to the caches of the default branch.
- **There is no cache key.** The folder stays as the last build left it, and the tool decides what is still valid.
- If two builds on a server need the same cache at once, the second runs without it and says so in its log.
- Caches count towards [`disk`](#disk).
- With `sandbox: host`, `cache` has no effect.

`buildyard run --no-cache` runs without the caches and leaves them as they are. `buildyard cache clear` deletes those of `buildyard run` for the project.

## Limits

### `timeout`

The time limit of the commands in whole minutes, from `1` to `1440`. Defaults to `60`. Getting the code and the image does not count.

When it is reached, the commands receive TERM and, 10 seconds later, KILL (20 seconds with `sandbox: host`). The step fails with `timeout`.

### `memory`

The memory limit. Defaults to `2g`. Swap is off, so a step that needs more is ended and fails with `oom`.

### `cpus`

How many CPUs the step can use, as a whole number from `1` to `256`. Defaults to `2`. Docker refuses more than the machine has, and the step then fails with `sandbox_start`.

### `disk`

The disk space for everything that the step writes, with the code and its caches. Defaults to `20g`. Above it, the step fails with `disk_limit`.

Buildyard measures the use at intervals of 10 seconds or more, so a step can exceed the limit for a short time.

### `network`

`full` (default) gives the step outgoing network access, `none` removes it.

```yaml
- key: unit
  run: ./test.sh
  network: none
  memory: 4g
  cpus: 4
  disk: 10g
  timeout: 15
```

To keep steps away from your local network, start `run`, `local`, `serve` or `runner` with `--block-lan`. That is a setting of the machine and not of this file.

Every container also has limits that cannot be changed: 1024 processes, 1 GiB of log output, and a reduced set of Linux capabilities.

> `memory`, `cpus` and `network` have no effect with [`sandbox: host`](#sandbox), and `disk` is an error there. `timeout` applies.

## Where a step runs

### `sandbox`

`sandbox: host` runs the commands directly on the machine, without a container. It is the only value, and an `image` is not needed.

```yaml
- key: sign
  sandbox: host
  run: ./sign-mac-app.sh
```

> Such a step can read and change everything that the user of the runner can. The machine must allow it with `--allow-host`, for `run`, `local`, `serve` or `runner`. Without it, `buildyard run` fails the step with `sandbox_denied`, and on a server the step waits for a runner that allows it.

The commands start in a copy of the code and inherit the environment variables of the machine, except those that start with `BUILDYARD_`. `isolation` and `disk` are errors in such a step; `cache`, `memory`, `cpus`, `network` and `system` have no effect.

### `queue`

The queue whose runners take the step. Defaults to the queue that the pipeline has on the server. A runner belongs to the queue of its token. `buildyard run` ignores it.

```yaml
- key: train
  run: ./train.sh
  queue: gpu
```

If no runner takes the step within 24 hours, it fails with `no_runner`.

### `system`

The system that a runner must have.

| Value | Runs on |
|---|---|
| not set, or `linux` | Linux containers of any architecture |
| `linux/amd64` | x86-64 |
| `linux/arm64` | arm64, such as Docker on a Mac with Apple silicon |

`buildyard run` ignores it and uses the architecture of your machine. The value is not validated: a step with any other value finds no runner and fails with `no_runner` after 24 hours. Steps with `sandbox: host` ignore it, so use a `queue` to select a Mac.

## Deployments

On a server, a person creates the environment on the page of the pipeline: its variables and secrets, the branches that can deploy, and whether a person must approve. The file can only name it.

```yaml
image: alpine:3.22
steps:
  - key: build
    run: ./build.sh
    outputs: [dist]
  - key: deploy
    run: ./deploy.sh dist
    branches: [main]
    environment: production
    secrets: [DEPLOY_TOKEN]
    approval: required
```

```sh
buildyard run --environment production=.env.production --approve deploy
```

### `environment`

The name of the environment that the step deploys to.

**On a server**, the step gets every variable of the environment, and the secrets that it lists in [`secrets`](#secrets). Variables of the environment replace those in `env`. If the environment does not allow the branch, the step is skipped. If it does not exist, the step fails with `environment_denied`. One step at a time runs in an environment, and once a build starts to deploy, older builds cannot. These steps run without [`cache`](#cache), because another step could have left something in it.

**With `buildyard run`**, the step is skipped unless you pass `--environment NAME=FILE`, and then gets every variable in the file.

The file has one `NAME=VALUE` in each line. Empty lines and lines that start with `#` are ignored, and quotes around a value are removed. Keep the file out of Git.

The values are replaced by `[NAME]` in the log. Values shorter than 4 characters are not.

### `secrets`

The names of the variables that the step needs from its environment. If one is missing, the step fails with `secret_missing` before any command runs.

A server sends a step only the secrets in this list. `buildyard run` gives the step all variables of the file. `secrets` without `environment` is an error.

> The log shows `[NAME]` instead of the value. That protects against mistakes, not against intent: a command can encode a secret before it prints it, or send it somewhere. Whoever can push to a branch that the environment allows decides what the commands are, so protect those branches and read the commands before you approve.

### `approval`

`approval: required` makes the step wait for a person. It is the only value. An environment can require the same for all of its steps, and the file cannot turn that off.

On a server, the page of the build shows the commands, the commit, the variables and the names of the secrets. Only a person who is logged in can approve there, never a token. If anything of it changes after the approval, the step fails with `environment_denied`. Without an answer, it is canceled after 7 days.

`buildyard run` skips the step unless you pass `--approve` with its key. A step with an environment as well needs both options.

## Validation

`buildyard validate` checks the file and prints every mistake with its line. `--json` prints one JSON object for each mistake. The exit status is `0` for a valid file and `2` otherwise.

```text
$ buildyard validate
.buildyard/pipeline.yml:6: memory must be such as 512m or 4g
.buildyard/pipeline.yml:8: timeout must be a number from 1 to 1440
```

- The file is UTF-8 and has at most 64 KiB.
- Unknown properties and repeated ones are errors, so a typing mistake is never ignored.
- YAML anchors, aliases and tags are not supported.
- There are no variables, conditions or includes in the file itself. Put logic into a script, and call it in `run`.

## Failure codes

Each failed step has a code. These are the ones that depend on the file:

| Code | Cause | Property |
|---|---|---|
| `config_missing` | The commit has no `.buildyard/pipeline.yml` | |
| `config_invalid` | The file has mistakes | |
| `exit` | A command ended with a status other than `0` | [`run`](#run) |
| `command_not_found` | The image does not contain a program | [`image`](#image) |
| `signal` | A command was ended by a signal | [`run`](#run) |
| `image_pull` | The image does not exist, or the registry refused access | [`image`](#image) |
| `oom` | More memory than allowed | [`memory`](#memory) |
| `disk_limit` | More disk space than allowed | [`disk`](#disk) |
| `timeout` | The commands took too long | [`timeout`](#timeout) |
| `log_too_long` | More than 1 GiB of log output | [`run`](#run) |
| `output_missing` | A path in `outputs` does not exist | [`outputs`](#outputs) |
| `secret_missing` | The environment lacks a secret | [`secrets`](#secrets) |
| `environment_denied` | The environment does not exist or does not allow the step, or something changed after the approval | [`environment`](#environment) |
| `definition_changed` | The pipeline file that the server sent is not the one in the commit | |
| `sandbox_denied` | The machine does not allow what the step asks for | [`isolation`](#isolation), [`sandbox`](#sandbox) |
| `sandbox_start` | Docker is not running, or refused the limits | [`cpus`](#cpus) |
| `no_runner` | No suitable runner within 24 hours | [`queue`](#queue), [`system`](#system) |
