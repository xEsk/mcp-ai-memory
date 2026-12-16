# Development Guide

## Purpose

This document explains how to make code changes while preserving the project shape.

Read this before implementing features, tests, or local verification.

## How Development Works

The project uses a simple Go package layout. `main.go` stays minimal, `internal/app` wires dependencies, services coordinate behavior, and repositories own SQLite access.

Avoid adding frameworks unless they remove real complexity. Manual constructor wiring is the current pattern.

## Commands

Use:

```bash
go test ./...
go build ./cmd/memory-mcp
go build ./cmd/memory-monitor
go build ./cmd/memory-maintenance
```

Run the primary binary's offline manager only after stopping MCP instances for the same database:

```bash
MEMORY_DB_PATH=/absolute/path/to/memory.db go run ./cmd/memory-mcp manage
go run ./cmd/memory-mcp manage --db /absolute/path/to/memory.db
```

Make targets cover the MCP server and monitor:

```bash
make test
make build
make build-monitor
make run
make monitor
make tidy
```

## Release candidates

Use `make release-darwin-arm64` or `make release-linux-amd64` to build the stripped server under `dist/<platform>/memory-mcp`. On the matching host, run `python3 scripts/check-release.py dist/darwin-arm64/memory-mcp` (substitute the Linux path there). It opens a temporary database and prints the version returned over MCP. Pass a second argument such as `v0.2.1` to require an exact tag match. These local builds are for testing only.

### Trusted workflow setup

Review [Release candidates](../../.github/workflows/release.yml) on protected main. Restrict creation and updates of release tags to maintainers. Configure the GitHub environment `release` with deployment rules limited to main and protected version tags, required reviewer approval and no self-approval where available. Review the exact commit before approving. Only the protected-tag publication job has repository contents write access. It receives no Apple secrets.

Set the following environment secrets through GitHub's protected settings. Keep the original credentials outside the checkout. Base64 is transport encoding, not encryption.

| Secret | Value |
| --- | --- |
| `APPLE_CERTIFICATE_BASE64` | Base64 of a password-protected PKCS#12 export containing one Developer ID Application certificate and private key |
| `APPLE_CERTIFICATE_PASSWORD` | Password for the export |
| `APPLE_TEAM_ID` | Expected signing team |
| `APPLE_API_KEY_BASE64` | Base64 of the App Store Connect team API private key (.p8) authorized for notarization |
| `APPLE_API_KEY_ID` | Key identifier |
| `APPLE_API_ISSUER` | Issuer UUID |

Only the signing step receives these values. The script creates and deletes a temporary keychain on a disposable runner. Never run it against a personal keychain. Check Apple's [notary service instructions](https://developer.apple.com/documentation/security/customizing-the-notarization-workflow) when rotating the credentials.

### Rehearsal and release checks

Manually dispatch **Release candidates** on main for a rehearsal. A protected `vX.Y.Z` tag pointing into main triggers the same checks and must match the running server version. Unprotected tags skip verification. Inspect the jobs before using any output. Manual rehearsals stop after archive inspection. Pushing a protected release tag authorizes publication once the signing reviewer approves the exact revision and every check passes.

Require successful verify, both native builds, signing, notarization and fresh download inspection. The short-lived `input-*` artifacts are unapproved intermediates. Use only `candidate.tar` from a fully successful run. Extract into an empty directory, run `shasum -a 256 -c SHA256SUMS`, and compare the manifest's commit, versions, platforms, sizes and checksums to the trusted run log. Confirm the submission ID matches. On a clean online Apple Silicon Mac use `codesign --verify --strict --check-notarization darwin-arm64/memory-mcp` and launch the quarantined copy with the release check script from the verified revision. Repeat the Linux smoke check on x86-64. Keep the accepted bytes unchanged.

If a build, signature or inspection fails, do not publish its outputs. For Apple rejections inspect the submission log privately with `xcrun notarytool log` using the submission ID and authorized profile. Resolve expired credentials in the protected environment and rerun all jobs for the same reviewed revision. For source changes use a new reviewed revision and a fresh tag when releasing. Never bypass signature or quarantine checks.

