# Raw Memories

## 019ec0b2-7e8c-7000-9177-f1b0414c3865
updated_at: 1781350438
## xpert Extension Location & Architecture
- Path: `pi-agent-data/agent/extensions/xpert/index.ts` (1558 lines after changes)
- Package config: `pi-agent-data/agent/extensions/xpert/package.json` with `{ "omp": { "extensions": ["./index.ts"] } }`
- Extension is TypeScript loaded directly by OMP runtime (no build step)
- No TypeScript compiler available in project; `npx tsc --noEmit` fails (not installed)

## New Commands Added to /xpert
- `/xpert switch <team-id>` — Exclusive activation: disables ALL custom agents across ALL teams (154 total), enables only the specified team's agents. Shows summary: "Disabled X agents, enabled Y agents for this team"
- `/xpert active` — Shows active agents grouped by team with model assignments and totals
- Interactive menu updated with: 🔄 Switch Team (Exclusive) and ✅ Active Teams options

## Agent Spawning Pitfalls
- `infra-cloud-architect` agent was disabled in settings and could not be spawned
- Available agents when infra team disabled: lang-python-pro, meta-agent-organizer, meta-codebase-orchestrator, meta-context-manager, meta-knowledge-synthesizer, meta-multi-agent
- `history://CloudArchitect` returns error: "Unknown agent: CloudArchitect, Known agents: Main" — must use exact agent name format
- `artifact://CloudArchitect` returns error: "artifact:// ID must be numeric" — requires numeric ID, not string name

## DevOps & Shipping Team Agents (8 total)
- infra-devops-engineer (glm-5.1:cloud)
- infra-docker-expert (qwen3-coder-next:cloud)
- infra-terraform-engineer (qwen3-coder-next:cloud)
- infra-terragrunt-expert (qwen3-coder-next:cloud)
- infra-kubernetes-specialist (glm-5.1:cloud)
- infra-sre-engineer (glm-5.1:cloud)
- infra-cloud-architect (kimi-k2.6)
- infra-deployment-engineer (glm-5.1:cloud)

## Workspace Context
- NixOS flake-based configuration repo
- Hosts: ares, apollo, dionysus, janus, vega
- Modules: profiles, system, desktop, services, VMs
- apollo-config/ contains networking, storage, monitoring, authentik configs

## 019ec0ac-918f-7000-ae61-f4fb64744968
updated_at: 1781349376
OMP config file pi-agent-data/agent/models.yml must use valid YAML syntax, not TOML. The file had been written with TOML conventions causing 'YAML Parse error: Unexpected token' on startup. Specific conversions required:
- TOML section headers like [models.deepseek-v4-pro] → nested YAML objects under models: key
- TOML assignments like key = "value" → YAML key: "value"
- TOML arrays like strengths = ["a", "b"] → YAML list with - prefix items
- [roles] section similarly converted to YAML mapping
Pitfall: It's easy to accidentally write TOML syntax in .yml config files. Validate YAML structure after edits.

## 019ec08d-6dce-7000-9e1a-f404e7928185
updated_at: 1781348988
OMP Model Tier Routing Architecture:
- Tiers: Frontier (deepseek-v4-pro, kimi), Balanced (qwen3-coder, glm-5), Fast (devstral-small, smol), Multimodal (gemini, vl)
- Model tier assignment lives in role-map.yml mapping agent names to model tiers
- agent-model-display extension (index.ts) tracks agent spawn events and displays model tier info with emojis and formatted model names

Subagent Ecosystem:
- voltagent-subagents repo (VoltAgent/awesome-claude-code-subagents) provides ~150+ specialized agents across dev/lang/infra/qual/data/dx/spec/biz/meta/res categories
- composio-skills repo provides skills like mcp-builder, skill-creator, webapp-testing, etc.
- Custom PhD research agents and custom skills (nixify, academic-writing, literature-search, style-guard, literature-retrieval) added locally

Architectural Question (unresolved): Whether to implement intelligent model routing by having the main model delegate to specialized subagents on cheap/fast models rather than performing tasks directly. Example: instead of main model reading a file, it spawns a 'file-reading agent' running on devstral-small. This would optimize cost and latency for routine operations but adds orchestration overhead and context-passing complexity.

Key files examined: pi-agent-data/docs/model-tier-routing.md, pi-agent-data/agent/manifest.yml, pi-agent-data/agent/role-map.yml, pi-agent-data/agent/extensions/agent-model-display/index.ts

## 019ec05b-e192-7000-bf7d-e27fb3a2416f
updated_at: 1781346813
## NixOS Ares Host Configuration

### Hyprland Config Error
- `hyprland.lua:44` has unknown config key `crolling.follow_debounce_ms` — likely a typo for `scrolling` or should be removed entirely.

