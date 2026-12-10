# Gridcadence — requirements (v0)

## What it does
iPhone app: user gives 1–6 candidate photos + a screenshot of their profile grid (Instagram or Pixelfed). App recommends which to post first, second, etc., so the grid looks varied and intentional, not monotonous or sloppy. Shows a preview of the future grid with a short reason per photo.

## Constraints
- Native iOS, SwiftUI, iPhone only, iOS 27+.
- All analysis on device: Vision, Core Image, Foundation Models (image input). No network calls, no backend, no accounts, no third-party SDKs.
- Minimal code, no over-abstraction. Plain structs and functions.
- All thresholds/weights as named constants in `Tuning.swift`.
- A Share Extension target (with an App Group shared with the app) will be added before the app phase. It doesn't exist during the spike.

## Step 0 — spike (before the app)
A test in `GridcadenceTests`, run on an Apple silicon Mac with Apple Intelligence enabled (the app's hosted test target run as "Designed for iPad"; fallback: a macOS unit-test target). It loads the fixture cases from the test bundle (`GridcadenceTests/Fixtures/`, each case: one grid screenshot + 3–6 candidate photos + a reference order with a short note per photo) and prints results to the test log. It is skipped in the Simulator.
1. Crop grid cells from the screenshot.
2. Compute per image: Vision feature print, aesthetics score, dominant colors, brightness, saliency rect.
3. Send images + metrics to the on-device Foundation Model; ask for the posting order and a one-line reason per photo.
4. Log the output, latency per call, and errors.

I'll compare results to reference answers and decide one of: the model picks the order / the model only writes the reasons / stop.

## Input
- Share extension: 1–6 photos from Photos → opens the app with them loaded. Same via in-app PhotosPicker.
- Grid screenshot: detect the 3-column grid, crop visible cells, ignore partial rows. Show detected cells; user can tap to exclude.
- Settings: platform (Instagram: 3:4 center-crop thumbnails; Pixelfed: TBD), number of pinned posts (0–3).
- Mask thumbnail corners (reel/carousel/pin icons) before computing similarity.

## Analysis
1. **Near-duplicates first:** group candidates by feature print distance; keep the best per group (sharpness, exposure, aesthetics score, face quality). User can override.
2. **Grid simulation:** new posts insert top-left after pinned posts; every post shifts one position. Simulate the grid after each post.
3. **Score each order** (all permutations, ≤720):
   - neighbor similarity (left/right/up/down): color, brightness, feature print — penalize merging,
   - variety across the top 9–12 cells, weighted to the top 6–9: hue, brightness, subject scale; penalize runs of 3 similar,
   - mode: **Distinct** (default) or **Cohesive** (keep the overall palette, still no merging neighbors).
4. **Warnings per candidate:** crop cuts a face/main subject, low aesthetics score, utility image (screenshot/doc), near-duplicate of a visible post.
5. **Reasons:** one line per candidate from the on-device model, given the metrics. Template fallback if the model is unavailable.

Scoring (steps 2–4) and the template reasons are required: most iPhones can't run the on-device model, so the app must give a full recommendation without it.

## Output
- Preview of the future grid, new posts highlighted.
- Step through: after post 1, 2, …
- Drag to reorder; scores and warnings update live.

## Tests
Unit tests (Swift Testing) with fixture screenshots/metrics for: cell cropping, grid shift + pinned posts, permutation scoring. Vision/Foundation Models don't run in the Simulator (the spike runs them on a Mac) — keep them behind thin functions.

## Not in v0
Instagram/Pixelfed APIs, stats/analytics module, Android/web, posting, accounts.

## Open
- Pixelfed grid thumbnail ratio.
- Remember the grid between sessions?
