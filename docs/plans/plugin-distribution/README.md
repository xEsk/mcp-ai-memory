# Project Memory plugin distribution

Status: IMPLEMENTED

Classification: CRITICAL — release infrastructure, signing authority and local data selection.

## Objective

Let a Mac user add a distribution source, install Project Memory in Codex or Claude Code and use the bundled server and skill without a compiler or manual registration. Users of both clients should see the same local memories for the same project. Keep the existing manual installation available.

The [release workflow](../../../.github/workflows/release.yml) packages and publishes verified protected tags. The [server](../../../cmd/memory-mcp/main.go) and [shared skill](../../../skills/project-memory-mcp/SKILL.md) already exist. The launcher supplies the absolute database path required by [runtime configuration](../../../internal/app/config.go).

## Delivery order

1. [Produce verified release binaries](phase-01-release-builds.md) — a trusted GitHub run produces a signed and notarized macOS executable for Apple Silicon and a separate Linux x86-64 executable.
2. [Install and update the plugin](phase-02-plugin-publication.md) — consume those exact artifacts and the matching skill revision, validate the client journeys and publish. No recompilation during packaging or installation.

Accept phase 1 before phase 2. A maintainer can rehearse the first phase without making a release. Keep a versioned release tied to one reviewed commit, including both client manifests, catalogs where versioned, server identity and skill contents.

## Distribution

- Ship the Mac plugin only for Apple Silicon (`darwin/arm64`). Offer Linux x86-64 as a separate installable GitHub Release archive with local marketplace metadata. A temporary stripped build of the current source measured 12.39 MB for Apple Silicon and 12.78 MB Linux (5.16 and 5.39 MB with gzip). Bundling Linux would roughly double the Mac download. These are binary measurements before Developer ID signing, not final archive sizes.
- Use a dedicated `marketplace` branch in `xEsk/mcp-ai-memory`. Keep generated binaries off main. Publish the Mac plugin and both catalogs together, under `.agents/plugins/marketplace.json` and `.claude-plugin/marketplace.json`. Check [Codex branch selection](https://developers.openai.com/plugins/build/plugins) with `codex plugin marketplace add xEsk/mcp-ai-memory --ref marketplace` and [Claude Code branch selection](https://code.claude.com/docs/en/plugins/install) with `/plugin marketplace add xEsk/mcp-ai-memory#marketplace`. Verify refresh on both clients and measure actual download size across updates, including Git history. Obtain maintainer authorization before the first publication.
- Preserve the existing standalone server contract. Default paths are plugin-only. Each user's local store survives plugin replacement. No credentials, local database or personal configuration travel with the package.
- Exclude Intel Macs, Windows, Linux ARM, separate monitor and maintenance tools, hosted memory, public directory submission and a standalone installer.

## Completion proof

From a clean Apple Silicon Mac outside the build environment, install through the actual marketplace with no prior MCP or skill setup. Confirm both clients can use one synthetic memory across a version update, and verify the installed binary digest against the signed release. Confirm normal macOS launch without security overrides. On a clean Linux x86-64 environment, install the separate archive and verify the same server version and working skill. Inspect the downloaded Mac package independently to confirm that it contains only the arm64 Mach-O server and no Linux executable. Record client versions, release and catalog references, installed sizes and results. A staged update can prove upgrade behavior for the first release.

## Review and handoff

The maintainer owns the publication destination, release authority and Apple credentials. No unsigned fallback or automatic migration of personal data. Use independent review of the affected trust boundaries and final diff when available. Otherwise record explicit self-review and its limitation. Missing real signing, client or platform evidence stays open.

[Version 0.2.0](https://github.com/xEsk/mcp-ai-memory/releases/tag/v0.2.0) is published. See [final evidence](phase-02-plugin-publication.md#c3--published-and-verified), [installation instructions](../../../README.md#install-the-project-memory-plugin) and [release operations](../../ai/development-guide.md#publish-and-recover).
