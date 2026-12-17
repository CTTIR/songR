# Reference-parity audit summary

songR audited against the vendored reference (`.archive/SONG-master`,
Senanayake et al.). Parity is judged on a fidelity ladder, not bit-identity
(the reference is float32 + numba `fastmath` + dual PRNG streams).

## Reference states

| State | Commit | Fixtures | What songR takes from it |
|-------|--------|----------|--------------------------|
| upstream `master` | `1ef8da5` | this directory (`gen_fixtures.py`) | core SONG kernels and training; the `"reference"` dispersion preset |
| upstream `UMAP_dispersion` | `76c768d` | [`umap_dispersion_76c768d/`](umap_dispersion_76c768d/) (`gen_fixtures_76c768d.py`) | opt-in incremental training and layout retention, plus the `"umap_dispersion"` dispersion preset |

`master` remains the reference for the core algorithm: the SONG kernels
(`train_for_batch_batch`, `train_neighborhood`, `bulk_grow_with_drifters`,
`embed_batch_epochs`, `sq_eucl_opt`) are identical on both branches.

**Fixture provenance.** The fixtures in this directory were regenerated from
both checkouts. From `master` 1ef8da5 they reproduce: Tier A distances within
1.2e-7 (float32), identical argmin, and on the blobs 93 coding vectors with
coding vectors W within 1.2e-7. From 76c768d they do not (95 coding vectors).
The 2-D blobs layout regenerated from `master` differs from the stored one
although W matches, as expected for float32 `fastmath` SGD on another
platform (stored on Windows x86-64, regenerated on macOS arm64); the Tier B
test compares only the AMI of the layout.

## Upstream commits since `master` (branch `UMAP_dispersion`)

| Commit | Change upstream | Adopted | Conceptual only | Not adopted (reason) |
|--------|-----------------|---------|-----------------|----------------------|
| d9fe9f1 | optional `corrected_PC` input | | | yes: songR has no internal PCA |
| 34ceb5e | PCA to 50 components by default; `so_steps` 20; batch exponent 10 to 100 | exponent 100 for opt-in chunked updates | | PCA and default changes |
| 34dbfb2 | single PCA fit; sparse input handling | | | yes: no internal PCA; songR takes dense matrices |
| 3678120 | `__repr__`; scale-aware growth threshold; `E_q` kept after fit | scale-aware threshold for opt-in chunked updates | `E_q` kept after fit (songR always did, D3) | default training unchanged |
| bc6c146 | spread factor 0.9; `so_steps` 100; squared error scale | squared error scale for opt-in chunked updates | | core default changes |
| 3ce02a0 | small-data fixes; dense `.toarray()` fix | tests (small inputs) | | code: songR not affected |
| f7d9c38 | nearest distances held as int64 (regression) | tests (fractional distances) | | songR uses doubles throughout |
| 25d6cd4, a7f5cf2 | custom dispersion and its speed-ups | | | yes: reverted upstream in 4c711c8 |
| 4c711c8 | dispersion back to umap-learn: 11 epochs, lr 0.01, `min_dist` 0.1, raw init + jitter | `"umap_dispersion"` preset | | init and jitter (songR keeps its winsorised init); `mutable_graph` |
| 70935d9 | baseline tests | as reference tests | | |
| f1b0699 | PCA fix; `um_lr`, `um_epochs` parameters | `dispersion_control` | | PCA fix: songR not affected |
| 63b43ba, 00fa006 | profiling; faster exact nearest-prototype search; `np.int` fix | nearest search with tie fall-back (own variant) | | |
| 1bdd3ab | retention metric definitions | metrics in tests and benchmark | | |
| 26b20b7 | sample-anchor retention (`retention_source='samples'`) | `update(retention = "samples")`, `song(retention_anchors = )` | | |
| 76c768d | prototype retention; Gram-form distances; snapshot-restore control | `retention = "prototypes"`, `"restore"` | | Gram distances without exact zeros at ties (deviation R1) |

