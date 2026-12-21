# Gridcadence: implementation plan

## Context
The repo is the Xcode template plus `docs/requirements.md` and `CLAUDE.md`. Before building the app, Step 0 (the spike) has to show whether the on-device Foundation Model can choose a good posting order, or only write the reasons. Everything after the spike depends on that result.

**Decisions made in this session:**
- **The spike runs on your Mac** (Apple silicon, Apple Intelligence on), not on your iPhone. The iPhone 12 mini can't run Apple Intelligence.
- The spike is a **test in `GridcadenceTests`**. Fixtures load from the test bundle and results print to the test log.
- Fixtures are **Instagram only** (3 columns, 3:4 cells). The Pixelfed ratio stays open.
- The reference answer is the **order plus a short note per photo**.
- **The scoring and the template reasons are required.** They give the whole recommendation on every device.
- **Decision (2026-12-17): Path R. The scorer picks the order.** In spike run 2 the model returned the candidates in the order they were shown in 43 of 45 runs, while the scorer broke no avoid rules in 4 of 5 cases. Path M is dropped.
- **Decision (2026-12-21): v1 uses template reasons only, no Foundation Models.** Model-written reasons are a possible later feature. The spike's model code (`PostingOrderModel`, `OrderPrompt`, the model tests) is deleted; its results are recorded here and in git.
- **Decision (2026-12-21): deployment target iOS 18.** The model was the only reason for iOS 27; every Vision API we use needs iOS 18. The code builds and the unit tests pass with `IPHONEOS_DEPLOYMENT_TARGET=18.0`.
- **Scope now, on Xcode 26.3:** only the code that doesn't need the iOS 27 SDK, plus its unit tests, passing in the Simulator. `VisionMetrics` is written now but run later. No Foundation Models code until Xcode 27 is installed. The deployment target stays at 26.2 for now.
- I refer to the requirements by their section names. The warnings (Analysis step 3) go with grid simulation and scoring.
- **Similarity means "looks alike"** (2026-12-17): feature-print distance plus palette distance. There's no separate duplicate check and no perceptual hash, and the old Analysis step 1 (keep the best of near-duplicates) is dropped.
- Open items: remembering the grid and the Pixelfed ratio stay open. The fallback question is answered by the decision above (fallback required), so I'll remove it from Open.

## ⚠️ Blocker for running anything on the Mac
**This Mac runs macOS 15.8.2.**
- FoundationModels needs **macOS 26+**.
- An iOS app with deployment target 26.2 can only run on a Mac as "Designed for iPad/iPhone" on **macOS 26.2+**.
- Xcode 27 will almost certainly need macOS 26+ as well.

So neither Vision nor Foundation Models can run on this Mac until you upgrade macOS. This doesn't block the current scope, which is Simulator-only.

If you want to try the Vision metrics before the macOS upgrade, your iPhone 12 mini can run them. It supports iOS 26 and has the Neural Engine; only Foundation Models is missing. That run is optional.

## How the spike runs on the Mac
**Recommended: run the existing hosted test target on "My Mac (Designed for iPad)".**
- No new target is needed. The app is SDK `iphoneos`, and `SUPPORTS_MAC_DESIGNED_FOR_IPHONE_IPAD` isn't overridden, so it uses the default (YES).
- Vision and test-bundle fixture loading work the same way they do on iOS.
- Command: `xcodebuild test … -destination 'platform=macOS,arch=arm64,variant=Designed for iPad' -only-testing:GridcadenceTests/SpikeTests`. I'll check the exact destination string with `xcodebuild -showdestinations` after the upgrade.
- **Not confirmed:** whether `SystemLanguageModel` reports `.available` inside an iOS app running on the Mac. The first Mac run checks this before anything else.

**Fallback if that fails: a macOS unit-test target** (manual in Xcode), with the pure files and `VisionMetrics.swift` added to it. Adding them means a target-membership change in the synchronized folder, which you'd do in Xcode. The fixtures move to, or are shared with, that target.

## API check (installed SDK: Xcode 26.3, iOS 26.2)

**Confirmed in the SDK `.swiftinterface` files:**
- **Vision** (Swift API):
  - `GenerateImageFeaturePrintRequest` returns `FeaturePrintObservation`; `.distance(to:) throws -> Double` gives the distance between two prints.
  - `CalculateImageAestheticsScoresRequest` returns `ImageAestheticsScoresObservation` with `.overallScore: Float` and `.isUtility: Bool`.
  - `GenerateAttentionBasedSaliencyImageRequest` returns `SaliencyImageObservation` with `.salientObjects: [RectangleObservation]`; each has `.boundingBox: NormalizedRect`, which `.toImageCoordinates(_:origin:)` converts. The default origin is **lower-left**.
  - `DetectFaceCaptureQualityRequest` returns `[FaceObservation]` with `.captureQuality?.score` (only needed later).
  - All of them use `request.perform(on: CGImage | CIImage | URL | Data, orientation:) async throws`.
