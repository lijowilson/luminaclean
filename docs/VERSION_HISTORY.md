# LuminaClean version history and management

Established 2026-12-03. Canonical register of included changes; development versions are not published releases. See [AGENTS.md](../AGENTS.md) for mandatory workflow.

## Policy

| Change | Rule | Example |
|---|---|---|
| Enhancement | Increment minor, reset patch | 1.0.0 → 1.1.0 |
| Bug fix only | Increment patch | 1.1.0 → 1.1.1 |
| Major version | Explicit owner approval | 1.2.0 → 2.0.0 |
| Docs, test, CI or internal refactor only, no app behavior change | Keep app version; record change | 1.1.1 → 1.1.1 |

Increment the build number monotonically for every new versioned app change. No bump for documentation-only updates or identical CI reruns. Keep effective Xcode Debug/Release settings consistent. Each distinct enhancement receives a minor bump, independent of development phase. Update all affected documents atomically; append actual CI evidence via documentation-only follow-up. No tags or releases without approval.

## Current version — 1.9.1, build 18 — 2026-12-10

- Unreleased Phase 2 fix. On an explicit background rate limit, double the 2-second request spacing up to 128 seconds, honor a model reset time within the cap, and retry the same group. Log each cooldown, retry and deferral. Signed iPhone validation is pending.

- Build fix. Backoff logs capture immutable spacing values so Swift can compile the calls to Logger. The retry policy is unchanged.

## 1.9.0, build 17 — 2026-12-10

- Unreleased Phase 2 enhancement. Results list Apple Intelligence verified groups first in a separate section with a count. Marked groups filters both sections. Existing badges and group navigation remain available. The provisional model cutoff is 0.50 in both app states to make it easier to test with smaller libraries. The scan matching presets are unchanged. CI and device validation are pending.

## 1.8.2, build 16 — 2026-12-10

- Unreleased Phase 2 fix. Limit Apple Intelligence verification to Near-identical groups in both app states. Wider groups keep Vision recommendations and the progress total counts only queued model reviews.
- Retain continued task scheduling with two seconds between background groups with queue, app-state, throttle, per-group outcome and completion logs. Added regression coverage for foreground and background eligibility and the manual entry point. CI and signed iPhone validation are pending.

## 1.8.1, build 15 — 2026-12-10