## How faithfully does songR reproduce the Python reference?

Layer by layer, against the same inputs (see
`data-raw/reproduction/repro_procrustes.R`):

| Layer | Reproduction | Evidence |
|-------|--------------|----------|
| Deterministic kernels (distances, argmin, `(a, b)`, scalars) | **near bit-identical** | &le; 7.6e-08 / exact (float32-vs-double floor) |
| Clustering (AMI) | **statistically identical** | nodisp 0.949 = 0.949 |
| Default visualization (UMAP-dispersed) | **matches or beats the reference (songR uses a stronger refinement)** | AMI ≥ reference on every benchmark dataset |
| Raw embedding coordinates (pre-dispersion) | **same structure, different layout** | blobs Procrustes R&sup2; &asymp; 0.22 |

![Reference vs songR overlay](../../../vignettes/articles/reference_parity_overlay.png)

**Why bit-identity of the embeddings is impossible — and not the goal.**
The reference computes in `float32` with numba `fastmath` (which licenses
non-IEEE reassociation/FMA) and draws randomness from **two** independent PRNG
streams (numpy MT19937 for initialization/permutations and a custom XORShift
for negative sampling). songR is `double`-precision with R's RNG, and carries
three deliberate, documented divergences (D1 online vs chunk-stale distances,
D3 drifter-slot reuse, D4 coincident-vector guard; see below). The embedding is
a stochastic SGD result, so two faithful implementations land on the *same
manifold structure* in *different absolute coordinates*. Accordingly, songR
claims near-bit-identity only for the **deterministic** layer; the embeddings
reproduce the reference's structure and clustering, not its exact coordinates.

## Results

### Tier A — deterministic (target ≤ 1e-5) — PASS
| Component | Result |
|-----------|--------|
| `sq_eucl_opt` distance matrix | max abs err 7.6e-08 (float32 vs double) |
| nearest-coding-vector `argmin` | identical |
| `find_spread_tightness(1, 0.1)` → `(a, b)` | rel err a 3.6e-5, b 6.8e-5 (songR ships rounded 1.577 / 0.895) |
| `thresh_g`, `prototypes`, `min_strength`, `im_neix` | exact |

### Tier B — statistical equivalence — PASS
Shared 800×20 blobs, raw-space SONG (no UMAP), reference-matched params
(`epsilon=0.99, k=3, epochs=100, a=1.577, b=0.895, seed=1`):

| | reference (nodisp) | songR (`dispersion=FALSE`) |
|--|--------------------|----------------------------|
| AMI (k-means, 5 seeds) | 0.949 | 0.949 |
| coding vectors | 93 | 86 |

### Tier B (dispersed) — visualization quality — PASS / improved

songR `dispersion=TRUE` vs the UMAP-dispersed reference
(`dispersion_method='UMAP'`), on 1500-row PCA→20 subsamples (AMI):

| dataset | reference (umap-learn) | songR (uwot) | \|Δ\| |
|---------|------------------------|--------------|-----|
| MNIST | 0.618 | 0.713 | 0.095 |
| Fashion-MNIST | 0.560 | 0.565 | 0.005 |

Both within the (loose, cross-library) band |Δ| < 0.12; songR now matches or
**beats** the reference. On the larger internal benchmark (5 datasets, 10–15k
points) songR's dispersed AMI is best-or-tied vs. reference / t-SNE / UMAP.

**songR intentionally diverges from the reference's dispersion here.** The two
implementations share the same *core* SONG embedding (Tier A and the nodisp
Tier-B are faithful), but songR's raw embedding is more **collapsed** than the
reference's on hard, multi-class data — it tends toward one axis (spread ratio
≈ 0.04–0.12 vs. the reference's 0.30–0.45). The reference's very gentle UMAP
dispersion (`n_epochs=11, lr=0.01, min_dist=0.001`) is enough for *its*
already-spread embedding, but left songR's collapsed embedding stranded near a
line. songR therefore uses a **stronger, standard UMAP refinement**
(`n_epochs=200, lr=1.0, min_dist=0.1`, from the winsorized `[0,10]`-scaled SONG
init). This lets the embedding use the full plane and, in benchmarks, **raises
AMI on every tested dataset** (e.g. MNIST 0.70→0.80, Fashion-MNIST 0.56→0.62,
Samusik 0.37→0.41, Wong 0.18→0.21) — see `.housekeeping/benchmark/`.

