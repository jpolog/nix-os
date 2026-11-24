---
name: memory-operations
description: Operating protocol for paged episodic memory. Governs when to page in long-term facts via tools to preserve 100% KV-cache hits.
globs:
  - "**/*"
alwaysApply: true
---

# Paged Memory Operations & Cache Preservation Protocol

Finite LLM context is **L1 Cache (RAM)**; external memory (Mnemopi, Zotero, Obsidian) is **Disk**. 

To preserve **100% KV-cache hits** and avoid context poisoning, never rewrite or mutate the conversation head. Treat long-term memory as an on-demand OS paging system.

---

## 1. When to Page In Memory (Explicit Tool Calls)
Only query external memory when the prompt requires historical or cross-session recall:

| Scenario | Authoritative Tool |
|---|---|
| Past architectural decisions, prior debugging attempts, cross-project lessons | `recall` (Mnemopi SQLite) |
| BibTeX citation keys, publication metadata, paper PDFs | `zotero` skill / `pdf` |
| User's personal concept notes, meeting logs, syntheses | `obsidian-search` (Obsidian) |
| Active execution state, subtasks, plans | `writing-plans` / `checkpoint` |

### Anti-Pattern: Never Query Memory For:
- Routine inline code edits, syntax fixes, local file modifications.
- Questions where the answer is already visible in the immediate conversation or active workspace files.

---

## 2. Invariant: Head Immutability
- **Static Prefix:** The system prompt, tool definitions, and skill bodies MUST remain bit-for-bit identical across turns.
- **Tail Appends:** When `recall` returns facts, they arrive as standard tool response messages at the **tail** of the thread. This leaves turns $1 \dots N-1$ completely intact in the provider's KV-cache.

---

## 3. Session Checkpointing
- Milestone decisions, architectural pivots, and resolved bugs are saved to long-term memory via `retain` or automated Mnemopi turn-end retention.
- Do not manually retain every intermediate reasoning thought; only promote durable, validated outcomes.
