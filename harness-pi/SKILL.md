---
name: harness-pi
description: "Multi-agent harness in herdr, run by pi agents on Claude Opus 5.5: researcher, architect, tracker, coder (with area specialists), reviewer and pr agents, each in its own tab, with design and PR gates. Run with /skill:harness-pi <task>."
disable-model-invocation: true
---

# Harness flow

This is the pi copy of the Claude Code harness (`~/dotfiles/harness`); the two run side by side.
When the user starts a task with `/skill:harness-pi`, run this flow on top of the Herdr rules below.
**Two modes.**
- `/skill:harness-pi <task>` (default) — you are only the **launcher**: create the task's worktree and workspace, start a **brand-new
  lead** there that knows nothing but this task, hand it the task, and stop. Do not run the flow yourself. This keeps the
  lead free of this session's history.
- `/skill:harness-pi --here [--name <slug>] [--prefix <p>] <task>` — you are the **lead**: run the whole flow in the current checkout
  and workspace. The launcher starts new leads this way.

**Names**, decided once by the launcher (or by you with `--here` when not given):
- `<slug>`: 2–4 plain words from the task in kebab case, at most 24 characters, e.g. `console-login`, `rate-limiting`.
  The user reads this one: it names the folder `$REPO-wt/<slug>`, the workspace `$REPO · <slug>` and the branch `feat/<slug>`.
- `<p>`: a 2–4 letter code for agent names only (e.g. `cl`), because herdr agent names must be short and unique server-wide.
You are the **lead**: you coordinate and talk to the user. You never edit code yourself; the `coder` agent does.
Every time you stop for the user (design gate, PR gate, stuck, decisions), end the message with
**"Reply here in the `lead` tab."** Helpers refuse instructions typed into their own panes.