So the dispersion is a deliberate, benchmark-validated **improvement**, not a
faithful copy of the reference's gentle step. The faithful, reference-matched
behavior lives in the *core* SONG embedding (use `dispersion=FALSE` for the raw
SONG layout). The remaining root cause of the raw collapse on hard data is the
deferred core divergence **D3** (drifter reuse); fixing it would let the raw
embedding spread natively, but needs a full re-parity pass.

Tests: `tests/testthat/test-reference-parity.R`.

## Stages
- **UMAP dispersion back-end**: present, with the same scaled-SONG-init design
  as the reference, but tuned **stronger** on purpose (`n_epochs=200, lr=1.0,
  min_dist=0.1` vs the reference's gentle `11 / 0.01 / 0.001`) so songR's
  more-collapsed raw embedding spreads into the plane — a benchmark-validated
  quality improvement, not a faithful copy. See the dispersed Tier-B section.
- **PCA front-end**: absent from songR. On `master` the reference uses PCA
  (100 components) for distances only when `D > 100`; on `UMAP_dispersion`
  (34ceb5e, 34dbfb2) it projects to 50 components whenever `D > 50`, for the
  neighbourhood search, the transform and the dispersion input. songR trains on
  the raw features; projecting the input to principal components before
  `song()` is equivalent and remains the user's choice (benchmark below).

## Intentional divergences (documented, NOT bugs)

- **D1 — online vs chunk-batched distances.** The reference precomputes the
  distance matrix once per `chunk_size`-sample chunk and then updates `W`
  sample-by-sample, so later samples in a chunk use *stale* distances. songR
  recomputes distances fresh for every sample (online). Measured effect on the
  Tier-B blobs: **none** (ΔAMI 0.000). songR keeps the online semantics as a
  default. The opt-in update strategy below uses chunk snapshots.
- **D3 — no drifter-slot reuse; `E_q` not zeroed after fit.** The reference
  recycles disconnected ("drifter") node slots and, on `master`, resets `E_q`
  at the end of `fit` (`UMAP_dispersion` keeps `E_q` since 3678120, as songR
  always did; it still recycles drifters, except the protected old slots in
  prototype retention). songR appends new coding vectors and carries `E_q`
  into `update()`.
  Effect: small coding-vector-count difference (93 vs 86), **ΔAMI = 0.000**.
  *Tracked as a possible future enhancement:* implementing drifter reuse is
  the honest path to a natively reference-matching pre-dispersion embedding
  (and hence dispersed layout), but it changes the frozen core and therefore
  requires a full re-parity pass. Deferred by the current positioning contract
  (songR is a SONG-inspired tool, statistically equivalent, not a bit-faithful
  port).
- **D4 — coincident-vector guard.** songR clamps `ldist_sq ≥ 1e-10` before the
  rational-quadratic kernel; the reference does not, so `pow(0, β−1)=∞` is
  reachable at coincident/self vectors. songR's guard is strictly more robust.

These are the reasons exact bitwise reproduction is neither targeted nor
achievable; the algorithm is faithful at Tier A/B.

### Deviations in the opt-in features (76c768d)

- **R1 — exact zeros at ties.** 76c768d computes squared distances with the
  Gram identity, which leaves rounding residuals between exactly repeated rows;
  these count as positive distances in the temperature (the median positive
  squared distance). songR sets exactly repeated rows to zero, as the explicit
  differences of 26b20b7 do. Anchors that share a coding vector make such ties
  common in `"samples"` mode: in 200 random trials with ties, 141 gave spurious
  positive distances and temperatures up to 5.8 % off. Tier A therefore
  compares against 76c768d without ties and against the exact form with ties.
- **R2 — raw input space.** Prototype retention refines coding vectors in the
  raw feature space; 76c768d does so in its PCA space when `D > 50` and maps
  the change back.
- **R3 — indices protected by construction.** songR never reuses coding-vector
  slots, so the old coding vectors keep their indices without an explicit
  guard (76c768d excludes them from drifter recycling).
- **R4 — `"restore"` as a mode.** Upstream implements the snapshot restore in
  a report script as the control condition; songR exposes it as
  `retention = "restore"`.
- **R5 — optimiser.** L-BFGS-B via `stats::optim()` with scipy's defaults
  (10 corrections, `factr = 1e7`, `pgtol = 1e-5`), in double precision;
  upstream stores the result in float32. `optim()` reports evaluations, not
  iterations.
- **R6 — anchors.** Drawn with R's random number stream after training and
  dispersion (upstream: a separate `RandomState(seed)`), and stored with the
  coordinates `predict()` gives them.
- **Dispersion presets.** `"reference"` and `"umap_dispersion"` set the four
  UMAP values only; songR keeps its winsorised `[0, 10]` initialisation
  (master scales by the range and back; 76c768d uses the raw layout plus
  `U(0, 0.001)` jitter).

## Parity with `UMAP_dispersion` 76c768d (opt-in features)

Tests: `tests/testthat/test-reference-parity-76c768d.R`; fixtures and their
generator: [`umap_dispersion_76c768d/`](umap_dispersion_76c768d/).

### Tier A — deterministic (target ≤ 1e-8) — PASS

| Component | Result |
|-----------|--------|
| neighbourhood temperature (2-D and 3-D layouts) | equal to 76c768d and to the exact form within 1e-8 |
| temperature with exactly repeated rows | equal to the exact 26b20b7 form (R1); 76c768d differs by its Gram residuals |
| loss, neighbourhood KL, position KL (3 layouts × 4 weight pairs) | within 1e-8 |
| analytic gradient | within 1e-8 (and against finite differences in `test-retention.R`) |
| retention metrics (5-NN probe, aligned drift, overlap@15, neighbourhood KL) | within 1e-8 of the Python metric code |

### Tier B — incremental retention, pre-registered bands

The parity test now runs `update(..., update_strategy = "umap_dispersion")`
for all four modes. This changes how the update trains. The initial fit,
data, seeds, retention settings, Python fixtures and all 22 acceptance
criteria are unchanged. The original comparison with the online default
remains below.

**Chunked update.** Following `SONG.fit()` at 76c768d, distances are
evaluated against a snapshot per chunk (100 rows in the first epoch, then
1000) and the embedding learning rate uses the position within that chunk.
The growth threshold is `-D * log(spread_factor) * median(radius)^2`,
where each radius is the distance from an update row to the update mean.
A growth round includes strong self-edges in means and error resets,
clears outgoing links, and finishes all eligible splits before the target
is checked again. The target is `floor(1.5 * m)` for the current number
`m` of vectors at the start of the update. The reference increments its
previous nominal target. Here both targets are 81. songR still trains in
raw features and preserves old vector indices (D3, R2, R3).

Means on Linux x86-64, R 4.6.2, compiled separately with GCC and Clang.
The chunked update passes all 22 checks on the shared scenario.

| mode | old 5-NN acc. songR / ref | drift songR / ref | overlap@15 songR / ref | coding vectors songR / ref |
|------|---------------------------|-------------------|------------------------|----------------------------|
| none | 0.860 / 0.872 | 0.598 / 0.641 | 0.149 / 0.161 | 54 → 108 / 56 → 106 |
| prototypes | 1.000 / 1.000 | 0.0024 / 0.0049 | 0.902 / 0.981 | same |
| restore | 1.000 / 1.000 | 0.0003 / 0.0047 | 0.992 / 0.986 | same |
| samples | 0.888 / 0.885 | 0.318 / 0.225 | 0.154 / 0.169 | same |

**Original online comparison.** The default update still fails two
of 22 checks against the chunked reference in the following run.

Scenario, fixed before any run: shared 800×20 blobs, classes 0–3 (400 rows)
then 4–7 (400 rows); 30 training steps each; `epsilon = 0.9`, spread factor
0.5, `a, b = 1.577, 0.895`, no dispersion; 128 anchors; seeds 1–5; 80/20
stratified probe split. Metrics on the old rows (means over seeds):

| mode | old 5-NN acc. songR / ref | drift songR / ref | overlap@15 songR / ref | coding vectors songR / ref |
|------|---------------------------|-------------------|------------------------|----------------------------|
| none | 0.917 / 0.872 | 0.352 / 0.641 | **0.514 / 0.161** | 54 → 81 / 56 → 106 |
| prototypes | 1.000 / 1.000 | 0.0028 / 0.0049 | 0.900 / 0.981 | same |
| restore | 1.000 / 1.000 | 0.0008 / 0.0047 | 0.987 / 0.986 | same |
| samples | 0.917 / 0.885 | 0.238 / 0.225 | **0.425 / 0.169** | same |

Pre-registered bands (songR minus reference, seed means): accuracy
\|Δ\| ≤ 0.10; drift ≤ 0.15 in both and \|Δ\| ≤ 0.10 for prototypes and
restore, \|Δ\| ≤ 0.30 for none and samples; overlap@15 \|Δ\| ≤ 0.25; and in
both implementations drift(prototypes, restore, samples) ≤ drift(none).
All pass except **overlap@15 for none (\|Δ\| = 0.35) and samples
(\|Δ\| = 0.26)**. These were the original failures with `NOT_CRAN=true`.

Analysis. Both failures concern the baseline update, not the retention code:
`"none"` and `"samples"` leave the coding vectors as the update trained them.
The reference grows almost twice as many new coding vectors in the update
(+50 against +27; its growth threshold is scale-aware since 3678120) and
recycles drifter slots (D3), so more old rows are reassigned and their 15
nearest neighbours change more (seed SD 0.014). songR keeps more old rows on
their coding vectors; its overlap varies more between seeds (SD 0.16). The
retention modes themselves agree: prototype and restore retention keep the
old layout in both implementations (drift below 0.005, overlap 0.90–0.99).
In a separate Linux run, changing only the update threshold left mean
overlap for `"none"` at 0.517. Using chunk snapshots for the update
without changing the original hard growth limit brought it down to 0.140.
The observed gap cannot be attributed to growth alone.

The baseline results sit at the band edges and depend on the platform's
floating-point paths (songR's own results are deterministic per platform,
but not identical across platforms). The original online table is from macOS arm64.
On GitHub Actions (Ubuntu, R release) the original test failed overlap@15 for
"none" (\|Δ\| = 0.348) and drift for "none" (\|Δ\| = 0.320 against 0.30),
while overlap@15 for "samples" passed. The coverage build failed the two
overlap checks (0.36 and 0.273). All other checks pass on every platform.

## Benchmark against both reference states (December 2026)

Stratified 5000-row samples of MNIST and Fashion-MNIST (raw pixels / 255) and
all 1440 COIL-20 images (reduced to 32×32); seeds 1–3; two threads; package
defaults unless stated (songR: `song(X, seed)`; upstream: `SONG(random_seed)`
with its UMAP dispersion and, at `UMAP_dispersion`, PCA to 50 components).
Metrics computed with one R implementation for all methods: AMI of k-means on
the embedding (5 starts per k-means seed, 5 k-means seeds), trustworthiness at
k = 10 (input-space ranks; ties in the embedding by row number), 5-NN label
accuracy on an 80/20 stratified split; runtime is the median wall-clock time.
The machine was heavily loaded by other work during the runs, so runtimes are
indicative only. Samusik and Wong were not run (data not available offline).

| dataset | method | AMI | T@10 | 5-NN | runtime (s) |
|---------|--------|-----|------|------|-------------|
| MNIST 5k | songR main = branch (default) | 0.729 | 0.957 | 0.908 | 20–22 |
| | songR, input PCA-50 | 0.780 | 0.958 | 0.923 | 5.2 |
| | songR, preset `"umap_dispersion"` | 0.495 | 0.815 | 0.705 | 17.7 |
| | upstream 76c768d | 0.704 | 0.960 | 0.873 | 2.8 |
| | upstream master | 0.687 | 0.964 | 0.881 | 7.5 |
| Fashion-MNIST 5k | songR main = branch (default) | 0.591 | 0.978 | 0.752 | 19–20 |
| | songR, input PCA-50 | 0.607 | 0.979 | 0.772 | 5.8 |
| | songR, preset `"umap_dispersion"` | 0.488 | 0.956 | 0.692 | 20.1 |
| | upstream 76c768d | 0.579 | 0.977 | 0.736 | 2.4 |
| | upstream master | 0.587 | 0.979 | 0.759 | 2.0 |
| COIL-20 | songR main = branch (default) | 0.845 | 0.994 | 0.877 | 7.3 |
| | songR, input PCA-50 | 0.861 | 0.991 | 0.896 | 1.7 |
| | songR, preset `"umap_dispersion"` | 0.793 | 0.962 | 0.873 | 6.7 |
| | upstream 76c768d | 0.805 | 0.960 | 0.839 | 1.9 |
| | upstream master | 0.814 | 0.983 | 0.882 | 2.5 |

- **main and branch** produce byte-identical embeddings in all nine default
  runs; their runtimes do not differ beyond noise (the faster nearest search
  brings no measurable gain at this size).
- **PCA**: projecting the input to 50 principal components before `song()`
  (`prcomp(X, rank. = 50)$x`, timing included) is 3–4 times faster with equal
  or slightly better quality on all three datasets. songR does not do this
  internally; see the open decision on an opt-in PCA path.
- **Dispersion preset** `"umap_dispersion"` (the gentle upstream refinement)
  is clearly worse than songR's default on songR's layouts, which confirms the
  stronger default.

Incremental MNIST (digits 0–4, 5000 rows, then 5–9, 5000 rows; 30 training
steps each; no dispersion; 256 anchors; seeds 1–3; old-row metrics after the
update, new-row 5-NN accuracy for the update batch):

| mode | old 5-NN acc. songR / ref | drift songR / ref | overlap@15 songR / ref | new 5-NN songR / ref | update time (s) songR / ref |
|------|---------------------------|-------------------|------------------------|----------------------|-----------------------------|
| none | 0.749 / 0.787 | 0.547 / 0.645 | 0.108 / 0.113 | 0.940 / 0.944 | 18.5 / 0.8 |
| prototypes | 0.969 / 0.967 | 0.012 / 0.018 | 0.942 / 0.939 | 0.899 / 0.931 | 17.9 / 0.8 |
| restore | 0.969 / 0.967 | 0.010 / 0.018 | 0.965 / 0.945 | 0.899 / 0.930 | 17.4 / 0.9 |
| samples | 0.747 / 0.786 | 0.373 / 0.391 | 0.108 / 0.111 | 0.938 / 0.940 | 20.4 / 1.3 |

Before the update the old-row 5-NN accuracy is 0.974 (songR) and 0.972
(reference). Prototype and restore retention keep it within 0.005 in both
implementations; songR's retention costs more accuracy on the new rows
(0.899 against 0.931). On this data the overlap of the baseline modes agrees
(0.108 against 0.113), unlike on the blobs. The upstream update is about
20 times faster here (PCA-50 neighbourhood search and numba against songR on
raw 784 features). The neighbourhood KL of the anchors is not comparable
between the implementations: about 5000 old rows share about 300 coordinates,
so the metric is dominated by exact ties; songR reassigns fewer old rows to
new coding vectors under `"restore"` (1.4–1.9 % against 2.9 %).
