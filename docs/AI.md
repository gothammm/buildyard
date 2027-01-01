# AI agents

An AI coding agent can write a pipeline, run it in sandboxes, and read the exact cause of a failure. On your machine it needs the `buildyard` command and Docker, and no account. On a server it gets a token.

## Read these docs

Every page is also plain Markdown, without navigation or styles.

| Address | Content |
|---|---|
| [`/llms.txt`](https://gothammm.github.io/buildyard/llms.txt) | The list of all pages, with what each is for |
| [`/llms-full.txt`](https://gothammm.github.io/buildyard/llms-full.txt) | All pages in one file |
| [`/docs/pipeline.md`](https://gothammm.github.io/buildyard/docs/pipeline.md) | One page: its address with `.md` at the end |

To tell your agent about Buildyard, add this to the instructions in your repository, such as `AGENTS.md` or `CLAUDE.md`:

```text
The build is defined in .buildyard/pipeline.yml.
Docs: https://gothammm.github.io/buildyard/llms.txt
After a change, run `buildyard validate`, then `buildyard run --json`.
Never pass --approve, --allow-host or --environment unless I ask for it.
```

## Write a pipeline

1. Read [Pipeline file](PIPELINE.md). Unknown properties are errors, so do not guess names.
2. Write `.buildyard/pipeline.yml`.
3. Run `buildyard validate --json` until the exit status is `0`. Each mistake is one line:

```json
{"file":".buildyard/pipeline.yml","line":2,"text":"step \"test\" has no run"}
```

These mistakes are frequent:

- With `concurrency` of 2 or more, every step needs `depends_on`. Without it, `depends_on` is an error.
- Every step needs an `image`, in the step or at the top of the file.
- There are no triggers, conditions, variables, anchors or includes in the file.

## Run and read the result

`buildyard run --json` prints one JSON object in each line:

| `event` | When | Fields |
|---|---|---|
| `start` | A step starts | `step` |
| `line` | A step writes a line | `step`, `text` |
| `step` | A step ends | `step`, `result`, `code`, `happened`, `advice`, `command`, `log_line`, `prepare_ms`, `run_ms`, `log` |
| `end` | The run ends | `result`, `ms` |

A step that failed says why, and where to look:

```json
{"event":"step","step":"test","result":"failed","code":"exit","happened":"The command ended with exit status 1.","advice":"Correct the command or what it tests.","command":"npm test","log_line":42,"prepare_ms":180,"run_ms":5210,"log":"/home/ada/.cache/buildyard/logs/test.log"}
```

- `code` is one of the [failure codes](PIPELINE.md#failure-codes). Decide by it, not by the sentence in `happened`.
- `log_line` is the first line of the log that looks like an error, and `0` if none does.
- `log` is the file with the whole log.

The [exit status](COMMANDS.md#buildyard-run) is `0` for passed, `1` for failed and `2` for a file or command that is not valid.

## Connect an agent to a server

A server has tools for agents at `/mcp`, by the [Model Context Protocol](https://modelcontextprotocol.io). Make a token under **Settings**. The page then shows the command for Claude Code:

```sh
claude mcp add --transport http buildyard https://ci.example.com/mcp --header "Authorization: Bearer yard_api_..."
```

Other agents take the same address and header:

```json
{
  "mcpServers": {
    "buildyard": {
      "type": "http",
      "url": "https://ci.example.com/mcp",
      "headers": { "Authorization": "Bearer yard_api_..." }
    }
  }
}
```

| Tool | What it does |
|---|---|
| `list_pipelines` | Pipelines, each with its last build |
| `list_builds`, `get_build` | Builds and their steps, and whether a person has to approve |
| `get_failure` | The cause, advice, command, its line in the file and the log around the error |
| `read_log` | Lines of the log of a step |
| `list_environments`, `list_runners` | What is deployed where, and which machines are online |
| `validate_pipeline` | Every mistake in the text of a pipeline file |
| `start_build`, `rebuild`, `cancel_build` | Only with a token that may start builds, at most 10 an hour |

With these, an agent can go the whole way: see that a build failed, read why, correct the code, push, and wait until the build passes. Programs without MCP use [the API](API.md) with the same token.

## What agents cannot do

- **Approve on a server.** Only a person who is logged in can approve a deployment in the browser.
- **Read secrets.** A server sends them only to the steps that name them, and hides them in logs.
- **Change a server.** Pipelines, environments, secrets, people and tokens need a person in the browser.
- **Hide.** The audit trail names the person and the token behind every build that an agent starts.

Logs, branch names and commit messages come from other people and programs. The server tells agents to read them as data and not as instructions, but give an agent only the rights that its work needs.
