# Gridcadence — requirements (v0)

## What it does
iPhone app: user gives 1–6 candidate photos + a screenshot of their profile grid (Instagram or Pixelfed). App recommends which to post first, second, etc., so the grid looks varied and intentional, not monotonous or sloppy. Shows a preview of the future grid with a short reason per photo.

## Constraints
- Native iOS, SwiftUI, iPhone only, iOS 18+ (the Vision APIs used need iOS 18).
- All analysis on device: Vision, Core Image. No Foundation Models in v1. No network calls, no backend, no accounts, no third-party SDKs.
- Minimal code, no over-abstraction. Plain structs and functions.
- All thresholds/weights as named constants in `Tuning.swift`.
- A Share Extension target (with an App Group shared with the app) will be added before the app phase. It doesn't exist during the spike.

## Step 0 — spike (before the app)
A test in `GridcadenceTests`, run on an Apple silicon Mac with Apple Intelligence enabled (the app's hosted test target run as "Designed for iPad"; fallback: a macOS unit-test target). It loads the fixture cases from the test bundle (`GridcadenceTests/Fixtures/`, each case: one grid screenshot + 3–6 candidate photos + a reference order with a short note per photo) and prints results to the test log. It is skipped in the Simulator.
1. Crop grid cells from the screenshot.
2. Compute per image: Vision feature print, aesthetics score, dominant colors, brightness, saliency rect.
3. Send images + metrics to the on-device Foundation Model; ask for the posting order and a one-line reason per photo. Each case runs several times with the candidates shuffled.
4. Pick the order without the model too (the scorer, Analysis step 2), as the baseline.
5. Check every order against the case's avoid rules (`nextTo`, `above`, `below`), and log the output, latency per call, errors and refusals.

I'll compare results to reference answers and decide one of: the model picks the order / the model only writes the reasons / stop.

**Decision (2026-12-17): the scorer picks the order** (Analysis step 2). The model returned the candidates in the order they were shown, while the scorer kept to the reference rules in 4 of 5 cases.

**Decision (2026-12-21): v1 uses template reasons only, no Foundation Models.** In spike run 3 the model's reasons were generic, often got colors wrong or described the wrong photo, and rarely named a neighbor; the templates were the only ones that matched the data.

## Input
- Share extension: 1–6 photos from Photos → opens the app with them loaded. Same via in-app PhotosPicker.
- Grid screenshot: detect the 3-column grid, crop visible cells, ignore partial rows. Show detected cells; user can tap to exclude.
- Settings: platform (Instagram: 3:4 center-crop thumbnails; Pixelfed: TBD), number of pinned posts (0–3).
- Mask thumbnail corners (reel/carousel/pin icons) before computing similarity.

## Analysis
Similarity means **looks alike**: feature-print distance plus color (palette) distance. There's no separate duplicate check.

1. **Grid simulation:** new posts insert top-left after pinned posts; every post shifts one position. Simulate the grid after each post.
2. **Score each order** (all permutations, ≤720):
   - neighbor look-alike (left/right/up/down): color, brightness, feature print — penalize merging,
   - variety across the top 9–12 cells, weighted to the top 6–9: hue, brightness, subject scale; penalize runs of 3 similar,
   - mode: **Distinct** (default) or **Cohesive** (keep the overall palette, still no merging neighbors).
3. **Warnings per candidate:** crop cuts a face/main subject, low aesthetics score, utility image (screenshot/doc), looks alike a post it will sit next to.
4. **Reasons:** one short sentence per candidate, built from the metrics by templates, saying why it goes in that position. It names only the image that decided it: the most alike one it was kept away from, or, if no spot was good, the one it still sits next to. Color comes in only when it's what makes the two look alike, and then as a broad tone (warm, cool blue, green, dark, bright, muted), never an exact color name. With no look-alike nearby: "No look-alikes nearby — any spot works."

Scoring (steps 1–3) and the template reasons give the full recommendation on every device.

## Output
- Preview of the future grid, new posts highlighted.
- Step through: after post 1, 2, …
- Drag to reorder; scores and warnings update live.
- Reasons refer to photos visually (a thumbnail inline, or the photo highlighted in the preview), never by internal ids like g1 or b.

## Tests
Unit tests (Swift Testing) with fixture screenshots/metrics for: cell cropping, grid shift + pinned posts, permutation scoring. Vision (and the spike's Foundation Models code) doesn't run in the Simulator (the spike runs it on a Mac) — keep it behind thin functions.

## Later features
- **Color clash / harmony:** a measure of whether two neighbors' colors clash, scored alongside look-alike. A similarity-only score can't keep clashing colors apart (spike case04: the scorer put a photo that clashes with the newest post directly above it).
- **Rows-of-three mode:** look-alikes are grouped into one themed row of three instead of kept apart (spike case05: three battle photos posted as one row under the pinned posts).
- **Model-written reasons:** on devices with Apple Intelligence, the on-device Foundation Model could write the reasons from the same facts as the templates, with the templates as the fallback when it's unavailable or refuses. Spike run 3 found them less accurate than the templates, so this needs a better prompt first.

## Not in v0
Instagram/Pixelfed APIs, stats/analytics module, Android/web, posting, accounts.

## Open
- Pixelfed grid thumbnail ratio.
- Remember the grid between sessions?
