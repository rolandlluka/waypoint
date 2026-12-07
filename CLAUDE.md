@AGENTS.md

# Waypoint

Waypoint turns a developer's current skills and a goal into a personal learning path they can work through step by step. It is an entry for the Proxify "Go beyond your stack" challenge; the brief is in `docs/CHALLENGE.md` and the skill graph in `priv/repo/skills.json`.

## How we work here

- Build one step at a time. Finish a step, run `mix precommit`, commit, then stop for review.
- Write idiomatic Elixir: contexts as the public API, changesets for all input, pattern matching and `with` over nested conditionals, pure functions for domain logic, supervised processes for anything that can fail or time out.
- Do not add comments that restate the code. Use `@moduledoc` and `@doc` for public modules and functions, and a comment only when the code cannot say it.
- Every LLM call must have a working fallback. The app keeps working, and says so, when the model is slow, wrong or down.
- Never write secrets to the repo, logs or database. API keys come from environment variables only.

## Commits and the work log

- Log each real decision in `.worklog/README.md` as `D1`, `D2`, … in the same commit as the first code that carries it out.
- End each commit that carries out a decision with one trailer line per decision, for example `Decision: D4`.
- No co-author or tool attribution lines in commit messages.
- Never squash, rebase or force-push.
