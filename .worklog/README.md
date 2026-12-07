# Work log

Record the decisions that shaped your solution, and why you made them. Pick real choices you had to weigh, not every small step. Judges and reviewers read this alongside your code, demo and agent files.

## About your build

| | |
|---|---|
| Stack you built in | Elixir (Phoenix 1.8, LiveView, Ecto with SQLite) |
| Interface (API, CLI, UI, other) | Web UI (Phoenix LiveView) |
| Coding agent(s) and model(s) | Claude Code, Claude Opus 5.5 |
| LLM used in the agent feature | Claude Opus 5.5 (`claude-opus-5-5`) over the Messages API, with structured outputs |
| Extensions built, if any | Daily study sessions with built-in exercises and Undo (Today); a guided first run; Try the demo |

## Decisions

### D1. Phoenix LiveView as the interface
- **When:** day 4 · **Area:** interface
- **Context:** the demo video must show five capabilities in three minutes, and progress has to visibly change as steps are done.
- **Options considered:** JSON API with curl in the video; CLI with escript; Phoenix LiveView.
- **Choice:** Phoenix LiveView.
- **Why:** state changes render live without writing a JS client, and LiveView is the idiomatic Elixir way to build an interactive UI. Trade-off: more generated code to keep tidy than an API.
- **Agent's role:** I chose the interface; the agent ran `mix phx.new` and committed its output untouched so later diffs show only our own work.
- **Commits:** `e9e4172`

### D2. SQLite instead of PostgreSQL
- **When:** day 4 · **Area:** data
- **Context:** judges must be able to run the service locally from the README.
- **Options considered:** PostgreSQL (Phoenix default) with Docker Compose; SQLite via `ecto_sqlite3`.
- **Choice:** SQLite.
- **Why:** `mix setup` is the only step needed, with no database server or Docker. The data is small and single-user. Trade-off: no concurrent writers at scale, which this service does not need.
- **Agent's role:** I picked the database; the agent generated the app with `--database sqlite3`.
- **Commits:** `e9e4172`

### D3. Agent rules in CLAUDE.md and a format hook
- **When:** day 4 · **Area:** agent setup
- **Context:** code written by the agent must read as idiomatic Elixir, stay free of needless comments, and keep the work log tied to commits.
- **Options considered:** prompt the rules each session; keep them in `CLAUDE.md` on top of the generated `AGENTS.md`, with a hook for formatting.
- **Choice:** `CLAUDE.md` imports Phoenix's `AGENTS.md` and adds project rules; a PostToolUse hook runs `mix format` on every Elixir file the agent writes.
- **Why:** rules in the repo apply to every session and are visible to reviewers. Formatting by hook means it never depends on the agent remembering.
- **Agent's role:** the agent wrote the files and tested the hook script; I set the rules on comments, commits and step-by-step work.
- **Commits:** `86ed6e3`

### D4. One skills table, graph ids as primary keys, custom skills alongside
- **When:** day 4 · **Area:** data
- **Context:** the starter kit's graph lacks Elixir, Phoenix, Ruby, Rust and other stacks, and the brief says skills can be added. Profiles and paths will point at skills, so ids must stay stable when the graph is re-imported.
- **Options considered:** keep the graph in memory from the JSON and store custom skills in their own table; one table with our own ids and a `graph_id` column; one table using the graph's ids as primary keys and a `source` of `:graph` or `:custom`.
- **Choice:** one table keyed by graph id, with `source` as an `Ecto.Enum`. The import is an upsert, ordered parents first by a pure `Tree` module that also rejects dangling parents and cycles. Custom skills get the next free id.
- **Why:** every later feature queries one table and one tree. Re-running seeds keeps every id. A case-insensitive slug stops `node.JS` from being added next to `Node.js`. Trade-off: a future graph version that adds a skill a user already added would clash on the slug.
- **Agent's role:** I approved a plan with a skill graph step. The agent designed the single table, the pure tree module and the rule that starter kit skills are read-only.
- **Commits:** `8dc96d8`

