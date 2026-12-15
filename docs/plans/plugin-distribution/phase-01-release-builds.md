# Phase 1 — Produce verified release binaries

Status: IMPLEMENTED

Implementation profile: strong

Reason: The workflow must keep signing credentials isolated while carrying the same executable through verification and distribution.

## Outcome and prerequisites

A maintainer can build a versioned candidate on GitHub Actions with a Developer ID signed and Apple-notarized macOS executable for Apple Silicon and a separate Linux x86-64 executable. This phase ends with downloadable workflow artifacts. Plugin assembly and publication belong to [phase 2](phase-02-plugin-publication.md).

Start from the [plan](README.md) and a reviewed source revision. The maintainer supplies a Developer ID Application identity with its private key and credentials for Apple's notary service through a restricted release environment. Ordinary Apple Development or App Store signing alone is insufficient. Verify the account and environment before a real signing run. No secrets belong in Git, logs, caches or downloadable files.

## Checkpoints

### C1 — Build and verify the release inputs

- Keep the existing Linux pull request and main checks in `.github/workflows/verify.yml`. Reuse its `go.mod` toolchain selection and `make verify` for the release revision. A separate release workflow isolates privileged work from routine verification. Allow a maintainer to rehearse on trusted main without publishing and use protected `vX.Y.Z` tags for release runs. Resolve one commit for all jobs. Reject a release tag that disagrees with the version in `internal/mcpserver/server.go` as observed through `memory.server.info`.
- Extend the Makefile with repeatable release builds under ignored `dist/`. Keep the normal developer build unchanged. Compile only `./cmd/memory-mcp` with `CGO_ENABLED=0`, `-trimpath` and `-ldflags="-s -w"`. Build `darwin/arm64` on an Apple Silicon runner and `linux/amd64` on Ubuntu. Keep the integrated manager intact.
- Use `file` to verify a single arm64 Mach-O and an x86-64 ELF. Launch the Mach-O on Apple Silicon and the ELF on Linux x86-64, using isolated temporary absolute database paths. Exercise MCP initialization and `memory.server.info` over stdio. Check identity, version and clean protocol output. Verify the wrong tag fails before signing.

Exit evidence includes the commit, version, successful verification, two runtime results and the two candidate binaries. Preserve executable permissions across artifact transfers.

### C2 — Sign and notarize the macOS candidate