- Removed Background Inference from Debug and Release signing so LuminaClean can use a Personal Team. Signed installation remains to be checked on iPhone.
- Fixed the Swift Testing assertion compilation error reported by [CI run #45](https://github.com/lijowilson/luminaclean/actions/runs/48403146002).

## 1.8.0, build 14 — 2026-12-10

- Background verification checks groups at the existing Near-identical Vision cutoff and automatically resumes wider matches in the foreground. The model waits at least 15 seconds after a group before starting another in the background. A short background rate limit allows one retry after 30–60 seconds, respecting the model's reset date when provided.
- Added a simulator regression for reviewing a close match ahead of wider groups, preserving counts and resuming deferred verification. Signed iPhone validation is pending. Personal Team signing still cannot grant the Background Inference entitlement.

## 1.7.0, build 13 — 2026-12-09

- Unreleased background inference capability fix. Added the iOS Background Inference entitlement to the app target and use the continued-task queue strategy when iOS cannot start the task immediately.
- [CI run #44](https://github.com/lijowilson/luminaclean/actions/runs/48395442227) passed the Xcode build, all 24 Swift Testing cases and visual preview capture/upload for [a2b037e](https://github.com/lijowilson/luminaclean/commit/a2b037e6a0ceb13daf4f41a6479f9f0d50f249a5). No simulator result proves the signed provisioning profile contains the entitlement. Apple Intelligence may still throttle or terminate background work; signed iPhone validation is pending.

## 1.6.2, build 12 — 2026-12-09

- Unreleased background verification fix. Space background requests and use a longer bounded cooldown for an explicit rate limit. A generic inference failure in the background preserves the unfinished group and resumes in the foreground.
- Added a regression for a generic model error during background verification. The [initial CI run](https://github.com/lijowilson/luminaclean/actions/runs/48277940164) found a Swift error-type inference issue. [a1baa2b](https://github.com/lijowilson/luminaclean/commit/a1baa2b98e32b6d16f7cb1cc856e58d2cdde31c8) corrected the error and passed [CI](https://github.com/lijowilson/luminaclean/actions/runs/48278220498), including the generic background model-error regression and visual preview capture. Physical iPhone validation remains pending.

## 1.6.1, build 11 — 2026-12-09

- Unreleased background verification fix. Apple Intelligence rate limits can trigger one short retry. If interrupted, the app retains the unfinished group and can resume when it returns to the foreground.
- Replaced the unsupported favorites symbol with a filled heart. Added a simulator regression for rate-limit recovery and preserving the progress cursor. [c2aa5fb](https://github.com/lijowilson/luminaclean/commit/c2aa5fb25e441d687db33dcb2ebfa86a4a468245) passed [CI](https://github.com/lijowilson/luminaclean/actions/runs/48273694363), including the new rate-limit regression and visual preview capture. Physical iPhone validation remains pending.

## 1.6.0, build 10 — 2026-12-09

- Unreleased scan and results update. Added an organic, in-and-out green aura around real scan progress and fixed overlapping scan messages.
- Restored AI verified groups and AI-suggested keeper labels. Added regression coverage for missing recommendations and fallback keepers after deletion.
- [91f3236](https://github.com/lijowilson/luminaclean/commit/91f3236291ebc88800f9084116b940315cf1ee4b) passed [CI #40](https://github.com/lijowilson/luminaclean/actions/runs/48190678400): Xcode build, all 22 simulator tests, and light and dark scan videos and screenshots. Physical iPhone validation pending.

## 1.5.0, build 9 — 2026-12-07

- Unreleased background verification follow-up. Optional continued processing for the current Apple Intelligence pass, with system progress and in-session resume. Regression covers resuming from the unfinished group.
- [1b1efa5](https://github.com/lijowilson/luminaclean/commit/1b1efa52950b68adb877fbe1ef601808fb7e417e) passed [CI #39](https://github.com/lijowilson/luminaclean/actions/runs/47749324373): Xcode build, 21 simulator tests and preview capture and upload. Physical iPhone validation pending. Progress remains in memory during the current scan session.

## 1.4.0, build 8 — 2026-12-07

- Phase 2, unreleased. Added optional comparison with previous/next navigation, pinch and button zoom, and manual Keep. Added regression coverage for repeated keep and late AI updates. Adjusted the completion transition to latch results when Reduce Motion is enabled.
- [7c7c867](https://github.com/lijowilson/luminaclean/commit/7c7c867bae3e12322cbc270de16b5d30e79933d5) passed [CI #38](https://github.com/lijowilson/luminaclean/actions/runs/47717646451): icon validation, Xcode 27 build, 20 simulator tests across two suites, and existing preview capture and upload. Physical iPhone validation pending.
- Documentation: added a dated iOS and Android competitor study and phased priorities to the roadmap; no app version change for the research.

## 1.3.1, build 7 — 2026-12-03

- Phase 2, unreleased. Reduced the provisional More matches cutoff from 0.75 to 0.61. The hard fixture sweep recovered all six expected pairs at 0.6034 (rounded), while broader matching increased mixed pairs in the public benchmark. See [hard fixture CI #36](https://github.com/lijowilson/luminaclean/actions/runs/47046726468).
- [Xcode CI #37](https://github.com/lijowilson/luminaclean/actions/runs/47047286844) passed. Physical iPhone validation pending.

## 1.3.0, build 6 — 2026-12-03

- Phase 2, unreleased. Added a three-stop Match style selector with provisional Vision cutoffs 0.25, 0.50 (default), and 0.75. Tap or release to regroup. Calibration and iPhone validation pending.
- Parent revision ba685af passed [CI #30](https://github.com/lijowilson/luminaclean/actions/runs/47020199169); The selector passed [CI #31](https://github.com/lijowilson/luminaclean/actions/runs/47032393759).

## 1.2.0, build 5 — 2026-12-03

- Phase 2, unreleased. Simplified group cards, removed generated explanations, clarified the native Photos approval step, and added a deletion outcome for success and native cancellation.
- Regression assertions verify the success count and distinguish native cancellation from a failure. Static checks passed. Xcode CI and physical-iPhone validation pending.
- CI #28 passed on the preview timing change before this revision. CI #29 passed the in-app Privacy Policy build before this revision.

## 1.1.0, build 4 — 2026-12-03

- Phase 2, unreleased.
- Added a Privacy Policy in the app toolbar that opens before Photos permission and works offline. It covers permissions, local processing, iCloud previews and approved deletion.
- Static diff and version checks passed. Xcode CI, device validation and the public App Store policy URL are pending.

## 1.0.2, build 3 — 2026-12-03

Phase 2, unreleased. Regroup cancellation propagates to clustering. Bulk review explains changed selections and active group updates. Ignore taps on photos or groups that have left the results. Added a delayed-tap regression test and exercised favorite and last-keeper protection against scanned groups. Code revision [018cb7c](https://github.com/lijowilson/luminaclean/commit/018cb7cf192b980dedba07c95ec00747c155fff4). [CI #27](https://github.com/lijowilson/luminaclean/actions/runs/47009192252) passed icon validation, Xcode build and tests, and visual capture and upload. Physical iPhone validation pending.

CI experiment: time preview commands and make scan videos opt-in via the feature-branch push’s head commit message. Feature pushes retain tests and all ten screenshots. App settings stay at 1.0.2, build 3. Compare against CI #27 after the first timed run.

## 1.0.1, build 2 — 2026-12-03

- Phase 2, unreleased.
- Fixes: make group marking controls accessible at larger text sizes, announce selection state, and disable protected actions. Require exact current confirmation IDs, re-fetch selected assets to check favorites and availability, and disregard late on-demand AI results after group membership changes.
- Coverage: stale confirmation, exact successful submission, cancellation and errors, manual marking after an AI keeper change, and false-positive removal.
- Validation: static diff and version checks completed. [Code revision 2b53bc3](https://github.com/lijowilson/luminaclean/commit/2b53bc39d79cf06ffdd1a411738a2937e4e56a6d); [CI #26](https://github.com/lijowilson/luminaclean/actions/runs/47004915709): build and tests passed, and the run was cancelled during visual capture. Physical-iPhone validation pending.

## 1.0 (legacy baseline, equivalent to 1.0.0), build 1

- Recorded: 2026-12-03; Phase 1 foundation and Phase 2 work to date; unreleased development baseline.
- Actual Xcode project settings: MARKETING_VERSION = 1.0; CURRENT_PROJECT_VERSION = 1. Do not invent historical version increments.
- Phase 1: local PhotoKit scan, Vision feature prints, similarity groups, quality recommendation, manual keep/delete and bulk/group deletion with native confirmation.
- Phase 2: adaptive sage theme, dynamic scan UI, cancellation, stale-result protection, scan completion transition, results summary/empty states/filter, optional review, restored direct bulk deletion, select all/clear all, manual-choice tracking and strengthened deletion safeguards.
- Approved Lumina Aperture: default, dark and tinted icon assets, asset catalog and generator. [Implementation](https://github.com/lijowilson/luminaclean/commit/a6259a24d1022e0b6afad0799c1ef5e654ee6047); [workflow fix](https://github.com/lijowilson/luminaclean/commit/265b7e58be5cbd155c266ae2302e0d50d7ebd7c0).
- Validation: [CI #23](https://github.com/lijowilson/luminaclean/actions/runs/46991962197) passed bulk UI tests; [CI #25](https://github.com/lijowilson/luminaclean/actions/runs/47001204972) passed icon source validation, build/test, visual capture and artifact upload. Actual iPhone validation, visual inspection and remaining regression/accessibility checks pending.
- Documentation: project handoff in [63a97b6](https://github.com/lijowilson/luminaclean/commit/63a97b62ebbdac6a2a4b44c8c456e6556966555f); mandatory documentation/version policy and CI #25 status recorded in this update. No app version bump for this policy change.
- Historical next task was accessibility and regression review, implemented in 1.0.1 above. Next enhancement from 1.0.1 becomes 1.1.0; next fix becomes 1.0.2; next versioned build is 3. Phase 3 remains on hold.

## Template for each future version (newest first)

### x.y.z — build N — YYYY-MM-DD
- Phase / release status:
- Enhancements:
- Fixes:
- Technical and documentation changes:
- Commit(s) / CI run(s):
- Tests and validation actually performed:
- Known limitations and remaining checks:
