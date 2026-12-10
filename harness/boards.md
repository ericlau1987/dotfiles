# Task boards per repo

A repo's own board comes first: a `## Task board` section in the repo root's `AGENTS.md`, in the same format as a
section below. Only when the repo has none, the tracker reads this file to pick the Notion board for the repo.
Match: run `git remote get-url origin` and take the `owner/repo` part (e.g. `git@github-hully:hully-ai/hully-ai.git`
→ `hully-ai/hully-ai`). Use the section with that heading; if none matches, use `default`.

Each section maps the tracker's generic words to the board's own values:
- `status`: todo, doing, review, blocked, done. If a board has no `blocked`, use its doing value.
- `area`: infra (Terraform, CI/CD, cluster, cloud), app (application code), product, business.
- `set`: fixed properties written on every new task.
- `owner`: the value for the Owner property, if the board has one.
- `id`: how to refer to a task in messages (a unique-ID property, or the page URL).

## hully-ai/hully-ai

- data source: `collection://62b944e8-3972-8350-a943-87bdd65db6bd` (Tasks, under "Hully build pages"; moved here 2026-12-06)
- title: `Task` · relations: `Parent task` / `Sub-tasks` · PR: `PR` (URL) · also: `Priority` (High | Medium | Low), `Due`, `Notes`
- status: todo=`To do` · doing=`In progress` · review=`Review` · blocked=`Blocked` · done=`Done`
- area (property `Area`): infra=`Infra` · app=`Build` · product=`Product` · business=`Business` (also: `Content`, `Brand`)
- set: none
- owner (select `Owner`): `Eric` for work the harness does
- id: page URL

## default

Used by every other repo, e.g. `attest-int/aml-platform` and `attest-int/keynotes`.

- data source: `collection://eb7399f9-1e85-436a-a638-0ad087b03c42` (Task Board)
- title: `Task` · relations: `Parent task` / `Sub-tasks` · PR: `PR` (URL) · also: `Priority` (High | Medium | Low)
- status: todo=`To-do` · doing=`In Progress` · review=`Review` · blocked=`In Progress` · done=`Done`
- area (property `Area`): infra=`Tech` · app=`Tech` · product=`Product` · business=`Commercial / Legal` (also: `Ops`)
- set: `Project` by repo: `attest-int/aml-platform` → `Intentiv`; `attest-int/keynotes` → `Hully`; otherwise ask the lead (`TRACKER ASK`)
- owner: leave unset
- id: `userDefined:ID` (shown as TASK-<n>)
