# songR – open items

Status after merging the upstream `UMAP_dispersion` sync (upstream
commit 76c768d, PR \#7). Details and numbers: `NEWS.md` and
`tests/testthat/fixtures/reference/PARITY.md`.

## Decisions needed

**Tier B parity bands for the baseline modes.** Two of 22 pre-registered
checks in `test-reference-parity-76c768d.R` fail with `NOT_CRAN=true`.
The cause is the baseline
[`update()`](https://rdrr.io/r/stats/update.html), not retention:
upstream grows +50 coding vectors and reuses drifter slots (D3); songR
grows +27. The retention modes agree (drift \< 0.005). The checks are
skipped on CRAN, but GitHub Actions on Ubuntu, macOS and test-coverage
stay red until this is resolved. The result sits at the band edge and
depends on the platform:

- macOS: <overlap@15> `"none"` \|Δ\| 0.35, `"samples"` \|Δ\| 0.256 (band
  0.25)
- Ubuntu: <overlap@15> `"none"` 0.348, drift `"none"` 0.320 (band 0.30)

Options: (a) accept a documented wider band for the baseline modes,

2.  drop the baseline modes from the band test and keep only the
    direction checks, or (c) address D3 and the growth threshold (see
    below). Do not widen the bands silently.

**Defaults.** Keep the songR dispersion and the no-PCA front end as
defaults (proposal: keep). The `"umap_dispersion"` preset gives clearly
weaker layouts on songR fits (MNIST 5k AMI 0.495).

**D3: drifter reuse in
[`update()`](https://rdrr.io/r/stats/update.html).** Unchanged. Making
it the default would need a full new parity run against both reference
states.

**Version number.** `DESCRIPTION` is still 1.0.0, and `NEWS.md` uses
“development version”. Proposal: 1.1.0, because the new features are
backward compatible.

**Reference state.** Keep upstream `master` (1ef8da5) as the primary
reference while `UMAP_dispersion` is not merged upstream. Revisit once
the upstream author has answered on the merge plans.

## Questions for the upstream author

Is the residual of the Gram-identity distances between exactly repeated
rows (`_squared_distances()` → `neighborhood_temperature()`) intended?
songR follows the explicit-difference form of 26b20b7 (deviation R1).
With tied anchors the temperature differed by up to about 6 %.

Will `UMAP_dispersion` be merged into `master`?

How should the upstream preprint on SONG-initialised UMAP be cited once
it is public?

## Features

**Optional PCA pre-projection** with a stored rotation, applied in
[`update()`](https://rdrr.io/r/stats/update.html) and
[`predict()`](https://rdrr.io/r/stats/predict.html). Measured, not
implemented: a PCA-50 input was 3–4× faster with equal or better AMI
(MNIST 5k: 0.780 vs 0.729).

**Speed of [`update()`](https://rdrr.io/r/stats/update.html) with
retention.** MNIST incremental update about 18 s in songR vs about 0.8 s
upstream (machine under load). Profile it.

**Accuracy on new rows after a retained update.** 0.899 in songR vs
0.931 upstream (MNIST 0–4 → 5–9); check whether this follows from the
smaller growth.

## Benchmarks

Run Samusik and Wong (HDCytoData was not available offline).

Run COIL-20 at full resolution (128×128; only 32×32 was run).

Repeat the runtime measurements on an idle machine; the current timings
are indicative only.

The anchor KL metric is not comparable between implementations (exact
ties dominate it); define a comparable variant before reporting it.

## Release

Local `R CMD check --as-cran` needs LaTeX for the PDF manual (1 ERROR, 1
WARNING without `pdflatex`, identical on the previous `main`); Windows
CI reports 0 errors, 0 warnings, 0 notes.

Before CRAN: resolve the Tier B decision, set the version, run
win-builder, then release and Zenodo deposit (DOI reserved).
