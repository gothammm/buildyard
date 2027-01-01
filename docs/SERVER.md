# Run Buildyard on a server

One Linux machine with systemd, [Docker](https://docs.docker.com/engine/install/), Git and [Caddy](https://caddyserver.com/docs/install), which gets the TLS certificate. Replace `ci.example.com` with your domain, which must point to the machine. For a stronger sandbox, [install gVisor](https://gvisor.dev/docs/user_guide/install/) as a Docker runtime: runners use it when it is there.

## The program and its users

```sh
curl -fsSL https://gothammm.github.io/buildyard/install.sh | sudo env BUILDYARD_BIN=/usr/local/bin sh
sudo useradd --system --home-dir /var/lib/buildyard --shell /usr/sbin/nologin buildyard
sudo useradd --system --home-dir /var/lib/buildyard-runner --shell /usr/sbin/nologin buildyard-runner
```

Server and runner are two users, because who can use Docker can do everything on the machine. The server cannot. For code that you do not trust, put the runner on a machine of its own.

## The server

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

Instead of passwords, people can log in [with Google or GitHub](CONFIGURATION.md#login). Put the settings into `/etc/buildyard/server.env`, which only root can read, and add `EnvironmentFile=/etc/buildyard/server.env` to the service.

## The runner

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

## Backups

Every night at 3:17, kept for 7 days, in `/etc/cron.d/buildyard`. The first line lets cron find the program:

```text
PATH=/usr/local/bin:/usr/bin:/bin
17 3 * * * buildyard cd /var/lib/buildyard && rm -f new.tar.gz && buildyard backup new.tar.gz --data . && mv new.tar.gz backup-$(date +\%u).tar.gz
```

Copy these files to another machine. Copy `/var/lib/buildyard/key` once to a safe place apart from them: it opens the secrets, and no backup has it.

To restore, stop the server, move its old folder away, and run as root:

```sh
sudo install -d -o buildyard -g buildyard -m 700 /var/lib/buildyard
sudo -u buildyard buildyard restore FILE --data /var/lib/buildyard --key KEYFILE
```

The user `buildyard` must be able to read both files.

## Update

Make a backup, run the installer again, and restart both services. Steps that run on the runner fail when it restarts. Steps go on when only the server restarts. An older version does not open the database of a newer one.

## Monitoring

`https://ci.example.com/healthz` answers `ok` with the status 200, or 503 with the reason. `journalctl -u buildyard -u buildyard-runner` shows what both say.