- Limit signing to trusted, reviewed refs. Give verification jobs read access only. Keep credentials out of pull requests. Import the certificate into an ephemeral keychain on a fresh macOS runner. Use the protected environment only for signing. Remove the keychain and temporary credential files even on failure.
- Sign the arm64 Mach-O once with `codesign`, Developer ID Application, hardened runtime and secure timestamp. Check identity and signature with `codesign --verify --strict --verbose` and inspect signing metadata. Submit a ZIP containing that executable via `xcrun notarytool submit --wait`. Require an accepted result. Preserve the submission identifier. A standalone executable cannot carry a stapled ticket. Test online Gatekeeper assessment on a clean Mac with a quarantined copy.
- Retain the accepted executable unchanged. Record SHA-256, sizes, platform, source commit and version for both artifacts. Document the release trigger, protected environment setup, verification, failure and retry in the development guide. Follow [GitHub's signing guidance](https://docs.github.com/en/actions/how-tos/deploy/deploy-to-third-party-platforms/sign-xcode-applications) and [Apple's notarization workflow](https://developer.apple.com/documentation/security/customizing-the-notarization-workflow).

Exit evidence includes an accepted submission, a valid signature after download and matching artifact digests. A missing credential, refused submission or changed binary must leave no publishable release. Exercise a failure with disposable inputs without exposing credentials.

## Completion proof and decisions

Run the trusted rehearsal end to end. Inspect the downloaded artifacts independently of the build directory, repeat the macOS launch after signing, and record the workflow run, tools, timings and results. Review the final workflow permissions and credential cleanup independently when available. Follow the [shared review rule](README.md#review-and-handoff).

If the required identity, Apple access or trusted GitHub environment is unavailable, the maintainer decides how to provision it. Keep unsigned builds confined to development. Phase 2 publication requires the accepted artifacts and signing evidence.

## Implementation record

### C1 — Release inputs (planned checkpoint)

- Primary checkout `~/.codex/worktrees/plugin-distribution/mcp-ai-memory`, branch `codex/plugin-distribution`, single implementation owner. Baseline `db468e2`. Copied only the three plan files in `feb9d65`. Original main retains its README, AI guides, deleted historical plans/specs, audit and skill edits untouched.
- Start `feb9d65`, end and implementation commit `607b842`. Before implementation the release target was absent. Built both stripped binaries using Go 1.27.3 locally (~3 s including inspection). The Apple Silicon host and the Linux x86-64 executable under Docker emulation returned `mcp-project-memory` version `0.2.0` over stdio (under 1 s each). Tag `v0.2.1` failed as expected. File headers matched both targets.
- Guarded `make verify` passed in 14.1 s including 13 race-tested packages, path checks, command builds and formatting. No open local regressions. Hosted runners must still reproduce the native checks on the release revision. No release produced.
- Next C2 requires a trusted GitHub environment and Apple credentials. The separate marketplace destination is still pending. Do not copy the original checkout's unrelated dirty files into this branch.

### C2 — In progress, awaiting trusted rehearsal

- Started at 7b0c0fd. Implementation 1ba5a3e adds the protected job, Apple signing script, artifact inspection and operator instructions. No external publication, credential export or GitHub settings changes performed.
- Local proof on macOS: actionlint v1.7.9 (3.4 s), Bash syntax and YAML step parsing passed. A temporary archive round trip with the two actual binaries and a fixture submission ID preserved modes and checksums, and caught a modified ELF (1 s). The missing-secret and malformed-base64 cases stopped before keychain use. Disposable simulated security, codesign and notarytool responses covered rejection, modification after signing and acceptance with cleanup (2.3 s). These tests do not establish Apple trust.
- Boundary self-review covered protected refs, read-only permissions, pinned actions, step-only secrets, isolated keys and verification after download. Independent review has not been obtained.
- Still required: maintainer review and integration to main, protected environment setup per the development guide, a successful GitHub rehearsal with real Apple acceptance and fresh Mac assessment, and inspection of the resulting downloads. No authorized release run or published candidate exists yet. Keep C2 and phase 1 open. Phase 2 depends on that proof.

### C2 — Hosted ARM64 capacity blocked two attempts

- Revision `a81a3a7` reached remote main and `codex/plugin-distribution`. The protected release environment was configured. [Run 49530458508](https://github.com/xEsk/mcp-ai-memory/actions/runs/49530458508) passed verification (123 s), Linux x86-64 build and MCP check (50 s), and native Apple Silicon build and MCP check (70 s).
- Both attempts received release approval. GitHub cancelled the [initial signing job](https://github.com/xEsk/mcp-ai-memory/actions/runs/49530458508/job/152497846161) and the [second attempt](https://github.com/xEsk/mcp-ai-memory/actions/runs/49530458508/job/152508267639) before allocating a hosted macOS ARM64 runner. The second job spent 15 min 40 s waiting. No signing step ran, no notarization request was sent and inspection was skipped. No signed candidate or release exists.
- Paused on `codex/plugin-distribution-runner-hold` at the repeated infrastructure gate. Decide between a later retry on the existing runner and switching the hosted ARM64 image to macOS 26, which may share capacity constraints. After input artifacts expire, rerun the full workflow. C2 and phase 1 stay open until the trusted rehearsal and fresh inspection succeed. Phase 2 has not started.

### C2 — Accepted release rehearsal

- Resumed after 5b7369c with maintainer approval. a1fefb0 moved the hosted ARM64 jobs to macOS 26. a2eb1c2 exposed the signing identity through the disposable runner's keychain search list after the [identity lookup failure](https://github.com/xEsk/mcp-ai-memory/actions/runs/49539071526). c83d98d replaced the [app-only assessment failure](https://github.com/xEsk/mcp-ai-memory/actions/runs/49540139980/job/152536149150) with a real quarantined stdio launch while retaining online notarization verification.
- [Run 49543627227](https://github.com/xEsk/mcp-ai-memory/actions/runs/49543627227), revision c83d98d, passed on attempt 2. Verify took 117 s, native Apple Silicon and Linux builds with MCP checks 85 s and 39 s, and the protected candidate 37 s. The first inspection could not acquire a runner. Only inspection was retried and [passed on a fresh Mac](https://github.com/xEsk/mcp-ai-memory/actions/runs/49543627227/job/152580542662) in 10 s.
- Independently downloaded artifact 16881851398 (ZIP SHA-256 482253066afdc95cc211fb0af52dbd91ac67739509d05950c98c02f318b087c6). Both binary digests, manifest and Apple submission ID bb0a2155-1ffe-4dc8-98fd-9c14b892e146 matched the [protected job output](https://github.com/xEsk/mcp-ai-memory/actions/runs/49543627227/job/152541273220). Online codesign verification passed. Quarantined macOS and emulated Linux x86-64 launches returned 0.2.0 in 0.24 s and 0.78 s. Self-review only, no independent reviewer.
- Phase 2 consumes the unchanged binaries and tracked skill tree at c83d98d. No release or marketplace published. Hosted capacity remains variable.
