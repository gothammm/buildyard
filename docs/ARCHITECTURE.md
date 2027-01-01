# Architecture

Status: design agreed by three reviews (control plane, execution, security). Built: milestones 1 and 2, and environments with approvals of milestone 3, see Milestones. Target: Blood 0.0.28, Bloodline 0.22, SQLite, MIT.

Buildyard is a self-hosted CI/CD tool. A server schedules builds, runners execute each step in a sandbox, and AI agents can fix failed and slow builds through MCP. People approve what must not happen without them.

**Terms.** A *runner* is a machine that runs steps. An *agent* is an AI coding agent. A *build* is one run of a pipeline for one commit; a *job* is one step of a build.

## Program

One executable. All clients use the same HTTP JSON API.

| Command | Function |
|---|---|
| `buildyard run [STEP...]` | Runs the pipeline of this folder in sandboxes. No server, login or database. Includes uncommitted changes; `--clean` uses a fresh clone of HEAD. Exit status: 0 passed, 1 failed, 2 invalid pipeline, 130 interrupted |
| `buildyard local` | Server and two runners on 127.0.0.1. Repositories can also be folders of this computer. Without users it makes `admin` and prints the password |
| `buildyard serve` | Server alone. `--listen --port --url --data`, and `--runners N` to start runners with it |
| `buildyard runner` | Connects to a server and runs its jobs, one at a time. `--server --name --home --allow-host`, the token in `BUILDYARD_TOKEN`. The queue belongs to the token. Later: `--min-isolation --max-memory --max-cpus --images` |
| `buildyard user add NAME` | Adds a person or changes their password. Makes one and prints it, or reads it with `--stdin`. `--role` sets the role; without it, the first person is an admin and others are members |
| `buildyard start [--branch]` | Starts a build on a server from a pushed branch |
| `buildyard backup FILE` | Writes the database and the logs of ended builds to one file, also while the server runs. Never the key |
| `buildyard restore FILE --key KEYFILE` | Makes the folder of a server from a backup. Replaces nothing that is there |
| `buildyard setup`, `buildyard update` | Make a Linux machine a server or a runner, and keep it up to date |
| `validate`, `login`, `logout`, `builds`, `build`, `logs`, `cancel`, `rebuild`, `problems`, `stats`, `mcp` | Clients and administration; `--json` on those that print data |

## Deployment

| Where | What runs |
|---|---|
| Own machine | `local` |
| Own Linux server, one install command | `buildyard setup --domain`: Caddy for TLS, `buildyard` on 127.0.0.1:8190, `buildyard-runner` as another user, a timer for the daily backup. It shows its plan before it changes anything, and does only what is missing. `--server` instead of `--domain` makes only a runner |
| Fly.io | `serve` only, 256 MB and a 1 GB volume. Runners are elsewhere |

With server and runner on one machine, the runner needs gVisor, host steps are off, and the server has the higher CPU weight. Production should have a separate runner. `buildyard update` makes a backup first and rolls back if the new version does not become healthy. Backups: 7 days, without the key.

## Pipeline file

`.buildyard/pipeline.yml`, at most 64 KiB and 100 steps. Aliases, tags, unknown keys and cycles are errors.

```yaml
concurrency: 4                 # 1 (default) runs steps in file order
image: ghcr.io/acme/blood:0.0.28
env:
  CI: "true"
steps:
  - key: lint
    run: blood lint
    depends_on: []
    soft_fail: true
  - key: test
    run:
      - blood pkg fetch
      - blood test
    depends_on: []
    cache: [blood]
    timeout: 15                # minutes, default 60
  - key: build
    run: blood build server.main --release
    depends_on: [test]
    memory: 4g
    disk: 40g
    outputs: [dist]
  - key: deploy
    run: fly deploy
    depends_on: [lint, build]
    environment: production
    secrets: [FLY_API_TOKEN]
```

Other step keys: `label`, `branches`, `queue`, `cpus`, `network: none|full`, `sandbox: host`, `isolation`, `approval: required`, and `system`: `linux` (default, native architecture), `linux/amd64`, `linux/arm64`, or `macos/arm64` with `sandbox: host`.

`timeout` counts from the start of the commands, and the runner enforces it. Clone has 5 minutes and image pull 10. The server ends a job only 20 minutes after `timeout`, counted from the claim.

### Order

- `concurrency: 1`: steps run in file order, each after the one before. `depends_on` is an error.
- `concurrency: 2` to `20`: the limit of jobs of one build that run at the same time. **Every step must state `depends_on`**, `[]` for none, so that whoever configures it, person or agent, has decided.

Messages name the line and the correction:

```
23: step "deploy" has no depends_on. concurrency is 4, so every step must say what it waits for.
    Write depends_on: [build], or depends_on: [] to start at once
23: step "deploy" depends on "biuld", which does not exist. Steps: build, test
23: step "deploy" has depends_on, but concurrency is off, so steps run in file order.
    Set concurrency: 2 or more, or remove depends_on
```

