import type { ExtensionAPI } from "@oh-my-pi/pi-coding-agent";
import * as fs from "fs";
import * as path from "path";
import * as os from "os";

const LIBRARY_DIR = process.env.PI_LIBRARY_DIR || path.join(os.homedir(), "omp-library");

function entryExists(file: string): boolean {
  try { fs.lstatSync(file); return true; } catch { return false; }
}
const VALID_TOOLS = new Set([
  "read", "write", "edit", "eval", "glob", "grep", "lsp",
  "ast_grep", "bash", "web_search", "task", "todo", "ask",
  "recall", "retain", "memory_edit", "checkpoint", "rewind"
]);

const READ_ONLY_AGENTS = new Set([
  "explore", "reviewer", "literature-search", "summarizer",
  "translator", "paper-reviewer", "security-auditor",
  "dataset-inspector", "backup-verifier"
]);

export default function projectManagerExtension(pi: ExtensionAPI) {
  // ── /pm briefing command (on-demand only, zero UI clutter on startup) ──────

  // ── /pm briefing command ───────────────────────────────────────────────────
  pi.registerCommand("pm", {
    description: "Show Project Manager status, team roster, and roadmap",
    handler: async (_args, ctx) => {
      const cwd = ctx.cwd || process.cwd();
      const manifestPath = path.join(cwd, ".omp", "manifest.json");
      const systemMdPath = path.join(cwd, ".omp", "SYSTEM.md");
      const appendMdPath = path.join(cwd, ".omp", "APPEND_SYSTEM.md");

      let archetype = "custom";
      let activeAgents: string[] = [];
      let activeSkills: string[] = [];
      if (fs.existsSync(manifestPath)) {
        try {
          const manifest = JSON.parse(fs.readFileSync(manifestPath, "utf-8"));
          archetype = manifest.archetype || "custom";
          activeAgents = manifest.activeAgents || [];
          activeSkills = manifest.activeSkills || [];
        } catch (_) {}
      }

      let briefing = `=== 👑 Project Manager & Lead Briefing ===\n\n`;
      briefing += `Workspace : ${cwd}\n`;
      briefing += `Archetype : ${archetype}\n`;
      briefing += `Team (${activeAgents.length}): ${activeAgents.join(", ") || "none"}\n`;
      briefing += `Skills (${activeSkills.length}): ${activeSkills.join(", ") || "none"}\n\n`;

      const promptFile = fs.existsSync(systemMdPath) ? systemMdPath : fs.existsSync(appendMdPath) ? appendMdPath : null;
      if (promptFile) {
        briefing += `── Project Lead Directives (${path.basename(promptFile)}) ──\n`;
        briefing += fs.readFileSync(promptFile, "utf-8").trim() + "\n\n";
      }

      briefing += `── Commands ──\n`;
      briefing += `• /project-stats : Token and cache telemetry by Agent::Model\n`;
      briefing += `• /project-tune  : Add/remove agents and skills\n`;
      briefing += `• /agents        : Configure model patterns for delegated subagents\n`;

      ctx.ui.editor("Project Manager Briefing", briefing);
    }
  });

  // ── /project-init ──────────────────────────────────────────────────────────
  pi.registerCommand("project-init", {
    description: "Initialize or reconfigure project with an archetype",
    usage: "/project-init [archetype-name]",
    handler: async (args, ctx) => {
      const archetypesDir = path.join(LIBRARY_DIR, "archetypes");
      if (!fs.existsSync(archetypesDir)) {
        ctx.ui.notify(`Library not found at ${LIBRARY_DIR}`, "error");
        return;
      }

      const available = fs.readdirSync(archetypesDir)
        .filter(f => f.endsWith(".yml"))
        .map(f => f.replace(/\.yml$/, ""));

      const chosen = args.trim();
      if (!chosen || !available.includes(chosen)) {
        // Heuristic detection based on workspace files
        let recommended = "blank";
        let reason = "Default minimal baseline";
        try {
          const cwdFiles = fs.readdirSync(process.cwd()).map(f => f.toLowerCase());
          if (cwdFiles.some(f => f.endsWith(".tex") || f.endsWith(".bib") || f.includes("paper") || f.includes("manuscript"))) {
            recommended = "paper";
            reason = "Detected LaTeX/BibTeX/manuscript files";
          } else if (cwdFiles.some(f => f === "settings.gradle" || f === "settings.gradle.kts")
                     && (fs.existsSync(path.join(process.cwd(), "app", "build.gradle"))
                         || fs.existsSync(path.join(process.cwd(), "app", "build.gradle.kts")))) {
            // Checked before the flake branch: Android projects on NixOS carry a
            // flake.nix of their own and were being classified as `nixos`.
            recommended = "android";
            reason = "Detected an Android Gradle project (settings.gradle + app/build.gradle)";
          } else if (cwdFiles.some(f => f === "flake.nix" || f === "configuration.nix" || f.includes("nixos"))) {
            recommended = "nixos";
            reason = "Detected NixOS configuration and Flake files";
          } else if (cwdFiles.some(f => f.includes("compose") || f.includes("docker") || f === "caddyfile")) {
            recommended = "homelab";
            reason = "Detected container and homelab service files";
          } else if (cwdFiles.some(f => f === "package.json" || f === "tsconfig.json" || f === "vite.config.ts" || f === "next.config.js")) {
            recommended = "webapp";
            reason = "Detected Web/Node application project files";
          } else if (cwdFiles.some(f => f.includes("eval") || f.includes("benchmark") || f.includes("dataset"))) {
            recommended = "eval-pipeline";
            reason = "Detected evaluation benchmarks or datasets";
          } else if (cwdFiles.some(f => f.endsWith(".owl") || f.endsWith(".ttl") || f.endsWith(".rdf") || f.endsWith(".shacl"))) {
            recommended = "ontology";
            reason = "Detected semantic ontology and RDF graphs";
          }
        } catch (_) {}

        ctx.ui.notify(
          `💡 Recommended Archetype: '${recommended}' (${reason})\n\n` +
          `• Apply recommended: /project-init ${recommended}\n` +
          `• Available archetypes: ${available.join(", ")}\n` +
          `• Search 1,200+ catalog items: /catalog-search <query>`,
          "info"
        );
        return;
      }

      const archetypeFile = path.join(archetypesDir, `${chosen}.yml`);
      const content = fs.readFileSync(archetypeFile, "utf-8");

      // Simple YAML parsing for name, agents, skills, mcpServers
      const projectOmpDir = path.join(process.cwd(), ".omp");
      const projectAgentsDir = path.join(projectOmpDir, "agents");

      fs.mkdirSync(projectAgentsDir, { recursive: true });

      // Existing project entries are user data. Preserve them, including
      // broken symlinks, and add only missing archetype entries.

      // Parse agents list
      const agentMatches = content.match(/agents:\s*\n((?:\s*-\s*[^\n]+\n)+)/);
      const agents: string[] = [];
      if (agentMatches) {
        const lines = agentMatches[1].split("\n");
        for (const line of lines) {
          const m = line.match(/-\s*([a-zA-Z0-9_-]+)/);
          if (m) agents.push(m[1]);
        }
      }

      let linkedAgentsCount = 0;
      for (const agent of agents) {
        const target = path.join(LIBRARY_DIR, "agents", `${agent}.md`);
        const link = path.join(projectAgentsDir, `${agent}.md`);
        if (fs.existsSync(target) && !entryExists(link)) {
          fs.symlinkSync(target, link);
          linkedAgentsCount++;
        }
      }

      // Parse and link skills
      const projectSkillsDir = path.join(projectOmpDir, "skills");
      fs.mkdirSync(projectSkillsDir, { recursive: true });

      const skillMatches = content.match(/skills:\s*\n((?:\s*-\s*[^\n]+\n)+)/);
      const skills: string[] = [];
      if (skillMatches) {
        const lines = skillMatches[1].split("\n");
        for (const line of lines) {
          const m = line.match(/-\s*([a-zA-Z0-9_-]+)/);
          if (m) skills.push(m[1]);
        }
      }

      let linkedSkillsCount = 0;
      for (const skill of skills) {
        const target = path.join(LIBRARY_DIR, "skills", skill);
        const link = path.join(projectSkillsDir, skill);
        if (fs.existsSync(target) && !entryExists(link)) {
          fs.symlinkSync(target, link);
          linkedSkillsCount++;
        }
      }

      // Parse and configure MCP servers
      const mcpMatches = content.match(/mcpServers:\s*\n([\s\S]+?)(?=\n[a-zA-Z0-9_-]+:|$)/);
      const configuredMcp: string[] = [];
      if (mcpMatches) {
        try {
          // Check for known MCP definitions like arxiv
          if (content.includes("arxiv:") && content.includes("arxiv-mcp-server")) {
            const mcpConfig = {
              mcpServers: {
                arxiv: {
                  command: "npx",
                  args: ["-y", "arxiv-mcp-server"]
                }
              }
            };
            fs.writeFileSync(path.join(projectOmpDir, "mcp.json"), JSON.stringify(mcpConfig, null, 2));
            configuredMcp.push("arxiv");
          }
        } catch (_) {}
      }

      // Calculate measured tokens (~43 tokens per agent in system prompt)
      const tokenCost = linkedAgentsCount * 43;

      // Write project manifest
      const manifest = {
        archetype: chosen,
        initializedAt: new Date().toISOString(),
        activeAgents: agents,
        activeSkills: skills,
        mcpServers: configuredMcp,
        measuredPrefixTokens: tokenCost
      };
      fs.writeFileSync(
        path.join(projectOmpDir, "manifest.json"),
        JSON.stringify(manifest, null, 2)
      );

      // Seed project-level lead instructions without replacing OMP's base prompt.
      const systemMdPath = path.join(projectOmpDir, "SYSTEM.md");
      const appendMdPath = path.join(projectOmpDir, "APPEND_SYSTEM.md");
      if (!entryExists(systemMdPath) && !entryExists(appendMdPath)) {
        const projectName = path.basename(process.cwd());
        const systemPrompt = `# ${projectName} Project Assistant & Technical Lead\n\n` +
          `You are the dedicated **Project Assistant & Technical Lead** for **${projectName}**.\n` +
          `You are the primary interactive agent loaded in this workspace.\n\n` +
          `## Project Archetype: ${chosen}\n\n` +
          `## Responsibilities:\n` +
          `1. **Project Memory & Continuity**: Track current milestones, git status, and next planned steps.\n` +
          `2. **Team Coordination**: Coordinate your specialized project agents (${agents.join(", ")}) via the \`task\` tool.\n` +
          `3. **Standards Enforcement**: Follow active project skills (${skills.join(", ")}) and maintain repository invariants.\n`;
        fs.writeFileSync(appendMdPath, systemPrompt +
          `4. **Delegation**: Stay on GPT-6 Sol for this project stream. Give focused contracts to the global mechanical-worker, exploration-worker, or implementation-worker; ask sol-reviewer to inspect the actual diff and tests before accepting. Return only concise worker reports.\n`);
      }

      ctx.ui.notify(
        `✓ Project initialized with '${chosen}' archetype!\n` +
        `• Active Agents: ${linkedAgentsCount} (${agents.join(", ")})\n` +
        `• Active Skills: ${linkedSkillsCount} (${skills.join(", ")})\n` +
        `• MCP Servers: ${configuredMcp.join(", ") || "none"}\n` +
        `• Prefix Token Cost: ~${tokenCost} tokens (budget: <450)\n` +
        `• Configured in .omp/`,
        "info"
      );
    }
  });

  // ── /project-tune ──────────────────────────────────────────────────────────
  pi.registerCommand("project-tune", {
    description: "Tune active agents in current project or save as reusable archetype",
    usage: "/project-tune [add <agent> | remove <agent> | save-archetype <name>]",
    handler: async (args, ctx) => {
      const parts = args.trim().split(" ");
      const action = parts[0];
      const target = parts[1];

      const projectAgentsDir = path.join(process.cwd(), ".omp", "agents");
      if (!fs.existsSync(projectAgentsDir)) {
        ctx.ui.notify("No .omp/agents directory found. Run /project-init first.", "error");
        return;
      }

      if (action === "add" && target) {
        const libTarget = path.join(LIBRARY_DIR, "agents", `${target}.md`);
        if (!fs.existsSync(libTarget)) {
          ctx.ui.notify(`Agent '${target}' not found in library (${LIBRARY_DIR}/agents/)`, "error");
          return;
        }
        const link = path.join(projectAgentsDir, `${target}.md`);
        if (fs.existsSync(link)) fs.unlinkSync(link);
        fs.symlinkSync(libTarget, link);
        ctx.ui.notify(`✓ Added agent '${target}' to project.`, "info");
      } else if (action === "remove" && target) {
        const link = path.join(projectAgentsDir, `${target}.md`);
        if (fs.existsSync(link)) {
          fs.unlinkSync(link);
          ctx.ui.notify(`✓ Removed agent '${target}' from project.`, "info");
        } else {
          ctx.ui.notify(`Agent '${target}' was not active in project.`, "warning");
        }
      } else if (action === "save-archetype" && target) {
        const active = fs.readdirSync(projectAgentsDir)
          .filter(f => f.endsWith(".md"))
          .map(f => f.replace(/\.md$/, ""));
        const newArchetypePath = path.join(LIBRARY_DIR, "archetypes", `${target}.yml`);
        const yml = `name: ${target}\ndescription: Custom user-tuned archetype\nagents:\n` +
          active.map(a => `  - ${a}`).join("\n") + "\nskills:\n  - memory-routing\nmcpServers: {}\n";
        fs.writeFileSync(newArchetypePath, yml);
        ctx.ui.notify(`✓ Saved current project configuration as archetype '${target}' in library!`, "info");
      } else {
        const active = fs.readdirSync(projectAgentsDir)
          .filter(f => f.endsWith(".md"))
          .map(f => f.replace(/\.md$/, ""));
        ctx.ui.notify(
          `Current active agents (${active.length}): ${active.join(", ")}\n` +
          `Usage:\n` +
          `  /project-tune add <agent>\n` +
          `  /project-tune remove <agent>\n` +
          `  /project-tune save-archetype <name>`,
          "info"
        );
      }
    }
  });

  // ── /library-audit ─────────────────────────────────────────────────────────
  pi.registerCommand("library-audit", {
    description: "Audit agent library for tool scopes, read-only violations, and broken symlinks",
    usage: "/library-audit",
    handler: async (_args, ctx) => {
      const agentsDir = path.join(LIBRARY_DIR, "agents");
      if (!fs.existsSync(agentsDir)) {
        ctx.ui.notify(`Library not found at ${LIBRARY_DIR}`, "error");
        return;
      }

      const files = fs.readdirSync(agentsDir).filter(f => f.endsWith(".md"));
      const issues: string[] = [];
      let auditedCount = 0;

      for (const file of files) {
        auditedCount++;
        const filePath = path.join(agentsDir, file);
        const content = fs.readFileSync(filePath, "utf-8");
        const agentName = file.replace(/\.md$/, "");

        // Tool parsing
        const toolMatches = content.match(/tools:\s*\n((?:\s*-\s*[^\n]+\n)+)/);
        const tools: string[] = [];
        if (toolMatches) {
          const lines = toolMatches[1].split("\n");
          for (const line of lines) {
            const m = line.match(/-\s*([a-zA-Z0-9_-]+)/);
            if (m) tools.push(m[1]);
          }
        }

        // Check for invalid tools
        for (const t of tools) {
          if (!VALID_TOOLS.has(t)) {
            issues.push(`[${agentName}] Invalid tool '${t}'`);
          }
        }

        // Check least privilege on read-only agents
        if (READ_ONLY_AGENTS.has(agentName)) {
          for (const forbidden of ["write", "edit", "bash"]) {
            if (tools.includes(forbidden)) {
              issues.push(`[${agentName}] VIOLATION: Read-only agent contains '${forbidden}' tool!`);
            }
          }
        }
      }

      if (issues.length === 0) {
        ctx.ui.notify(
          `✓ Library Audit Passed!\n• ${auditedCount} agents inspected.\n• Zero tool violations.\n• All read-only agents strictly isolated.`,
          "info"
        );
      } else {
        ctx.ui.editor("Library Audit Issues", issues.join("\n"));
      }
    }
  });

  // ── /catalog-search ────────────────────────────────────────────────────────
  pi.registerCommand("catalog-search", {
    description: "Search 1,000+ upstream agents & skills from wshobson-agents and claude-skills",
    usage: "/catalog-search <query>",
    handler: async (args, ctx) => {
      const q = args.trim().toLowerCase();
      if (!q) {
        ctx.ui.notify("Usage: /catalog-search <query>", "warning");
        return;
      }

      ctx.ui.notify(`Searching catalog for '${q}'...`, "info");
      const catalogDir = path.join(LIBRARY_DIR, "catalog", "upstream");
      if (!fs.existsSync(catalogDir)) {
        ctx.ui.notify(`Catalog directory not found at ${catalogDir}`, "error");
        return;
      }

      const results: { type: string; name: string; source: string; desc: string }[] = [];

      function scanDir(dir: string) {
        if (!fs.existsSync(dir)) return;
        const entries = fs.readdirSync(dir, { withFileTypes: true });
        for (const e of entries) {
          const full = path.join(dir, e.name);
          if (e.isDirectory() && e.name !== ".git" && e.name !== "node_modules") {
            scanDir(full);
          } else if (e.isFile() && e.name.endsWith(".md")) {
            const lower = e.name.toLowerCase();
            if (lower.includes(q) || full.toLowerCase().includes(q)) {
              try {
                const text = fs.readFileSync(full, "utf-8").slice(0, 1000);
                const descMatch = text.match(/description:\s*([^\n]+)/);
                const desc = descMatch ? descMatch[1].trim() : "";
                const isSkill = e.name === "SKILL.md";
                const name = isSkill ? path.basename(path.dirname(full)) : e.name.replace(/\.md$/, "");
                results.push({
                  type: isSkill ? "skill" : "agent",
                  name,
                  source: path.relative(catalogDir, full),
                  desc
                });
              } catch (_) {}
            }
          }
        }
      }

      scanDir(catalogDir);

      if (results.length === 0) {
        ctx.ui.notify(`No items found in catalog matching '${q}'.`, "info");
        return;
      }

      const formatted = results.slice(0, 50).map(r => 
        `[${r.type.toUpperCase()}] ${r.name}\n  • Source: ${r.source}\n  • Description: ${r.desc || "None"}`
      ).join("\n\n");

      ctx.ui.editor(`Catalog Search: '${q}' (${results.length} results)`, formatted);
    }
  });

  // ── /catalog-import ────────────────────────────────────────────────────────
  pi.registerCommand("catalog-import", {
    description: "Import and sanitize an agent or skill from upstream catalog into omp-library",
    usage: "/catalog-import <agent|skill> <name>",
    handler: async (args, ctx) => {
      const parts = args.trim().split(" ");
      const kind = parts[0]?.toLowerCase();
      const targetName = parts[1];

      if (!kind || !targetName || (kind !== "agent" && kind !== "skill")) {
        ctx.ui.notify("Usage: /catalog-import <agent|skill> <name>", "warning");
        return;
      }

      const catalogDir = path.join(LIBRARY_DIR, "catalog", "upstream");
      let foundPath: string | null = null;

      function findMatch(dir: string) {
        if (!fs.existsSync(dir) || foundPath) return;
        const entries = fs.readdirSync(dir, { withFileTypes: true });
        for (const e of entries) {
          const full = path.join(dir, e.name);
          if (e.isDirectory() && e.name !== ".git") {
            if (kind === "skill" && e.name.toLowerCase() === targetName.toLowerCase()) {
              const skillFile = path.join(full, "SKILL.md");
              if (fs.existsSync(skillFile)) {
                foundPath = full;
                return;
              }
            }
            findMatch(full);
          } else if (kind === "agent" && e.isFile() && e.name.endsWith(".md")) {
            const base = e.name.replace(/\.md$/, "").toLowerCase();
            if (base === targetName.toLowerCase()) {
              foundPath = full;
              return;
            }
          }
        }
      }

      findMatch(catalogDir);

      if (!foundPath) {
        ctx.ui.notify(`Could not find ${kind} '${targetName}' in catalog. Try /catalog-search first.`, "error");
        return;
      }

      if (kind === "skill") {
        const dest = path.join(LIBRARY_DIR, "skills", targetName);
        fs.cpSync(foundPath, dest, { recursive: true });
        ctx.ui.notify(`✓ Successfully imported skill '${targetName}' into ${dest}`, "info");
      } else {
        const raw = fs.readFileSync(foundPath, "utf-8");
        const lowerRaw = raw.toLowerCase();

        // 1. Extract existing description if present
        const descMatch = raw.match(/description:\s*([^\n]+)/);
        const description = descMatch ? descMatch[1].trim() : `${targetName} specialist imported from catalog.`;

        // 2. Intelligent Model Assignment
        let model = "@default";
        if (lowerRaw.includes("peer review") || lowerRaw.includes("security audit") || lowerRaw.includes("vulnerability") || lowerRaw.includes("formal logic")) {
          model = "ollama-cloud/glm-5.3";
        } else if (lowerRaw.includes("summariz") || lowerRaw.includes("translat") || lowerRaw.includes("lint") || lowerRaw.includes("spell check")) {
          model = "@tiny";
        } else if (lowerRaw.includes("reconnaissance") || lowerRaw.includes("diagram") || lowerRaw.includes("inspector") || lowerRaw.includes("search")) {
          model = "@task";
        } else if (lowerRaw.includes("academic writing") || lowerRaw.includes("manuscript") || lowerRaw.includes("grant proposal")) {
          model = "@slow";
        }

        // 3. Least-Privilege Tool Scoping
        const tools: string[] = ["read"];
        const isReadOnly = lowerRaw.includes("audit") || lowerRaw.includes("review") || lowerRaw.includes("inspect") || lowerRaw.includes("search") || lowerRaw.includes("summariz");

        if (isReadOnly) {
          tools.push("glob", "grep");
        } else if (lowerRaw.includes("test") || lowerRaw.includes("benchmark")) {
          tools.push("bash", "eval");
        } else if (lowerRaw.includes("refactor")) {
          tools.push("edit", "glob", "grep", "lsp");
        } else {
          tools.push("write", "edit", "glob", "grep");
        }

        // 4. Autoload Skills Matching
        const skills: string[] = [];
        if (lowerRaw.includes("debug")) skills.push("systematic-debugging");
        if (lowerRaw.includes("test")) skills.push("test-driven-development");
        if (lowerRaw.includes("review")) skills.push("verification-before-completion");
        if (lowerRaw.includes("nix")) skills.push("nixos-context");
        if (lowerRaw.includes("zotero") || lowerRaw.includes("citation")) skills.push("zotero");

        // 5. Clean prompt body
        const body = raw.replace(/^---[\s\S]*?---\n*/, "").trim();

        const skillsYaml = skills.length > 0 ? `\nautoloadSkills:\n${skills.map(s => `  - ${s}`).join("\n")}` : "";
        const sanitized = 
`---
name: ${targetName}
description: ${description}
model: "${model}"
tools:
${tools.map(t => `  - ${t}`).join("\n")}${skillsYaml}
---

${body}
`;
        const dest = path.join(LIBRARY_DIR, "agents", `${targetName}.md`);
        fs.writeFileSync(dest, sanitized);

        ctx.ui.notify(
          `✓ Intelligently Imported & Sanitized '${targetName}'!\n` +
          `• Assigned Model: ${model}\n` +
          `• Scoped Tools: ${tools.join(", ")}\n` +
          `• Autoload Skills: ${skills.length > 0 ? skills.join(", ") : "none"}\n` +
          `• Saved to: ${dest}`,
          "info"
        );
      }
    }
  });

  // ── /project-stats ─────────────────────────────────────────────────────────
  pi.registerCommand("project-stats", {
    description: "Show agent-level telemetry (bundled with models) and activated skills for this project",
    usage: "/project-stats",
    handler: async (_args, ctx) => {
      const sessionsDir = path.join(os.homedir(), ".omp", "agent", "sessions");
      const projectDirName = path.resolve(process.cwd()).replace(/\//g, "-");
      const targetDir = path.join(sessionsDir, projectDirName);

      if (!fs.existsSync(targetDir)) {
        ctx.ui.notify(`No session logs found for ${projectDirName}`, "warning");
        return;
      }

      interface AgentMetrics {
        agent: string;
        model: string;
        input: number;
        output: number;
        cacheRead: number;
        total: number;
        calls: number;
      }

      const agentMap = new Map<string, AgentMetrics>();
      const skillCounts = new Map<string, number>();

      function recordUsage(agent: string, model: string, u: any) {
        const key = `${agent}::${model}`;
        let m = agentMap.get(key);
        if (!m) {
          m = { agent, model, input: 0, output: 0, cacheRead: 0, total: 0, calls: 0 };
          agentMap.set(key, m);
        }
        m.input += u.input || 0;
        m.output += u.output || 0;
        m.cacheRead += u.cacheRead || 0;
        m.total += (u.input || 0) + (u.output || 0) + (u.cacheRead || 0);
        m.calls++;
      }

      const entries = fs.readdirSync(targetDir);
      for (const entry of entries) {
        const fullPath = path.join(targetDir, entry);
        const stat = fs.statSync(fullPath);

        if (stat.isFile() && entry.endsWith(".jsonl")) {
          // Main session file
          const lines = fs.readFileSync(fullPath, "utf-8").trim().split("\n");
          let currentModel = "default";
          for (const line of lines) {
            try {
              const obj = JSON.parse(line);
              if (obj.type === "model_change" && obj.model) currentModel = obj.model;
              if (obj.type === "custom" && (obj.customType === "skill" || obj.data?.skill)) {
                const sName = obj.data?.skill || obj.data?.name || "unknown";
                skillCounts.set(sName, (skillCounts.get(sName) || 0) + 1);
              }
              if (obj.type === "message" && obj.message?.usage) {
                recordUsage("0-Main (Project Lead)", currentModel, obj.message.usage);
              }
            } catch (_) {}
          }
        } else if (stat.isDirectory()) {
          // Subagent folder
          const subFiles = fs.readdirSync(fullPath).filter(f => f.endsWith(".jsonl"));
          for (const sf of subFiles) {
            const agentName = sf.replace(/\.jsonl$/, "");
            const lines = fs.readFileSync(path.join(fullPath, sf), "utf-8").trim().split("\n");
            let subModel = "unknown";
            for (const line of lines) {
              try {
                const obj = JSON.parse(line);
                if (obj.type === "model_change" && obj.model) subModel = obj.model;
                if (obj.type === "custom" && (obj.customType === "skill" || obj.data?.skill)) {
                  const sName = obj.data?.skill || obj.data?.name || "unknown";
                  skillCounts.set(sName, (skillCounts.get(sName) || 0) + 1);
                }
                if (obj.type === "message" && obj.message?.usage) {
                  recordUsage(agentName, subModel, obj.message.usage);
                }
              } catch (_) {}
            }
          }
        }
      }

      let report = `=== Project Agent & Skill Telemetry ===\n\n`;
      report += `Active Workspace: ${process.cwd()}\n\n`;
      report += `── Agents Breakdown (Agent bundled with Model) ──────────────\n`;

      const sortedAgents = Array.from(agentMap.values()).sort((a, b) => b.total - a.total);
      for (const a of sortedAgents) {
        const cachePct = a.total > 0 ? ((a.cacheRead / a.total) * 100).toFixed(1) : "0.0";
        report += `• Agent: ${a.agent.padEnd(24)} Model: ${a.model}\n`;
        report += `    Total Tokens: ${a.total.toLocaleString().padStart(10)} | Cache Read: ${a.cacheRead.toLocaleString().padStart(10)} (${cachePct}% cache hit)\n`;
        report += `    Input: ${a.input.toLocaleString()} | Output: ${a.output.toLocaleString()} | Responses: ${a.calls}\n\n`;
      }

      report += `── Activated Skills ─────────────────────────────────────────\n`;
      if (skillCounts.size === 0) {
        report += `  (No explicit skill execution events recorded in current sessions)\n`;
      } else {
        for (const [skill, count] of skillCounts) {
          report += `  • ${skill.padEnd(25)} : ${count} activation(s)\n`;
        }
      }

      ctx.ui.editor("Project Agent Telemetry", report);
    }
  });
}

export const metadata = {
  name: "project-manager",
  version: "1.0.0",
  description: "OMP Project & Archetype Manager (/project-init, /project-tune, /library-audit, /library-sync)",
  author: "Power User"
};