### Auto-Launch Hyprland After Disk Decryption
- Current flow: decrypt disk → login at tty1 → Hyprland auto-starts. User wants: decrypt disk → hyprlock login screen → Hyprland (skip tty1 login).
- SDDM is currently the display manager (`modules/desktop/display-manager.nix`) with `defaultSession = "hyprland"` for non-KDE environments.
- Plan: use hyprlock as the login/lock screen, auto-start Hyprland session without requiring tty1 login.

### Hyprlock Design Requirements
- Background: blurred version of configured wallpaper (not solid color).
- Profile photo: must be circular — crop rectangular source image to circle.
- Design inspiration: macOS login screens, professional minimalistic styled login screens with photos.
- Hyprlock config at `home/hyprland/hyprlock.nix`.

### Config File Locations
- Host config: `hosts/ares/configuration.nix`
- Hyprland module: `modules/desktop/hyprland.nix`
- Display manager module: `modules/desktop/display-manager.nix`
- Home hyprland: `home/hyprland/hyprland.nix`
- Home hyprlock: `home/hyprland/hyprlock.nix`
- User: `jpolo`

## OMP Extension System

### Critical: ExtensionCommandContext vs ExtensionAPI
- Commands receive `ExtensionCommandContext`, NOT `ExtensionAPI` (which is only the base interface for events).
- ExtensionCommandContext provides much richer APIs than ExtensionAPI.

### Available ExtensionCommandContext APIs
- `ctx.getContextUsage()` → token usage info (tokens, contextWindow)
- `ctx.ui.select(title, options)` → selection dialog
- `ctx.ui.input(title, placeholder)` → input dialog
- `ctx.ui.confirm(title, message)` → confirmation dialog
- `ctx.ui.editor(title, prefill)` → multi-line editor
- `ctx.ui.notify(message, type)` → notifications
- `ctx.model` → current model info
- `ctx.modelRegistry` → model registry
- `ctx.sessionManager.getEntries()` → session history
- `ctx.compact()` → compact session

### Extension API Functions
- `pi.registerCommand(name, { handler: async (args, ctx) => {} })` → register slash command
- `pi.on(event, handler)` → event listeners (agent_start, agent_end, tool_execution_start, tool_execution_end, message_end, etc.)
- `pi.setModel({ id })` → switch models

### What Is NOT Available
- No `ctx.callLLM()` — cannot directly call LLM from extensions
- No task execution/pause/resume system

### Created Extensions
- `/tokens` — `extensions/tokens/index.ts` — uses ctx.getContextUsage(), pi.on('message_end')
- `/activity` — `extensions/activity/index.ts` — uses pi.on('agent_*'), pi.on('tool_*'), ctx.ui.editor()
- `/model` — `extensions/model-switcher/index.ts` — uses pi.setModel(), ctx.model, ctx.getContextUsage()
- Config at `~/.config/omp/config.yml` with extension paths

## 019ec047-fc79-7000-a030-46ff1cf4c997
updated_at: 1781343009
## OMP Docker Sandbox Wrapper Pattern

### Architecture
- Two commands: `omp` (standard mode, direct host execution) and `pp` (sandbox mode, Docker-isolated)
- Sandbox uses `oven/bun:alpine` as default Docker image (~100MB)
- Workspace directory mounted at `/workspace:rw` inside container
- `~/.omp` mounted at `/root/.omp:rw` for session/config persistence across runs

### Key Environment Variables
- `PI_SANDBOX_IMAGE`: Override default Docker image
- `PI_EXTRA_MOUNTS`: Comma-separated extra mounts in `host:container` format (e.g., `/home/user/.ssh:/root/.ssh,/data:/data`)
- API keys passed through automatically: ANTHROPIC_API_KEY, OPENAI_API_KEY, GEMINI_API_KEY, OLLAMA_API_KEY, GROQ_API_KEY, XAI_API_KEY, OPENROUTER_API_KEY, COPILOT_GITHUB_TOKEN

### Nix Module Pattern
- Wrapper script defined as `pkgs.writeShellApplication` or similar in `home/programs/omp-wrapper.nix`
- Exports two packages: `omp.omp` and `omp.pp`
- Shell aliases: `pi = omp`, `pp = omp-sandbox`
- Installed via `home/programs/ai-tools.nix`

### Docker Run Pattern
```
docker run --rm -it \
  -v "$WORKSPACE:/workspace:rw" \
  -v "$HOME/.omp:/root/.omp:rw" \
  [extra mounts from PI_EXTRA_MOUNTS] \
  -e API_KEY_VARS \
  -e PI_CODING_AGENT_DIR=/root/.omp/agent \
  -w /workspace \
  --name omp-$$ \
  $IMAGE \
  sh -c "bun x --bun @oh-my-pi/pi-coding-agent \"\$@\"" -- "$@"
```

### Limitations Observed
- Mid-conversation mount changes require restarting the container (Docker doesn't support adding mounts to running containers); PI_EXTRA_MOUNTS must be set before launch
- The `read` tool on Nix derivations (store paths) may fail with 'doesn't represent an absolute path' errors; this is a Nix store limitation, not a script bug
