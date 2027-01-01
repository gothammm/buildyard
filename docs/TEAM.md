# Work with a server

Add pipelines, build every push, deploy with approval, and decide what each person can do.

## Add a pipeline

A pipeline builds one Git repository. You need the role maintainer.

1. On the page **Pipelines**, select **Add pipeline**.
2. Enter a name and the address of the repository. It starts with `https://` or `git@`, without a password in it.
3. Enter the default branch and the queue. Runners with a token for this queue take the steps.

The machine of the runner must be able to clone the repository. For a private one, give the user of the runner a deploy key that can only read.

To change a pipeline later, open it and select **Settings**. Its address stays the same when you change the name. The repository cannot change while a build is going on.

Deleting a pipeline also deletes its builds, logs, environments and secrets. Only an admin can do it, and not while a build is going on.

## Build every push

The settings of a pipeline show the address and the secret of its webhook. At GitHub, Gitea or Forgejo, add a webhook with:

| Field | Value |
|---|---|
| Address | The address that the settings show |
| Content type | `application/json` |
| Secret | The secret that the settings show |
| Events | Only push |

Each push to a branch starts a build. Tags and forks start none. **Make a new secret** replaces the secret at once, so pushes are refused until the repository has the new one too.

To show the result of each build on its commit and pull request, [give the server a token for GitHub](CONFIGURATION.md#results-on-github).

## Deploy to an environment

An environment is a place to deploy to, such as `production`. It has the variables and secrets, the branches that can deploy, and the rule whether a person must approve.

1. Open the pipeline and select **Add environment**.
2. Name the branches that can deploy, such as `main` or `release/*`.
3. Add variables and secrets. A secret is encrypted, never shown again, and hidden in logs.
4. In the pipeline file, name the [`environment`](PIPELINE.md#environment) and the [`secrets`](PIPELINE.md#secrets) in the step that deploys.

An environment can have a queue of its own. Runners with a token for that queue then only take its steps.

## Approve a step

A step that needs approval waits, and the page of the build shows what would run: the commands, the commit, the variables, and the names of the secrets. Maintainers and admins can approve or reject it, with a note.

Only a person in the browser can approve. Tokens and programs cannot. If anything changes after the approval, the step fails instead of running. Without a decision, it is canceled after 7 days.

## Roles

| Role | Can do |
|---|---|
| Viewer | See pipelines, builds, logs and runners |
| Member | Also start, cancel and rebuild |
| Maintainer | Also approve deployments, add and change pipelines, and manage environments and secrets |
| Admin | Also delete pipelines, manage people and runner tokens, and see the audit trail |

Admins add people on the page **People**. Buildyard makes the password and shows it once. People can also log in [with Google or GitHub](CONFIGURATION.md#login): who is on the list gets an account with the first login. A change of the role counts at once, and a person who is removed is logged out at once and loses their API tokens. One admin always stays.

## Add a runner

A runner is a machine that runs steps. It connects to the server, so it needs no open port.

1. On the page **Runners**, make a token for a queue.
2. On the machine with Docker, start the runner:

```sh
BUILDYARD_TOKEN=yard_... buildyard runner --server https://ci.example.com --block-lan
```

Each runner runs one step at a time. Start more of them, with another `--name`, to run more at once. Deleting a token stops its runners and ends their steps.

## Audit trail

The page **Audit** lists who did what, when and how: logins, builds, approvals, deployments, and changes to pipelines, environments, secrets, people and tokens. Nobody can change an entry. Admins can filter the list and download it as CSV. Times are in UTC.