### D5. Check skill references in the context, not with Ecto constraints
- **When:** day 4 · **Area:** data
- **Context:** a custom skill needs an existing parent, and a skill with children must not be removed. Ecto's `assoc_constraint` and `no_assoc_constraint` would normally turn the database's foreign key errors into changeset errors.
- **Options considered:** rely on Ecto constraint mapping; check with a query in the context before writing, keeping the foreign key as a last guard.
- **Choice:** the context checks with `Repo.exists?` and returns `{:error, :has_children}` or a `parent_id` changeset error.
- **Why:** SQLite reports `FOREIGN KEY constraint failed` without naming the constraint, so `ecto_sqlite3` cannot map it and Ecto would raise instead of returning an error. Trade-off: a small race between check and write, which the foreign key still catches.
- **Agent's role:** the agent first wrote the Ecto constraint version, then read the adapter source, found the unnamed error, and switched before any test ran.
- **Commits:** `8dc96d8`

### D6. Skill levels as an integer-backed Ecto.Enum
- **When:** day 4 · **Area:** data
- **Context:** a profile stores how well someone knows each skill. Gap analysis will compare that level with the level a goal needs, and learning time depends on the difference.
- **Options considered:** free text; a plain integer from 1 to 5; a string enum; `Ecto.Enum` mapping atoms to integers.
- **Choice:** `Ecto.Enum` with `aware: 1` to `expert: 5`, plus `ProfileSkill.rank/1` for the number.
- **Why:** code and forms use readable atoms, invalid levels are rejected by the cast, and the database stores numbers that sort and subtract. Trade-off: adding a level in the middle later means a data migration.
- **Agent's role:** the agent chose the five named levels and added a level meter to the profile page.
- **Commits:** `77cd80a`

### D7. No accounts: profiles are open records
- **When:** day 4 · **Area:** architecture
- **Context:** the service needs several developers' profiles for the demo, and judges must run it locally in minutes.
- **Options considered:** `mix phx.gen.auth` with users owning profiles; no authentication, with profiles as plain records anyone running the app can open.
- **Choice:** no authentication. The home page lists profiles and each has its own URL.
- **Why:** the five capabilities are about learning paths, not sign-in, and auth would add screens to the three-minute video and code to review. Trade-off: not deployable for real users as is; adding `phx.gen.auth` later would put a `user_id` on profiles.
- **Agent's role:** the agent made this call while building the profile pages and logged it here so I could review or overrule it.
- **Commits:** `77cd80a`

### D8. Goal targets stored per profile, found by a rule-based matcher
- **When:** day 4 · **Area:** architecture
- **Context:** gap analysis must start from the skill graph, and the user must be able to add and remove skills. Goals are free text such as "Backend developer on an Elixir and Phoenix team".
- **Options considered:** recompute targets from the goal on every view; store targets per profile and fill them from the goal on request; let an LLM pick the targets from the start.
- **Choice:** a `goal_skills` table with a target level and an `origin` (`:goal` or `:user`). "Find skills in goal" runs a pure `GoalMatcher` that matches skill names, a few aliases and role words ("backend"), then adds ancestors, and for a new stack the subtree below. It only adds what is not a target yet.
- **Why:** stored targets survive edits: a removed skill stays removed and a raised level stays raised. The matcher needs no network, so it is the baseline the LLM feature will improve on and the fallback when the LLM fails. Trade-off: it only sees skill names in the goal title; reading the free-text details is left to the LLM.
- **Agent's role:** the agent designed the matcher rules and the table. It considered matching the goal details too and decided against it before writing the code, because details often name skills the developer is leaving behind ("moving from PHP").
- **Commits:** `21dc01d`

### D9. A known child skill covers its parent; a known sibling speeds learning
- **When:** day 4 · **Area:** domain
- **Context:** the challenge suggests telling developers what they can skip. The demo profile knows MySQL but not "SQL", and knows Vue.js but not React.js.
- **Options considered:** compare only exact skills; credit a parent from known children; also credit siblings as if they were the same skill.
- **Choice:** a known descendant covers its ancestor up to `:working` and is shown as "Covered by MySQL, skip the basics". A known sibling at `:working` or above does not count as the skill, but is shown as "Builds on Vue.js" for the learning path to shorten.
- **Why:** knowing MySQL well means knowing SQL basics, but not SQL at an expert level, hence the cap. Siblings share ideas, not the skill itself. Trade-off: the cap and the sibling rule are guesses that the LLM or the user may need to override.
- **Agent's role:** the agent proposed both rules and the cap while writing the analysis; the tests pin each rule down.
- **Commits:** `21dc01d`