### Package and test the clients

After inspection, run `make package-plugins CANDIDATE=/absolute/path/to/candidate.tar` inside a checkout containing the candidate commit. The packager reads both tracked skills and launcher scripts from that revision and emits separate compressed archives in `dist/`. For a native smoke test, extract one into an empty directory and run `python3 scripts/check-plugin.py /path/to/extracted/catalog 0.2.1` with its actual version.

Follow [client installation and migration](../../README.md#install-the-project-memory-plugin) with temporary HOME, CODEX_HOME and CLAUDE_CONFIG_DIR values. Use an isolated working directory outside the checkout. Verify one server, both skills and a synthetic record across both clients before and after updates. Test [persistent settings](../../README.md#configure-the-plugin) with isolated shared and client files. Never source these files as shell scripts. The launcher defaults to the platform store only when no path is specified. The direct executable still requires an explicit path.

### Publish and recover

After reviewing the server version, package and skill changes on main, create and push a new matching tag, for example `git tag v0.2.1 <reviewed-commit>` and `git push origin refs/tags/v0.2.1`. Keep tags immutable. Approve the release environment for that revision. The Linux job builds both plugin archives from the signed candidate and checks Linux, then a fresh Mac checks the archive against the notarized binary. Only the serialized publish job can create the draft, compare all three downloaded files, publish the release and push the Mac catalog to `marketplace`.

On a publication failure rerun **only failed jobs** so the tested archive bytes remain identical. A partial draft requires maintainer inspection and recovery of missing files from the original plugins artifact. A mismatch stops promotion. Never replace published assets. If the release is already public, retry promotion from those exact checked files. Older versions cannot replace a newer catalog. To restore the prior catalog for fresh installs, revert the affected catalog commit on the marketplace branch with maintainer approval. Issue a higher corrected version for existing users. Keep all user databases in place.

## Configuration

Runtime config comes from environment variables:

- `MEMORY_DB_PATH`: required absolute SQLite path for MCP mode and the default for management mode. `memory-mcp manage --db` can explicitly override it. The binary does not load `.env` files.
- `MEMORY_ENRICHER`: `heuristic`, `openai-compatible`, or `openai`.
- `MEMORY_LLM_BASE_URL`: OpenAI-compatible base URL.
- `MEMORY_LLM_API_KEY`: provider token.
- `MEMORY_LLM_MODEL`: chat model.
- `MEMORY_EMBEDDINGS_ENABLED`: currently reserved for future hybrid search wiring.
- `MEMORY_EMBEDDING_BASE_URL`: embedding provider base URL.
- `MEMORY_EMBEDDING_MODEL`: embedding model.
- `MEMORY_TRACE_MODE`: `off`, `metadata`, or `raw`; default `off`.
- `MEMORY_TRACE_MONITOR_URL`: local trace monitor endpoint, default `http://127.0.0.1:7379/events`. A URL alone does not enable tracing.
- `MEMORY_TRACE_BUFFER_SIZE`: non-blocking trace queue size, default `256`.
- `MEMORY_TRACE_DEBUG`: write trace delivery errors to stderr when `true`, default `false`.

## Trace Monitor

The MCP server always keeps stdio reserved for protocol traffic. Tracing is off by default and is delivered through `internal/trace` to an optional local monitor over HTTP only after `MEMORY_TRACE_MODE` is explicitly set to `metadata` or `raw`. Delivery is asynchronous and fail-silent: if the monitor is closed, unreachable, slow, or returns an error, MCP behavior must remain unchanged. A full queue drops new trace events without blocking MCP calls and increments a concurrency-safe counter. Graceful application shutdown drains accepted events and, when drops occurred, emits one payload-free `trace.queue` health event whose `dropped_events` value is rendered by the monitor.

Metadata mode emits only the documented operational allowlist (`session_id`, `pid`, `tool`, `phase`, `duration_ms`, `status`, and `dropped_events`) and excludes arguments, responses, queries, project keys, memory content, and raw errors. Raw mode emits full debugging payloads and must be treated as confidential. Both enabled modes require an exact `localhost` or literal loopback-IP endpoint, reject redirects, and verify the connected address remains loopback. Restart the MCP server or its client after changing trace configuration.

Run the monitor manually when needed:

```bash
go run ./cmd/memory-monitor
```

Then open `http://127.0.0.1:7379`. MCP clients such as Codex should continue to execute `memory-mcp` directly; do not configure clients to execute the monitor instead.

## Safe Database Verification

Every storage test must open a newly created database beneath that test's `t.TempDir()`. Never use, copy, hash, or open `data/memory.db` or its sidecars in automated tests or smoke commands.

Run repository-wide tests through the filesystem-metadata guard:

```bash
./scripts/verify-real-db-untouched.sh -- go test -race -count=1 ./...
```

`make verify` is the canonical local and CI entry point. It tests the guard itself, runs an AST-based check that traces each test `memory.db` expression to `t.TempDir()` (including derived variables and a temporary `t.Chdir()`), rejects package-level database paths, runs the guarded race suite, builds all three commands, checks Go formatting and diff whitespace, lists the expected temporary test stores, and fails if test source names the protected real-store path.

The guard rejects normalized or embedded command arguments that name the real database, refuses `sh`, `bash`, and `zsh` indirection, and compares only entry existence, inode, size, permissions, and timestamps for the database and sidecars before and after the command. It is a metadata-change tripwire, not an operating-system audit of arbitrary executable reads. Completion proof must pair it with source inspection showing that every test database uses `t.TempDir()` and no test source names `data/memory.db`.

Use these source checks when closing a phase:

```bash
rg -n 'memory\.db' --glob '*_test.go' .
rg -n 'data/memory\.db' --glob '*_test.go' .
```

Inspect every path listed by the first command and confirm it is created below `t.TempDir()`; relative-path validation fixtures must fail before storage access. The second command must exit `1` with no matches.

MCP client config examples live in `examples/`:

- `examples/claude_desktop_config.json` for Claude Desktop.
- `examples/opencode.json` for OpenCode. The OpenCode MCP entry must use `type: "local"`, a `command` array with an absolute binary path, and absolute paths in environment variables such as `MEMORY_DB_PATH`.

## How To Extend Existing Code

When adding a new MCP tool:

1. Add or update input structs in `internal/mcpserver/schemas.go`.
2. Register the tool schema in `internal/mcpserver/tools.go`.
3. Add handler logic that delegates to a service.
4. Keep business behavior out of the handler when it belongs in `internal/memory`, `internal/project`, `internal/search`, or `internal/enrich`.
5. Add focused tests around the service/repository behavior.

When adding storage fields:

1. Update `internal/storage/migrations.go`.
2. Update model structs.
3. Update repository scan/write code.
4. Update FTS indexing if the field affects retrieval.
5. Add or update integration tests with temporary SQLite.

Schema v2 adds `projects.deleted_at` and `idx_projects_deleted`. Recognized v1 stores are backed up and migrated transactionally; classification continues to reject unknown shapes and mismatched ledgers.

When adding a new read path that returns memories:

1. Decide whether returning the memory should count as access.
2. Increment `access_count` and set `last_accessed_at` for active returned memories.
3. Reflect the incremented values in the response when practical.
4. Add an integration test if the path is part of public MCP behavior.

## Existing Conventions

- Use `context.Context` for database and provider calls.
- Wrap returned errors with operation context.
- Keep repository SQL explicit and parameterized.
- Keep new methods documented with concise comments matching nearby style.
- Preserve original memory content; enrichment is additive metadata.

## Common Mistakes To Avoid

- Do not add generic note-taking features that weaken project-specific memory behavior.
- Do not write diagnostics to stdout in MCP stdio mode.
- Do not introduce an ORM.
- Do not make project optional for memory operations.
- Do not update memory rows without updating FTS when search-relevant fields change.
- Do not add memory-returning APIs that bypass access tracking.

## Validation

Run:

```bash
go test ./...
go build ./cmd/memory-mcp
go build ./cmd/memory-monitor
```

## Related Documents

Also read:

- `mcp-tools-guide.md`
- `storage-search-guide.md`
- `enrichment-guide.md`
