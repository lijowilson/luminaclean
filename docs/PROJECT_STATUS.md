# LuminaClean project status

Snapshot: 2026-12-03. The Match style change is based on [ba685af](https://github.com/lijowilson/luminaclean/commit/ba685af891d19e79c9873f7f751bff2f5da17b5e) on `feature/dynamic-scan-ui-and-results`. Verify current remote head and CI before resuming.

## Version management
Current configured app version: **1.3.0**, build **6**. See [VERSION_HISTORY.md](VERSION_HISTORY.md).

## Current objective
Finish Phase 2 review experience and validation. Product: fast local photo cleanup, AI recommendation with user control, bulk deletion and simple optional review. Phase 3 on hold pending market research. No main merge authorized.

| Workstream | Evidence / status |
|---|---|
| Adaptive design, dynamic scan UI, initial grouping and completion transition | Implemented; previous CI passed. Final accessibility/device check pending. |
| Cancel Scan | Implemented [a272787](https://github.com/lijowilson/luminaclean/commit/a272787b48e44721b571706eb30fe6f81cc43d00); CI #18 passed. |
| Results metrics, empty/partial states, marked filter, keeper indicator, review sheet | Implemented; sheet compile fix [b045085](https://github.com/lijowilson/luminaclean/commit/b045085f0dbd38fab267c9429e70009ff859802f); [CI #22](https://github.com/lijowilson/luminaclean/actions/runs/46989501895) passed. |
| Bulk deletion UI refinement | [b5c0c7f](https://github.com/lijowilson/luminaclean/commit/b5c0c7f49b793f26508f741d3f5614cbcf75d38f); [CI #23](https://github.com/lijowilson/luminaclean/actions/runs/46991962197) passed, including build/test and visual capture steps. Direct delete restored; optional review, select all/clear all, manual group tracking, confirmation snapshots, safety checks and progress implemented. |
| Logo redesign | First concept (Lumina Aperture) approved. [a6259a2](https://github.com/lijowilson/luminaclean/commit/a6259a24d1022e0b6afad0799c1ef5e654ee6047) adds traced default/dark/tinted icons, asset catalog and generator. CI #24 failed before jobs due to workflow formatting. Fix [265b7e5](https://github.com/lijowilson/luminaclean/commit/265b7e58be5cbd155c266ae2302e0d50d7ebd7c0); [CI #25](https://github.com/lijowilson/luminaclean/actions/runs/47001204972) passed: icon source validation, build/test, visual capture and upload all succeeded. Physical-iPhone appearance and trademark clearance remain pending. |
| Accessibility and regression review | Group-detail controls adapt to accessibility text sizes and identify marking separately from deletion. Regroup cancellation propagates to clustering. Bulk review explains changed selections and active group updates. Marking now requires current group and item membership. Exact selection and live favorite checks tightened. Added mock regressions for stale confirmation, success, cancellation, failure, and AI manual overrides. [CI #27](https://github.com/lijowilson/luminaclean/actions/runs/47009192252) passed Xcode build, tests and preview capture. Physical-device checks pending. |
| Match style selector | Implemented three provisional stops (0.25 / 0.50 / 0.75). Xcode CI and physical iPhone validation pending for this change; baseline [CI #30](https://github.com/lijowilson/luminaclean/actions/runs/47020199169) passed on ba685af. |
| Match calibration | The benchmark job in [CI #32](https://github.com/lijowilson/luminaclean/actions/runs/47037872894) passed. The eight fixtures produced 4/8, 8/8 and 8/8 expected pairs at the three presets with no wrong pairs. CI #33 passed the benchmark and skipped the simulator job. CI #34 passed the nine-image public pilot. All three preset values grouped all three burst pairs with no incorrect pairs. [CI #35](https://github.com/lijowilson/luminaclean/actions/runs/47040061793) passed on 139 public photos and skipped the simulator suite. All 12 labeled burst pairs were found at every preset. Pairs across expected labels numbered 2 / 31 / 432, with 14 / 20 / 23 candidate groups. CSV grouping counts were independently verified. [CI #36](https://github.com/lijowilson/luminaclean/actions/runs/47046726468) passed the 13-photo hard set. Cutoffs 0.50, 0.525 and 0.55 each found 3 of 6 expected pairs and grouped 4 wrong pairs. At 0.75 those counts were 6 of 6 and 7. All counts were independently checked. |
| Deletion clarity and AI copy | Simplified group cards and Photos confirmation handoff. Show successful deletion counts or native cancellation; generated reasons removed. CI and device checks pending. |
| Privacy Policy | In-app entry available before Photos authorization. Public policy URL and App Store Connect metadata pending. |
| CI optimization | First experiment configured: timed preview commands and optional scan videos. Full tests and ten screenshots still run on feature pushes. CI #28 passed all 19 tests and produced ten screenshots. Capture was 4m09s compared with 6m57s in CI #27; simulator timing varied between runs. |
| Physical iPhone validation / Phase 2 sign-off | Pending; not implied by simulator success. |

## Next actions in order
1. Complete accessibility and regression validation: verify VoiceOver, Dynamic Type, semantic contrast, Reduce Motion, and native deletion on a physical iPhone.
2. CI performance optimization, preserving test coverage and visual capability. Latest baseline, CI #27: 13m32s job, 6m11s build/test, 6m57s previews, 1m48s preview simulator boot, 19 tests in 18.4s. Historical baseline run #17: 11m25s total, 6m31s build/test, roughly 4m30s capture; prior logs indicated actual tests about 0.56s, substantial simulator overhead. Benchmark preboot, parallel testing setting, separated timing, on-demand previews and caching; measure before/after, no speculative speed claims.
3. Physical device validation using a disposable test library; free Apple developer account installation through Xcode on Mac. Verify supported AI and fallback, iCloud/limited permissions, large selections and real native confirmation, Home Screen icon and accessibility.
4. Owner sign-off for Phase 2; no merge to main without approval.
5. Market research and value-proposition review before deciding Phase 3. Record dated sources and distinguish Android installs, iOS estimates and actual user demand.

## Known evidence gaps
- The 1,500-group/3,000-mark test uses simulator fixture assets; validates clear/reselect and keeper preservation, not actual deletion latency, native iOS prompts or memory performance.
- Mock regressions cover success, cancellation/failure and manual AI overrides. Live favorite changes, native approval and late on-demand AI during real deletion still need device validation.
- Logo source is a trace, not pixel-identical to the generated artwork. Passing CI does not independently establish visual fidelity, Home Screen behavior or trademark clearance.
- Scan/AI quality and transitive grouping can yield false positives; cloud-only assets skipped; no video scan or measured storage savings.
- Final real-device testing cannot be substituted by screenshots, unit tests or debug fixtures.

## Resuming in a new conversation
Give the assistant the repository URL and say: Read AGENTS.md, docs/PROJECT_STATUS.md, docs/REQUIREMENTS.md, docs/ARCHITECTURE.md and docs/ROADMAP.md and docs/VERSION_HISTORY.md. Verify branch/CI and continue the next approved Phase 2 task. Do not touch main or start Phase 3. Report commit, tests and remaining validation.