### D10. A step is one level of one skill, ordered in a spiral
- **When:** day 4 · **Area:** domain
- **Context:** the learning path must show the steps to the goal in a sensible order. Some targets build on others (Phoenix on Elixir), and the brief mentions fitting learning into 20 minutes a day.
- **Options considered:** one step per skill, ordered by the graph; one step per level, finishing each skill before the next; one step per level, with a rule tying a child skill to its parent.
- **Choice:** one step per level climbed. A child's level N waits until its parent reaches level N+1 (or the parent's target, if lower). Among ready steps the lowest level goes first, then graph order.
- **Why:** small steps make progress visible, and the spiral reaches the basics of every target early instead of mastering Elixir before touching Phoenix. The ordering is a pure, tested `Planner` function, so the LLM feature can later propose a different order and be checked against the same rules. Trade-off: steps of very different sizes, from 40 minutes to 7 hours.
- **Agent's role:** the agent designed the ordering rule and wrote tests that pin down the exact order for a small graph.
- **Commits:** `298812e`

### D11. Fixed hours per level, scaled by experience and known siblings
- **When:** day 4 · **Area:** domain
- **Context:** each step needs an estimate, and the path needs an end date at the profile's daily minutes.
- **Options considered:** ask the user to estimate each step; a fixed table of hours per level; let an LLM estimate every step.
- **Choice:** 1, 4, 10, 25 and 50 hours to reach aware through expert. Five or more years of experience multiply by 0.7, two to four years by 0.85. A known sibling skill multiplies by 0.7. Estimates round to 5 minutes. A pure `Schedule` lays the minutes out over days from today.
- **Why:** deterministic, explainable on screen ("Builds on Vue.js") and testable. Scheduling from a start date means a missed day just moves every date, which the progress check will rely on. Trade-off: the numbers are rough guesses; for the demo profile they give about 52 hours, or 158 days at 20 minutes a day.
- **Agent's role:** the agent picked the table and factors; they are constants in `Planner`, easy to tune after review.
- **Commits:** `298812e`

### D12. Finishing a step raises the skill in the profile
- **When:** day 4 · **Area:** domain
- **Context:** the progress check must tell what is done and what is next. Profile, gaps and path all describe the same skills, so a finished step has to show up in all three.
- **Options considered:** keep "done" only on the step; raise the profile skill to the step's level when it is marked done.
- **Choice:** `complete_step` sets `completed_at` and calls `Profiles.raise_skill_level/3` in one transaction. `reopen_step` takes the level back, but only if nobody changed that skill since. A higher level the user entered is never lowered.
- **Why:** the profile becomes the single truth about what someone knows, so gap analysis and every rebuild see the progress without extra rules. Trade-off: "done" is self-reported; a step marked done by mistake raises the skill until it is reopened.
- **Agent's role:** the agent proposed the feedback loop and the undo rule while designing the progress check.
- **Commits:** `4e7e0be`

### D13. Behind is measured against a stored finish date; rebuilds keep finished steps
- **When:** day 4 · **Area:** domain
- **Context:** the brief asks what happens when the path changes, and the challenge page asks for a path that "still works after a day you missed".
- **Options considered:** schedule from the date the path was built and highlight overdue steps; always schedule the remaining steps from today and compare with a stored planned finish; recompute the whole path every day.
- **Choice:** a `learning_paths` row stores `planned_finish_on` when the path is built. Remaining steps are always scheduled from today, so a missed day moves the projected finish and shows "N days behind". A rebuild keeps finished steps at the top, replans the rest, resets the baseline, and returns a `Diff` of added and dropped steps, time and finish date. The path page previews that diff when the goal or skills have changed since the last build. Date-dependent functions take `today:` so tests and seeds can move the clock.
- **Why:** nothing is ever "overdue": the plan just slides, and the user sees the cost in days. A rebuild never loses work. Trade-off: resetting the baseline on rebuild means a rebuild also forgives days behind.
- **Agent's role:** the agent designed the baseline and diff, and seeded the demo profile five days into its path with one step done, so the video can show "3 days behind" without waiting.
- **Commits:** `4e7e0be`

