# LuminaClean — Sage-green UI wireframes

Design proposal for the feature branch; not a claim that all screens are implemented. Native SwiftUI, adaptive light/dark appearance, on-device photo analysis and manual deletion review.

## 1. Home
```text
┌──────────────────────────────┐
│ LuminaClean                  │
│                              │
│       [ photo stack ]        │
│ Keep the memories.           │
│ Lose the clutter.            │
│ Find similar photos privately│
│                              │
│ [    Scan Photo Library    ] │
│ 🔒 Photos stay on your device│
│                              │
│ Scan preferences             │
│ Intelligent review      [●] │
│ Protect favorites        [●] │
│ Advanced scan settings    ›  │
└──────────────────────────────┘
```
Current implementation: hero, scan action, AI controls and advanced settings. Favorite protection currently lives in advanced settings.

## 2. Scanning
```text
┌──────────────────────────────┐
│ LuminaClean                  │
│                              │
│        ·  ◯  ·               │
│      (   42%   )             │
│        ·     ·               │
│ Analyzing your photo library │
│                              │
│ 2,172 / 5,172 photos         │
│ Analyzed  2,100   Skipped 72 │
│ Speed  267/s   ETA  ~12s     │
│                              │
│ [       Cancel scan        ] │
└──────────────────────────────┘
```
Illustrative numbers only. Bind progress, counts, speed and ETA to real scan state. Rotate neutral contextual messages; never invent completed stages. An organic green aura expands and draws inward around a steady percentage. Motion stops with Reduce Motion. Show one contextual message at a time. Cancellation must remain accessible.

## 3. Results — populated
```text
┌──────────────────────────────┐
│ ‹ Home       Scan results    │
│ Review similar photos        │
│ [ Groups ] [ Marked photos ] │
│                              │
│ ┌──────────────────────────┐ │
│ │ [photo] [photo] [photo]   │ │
│ │ 3 similar photos         │ │
│ │ Recommended keeper     › │ │
│ └──────────────────────────┘ │
│ ┌──────────────────────────┐ │
│ │ [photo] [photo]          │ │
│ │ 2 similar photos       › │ │
│ └──────────────────────────┘ │
│ [ Review marked photos     ] │
└──────────────────────────────┘
```
Only display storage savings when reliably calculated. Preserve scan counts, skipped photos and grouping controls. List Apple Intelligence verified groups first in their own section and show an AI verified sparkle icon on each and identify the actual photo Apple Intelligence recommended.

### Empty results variant
```text
┌──────────────────────────────┐
│ ‹ Home       Scan results    │
│          [ ✓ ]               │
│ You're all clear!            │
│ No similar photos found with │
│ your current scan preferences│
│ [ Analyzed ] [ Skipped ]     │
│ No photos deleted            │
│ [ Adjust scan settings     ] │
│ [ Scan again               ] │
└──────────────────────────────┘
```

## 4. Group detail
```text
┌──────────────────────────────┐
│ ‹ Results     Group 1        │
│ Recommendation reason        │
│ [ Photo A · Suggested keep ] │
│ [ Mark for deletion        ] │
│ [ Photo B · Marked         ] │
│ [ Keep                     ] │
│                              │
│ [ Delete N in this group   ] │
└──────────────────────────────┘
```
Recommendation is advisory. An optional **Compare photos** sheet opens on the suggested keeper. It shows one photo at a time with previous/next, pinch and button zoom, recommendation and selection status, and **Keep this photo**. Switching photos resets zoom. Use a single column of photo cards with explicit marking controls. Disable marking for favorites and the final keeper. At accessibility text sizes, stack badges and put the action below photo metadata. Group deletion requires both in-app and native PhotoKit confirmation.

## Design tokens
| Token | Light | Dark |
|---|---|---|
| Background | #F5F7F4 | #101512 |
| Surface | #FFFFFF | #1C2620 |
| Accent | #244F35 | #A8E6B5 |
| Text | #18251C | #F0F7F1 |
| Secondary | #56665B | #A0ABA3 |
| Border | #DFE6DF | #354139 |

SF Pro, SF Symbols, 20pt card radius, 16pt button radius, 20pt page padding. Support Dynamic Type, VoiceOver, sufficient contrast, 44pt touch targets and Reduce Motion.

## Acceptance checks
- Home and scanning: verify existing implementation against wireframes.
- Results and group detail: verify populated and empty results and the accessibility layout of photo cards.
- Verify permissions, cancellation, favorite protection, last-keeper protection and real progress.
- Validate on light/dark appearance and physical device.
- Wireframes are conceptual text layouts, not pixel-perfect mockups.

## Match style in Settings

Show the active label above a capsule with three stops and its description below. The selected stop uses the sage accent and a ring. A drag previews the style while moving and commits on release; each stop also responds to a tap. The time window is a separate setting.