A dependency is met if it passed, failed with `soft_fail`, or was skipped by its `branches`.

`outputs` go to direct dependents: 50 MiB for each job, 200 MiB in total, deleted one day after the build. Steps share nothing else.

## Environments

Created on the server, never by the file. An environment has variables, secrets, a URL, allowed branches (default: the default branch), an approval rule, and optionally a queue and a minimum isolation.

- One job at a time in each environment. When a build starts to deploy, jobs of builds with a lower number that have not started are skipped (`superseded`), so old code never replaces new code. To roll back, `rebuild`, which gets a new number.
- If the environment does not allow the branch, the job is skipped (`branch`). The rule is checked again at the claim, and the runner verifies that the commit is in the branch. `environment_denied` means that the environment does not exist, its rule changed after the job was created, or the commit is not in the branch.
- A queue named by an environment takes only jobs of environments that name it; otherwise `environment_denied`. `sandbox: host` is refused on such a queue, because whoever can push controls a runner that allows host steps.
- An environment cannot be deleted while a job that uses it is not final (409).
- Each deployment is recorded: build, commit, person who approved, result, duration.
- `buildyard run` skips steps with an environment unless `--environment NAME=FILE` gives its variables.

## Approvals

An environment requires approval when it is created; a person can turn that off. A step can add `approval: required` in the file. The file can only add an approval, never remove one.

1. When its dependencies are met, the job becomes `blocked`. It holds no runner, no concurrency slot and no environment.
2. The page shows what is deployed now, the commit, the commands and the environment. **Only a browser session can approve or reject.** Every Bearer token is refused, so the CLI, MCP and agents cannot.
3. The approval covers the commit and the whole resolved step: commands, image, variables, secret names, network and dependencies, stored as a hash and compared at the claim. The hash also covers the rules of the environment and its variables and secrets, so a changed secret needs a new approval. The page shows all of them, secrets by name. `start_build` and `rebuild` accept no variables. A rebuild needs a new approval.
4. Without a decision it ends after 7 days with `approval_expired`. Rejected: `rejected`, with an optional note. Both are `canceled`, not failures.

Limit: this separates tokens from people. An agent that controls a person's signed-in browser acts as that person.

## Agents and problems

Agents fix code in their own checkout and push to a branch. Buildyard never edits code and is not built for one agent product: it offers MCP tools, the API and signed events.

A **problem** is opened by the server:

| Kind | Opened | Resolved |
|---|---|---|
| `failed` | A step fails; one problem for each pipeline, branch and step | The step passes on that branch |
| `slow` | Median of the last 5 passed runs on the default branch is over 1.5 times the median of the 30 days before, and at least 30 s more. This baseline is stored when the problem opens | The median of the last 5 is back under the limit |

| State | Meaning |
|---|---|
| `open` | Any agent or person can claim it |
| `claimed` | One claimant for 60 min, and as long as a build of the problem is open |
| `fix_ready` | The server saw the step pass on the branch of the fix, for `slow` within the limit. If the definition of the step changed, page and event say so, because `run: "true"` also passes. Waits for the merge; after 7 days `needs_human`. Steps with an environment never get this state |
| `needs_human` | 3 attempts failed, or only a person can correct it: `secret_missing`, `environment_denied`, `sandbox_denied`, `no_runner`, `runner_error` |
| `resolved` | See above |

The flow: `problem.opened` event or `list_problems`, `claim_problem {problem, branch}`, `get_failure` and `read_log`, fix and push to that branch, `start_build`, then the server sets `fix_ready`, or the agent gives up with `release_problem` and a note. Every build on that branch belongs to the problem and opens no other. `start_build` returns an existing build of the same commit if it is not final or has passed.

What an agent can do alone: read, claim, start, rebuild and cancel builds, and deploy to an environment without approval. What it cannot do: approve, or change environments, secrets, approval rules, pipelines or tokens. Each token starts at most 10 builds an hour. An attempt is one commit whose build failed. A person can reset the count and reopen a problem. Without a build on its branch for 14 days, a problem is resolved.

Events (`problem.opened`, `approval.requested`, `build.finished`) go over SSE and to outgoing webhooks that an administrator sets. Webhooks use HTTPS, follow no redirects, and refuse private addresses unless the configuration of the server allows them. The HMAC-SHA256 signature covers event id, time and body; receivers should refuse events older than 5 minutes. They hold ids and links, no log text. A thread of its own sends them, never a request handler.

## Server

