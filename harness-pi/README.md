# harness-pi

A copy of the Claude Code harness (`../harness`) that runs every agent in [pi](https://pi.dev) on
`anthropic/claude-opus-5-5`. Same tabs, gates, roles and status board; the Claude harness is untouched and both can run at once.

Start it from a pi session inside herdr: `/skill:harness-pi <task>`.

## What differs from the Claude harness

| Piece | Claude harness | harness-pi |
|---|---|---|
| Agents | `herdr agent start --kind claude` | `--kind pi -- --model anthropic/claude-opus-5-5` (tracker and pr: `claude-sonnet-5-5`) |
| Coder's area specialists | Claude Code subagents (`agents/` → `~/.claude/agents`) | pi-subagents agents (`agents/` → `~/.pi/agent/agents/harness-pi`), resumed by run id |
| Researcher | WebSearch / WebFetch, deep-research | pi-web-access (`web_search`, `fetch_content`), builtin `researcher` + `evidence-auditor` subagents |
| Reviewer | built-in `/code-review`, `/security-review` | the same through `claude -p`; falls back to the `code-review` skill and vendored senior-security |
| Tester browser QA | Claude in Chrome | headless Playwright |
| Tracker (Notion) | Notion plugin MCP | pi's built-in MCP with the Notion server |
| Slack | Slack plugin MCP | one pi MCP server per workspace, `slack-<workspace>`: add with `pi-slack <workspace>` (signs in; reuses the Claude Slack app's client ID) |
| Skills | Claude plugins | the same skill folders, linked in `skills/`; `vendor/` is shared with `../harness` |
| Permission prompts | auto mode | none: the role rules are the only guard |
| Watching specialists | zoetrope (`ctrl+b shift+z`) | the coder pane: `/subagents-fleet`, `Enter` or `H` on a specialist opens it in a herdr split (zoetrope can't read pi) |

## Setup (once)

```
brew upgrade pi-coding-agent              # pi-subagents needs pi >= 1.2
pi install npm:pi-subagents
pi install npm:pi-web-access
pi                                        # then /login → Anthropic, and add the Notion MCP server
./install.sh                              # links harness-pi + its agents, builds skills/ links for this machine, adds the Notion MCP and the settings below
```

Then open a new herdr tab (for the `~/.zshrc` change). `install.sh` sets, keeping your other settings:
- `"skills": ["~/.pi/agent/skills/harness-pi/skills"]`: pi stops looking inside a folder once it finds a `SKILL.md`, so
  without this it never finds the linked skills in `skills/` (ponytail, impeccable, frontend-design, …).
- `"tuiMode": "regular"`: fullscreen mode (the default) draws on the alternate screen, so herdr's `prefix+[` finds no scrollback.
- `compaction.modelOverrides` `reserveTokens: 800000` for Opus and Sonnet 5.5: summarise at 200k of the 1M window. Unsummarised
  agents grew to 300–577k tokens, which made every reply slower and every cache refill expensive.
- `export PI_CACHE_RETENTION=long` in `~/.zshrc`: a 1-hour prompt cache. Agents sit idle 5–60 minutes between steps, and a
  5-minute cache made each wake-up re-send the whole context (about a third of past spend).