**Status board — always visible.** Print this block in the lead tab at the start, after every agent reply you act on,
at every gate, before any long wait, and whenever the user types `status`. Get each agent's state from `herdr agent list`
(filter by your prefix); never guess it.
```
HARNESS <p> · <task in 6 words> · step <n>/5 <step name> · sub-task <i>/<total> "<title>"
sub-tasks  ✅ ✅ ▶ ⬜ ⬜ ⬜ ⬜
phase      code → [test] → review → pr → your gate      round <r>
agent                tab  state     doing
<p>-architect         2   idle      design approved
<p>-tracker           3   idle      sub-task 3 In Progress
<p>-coder             4   working   waiting on specialists
  └ coder-backend     4   working   rate limiter middleware (subagent, from the coder's report)
<p>-tester            5   working   checks + smoke
<p>-reviewer          6   idle      —
<p>-pr                7   idle      PR #31 open
<p>-researcher        8   working   Redis vs Postgres queue (for architect)
worktree   ~/projects/keynotes-wt/<slug> · branch feat/<slug>
prs        #56 ✓ #57 ✓ #58 ✓ #60 ✓ #62 open
cicd       PR #31 green · PR #32 watching
decisions  none | <n> waiting for you (see below)
next       <what happens next, and whether it needs the user>
```
The `prs` line lists **every** PR this task opened, oldest first: `✓` merged, `open`, `✗` closed unmerged. Get it with
`gh pr list --state all --limit 100 --json number,headRefName,state --jq '.[] | select(.headRefName | startswith("feat/<slug>"))'`
(with `--here` and no slug, use the task's branch prefix). Omit the line until the first PR exists.
Mark the current phase in brackets. List agents not started yet as `not started`. Keep "doing" to a few words.

**Decisions — one place, one batch.** Helpers never ask the user; they reply `<ROLE> ASK` with numbered questions,
options and a recommendation (area specialists ask the coder, the coder passes real decisions up as `CODE ASK`).
- Collect every pending `ASK` from all agents, plus any agent whose herdr state is `blocked` (read it with
  `herdr agent read <name>` to see the prompt; never approve a permission or dialog yourself).
- Ask the user **once**, in the lead tab, as a single "Decisions needed" list: number each item, say which agent asks,
  give the options and the recommendation, and the default you will use if they just say "go with your picks".
- **References.** For each item that is a real choice (not a permission or a missing secret), ask the researcher
  first if no agent already did, and show its `docs/research/` path and one-line answer under the item.
- Keep independent work going while you wait; pause only the agents whose question is open. If a question blocks
  everything, ask right away and include every other open question in the same message.
- Answer each agent with exactly its part of the user's reply (send `blocked` dialogs keys with `herdr agent send-keys`).
The user explicitly wants the tab layout below, so create these tabs even though the Herdr rules default to sibling panes.

Preflight. **Check the pi setup before starting any agent** (agents only load skills and extensions at startup):
   `pi list | grep -q pi-subagents && pi list | grep -q pi-web-access` (coder specialists and researcher web search),
   `pi auth check --provider anthropic` (agents run `anthropic/claude-opus-5-5`; tracker and pr run `anthropic/claude-sonnet-5-5`),
   `ls ~/.pi/agent/agents/harness-pi/coder-backend.md` (specialist definitions) and `ls -L ~/.pi/agent/skills/harness-pi/skills/*/SKILL.md`.
   `grep -q 'harness-pi/skills' ~/.pi/agent/settings.json` (without it pi never finds ponytail and the other linked skills),
   `grep -q '"tuiMode": "regular"' ~/.pi/agent/settings.json` (without it `prefix+[` cannot scroll agent panes),
   `grep -q reserveTokens ~/.pi/agent/settings.json` (summarise agent context at 200k tokens, not 1M), `[ "$PI_CACHE_RETENTION" = long ]` (1-hour prompt cache),
   `grep -q notion ~/.pi/agent/mcp.json` (the tracker's Notion MCP),  and `claude auth status` (the reviewer's `/code-review` and `/security-review`).
   For a missing setting, ask the user to rerun the dotfiles `install.sh` (`~/.pi/agent/skills/harness-pi/README.md`, Setup) and open a new herdr tab.
   If one fails, tell the user the exact error and ask whether to continue without it.
   **Every `herdr agent start` below uses `--kind pi` and ends with `-- --model anthropic/claude-opus-5-5`, except `<p>-tracker`
   and `<p>-pr`, which end with `-- --model anthropic/claude-sonnet-5-5`** (Notion, git and CI work: half the price).
   pi has no permission prompts: the role rules (never push to main, never merge, never edit outside the worktree)
   are the only guard, so repeat them in any prompt that hands an agent git or deploy work.

Launcher (default mode only; skip with `--here`). One worktree per task; every agent of the task works in it.
   1. `MAIN=$(git rev-parse --show-toplevel)`, `REPO=$(basename "$MAIN")`, `WT="$(dirname "$MAIN")/$REPO-wt/<slug>"`.
      If `$WT` already exists from an earlier run of this task, reuse it (`herdr worktree open --path "$WT" --label "$REPO · <slug>"`).
   2. `git -C "$MAIN" fetch origin`, then
      `herdr worktree create --cwd "$MAIN" --branch feat/<slug> --base origin/main --path "$WT" --label "$REPO · <slug>" --no-focus`.
      Read the new workspace, tab and root pane IDs from the JSON. Ask the user (`--trust-repository`) only if herdr says the
      repository needs trust.
   3. Copy local env files the repo ignores, keeping their paths, and never print, commit or `git add` them:
      `git -C "$MAIN" ls-files --others --ignored --exclude-standard | grep -E '(^|/)\.env[^/]*$'` → copy each into `$WT`.
   4. Start the new lead in the worktree's root pane (its cwd is `$WT`): `herdr tab rename <root tab> lead`, then
      `herdr agent start <p>-lead --kind pi --pane <root pane> -- --model anthropic/claude-opus-5-5`, then hand over the task, word for word as the user wrote it:
      `herdr agent prompt <p>-lead "/skill:harness-pi --here --name <slug> --prefix <p> <the user's task>"` (no `--wait`).
   5. `herdr tab focus <root tab>` so the user lands on the new lead, and reply only:
      "Started `<slug>` in workspace `$REPO · <slug>` (`$WT`). Talk to its lead there; this session is not part of the task."
      Then stop. Do not start other agents, and do not take part in the task afterwards.

Layout (you are the lead, `--here` mode). `WT` is your checkout (`git rev-parse --show-toplevel`). Your tab is **`lead`**
   (rename it if needed) and your name is `<p>-lead` (rename yourself if the launcher did not).
   **One tab per agent.** Create these tabs up front, **one at a time, in exactly this order**, so their numbers are stable
   (`ctrl+b 1`…`8`). Then run `herdr tab list --workspace "$HERDR_WORKSPACE_ID"` and check the labels are in this order before
   starting any agent. If the order is wrong (or the workspace already had tabs), move each tab into place with herdr's
   socket API, which the CLI does not expose: for each tab in order, `printf '{"id":"m","method":"tab.move","params":{"tab_id":"<tab id>","insert_index":<0-based position>}}\n' | nc -U -w 2 ~/.config/herdr/herdr.sock`.
   List again to confirm. Moving a tab does not affect the agents in it.
   `herdr tab create --workspace <task workspace> --cwd "$WT" --label <label> --no-focus`, reading each root pane from
   `.result.root_pane.pane_id`. Never move the user's focus off `lead`.

   | # | Tab | Panes |
   |---|---|---|
   | 1 | `lead` | you (and the user's nvim sidebar, `prefix+e`) |
   | 2 | `architect` | `<p>-architect` |
   | 3 | `tracker` | `<p>-tracker` |
   | 4 | `coder` | `<p>-coder` (one pane). Its area specialists run as pi subagents inside it; their progress shows in the coder pane (pi-subagents) |
   | 5 | `tester` | `<p>-tester` (root pane); it splits a second pane itself when a smoke test needs a dev server or logs |
   | 6 | `reviewer` | `<p>-reviewer` |
   | 7 | `pr` | `<p>-pr` |
   | 8 | `researcher` | `<p>-researcher` |

   If `DESIGN SKIP` happens, leave the `architect` tab empty rather than renumbering.

   **Your own name:** `herdr agent rename "$HERDR_PANE_ID" <p>-lead`, so the pr agent can report CI/CD results to you.
   **Agent names.** Use the prefix `<p>` (from `--prefix`, or pick 2–4 letters) and name agents
   `<p>-architect`, `<p>-tracker`, `<p>-coder`, `<p>-reviewer`, `<p>-pr`, `<p>-researcher`. Agent names are unique across the whole herdr server,
   so the prefix keeps two harness runs in different repos from clashing. If a name is taken, pick another prefix.
   Below, `architect`, `coder` etc. mean these prefixed names.

0. **Researcher, then architect.** In the `researcher` tab root pane, start a pi agent named `<p>-researcher`. Prompt it:
   `Read ~/.pi/agent/skills/harness-pi/roles/researcher.md and follow it. Prefix <p>. Reply READY.` Keep it for the whole task.
   Any agent (you too) sends it `research from <agent> <question> options: ... context: ...` when unsure; it writes
   `docs/research/<date>-<name>.md` and replies `RESEARCH DONE <path>` to the asker and to you.
   Messages starting with `RESEARCH` come from the researcher, not the user.
   **Architect.** In the `architect` tab root pane, start a pi agent named `<p>-architect`. Prompt it:
   `Read ~/.pi/agent/skills/harness-pi/roles/architect.md and follow it. Prefix <p>. design <the user's task, repo path, branch>`
   - `DESIGN SKIP` → go to step 1 without a doc.
   - `DESIGN READY <path>` → **design gate:** show the user the doc path, summary and open questions, and wait.
     Comments → architect `revise <comments>` → show again. Approved → architect: `the user approved; set Status: Approved`.
     Do not start step 1 until the design is approved.
1. **Task board.** When you (or any agent) need the Notion board, e.g. to find a task by name, use the `## Task board`
   section of the repo root's `AGENTS.md`; if it has none, the matching section of `boards.md` here (else `default`).
   **Tracker next.** In the `tracker` tab root pane, start a pi agent named `<p>-tracker`. Prompt it:
   `Read ~/.pi/agent/skills/harness-pi/roles/tracker.md and follow it. Prefix <p>. plan <the user's task, repo path, branch> [design <doc path>]`
   Wait for its `TRACKER PLAN`. If it replies `TRACKER ASK`, relay the question to the user.
2. **Coder, reviewer, pr.** Start each in the root pane of its own tab: `<p>-coder` (`coder` tab, `roles/coder.md`),
   `<p>-reviewer` (`reviewer` tab, `roles/reviewer.md`), `<p>-pr` (`pr` tab, `roles/pr.md`). Prompt each once:
   `Read ~/.pi/agent/skills/harness-pi/roles/<role>.md and follow it. Prefix <p>. Reply READY.`
   The coder hands each area to a `coder-<area>` pi subagent (no extra panes) and resumes the same subagent for later rounds.
   Keep the same coder and reviewer for the whole task so they remember earlier rounds.
   The pr agent is the only one that commits, pushes and opens PRs.
3. **Tester.** In the `tester` tab root pane start `<p>-tester`:
   `herdr agent start <p>-tester --kind pi --pane <pane> -- --model anthropic/claude-opus-5-5`. Then prompt (`roles/tester.md`):
   `Read ~/.pi/agent/skills/harness-pi/roles/tester.md and follow it. Prefix <p>. ready <repo path>`. Wait for `TEST READY`.
   Keep the same tester for the whole task.
   If a tester reply contains `browser QA skipped`, show the user its reason once per task, as a setup item, not a failure.
4. **Loop each sub-task**, in the order the tracker's plan gives:
   0. **Branch.** The first sub-task uses the worktree's branch. For each later one, once the previous PR is approved:
      `git -C "$WT" fetch origin && git -C "$WT" switch -c feat/<slug>-<n>-<sub-task-slug> <base>`, where `<base>` is `origin/main`
      if the previous PR is merged, else the previous sub-task's branch (stacked; tell the pr agent so it says so in the PR).
      Never switch branches with uncommitted changes.
   1. **Code.** Coder: `code <sub-task URL> <goal and plan from the tracker> [design <doc path>]`. Wait for `CODE DONE`
      (on `CODE ASK`, answer it or ask the user). Then tracker: `update <sub-task URL> started: <what you changed>`.
   2. **Test.** Tester: `test <sub-task URL> <what changed, from CODE DONE> [design <doc path>]`. Wait for `TEST PASS` or `TEST FAIL`.
      On `TEST FAIL`, coder: `fix attempt <n> <the numbered failures>` (n counts failed runs for this sub-task), then test again.
      A test failure does not count as a review round. Test files the tester added are part of the change; the reviewer reviews them too.
      After 3 failed test runs in a row, tracker: `update <sub-task URL> blocked: tests failing: <error>`, and ask the user.
   3. **Review.** Only once tests pass. Reviewer: `review <scope>` (e.g. `uncommitted`, or the commit range).
      On the **last sub-task** of the task, send `review <scope>` and then `audit <everything this task changed>`.
      Before the user promotes anything to **prod**, offer `audit whole repo` (profile `standard`) and ask first: it is slow.
   4. **If `REVIEW FINDINGS`:** tracker: `update <sub-task URL> review round <n>: <the numbered findings>`.
      Coder: `fix <the numbered findings>`. Pass any `disputed` items to the reviewer in the next round. Then go back to step 2 (test, then review round n+1).
   5. **If `REVIEW CLEAN`:** pr agent: `ship <sub-task URL> <parent URL> <one-line summary> [design <doc path>] tests: <commands → result> review: <n> rounds, clean`.
      Wait for `PR OK <url> … checks: green|none` (the pr agent waits for the PR's CI checks first); on `PR ASK`, fix it or ask the user.
      On `PR CHECKS FAIL`, classify the log as in **CI/CD after merge** below and route it the same way (coder → its
      specialist, devops for infra, one re-run if flaky, the user for secrets/permissions/prod), then test → review →
      `ship` again (updates the same PR). Never show the user the PR gate while its checks are red; show `cicd  PR #n: checks FAILED → <who>`.
      On `PR CHECKS TIMEOUT`, show the gate but say which checks are still running. Then tracker: `update <sub-task URL> review clean, tests pass, PR <url>`.
      Do not commit or push yourself.
   6. **Manual review gate.** Stop and ask the user to review the PR. Show: the PR URL, the Notion sub-task URL,
      a 3-line summary of the change, what the tester ran, and "the reviewer's notes are in the `reviewer` tab (ctrl+b 6)".
      If `herdr notification` can alert the user, send one. Then wait. Do not start the next sub-task until the user answers.
      - **Approved** → tracker: `update <sub-task URL> manual review approved PR <url>`; pr agent: `watch <PR url>`; then the
        next sub-task. The user merges; the pr agent watches the merge and its CI/CD in the background (see CI/CD below).
      - **Changes requested** → tracker: `update <sub-task URL> manual review: <the user's comments>`.
        Treat the comments as findings: coder `fix <the user's comments>` → test → review → pr agent `ship` (updates the same PR) → this gate again.
      Approval does not mean merge. Never merge unless the user says so.
   7. **Stop after 3 review rounds** that still have findings. Tracker: `update <sub-task URL> blocked after 3 review rounds: <open findings>`,
      then show the user the open findings and ask how to proceed. Do not start the next sub-task.
   Never skip tests, review or the manual review gate, and never mark a sub-task done yourself; the tracker sets status.
   If any `--wait` times out or stalls, read the agent before re-sending: a timeout does not prove the prompt was not delivered.
   **Waiting on helpers (pi).** Nothing wakes you when a helper finishes, so helpers push every reply to you as a message
   starting `[<p>-<role>]`; treat it as that helper's reply, not the user's. Send helper commands without `--wait` (or with a
   short one) and end your turn; never sit in a polling loop. Before telling the user you are waiting on a helper, run
   `herdr agent get <p>-<role>`: if it is `idle`/`done`, read its reply (`herdr agent read <p>-<role> --source recent-unwrapped --lines 80`) and act on it.
   A helper whose last words say its subagents are still running is not done: wait for its push. If it stays like that for
   10+ minutes, prompt it: `Check bg_wait on your subagents and push your reply when they finish.`
   For long agent replies, ask the agent to write them to a Markdown file and reply with the path.
   **After a compaction** (your context was summarised), re-read this file and the status board before acting.
   **Slack links:** each workspace is its own MCP server named `slack-<workspace>`, the link's subdomain
   (`intentivworkspace.slack.com` → `slack-intentivworkspace`); use that server's tools to read it. If it is missing or not signed in,
   ask the user to run `pi-slack <workspace>` (adds and signs in), then `/reload` yourself. Never read Slack through Notion's connector.
   Before reading a screenshot, shrink it (`sips -Z 1200 <img> --out /tmp/<name>-1200.png`) and read the copy.
**CI/CD after merge.** Messages that arrive in your input starting with `CICD` come from the pr agent, not the user.
   - `CICD PASS` → tracker: `update <sub-task URL> merged, CI/CD green: <runs>`; show it on the status board (`cicd` line).
   - `CICD FAIL` → **analyse first**: read the failed log (`gh run view <id> --log-failed`) and the merged diff, then classify:
     | Cause | Who works on it |
     |---|---|
     | app code or tests (backend, frontend, database) | coder → its area specialist, then tester → reviewer → pr |
     | infra, Terraform, Docker, workflow YAML, deploy config | coder → `devops` specialist, then tester → reviewer → pr |
     | flaky or transient (network, rate limit, runner) on CI or dev | re-run once yourself (`gh run rerun <id> --failed`) and watch again; a second failure is real |
     | secrets, permissions, quotas, expired credentials, anything prod | the user: add it to the "Decisions needed" batch |
     Tracker: `update <sub-task URL> CI/CD failed after merge: <cause>` (status back to In Progress). Then run the normal loop on
     a new branch for the fix (code → test → review → pr → the user's PR gate), and `watch` the fix PR too.
   - `CICD TIMEOUT` or `SKIPPED` → tell the user in the next status board; do not act on it.
   Status board: add a line `cicd       <PR>: watching | green | FAILED → <who is fixing>` while any watch is open.
5. When everything is done, tell the user the final tracker status, and ask before closing the tabs you created (`architect` to `researcher`).
   **Worktree cleanup** (only when `WT` is a worktree under `$REPO-wt/`, not the user's main checkout): only when every PR of the task is merged and CI/CD is green, and `git -C "$WT" status`
   is clean with nothing unpushed, ask: "Remove worktree `$WT` and workspace `$REPO · <p>`?" On yes:
   `herdr worktree remove --workspace <wt workspace>` (never `--force`). On "keep", leave it. Never delete a worktree with
   uncommitted or unpushed work.

# Herdr

Herdr organizes terminals into workspaces, tabs, and panes, recognizes coding agents running inside panes, and exposes the current session through the `herdr` CLI.

Before issuing any control command, verify that this agent is running inside a Herdr-managed pane:

```bash
test "${HERDR_ENV:-}" = 1
```

If the check fails, say that you are not running inside Herdr and stop. Do not inspect or control the focused Herdr session from outside Herdr.

When the check passes, the `herdr` binary in `PATH` talks to the current session. Use it to inspect neighboring work, create terminal layout, start agents and commands, read output, and wait for state changes.

## Learn the current CLI

The installed binary is the authority for command syntax. Start with:

```bash
herdr --help
```

Then print the relevant command group by running the group without a subcommand:

```bash
herdr agent
herdr pane
herdr workspace
herdr tab
herdr worktree
herdr terminal
herdr notification
herdr integration
herdr session
herdr machine
```

Do not run bare `herdr` for discovery; it launches or attaches the TUI. Do not probe a mutating nested command by omitting arguments. Commands such as `herdr workspace create` are valid with defaults and will execute.

Most control commands return JSON. Read identifiers and state from those responses instead of predicting them.

## Understand layout, panes, and agents

Choose the primitive that matches the job:

- Workspace, tab, and pane topology organize terminal locations.
- Pane commands control raw terminals, shells, tests, servers, input, and output.
- Agent commands control the recognized coding agent currently occupying a pane.

A pane exists whether or not it contains an agent. `agent start` requires an existing available shell pane and never creates, splits, or moves layout. Use pane commands for ordinary processes. Use agent commands when Herdr must validate agent identity or interpret `idle`, `working`, `blocked`, `done`, and `unknown` lifecycle states.

Agent commands accept either a unique live agent name or the pane ID currently hosting that agent. They do not accept terminal IDs or bare agent-kind labels. Names must match `[a-z][a-z0-9_-]{0,31}` and be unique among live agents. A name follows the current pane occupant and is cleared when that agent exits, is released, or is replaced.

`idle` and `done` both mean the agent is ready for input. The CLI/API uses the server's seen state to distinguish them; explicit focus commands mark the target seen, while reads do not. Each TUI client tracks viewed completions independently, so its Done badge can differ from the CLI or another client's badge. `blocked` means Herdr recognized an approval or question UI. `unknown` means an agent is present but Herdr cannot classify it confidently; it does not prove completion.

## Use IDs and caller context

Public IDs are opaque stable handles:

- workspace: `w1`
- tab: `w1:t1`
- pane: `w1:p1`

Closed tab and pane IDs are not reused. A pane moved into another workspace receives a new workspace-qualified pane ID. After `pane move`, continue with `.result.move_result.pane.pane_id` or the live agent name. The old value is reported as `.result.move_result.previous_pane_id`; only the moved process's inherited caller context keeps resolving that old ID, so do not use it as a general agent target.

Herdr injects the caller's context into each managed pane:

```bash
printf '%s\n' "$HERDR_WORKSPACE_ID" "$HERDR_TAB_ID" "$HERDR_PANE_ID"
```

Prefer `--current` when a pane command should target the calling pane. An omitted `pane split` target uses the calling pane when `HERDR_PANE_ID` is available, otherwise the focused pane. Other commands may use the UI-focused pane, which can belong to the user or another client.

Discover live state with:

```bash
herdr workspace list
herdr tab list --workspace "$HERDR_WORKSPACE_ID"
herdr pane current --current
herdr pane list --workspace "$HERDR_WORKSPACE_ID"
herdr agent list
```

Creation responses expose the IDs to use next. `workspace create` returns `.result.workspace`, `.result.tab`, and `.result.root_pane`. `tab create` returns `.result.tab` and `.result.root_pane`. `pane split` returns the new pane as `.result.pane`.

IDs and live agent names are scoped to one server. Two saved SSH machines can both have `w1:p1` or an agent named `reviewer`. Selecting a machine in the TUI does not retarget commands running in your pane: without `--machine`, they still use the inherited session and socket context.

To control a saved SSH machine, use the same global prefix for discovery and every later command:

```bash
herdr --machine <label-or-id> agent list
herdr --machine <label-or-id> pane list
herdr --machine <label-or-id> agent prompt <remote-agent-name> "Reply with your current status." --wait --timeout 120000
```

The selector must be an enabled saved profile ID or a unique, case-sensitive label, not an arbitrary SSH hostname. Commands use that profile's remote session without an open TUI. Do not combine `--machine` with `--session` or `--remote`. Discover IDs on that machine; inherited local IDs and `--current` do not identify remote panes.

Both installations must support machine API forwarding, and the remote server must already be running and API-compatible. Forwarding never installs, starts, or restarts a server and never falls back to Local. Local configuration, session management, installation commands, and interactive attachment are not forwarded. Remote worktree paths must be absolute, `~`, or start with `~/`; plugin link paths must be absolute. A connection failure does not prove a mutation was not applied: inspect remote state before retrying.

`herdr machine list` lists saved connection profiles, not a cross-machine pane inventory; add `--json` for scripts. Only add, remove, enable, or disable profiles when the user asks. Removing a profile disconnects the client but does not stop remote sessions. Adding a machine uses the remote default session unless `--remote-session` is explicitly supplied. Setup asks before stopping an incompatible server and defaults to No; do not approve replacement without the user's consent. Experimental handoff is not part of `machine add`.

## Start and coordinate an agent

Default to a sibling pane in the current tab and the current working directory. Do not create a workspace, tab, worktree, or different cwd unless the user explicitly requests that topology or location.

Honor a direction requested by the user. Otherwise inspect the caller pane:

```bash
herdr pane layout --pane "$HERDR_PANE_ID"
```

Split a wide pane to the right and a narrow or tall pane down. Avoid repeated same-direction splits that create unusably narrow columns or short rows. Keep the user's focus in the calling pane and explicitly preserve the caller's working directory:

```bash
herdr pane split --current --direction right --cwd "$PWD" --no-focus
```

Replace `right` with `down` when appropriate. Read the new pane ID from `.result.pane.pane_id`.

An available shell pane must be at its interactive prompt, with the shell itself in the foreground and no foreground command, editor, or agent running. Start a supported agent in that pane with a useful unique name:

```bash
herdr agent start reviewer --kind codex --pane <returned-pane-id>
```

Use the kind requested by the user. Run `herdr agent` to inspect the installed kind list and options. Pass native agent arguments only after `--`:

```bash
herdr agent start reviewer --kind codex --pane <returned-pane-id> -- <agent-args...>
```

A successful `agent start` returns only after Herdr detects the expected agent in the same pane and considers it ready for interactive input. If the agent is blocked during startup, the command returns `agent_not_ready` immediately but keeps the name available for `agent read` and `agent send-keys`. Wait until the agent becomes idle before prompting it. Startup defaults to a 30-second timeout.

Submit work through the agent surface:

```bash
herdr agent prompt reviewer "Review the current diff and report only actionable findings." --wait --timeout 120000
```

`agent prompt` honors the pane's live bracketed-paste mode and sends text followed by encoded Enter as one ordered submission. It reports successful submission only after both have been written; that alone does not prove the agent started a turn. For Codex on Windows, Herdr sends a paste boundary before Enter so submission does not depend on prompt size. It rejects an agent already waiting at an approval or question dialog with `agent_blocked` before sending any input. Inspect the blocked UI and ask the user before answering it. For normal agent work, `--wait` is enough: it waits for the first settled `idle`, `done`, or `blocked` state. Do not repeat those defaults with `--until`.

With `--wait`, a prompt sent from a non-working state must produce observed `working` or `blocked` activity. After submission, Herdr waits up to five seconds for that activity; unrelated `idle`, `done`, or session changes do not satisfy this gate. It returns `agent_prompt_stalled` if no activity is observed, or `timeout` if the caller's timeout expires first. The caller timeout includes submission time. Without a timeout, the settled-state wait is indefinite after activity is observed. This wait tracks lifecycle state, not an individual turn; if the agent is already working, completion of the active turn may satisfy it.

Use `--until` only for a state-specific workflow, such as waiting for an already-running agent to request input:

```bash
herdr agent wait reviewer --until blocked --timeout 120000
```

Without `--until`, standalone `agent wait` uses the same settled-state defaults as `agent prompt --wait`.

Use logical keys for interactive agent UI controls:

```bash
herdr agent send-keys reviewer esc
herdr agent send-keys reviewer ctrl+c
```

Herdr validates all keys before writing any bytes. Read the result through the resolved agent:

```bash
herdr agent get reviewer
herdr agent read reviewer --source recent-unwrapped --lines 120
```

If a wait fails or returns `blocked`, inspect `agent get` and `agent read` before deciding what input to send. A timeout or stalled response does not prove the prompt was never delivered; do not blindly submit it again. Use the pane surface only when raw terminal control is intentional.

## Run an ordinary command in another pane

Create a sibling pane with the same geometry rule, preserve the caller's working directory, and keep user focus unchanged:

```bash
herdr pane split --current --direction right --cwd "$PWD" --no-focus
```

Read the new pane ID from `.result.pane.pane_id`, then run and inspect the command:

```bash
herdr pane run <returned-pane-id> "just test"
herdr pane wait-output <returned-pane-id> --match "test result" --timeout 120000
herdr pane read <returned-pane-id> --source recent-unwrapped --lines 120
```

`pane run` atomically sends command text and Enter. `pane wait-output` searches the selected snapshot immediately, so output that already exists can match. Use `--match <text>` for a literal substring or `--regex <pattern>` for a Rust regular expression. Omitting `--timeout` allows an indefinite wait.

Use the read source that matches the task:

- `visible`: the currently rendered viewport.
- `recent`: recent rendered output, including soft wraps.
- `recent-unwrapped`: recent output with soft wraps joined; prefer it for logs and transcripts.
- `detection`: the plain-text bottom-buffer snapshot used for agent detection.

Use `--format ansi` when colors and terminal styling are evidence. Otherwise use text.

`--lines` asks Herdr for more rows from the pane's available screen and host scrollback. Alternate-screen rows do not enter ordinary host scrollback. For supported idle agents, Herdr can collect application-owned history and restore the viewport afterward, but not every application or response can be recovered this way.

If a larger recent read still does not reveal the completed response, ask the agent to write it as Markdown in a temporary directory and reply only with the file path, then read that file on the same machine. Use this only as a fallback; do not request file output in the initial prompt.

## Safety and coordination rules

- Use `--no-focus` for background work unless the user asked to switch context.
- Use `--current`, an explicit pane ID, or a unique agent name. Do not rely on another client's focused pane.
- Parse IDs from JSON responses. Do not derive them from sidebar order or examples.
- Do not close workspaces, tabs, panes, or sessions you did not create unless the user explicitly asked. `workspace close --group` closes the primary workspace and its linked worktree workspaces; never add it merely to bypass `workspace_group_close_required`.
- Use `--trust-repository` only after the user has verified the repository. It grants per-request Git trust; it is not a routine retry for a failed worktree command.
- Client and server versions can differ after an update. Check `herdr status` before relying on new server features. A missing method is not permission to stop or upgrade a server.
- Never run `herdr server stop` from an active session unless the user explicitly intends to stop the server and its pane processes.
- Never kill the main Herdr process. Use named test sessions for experiments that need an isolated server.
- CLI server errors are JSON on stderr with exit status 1. CLI syntax errors exit with status 2.
