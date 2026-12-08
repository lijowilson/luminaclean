# LuminaClean development instructions

Last consolidated: 2026-12-03. Applies to human and AI contributors, including a new ChatGPT conversation or Codex session.

## Start here
1. Read [project status](docs/PROJECT_STATUS.md), [requirements](docs/REQUIREMENTS.md), [architecture](docs/ARCHITECTURE.md), [roadmap](docs/ROADMAP.md) [version history](docs/VERSION_HISTORY.md) and relevant design notes. Inspect actual source and current GitHub state; do not rely on chat summaries as evidence.
2. Current authorized development branch: `feature/background-ai-verification`. Do not edit, merge into, or push to `main`, create or delete branches, or force-push without explicit owner approval. This restriction is for the current development phase; future changes require updated instructions.
3. Check remote head and latest applicable CI before changing code. Documentation-only commits may have no run; find the most recent code/workflow run in ancestry. Avoid pushing while CI is active because a new code push can cancel an existing run. Pure documentation changes are excluded by the workflow; verify that the diff contains only ignored paths. If work has advanced, reconcile instead of overwriting it.
4. Work on the approved background verification follow-up, keep commits focused, and preserve existing working functionality. Do not implement Phase 3 or later without explicit approval. Market research may inform future proposals but is not implementation approval.
5. Report exact branch, commit and CI URL/status, tests actually executed, known gaps and physical-device checks. Never label a queued build or uninspected artifact as passed. Update the status document after every change; use dated snapshots and live verification.

## Product principles
Keep the memories. Lose the clutter. Prioritize fast, understandable, local photo cleanup. Make AI advisory, optional manual review easy, and direct bulk deletion available. Phase 2 includes optional single-photo comparison with zoom. Bulk deletion remains available without individual review. Side-by-side comparison and advanced editing remain deferred. Reuse the deletion engine rather than rewriting it for UI changes. Sage-green adaptive UI and approved Lumina Aperture icon are the design baseline. No copied competitor assets or unverified claims of trademark clearance.

## Non-negotiable safety
- Never delete automatically. Require explicit app confirmation and native PhotoKit approval; validate exact selected IDs and current keeper/favorite protection before submitting.
- Keep at least one photo in each group and never delete favorites under the current policy. Preserve deliberate manual choices during background AI review; false-positive removal must unmark affected photos. Explain intentional resets when regrouping or selecting all recommended.
- Prevent stale results, conflicting regroup/AI/deletion writes and duplicate requests. Preserve cancellation, permission handling, actual analyzed/skipped counts and honest progress. No fabricated percentages or savings.
- Keep photo analysis on-device; no uploading photo content, network fetching of iCloud-only images for scanning, analytics or external AI without explicit product/privacy approval. Never commit private photos, credentials, tokens or signing secrets.
- Use public APIs, availability checks, bounded concurrency and memory, lazy thumbnails, adaptive semantic colors, VoiceOver, Dynamic Type and Reduce Motion. Preserve fallback quality scoring for unsupported Apple Intelligence devices.
- Simulator fixtures are debug-only and must never delete real photos. Treat mock tests as logic checks, not proof of real PhotoKit behavior.

## Build and test
Use the Xcode 27 toolchain configured in CI, deployment target iOS 17+. SwiftUI, Swift concurrency, PhotoKit and Vision; use existing protocols for dependency injection and Swift Testing suites. Run the applicable tests and asset checks before claiming verification. For code changes, feature-branch pushes trigger `.github/workflows/ios-ci.yml`. Markdown and docs-only pushes do not. Keep CI visual previews and test artifacts available; do not weaken tests to make the pipeline green. See architecture for the command and status for the performance baseline.

## Mandatory documentation and version management
For every change (enhancement, fix, refactor, test, CI, design or documentation), review README.md, AGENTS.md, docs/ARCHITECTURE.md, docs/REQUIREMENTS.md, docs/ROADMAP.md, docs/PROJECT_STATUS.md, docs/VERSION_HISTORY.md and relevant design notes. Update every affected document in the same commit; do not rewrite unaffected documents merely to change a date. Record even documentation-only and CI-only changes in the version history under the current version. Documentation is part of the definition of done.

- Use MAJOR.MINOR.PATCH for future app versions. Every distinct enhancement increments MINOR by one and resets PATCH to zero. Bug fixes without new functionality increment PATCH. Major changes require explicit owner approval. Tests/refactors/CI-only/doc-only work without app behavior changes do not bump the marketing version; record them under the current version.
- Update effective MARKETING_VERSION and CURRENT_PROJECT_VERSION in LuminaClean.xcodeproj/project.pbxproj whenever an app version changes. Keep applicable Debug and Release settings consistent; increment the build number monotonically for each new versioned app change, including fixes. Verify effective settings and never reuse a previously assigned build number. Identical CI reruns do not create a new version.
- Maintain docs/VERSION_HISTORY.md as the canonical register: version, build, date, phase, included enhancements/fixes, technical or documentation changes, commit/CI references when available, validation status, known gaps and release status. Do not invent historical version assignments. Versions remain unreleased until authorized.
- Before committing, check the diff against requirements and architecture, update status/roadmap and relevant design notes, and verify that version/build settings match the register. Include these changes atomically with code. After CI completes, record actual outcome and commit/run references in a docs-only follow-up (no version bump or new CI); coalesce bookkeeping without recursively logging the bookkeeping itself.
- No tags, releases, main merges or App Store submissions without explicit approval. Do not interrupt active CI for a version bump. Docs-only commits remain excluded from CI.

## Handoff
Keep README for onboarding, requirements for product acceptance criteria, architecture for implementation details, roadmap for approved/deferred scope, status for evidence and next steps. Update the correct file rather than duplicating contradictory status. Preserve the current phase gate: green CI plus physical-iPhone verification. If a request is ambiguous, make reversible low-risk progress and state assumptions; ask before expanding scope or destructive repository actions.