- One process with `bl.server.serve_later_on`. One handler runs at a time, so handlers are short and make no outgoing calls.
- Housekeeping runs with a request, at most every 5 s: expired leases, logs and outputs, builds after 90 days, runners that were away for a day. Runners ask often enough for that, and no second thread writes to the database. The newest build of each pipeline and what is deployed now stay.
- All changes of a request from a runner are one transaction.
- The SQLite of Blood uses no partial indexes, and an `UPDATE` with a subquery reads the whole table. So statements that run often are simple and have an index. Measure a new one with a large database.
- `advance(jobs, depends, cancel) -> changes` and `claimable(queued, running, limit, busy_environments)` are pure functions. The server and `buildyard run` use the same ones.
- `bl.jobs` is not used for CI jobs: it runs handlers in its own process and retries after a crash.
- The server never clones. The first job of a build is a `plan` job: the runner clones and posts the file, the server parses it. It receives no secrets.

## Job states

| From | Event | To |
|---|---|---|
| waiting | dependencies met, approval required | blocked |
| waiting | dependencies met | queued |
| waiting | a dependency failed without `soft_fail`, was canceled, or was skipped for another reason than `branches` | skipped (`dependency`) |
| waiting | `branches` or the environment does not allow the branch | skipped (`branch`) |
| blocked | a person approves | queued |
| blocked | rejected, or 7 days | canceled (`rejected`, `approval_expired`) |
| waiting, blocked, queued | a build with a higher number has started to deploy to the environment; checked then, when dependencies are met, and at the claim | skipped (`superseded`) |
| waiting, blocked, queued | build canceled | canceled (`cancel`) |
| queued | claim | running |
| queued | 24 h without a runner | failed (`no_runner`) |
| running | exit 0 and outputs stored | passed |
| running | any cause under Failures | failed |
| running | cancel asked, then finish or lease over | canceled (`cancel`) |

**Build.** While jobs are open: `canceling` if cancel was asked, `blocked` if only blocked and waiting jobs remain, `queued` before the first claim, otherwise `running`. At the end: `canceled` if cancel was asked; `failed` if a job failed without `soft_fail`; `canceled` if an approval was rejected or expired; otherwise `passed`.

Final states never change. A job is claimed at most once and never runs again by itself, because a deploy may not be safe to repeat. `rebuild` makes a new build.

## Runner protocol

Bearer token with scope `runner:<queue>`. Job routes also need `x-lease`.

1. The runner claims right after each job. An empty answer has the number `x-rung`, and the runner then asks `GET /api/runner/wait?rung=N`. The server holds this request and answers when a queue of the runner gets work, after 10 s at the latest, and at once if the number is old. The answer never has a job, so a runner that is gone holds none; the runner claims again. With an older server, which sends no number, it claims every second.
2. `POST /api/runner/claim {claim, name, queue, isolation, systems, host}`: 204, or a job. A job goes only to a runner that lists its system, and a host step only to one that allows it. `claim` is 32 random bytes made by the runner and stored as SHA-256. Repeating it returns the same job.
3. `PUT .../jobs/{id}/log?at=N&lines=&raw=` with gzip chunks of whole lines. `at` counts stored, compressed bytes. A retry sends the same bytes: an offset already stored is a 200, a gap a 409. `POST .../beat` after a second without another request, so that a canceled step ends soon. Both renew the lease of 60 s, unless that was less than 3 s ago, and answer `{cancel}`.
4. `POST .../plan {commit, message, author, file}`, only for `plan`. Without a commit in the build, the runner resolves the head of the branch; the server stores it once and all later jobs use it. Outputs are one tar.gz for each job, at most 50 MiB, and go up and down in parts of at most 512 KiB, by offset.
5. `POST .../finish` with the result, the cause in words from `yard.core`, the times, the failed command, and the number of the log line that looks like an error.

6. `POST /api/runner/bye {name}` when the runner was stopped: it is offline at once.

Requests share connections, which stay open for 20 s without use.

**Deleted token.** Every request with it is a 401 from then on, and its runners leave the page. Its jobs end at once as `runner_lost`, with the token as the reason. A job with an environment ends when its lease does, after 60 s at most: the runner may need a moment to stop, and nothing else may deploy there before. A runner counts as offline 30 s after its last request.

**Stop.** At SIGTERM or SIGINT, the runner takes no new job. It ends the step (TERM, 10 s, KILL), reports the job as failed because the runner was stopped, says goodbye and exits. A second signal kills the step at once. Only the mirrors stay in its folder. A runner that was killed leaves its job folder with the lease in it: the next start in the same folder removes the containers of that job, reports `runner_lost` and removes the folder. Without a next start, the lease runs out after 60 s. A lock keeps a second runner out of the same folder.

Each write is guarded by the lease and by `state = 'running'`. A 409 tells the runner to end the step.

**Lost connection.** The runner starts to stop the step 40 s after it *sent* the last request that was answered: TERM, 10 s, KILL. It ends at about 55 s, before the lease does. At server start all running leases are extended by 60 s.

## Sandbox

