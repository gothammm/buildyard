# API

Read builds, failures and logs as JSON, and start builds from programs. AI agents can use [the same as tools](AI.md#connect-an-agent-to-a-server).

- [Tokens](#tokens)
- [Read](#read)
- [Start and cancel](#start-and-cancel)
- [Errors](#errors)

## Tokens

Make a token under **Settings**, for one program each. It is shown once. Send it with every request:

```sh
curl -H "Authorization: Bearer $TOKEN" https://ci.example.com/api/pipelines
```

| Rights | What it can do |
|---|---|
| Read | See pipelines, builds, failures, logs, environments and runners |
| Read and start builds | Also start, rebuild and cancel. Needs the role member |

- A token can never do more than its person. It ends with their account, when an admin gives them a new password, and after 30, 90 or 365 days.
- No token can approve, change settings, or read secrets and the audit trail.
- A token starts at most 10 builds an hour.

## Read

| Address | Answer |
|---|---|
| `GET /api/pipelines` | All pipelines, each with its last build |
| `GET /api/pipelines/{pipeline}/builds` | Builds, the newest first |
| `GET /api/pipelines/{pipeline}/builds/{number}` | One build with its steps. `next` says if a person has to approve |
| `GET /api/pipelines/{pipeline}/builds/{number}/failure` | For each failed step the cause, advice, command, its line in the file and the log around the error |
| `GET /api/pipelines/{pipeline}/builds/{number}/steps/{step}/log` | Lines of a log. Without `from` the last ones, and `lines` is 1 to 500 |
| `GET /api/pipelines/{pipeline}/environments` | Environments and what is deployed there |
| `GET /api/pipelines/{pipeline}/environments/{environment}/deployments` | Deployments, the newest first |
| `GET /api/runners` | Runners, and whether they are online |

Lists of builds and deployments take `limit`, from 1 to 100, and `cursor`. The answer has `older` and `newer`, which are the cursors for the next request and empty at the ends.

`state` of a build is `queued`, `running`, `blocked`, `canceling`, `passed`, `failed` or `canceled`. `blocked` waits for an approval. Times are milliseconds since 1970, and `0` means not yet.

## Start and cancel

```sh
curl -X POST -H "Authorization: Bearer $TOKEN" -H "Content-Type: application/json" \
  -d '{"branch":"main"}' https://ci.example.com/api/pipelines/shop/builds
```

```json
{"number":42,"url":"https://ci.example.com/p/shop/42","already_there":false}
```

| Address | What it does |
|---|---|
| `POST /api/pipelines/{pipeline}/builds` | Starts a build of `branch`, or of its `commit` with all 40 digits. Without a branch it is the default one |
| `POST /api/pipelines/{pipeline}/builds/{number}/rebuild` | Runs a build that is over once more |
| `POST /api/pipelines/{pipeline}/builds/{number}/cancel` | Stops a build |

If the commit has a build that goes on or has passed, you get that one, with `already_there`. So it is safe to send a request again.

## Errors

| Status | Meaning |
|---|---|
| `401` | The token is wrong, has ended, or is missing |
| `403` | The token or its person may not do this |
| `404` | There is no such pipeline, build, step or environment |
| `422` | A value is not valid. `fields` names it |
| `429` | The token has started 10 builds within an hour |
