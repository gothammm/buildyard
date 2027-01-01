# Run Buildyard on a server

One Linux machine is enough: it has the pages, the database, a runner, HTTPS and a backup every night.

- [Set it up](#set-it-up)
- [Log in and begin](#log-in-and-begin)
- [Add another machine](#add-another-machine)
- [Update](#update)
- [Backups](#backups)
- [Settings and services](#settings-and-services)
- [Set it up by hand](#set-it-up-by-hand)

## Set it up

You need:

- Ubuntu 24.04 or Debian 13, on x86-64 or arm64, with about 4 GB of memory for builds
- A domain, such as `ci.example.com`, that points to the machine
- Ports 80 and 443 open

Then run one line on the machine:

```sh
curl -fsSL https://gothammm.github.io/buildyard/install.sh | sudo sh -s -- setup --domain ci.example.com
```

It shows its plan and asks before it changes the system. It installs [Docker](https://www.docker.com), [gVisor](https://gvisor.dev) and [Caddy](https://caddyserver.com), starts everything, and prints the address and the password of the first person.

It does only what is missing. Run it again after a mistake, or with another domain. If a web server has the ports already, let it pass the domain on to `127.0.0.1:8190` and add `--no-proxy`.

Copy `/var/lib/buildyard/key` to a safe place now. It opens the secrets, and no backup has it.

## Log in and begin

Open the address and log in as `admin`. [Work with a server](TEAM.md) has the next steps: a pipeline, its webhook and people. They can also log in [with Google or GitHub](CONFIGURATION.md#login).

Server and runner are two users of the system. Steps run in gVisor and do not reach your local network. Still, builds run on the machine that has your secrets. For code of people whom you do not trust, use a runner on a machine of its own, and turn off this one: `sudo systemctl disable --now buildyard-runner`.

## Add another machine

On the page **Runners**, make a token. Then, on the other machine:

```sh
curl -fsSL https://gothammm.github.io/buildyard/install.sh | sudo sh -s -- setup --server https://ci.example.com
```

It asks for the token. The machine needs no domain and no open port.

## Update

```sh
sudo buildyard update
```

It gets the newest release, makes a backup and restarts both services. If the new version does not work, the old one runs again with its database. It does not start while steps run on this machine, because they would fail. An older version does not open the database of a newer one.

## Backups

One for each day of the week is in `/var/lib/buildyard/backups`. Copy them to another machine.

To restore, set up the new machine, and put the backup in the place of its empty database:

```sh
sudo systemctl stop buildyard
sudo mv /var/lib/buildyard /var/lib/buildyard.old
sudo install -d -o buildyard -g buildyard -m 700 /var/lib/buildyard
sudo -u buildyard buildyard restore FILE --data /var/lib/buildyard --key KEYFILE
sudo rm /etc/buildyard/runner.env
sudo buildyard setup --domain ci.example.com
```

The user `buildyard` must be able to read both files. The last line starts the server and gives the runner of this machine a new token. Other runners go on with theirs, if they are in the backup.

## Settings and services

| What | Where |
|---|---|
| Settings of the server | `/etc/buildyard/server.env`. [Configuration](CONFIGURATION.md) has every name |
| Token of the runner | `/etc/buildyard/runner.env` |
| Services | `buildyard`, `buildyard-runner` and `buildyard-backup.timer` |
| What they say | `journalctl -u buildyard -u buildyard-runner` |
| Is it well? | `https://ci.example.com/healthz` answers `ok` with the status 200, or 503 with the reason |

Restart the service after a change: `sudo systemctl restart buildyard`.

## Set it up by hand

On a system without `apt`, or to choose everything yourself. You need systemd, [Docker](https://docs.docker.com/engine/install/), Git and [Caddy](https://caddyserver.com/docs/install). For a stronger sandbox, [install gVisor](https://gvisor.dev/docs/user_guide/install/) as a Docker runtime. Replace `ci.example.com` with your domain.

### The program and its users

```sh
curl -fsSL https://gothammm.github.io/buildyard/install.sh | sudo env BUILDYARD_BIN=/usr/local/bin sh
sudo useradd --system --home-dir /var/lib/buildyard --shell /usr/sbin/nologin buildyard
sudo useradd --system --home-dir /var/lib/buildyard-runner --shell /usr/sbin/nologin buildyard-runner
```

Server and runner are two users, because who can use Docker can do everything on the machine. The server cannot. For code that you do not trust, put the runner on a machine of its own.

### The server

`/etc/systemd/system/buildyard.service`:

```ini
[Unit]
Description=Buildyard server
After=network-online.target
Wants=network-online.target

[Service]
User=buildyard
StateDirectory=buildyard
StateDirectoryMode=0700
ExecStart=/usr/local/bin/buildyard serve --url https://ci.example.com --data /var/lib/buildyard
Restart=always
RestartSec=2
NoNewPrivileges=yes
ProtectSystem=strict
ProtectHome=yes
PrivateTmp=yes
PrivateDevices=yes
ProtectKernelTunables=yes
ProtectControlGroups=yes
RestrictSUIDSGID=yes
CapabilityBoundingSet=

[Install]
WantedBy=multi-user.target
```

`/etc/caddy/Caddyfile`:

```text
ci.example.com {
	reverse_proxy 127.0.0.1:8190
}
```

```sh
sudo systemctl daemon-reload
sudo systemctl enable --now buildyard
sudo systemctl reload caddy
sudo -u buildyard buildyard user add ada --data /var/lib/buildyard    # prints the password of the first admin
```

### The runner

Make a token on the page Runners and write it to `/etc/buildyard/runner.env`, which only root can read:

```sh
sudo mkdir -p /etc/buildyard
sudo sh -c 'umask 077; cat > /etc/buildyard/runner.env'               # BUILDYARD_TOKEN=yard_..., then Ctrl+D
```

`/etc/systemd/system/buildyard-runner.service`:

```ini
[Unit]
Description=Buildyard runner
After=network-online.target docker.service
Wants=network-online.target
Requires=docker.service

[Service]
User=buildyard-runner
SupplementaryGroups=docker
StateDirectory=buildyard-runner
StateDirectoryMode=0700
EnvironmentFile=/etc/buildyard/runner.env
ExecStart=/usr/local/bin/buildyard runner --server https://ci.example.com --home /var/lib/buildyard-runner --block-lan
Restart=always
RestartSec=2
TimeoutStopSec=40
NoNewPrivileges=yes
ProtectSystem=strict
ProtectHome=yes
PrivateTmp=yes

[Install]
WantedBy=multi-user.target
```

```sh
sudo systemctl daemon-reload
sudo systemctl enable --now buildyard-runner
```

For a backup every night, run `buildyard backup FILE --data /var/lib/buildyard` as the user `buildyard`.
