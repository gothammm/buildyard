# Run a server on Fly.io

The server fits on the smallest machine of [Fly.io](https://fly.io), with its database on a volume. Steps never run there: runners connect to the server from machines of yours, and need no open port.

- [What you need](#what-you-need)
- [Create it](#create-it)
- [Settings and secrets](#settings-and-secrets)
- [Start it](#start-it)
- [Connect a runner](#connect-a-runner)
- [Backups](#backups)
- [Update](#update)
- [What it costs](#what-it-costs)

## What you need

- [`flyctl`](https://fly.io/docs/flyctl/install/), logged in
- A machine with Docker and Git for the runner
- For login with Google or GitHub, an OAuth client there. [Login](CONFIGURATION.md#login) has the callback address to enter

## Create it

Get the two files of the folder [`deploy`](https://github.com/gothammm/buildyard/tree/main/deploy):

```sh
git clone --depth 1 https://github.com/gothammm/buildyard.git
cd buildyard/deploy
```

In `fly.toml`, change `app`, `primary_region` and `BUILDYARD_URL`. The name of the app must be free on all of Fly.io. Then:

```sh
fly apps create my-buildyard
fly volumes create data --size 1 --region fra --app my-buildyard
```

The database is on this one volume, so there is only ever one machine.

## Settings and secrets

What is not secret goes into `[env]` of `fly.toml`. Secrets go to Fly.io:

```sh
openssl rand -hex 32 > buildyard.key        # keep this file in a safe place
fly secrets set --stage BUILDYARD_KEY="$(cat buildyard.key)"
```

The key opens every secret that you store in Buildyard. No backup has it, and Fly.io does not show it again.

For login with GitHub, and the same way with Google:

```sh
fly secrets set --stage BUILDYARD_GITHUB_CLIENT_ID=... BUILDYARD_GITHUB_CLIENT_SECRET=...
fly secrets set --stage BUILDYARD_ADMINS=ada@example.com
```

[Configuration](CONFIGURATION.md) has every setting.

## Start it

```sh
fly deploy --ha=false
```

`--ha=false` makes one machine instead of two. Open the address and log in. Without Google or GitHub, make the first admin:

```sh
fly ssh console -C "buildyard user add ada"
```

## Connect a runner

Make a token on the page **Runners**. On the machine with Docker:

```sh
BUILDYARD_TOKEN=yard_... buildyard runner --server https://my-buildyard.fly.dev --block-lan
```

[Run a server](SERVER.md#add-another-machine) has the line that makes a Linux machine a runner that starts by itself.

## Backups

Fly.io takes a snapshot of the volume every day and keeps it for five days. Also keep a backup somewhere else:

```sh
fly ssh console -C "buildyard backup /tmp/backup.tar.gz"
fly ssh sftp get /tmp/backup.tar.gz
fly ssh console -C "rm /tmp/backup.tar.gz"
```

[Backups](SERVER.md#backups) has how to restore one.

## Update

Make a backup. Set `VERSION` in `fly.toml` to the new version, and run `fly deploy --ha=false` again. The server is away for a few seconds. Runners wait and go on.

## What it costs

See the [prices of Fly.io](https://fly.io/docs/about/pricing/) for the machine, the volume and traffic.

- The machine stops while nobody is connected, and a push starts it again. A connected runner keeps it on, so count with a whole month.
- `BUILDYARD_TRAFFIC_MB` limits what the server sends in a day. Then pages wait until midnight UTC, and builds go on.
- Use the shared IPv4 address. One of your own costs extra.