The OCI image is the contract. Docker runs it, with gVisor where it is installed. Each step gets a new sandbox, which is removed afterwards.

| Level | Runtime | Boundary |
|---|---|---|
| `gvisor` | Docker with `runsc`; needs no KVM | A kernel in user space |
| `container` | Docker with `runc` | The kernel of the machine is shared |
| `none` | `sandbox: host` | None |

The runner uses gVisor if Docker knows the runtime `runsc`. A pipeline or environment can set a minimum, and the file can only raise it. There is no fallback to a weaker level: the step fails with `sandbox_denied`. `none` is for macOS builds and the like, only if the runner allows it.

On a Mac, Docker runs in a Linux VM (Colima, Lima or Docker Desktop), which is one more boundary. Apple `container` is not used: it would be a second runtime with other options, for Macs only.

Measured on 2027-01-01 with the build of a Blood program, in a VM with 4 CPUs:

| | Without cache | With cache |
|---|---|---|
| `runc` | 25.1 s | 7.6 s |
| gVisor | 29.1 s | 10.9 s |

A sandbox starts and ends in about 0.12 s with both.

**One step**

1. Update a bare mirror, then clone at the commit, on the host. Git credentials never enter the sandbox.
2. Create the container and copy the code to `/work` and the script to `/buildyard` with `docker cp`. Nothing of the host is mounted. Both are anonymous volumes, because what gVisor writes to the layer of a container may not be visible to `docker cp`.
3. Run the commands in one shell. The script notes the number of each command before it starts, so a failure names the exact one.
4. Stream the log, then copy the outputs.
5. Report the result, and remove the sandbox with its anonymous volumes while the next step starts. A run ends only after all of them are gone. Cache volumes stay.

**Killed runs.** Each run holds the lock of a file in `~/.cache/buildyard/alive`, and its containers have the name of that file as the label `buildyard.run`. The system drops the lock when the program ends, also after SIGKILL or a power failure. The next run that starts, of any project, looks for files without a lock and removes the containers, volumes, code and scripts of those runs. A run that goes on, a run that uses another Docker and containers without the label are not touched.

**Permissions**

| | Default | The step can ask for |
|---|---|---|
| User | root inside, `no-new-privileges`, all capabilities dropped except CHOWN, DAC_OVERRIDE, FOWNER, SETUID, SETGID | nothing more |
| Files | own `/work`, nothing of the host | `cache`, `outputs` |
| Network | outgoing | `none` |
| Memory, CPU, processes | 2 GiB, 2, 1024 | up to the ceiling of the runner |
| Secrets | only those it names, in a file of mode 0600, never in `inspect` | |

The owner of the runner sets the ceilings; more than that is `sandbox_denied`. The Docker socket and `--privileged` are never available. Images are built with a remote builder, or as a host step on a queue of its own.

## Cache

A cache is a folder that stays on the runner. It is a Docker volume mounted in place, so nothing is packed, uploaded or downloaded before and after a step.

```yaml
cache: [blood, node_modules, ~/.cache/tool]
```

- **Presets** for what tools fetch and compile: `blood`, `npm`, `pnpm`, `cargo`, `go`, `pip`, `uv`. Anything else is a path.
- **Each step has its own**, so steps that run at the same time never write to the same folder. That matters with gVisor, where file locks do not reach other sandboxes.
- **No key.** The tools check what they find against the lockfile. `buildyard cache clear` starts again from nothing, `--no-cache` runs once without.
- **On a server**, caches are also separate for each branch and system. A new branch starts from a copy of the one of the default branch and can only write its own, so a branch cannot poison `main`. Steps with an environment use none, because every step of the default branch could have put something into it.
- If two builds want the same cache, the second uses a temporary copy of the one of the default branch, or none while that is in use.
- Unused for 7 days, or above 10 GiB in total: deleted, oldest first.

Also kept on the runner: images, a bare mirror of each repository until no job used it for 14 days, and the code of the last commit, which the next steps of the build use again. Steps with an environment get a new checkout. Files get the time of their last commit, because `cargo` and `make` compare times.

## Speed

Order of expected gain, to be measured:

1. Caches (measured: 2.7 to 3.3 times faster) and steps that run at the same time.
2. Bare mirror and images pulled before they are needed.
3. Waiting runners hear of work at once, and one checkout serves all steps of a build (built).
4. Next: skip a step whose inputs did not change. The step names them (`inputs: [src, blood.lock]`), and the result of the same inputs, commands and image is used again.
5. Later: the Docker API over its Unix socket from Blood, instead of starting the `docker` command.

Each job records queue, prepare and run time, so a slow build shows which part is slow. The runner, log pipeline and scheduler are Blood; the commands of a step are as fast as their own tools.

## Failures

The runner sends facts, the server makes the sentence. Every failed job has a code, what happened, and what to do.

