# Buildyard

A self-hosted CI/CD tool, written in [Blood](https://github.com/anomalyco/blood). Each step runs in a sandbox of its own. One program, MIT license.

Today it runs pipelines on your machine. The server, runners, approvals and tools for AI agents come next: see [the architecture](docs/ARCHITECTURE.md).

## Use

You need Docker. With [gVisor](https://gvisor.dev) installed in it, steps use that by themselves.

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

Without `concurrency`, steps run one after the other. From 2 on, every step must say what it waits for.

## Work on it

```
blood test
blood build buildyard.main -o dist/buildyard
docker build -t blood:0.0.28 scripts/image && dist/buildyard run
```
