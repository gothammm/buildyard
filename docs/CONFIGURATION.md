# Configuration

Every option of the server and the runners is also a variable of the environment, and can be in a `.env` file. Secrets can only be there, and never on the command line.

- [Where settings come from](#where-settings-come-from)
- [On your machine or for a team](#on-your-machine-or-for-a-team)
- [An example](#an-example)
- [Server](#server)
- [Login](#login)
- [Results on GitHub](#results-on-github)
- [Runner](#runner)

## Where settings come from

The first of these wins:

1. An option on the command line, such as `--port 80`
2. The environment, such as `BUILDYARD_PORT=80`
3. A `.env` file

Buildyard reads `.env` in the folder where it starts. To read another file, use `--env-file FILE` or `BUILDYARD_ENV_FILE`. `BUILDYARD_ENV_FILE=none` reads no file.

`buildyard settings` prints every setting, its value and where it comes from. Of a secret it only says that it is set.

- A name in the file that starts with `BUILDYARD_` and does not exist stops the program, so a typing mistake cannot hide. Other names are ignored.
- `buildyard local` only reads a file that you name. You often start it in the folder of a project, and the `.env` there belongs to the project.
- `run`, `validate` and `cache clear` read no settings at all.
- No setting and no secret of the server reaches a runner or a step.

Keep the file private with `chmod 600 .env`, and out of Git.

## On your machine or for a team

| | `buildyard local` | `buildyard serve` |
|---|---|---|
| For | You alone | A team, on a server |
| Runners | Two, on this machine | None, unless you set `BUILDYARD_RUNNERS`. They connect from other machines |
| Repositories | Addresses and folders of this machine | Only addresses |
| First login | User `admin`, with a password that it prints | `BUILDYARD_ADMINS`, or `buildyard user add` |
| Address | `http://localhost:8190` | Your `https://` address in `BUILDYARD_URL` |
| Settings file | Only one that you name | `.env` in the folder where it starts |

## An example

A server for the people of one company:

```sh
BUILDYARD_URL=https://ci.example.com
BUILDYARD_DATA=/var/lib/buildyard
BUILDYARD_KEY=                       # 64 hex digits, from: openssl rand -hex 32

BUILDYARD_GOOGLE_CLIENT_ID=
BUILDYARD_GOOGLE_CLIENT_SECRET=
BUILDYARD_ADMINS=ada@example.com
BUILDYARD_ALLOWED_EMAILS=@example.com
BUILDYARD_PASSWORD_LOGIN=false
```

## Server

| Variable | What it is |
|---|---|
| `BUILDYARD_URL` | The address that people open, such as `https://ci.example.com` |
| `BUILDYARD_DATA` | The folder of the database, logs and outputs |
| `BUILDYARD_KEY` | 64 hex digits that encrypt the secrets in the database. Without it, the first start writes a key to the file `key` in the data folder |
| `BUILDYARD_PORT` | The port, `8190` if you leave it out |
| `BUILDYARD_LISTEN` | The IPv4 address to listen on, `127.0.0.1` if you leave it out |
| `BUILDYARD_TRAFFIC_MB` | How many megabytes the server sends in a day at most. Then pages wait until midnight UTC, and builds go on. Without it there is no limit |
| `BUILDYARD_RUNNERS` | How many runners to start with the server |
| `BUILDYARD_ALLOW_HOST` | `true` allows steps with `sandbox: host` on those runners |
| `BUILDYARD_BLOCK_LAN` | `true` keeps steps away from private addresses |

Keep a copy of the key in another place. Without it, nobody can open the secrets, and no backup has it.

## Login

People log in with a name and a password, with Google, or with GitHub. A provider is on as soon as its two variables are set.

| Variable | What it is |
|---|---|
| `BUILDYARD_GOOGLE_CLIENT_ID`, `BUILDYARD_GOOGLE_CLIENT_SECRET` | An [OAuth client of Google](https://console.cloud.google.com/auth/clients) for a web application |
| `BUILDYARD_GITHUB_CLIENT_ID`, `BUILDYARD_GITHUB_CLIENT_SECRET` | An [OAuth app of GitHub](https://github.com/settings/developers) |
| `BUILDYARD_ADMINS` | Addresses whose new account is one of an admin, with commas or spaces between them |
| `BUILDYARD_ALLOWED_EMAILS` | Addresses that get an account, such as `ada@example.com`, or `@example.com` for a whole domain |
| `BUILDYARD_NEW_ROLE` | The [role](TEAM.md#roles) of these new accounts, `viewer` if you leave it out |
| `BUILDYARD_PASSWORD_LOGIN` | `false` turns off names and passwords |

The callback address to enter at the provider:

```text
https://ci.example.com/login/google/back
https://ci.example.com/login/github/back
```

- Only people on one of the two lists get in, and only with an address that the provider has confirmed. With both lists empty, the server does not start.
- The lists and the role count for new accounts. Change a role or remove somebody on the page **People**. Somebody who was removed stays out, also if the address is still on a list.
- Accounts are never joined by their address. Who began with Google goes on with Google.
- Buildyard keeps the address and the id of the person. It does not keep an access to their Google or GitHub account.

## Results on GitHub

| Variable | What it is |
|---|---|
| `BUILDYARD_GITHUB_TOKEN` | A [fine-grained token](https://github.com/settings/personal-access-tokens) for your repositories, with the permission **Commit statuses: read and write** and no other |

Every commit and pull request then shows whether its build runs, waits, passed or failed, with a link to it. Use the name `buildyard/` with the pipeline behind it, such as `buildyard/shop`, to require a passed build before a merge.

## Runner

| Variable | What it is |
|---|---|
| `BUILDYARD_SERVER` | The address of the server |
| `BUILDYARD_TOKEN` | A token from the page Runners |
| `BUILDYARD_RUNNER_NAME` | The name of this runner, the name of the computer if you leave it out |
| `BUILDYARD_RUNNER_HOME` | The folder for code and repositories |
| `BUILDYARD_ALLOW_HOST` | `true` allows steps with `sandbox: host` on this machine |
| `BUILDYARD_BLOCK_LAN` | `true` keeps steps away from private addresses |

`BUILDYARD_HOME` is the folder for everything of Buildyard on this machine, if nothing else is set.
