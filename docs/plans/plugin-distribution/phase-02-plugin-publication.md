# Phase 2 — Install and update Project Memory from both clients

Status: IMPLEMENTED

Implementation profile: strong

Reason: One release must work through two different client installers without changing the signed executable or separating users from their existing data.

## Outcome and prerequisites

Use the [phase 1](phase-01-release-builds.md) artifact pair, version, commit and digests. Follow the [distribution decision](README.md#distribution) before publishing. Users install one native package with one server and one skill. A fresh machine needs no Go installation, repository checkout, manual MCP registration or skill links. Server logic, SQLite schema, offline maintenance and enrichment behavior stay unchanged.

## Checkpoints

### C1 — Assemble the installable packages

- Add a packaging target alongside the release builds. Stage a clean versioned directory per platform in `dist/` from an explicit file list. Copy the matching verified binary into `bin/memory-mcp` and the complete tracked `skills/project-memory-mcp/` tree from the same commit, including references and agent metadata. Preserve executable modes. Exclude local settings, databases, credentials, unrelated binaries and external symlinks.
- Provide a shared plugin directory for both clients with client-specific manifests and stdio launch configuration. Use the supported [Codex plugin layout](https://developers.openai.com/plugins/build/plugins) and [Claude Code plugin conventions](https://code.claude.com/docs/en/plugins-reference). Keep client-specific paths separate where expansion differs. Resolve the launcher from the installed plugin root, including paths with spaces. Verify each client discovers the server exactly once. Use the logical alias `project-memory` and the existing skill name. Match plugin metadata to the release version.
- Use a small bundled launcher only for configuration and execution. Preserve an explicit absolute `MEMORY_DB_PATH` when supplied. For fresh installs derive the absolute default from the user's home, under `Library/Application Support/ProjectMemory/memory.db` on macOS and `.local/share/project-memory/memory.db` on Linux. Fail if home is needed but unavailable or an explicit path is invalid. Never fall back to another store on error. Keep data outside plugin caches. Execute the packaged binary without arguments, preserving stdio, environment and exit status. Keep the existing direct binary requirement for an explicit absolute path.
- Include both marketplace indexes pointing at the same local plugin directory in each platform package. Validate actual installed paths and supported manifest fields with current clients. Archive the complete installable trees separately, retaining hidden files and executable modes.

Exit evidence includes exact file inventory, metadata and digest checks after extraction and native launch tests on both systems. Exercise a missing binary, invalid override, clean home and a valid custom path containing spaces using temporary fixtures. Fail before publishing a mismatched package.

### C2 — Prove installation and upgrades

Use isolated client profiles and synthetic stores. Install the staged marketplace in Codex and Claude Code on an Apple Silicon Mac. Check both local installs on Linux x86-64 using the separate package. Record client versions, actual commands, installed paths and names. Test from outside the source checkout.

1. Open a new session, confirm one skill and one MCP registration per client, load the skill reference, and check `memory.server.info`. Initialize a fresh database in one client before connecting the other.
2. Write a unique synthetic memory with enrichment disabled in a test project through one client and retrieve it through the other. Check isolation using a second project. Server identity alone cannot establish database identity.
3. Exercise an existing custom database with a known record. Document a working per-client path override before disabling previous manual registrations and skill links. Keep original settings recoverable. Never move a user's data or silently start a replacement store. If clients cannot pass an override, return to the maintainer before adding a configuration mechanism.
4. Update from a staged earlier version, restart both clients and retrieve the original record. Confirm the new server and skill versions by inspecting runtime version and installed skill content. Uninstall and verify the external store survives. Document stopping all instances before a schema migration and starting one first.

Exit evidence includes clean installation and upgrade results for both clients, the shared record and the unchanged custom path. State the Apple Silicon requirement in both marketplace listings. Update the README installation, manual migration, update and removal instructions and the affected AI client and development guides. Preserve standalone setup.

### C3 — Publish the verified version

- Extend the trusted release workflow. Stage the two platform archives and SHA-256 checksums in a draft GitHub Release. Verify the downloaded archives against the tested inputs. Only the publication job needs repository write access. Keep signing credentials out of it.
- Publish the release and promote the Apple Silicon catalog according to the [distribution decision](README.md#distribution) only after all checks pass and the maintainer authorizes the initial publication. Serialize promotion and reject an older run replacing a newer version. Keep both client catalogs and the plugin tree in one revision.
- If promotion fails, leave the prior marketplace revision usable and retry with the exact verified release assets. Never overwrite different bytes under an existing version. Document restoring the previous catalog revision for new installs and issuing a corrected higher version for existing users. Do not roll back or remove databases.

Exit evidence includes the GitHub Release, catalog revision, successful comparison of published and accepted binaries, and a rehearsal where a failed check leaves the previous catalog untouched.

## Completion proof and decisions

Perform the [final installation probe](README.md#completion-proof) through the published source and record results with timings. Review the final publication permissions, package contents and data path behavior under the [shared review rule](README.md#review-and-handoff). If installing the signed executable requires bypassing macOS protections or a client cannot run the packaged server, stop promotion and return the evidence to the maintainer before changing delivery mechanisms.

## Implementation record

### C1 — Package assembly

- Planned checkpoint from d4214ce through ee85bbb on codex/plugin-distribution. The maintainer chose the same Git repository. The generated catalog targets its marketplace branch. First publication still requires approval.
- Packaged run 49543627227's inspected candidate and the three tracked skill files at c83d98d (2.4 s). Compared all 11 entries per archive, executable modes, exact binary and skill bytes. A mutated Linux input was refused (0.4 s). Apple notarization verification succeeded after extraction.
- Both platforms passed default, custom path with spaces, missing executable, empty and relative path checks (1.7 s including the raw macOS check). Docker emulated Linux x86-64 on Apple Silicon. Both clients connected in isolated profiles. Codex 0.177.3 needed a portable relative executable plus the Codex environment overlay. The legacy manifest alone left the launcher path unresolved. Claude Code 2.1.325 uses its inline server.
- Next C2 covers upgrades, data persistence and cross-client tools. No unresolved C1 failures. Public directory submission checks are outside the private marketplace scope.

### C2 — Client journeys

- Planned checkpoint from 9c381d0 through 4ce93cc. The README contains the exact CLI commands. Isolated HOME, CODEX_HOME and CLAUDE_CONFIG_DIR profiles used separate working directories. Codex CLI 0.177.3 and Claude Code 2.1.325 each discovered one skill and one MCP server, with caches under each client's plugins/cache/project-memory-tools/project-memory/<version>. Claude also reads local sources in place.
- Built fixture 0.1.0 from the parent of 7b44ec7 with its tracked skill. Installed it from a staged catalog, wrote synthetic data with enrichment disabled via the Codex app server, read it via Claude Code and verified an empty second project. Replaced with the accepted 0.2.0 package. Both clients retrieved the original record after restart. Checked the default and custom paths with spaces, then uninstalled both and checked both database files. Claude used loopback model responses to drive real tool calls without paid inference.
- Local archive journey passed on macOS (6 s) and in a network-isolated Linux x86-64 container under emulation (about 1 minute). A staged Git upgrade on Mac verified both clients' installed skill bytes and retained records. Git metadata after two versions used 9.7 MiB in Codex and 4.8 MiB in Claude. The harness initially asserted during startup, then waited for the connected status and completed (9.3 s + 3 s). No product changes needed.
- Next C3 has maintainer authorization for v0.2.0 and marketplace on xEsk/mcp-ai-memory after checks. No unresolved client failures. Recheck the published sources before plan acceptance.

### C3 — Published and verified

- Started at 3be2953. Implementation and protected tag v0.2.0 point to e5f296c. The maintainer approved public distribution and reviewed the release environment. The local guarded verify passed in 12.5 s, including 13 race-tested packages. Bash syntax and actionlint passed. The local bare Git rehearsal with simulated release downloads caught a changed file before publication, preserved the existing catalog on failure, rejected a downgrade and left an identical retry unchanged. Fixed an empty-array incompatibility in the rehearsal before tagging.
- [Run 49660870576](https://github.com/xEsk/mcp-ai-memory/actions/runs/49660870576) passed verification (105 s), native Mac and Linux checks (67 s and 37 s), signing and Apple notarization (40 s), packaging (13 s), clean Mac inspection (10 s) and publication (17 s). The [public release](https://github.com/xEsk/mcp-ai-memory/releases/tag/v0.2.0) and [marketplace revision](https://github.com/xEsk/mcp-ai-memory/commit/222a150b5d6cbbd44355f7ade6630393946432a3) use the same signed Mac executable.
- Final proof used clean profiles outside the source checkout. Both downloads passed SHA-256 and the Mac passed online notarization verification. Public Git installs on Apple Silicon took 8.7 s for both clients and shared-record checks. The separate Linux archive passed the same checks in an isolated x86-64 container under emulation (13.4 s). Codex 0.177.3 and Claude Code 2.1.325 each installed one server and one skill. Codex wrote a synthetic record and Claude retrieved it through real MCP calls driven by loopback model fixtures. All four installed binary digests matched the protected job log. The 11-file Mac catalog excludes Linux. The Mac and Linux downloads measured 4,876,332 and 5,144,007 bytes. Mac Git metadata occupied 5.1 MiB for Codex and 5.2 MiB for Claude. C2 covers the staged upgrade for this first release.
- Self-reviewed permissions, temporary stores, artifact provenance and branch promotion. No independent reviewer was used. Hosted ARM64 capacity can delay future jobs. No pending phase work or secondary worktree.
