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
- **Commits:** `86ed6e3`
- **Looking back:**

---

### D4. One skills table, graph ids as primary keys, custom skills alongside

- **When:** day 4
- **Area:** data
- **Context:** the starter kit's graph lacks Elixir, Phoenix, Ruby, Rust and other stacks, and the brief says skills can be added. Profiles and paths will point at skills, so ids must stay stable when the graph is re-imported.
- **Options considered:** keep the graph in memory from the JSON and store custom skills in their own table; one table with our own ids and a `graph_id` column; one table using the graph's ids as primary keys and a `source` of `:graph` or `:custom`.
- **Choice:** one table keyed by graph id, with `source` as an `Ecto.Enum`. The import is an upsert, ordered parents first by a pure `Tree` module that also rejects dangling parents and cycles. Custom skills get the next free id.
- **Why:** every later feature queries one table and one tree. Re-running seeds keeps every id. A case-insensitive slug stops `node.JS` from being added next to `Node.js`. Trade-off: a future graph version that adds a skill a user already added would clash on the slug.
- **Agent's role:** I approved a plan with a skill graph step. The agent designed the single table, the pure tree module and the rule that starter kit skills are read-only.
- **Commits:** `8dc96d8`
- **Looking back:**

---

### D5. Check skill references in the context, not with Ecto constraints

- **When:** day 4
- **Area:** data
- **Context:** a custom skill needs an existing parent, and a skill with children must not be removed. Ecto's `assoc_constraint` and `no_assoc_constraint` would normally turn the database's foreign key errors into changeset errors.
- **Options considered:** rely on Ecto constraint mapping; check with a query in the context before writing, keeping the foreign key as a last guard.
- **Choice:** the context checks with `Repo.exists?` and returns `{:error, :has_children}` or a `parent_id` changeset error.
- **Why:** SQLite reports `FOREIGN KEY constraint failed` without naming the constraint, so `ecto_sqlite3` cannot map it and Ecto would raise instead of returning an error. Trade-off: a small race between check and write, which the foreign key still catches.
- **Agent's role:** the agent first wrote the Ecto constraint version, then read the adapter source, found the unnamed error, and switched before any test ran.
- **Commits:** `8dc96d8`
- **Looking back:**

---

### D6. Skill levels as an integer-backed Ecto.Enum

- **When:** day 4
- **Area:** data
- **Context:** a profile stores how well someone knows each skill. Gap analysis will compare that level with the level a goal needs, and learning time depends on the difference.
- **Options considered:** free text; a plain integer from 1 to 5; a string enum; `Ecto.Enum` mapping atoms to integers.
- **Choice:** `Ecto.Enum` with `aware: 1` to `expert: 5`, plus `ProfileSkill.rank/1` for the number.
- **Why:** code and forms use readable atoms, invalid levels are rejected by the cast, and the database stores numbers that sort and subtract. Trade-off: adding a level in the middle later means a data migration.
- **Agent's role:** the agent chose the five named levels and added a level meter to the profile page.
- **Commits:** `77cd80a`
- **Looking back:**

---

### D7. No accounts: profiles are open records

- **When:** day 4
- **Area:** architecture
- **Context:** the service needs several developers' profiles for the demo, and judges must run it locally in minutes.
- **Options considered:** `mix phx.gen.auth` with users owning profiles; no authentication, with profiles as plain records anyone running the app can open.
- **Choice:** no authentication. The home page lists profiles and each has its own URL.
- **Why:** the five capabilities are about learning paths, not sign-in, and auth would add screens to the three-minute video and code to review. Trade-off: not deployable for real users as is; adding `phx.gen.auth` later would put a `user_id` on profiles.
- **Agent's role:** the agent made this call while building the profile pages and logged it here so I could review or overrule it.
- **Commits:** `77cd80a`
- **Looking back:**

---

### D8. Goal targets stored per profile, found by a rule-based matcher

- **When:** day 4
- **Area:** architecture
- **Context:** gap analysis must start from the skill graph, and the user must be able to add and remove skills. Goals are free text such as "Backend developer on an Elixir and Phoenix team".
- **Options considered:** recompute targets from the goal on every view; store targets per profile and fill them from the goal on request; let an LLM pick the targets from the start.
- **Choice:** a `goal_skills` table with a target level and an `origin` (`:goal` or `:user`). "Find skills in goal" runs a pure `GoalMatcher` that matches skill names, a few aliases and role words ("backend"), then adds ancestors, and for a new stack the subtree below. It only adds what is not a target yet.
- **Why:** stored targets survive edits: a removed skill stays removed and a raised level stays raised. The matcher needs no network, so it is the baseline the LLM feature will improve on and the fallback when the LLM fails. Trade-off: it only sees skill names in the goal title; reading the free-text details is left to the LLM.
- **Agent's role:** the agent designed the matcher rules and the table. It considered matching the goal details too and decided against it before writing the code, because details often name skills the developer is leaving behind ("moving from PHP").
- **Commits:** `21dc01d`
- **Looking back:**

---

### D9. A known child skill covers its parent; a known sibling speeds learning

