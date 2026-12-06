# LuminaClean roadmap

Updated 2026-12-07. Planning only; phases 3–7 are not implemented by this document.

## Phase 2 — Review experience
Complete the scan-to-results transition, adaptive sage-green results, simple manual keep/delete overrides and bulk cleanup, accessibility and regression coverage. Preserve actual scan counts, favorite and last-keeper safeguards, on-device processing and explicit PhotoKit deletion confirmation. Gate: green CI and physical-device validation (including limited library access, iCloud-only assets, light/dark, VoiceOver and Reduce Motion).

- Centralize adaptive palette, semantic colors, orb gradient and reusable layout tokens in `LuminaClean/DesignSystem/AppTheme.swift`; preserve existing appearance.
- Initial grouping and quality scoring remain on the scanning screen with real status; show a brief completion checkmark (or skip with Reduce Motion), then reveal results. Optional multimodal verification continues separately. Validate transition, cancellation and both appearances.
- Results refinement: adaptive summary metrics, distinct empty/all-skipped/partial-analysis states, marked-group filter, recommended keeper indicators and explicit marked-photo review before deletion confirmation. Add simulator-only populated/all-skipped previews and regression coverage; validate CI and physical device before sign-off.
- **Bulk cleanup UI refinement and optional manual review (implemented; CI #23 passed; device and remaining regression validation pending):**
  - Offer two clear results actions: “Delete N marked photos” for quick bulk cleanup and “Review selected photos” for optional manual inspection. Do not require visiting every group or photo. Both paths require explicit confirmation, including native PhotoKit confirmation; never delete automatically.
  - Support large selections (acceptance scenario: approximately 3,000 marked photos across 1,500 groups). Provide select all recommended photos and clear all selections, while retaining at least one keeper in every group and respecting favorite protection.
  - Keep the manual review interface simple: allow users to retain any photo, disregard the AI-suggested keeper and retain multiple photos. Manual choices take precedence over background AI updates; intentional selection resets must be clearly communicated. Optional single-photo comparison, pinch and button zoom, and an explicit Keep action are included in Phase 2. Side-by-side comparison remains deferred.
  - Revalidate the exact selected asset IDs and keeper/favorite safeguards before deletion; prevent stale selections and conflicting AI/regrouping updates. Disable repeated deletion submissions while a request is active.
  - Use lazy thumbnail loading and bounded memory; avoid loading all full-resolution images. Show an honest in-progress indicator (indeterminate if PhotoKit does not expose granular progress), handle cancellation and errors, and report confirmed deletion counts without claiming unverified success.
  - Add regression coverage for large selections, selection reset, keeper/favorite protection, confirmation cancellation and deletion failure; verify performance and usability on a physical iPhone.
- Results and deletion clarity: show the suggested keeper first, remove generated reasons, explain Apple Photos confirmation and report the outcome.
- Accessibility and regression review: group-detail controls and confirmation safeguards updated, with automated regressions added. [CI #26](https://github.com/lijowilson/luminaclean/actions/runs/47004915709): in progress; physical-device checks remain part of the gate.
- Cancel Scan: immediate return to idle, cancellation propagation, stale-result protection and regression coverage; CI run #18 passed. Physical-device validation remains pending.
- **App logo and iOS app icon redesign (approved Lumina Aperture implemented; CI #25 passed; device validation pending):**
  - Explore distinctive, premium logo/icon concepts reflecting photo organization, intelligent cleanup and the sage-green brand; avoid generic trash-bin imagery.
  - Review concepts with the user before selecting the final direction. Maintain a recognizable silhouette, strong contrast and legibility at small Home Screen and Settings sizes.
  - Prepare the approved icon assets for the iOS asset catalog, including applicable appearance variants; preview on a physical iPhone and prepare an App Store-ready icon direction.
  - Validate icon rendering and consistency with the centralized design system before final device validation.
- After existing CI validation, optimize CI: exclude documentation-only pushes (`docs/**` and `**/*.md`); mixed code/documentation and workflow changes must still trigger CI. Benchmark simulator preboot and disabling parallel tests, separate build/test timing, evaluate on-demand visual previews and caching. Compare against run #17 baseline (6m31s build/test, 11m25s overall). Preserve all tests and visual preview capability; verify green CI and final physical-device validation before sign-off.

For the current task queue and CI snapshot, see [PROJECT_STATUS.md](PROJECT_STATUS.md). For acceptance criteria, see [REQUIREMENTS.md](REQUIREMENTS.md). Remaining Phase 2 sequence: accessibility and regression review, CI performance optimization, physical-iPhone testing, sign-off. Do not begin Phase 3 implementation without explicit approval after market research.

## Phase 3 — Advanced photo intelligence
**On hold pending market research and value proposition validation.**
- Evaluate side-by-side comparison, synchronized zoom and deeper inspection if research demonstrates demand beyond the optional Phase 2 comparison sheet.
- Evaluate on-device blur, exposure and near-duplicate ranking; recommendations remain advisory.
- Categorize screenshots using metadata and optional local OCR; avoid retaining recognized sensitive text unnecessarily.
- Batch review with undoable marks, favorite protection and explicit deletion review. Measure false positives and review time on representative libraries.

## Phase 4 — Video intelligence
- Identify large, long and similar videos using available metadata and sampled frames, with bounded memory and cancellation.
- Investigate compression as an opt-in export workflow; preserve originals until explicit review and confirmation. Validate quality, HDR and metadata handling.

## Phase 5 — Storage intelligence
- Explain estimated reclaimable storage separately from measured local bytes; account for optimized iCloud assets, Recently Deleted and unavailable resources.
- Avoid private APIs and unsupported claims about device-wide storage or guaranteed savings.

## Phase 6 — Ongoing maintenance
- Incremental scans and PhotoKit change observation; invalidate cached results on library or algorithm changes.
- Opt-in reminders, privacy-safe widgets, Shortcuts, local scan history and bounded cache with clear reset controls.
- Background execution is opportunistic; never promise continuous scans or unattended deletion.

## Phase 7 — App Store readiness and monetization
- Accessibility, performance, localization, permission explanations, privacy disclosures, support and release testing. The in-app Privacy Policy was brought forward to Phase 2. Public policy hosting and App Store privacy metadata remain release work.
- Evaluate transparent free/paid tiers and StoreKit purchase restoration; avoid misleading savings, coercive paywalls and surprise subscriptions.
- Validate App Review requirements and physical-device behavior before release.

## Competitor research
Pending Phase 2 completion. Record dated official store evidence, ratings/review counts, Android install bands, available credible iOS download estimates, review themes, native alternatives, PhotoKit feasibility, evidence limitations and prioritized opportunities. Popularity proxies are not direct measures of feature demand.

## Matching calibration follow-up

The Phase 2 selector uses provisional distances (0.25 / 0.50 / 0.61). Mac Vision calibration supported testing the lower upper cutoff. Verify the extra matches and AI review behavior on an iPhone before confirming it.
