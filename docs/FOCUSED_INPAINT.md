# Focused Inpaint (issue #22)

Research notes on how NovelAI's web UI does Focused Inpainting, and the design
NAIWeaver uses. Researched 2026-12-06.

Confidence labels:

- **Confirmed (docs)**: stated in NovelAI's own documentation.
- **Corroborated (clients)**: not in NovelAI's docs, but two independent
  open-source clients that set out to reproduce the site agree on it. Neither
  is affiliated with NovelAI; both say they mirror the site's behaviour.
- **Inferred**: our reading, not stated anywhere.

## 1. What NovelAI does

### Confirmed (docs)

From the official inpainting guide [1]:

- Focused Inpainting is a button "next to the brush and eraser tools". It lets
  you "select a region of your image with a rectangular selection".
- Inside the selection you either paint a mask as usual, or leave it empty,
  "in which case the whole content of the box will be inpainted".
- "Before inpainting, this section gets upscaled to approximately one
  megapixel", which "allows the inpainting process to add more details at a
  higher resolution". The selection itself is limited to a smaller size.
- A **Minimum Context Area** slider (where the brush-size slider normally is)
  sets "the context around the selected area, which will not get inpainted",
  so the model can see the surroundings. It is drawn as a translucent red
  border *inside* the selection box.
- Cost: "if you are an Opus subscriber, Focused Inpainting also lets you
  inpaint regions on large images at zero Anlas cost." (The request is at
  about 1 MP, which is inside Opus's free size.)
- The docs say nothing about how the result is put back into the picture.

### Corroborated (clients)

From the NovelAI Krita plugin (Guppy779, GPL-3.0; `inpaint_math.py`,
`inpaint.py`, `canvas.py`, `scaling.py`) [2] and SDStudio (Dd154663, MIT;
`src/renderer/models/focusedInpaint.ts`) [3]:

- **No special API field.** Focused inpaint is done entirely in the client: a
  crop is cut out, sent as an ordinary `action: "infill"` request, and the
  result stitched back. Both clients send the normal inpainting model, prompt
  and parameters; only `width`/`height`, `image` and `mask` change.
- **Selection size.** The rectangle sits on the 8 px mask grid and its area is
  capped at 768 x 768 = 589,824 px (both clients). SDStudio also enforces a
  32 px minimum side.
- **Context.** Minimum Context Area runs from 32 to 96 px in 8 px steps
  (both clients). It is measured in canvas pixels *inside* the rectangle; only
  the inner part can be inpainted. SDStudio defaults to 48, Krita to 96.
- **Empty mask.** With nothing painted inside the inner rectangle, the whole
  inner rectangle becomes the mask (both clients).
- **Generation size.** The crop is scaled by `sqrt(1,048,576 / area)` and each
  side floored to a multiple of 64 (Krita: clamped to 64..2048). The crop's
  aspect ratio is kept only as closely as 64-px rounding allows: the crop is
  not reshaped to match.
- **Mask scaling.** The mask is worked on in 8 x 8 canvas-pixel cells and
  scaled to the generation grid nearest-neighbour ("each new cell is the old
  one under its middle", Krita).
- **Scaling filter.** The site scales the crop up, and the result back down,
  with the pica library's Lanczos3 filter (Krita reimplements pica 9.0.1
  number for number to match the site).
- **Composite.** The result is scaled back to the crop size and blended with a
  feathered mask: the mask dilated by 32 canvas px, then blurred (Krita: two
  box-blur passes of radius 20 px; SDStudio: "dilate 32, blur 20",
  experimentally verified). So the site's blend reaches up to ~32 px *past*
  the painted mask into the context ring.
- **`add_original_image`.** Both clients send `false` for infill (they do the
  blending themselves).
- **Characters.** Character centres are remapped into the crop's coordinates
  and clamped to 0..1 (both clients).

### Inferred

- The 768 x 768 cap exists so the crop is always *upscaled* (at least ~1.33x
  linear) on its way to ~1 MP; that is the point of the feature.
- Cost follows from the request size: since the request is <= 1 MP, Opus gets
  it free, and for others it is priced like a ~1 MP inpaint regardless of the
  source image's size.

## 2. NAIWeaver's design

Constraints: the img2img UI already has a brush mask and is being reworked in
parallel, so this ships as a toggle plus one slider, with the logic in
`lib/features/tools/img2img/services/focused_inpaint_service.dart`. There is
no rectangle tool. Where we depart from the site, it says so below.

| Step | NovelAI site | NAIWeaver |
|---|---|---|
| Region | user-drawn rectangle, <= 768^2 | **derived**: bounding box of the mask, grown by the context margin on every side, clamped to the image |
| Context | 32..96 px *inside* the rectangle | 32..256 px (step 8, default 64) *around* the mask bbox. Same idea, measured from the mask outwards, because there is no user rectangle to measure inwards from |
| Gen size | `sqrt(1 MP / area)`, sides floored to 64 | same rule (sides 64..2048, area <= 1,048,576). Then the crop is **grown** on its short axis (within the image) to the generation aspect ratio, so the crop is not stretched |
| Large regions | capped at 768^2 so always upscaled | not capped; a region over 1 MP is generated at ~1 MP (downscaled), which still keeps the request at Opus-free size |
| Mask | 8 px cells, nearest to gen grid | 8 px cells at the output size (any paint in a cell counts); a generation-grid cell is masked if any crop pixel under it is, so thin strokes survive a downscale |
| Request | ordinary infill, `add_original_image: false` | ordinary infill through the existing builder (`add_original_image` stays `true`, the app-wide value; harmless, since only the masked area is kept) |
| Scaling | pica Lanczos3 | package:image cubic |
| Composite | mask dilated 32 px + blurred: bleeds ~32 px outside the mask | feather **inside** the mask only (8 px ramp). Every pixel outside the 8 px-quantised mask is byte-identical to the source |
| Characters | centres remapped into the crop | same, when manual positions are on |
| Cost | ~1 MP request | the request is the crop's generation size. The img2img screen has no Anlas display today, so there is nothing else to update |

Why feather inward rather than copy the site's outward bleed: the source
image outside the mask is guaranteed untouched, which is what users expect of
inpainting in this app and is testable. The cost is that the outer ~8 px of
the masked area is a blend of old and new. If seams show up in practice, the
site's outward bleed is the documented alternative.

The output is always the full image at the inpaint output size. The saved
PNG keeps NovelAI's text chunks from the crop result unchanged (so its
`Comment` still records the crop's generation size). The app's own record
(the `NAIWeaver` chunk, which readers overlay on top of `Comment`) gets the
full output size as `width`/`height`, and a `focused_inpaint` record holding
the crop rectangle plus the generation size as `gen_width`/`gen_height`, so
the gallery, "Prompt" import and drag-and-drop all see the image's real size.

## 3. Unverified

- The live API accepting the crop request (expected: it is an ordinary infill
  at a valid size).
- Visual quality of the inward feather vs the site's outward bleed.
- Whether NovelAI bills a ~1 MP *inpaint* as free on Opus in practice. The
  app's cost helpers (`isOpusFreeBaseImage`, `estimateCostKind`) now follow
  the docs' "zero Anlas cost" line and novelai-python's `_cost.py`: <= 1 MP and
  <= 28 steps is free on Opus with or without an input image (Enhance "Max"
  excepted, which was verified as charged). Not yet confirmed by a live run.

## Sources

1. NovelAI documentation, "Inpainting", section Focused Inpainting:
   https://docs.novelai.net/en/image/inpaint
2. Guppy779/NovelAI-Krita-plugin, `plugin/novelai_krita/inpaint_math.py`,
   `inpaint.py`, `canvas.py`, `scaling.py`, `api.py`:
   https://github.com/Guppy779/NovelAI-Krita-plugin
3. Dd154663/SDStudio, `src/renderer/models/focusedInpaint.ts`:
   https://github.com/Dd154663/SDStudio
4. GitHub issue #22 (feature request).
