# Fit a SONG Model for Dimensionality Reduction

Performs non-linear dimensionality reduction using the Self-Organizing
Nebulous Growths (SONG) algorithm. SONG builds a codebook of coding
vectors connected by a topology-preserving graph, then maps the graph
into a low-dimensional embedding space. Unlike t-SNE and UMAP, the
resulting model supports incremental updates with new data via
[`update.song_model`](https://cttir.github.io/songR/reference/update.song_model.md).

## Usage

``` r
song(
  X,
  d = 2L,
  k = 3L,
  epsilon = 0.9,
  epochs = 50L,
  alpha = 1,
  a = 1.577,
  b = 0.895,
  spread_factor = 0.5,
  neg_sample_rate = 5L,
  max_age = 3L,
  e_min = NULL,
  max_prototypes = NULL,
  lr_sigma = 5,
  dispersion = TRUE,
  seed = NULL,
  verbose = TRUE,
  feature_manifest = NULL,
  dispersion_control = NULL,
  retention_anchors = 0L
)
```

## Arguments

- X:

  Numeric matrix of input data (`n x D`), or a data.frame with all
  numeric columns (will be coerced to matrix).

- d:

  Integer. Output dimensionality (default: 2).

- k:

  Integer. Neighbourhood size for the coding-vector graph. Corresponds
  to `dim + n_neighbors` in the Python reference. Must be `>= d + 1`
  (default: 3, which matches Python's `n_neighbors = 1` with `dim = 2`).

- epsilon:

  Numeric. Edge decay rate, in `(0, 1)` (default: 0.9). Lower values
  produce sparser, faster-pruning graphs.

- epochs:

  Integer. Number of self-organisation iterations (default: 50, matching
  Python's `so_steps`).

- alpha:

  Numeric. Initial SO learning rate (default: 1.0). Each sample moves
  its nearest coding vector by this fraction of their distance, and the
  rate decays over the epochs (see `lr_sigma`). Values above 1 overshoot
  the sample, and large values can make training unstable. There is no
  fixed threshold: it depends on the data, `epochs` and `lr_sigma`.
  Coding vectors that become nonfinite or leave the range of the data by
  more than a factor of 1000 raise an error of class
  `song_error_diverged`; a fit that returns without this error is not
  thereby shown to be stable.

- a:

  Numeric. Rational-quadratic kernel parameter (default: 1.577, from
  `find_spread_tightness(spread=1, min_dist=0.1)`).

- b:

  Numeric. Rational-quadratic kernel parameter (default: 0.895).

- spread_factor:

  Numeric. Controls growth threshold \\\theta = -\ln(D) \cdot
  \ln(\mathrm{sf})\\; higher values produce more coding vectors. In
  `(0, 1)` (default: 0.5).

- neg_sample_rate:

  Integer. Number of negative samples per positive edge during repulsion
  (default: 5).

- max_age:

  Integer. Controls automatic edge pruning: edges weaker than
  `epsilon^(d + max_age)` are removed (default: 3).

- e_min:

  Numeric or `NULL`. Minimum edge strength below which edges are pruned.
  `NULL` (default) auto-computes as `epsilon^(d + max_age)`, matching
  the Python reference.

- max_prototypes:

  Integer or `NULL`. Maximum number of coding vectors. `NULL` (default)
  auto-computes as `floor(exp(log(n) / 1.5))`, matching the Python
  reference. The codebook graph is stored as a dense matrix, so training
  memory grows with the square of this value (at least
  `8 * (max_prototypes + 200)^2` bytes; the returned model holds further
  copies of the graph).

- lr_sigma:

  Numeric. Decay constant for the SO learning-rate schedule:
  `so_lr = alpha * exp(-lr_sigma * (epoch/epochs)^2)`. Default: 5.0
  (matches Python).

- dispersion:

  Logical. If `TRUE` (default) and uwot is available, runs a UMAP
  refinement step initialised from the SONG embedding. This follows the
  Python reference implementation's
  [`transform()`](https://rdrr.io/r/base/transform.html) method and
  dramatically improves visual cluster separation. Without uwot the step
  is skipped and the raw SONG embedding is returned; see Details.

- seed:

  Integer or `NULL`. Random seed for reproducibility. A non-`NULL` seed
  is passed to [`set.seed`](https://rdrr.io/r/base/Random.html), so it
  also resets the random number stream of the session; with `NULL` the
  current stream is used and advanced.

- verbose:

  Logical. Whether to print progress per epoch (default: TRUE).

- feature_manifest:

  Optional data frame with exactly these character columns, in order:
  `feature`, `compartment`, `statistic`, `unit`, `transform`,
  `normalization`. Rows must follow the named input columns. Describe
  complete externally applied transform/normalisation recipes, including
  parameters or a versioned reference identifier; use
  `"identity"`/`"none"` when applicable. The manifest records
  declarations; it does not apply transformations or establish that
  supplied measurements have the declared physical meaning.

- dispersion_control:

  Settings of the UMAP refinement used when `dispersion = TRUE`: `NULL`
  (default) for the songR settings (`n_epochs = 200`,
  `learning_rate = 1`, `min_dist = 0.1`, `n_neighbors = 15`), a named
  list overriding any of these four values, or the name of a preset:
  `"songR"` (the default), `"reference"` (the values of the upstream
  branch `master`: 11, 0.01, 0.001, 15) or `"umap_dispersion"` (the
  upstream branch `UMAP_dispersion` at commit 76c768d: 11, 0.01, 0.1,
  15). The presets set these values only; the initialisation stays the
  winsorised SONG layout described in Details.

- retention_anchors:

  Integer. Number of training rows to store as anchors for
  `update(retention = "samples")` (default 0: none). With a positive
  value, `min(retention_anchors, nrow(X))` rows are drawn at random
  after training and stored, with the coordinates
  [`predict.song_model()`](https://cttir.github.io/songR/reference/predict.song_model.md)
  gives them, in `retention_anchors` of the returned model. The model
  then contains raw training rows. Must be 0 or at least 2.

## Value

An S3 object of class `"song_model"` containing:

- Y:

  Embedding coordinates of coding vectors (`n_coding x d`).

- C:

  Coding vectors (`n_coding x D`).

- E:

  Directed adjacency matrix (`n_coding x n_coding`) of edge strengths,
  with a zero diagonal.

- E_s:

  Symmetric adjacency matrix, `(E + t(E)) / 2`.

- adj:

  Internal training state: `E` with a unit diagonal, used to continue
  training in
  [`update.song_model`](https://cttir.github.io/songR/reference/update.song_model.md).

- E_q:

  Internal training state: accumulated squared quantisation error per
  coding vector, which drives codebook growth.

- assignments:

  Integer vector of length `n`: nearest CV index.

- embedding:

  Embedding coordinates for all input points (`n x d`).

- parameters:

  List of all hyperparameters used.

- n_epochs:

  Number of epochs run in this call.

- converged:

  Always `FALSE`: training runs for the requested number of epochs and
  has no early-stopping criterion.

- n_input:

  Number of training observations.

- D:

  Number of input features.

- feature_contract:

  Versioned feature order, declared metadata and missing-value policy.

- lineage:

  Projection version, parent identifier and reprojection policy.

- retention_anchors:

  Only with `retention_anchors > 0`: a list with the anchor rows `X`,
  their coordinates `Y` and their row numbers `rows`.

## Details

Named training columns are bound in exact order and must also be named
in prediction and updates. An explicit manifest must be supplied again,
unchanged, to predict or update a model trained with one.
Missing/nonfinite measurements are rejected; no feature is silently
reordered or imputed. Unnamed training data retains positional
compatibility and cannot verify feature semantics. Legacy models without
a contract also retain positional behaviour. Integer controls must be
scalar, finite, whole numbers within R's integer range; fractional
values are rejected rather than truncated. Numeric controls must be
finite, and `lr_sigma` must be non-negative.

With `dispersion = TRUE` the returned `embedding` is the UMAP-refined
layout and `Y` holds, for each coding vector, the centroid of its
assigned points in that layout, so that
[`predict.song_model()`](https://cttir.github.io/songR/reference/predict.song_model.md)
projects into the same coordinates. A coding vector without assigned
points is placed at the edge-weighted mean of its occupied graph
neighbours, or at the occupied coding vector nearest in input space when
it has none. If the refinement fails, for example on very small inputs,
a warning is issued and the raw SONG embedding is returned.
`parameters$dispersion` records the request, not whether uwot was
available.
[`update.song_model()`](https://cttir.github.io/songR/reference/update.song_model.md)
continues the core SONG training and does not repeat the refinement.

The default refinement (200 epochs, learning rate 1, `min_dist` 0.1) is
stronger than in the Python reference: songR's raw layout is more
collapsed on hard, multi-class data, and the stronger refinement raised
AMI on every benchmark dataset. `dispersion_control` exposes these
values; the presets `"reference"` and `"umap_dispersion"` use the
gentler upstream values. `parameters$dispersion_control` records the
resolved settings.

songR trains on the features as given. The upstream Python
implementation projects inputs with more than 50 columns to 50 principal
components; doing this before `song()`, for example with
`prcomp(X, rank. = 50)`, was three to four times faster with equal or
better cluster quality on MNIST, Fashion-MNIST and COIL-20 in the
package benchmarks. Apply the same projection
([`predict()`](https://rdrr.io/r/stats/predict.html) of the `prcomp`
object) to data passed to
[`predict.song_model()`](https://cttir.github.io/songR/reference/predict.song_model.md)
and
[`update.song_model()`](https://cttir.github.io/songR/reference/update.song_model.md).

## References

Senanayake, D. A., Wang, W., Naik, S. H., & Halgamuge, S. (2021).
Self-Organizing Nebulous Growths for Robust and Incremental Data
Visualization. *IEEE Transactions on Neural Networks and Learning
Systems*, 32(10), 4588–4602.
[doi:10.1109/TNNLS.2020.3023941](https://doi.org/10.1109/TNNLS.2020.3023941)

Upstream Python implementation (BSD-3-Clause): SONG, branch `master` at
commit 1ef8da5 and branch `UMAP_dispersion` at commit 76c768d,
<https://github.com/damithsenanayake/SONG>. The dispersion presets
follow `song/song.py` of these commits.

## See also

[`update.song_model`](https://cttir.github.io/songR/reference/update.song_model.md),
[`predict.song_model`](https://cttir.github.io/songR/reference/predict.song_model.md),
[`plot.song_model`](https://cttir.github.io/songR/reference/plot.song_model.md)

## Examples

``` r
model <- song(as.matrix(iris[, 1:4]), epochs = 5L, seed = 42)
#> Epoch 1/5 | CVs: 3 | QE: 1.5296 | so_lr: 1.0000 | lr: 1.0000
#> Epoch 2/5 | CVs: 5 | QE: 0.8414 | so_lr: 0.8187 | lr: 0.8000
#> Epoch 3/5 | CVs: 9 | QE: 0.5442 | so_lr: 0.4493 | lr: 0.6000
#> Epoch 4/5 | CVs: 16 | QE: 0.4508 | so_lr: 0.1653 | lr: 0.4000
#> Epoch 5/5 | CVs: 25 | QE: 0.3978 | so_lr: 0.0408 | lr: 0.2000
#> Running UMAP dispersion step...
plot(model, color_by = iris$Species)

```
