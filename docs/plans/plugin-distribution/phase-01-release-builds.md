# Phase 1 — Produce verified release binaries

Status: APPROVED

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