### D14. Claude reads the goal and picks targets from the graph, with reasons
- **When:** day 4 · **Area:** agent feature
- **Context:** the rule-based matcher only sees skill names in the goal title. The free-text details ("moving from PHP", "the team runs PostgreSQL") are where an LLM can do real work, and the brief scores how well it works when the call fails.
- **Options considered:** Claude writes the whole path; Claude re-orders the planner's path; Claude picks targets and levels from the graph, and the pure analysis and planner take it from there.
- **Choice:** "Read goal with Claude" sends the graph, the profile and the goal to Claude Opus 5.5 with a JSON schema whose skill field lists the graph's names. `GoalReader.parse/2` checks every suggestion again, drops names outside the graph and bad levels, and stores the rest as targets with origin `:agent` and a one-sentence reason shown on the page. Any failure, or a reply with nothing usable, falls back to `GoalMatcher` with a banner saying why.
- **Why:** the model does the judgement the rules can't, while gaps, steps, estimates and dates stay deterministic and tested. The schema makes invented skills impossible and the parser makes them harmless anyway. The goal text is treated as data in the prompt. Trade-off: Claude only adds targets that aren't there yet, so it never overrides levels someone set by hand.
- **Agent's role:** I asked for Claude through the API with the key from the environment; the agent chose targets over path reordering, wrote the prompt, schema and parser, and kept the planner untouched.
- **Commits:** `ec850e2`

### D15. Every LLM call has a deadline, a breaker and a typed error
- **When:** day 4 · **Area:** reliability
- **Context:** an LLM call can be slow, rate limited, down, refused, cut off or malformed. A LiveView page must not hang or crash on any of these, and the demo must be able to show it.
- **Options considered:** call Req inline from the LiveView; add a mocking library behind a behaviour; one `LLM` module that runs the call in a supervised task with a deadline, behind a circuit breaker, and returns `{:error, reason}` for every failure.
- **Choice:** `LLM.request_json/2` runs `LLM.Anthropic` under `Task.Supervisor` with a 30-second deadline. A `Breaker` GenServer opens after three failures in a row and skips calls for a minute. Req retries 429, 5xx and 529 once. Refusals, `max_tokens` and non-JSON replies become errors with a plain-language message. The page calls it with `start_async`, so it shows "Reading goal..." and stays responsive. Tests stub the HTTP layer with `Req.Test`, so the real client, deadline and fallback all run without a network.
- **Why:** failures are values, not exceptions, so the fallback is one `case` in the context. The breaker means a dead API costs one timeout, not one per click. Running without `ANTHROPIC_API_KEY` exercises the fallback for the video. Trade-off: there is no official Elixir SDK, so the request is built by hand against the documented HTTP API.
- **Agent's role:** the agent designed the error handling and the breaker and tested each failure; it chose `Req.Test` over a mocking library to avoid a new dependency.
- **Commits:** `ec850e2`

### D16. Reading the goal again refreshes generated targets; edits are the user's
- **When:** day 4 · **Area:** domain
- **Context:** review found that after changing a goal from Elixir to Go, reading it again added Go but kept Elixir, which then stayed in rebuilt paths. Reading only ever added targets.
- **Options considered:** clear all targets when the goal changes; keep adding and let the user prune; replace generated targets on each read and protect deliberate choices.
- **Choice:** each read upserts the new picks, updates their levels and reasons, and removes `:goal` and `:agent` targets the new picks leave out. Targets added by hand, or whose level was changed, are `:user` and never touched. The banner names what was removed, and saving a changed goal opens the gap page with a prompt to read it again.
- **Why:** the targets follow the current goal without losing anything the developer decided. Trade-off: a fallback read after a good Claude read replaces Claude's picks with the matcher's, which the banner says.
- **Agent's role:** the agent chose replace-and-protect over clearing, and made a level change count as a deliberate choice.
- **Commits:** `6c8ee23`

### D17. The matcher reads the details too, skipping skills being left behind
- **When:** day 4 · **Area:** agent feature
- **Context:** D8 kept the matcher to the goal title. Review found that a generic title with "Use Elixir" in the details gave the fallback nothing to work with when Claude was down.
- **Options considered:** keep title-only matching; match every skill in the details; match the details but skip spans that describe what the developer is leaving.
- **Choice:** skills named in the details become `:working` targets with their ancestors. A span starting with "moving from", "coming from", "instead of", "leaving" and similar phrases is skipped up to the next "to", "into", "but" or sentence end, so "Moving from PHP to Elixir" targets Elixir only. Role words count only in the title.
- **Why:** the fallback has to be useful on its own, and the leaving phrases are what made D8 avoid the details. Trade-off: a span with no "to" or full stop runs to the end of the sentence, so "instead of Python, use Go" skips Go too; Claude handles such phrasing better.
- **Agent's role:** the agent wrote the phrase rule and checked that the demo profile's targets do not change.
- **Commits:** `6c8ee23`

