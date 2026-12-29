import 'dart:math' as math;

/// Anlas price of a single image generation, mirroring the formula the
/// official NovelAI web frontend uses to show the cost badge.
///
/// Ported from RedContritio's gateway fork (MIT). The base-price
/// coefficients, the SMEA multipliers and the per-reference surcharges are
/// the frontend's constants; the "free on Opus" rule (≤ 1024×1024 px,
/// ≤ 28 steps, with or without an input image) matches [estimateCostKind] in
/// `nai_model.dart`. This only answers "how many Anlas *if* charged" — the
/// V5 Opus usage battery (free renders that draw from an allowance) is
/// [estimateCostKind]'s job, so combine the two: battery/free → 0,
/// otherwise [estimateNaiImageCost].
///
/// The exact numbers are unverified against NovelAI's billing (there is no
/// public price table) and may drift as pricing changes.
const double _areaCoefficient = 2.951823174884865e-6;
const double _stepAreaCoefficient = 5.753298233447344e-7;
const int _opusFreeMaxPixels = 1024 * 1024;

/// Multiplier NovelAI applies on top of the strength-scaled img2img price for
/// Enhance "Max" (`upscaled_enhance: true`), priced at the OUTPUT size.
///
/// Fit to four live Opus runs on 2026-09-09 (V5 Full, `k_euler_ancestral`):
/// 896×1152 → 1564×2011 at 23 steps cost 23 Anlas at strength 0.3 and 45 at
/// 0.6; at 28 steps / 0.3 it cost 27; 512×768 → 1024×1536 at 23 steps / 0.3
/// cost 12. Every factor in (1.444, 1.471] reproduces all four exactly; 1.46
/// is the middle of that band. Max is charged in Anlas even on Opus — the V5
/// allowance was untouched in all four runs.
const double naiMaxEnhanceCostFactor = 1.46;
const int _opusFreeMaxSteps = 28;

/// Anlas per Character Reference ("precise" director reference) per image.
const int _preciseReferenceAnlas = 5;

/// Anlas per Vibe Transfer reference beyond the fourth, per image.
const int _extraVibeAnlas = 2;
const int _freeVibeReferences = 4;

/// Medium effort pricing, read from the cost function in NovelAI's site bundle
/// on 2026-12-29 and not yet checked against a real charge: the price of a
/// 23-step image divided by 1.75, without the usual round-up before V5's 1.5
/// surcharge. Two community clients use an older reading (14 steps with the
/// step part divided by 1.06521739), which comes out about 2 Anlas higher at
/// 832x1216.
const int _mediumPricedSteps = 23;
const double _mediumDivisor = 1.75;

/// NovelAI's site multiplies the price of every V5 model (Full, Medium and
/// Curated) by this, after rounding the base price up (Medium is not rounded)
/// and before applying the img2img strength.
const double _v5Surcharge = 1.5;

/// Breakdown of an estimated Anlas charge for one request (possibly a batch).
class NaiImageCostEstimate {
  final int totalAnlas;
  final int baseAnlas;
  final int directorReferenceAnlas;
  final int vibeReferenceAnlas;

  /// Base price of one image before the Opus discount is applied.
  final int perImageBaseAnlas;
  final int serialImages;

  /// True when the base price was waived by the "free on Opus" rule.
  final bool opusBaseDiscountApplied;

  const NaiImageCostEstimate({
    required this.totalAnlas,
    required this.baseAnlas,
    required this.directorReferenceAnlas,
    required this.vibeReferenceAnlas,
    required this.perImageBaseAnlas,
    required this.serialImages,
    required this.opusBaseDiscountApplied,
  });

  bool get isZeroCost => totalAnlas == 0;
  bool get hasReferenceCost => directorReferenceAnlas > 0;
  bool get hasVibeCost => vibeReferenceAnlas > 0;
}

/// NovelAI's "free on Opus" rule for the base image price: ≤ 1024×1024 px
/// and ≤ 28 steps. The SMEA multipliers do not break it, and neither does an
/// input image: NovelAI documents Opus Focused Inpainting (an inpaint at
/// ~1 MP) as free, and novelai-python's cost model (`_cost.py`) applies the
/// same size/steps test with no image condition. Enhance "Max" is the
/// exception and is handled by [estimateNaiImageCost].
bool isOpusFreeBaseImage({
  required int width,
  required int height,
  required int steps,
}) {
  return width * height <= _opusFreeMaxPixels && steps <= _opusFreeMaxSteps;
}

/// Estimates the Anlas a generate-image request will be charged.
///
/// [serialImages] is the batch size (`n_samples`); reference surcharges are
/// charged per image. [strengthFactor] is the img2img strength (base price
/// scales with it). [isOpus] enables the free-base-image rule.
/// [upscaledEnhance] (Enhance "Max") is always charged: four live Opus runs
/// on 2026-09-09 were billed in Anlas (see [naiMaxEnhanceCostFactor]).
/// [isV5] adds the V5 surcharge, except to Max, whose factor already holds it.
/// [mediumEffort] prices V5 Full Medium (surcharge included); [steps] is then
/// only used for the free-on-Opus rule.
NaiImageCostEstimate estimateNaiImageCost({
  required int width,
  required int height,
  required int steps,
  required bool smea,
  required bool smeaDyn,
  required bool isOpus,
  int serialImages = 1,
  bool upscaledEnhance = false,
  bool isV5 = false,
  bool mediumEffort = false,
  double strengthFactor = 1.0,
  int directorReferenceCount = 0,
  int vibeReferenceCount = 0,
}) {
  final imageCount = math.max(1, serialImages);
  final area = math.max(1, width) * math.max(1, height);
  final multiplier = smeaDyn ? 1.4 : (smea ? 1.2 : 1.0);
  final pricedSteps = mediumEffort ? _mediumPricedSteps : steps;
  final rawBase =
      (_areaCoefficient * area) + (_stepAreaCoefficient * area * pricedSteps);
  // Max's factor was fit to V5 renders, so it already holds the surcharge.
  final surcharge =
      (isV5 || mediumEffort) && !upscaledEnhance ? _v5Surcharge : 1.0;
  final weightedBase = mediumEffort
      ? rawBase / _mediumDivisor * surcharge
      : rawBase.ceil() * multiplier * surcharge;
  final perImageBase = math.max((weightedBase * strengthFactor).ceil(), 2);
  final opusBaseDiscountApplied = isOpus &&
      !upscaledEnhance &&
      isOpusFreeBaseImage(width: width, height: height, steps: steps);
  final baseAnlas = opusBaseDiscountApplied ? 0 : perImageBase * imageCount;
  final directorAnlas =
      math.max(0, directorReferenceCount) * _preciseReferenceAnlas * imageCount;
  final extraVibes = math.max(0, vibeReferenceCount - _freeVibeReferences);
  final vibeAnlas = extraVibes * _extraVibeAnlas * imageCount;

  return NaiImageCostEstimate(
    totalAnlas: baseAnlas + directorAnlas + vibeAnlas,
    baseAnlas: baseAnlas,
    directorReferenceAnlas: directorAnlas,
    vibeReferenceAnlas: vibeAnlas,
    perImageBaseAnlas: perImageBase,
    serialImages: imageCount,
    opusBaseDiscountApplied: opusBaseDiscountApplied,
  );
}