| Group | Codes |
|---|---|
| Command | `exit`, `command_not_found`, `signal`, `oom`, `timeout`, `output_missing` |
| Configuration | `config_invalid`, `config_missing`, `secret_missing`, `environment_denied` |
| Preparation | `clone_failed`, `image_pull`, `sandbox_start`, `sandbox_denied` |
| Infrastructure | `no_runner`, `runner_lost`, `server_unreachable`, `runner_error` |

Not failures, but also with a sentence: `dependency`, `branch`, `superseded`, `cancel`, `rejected`, `approval_expired`.

For `exit`, the job stores the command that failed, its line in the pipeline file, and the first line among the last 200 of the log that looks like an error. That line is marked as a guess.

## Logs

- The step writes to a spool file on the runner, so a slow network never slows the step. The runner masks secrets and sends gzip chunks of up to 256 KiB or 500 ms.
- The server appends chunks as they come, with an index of byte offset and first line. One file for each job, so the download is that file.
- SSE only says that there is more. Viewers fetch rows by line with `/jobs/{id}/rows?from=&many=`; the server opens only the chunks that hold them. The page draws visible rows only, so length does not matter.
- Limit for each job: 64 MiB of raw text, the first 60 and the last 4, because errors are at the end. Total: 500 MiB on a 1 GB volume, oldest first. Rows stay 90 days for reports.

## Metrics

Reports come from SQL, with nearest-rank median and 95th percentile: pipeline, step, branch and period; queue, prepare and run time; failure rate and most common cause. Also as `/api/metrics`, `get_metrics` and `buildyard stats`.

**OpenTelemetry**, through Bloodline, only from the server:

- Metrics: `buildyard_build_duration_seconds`, `_job_duration_seconds`, `_job_prepare_seconds`, `_job_queue_seconds`, `_job_failures_total`, `_deployments_total`, `_approval_wait_seconds`, `_problems`, `_jobs`, `_runners_online`, `_log_bytes_total`.
- One trace for each build, one span for each job, written from the rows when the build ends.
- Labels: pipeline, step, queue, environment, result, code; at most 300 pairs, then `_other`. Step names come only from builds of the default branch, others are `_other`. Never branch, commit, author, log text or secrets.
- A collector that is down never holds up a build.

## Schema

This is the plan for all milestones. What exists is in `packages/web/schema.blood`; users, sessions, identities, runner tokens and API tokens are tables of Buildyard. Times are milliseconds.

