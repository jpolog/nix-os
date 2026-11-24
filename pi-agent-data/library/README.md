# OMP Library (`~/omp-library`)

The single, declarative source of truth for all curated agents, skills, archetypes, and tracked repositories.

## Directory Structure

```
~/omp-library/  (symlink to /etc/nixos/pi-agent-data/library)
├── agents/         # Full catalog of ~30 curated agents (least privilege)
├── skills/         # Surviving domain skills
├── archetypes/     # Reusable project profiles (paper, agentic-mde, android, eval-pipeline, nixos, homelab, webapp, ontology, blank)
└── tracked.yml     # Tracked upstream repos and commits
```

## Operating Model

1. **Global Assistant Default:**
   Outside of specific project folders, the global default agent is `assistant` (`/etc/nixos/pi-agent-data/agent/agents/assistant.md`). It has access to episodic memory (`recall` / `retain`), system reconnaissance, and project setup guidance.

2. **Project Archetypes & Symlinks:**
   Projects **never copy** agents or skills; they receive symlinks:
   ```bash
   /project-init paper
   ```
   This populates `.omp/agents/` in the project directory with symlinks pointing to `~/omp-library/agents/`.
   - Result: Active subagents are limited strictly to the 8–14 agents needed for that project.
   - Prefix cost is clamped to **<400 tokens**.

3. **Project Tuning & Saving Archetypes:**
   - Add/remove an agent on the fly: `/project-tune add <agent>` / `/project-tune remove <agent>`.
   - Save your project's tuned set as a new reusable archetype: `/project-tune save-archetype <name>`.

4. **Library Governance:**
   - Audit tool scopes and least-privilege constraints: `/library-audit`.
   - Check upstream repo registry: `/library-sync`.
