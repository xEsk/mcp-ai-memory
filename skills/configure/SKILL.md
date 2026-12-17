---
name: configure
description: Configure the Project Memory plugin for Codex and Claude Code. Use when the user asks to inspect or change the shared database, a separate database for one project, enrichment, model, API connection or embeddings.
disable-model-invocation: true
---

# Configure Project Memory

Use the installed plugin's `bin/settings.sh` (two directories above this skill directory). Run it with an absolute path, from the user's normal account. Never edit plugin caches, add MCP entries, source settings files, dump environment variables or print credentials.

1. Establish whether the change is shared or specific to Codex or Claude. If unclear, ask. Inspect the relevant layers with `settings.sh shared`, `settings.sh codex` and `settings.sh claude`. These report saved values, not the environment of a running server. Client values override shared ones. Claude's non-empty native overrides win over files. In Claude, a project database wins over all of these. An inherited MEMORY_DB_PATH always wins. Check for overrides before claiming a change took effect.
2. Run `settings.sh SCOPE KEY VALUE` for each requested change, passing the value as one safely quoted argument. Use `settings.sh SCOPE KEY --unset` to remove a setting and inherit it. Preserve all unrelated values. To change both clients, check existing client overrides and ask before removing conflicting ones.
3. For MEMORY_DB_PATH confirm the absolute path and verify it exists unless the user requested a new store. Never move, copy, delete or inspect database contents. Default location is memory.db beside the settings files. For a separate database in one project, use `settings.sh project DIRECTORY MEMORY_DB_PATH PATH`, or `--unset` as the path to remove it, and list the configured directories with `settings.sh project`. It covers the directory and everything below it, and only applies to Claude Code because Codex does not identify the project. Say that a new database starts empty and, inside a Git repository, offer to ignore the database and its sidecar files, for example `memory.db*`.
4. MEMORY_ENRICHER accepts heuristic or openai-compatible. Set MEMORY_LLM_MODEL as needed. MEMORY_EMBEDDINGS_ENABLED accepts true or false. MEMORY_EMBEDDING_MODEL selects the embedding model. Only change MEMORY_LLM_BASE_URL or MEMORY_EMBEDDING_BASE_URL to an endpoint the user explicitly trusts. Changing an endpoint can send data and credentials there.
5. For MEMORY_LLM_API_KEY, have the user enter it privately in a terminal using `settings.sh SCOPE MEMORY_LLM_API_KEY` with no value. Never request a secret in chat or put it in a command. For Claude-specific non-secret settings, offer `/plugin configure project-memory@project-memory-tools` in Claude Code.
6. Recheck the relevant layers. Explain any higher-priority override. Restart the affected client to reload. Verify with memory.server.info and, with permission, a known project. Do not write a test memory to a personal database.
