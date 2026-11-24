---
name: memory-routing
description: Directs queries to the correct single store. Never query multiple stores for one question.
globs:
  - "**/*"
alwaysApply: true
---

# Memory Routing

Each knowledge store has strict single ownership. Direct queries to exactly one store:

| Question / Content Type | Authoritative Store | Tool / Mechanism |
|---|---|---|
| Episodic history, past struggles, durable cross-session lessons | **Mnemopi (Local SQLite)** | `recall` / `retain` |
| Citation metadata, BibTeX keys, paper PDFs | **Zotero** | `zotero` skill / `pdf` |
| Personal authored notes, concept synthesis, personal vault | **Obsidian** | `obsidian-search` / `obsidian-vault` |
| Working state of active task, plan checkpoints | **Disk / Git** | `writing-plans` / `checkpoint` + `rewind` |

**Rule:** Never duplicate queries across stores. Check the specific store mapped above.
