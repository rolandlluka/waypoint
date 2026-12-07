# Work log

Record the decisions that shaped your solution, and why you made them. Pick real choices you had to weigh, not every small step. Judges and reviewers read this alongside your code, demo and agent files.

## About your build

| | |
|---|---|
| Stack you built in | Elixir (Phoenix 1.8, LiveView, Ecto with SQLite) |
| Interface (API, CLI, UI, other) | Web UI (Phoenix LiveView) |
| Coding agent(s) and model(s) | Claude Code, Claude Opus 5.5 |
| LLM used in the agent feature | To be decided |
| Extensions built, if any | |

## Decisions

### D1. Phoenix LiveView as the interface

- **When:** day 4
- **Area:** interface
- **Context:** the demo video must show five capabilities in three minutes, and progress has to visibly change as steps are done.
- **Options considered:** JSON API with curl in the video; CLI with escript; Phoenix LiveView.
- **Choice:** Phoenix LiveView.
- **Why:** state changes render live without writing a JS client, and LiveView is the idiomatic Elixir way to build an interactive UI. Trade-off: more generated code to keep tidy than an API.
- **Agent's role:** I chose the interface; the agent ran `mix phx.new` and committed its output untouched so later diffs show only our own work.
- **Commits:** `e9e4172`
- **Looking back:**

---

### D2. SQLite instead of PostgreSQL

- **When:** day 4
- **Area:** data
- **Context:** judges must be able to run the service locally from the README.
- **Options considered:** PostgreSQL (Phoenix default) with Docker Compose; SQLite via `ecto_sqlite3`.
- **Choice:** SQLite.
- **Why:** `mix setup` is the only step needed, with no database server or Docker. The data is small and single-user. Trade-off: no concurrent writers at scale, which this service does not need.
- **Agent's role:** I picked the database; the agent generated the app with `--database sqlite3`.
- **Commits:** `e9e4172`
- **Looking back:**

---

### D3. Agent rules in CLAUDE.md and a format hook

- **When:** day 4
- **Area:** agent setup
- **Context:** code written by the agent must read as idiomatic Elixir, stay free of needless comments, and keep the work log tied to commits.
- **Options considered:** prompt the rules each session; keep them in `CLAUDE.md` on top of the generated `AGENTS.md`, with a hook for formatting.
- **Choice:** `CLAUDE.md` imports Phoenix's `AGENTS.md` and adds project rules; a PostToolUse hook runs `mix format` on every Elixir file the agent writes.
- **Why:** rules in the repo apply to every session and are visible to reviewers. Formatting by hook means it never depends on the agent remembering.
- **Agent's role:** the agent wrote the files and tested the hook script; I set the rules on comments, commits and step-by-step work.
- **Commits:**
- **Looking back:**

---

## Anything else
