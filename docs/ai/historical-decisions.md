# Historical Decisions

## Purpose

This document preserves decisions already visible in the repository so future agents do not casually reverse them.

Use it when a requested change touches architecture, persistence, search, or provider integration.

## Decisions

### Single primary binary with shared MCP runtimes and exclusive management

The project is organized around one primary Go binary under `cmd/memory-mcp`. No arguments start one stdio MCP server process per client task; compatible shared operation locks allow those processes to use the same current SQLite store through one canonical pathname or symlink aliases. Runtime, management, and mutating maintenance opening reject multiply linked database inodes because SQLite recovery artifacts are pathname-derived. `manage` starts the offline terminal manager and remains exclusive with every MCP runtime. Schema initialization and migration also require exclusive operation ownership. The low-level monitor and recovery commands remain optional companion utilities.

### Local Go module path

The Go module path is `mcp-ai-memory` because the code is only used by this MCP server. Do not change it to a GitHub import path unless the project is intentionally published as an importable remote module.

### SQLite as primary local persistence

SQLite is the main database. The code uses `modernc.org/sqlite`, which keeps the project pure Go and supports FTS5 in the tested path.

### Explicit database identity and fail-closed schema handling

The server takes its required, absolute database path only from `MEMORY_DB_PATH`; management mode may receive an explicit absolute `--db` override. The process does not load `.env` files. Existing stores are classified before writes, recognized pre-ledger or older stores are backed up before adoption/migration, and unsupported schema states fail closed rather than being modified opportunistically.

The plugin launcher resolves that variable before starting the server. Per-project databases are mapped by directory in the user's settings folder rather than read from a file in the project, so opening an untrusted repository cannot redirect the store or supply its own memories. Only Claude Code identifies the project to plugin servers, through `CLAUDE_PROJECT_DIR`; Codex starts them in the plugin folder.

### Offline continuity operations

Backup, restore, and FTS rebuild are explicit `memory-maintenance` operations, excluded from the normal MCP runtime by a per-database operation lock and opened without runtime migration side effects. Read-only inspection remains zero-write. Authoritative rows remain the source of truth; FTS is derived and may be rebuilt from them.

### FTS5 before vector search

Search is implemented with SQLite FTS5 over original and enriched fields. Embedding/vector interfaces exist, but vector search is an extension point rather than active v1 behavior.

### Precise search by default with explicit broadening

`memory.search` defaults to `precise` mode to reduce unrelated retrieval. Agents can opt into `balanced` or `broad` mode when they need wider recall, and can call `memory.search.count` before fetching memories to reduce token use.

Retrieval normalization remains lexical and evidence-gated. Unicode technical tokens share one scanner; one- and two-rune terms are exact and longer terms retain prefix compatibility. SQLite `unicode61`, the FTS schema, BM25 weights, and the accepted quality thresholds remain unchanged.

### Search cards before authoritative reads

Normal `memory.search` results are compact candidate cards containing identity, bounded topic description, provenance, update time, and selected FTS match guidance. These fields help an agent decide which IDs to inspect but are not authoritative evidence and may reflect generated retrieval metadata. Agents must use `memory.get` before relying on a memory, unless full `content` was explicitly requested from search. This response-only projection does not change FTS matching or ranking.

### Prospective enrichment without historical guessing

Local heuristic enrichment is deterministic, Unicode/rune safe, and based on reviewed exact token/phrase rules. The change applies to new or explicitly upserted memories only. Existing derived metadata is not rewritten because the schema has no reliable enricher kind/version provenance; a plain FTS rebuild cannot correct that limitation.

### Quality-aware suggestion and evidence-backed debug

Suggestion broadens only when precise has no safe recommendation, evaluates the deduplicated final candidates conservatively, and records their aggregate exposure once. Debug match attribution comes from actual SQLite highlights across indexed fields, never substring-based causal guesses. Internal candidate content and debug evidence remain behind explicit response projection boundaries.

### Project isolation by design

Memory tools require a project key. Repositories and search then use project ownership filters. Do not add cross-project behavior by accident.

### Enrichment is optional and additive

Heuristic enrichment is the default and works offline. OpenAI-compatible enrichment can improve metadata but must not be required.

### Soft delete for v1

`memory.delete` marks `deleted_at` and removes the FTS row. It does not physically delete memory rows.

Project deletion likewise marks `projects.deleted_at`, making the project unavailable to normal MCP resolution without rewriting owned memories. The offline manager can restore it. Explicitly confirmed `clean junk` is the bounded exception that permanently purges deleted project/memory state and stale derived rows atomically.

### Enrichment separated from original memory rows

`memories` stores original content and usage metadata. Derived retrieval fields live in `memory_enrichments`, while `memory_fts` remains the search index. Existing older databases may still physically contain legacy enrichment columns on `memories`, but current code reads and writes `memory_enrichments`.

## Unknowns

[UNKNOWN] Production packaging and release workflow are not visible in the repository.

[UNKNOWN] Long-term vector storage backend has not been selected.

## Related Documents

Also read:

- `critical-rules.md`
- `storage-search-guide.md`
