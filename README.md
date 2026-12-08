# Waypoint

Waypoint turns a developer's current skills and a goal into a learning path they work through one short session a day. Claude reads the goal and suggests the skills it needs; when Claude is unavailable, a rule-based matcher does the same job and the app says so.

Built for Proxify's "Go beyond your stack" challenge.

## Stack

- **Elixir 1.20** on Erlang/OTP 29
- **Phoenix 1.8** with **LiveView 1.2** for the interface
- **Ecto** with **SQLite** (`ecto_sqlite3`), so no database server is needed
- **Req** for the Claude Messages API, with structured outputs (there is no official Elixir SDK)
- **Claude Opus 5.5** (`claude-opus-5-5`) for the agent feature

## Run it locally

You need Elixir 1.18 or later (built and tested on 1.20.5 with OTP 29). No database server is needed: the database is a SQLite file.

```bash
mix setup
```

`mix setup` installs dependencies, creates and migrates the database, imports the skill graph from `priv/repo/skills.json`, seeds the demo profile and builds the assets.

```bash
mix phx.server
```

Open [localhost:4000](http://localhost:4000), name a goal and the skills you already use, and choose **Review suggested skills**. Or choose **Try Sam's demo** to open Sam, a PHP developer moving to Elixir who is a few days into a path.

## Claude and the fallback

Claude is optional. To let it read goals, set an API key in the environment before starting the server:

```bash
export ANTHROPIC_API_KEY=your-key
```

Or put the line `ANTHROPIC_API_KEY=your-key` in a `.env` file in the project folder. Git ignores it, and in development the server reads it at start; a variable already set in the environment wins. `ANTHROPIC_MODEL` overrides the model (default `claude-opus-5-5`). The key is never written to the database or logs.

The fallback is easy to see:

- **No key:** start the server without `ANTHROPIC_API_KEY`, in the environment or in `.env`. Reading a goal falls back to the matcher, with a banner that says "no API key is set".
- **Rejected key:** start it with `ANTHROPIC_API_KEY=invalid mix phx.server`. The banner says the key was rejected.
- **Repeated failures:** after three failed calls in a row, a circuit breaker skips Claude for a minute, so a dead API costs one timeout instead of one per click.

Either way, the suggested skills land in the same editable list, so the rest of the flow (review, path, sessions, progress) works the same with or without Claude.

## The five capabilities

| Capability | In the app | In the code |
|---|---|---|
| Skill profile | The start page: a goal, the skills you already use, years of experience and minutes a day; the Profile tab later, with a level per skill | `Waypoint.Profiles` |
| Gap analysis | Skills to learn during setup, then the Gap analysis tab: missing, to improve and covered, with editable levels | `Waypoint.Gaps`, `Gaps.Analysis` |
| Learning path | The roadmap on Today and the Learning path tab: ordered milestones with estimates and a finish date | `Paths.Planner`, `Paths.Schedule` |
| Progress check | Today: one session with a "Done when" line, Mark session done and Undo, days behind or ahead; a rebuild preview when the goal or skills change | `Paths.Session`, `Paths.Progress`, `Paths.Diff` |
| Agent feature | "Read goal with Claude", run automatically during setup, with reasons per skill and the fallback above | `Gaps.GoalReader`, `Waypoint.LLM` |

## Tests

```bash
mix test
```

`mix precommit` also compiles with warnings as errors and checks formatting. Tests stub the Claude API with `Req.Test`, so they run the real HTTP client, deadline and fallbacks without a network.

## Agent files

- `CLAUDE.md`: how the agent works in this repo (step by step, no restating comments, an LLM fallback for every call, no secrets).
- `AGENTS.md`: the Phoenix generator's guidelines for coding agents.
- `.claude/`: Claude Code settings and a hook that formats Elixir files after each edit.
- `.worklog/README.md`: the decision log.
- `agent-logs/claude-code-session.jsonl`: the Claude Code session that built Waypoint, exported by `agent-logs/export.exs`. It keeps the messages, tool calls and tool results. Paths inside the repository are made relative to it; other local paths, emails, account and other IDs, API keys and the local username are removed.

To export a session again, pass its log and, optionally, a file of extra words to redact, one per line:

```bash
elixir agent-logs/export.exs ~/.claude/projects/PROJECT_DIR/SESSION.jsonl agent-logs/claude-code-session.jsonl WORDS_FILE
```