```sql
CREATE TABLE pipelines (
  id INTEGER PRIMARY KEY, slug TEXT NOT NULL UNIQUE, name TEXT NOT NULL,
  repo_url TEXT NOT NULL, default_branch TEXT NOT NULL, file_path TEXT NOT NULL,
  branches TEXT NOT NULL,                 -- JSON; [] builds every branch
  queue TEXT NOT NULL, min_isolation TEXT NOT NULL, hook_sealed BLOB,
  next_number INTEGER NOT NULL, created_ms INTEGER NOT NULL, archived_ms INTEGER);

-- An approval is part of its job: approval, approved_hash, decided_by, decided_ms, note. Deployments are the jobs of an environment.
CREATE TABLE environments (
  id INTEGER PRIMARY KEY AUTOINCREMENT, pipeline_id INTEGER NOT NULL REFERENCES pipelines (id) ON DELETE CASCADE, name TEXT NOT NULL, url TEXT NOT NULL, branches TEXT NOT NULL, approval INTEGER NOT NULL DEFAULT 1, queue TEXT NOT NULL, isolation TEXT NOT NULL, created_ms INTEGER NOT NULL, UNIQUE (pipeline_id, name));

CREATE TABLE variables (
  id INTEGER PRIMARY KEY, environment_id INTEGER NOT NULL REFERENCES environments (id) ON DELETE CASCADE, name TEXT NOT NULL, sealed TEXT NOT NULL, secret INTEGER NOT NULL, updated_ms INTEGER NOT NULL, updated_by TEXT NOT NULL, UNIQUE (environment_id, name));

CREATE TABLE audit (                      -- triggers refuse UPDATE and DELETE
  id INTEGER PRIMARY KEY, at_ms INTEGER NOT NULL, who TEXT NOT NULL, via TEXT NOT NULL,  -- page webhook command runner server
  kind TEXT NOT NULL, action TEXT NOT NULL,              -- deploy, deploy.passed
  event_id TEXT NOT NULL UNIQUE, pipeline TEXT NOT NULL, -- evt_ and 24 hex digits
  target_kind TEXT NOT NULL, target TEXT NOT NULL,       -- build, shop #3
  facts TEXT NOT NULL,                                   -- JSON: [{"name": "Branches", "value": "main", "was": "main release/*"}]
  what TEXT NOT NULL);                                   -- a sentence, only in entries of before 0.4.0

CREATE TABLE problems (
  id INTEGER PRIMARY KEY, pipeline_id INTEGER NOT NULL REFERENCES pipelines(id) ON DELETE CASCADE,
  kind TEXT NOT NULL,                     -- failed slow
  branch TEXT NOT NULL, step_key TEXT NOT NULL, code TEXT,
  state TEXT NOT NULL,                    -- open claimed fix_ready needs_human resolved
  attempts INTEGER NOT NULL DEFAULT 0, claimed_by TEXT, claim_until_ms INTEGER,
  fix_branch TEXT, note TEXT, before_ms INTEGER, now_ms INTEGER,
  opened_ms INTEGER NOT NULL, resolved_ms INTEGER);
CREATE UNIQUE INDEX problems_open ON problems (pipeline_id, branch, step_key, kind)
  WHERE state <> 'resolved';

CREATE TABLE builds (
  id INTEGER PRIMARY KEY, pipeline_id INTEGER NOT NULL REFERENCES pipelines(id),
  number INTEGER NOT NULL, state TEXT NOT NULL,  -- queued running blocked canceling passed failed canceled
  source TEXT NOT NULL,                          -- webhook api rebuild
  commit_sha TEXT, branch TEXT NOT NULL, message TEXT, author TEXT,  -- NULL until planned
  env TEXT NOT NULL, definition TEXT, concurrency INTEGER NOT NULL DEFAULT 1,
  problem_id INTEGER REFERENCES problems(id) ON DELETE SET NULL,
  created_by TEXT REFERENCES bl_auth_users(id) ON DELETE SET NULL, token_id TEXT,
  rebuilt_from INTEGER REFERENCES builds(id) ON DELETE SET NULL, trace_id TEXT,
  cancel_ms INTEGER, created_ms INTEGER NOT NULL, started_ms INTEGER, finished_ms INTEGER,
  UNIQUE (pipeline_id, number));
CREATE INDEX builds_state ON builds (state, id);
CREATE INDEX builds_stats ON builds (pipeline_id, branch, finished_ms);

CREATE TABLE runners (
  id INTEGER PRIMARY KEY, name TEXT NOT NULL, queue TEXT NOT NULL, isolation TEXT NOT NULL,
  systems TEXT NOT NULL, host INTEGER NOT NULL,
  version TEXT NOT NULL, os TEXT NOT NULL, arch TEXT NOT NULL, last_seen_ms INTEGER NOT NULL,
  UNIQUE (queue, name));

CREATE TABLE jobs (
  id INTEGER PRIMARY KEY, build_id INTEGER NOT NULL REFERENCES builds(id) ON DELETE CASCADE,
  pipeline_id INTEGER NOT NULL REFERENCES pipelines(id),
  environment_id INTEGER REFERENCES environments(id) ON DELETE SET NULL,
  kind TEXT NOT NULL,                            -- plan command
  step_key TEXT NOT NULL, label TEXT NOT NULL, spec TEXT NOT NULL, spec_hash TEXT NOT NULL,
  queue TEXT NOT NULL, system TEXT NOT NULL, min_isolation TEXT NOT NULL,
  soft_fail INTEGER NOT NULL, timeout_s INTEGER NOT NULL,
  state TEXT NOT NULL, reason TEXT, detail TEXT, exit_code INTEGER, signal INTEGER,
  fail_line INTEGER, fail_offset INTEGER, fail_text TEXT, fail_kind TEXT,
  runner_id INTEGER REFERENCES runners(id) ON DELETE SET NULL,
  lease_hash TEXT UNIQUE, lease_until_ms INTEGER, span_id TEXT,
  log_bytes INTEGER NOT NULL DEFAULT 0, log_raw_bytes INTEGER NOT NULL DEFAULT 0, log_lines INTEGER NOT NULL DEFAULT 0,
  log_left_out INTEGER NOT NULL DEFAULT 0,
  queued_ms INTEGER, started_ms INTEGER, prepare_ms INTEGER, run_ms INTEGER, finished_ms INTEGER,
  UNIQUE (build_id, step_key));
CREATE INDEX jobs_claim ON jobs (state, queue, id);
CREATE INDEX jobs_lease ON jobs (state, lease_until_ms);
CREATE INDEX jobs_environment ON jobs (environment_id, state);
CREATE INDEX jobs_stats ON jobs (pipeline_id, step_key, finished_ms);

CREATE TABLE job_depends (
  job_id INTEGER NOT NULL REFERENCES jobs(id) ON DELETE CASCADE,
  depends_id INTEGER NOT NULL REFERENCES jobs(id) ON DELETE CASCADE,
  PRIMARY KEY (job_id, depends_id));

CREATE TABLE outputs (
  job_id INTEGER NOT NULL REFERENCES jobs(id) ON DELETE CASCADE,
  path TEXT NOT NULL, bytes INTEGER NOT NULL, sha256 TEXT NOT NULL, expires_ms INTEGER,
  PRIMARY KEY (job_id, path));

CREATE TABLE hooks (                             -- outgoing events
  id INTEGER PRIMARY KEY, url TEXT NOT NULL, events TEXT NOT NULL, secret_sealed BLOB NOT NULL,
  failed_ms INTEGER, created_ms INTEGER NOT NULL);

CREATE TABLE deliveries (                        -- incoming webhooks, replay guard, 30 days
  id TEXT PRIMARY KEY, pipeline_id INTEGER NOT NULL REFERENCES pipelines(id) ON DELETE CASCADE,
  build_id INTEGER REFERENCES builds(id) ON DELETE SET NULL, received_ms INTEGER NOT NULL);
```

