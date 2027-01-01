<h1 align="center">Buildyard</h1>

<p align="center">Self-hosted CI/CD. Every step in a sandbox, every pipeline in view.</p>

<p align="center"><img alt="Alpha version" src="docs/images/alpha.svg" width="140" height="28"></p>

<p align="center"><a href="https://gothammm.github.io/buildyard/">Website</a> · <a href="#install">Install</a> · <a href="#use">Use</a> · <a href="https://gothammm.github.io/buildyard/docs/">Docs</a> · <a href="docs/ARCHITECTURE.md">Architecture</a> · <a href="LICENSE">MIT license</a></p>

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/images/build-dark.png">
  <img alt="A build in Buildyard: six steps joined by pipes, all passed, with the log of one step below" src="docs/images/build-light.png">
</picture>

Buildyard is one program, written in [Blood](https://github.com/anomalyco/blood). It runs a pipeline on your machine with one command, or serves your team with login, webhooks and runners on your machines.

The commands and the pipeline file can still change between versions.

## Features

- **Parallel steps with clear order.** Set `concurrency`, and each step says with `depends_on` what it waits for. The build page draws it.
- **A sandbox for every step.** Steps run in Docker containers with limits on memory, processors, disk space and time. With [gVisor](https://gvisor.dev) installed, they use it by themselves.
- **Deployments with approval.** An environment has its own secrets and says which branches can deploy. A person sees the commands and the commit before they approve.
- **Roles.** Viewers look, members build, maintainers approve and deploy, admins manage people and tokens.
- **Secrets stay secret.** Encrypted, never shown again, hidden in logs, and only for the steps that name them.
- **Made for AI agents.** Over MCP, an agent finds the failure, reads the log and starts the build again. It can never approve a deployment.
- **Login with Google and GitHub**, or with passwords. You say which addresses get in.
- **Results on GitHub.** Commits and pull requests show whether their build passed.
- **API.** Builds, failures and logs as JSON, with tokens that expire.
- **Audit trail.** Who started, approved, deployed or changed what, and when. Entries cannot be edited, and download as CSV.
- **Caches that stay.** `cache: [npm]` keeps a folder between builds, one for each step. Other branches never write to the cache of the default branch.
- **Live logs, any length.** The page follows the log as it is written and draws only the lines in view.
- **Exact failures.** The command, its line in the pipeline file, the cause such as out of memory or a timeout, and the log line that looks like the error.
- **Same pipeline everywhere.** `buildyard run` uses the same file, scheduler and sandboxes on your machine as the server does.
- **Runners anywhere.** They connect to the server, so they need no open port. A lost runner fails its step instead of blocking the build.
- **Webhooks** for GitHub, Gitea and Forgejo, with signatures checked.
- **No time lost between steps.** Runners hear of new work at once. In builds of Bloodrush, each step was ready in 0.1 to 0.3 seconds, sandbox included.
- **Small to run.** One program and a SQLite file.
- **Light and dark, desktop and phone.**

Next: metrics and alerts, reports and OpenTelemetry.

## Install

For Linux on x86-64 and arm64, and macOS on Apple silicon. Steps run in Docker.

```sh
curl -fsSL https://gothammm.github.io/buildyard/install.sh | sh
```

It checks the download and puts `buildyard` into `~/.local/bin`. Run it again to update. The files are also under [Releases](https://github.com/gothammm/buildyard/releases).

```sh
buildyard local                        # the pages, a server and two runners on your machine
```

## Use

Describe the pipeline in your repository. [Pipeline file](https://gothammm.github.io/buildyard/docs/pipeline/) documents every property.

```yaml
# .buildyard/pipeline.yml
concurrency: 2
image: node:24
steps:
  - key: test
    run: [npm ci, npm test]
    cache: [npm]
    depends_on: []
  - key: build
    run: [npm ci, npm run build]
    cache: [npm]
    outputs: [dist]
    depends_on: []
  - key: size
    run: du -sh dist
    depends_on: [test, build]
```

```
buildyard validate
buildyard run            # everything
buildyard run size       # one step and what it waits for
buildyard help
```

The server:

```
buildyard local                        # a server and two runners on this computer
buildyard serve --url https://ci.example.com --data /var/lib/buildyard
buildyard user add ada                 # the first person is an admin; prints a password
BUILDYARD_TOKEN=yard_... buildyard runner --server https://ci.example.com --block-lan
```

Tokens are made on the page Runners. Put a proxy with TLS in front of `serve`: it listens on 127.0.0.1:8190. [Run a server](https://gothammm.github.io/buildyard/docs/server/) has the whole setup with systemd, TLS, backups and updates, and [Fly.io](https://gothammm.github.io/buildyard/docs/fly/) the one for a small cloud machine.

Every option can also be a variable of the environment or in a `.env` file, and `buildyard settings` shows what applies. [Configuration](https://gothammm.github.io/buildyard/docs/configuration/) has all of them, with login through Google and GitHub.

Connect an agent with a token from your account page:

```
claude mcp add --transport http buildyard https://ci.example.com/mcp --header "Authorization: Bearer yard_api_..."
```

`--block-lan` keeps steps away from your local network, the metadata address of a cloud machine and the machine itself. It adds rules to the firewall of the machine for this, so you have to ask for it.

Back up the server while it runs, and move it to another machine:

```
buildyard backup /backups/buildyard.tar.gz --data /var/lib/buildyard
buildyard restore /backups/buildyard.tar.gz --data /var/lib/buildyard --key /safe/key
```

The file `key` in the data folder opens the secrets and is never in a backup. Keep a copy of it in another place.

`/healthz` answers `ok`, or 503 with the reason when the database or the disk does not work. Point your monitoring at it.

Without `concurrency`, steps run one after the other. From 2 on, every step must say what it waits for.

## Work on it

You need [Blood](https://github.com/anomalyco/blood) 0.0.28.

```
blood test
./build.sh                             # the pages and dist/buildyard
docker build -t blood:0.0.28 scripts/image && dist/buildyard run
```
