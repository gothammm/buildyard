# Commands

`buildyard` is one program for your machine, the server and the runners. `buildyard help` prints this list.

| Command | What it does |
|---|---|
| [`buildyard run`](#buildyard-run) | Runs the pipeline of this folder |
| [`buildyard validate`](#buildyard-validate) | Checks the pipeline file |
| [`buildyard cache clear`](#buildyard-cache-clear) | Deletes the caches of this project |
| [`buildyard local`](#buildyard-local) | Runs the server and two runners on this computer |
| [`buildyard serve`](#buildyard-serve) | Runs the server |
| [`buildyard runner`](#buildyard-runner) | Runs steps for a server |
| [`buildyard setup`](#buildyard-setup) | Makes a Linux machine a server with a runner, or only a runner |
| [`buildyard update`](#buildyard-update) | Gets the newest version |
| [`buildyard user add`](#buildyard-user-add) | Adds a person, or gives them another password |
| [`buildyard backup`](#buildyard-backup) | Writes the database and the logs to one file |
| [`buildyard restore`](#buildyard-restore) | Makes the folder of a server from a backup |
| [`buildyard settings`](#buildyard-settings) | Shows every setting and where it comes from |

## On your project

### buildyard run

Runs the pipeline of the Git repository that you are in, with your uncommitted changes. Name steps to run only those and what they wait for.

```sh
buildyard run
buildyard run test build
```

| Option | What it does |
|---|---|
| `--clean` | Runs the last commit, without your uncommitted changes |
| `--no-cache` | Runs without the caches, and leaves them as they are |
| `--environment NAME=FILE` | Also runs the steps of an environment, with the variables in the file |
| `--approve STEP` | Runs a step that needs approval |
| `--allow-host` | Allows steps with `sandbox: host` to run on this machine |
| `--block-lan` | Steps cannot reach private addresses, such as your local network. Adds rules to the firewall |
| `--json` | Prints events as lines of JSON. See [AI agents](AI.md#run-and-read-the-result) |

| Exit status | Meaning |
|---|---|
| `0` | Passed |
| `1` | Failed |
| `2` | The pipeline file or the command is not valid |
| `130` | Interrupted |

### buildyard validate

Checks `.buildyard/pipeline.yml` and runs nothing. It prints every mistake with its line. With `--json`, each mistake is one JSON object. The exit status is `0` for a valid file and `2` otherwise.

### buildyard cache clear

Deletes the caches of this project on this machine. Caches of a server stay.

## Server and runners

All of these commands also take their options from the environment or from a `.env` file. [Configuration](CONFIGURATION.md) has every name. `--env-file FILE` reads another file.

### buildyard local

A server and two runners on this computer. It is `serve` with `--runners 2`, and a repository can also be a folder. The first start prints the password of the user `admin`.

### buildyard serve

| Option | What it does |
|---|---|
| `--port PORT` | The port, `8190` if you leave it out |
| `--listen ADDRESS` | The IPv4 address to listen on, `127.0.0.1` if you leave it out |
| `--url URL` | The address that people open, such as `https://ci.example.com` |
| `--data FOLDER` | The folder of the database, logs and outputs |
| `--runners N` | How many runners to start with the server |
| `--allow-host` | Allows steps with `sandbox: host` on those runners |
| `--block-lan` | Steps on those runners cannot reach private addresses. Adds rules to the firewall |

The options of `local` are the same. Login with Google and GitHub, the key for secrets and results on GitHub are [settings](CONFIGURATION.md) without an option.

### buildyard runner

Needs a token from the page Runners in `BUILDYARD_TOKEN`. Ctrl+C or SIGTERM ends the step that is running, removes its container, and tells the server.

| Option | What it does |
|---|---|
| `--server URL` | The address of the server. It starts with `https://`, or is this computer |
| `--name NAME` | The name of this runner, the name of the computer if you leave it out |
| `--home FOLDER` | The folder for code and repositories |
| `--allow-host` | Allows steps with `sandbox: host` to run on this machine |
| `--block-lan` | Steps cannot reach private addresses. Adds rules to the firewall |

### buildyard setup

Makes a Linux machine with systemd a server with a runner, HTTPS and a backup every night. [Run a server](SERVER.md) has the details.

```sh
sudo buildyard setup --domain ci.example.com
sudo buildyard setup --server https://ci.example.com        # only a runner
```

It shows what it will do and asks before it changes anything. It does only what is missing, so you can run it again. A file of yours that it replaces stays beside the new one, with `.old` at its end.

| Option | What it does |
|---|---|
| `--domain DOMAIN` | The domain of the server, which points to this machine |
| `--server URL` | Instead of `--domain`: only a runner for the server at this address. It asks for the token, or takes it from `BUILDYARD_TOKEN` |
| `--admin NAME` | The name of the first person, `admin` if you leave it out |
| `--no-proxy` | Leaves out Caddy. Another program passes the domain on to `127.0.0.1:8190` |
| `--yes` | Does not ask |

### buildyard update

Gets the newest release and checks it. On a machine of `setup`, run it with `sudo`: it makes a backup and restarts the server and the runner. If the new version does not work there, the old one runs again with its database.

| Option | What it does |
|---|---|
| `--now` | Updates also while steps run on this machine. They fail then |

### buildyard user add

```sh
buildyard user add ada --role maintainer
```

Adds a person and prints their password. For somebody who is there, it makes another password.

| Option | What it does |
|---|---|
| `--data FOLDER` | The folder of the server |
| `--stdin` | Reads the password instead of making one |
| `--role ROLE` | `viewer`, `member`, `maintainer` or `admin`. Without it, the first person is an admin, others are members, and the role of somebody who is there stays |

### buildyard backup

```sh
buildyard backup buildyard.tar.gz --data /var/lib/buildyard
```

Writes the database and the logs of ended builds to one file, also while the server runs. The file must not exist yet. The `key` of the server is never in it, so keep a copy of that in another place.

### buildyard restore

```sh
buildyard restore buildyard.tar.gz --data /var/lib/buildyard --key /safe/key
```

Makes the folder of a server from a backup. It replaces nothing: it stops if the folder has a database already. Builds that were going on are canceled, so no old approval deploys again, and everybody has to log in again.

| Option | What it does |
|---|---|
| `--data FOLDER` | The folder of the server |
| `--key FILE` | Your copy of the file `key`. Not needed if the key is in the folder or in `BUILDYARD_KEY` |

### buildyard settings

Prints every setting, its value, and whether it comes from the environment or a file. Of a secret it only says that it is set. Use it when a server does not do what you expect.
