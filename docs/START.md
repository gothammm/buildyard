# Get started

Install Buildyard, describe your build in one file, and run it in sandboxes on your machine. A server with pages and runners is one more command.

You need Docker, on Linux or on a Mac with Apple silicon.

## Install

```sh
curl -fsSL https://gothammm.github.io/buildyard/install.sh | sh
```

The installer checks the download and puts `buildyard` into `~/.local/bin`. Run it again to update.

## Run your first build

1. In your Git repository, create the file `.buildyard/pipeline.yml`:

```yaml
image: node:24
steps:
  - key: test
    run: [npm ci, npm test]
    cache: [npm]
```

2. Check the file, then run it:

```sh
buildyard validate
buildyard run
```

Each step runs in a container of its own, with a copy of your code that includes uncommitted changes. If a step fails, Buildyard prints the command, its line in the file, the cause, and what to do next.

Steps run one after the other. To run them side by side, set [`concurrency`](PIPELINE.md#concurrency).

## Open the pages

```sh
buildyard local
```

This starts a server and two runners on your machine. It prints the address, <http://localhost:8190>, and on the first start the password of the user `admin`. Select **Add pipeline**, enter the full path of your repository, and start a build. A server builds commits, so commit the pipeline file first.

## Add gVisor

With [gVisor](https://gvisor.dev/docs/user_guide/install/) as a Docker runtime, every step gets a kernel of its own. Buildyard uses it by itself when it is installed. Steps that must not run without it say [`isolation: gvisor`](PIPELINE.md#isolation).

## Next steps

- [Pipeline file](PIPELINE.md): every property, with examples
- [Work with a server](TEAM.md): webhooks, deployments, approvals and people
- [Run a server](SERVER.md): set up a Linux machine with TLS and backups
- [AI agents](AI.md): let an agent write pipelines and read failures
