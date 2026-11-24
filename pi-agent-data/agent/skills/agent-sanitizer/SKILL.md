---
name: agent-sanitizer
description: Protocol for analyzing upstream agent prompts, selecting optimal model tiers, enforcing least-privilege tools, and pruning persona fluff.
globs:
  - "**/*"
---

# Agent Sanitizer & Import Protocol

When importing a candidate agent from community repositories (`wshobson-agents`, `rshah515-subagents`, `claude-skills`), follow this protocol to generate production-grade OMP agents:

## 1. Model Role Assignment
Never use hardcoded proprietary models (e.g. `claude-3-5-sonnet-20241022`). Select strictly from the user's configured model roles:

| Task Characteristic | Assigned Model | Rationale |
|---|---|---|
| Read-only summarization, translation, simple verification | `@tiny` | Lightweight, sub-second execution |
| Code exploration, dataset inspection, diagram/slide building | `@task` | Fast, cost-efficient workhorse |
| Code implementation, refactoring, pipeline debugging | `@default` | Standard development model |
| Independent peer review, security auditing, formal logic | `ollama-cloud/glm-5.3` | Strong reasoning, avoids author blind spots |
| Deep publication drafting, complex architectural design | `@slow` | Reserved for high-value synthesis |

## 2. Least-Privilege Tool Scoping
Give the agent ONLY the tools strictly required for its mandate:
- **Auditors, Reviewers, Inspectors, Searchers**: MUST be read-only (`read, glob, grep`). Never grant `write`, `edit`, or `bash`.
- **Test / Benchmark Runners**: `read, bash, eval`. Never grant file editing tools.
- **Refactorers / Fixers**: `read, edit, glob, grep, lsp`.
- **Document Writers**: `read, write, glob`.

Valid OMP tools: `read`, `write`, `edit`, `eval`, `glob`, `grep`, `lsp`, `ast_grep`, `bash`, `web_search`, `task`, `recall`, `retain`, `memory_edit`, `checkpoint`, `rewind`.

## 3. Autoload Skills Selection
Check if the agent benefits from existing local/superpowers skills:
- Debugging tasks $\rightarrow$ `systematic-debugging`
- Test automation $\rightarrow$ `test-driven-development`
- Code review / verification $\rightarrow$ `verification-before-completion`, `requesting-code-review`
- NixOS / system admin $\rightarrow$ `nixos-context`, `nixify`
- Literature & citations $\rightarrow$ `literature-search`, `zotero`, `academic-writing`

## 4. Persona Pruning
- Strip adjectives, theatrical personas, and conversational filler.
- Keep domain checklists, edge-case warnings, input/output schemas, and failure modes.
