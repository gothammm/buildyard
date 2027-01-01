# AI agents

An AI coding agent can write a pipeline, run it in sandboxes, and read the exact cause of a failure. It needs the `buildyard` command and Docker, and no account.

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

## What agents cannot do

- **Approve on a server.** Only a person who is logged in can approve a deployment in the browser.
- **Read secrets.** A server sends them only to the steps that name them, and hides them in logs.
- **Use the server through an API.** Tokens for programs are not there yet. Runner tokens only open the work for runners.
