---
name: zotero
description: Read and write the local Zotero 10 library through its local HTTP API (port 23119) — search, metadata, collections, PDF attachments, stored-file uploads.
globs:
  - "**/*"
---

# Zotero (local, Zotero 10 — verified 02-11-2026)

Everything below was probed against the running instance. **There is no `/connector/search`
and no `/connector/selected_items`** — searching is the local API, not the connector.

## The two APIs on `http://127.0.0.1:23119`

| | `/api/...` (local Web API) | `/connector/...` (browser-connector port) |
|---|---|---|
| reads | **everything** — items, collections, children, files | nothing useful |
| writes | full CRUD + file upload, **needs an API key** | `saveItems` / `saveAttachment` / `saveSnapshot`, no key |
| needs Zotero UI focus | no | **yes** — saves land in the *selected* collection unless retargeted |

## Reads — no key required

```bash
B=http://127.0.0.1:23119
curl -s "$B/api/users/0/collections?limit=100"            # every collection: key, name, parentCollection
curl -s "$B/api/users/0/collections/<KEY>/items?limit=100&start=0"   # members (paged, 100 max)
curl -s "$B/api/users/0/items/top?limit=100&start=0"      # top-level items
curl -s "$B/api/users/0/items?itemType=attachment&limit=100"         # all attachments
curl -s "$B/api/users/0/items/<KEY>/children"             # an item's attachments + notes
curl -s "$B/api/users/0/items/<KEY>?includeTrashed=1"
curl -s "$B/api/users/0/items/trash"
curl -s "$B/api/users/0/items/<KEY>/file/view"            # the stored file bytes
```

**Pagination is mandatory**: 100 objects max per page; page with `start=` until a short
page. There is **no `q=` free-text search you should rely on** — it silently returns `[]`
for a bare DOI. Filter client-side over the full listing (298 top items ≈ 3 pages).

Item counts come from the `Total-Results` response header.

`Zotero-Server-ID` is returned on every response; cache it (see writes).

## Writes — require a local API key

Two headers are needed, plus `If-Unmodified-Since-Version` on updates/deletes:

- `Zotero-API-Key: <key>` — from `POST /api/local/authorize {"appName": "..."}`, which
  **pops a modal in the Zotero window** (Allow / Always Allow / Deny). Persistent keys are
  stored in `<profile>/localAPIKeys.json` (`~/.zotero/zotero/<profile>.default/`); reuse a
  `remember: true` entry instead of triggering a new modal.
- `Zotero-Server-ID: <id>` — **required or 428**. Mismatch → 412.
- `If-Unmodified-Since-Version: <item version>` — required on PATCH/DELETE (428 without).

```bash
curl -s -X POST "$B/api/users/0/items" -H 'Content-Type: application/json' \
  -H "Zotero-API-Key: $KEY" -H "Zotero-Server-ID: $SID" -d '[{"itemType":"journalArticle","title":"…"}]'
curl -s -X PATCH "$B/api/users/0/items/<KEY>" -H 'Content-Type: application/json' \
  -H "Zotero-API-Key: $KEY" -H "Zotero-Server-ID: $SID" -H "If-Unmodified-Since-Version: $VER" \
  -d '{"key":"<KEY>","version":'"$VER"',"DOI":"…"}'
curl -s -X DELETE "$B/api/users/0/items/<KEY>" -H "Zotero-API-Key: $KEY" \
  -H "Zotero-Server-ID: $SID" -H "If-Unmodified-Since-Version: $VER"      # → trash, 204
```

`DELETE` **erases**; the object stops resolving even with `includeTrashed=1`. Deletion is
irreversible through the API — no "restore from trash" endpoint exists.

## Storing a PDF file on an attachment (local API, preferred)

Three phases; the attachment item must already exist (`itemType: attachment`,
`linkMode: imported_url` or `imported_file`, `parentItem`, `contentType: application/pdf`).

1. `POST /api/users/0/items/<ATTKEY>/file` with form
   `md5=&filename=&filesize=&mtime=<ms>&contentType=application/pdf`, header
   `If-None-Match: *` → `{url, uploadKey}` (`{exists:1}` if already identical).
2. `POST <url>` with the raw bytes, `Content-Type: application/pdf` → 201.
3. `POST …/file` again with form `upload=<uploadKey>` → 204; the file lands in
   `~/Zotero/storage/<ATTKEY>/<filename>`.

Zotero does **not** rename such a file — pass the filename you want
(`<First author> - <Year> - <Title>.pdf` matches the library convention).

## Adding a PDF through the connector (no key, needs UI)

```
POST /connector/saveItems      {"sessionID":"s1","items":[{id:"i1", itemType, title, creators[], date, DOI, url, …}]}
POST /connector/updateSession  {"sessionID":"s1","target":"C<treeViewID>"}   # moves it to that collection
POST /connector/saveAttachment raw bytes; headers: Content-Type: application/pdf,
                               Content-Length, X-Metadata: {"sessionID","parentItemID":"i1","title","url"}
```

`sessionID` is client-chosen and must be unique per save (reuse → 409 `SESSION_EXISTS`).
`parentItemID` is the **connector item id** (`"i1"`), not a Zotero key. `saveItems` returns
only `201` — no key — so find the new item by `sort=dateAdded&direction=desc` or by DOI.
Zotero **names the stored file itself** from item metadata here. `/connector/getSelectedCollection`
reports the current save target; `target` `C<n>` is the *collection id*, `L1` is My Library.

## Traps

- The connector saves into whatever collection is selected in the Zotero window. Always
  confirm with `/connector/getSelectedCollection` or retarget with `updateSession`.
- A `201` from `saveItems` means the item exists; a failed `saveAttachment` leaves it
  orphaned without a PDF — always verify children afterwards.
- Dedupe by DOI before inserting, then by normalised title. The library already contains
  duplicate DOIs from earlier rounds; adding more silently worsens it.
- `better-bibtex/json-rpc` exposes only: `api.ready`, `autoexport.add`,
  `collection.scanAUX`, `item.attachments`, `item.bibliography`, `item.citationkey`,
  `item.collections`, `item.export`, `item.notes`, `item.pandoc_filter`,
  `item.regenerate_key`, `item.search`, `user.groups`, `viewer.viewPDF`. It has **no**
  trash/delete and no collection listing — do not plan around it.
