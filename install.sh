#!/usr/bin/env bash
# Links dotfiles into place. Existing real files are kept as <path>.bak.
set -euo pipefail
D="$(cd "$(dirname "$0")" && pwd)"

link() { # link <repo path> <target>
  mkdir -p "$(dirname "$2")"
  if [ -e "$2" ] && [ ! -L "$2" ]; then mv "$2" "$2.bak"; echo "backed up $2 -> $2.bak"; fi
  ln -sfn "$D/$1" "$2"
  echo "linked $2"
}

link herdr/config.toml ~/.config/herdr/config.toml
link herdr-nvim/config.toml ~/.config/herdr-nvim/config.toml
link nvim              ~/.config/nvim
link harness           ~/.claude/skills/harness
link claude/CLAUDE.md   ~/.claude/CLAUDE.md
link herdr/plugins/hhdebb.herdr-radar.toml ~/.config/herdr/plugins/config/hhdebb.herdr-radar/config.toml
link herdr/plugins/persiyanov.reviewr.toml ~/.config/herdr/plugins/config/persiyanov.reviewr/config.toml
link harness/agents     ~/.claude/agents
link harness-pi         ~/.pi/agent/skills/harness-pi   # pi copy of the harness
link harness-pi/agents  ~/.pi/agent/agents/harness-pi
link bin/gh             ~/bin/gh   # per-repo GitHub account via `git config github.user`

if command -v claude >/dev/null; then
  claude plugin list 2>/dev/null | grep -q engineering@knowledge-work-plugins || {
    claude plugin marketplace add anthropics/knowledge-work-plugins
    claude plugin install engineering@knowledge-work-plugins
  }
  claude plugin list 2>/dev/null | grep -q ponytail@ponytail || {
    claude plugin marketplace add DietrichGebert/ponytail
    claude plugin install ponytail@ponytail
  }
  claude plugin list 2>/dev/null | grep -q cloudflare@cloudflare || {
    claude plugin marketplace add cloudflare/skills
    claude plugin install cloudflare@cloudflare
  }
  # marketplaces harness-pi links skills from (no plugin install needed)
  for m in cathrynlavery/diagram-design pbakaus/impeccable anthropics/claude-plugins-official; do
    [ -d ~/.claude/plugins/marketplaces/"${m#*/}" ] || claude plugin marketplace add "$m"
  done
else
  echo "claude not installed: skipping engineering, ponytail and cloudflare plugins"
fi

# harness-pi skills: links into this machine's Claude plugin folders (gitignored: paths differ per machine)
M=~/.claude/plugins/marketplaces
mkdir -p "$D/harness-pi/skills"
while read -r name target; do
  if [ -e "$M/$target" ]; then ln -sfn "$M/$target" "$D/harness-pi/skills/$name"
  else echo "harness-pi: missing $M/$target (skill $name)"; fi
done <<'SKILLS'
architecture     knowledge-work-plugins/engineering/skills/architecture
code-review      knowledge-work-plugins/engineering/skills/code-review
debug            knowledge-work-plugins/engineering/skills/debug
deploy-checklist knowledge-work-plugins/engineering/skills/deploy-checklist
system-design    knowledge-work-plugins/engineering/skills/system-design
testing-strategy knowledge-work-plugins/engineering/skills/testing-strategy
cloudflare       cloudflare/skills
diagram-design   diagram-design/skills/diagram-design
frontend-design  claude-plugins-official/plugins/frontend-design/skills/frontend-design
impeccable       impeccable/.pi/skills/impeccable
ponytail         ponytail/skills/ponytail
SKILLS

# pi MCP servers for harness-pi (other servers kept): Notion for the tracker, Slack for reading threads.
# Slack only accepts registered apps, so this reuses the client the Claude Slack plugin registers.
# Sign in once each: pi mcp login notion; pi mcp login slack
mkdir -p ~/.pi/agent
python3 - <<'PY'
import json, os
p = os.path.expanduser("~/.pi/agent/mcp.json")
d = json.load(open(p)) if os.path.exists(p) else {}
s = d.setdefault("mcpServers", {})
s.setdefault("notion", {"url": "https://mcp.notion.com/mcp"})
s.setdefault("slack", {"url": "https://mcp.slack.com/mcp",
                       "oauth": {"clientId": "1601185624273.8899143856786", "callbackPort": 3118}})
json.dump(d, open(p, "w"), indent=2)
print("updated ~/.pi/agent/mcp.json (notion, slack)")
PY

# pi settings harness-pi needs (other keys kept): linked skills, scrollable panes, summarise context at 200k of 1M
mkdir -p ~/.pi/agent
python3 - <<'PY'
import json, os
p = os.path.expanduser("~/.pi/agent/settings.json")
s = json.load(open(p)) if os.path.exists(p) else {}
skills = s.setdefault("skills", [])
if "~/.pi/agent/skills/harness-pi/skills" not in skills:
    skills.append("~/.pi/agent/skills/harness-pi/skills")
s["tuiMode"] = "regular"
mo = s.setdefault("compaction", {}).setdefault("modelOverrides", {})
for m in ("anthropic/claude-opus-5-5", "anthropic/claude-sonnet-5-5"):
    mo.setdefault(m, {})["reserveTokens"] = 800000
json.dump(s, open(p, "w"), indent=2)
print("updated ~/.pi/agent/settings.json")
PY
# pi: 1-hour prompt cache, so idle harness agents don't re-send their whole context
grep -q PI_CACHE_RETENTION ~/.zshrc 2>/dev/null || { echo 'export PI_CACHE_RETENTION=long  # pi 1-hour prompt cache (harness-pi)' >> ~/.zshrc; echo "added PI_CACHE_RETENTION to ~/.zshrc"; }

command -v zoe >/dev/null || { command -v brew >/dev/null && brew install furkankly/tap/zoetrope; }

if command -v herdr >/dev/null; then
  herdr integration install claude >/dev/null   # session ids per pane, for zoetrope
  grep -q furkankly.zoetrope ~/.config/herdr/plugins.json 2>/dev/null || herdr plugin install furkankly/zoetrope/herdr-plugin --yes
  # its key (prefix+shift+z) is already in herdr/config.toml
  # herdr-radar: readable agent sidebar (its blocks are already in herdr/config.toml; font + Ghostty map need the action)
  grep -q hhdebb.herdr-radar ~/.config/herdr/plugins.json 2>/dev/null || {
    herdr plugin install hhdebb/herdr-radar --yes
    herdr plugin action invoke install-font --plugin hhdebb.herdr-radar
  }
  # reviewr (diff review pane, key prefix+d in herdr/config.toml) needs herdr >= 0.9.3
  hv=$(herdr --version | awk '{print $2}')
  if [ "$(printf '%s\n0.9.3\n' "$hv" | sort -V | head -1)" = "0.9.3" ]; then
    grep -q persiyanov.reviewr ~/.config/herdr/plugins.json 2>/dev/null || herdr plugin install persiyanov/herdr-reviewr --yes
  else
    echo "herdr $hv < 0.9.3: skipping reviewr (brew upgrade herdr, restart herdr, rerun)"
  fi
  grep -q chmarax.herdr-nvim ~/.config/herdr/plugins.json 2>/dev/null || herdr plugin install ChmaraX/herdr-nvim
else
  echo "herdr not installed: brew install herdr, then rerun"
fi