- **Core Image:** `CIFilter.areaAverage()`, `CIFilter.kMeans()`, `CIFilter.areaHistogram()`, and `CIContext.render(_:toBitmap:rowBytes:bounds:format:colorSpace:)`.
- **Foundation Models** (for later):
  - `SystemLanguageModel.default.availability` is `.available` or `.unavailable(.deviceNotEligible | .appleIntelligenceNotEnabled | .modelNotReady)`.
  - `LanguageModelSession(model:tools:instructions:)`, `prewarm(promptPrefix:)`, and `respond(to:generating:includeSchemaInPrompt:options:)`.
  - The `@Generable` and `@Guide` macros.
  - `GenerationOptions(sampling: .greedy, …)`.
  - `GenerationError` cases: `exceededContextWindowSize`, `assetsUnavailable`, `guardrailViolation`, `unsupportedGuide`, `unsupportedLanguageOrLocale`, `decodingFailure`, `rateLimited`, `concurrentRequests`, `refusal`.
- **Swift Testing:** `Attachment.record(_:named:)` and `.enabled(if:)`. The test target is hosted in the app (`TEST_HOST = Gridcadence.app`).

**⚠️ Not confirmed:**
1. **Image input to Foundation Models.** The iOS 26.2 SDK has none: `Transcript.Segment` is only `.text` and `.structure`. I'll check the iOS 27 SDK once it's installed. If image input doesn't exist, the spike uses the text-only variant.
2. Whether iOS 27 changed any of the APIs above, and the context-window size (it's about 4K tokens on 26).
3. Whether Foundation Models is available to an iOS app running on the Mac (see above).
4. **`CIKMeans` output.** Whether the alpha channel holds each cluster's weight. If it doesn't, dominant colors are listed without percentages.
5. Whether synchronized folders flatten resources in the test bundle. The loader searches the bundle recursively, so it works either way.

## Phase 0: the spike

### Step 0a: now, on Xcode 26.3 (this is what I implement next)
1. **Save this plan as `docs/plan.md`.**
2. **Update `docs/requirements.md`:**
   - Step 0 says the spike runs as a test in `GridcadenceTests` on an Apple silicon Mac with Apple Intelligence, as "Designed for iPad" (with a macOS test target as the fallback). Fixtures load from the test bundle and results go to the test log.
   - Analysis says scoring and the template fallback are required, because most iPhones can't run the model.
   - The fallback item is removed from Open.
3. **Write the pure code, `VisionMetrics.swift` and the unit tests** (files below). All tests pass on the Simulator.

### Step 0b: later, after you've upgraded macOS and installed Xcode 27
- I verify the iOS 27 Foundation Models API, including image input.
- I write `PostingOrderModel.swift` and `SpikeTests.swift`.
- You run them on the Mac and paste the log.

**Spike run 2 (2026-12-17):**
- Fixtures carry `avoid` rules (`nextTo`, `above`, `below` between a photo and a cell or another photo) and an optional `"checkAt": "final"`. Each order is checked against them after every post, or only after the last post when the case says so. First-pick and τ are measured against the example order.
- **Shuffle:** A and B run 3 times per case. Each run shows the candidates in a different seeded order, renamed `p1…pn`, so neither input order nor letters carry the answer. The log shows how much the order changes between runs.
- **Variant C, no model:** the Path R scorer (`GridSimulation.swift`, `OrderScoring.swift`) tries every permutation and minimizes the look-alike score of neighbors after each post. It's checked against the same rules.
- **Guardrails:** B also runs as B+ with `SystemLanguageModel(guardrails: .permissiveContentTransformations)`. Refusals are logged per case and variant. On a refusal the app falls back to template reasons.
- **Look-alike pairs:** every candidate–candidate and candidate–cell pair is listed per case, with its feature-print distance, palette distance and look-alike score, and saved as `look-alike-pairs.csv`, for labeling. No threshold is calibrated yet.

**Spike run 3, reasons only (2026-12-17):**
- For each case, the scorer's order (C) gets one reason per photo three ways: the model with text only, the model with images (default guardrails; permissive guardrails only after a refusal), and templates built from metrics (`ReasonTemplates.swift`).
- A reason explains a position: each photo's neighbors right after it's posted, and how much each one looks like it. The model gets the same facts in its prompt (`reasonsPrompt`).
- The log shows the three reasons side by side with your note, plus refusals. You judge which one explains the order.
- Result: no refusals. Templates won (see the decision above).

**Template reasons, rewritten (2026-12-21):**
- **Tones, not color names:** each pixel of a 48 px wide copy gets a broad tone (warm, cool blue, green, dark, bright, muted; `tones(of:)`), and tones covering ≥ 10% count. Exact color names misfired: dry grass in smoky sunlight has the same pixel colors as the pink dress. Averaging kMeans clusters also blended red coats and straw into wrong colors.
- **Wording:** one sentence per photo naming only the image that decided its position: the most alike image it would sit next to if it swapped places with another photo ("Goes 2nd to stay away from a, which looks like it."), or, at look-alike ≥ 0.7, the one it still sits next to. If neither: "No look-alikes nearby — any spot works." The shared tone is named only when the color part of the look-alike score outweighs the feature-print part. With the placeholder weights it always does, and "warm" is the shared tone in most cases, so this waits for the tuning.
- `SpikeTests/templateReasons` prints the reasons; `SpikeTests/scoreOrders` prints the scorer's order, rule checks and the look-alike pairs CSV. Both stay until the weights are tuned.

**Next:** you label look-alike pairs from `look-alike-pairs.csv`, then I tune the scorer weights in `Tuning.swift` against your labels.

### Manual steps (you)
- **Now:** add fixture cases to `GridcadenceTests/Fixtures/` (layout below). They're optional for 0a, because the cropper tests also use synthetic grids.
- **Before 0b:**
  - upgrade macOS to 26+ (or whatever Xcode 27 needs) and install Xcode 27;
  - make sure Apple Intelligence is on and the model is downloaded;
  - set a signing team for running on "My Mac";
  - then set the deployment target to 27.0 and iPhone-only (`TARGETED_DEVICE_FAMILY` is "1,2" now). "Designed for iPhone" also runs on the Mac.

### Fixtures
```
GridcadenceTests/Fixtures/
  case01/
    case01.json
    case01-grid.png              # profile screenshot
    case01-a.jpg … case01-f.jpg  # 3–6 candidates
```
Filenames are unique across all cases (each starts with its case id). `caseNN.json`:
```json
{
  "id": "case01",
  "pinned": 0,
  "expectedCells": 9,
  "candidates": ["a", "b", "c", "d"],
  "reference": {
    "order": ["c", "a", "d", "b"],
    "notes": { "a": "…", "b": "…", "c": "…", "d": "…" }
  },
  "comment": "optional"
}
```

### Files: Step 0a

**App target (`Gridcadence/`)**

| File | Contents |
|---|---|
| `Tuning.swift` | `enum Tuning`: `cellAspect = 4/3`, `separatorMaxSpread`, `rowHeightTolerance`, `cornerMaskFraction`, `dominantColorCount = 3`, look-alike scales and weights |
| `ImageMetrics.swift` | Plain structs. `HSB { h, s, b, weight? }`. `ImageMetrics { id, brightness, colors: [HSB], aesthetics: Float?, isUtility: Bool?, salientRect: CGRect?, subjectInCrop: Double? }` |
| `CellCropper.swift` | `detectCellRects(in: CGImage) -> [CGRect]`, `crop(_:to:) -> CGImage`, `maskCorners(_:) -> CGImage`, `centerCropRect(size:aspect:) -> CGRect`, `fractionInside(_:_:) -> Double` |
| `ColorMetrics.swift` | `brightness(of: CIImage) -> Double`: `areaAverage`, then Rec.709 luma. `dominantColors(of:count:) -> [HSB]`: `kMeans`, rendered to a 1×k bitmap. `colorName(HSB) -> String`: coarse names for the prompt |
| `VisionMetrics.swift` | **Device/Mac-only, not run in 0a.** `visionMetrics(for: [CGImage]) async throws -> (aesthetics: [(score: Float, isUtility: Bool)], salient: [CGRect?], distances: [[Double]])`. Computes feature prints once per image; returns plain values only |
| `OrderPrompt.swift` | Pure. `orderInstructions: String` and `orderPrompt(grid:candidates:distances:pinned:) -> String`. Since spike run 3 also `reasonsInstructions` and `reasonsPrompt(grid:candidates:facts:pinned:)` |

**Test target (`GridcadenceTests/`)**

| File | Contents |
|---|---|
| `FixtureCase.swift` | `Decodable` case struct and `loadCases()`, which searches `Bundle(for: BundleToken.self)` recursively by filename |
| `OrderComparison.swift` | `compare(model:reference:) -> (valid, firstPickMatch, exactMatch, kendallTau)` |
| `CellCropperTests.swift` | **Synthetic grids drawn in code:** a header band, then 3 columns of solid 3:4 cells with 2 px gaps, then a partial last row. Checks the exact rects and that the partial row is dropped. **Plus, on every fixture screenshot present:** the cell count equals `expectedCells`. Also tests `centerCropRect`, `fractionInside` and `maskCorners` |
| `ColorMetricsTests.swift` | A solid red image gives hue ≈ 0 and the expected luma; a black/white split gives 2 colors; `colorName` buckets are checked |
| `OrderPromptTests.swift` | Fixture `ImageMetrics` produce the expected lines, and the most similar pairs are listed once |
| `OrderComparisonTests.swift` | τ, first-pick and exact match; non-permutations are flagged as invalid |
| `FixtureCaseTests.swift` | Every case JSON decodes, its files exist, and its reference is a permutation of its candidates. Passes trivially when there are no cases yet |

`GridcadenceTests.swift` (the empty template test) gets deleted.

### Files: Step 0b (later)
- `PostingOrderModel.swift`: `@Generable OrderSuggestion { order: [String]; reasons: [CandidateReason { id; reason }] }` and `askForOrder(prompt:) async -> ModelRun { order, reasons, latency, error }`, using greedy sampling.
- `SpikeTests.swift`: `@Test(.enabled(if: !isSimulator))`, so it's skipped in the Simulator. It loops over the cases, runs the pipeline and logs the results.

### Detecting and cropping cells (pure pixel logic)
1. Render the screenshot to an RGBA buffer with `CGContext`.
2. **Separator rows:** mark each pixel row as a separator if its color spread across the full width is below `separatorMaxSpread`.
3. **Content runs:** take the maximal runs of non-separator rows. Expected cell width is `(W − 2·gap) / 3`, where the gap width comes from the vertical separators. Expected height is `cellW · 4/3`.
4. **Keep a run** only if:
   - its height is within `rowHeightTolerance` of the expected height, and
   - it has uniform vertical separator columns near x ≈ W/3 and 2W/3.

   This rejects the header, bio and tab bar, and **drops partial rows**.
5. Each kept run becomes 3 rects, read row by row from the top: g1, g2, …
6. `maskCorners` fills the top-right `cornerMaskFraction` square with the cell's average color, which hides the reel, carousel and pin icons.
7. Candidates get `centerCropRect(size, 3:4)`. Color, brightness and feature print are computed on the crop. Aesthetics and saliency use the full image. `subjectInCrop` is the fraction of the salient rect that falls inside the crop.

### Metrics per image
| Metric | API | Applied to |
|---|---|---|
| Feature print → distance matrix | `GenerateImageFeaturePrintRequest`, `.distance(to:)` | masked cells and candidate crops |
| Aesthetics + utility flag | `CalculateImageAestheticsScoresRequest` | full candidates and cells |
| Dominant colors (k = 3) | `CIFilter.kMeans()` | masked cells and candidate crops |
| Brightness | `CIFilter.areaAverage()` → luma | masked cells and candidate crops |
| Saliency rect | `GenerateAttentionBasedSaliencyImageRequest` → union of `salientObjects[].boundingBox` | full candidates |

### Foundation Model prompt (`OrderPrompt.swift` now; the model call in 0b)
**Instructions:**
> You plan the order of someone's next posts on a 3-column photo grid. Each new post appears top-left, after any pinned posts, and pushes every existing post one place to the right or down. Choose an order so that, after each post, neighboring cells (left, right, above, below) don't look alike in color, brightness or content, and the top 9 cells look varied. Never put photos that look alike next to each other. Use only the data given. For each photo write one short, plain sentence naming the visual reason.

**Prompt** (about 500 tokens for 12 cells and 6 candidates):
```
Pinned posts: 0
Current grid, top row first (id: brightness 0–1; main colors; aesthetics −1…1; utility):
g1: 0.82; warm beige, white, soft gray; 0.41; no
…
Candidates (shown cropped to 3:4 on the grid):
a: 0.31; deep blue, black, white; 0.62; no; subject 95% inside crop
…
Most similar pairs (distance; lower = more alike):
a–g2 0.42, a–c 0.18, …
Return every candidate id once, in posting order, and one reason per candidate.
```
**Output:**
- `OrderSuggestion`, generated with greedy sampling.
- Afterwards the code checks that `order` is a permutation of the candidate ids, with one reason per id. An invalid result is logged as INVALID, not fixed.

**Variants:**
- **A (text only):** always runs.
- **B (text + images):** added only if the iOS 27 SDK confirms image input.

### What gets logged (0b)
For each case:
```
=== case01 (pinned 0) ===
cells: 9 detected / 9 expected
grid  g1 br 0.82 | warm beige 60%, white 25% | aes 0.41 util no
cand  a  br 0.31 | deep blue … | aes 0.62 | subject 0.95
nearest: a→g2 0.42, a→c 0.18*
vision: 1.8 s total
model A: order c,a,d,b | valid ✓ | first ✓ | exact ✗ | τ 0.67 | 2.4 s
  a: "<model reason>"   ref: "<your note>"
model B: …   (or "skipped: image input unavailable")
errors: none | GenerationError.<case>: <debugDescription>
```
- The first line of the run shows the model availability.
- The summary shows, for each variant: valid rate, first-pick, exact match, mean τ, mean and max latency, and error counts.
- The same data is saved as JSON through `Attachment.record`, together with the cropped cells as PNGs, in the `.xcresult` bundle.

### Spike outcome
**Path R** (decided 2026-12-17; the options were M, R or Stop). Reasons come from templates only (decided 2026-12-21 after spike run 3).

## Later phases (milestones only)

**Path R:** the permutation scorer picks the order on every device and powers the live scores and warnings when the user drags to reorder. Reasons come from templates.

### Phase 1: dropped (2026-12-17)
Picking the best of near-duplicates is out. Photos that look alike are kept apart by the scoring instead.

### Phase 2: grid simulation + scoring + warnings (Analysis steps 1–3)
- This phase is **required** and produces the recommendation.
- First: tune the look-alike weights against your labeled pairs.
- `GridSimulation` (written for spike run 2): insert after pinned posts, shift everything by one, simulate the grid after each post.
- `OrderScoring` (neighbor look-alike score written for spike run 2; the rest comes here): neighbor similarity, variety in the top 9–12 cells weighted to the top 6–9, penalty for runs of 3, Distinct/Cohesive modes, all ≤ 720 permutations.
- Warnings per candidate.
- **Manual:** none.
- **Tests:** grid shift with 0–3 pinned posts, scoring of permutations on fixture metrics (hand-checked best orders), warnings.
- The spike log already shows the scorer's order (variant C) next to the model's and your reference.

### Phase 3: reasons (Analysis step 4)
- **Template reasons only**, built from metrics, on every device. The rewritten version (one sentence, the deciding image only) exists from the spike.
- Revisit the color clause and the 0.7 "still alike" cutoff after the weights are tuned.
- **Manual:** none.
- **Tests:** template text from fixture metrics.

### Phase 4: app UI (Input + Output)
- PhotosPicker for the photos and the screenshot.
- Detected-cells view with tap-to-exclude.
- Settings: platform and pinned posts 0–3.
- Grid preview with step-through, drag to reorder, and live scores and warnings.
- Reasons show the deciding photo as a thumbnail or highlight it in the preview, never by id. `templateReason` will return the deciding image's index alongside the text for that.
- **Open:** the Pixelfed ratio, and whether to remember the grid.
- **Manual:** check on the iPhone 12 mini (it runs iOS 18+).
- **Tests:** only the pure logic above.

### Phase 5: Share Extension
- The extension receives 1–6 images, writes them to the App Group container, and opens the app with them loaded.
- **Manual in Xcode (you):**
  - add a Share Extension target;
  - add the App Groups capability with the same group to the app and the extension;
  - set the activation rule for images, max 6;
  - set the deployment target and iPhone-only on the new target.
- **Tests:** a unit test for the handoff file naming (if it's pure). Sharing from Photos is checked by hand on the iPhone.

## Verification
**Step 0a:**
- `xcodebuild test -project Gridcadence.xcodeproj -scheme Gridcadence -destination 'platform=iOS Simulator,name=<iPhone>'`: all unit tests pass.
- `VisionMetrics.swift` compiles but isn't run.
- Commits: plan + requirements, then code + tests, in small commits.

**Step 0b:**
- The first Mac run shows `availability: available`. If it doesn't, switch to the macOS test target.
- Then the full run: you paste the log, and we decide R, M or Stop.