## Security

- **Outputs:** the runner copies them out of the sandbox only after it has checked that no part of the path is a symbolic link, because Docker would follow it to any file of the machine. Outputs of steps from other machines are unpacked into a folder each, not over the code.
- **Commits and branches:** server and runner both check them (40 hex digits, a valid branch name), so that Git cannot take one for an option.
- **Steps on the host** do not get the token of the runner. They have no sandbox, so only allow them for repositories you trust.
- **Log of a step:** over 1 GiB of output ends it.
- **Disk space:** each step has a limit, `disk`, 20 GiB unless the file says otherwise, for its code, caches and everything it writes. The runner asks Docker every 10 seconds or less often, so a fast step can go over it for a moment.
- **Private addresses:** with `--block-lan`, steps run in the Docker network `buildyard`, and rules in the firewall of the machine refuse private, shared and metadata addresses and the machine itself. Only the DNS servers of Docker stay reachable, on port 53. If the rules cannot be made, no step runs. Use it for every runner on a server. Without it, steps reach whatever the machine reaches.
- **Key of the server:** secrets that it must read again are encrypted with AES-256-GCM. The key is `BUILDYARD_KEY`, or the file `key` in the data folder, which the first start makes. Keep it apart from backups of the database: without it, the secrets do not open.
- **Backups:** `app/backup.blood`. The archive has the database, as one moment shows it, and links to the logs of ended builds, so nothing waits for it. Only its owner can read the file. `restore` checks the checksum, takes nothing but the files that a backup has, and refuses another key or a newer database. It cancels what was going on then, so that no deployment runs a second time because of an old approval, and ends all sessions.
- **Deleting a pipeline** takes its builds, logs, environments and secrets, and is refused while a build is going on. The audit trail stays. Its address can be used again; caches also depend on the repository, so another project never gets those of the old one.
- **Health:** `/healthz` needs no login. It reads the database, writes a file, and knows if the last housekeeping, which runs every 5 seconds, could change the database. It says `ok`, or 503 with one sentence.
- **Wrong passwords:** five in 15 minutes for each browser that has logged in before, known by a signed cookie, and five for each name from all others, which share a limit of 30. Strangers can therefore keep new browsers out for a while, but nobody who has logged in before.
- **Passwords:** `packages/web/accounts.blood`. Argon2id, 19 MiB, t=2, p=1, one at a time. Login is limited, see Wrong passwords. The first user is made with `buildyard user add`, never on an open page.
- **Authorization:** four roles, each with the rights of those before it: `viewer` sees pipelines, builds, logs and runners; `member` starts, cancels and rebuilds; `maintainer` approves, adds and changes pipelines and manages environments and secrets; `admin` deletes pipelines, manages people and runner tokens and sees the audit trail. `least` in `packages/web/app.blood` names the role for every route and has no default, so a new route does not compile without one. A change counts from the next request on. One admin always stays. Users of before version 0.5 are admins. Token scopes: `read`, `build`, `runner:<queue>`; there is no administrator token. Changes to users, tokens, pipelines, environments, secrets and outgoing webhooks require a browser session and a CSRF token, or `buildyard user add` on the server machine. `bl.auth.require_scope` accepts a browser session for any scope, so `/mcp` and runner routes require a Bearer token first. Approval and administration routes do the opposite and refuse every Bearer token.
- **The runner believes only Git:** before it runs a step, it compares the pipeline file from the server with the one in the commit (`definition_changed`), and for an environment it fetches again and checks that the commit is in the branch (`environment_denied`). A changed database cannot bring commands to a runner. Files from steps before are not covered: a build step of the same commit decides what a deployment step finds in `outputs`.
- **Audit trail:** the page Audit lists who did what and when: logins, also refused ones, people, runner tokens, pipelines, builds started, rebuilt and canceled, approvals, deployments, and changes to environments with the old and the new value. Values of variables and secrets, passwords and tokens are never in it, nor what was typed as an unknown name.
  - An entry is an event: id, time, action, actor, target and details. `ACTIONS` in `packages/web/audit.blood` has every action with its name. Texts for people are made from these when a page shows them, and are not stored.
  - The entry is written in the transaction of the change: if it cannot be written, the change is not made.
  - Triggers in SQLite refuse to change or delete entries. Only refused logins go, after 90 days, because strangers can cause them. Whoever controls the machine of the server can still replace the database, so keep a copy elsewhere if you must prove something: the page gives all entries as CSV.
  - Not in it: what people only look at, webhooks with a wrong signature, and logins refused because there were too many.
