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
Illustrative numbers only. Bind progress, counts, speed and ETA to real scan state. Rotate neutral contextual messages; never invent completed stages. Soft breathing glow; optional orbit animation must respect Reduce Motion. Cancellation must remain accessible.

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
Only display storage savings when reliably calculated. Preserve scan counts, skipped photos, existing grouping controls and AI review status.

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

## 4. Photo comparison
```text
┌──────────────────────────────┐
│ ‹ Results     Group 1        │
│ ┌────────────┬─────────────┐ │
│ │   Photo A  │   Photo B   │ │
│ │ Recommended│             │ │
│ │ Keep   ✓   │ Mark    ○   │ │
│ └────────────┴─────────────┘ │
│ [ Other group thumbnails ]   │
│ Recommendation reason        │
│ Tap a photo to inspect       │
│                              │
│ [ Review selected photos   ] │
└──────────────────────────────┘
```
Recommendation is advisory. Protect favorites according to preferences, prevent marking the final keeper, allow zoom and manual selection. Require native PhotoKit deletion confirmation; no automatic deletion.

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
- Results and comparison: implement and test both populated and empty states.
- Verify permissions, cancellation, favorite protection, last-keeper protection and real progress.
- Validate on light/dark appearance and physical device.
- Wireframes are conceptual text layouts, not pixel-perfect mockups.
