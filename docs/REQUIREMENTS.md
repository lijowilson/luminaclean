# LuminaClean product requirements

Approved Phase 2 scope consolidated 2026-12-03. These are acceptance criteria, not blanket claims that every criterion is already verified. Current evidence and gaps are in PROJECT_STATUS.md.

## Goal and scope
Help users rapidly find similar photos and keep what matters. Native iPhone experience, on-device intelligence, explicit user control. The default path should require minimal effort even for thousands of photos. Preserve current sage-green design. No account/server dependency, advanced comparison UI or Phase 3 implementation in the current phase.

| ID | Requirement / acceptance criteria |
|---|---|
| SC-01 | Request read/write Photos access; handle denied/restricted and limited access, and recheck after permission changes. Scan only eligible accessible images. |
| SC-02 | Display real processed, eligible, analyzed and skipped counts, actual progress, throughput and ETA only when supportable; distinguish analysis from grouping and scoring. Explain iCloud-only/unreadable assets and never claim they were analyzed. |
| SC-03 | Cancel Scan immediately returns to idle, clears in-progress results and prevents stale workers from overwriting a restarted scan. No deletion from scanning. |
| SC-04 | Initial groups and scoring ready before results. Brief completion state; respect Reduce Motion and differentiate all-skipped/empty outcomes. |
| AI-01 | Recommend a quality keeper per similar group using local Vision; optional multimodal Apple Intelligence default on when supported, clear unavailable state and manual opt-out. Fallback works without multimodal capability. |
| AI-02 | Background AI can refine recommendations and safely remove false-positive groups; manual keep/delete decisions take precedence over recommendation changes. No automatic deletion. Display recommendations as advisory and omit unverified reasons. List Apple Intelligence-verified groups in a separate results section with an accessible AI verified label, and distinguish the actual AI-suggested keeper from a fallback keeper. |
| AI-03 | Let users request continued execution for the current on-device verification pass. Support Personal Team signing and submit continued tasks with the queue strategy. Report real processed-group progress, retain the cursor during in-session pauses and handle denial, expiration and manual resume. Apply the same AI review distance cutoff in both app states. The provisional device test cutoff is 0.50, inclusive. Wider matches keep their Vision suggestions. Space background requests and report progress against the eligible queue. Retry a throttled background group with exponential backoff and retain the unfinished group if the retry cap or a background inference failure pauses verification. Background execution remains subject to iOS permission and resource limits. Deletion still requires foreground review and confirmation. |
| RV-01 | Show summary metrics, actual groups, recommendation indicators, marked group filter, settings/rescan and useful empty/partial states. |
| RV-02 | Direct Delete N marked photos plus optional Review selected photos. User can keep any marked photo, disregard the recommendation and retain multiple photos; no need to visit every group. |
| RV-03 | Select all recommended and clear all; disclose intentional reset of manual marks on regroup/settings changes or reapplying recommendations. |
| RV-05 | Offer three named match styles without showing numeric thresholds. Apply the chosen style on tap or release, support VoiceOver adjustments, and explain broader matching. |
| RV-04 | Optional comparison within a similar group shows one photo at a time, with previous/next navigation, pinch and accessible zoom buttons, recommendation and mark status, and an explicit Keep action. Side-by-side and synchronized zoom remain future proposals. |
| DL-01 | Explicit app confirmation and native PhotoKit approval for both bulk and group deletion. Explain the handoff to Apple Photos. Confirmed IDs must match the submission exactly; reject stale selections. |
| DL-02 | Always retain at least one keeper per group. Favorites excluded from automatic and manual deletion even when included in comparison. Revalidate at deletion time. |
| DL-03 | Prevent concurrent deletion requests and stale/conflicting AI/regroup writes. Cancel/failure must not increment confirmed deletion totals; update results only after success and show the confirmed count. Tell users if native approval was cancelled. |
| DL-04 | Support approximately 3,000 marked photos across 1,500 groups without mandatory individual inspection, excessive memory or misleading progress. Lazy thumbnails, bounded work, honest indeterminate deletion progress; real-device performance validation required. |
| UI-01 | Adaptive sage-green palette and reusable design tokens, light/dark legibility, VoiceOver, Dynamic Type, Reduce Motion, clear button states and safe destructive actions. The organic scan aura expands and contracts around a steady percentage. Display only one contextual scan message at a time. |
| UI-02 | Approved first Lumina Aperture logo, sage/coral and central sparkle; default/dark/tinted assets, 1024 px, small-size legibility and real-device appearance. No competitor asset copying. Trademark clearance not yet performed. |
| PR-01 | On-device analysis only, no unnecessary photo retention or network downloads of cloud-only scan assets. No private APIs, uploads or secret-bearing logs. |
| PR-02 | Provide an accessible in-app privacy policy before Photos authorization. Disclose local analysis, potential iCloud preview retrieval, deletion approval and permission controls. A public policy URL is required before App Store submission. |
| QA-01 | Swift Testing regression coverage for cancellation, permissions, results states, AI capability, selection/reset, favorite/last keeper, stale confirmation, cancellation/failure/success and manual overrides. |
| QA-02 | Feature-branch green CI, visual previews and final physical-iPhone checks before Phase 2 sign-off; no bypassing tests. |

## Physical-device acceptance checklist
- Authorized, limited and denied permissions; changing access and returning to app.
- Empty, all-skipped, mixed local/iCloud library, large photo library and real scan cancellation/restart.
- Compare actual counts with known fixture/photo counts. AI unavailable and supported; manual opt-out; AI pause, resume at the next unfinished group, switching apps, screen lock, Live Activity cancellation, and manual selection preservation. Compare counters before and after the background period.
- Clear all and reselect; compare photos, pinch/pan and use zoom buttons, keep multiple photos, protect favorites and the final keeper, and verify that changing photos resets zoom.
- On a disposable test library only: cancel app confirmation and native iOS confirmation; successful group and bulk deletion; failure/error handling; no duplicate request; large-selection performance and counts. Do not use irreplaceable personal photos for destructive testing.
- Home Screen icon in supported appearance modes, light/dark UI, VoiceOver, Dynamic Type, Reduce Motion and small-screen layouts.

## Phase gates
Phase 2 completes only when acceptance and evidence are reviewed with the owner. Phase 3 remains on hold pending market research and value-proposition validation; phases 4–7 remain proposals. Prioritize measurable user value, differentiation from native Photos, feasibility and risk before future implementation.