- **When:** day 4
- **Area:** domain
- **Context:** the challenge suggests telling developers what they can skip. The demo profile knows MySQL but not "SQL", and knows Vue.js but not React.js.
- **Options considered:** compare only exact skills; credit a parent from known children; also credit siblings as if they were the same skill.
- **Choice:** a known descendant covers its ancestor up to `:working` and is shown as "Covered by MySQL, skip the basics". A known sibling at `:working` or above does not count as the skill, but is shown as "Builds on Vue.js" for the learning path to shorten.
- **Why:** knowing MySQL well means knowing SQL basics, but not SQL at an expert level, hence the cap. Siblings share ideas, not the skill itself. Trade-off: the cap and the sibling rule are guesses that the LLM or the user may need to override.
- **Agent's role:** the agent proposed both rules and the cap while writing the analysis; the tests pin each rule down.
- **Commits:** `21dc01d`
- **Looking back:**

---

### D10. A step is one level of one skill, ordered in a spiral

- **When:** day 4
- **Area:** domain
- **Context:** the learning path must show the steps to the goal in a sensible order. Some targets build on others (Phoenix on Elixir), and the brief mentions fitting learning into 20 minutes a day.
- **Options considered:** one step per skill, ordered by the graph; one step per level, finishing each skill before the next; one step per level, with a rule tying a child skill to its parent.
- **Choice:** one step per level climbed. A child's level N waits until its parent reaches level N+1 (or the parent's target, if lower). Among ready steps the lowest level goes first, then graph order.
- **Why:** small steps make progress visible, and the spiral reaches the basics of every target early instead of mastering Elixir before touching Phoenix. The ordering is a pure, tested `Planner` function, so the LLM feature can later propose a different order and be checked against the same rules. Trade-off: steps of very different sizes, from 40 minutes to 7 hours.
- **Agent's role:** the agent designed the ordering rule and wrote tests that pin down the exact order for a small graph.
- **Commits:** `298812e`
- **Looking back:**

---

### D11. Fixed hours per level, scaled by experience and known siblings

- **When:** day 4
- **Area:** domain
- **Context:** each step needs an estimate, and the path needs an end date at the profile's daily minutes.
- **Options considered:** ask the user to estimate each step; a fixed table of hours per level; let an LLM estimate every step.
- **Choice:** 1, 4, 10, 25 and 50 hours to reach aware through expert. Five or more years of experience multiply by 0.7, two to four years by 0.85. A known sibling skill multiplies by 0.7. Estimates round to 5 minutes. A pure `Schedule` lays the minutes out over days from today.
- **Why:** deterministic, explainable on screen ("Builds on Vue.js") and testable. Scheduling from a start date means a missed day just moves every date, which the progress check will rely on. Trade-off: the numbers are rough guesses; for the demo profile they give about 52 hours, or 158 days at 20 minutes a day.
- **Agent's role:** the agent picked the table and factors; they are constants in `Planner`, easy to tune after review.
- **Commits:** `298812e`
- **Looking back:**

---

### D12. Finishing a step raises the skill in the profile

- **When:** day 4
- **Area:** domain
- **Context:** the progress check must tell what is done and what is next. Profile, gaps and path all describe the same skills, so a finished step has to show up in all three.
- **Options considered:** keep "done" only on the step; raise the profile skill to the step's level when it is marked done.
- **Choice:** `complete_step` sets `completed_at` and calls `Profiles.raise_skill_level/3` in one transaction. `reopen_step` takes the level back, but only if nobody changed that skill since. A higher level the user entered is never lowered.
- **Why:** the profile becomes the single truth about what someone knows, so gap analysis and every rebuild see the progress without extra rules. Trade-off: "done" is self-reported; a step marked done by mistake raises the skill until it is reopened.
- **Agent's role:** the agent proposed the feedback loop and the undo rule while designing the progress check.
- **Commits:**
- **Looking back:**

---

### D13. Behind is measured against a stored finish date; rebuilds keep finished steps

- **When:** day 4
- **Area:** domain
- **Context:** the brief asks what happens when the path changes, and the challenge page asks for a path that "still works after a day you missed".
- **Options considered:** schedule from the date the path was built and highlight overdue steps; always schedule the remaining steps from today and compare with a stored planned finish; recompute the whole path every day.
- **Choice:** a `learning_paths` row stores `planned_finish_on` when the path is built. Remaining steps are always scheduled from today, so a missed day moves the projected finish and shows "N days behind". A rebuild keeps finished steps at the top, replans the rest, resets the baseline, and returns a `Diff` of added and dropped steps, time and finish date. The path page previews that diff when the goal or skills have changed since the last build. Date-dependent functions take `today:` so tests and seeds can move the clock.
- **Why:** nothing is ever "overdue": the plan just slides, and the user sees the cost in days. A rebuild never loses work. Trade-off: resetting the baseline on rebuild means a rebuild also forgives days behind.
- **Agent's role:** the agent designed the baseline and diff, and seeded the demo profile five days into its path with one step done, so the video can show "3 days behind" without waiting.
- **Commits:**
- **Looking back:**

---

## Anything else