- **Secrets:** AES-256-GCM with a new nonce for each write; purpose, pipeline, environment and name as additional data; `BUILDYARD_KEY` outside the database. Values are write-only and sent only with the claim of a step that names them.
- **Masking:** exact values, also across chunks. This prevents accidents, not intent.
- **Webhooks:** HMAC-SHA256 over the raw body before parsing, delivery ids once. Forks are never built.
- **Trust:** whoever can push a branch can run any command in a sandbox. So a pipeline has no secrets of its own: they belong to an environment, which only its allowed branches reach. Protect those branches on the Git host, because an agent with push access to `main` changes what an approval is asked for.
- **Untrusted text:** logs, error lines, step and branch names, commit messages and problem notes. MCP returns them as plain text and marked as such, and no tool can approve, show secrets or make tokens. The page and the CLI render colours only and drop all other escape codes; `--raw` turns this off in the CLI.

- **Settings:** `app/settings.blood` is the one list of them. An option goes before the environment, and that before the `.env` file. Child processes get none of them.
- **Login with a provider:** OAuth with state and PKCE through `bl.auth`. Only addresses on the lists of the server, and only those that the provider confirmed. Accounts are never joined by address, and a removed person stays out.
- **Outgoing calls:** the server answers one request at a time, so it never waits for another server itself. `buildyard courier`, a process that it starts, does the calls to Google and GitHub and brings the answers back. It has a secret that changes with every start, and ends when the server is gone.
- **API tokens:** stored as a hash, with an end of 30, 90 or 365 days. A token never has more rights than its person has now, and starts at most 10 builds an hour.

## Lists

Long lists (builds, deployments, the audit trail) come in parts, through one function: `part_of` in `packages/web/paging.blood`. It is keyset pagination: a part starts after the keys of a row, and not after a count of rows. So the last part is as fast as the first, and new rows move nothing. A list names its table, its filters and its sort keys, which must be unique together and have an index.

Programs get the same lists as JSON, with an API token or the session of a browser. The audit trail needs the session of an admin.

| Address | Filters |
|---|---|
| `GET /api/pipelines/{pipeline}/builds` | |
| `GET /api/pipelines/{pipeline}/environments/{environment}/deployments` | |
| `GET /api/audit` | `who`, `group`, `pipeline`, `event` |

Each takes `limit`, 1 to 100 and 50 without, and `cursor`. The answer is `{ "items": [...], "newer": "n120", "older": "o71" }`. Send `older` or `newer` as `cursor` for the part beside it; empty means that this is the end. Do not build cursors yourself, their form can change.

## MCP tools

`POST /mcp`, in `packages/web/agents.blood`. Bearer token only, same functions as the API, and the limits of the token apply.

| Scope | Tools |
|---|---|
| `read` | `list_pipelines`, `list_builds`, `get_build`, `get_failure`, `read_log`, `list_environments`, `list_runners`, `validate_pipeline` |
| `build` | `start_build`, `cancel_build`, `rebuild` |

Later: `get_metrics`, `list_problems`, `claim_problem`, `release_problem`.

`get_build` says when a job waits for a person, with the address of the page.

## Milestones

1. **Built:** `run`, `validate`, `cache clear`: parser, scheduler, sandboxes, caches, outputs, limits, failures, logs.
2. **Built:** `serve`, `runner`, `local`, `user add`: login, webhooks, log streaming, build pages.
3. **Built:** environments, secrets, approvals, deployments, roles, audit trail, backups.
4. **Built:** settings from the environment, login with Google and GitHub, API tokens, MCP, commit statuses, `setup`, `update`. Next: metrics, alerts.
5. Reports, OpenTelemetry, problems, events.

## Not in version 1

Matrix, plugins, schedules, pull requests from forks, OAuth for MCP clients, several server processes, Windows, sandboxes prepared in advance, a step type for images, retry of one job. Buildyard runs deploy steps; it does not host the applications.

## Prove first

Proven by milestone 1: TERM and KILL for steps in a sandbox (also of a shell with children) and on macOS, the YAML package, `blood build` under gVisor, exit status and out of memory.

1. Argon2id time and memory on 256 MB.
2. In Blood's SQLite: partial and expression indexes. A backup has the whole database in memory for a moment, because there is no `VACUUM INTO`.
3. The free allowance of Fly.io covers a machine that never stops, because runners keep a connection open.
