# MCP IA Memory

Local-first MCP server for project-specific technical memory.

It stores memories per project, enriches them for AI retrieval, and searches them with SQLite FTS5. The goal is to help coding agents preserve architecture, decisions, APIs, conventions, bugs, workflows, and technical context across sessions.

## Install the Project Memory plugin

The [marketplace](https://github.com/xEsk/mcp-ai-memory/tree/marketplace) serves Apple Silicon Macs. Each plugin includes the native server and the `project-memory-mcp` and `configure` skills. You need Git and a current Codex or Claude Code client. No Go installation is required.

### Use an existing database

Before enabling the plugin, back up your manual MCP configuration and skill links. Leave the database in place. Save its existing absolute path in the shared settings file below. Check that the file exists at that path. A typo can create an empty store. Disable the old manual server and move its standalone skill links outside the discovery directories.

### Configure the plugin

In Codex, select `$project-memory:configure`. In Claude Code, use `/project-memory:configure`. Specify whether the change applies to both clients or just one. For example, ask to change the enrichment model for Codex only. Claude Code also offers `/plugin configure project-memory@project-memory-tools` for the database, enrichment mode, models and embedding switch.

Settings survive plugin upgrades. Use `~/Library/Application Support/ProjectMemory/` on macOS or `~/.local/share/project-memory/` on Linux. Create the directory with mode 700 and files with mode 600. Each line is a literal `KEY=value` without shell quoting or expansion. A leading `export ` is optional. For example, in `settings.env`:

```text
MEMORY_DB_PATH=/absolute/path/to/your/existing/memory.db
MEMORY_ENRICHER=heuristic
MEMORY_EMBEDDINGS_ENABLED=false
```

The launcher reads shared `settings.env`, then `codex.env` or `claude.env`. Nonempty Claude native options override files unless set to inherit. An explicit process `MEMORY_DB_PATH` takes priority over all settings. Restart the affected clients after changing settings. The standalone executable continues to use environment variables only.

#### Use a separate database for a project

In Claude Code, a project directory can have its own database. Run `/project-memory:configure` and ask for a separate database for the directory, or run this from the installed plugin folder:

```sh
bin/settings.sh project /absolute/path/to/project MEMORY_DB_PATH /absolute/path/to/project/memory.db
```

The setting applies to sessions started in that directory or anywhere below it, and the closest configured directory wins. It takes priority over the shared, client and native database settings, but not over an explicit process `MEMORY_DB_PATH`. Other settings are still inherited. Run `bin/settings.sh project` to list the configured directories, or replace the path with `--unset` to return to the inherited database. Restart Claude Code after a change.

A new database starts empty; existing memories are not moved. Keep it and its sidecar files (`memory.db*`) out of version control. The directories are saved in `projects.tsv` beside the other settings files, never in the project, so a cloned repository cannot choose your database. Codex starts plugin servers in the plugin folder without identifying the project, so it keeps using its configured database.

From the installed plugin folder, run `bin/settings.sh shared` to inspect saved settings with credentials and endpoints hidden. Substitute `codex` or `claude` for one client. Use `bin/settings.sh codex MEMORY_LLM_MODEL model-name` to set a model or replace the value with `--unset` to inherit. For a private key, run `bin/settings.sh shared MEMORY_LLM_API_KEY` in your terminal and type it at the hidden prompt. Never paste secrets into chat. Only use trusted endpoints for `MEMORY_LLM_BASE_URL` and `MEMORY_EMBEDDING_BASE_URL`. See [server settings](docs/ai/development-guide.md) for model and provider defaults. The plugin files accept only the database, enrichment, LLM and embedding keys.

### Install on Apple Silicon

For Codex, run these commands in a terminal.

```sh
codex plugin marketplace add xEsk/mcp-ai-memory --ref marketplace
codex plugin add project-memory@project-memory-tools
```

For Claude Code, run these commands in a terminal.

```sh
claude plugin marketplace add 'xEsk/mcp-ai-memory#marketplace'
claude plugin install project-memory@project-memory-tools
```

### Install on Linux x86-64 or from an archive

Download the matching `.tar.gz` and `SHA256SUMS` from the [same release](https://github.com/xEsk/mcp-ai-memory/releases). From the download directory, verify the selected file against its checksum and extract it to a persistent folder. For example, on Linux use the following commands with your version.

```sh
archive=project-memory-0.2.0-linux-amd64.tar.gz
grep -F "  $archive" SHA256SUMS | sha256sum -c -
mkdir -p "$HOME/project-memory-tools"
tar -xzf "$archive" -C "$HOME/project-memory-tools"
```

Stop if checksum verification fails. Use that folder instead of the Git source in the first command for each client, then run its plugin installation command above.

```sh
codex plugin marketplace add "$HOME/project-memory-tools"
claude plugin marketplace add "$HOME/project-memory-tools"
```

### Verify, update and uninstall

Restart one client first to initialize the store. A new plugin installation defaults to `~/Library/Application Support/ProjectMemory/memory.db` on macOS and `~/.local/share/project-memory/memory.db` on Linux. Connect the other client with the same project key. Check that the plugin supplies two skills and one server. Ask for `memory.server.info`, then retrieve a known memory in both clients to verify that they share the store. If an existing record is missing, stop and check the path before writing. To revert, uninstall the plugin and restore the previous settings and skill links.

Stop all servers using the store before a schema migration. For Git installs refresh the marketplace and update the plugin. For archive installs replace the extracted plugin and catalogs in the same folder and skip the Codex marketplace upgrade command. Restart one client first after updating.

```sh
codex plugin marketplace upgrade project-memory-tools
codex plugin add project-memory@project-memory-tools
claude plugin marketplace update project-memory-tools
claude plugin update project-memory@project-memory-tools
```

Removing the plugin leaves the external database intact.

```sh
codex plugin remove project-memory@project-memory-tools
claude plugin uninstall project-memory@project-memory-tools
```

## Run

```bash
MEMORY_DB_PATH=/absolute/path/to/memory.db go run ./cmd/memory-mcp
```

The process environment is the MCP server's runtime configuration authority. The database path is required and must be absolute; the binary does not load `.env` files.

The server uses MCP over stdio. For desktop MCP clients, build the binary and adapt `examples/claude_desktop_config.json`. Multiple MCP processes may share the same current database through its canonical path or symlink aliases; SQLite serializes normal writes with a bounded busy timeout. Runtime, management, and mutating maintenance opening reject a database with multiple hard links because SQLite recovery files are pathname-dependent. If startup must initialize or migrate the schema, every other MCP process for that database must stop first.

## Terminal manager

The same binary includes an offline terminal interface for inspecting and managing the memory store. Stop every MCP instance using the database, then run:

```bash
MEMORY_DB_PATH=/absolute/path/to/memory.db memory-mcp manage
```

An explicit path can override the environment for this mode:

```bash
memory-mcp manage --db /absolute/path/to/memory.db
```

The manager lists projects and statistics, browses memories from compact summary to full detail, soft-deletes and restores projects, and previews permanent cleanup. Project deletion requires typing the exact project key. `Clean junk` requires typing `CLEAN` and permanently purges deleted projects, soft-deleted memories, and stale derived search/enrichment rows in one transaction. This cleanup is logical database cleanup, not forensic secure erasure.

## Trace Monitor

The MCP server can report tool calls to an optional local monitor without changing the configured MCP command. Codex and other clients should continue to run `memory-mcp` directly, but tracing must be enabled explicitly by adding `MEMORY_TRACE_MODE` to that process's environment.

Tracing is off by default. Start the monitor when you want to inspect explicitly enabled trace events:

```bash
go run ./cmd/memory-monitor
```

Then open:

```text
http://127.0.0.1:7379
```

If the monitor is not running, the MCP server ignores trace delivery failures and continues normally. The MCP stdio transport remains reserved for protocol messages; trace diagnostics never write to stdout from `memory-mcp`.

Trace production remains non-blocking when the local queue is full. Dropped events are counted, and graceful server shutdown drains queued events and sends a payload-free `trace.queue` health event to the monitor when any drops occurred. The monitor keeps the cumulative drop count visible in its connection status.

Trace configuration:

- `MEMORY_TRACE_MODE`: `off`, `metadata`, or `raw`; default `off`. An invalid value prevents startup.
- `MEMORY_TRACE_MONITOR_URL`: monitor event endpoint, default `http://127.0.0.1:7379/events`.
- `MEMORY_TRACE_BUFFER_SIZE`: async trace queue size, default `256`.
- `MEMORY_TRACE_DEBUG`: when `true`, trace delivery errors are written to stderr.

`metadata` sends only tool name, phase, duration, session identifier, process identifier, and a non-sensitive status classification. It never sends tool arguments, responses, search queries, project keys, memory content, or raw error text.

`raw` sends full tool arguments, responses, and errors. **Raw traces may contain confidential project data. Enable this mode only when that disclosure is intentional.**

Both enabled modes accept only loopback endpoints: the exact hostname `localhost` or a literal loopback IP address. Redirects and connections that resolve or dial outside loopback are rejected. Setting `MEMORY_TRACE_MONITOR_URL` alone does not enable tracing. Restart the MCP server or its client after changing trace environment variables.

## OpenCode

Build the MCP server binary first:

```bash
go build -o memory-mcp ./cmd/memory-mcp
go build -o memory-monitor ./cmd/memory-monitor
```

Then adapt `examples/opencode.json` with absolute paths for your machine. OpenCode config can live in a project config such as `./opencode.json` or `.opencode/opencode.json`, or in the global config at `~/.config/opencode/opencode.json`.

Minimal MCP entry:

```json
{
  "$schema": "https://opencode.ai/config.json",
  "mcp": {
    "project-memory": {
      "type": "local",
      "command": ["/absolute/path/to/memory-mcp"],
      "enabled": true,
      "env": {
        "MEMORY_DB_PATH": "/absolute/path/to/memory.db",
        "MEMORY_ENRICHER": "heuristic"
      }
    }
  }
}
```

OpenCode loads config at startup, so quit and restart OpenCode after changing the MCP config.

## Tools

- `project.upsert`
- `project.list`
- `memory.upsert`
- `memory.search`
- `memory.search.count`
- `memory.search.debug`
- `memory.get`
- `memory.list`
- `memory.delete`
- `memory.suggest`

All memory tools require `project` to avoid cross-project context leakage.

Use `memory.search` to obtain compact candidate cards, select plausible IDs, and call `memory.get` before relying on remembered facts or making code changes. Card descriptions and match excerpts are navigation aids, not authoritative memory content. Set `include_content: true` on search only when immediate bulk reading is justified.

## Offline maintenance

The interactive manager is part of `memory-mcp`. The separate low-level `memory-maintenance` command remains for recovery operations. `inspect` is read-only and does not reserve or modify the store. Stop every MCP instance before `backup`, `restore`, or `rebuild-fts`; those operations reserve the database path exclusively. Use an explicit absolute path:

```bash
go run ./cmd/memory-maintenance --operation inspect --db /absolute/path/to/memory.db
go run ./cmd/memory-maintenance --operation backup --db /absolute/path/to/memory.db
go run ./cmd/memory-maintenance --operation restore --db /absolute/path/to/memory.db --backup /absolute/path/to/snapshot.db
go run ./cmd/memory-maintenance --operation rebuild-fts --db /absolute/path/to/memory.db
```

Backup and rebuild require an existing recognized store and never apply runtime migrations as a side effect. A backup includes a `.manifest` with its filename, size, SHA-256 checksum, and creation time. Restore rejects a missing or mismatched manifest before quarantining the current store.

## Documentation

AI-first operational memory lives in `docs/ai/`. Future coding agents should start with `docs/ai/README.md`.

## Redistributable Skill

The [shared skill](skills/project-memory-mcp/SKILL.md) ships with both clients' plugins. Keep the entire folder together for standalone use.