### D18. Today: daily sessions with built-in exercises
- **When:** day 4 · **Area:** interface
- **Context:** milestones run to hours, so the path page could not say what to do today, and progress moved only when a whole milestone was ticked off.
- **Options considered:** Claude writes each session; show the next milestone and let the developer split it; split milestones into sessions that fit the daily minutes, each with a built-in exercise and a "Done when" line.
- **Choice:** a milestone takes as many sessions as its minutes need at the daily pace, each with an exercise from a per-level rotation in `Exercises`. A done session is stored by profile, skill and level, so it survives a rebuild. The session that covers the milestone finishes it and raises the skill; Undo takes both back. The schedule gives each milestone whole days, one session a day, and counts from tomorrow once today's session is done. Profiles with a path open on Today, with the roadmap beside the session.
- **Why:** a judge can work through a concrete session and watch progress move with Claude down. Packing several milestones into one day, as the schedule did before, disagreed with one session a day: a developer who finished a 5-minute last session on time was shown "1 day behind". Trade-offs: with whole days, the rest of a short day goes unused unless the developer starts the next session; built-in exercises are generic per level, and Claude-written ones come last, after the flow and the submission.
- **Agent's role:** I set the order (Today, guided first run, polish) and built-in exercises first; the agent keyed sessions by skill and level, found the "1 day behind" mismatch while testing, and switched the schedule to whole days.
- **Commits:** `5da6401`

### D19. A guided first run made of the existing pages
- **When:** day 4 · **Area:** interface
- **Context:** `/` opened the profile list and a new profile landed on its detail page, so a first-time user had to find Gap analysis, read the goal, open Learning path, build it, then find Today.
- **Options considered:** a separate wizard LiveView with its own forms; a setup flag carried through the existing pages; the existing pages in a setup mode while the profile has no path.
- **Choice:** `/` offers "Create my path" and "Try the demo". Until a profile has a path, its pages show setup steps instead of tabs and one primary action each: Continue, "Suggest skills to learn", "Build my path", which opens Today. The skills step opens the review with `?read=goal`, which reads the goal once and drops the parameter, so Claude's picks and the matcher's fallback land in the same editable list. `/demo` opens Sam, recreating the profile from `Waypoint.Demo` if it was deleted.
- **Why:** setup state comes from the data, so a half-finished profile resumes where it stopped, and the flow reuses tested screens instead of copying them. An explicit `?read=goal` means a reload never calls Claude again. Trade-off: those pages carry two layouts, and editing the goal during setup goes on to the skills step instead of D16's "read it again" prompt.
- **Agent's role:** I set the flow (create, skills, review, build, Today) and asked for a demo route; the agent chose a setup mode from the data over a wizard, made the read explicit, and moved the add form below the review list after a browser check.
- **Commits:** `c82606b`

### D20. Session logs exported as a sanitized conversation
- **When:** day 4 · **Area:** submission
- **Context:** the challenge asks for session logs with paths, emails and account IDs removed. Claude Code's raw log also holds raw API requests, an organization ID, two email addresses and a directory listing that names unrelated local projects.
- **Options considered:** commit the raw log after find-and-replace; write a summary by hand; export only the conversation and tool calls, then redact.
- **Choice:** `agent-logs/export.exs`, a dependency-free Elixir script, keeps each user and assistant message with its text, tool calls and results, drops API requests, telemetry, injected reminders, thinking and images, then redacts home and temp paths, project folder names, emails, UUIDs, API keys, the username and an optional list of extra words kept outside the repo.
- **Why:** reviewers get every prompt, decision and command in order, and nothing private rides along in fields nobody reads. Trade-off: it is a curated view, not the raw file, and checking the output showed the list of words needs care, because a check that types a word also puts it in the log.
- **Agent's role:** the agent inspected the raw log, wrote the exporter and verified the output with pattern scans that read the words from a file rather than the command line.
- **Commits:** `3ad5ae6`

---

## Anything else
