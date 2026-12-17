# Incrementally Update a SONG Model with New Data

Adds new data to an existing SONG model. This is the key differentiator
of SONG over t-SNE and UMAP: training continues from the existing model.
Coding vectors, edges and embedding positions may change. The supplied
object is unchanged; use
[`predict.song_model()`](https://cttir.github.io/songR/reference/predict.song_model.md)
for frozen projection.

## Usage

``` r
# S3 method for class 'song_model'
update(
  object,
  X_new,
  epochs = 50L,
  alpha = NULL,
  verbose = TRUE,
  ...,
  feature_manifest = NULL,
  seed = NULL,
  retention = c("none", "prototypes", "samples", "restore"),
  retention_control = NULL,
  update_strategy = "online"
)
```

## Arguments

- object:

  A `"song_model"` object to update.

- X_new:

  Numeric matrix of new data (`n_new x D`). Must have the same number of
  columns as the original training data.

- epochs:

  Integer. Number of additional training epochs (default: 50).

- alpha:

  Numeric or `NULL`. Initial learning rate for the update. If `NULL`,
  uses the original learning rate (default: NULL).

- verbose:

  Logical. Whether to print progress (default: TRUE).

- ...:

  Ignored.

- feature_manifest:

  The unchanged manifest supplied at training, if any. Named features
  must follow training order. See
  [`song()`](https://cttir.github.io/songR/reference/song.md) for the
  contract.

- seed:

  Optional integer seed for update training. `NULL` preserves the
  existing random-stream behaviour; the original fit seed is not reused.
  A non-`NULL` seed is passed to
  [`set.seed()`](https://rdrr.io/r/base/Random.html) and resets the
  session's random number stream.

- retention:

  Layout retention after the update, one of `"none"` (default: the
  update as before), `"prototypes"`, `"samples"` or `"restore"`. See
  "Layout retention".

- retention_control:

  `NULL` or a list with any of `kl_weight` (default 1),
  `position_weight` (default 1) and `maxiter` (default 30), used by
  `retention = "prototypes"` and `"samples"`. The weights must be
  non-negative and not both zero; `maxiter` is the iteration limit of
  the L-BFGS-B optimisation.

- update_strategy:

  `"online"` (default) uses the current coding vectors for every row and
  caps growth at `ceiling(1.5 * m)`, where `m` is the number of coding
  vectors before this update. `"umap_dispersion"` uses the update
  schedule of the upstream branch at 76c768d, described below. Choose
  the strategy separately on each call.

## Value

An updated `"song_model"` object with grown codebook incorporating the
new data. `embedding` and `assignments` describe only `X_new`; `n_input`
counts all training rows across updates. With a retention mode other
than `"none"`, `retention_result` holds the diagnostics of the retention
step (losses before and after, optimiser evaluations and convergence
code, temperature, number of protected or affected coding vectors) and
`parameters$retention` the mode.

## Details

`lineage` schema 1.0.0 records a revision, a deterministic SHA-256 model
identifier and its parent identifier. Identifiers bind the ordered
projection codebook, coordinates, feature contract and revision
ancestry, not the full training history or authenticity of a manually
modified object. Each update requires reprojection of all earlier
observations with the new model before combining coordinates. Earlier
input rows are not retained or automatically reprojected. Initial
revisions start at 1. Updates to legacy models start a new revision
history at 1 with `parent_history` set to `legacy_unversioned` and a
parent projection fingerprint. Save the model together with any exported
projection to retain its version. Coincident embedding positions reflect
prototype assignment; they do not establish cell contact or physical
spatial distance.

An update continues the core SONG training from the stored coordinates
and does not repeat the UMAP dispersion step of
[`song()`](https://cttir.github.io/songR/reference/song.md); the
returned coordinates are those of the continued training.

With `update_strategy = "umap_dispersion"`, neighbour searches use a
snapshot of the coding vectors for each chunk (100 rows in the first
epoch, 1000 thereafter). The growth threshold uses the squared median
distance to the mean of the new data. Growth can start while there are
at most `floor(1.5 * m)` vectors and completes the whole round. This
allows up to `2 * floor(1.5 * m)` vectors. Graph memory grows
quadratically with this count. As with online updates, the limit in
[`song()`](https://cttir.github.io/songR/reference/song.md) applies only
to the initial fit. Both strategies use raw features, append new vectors
without recycling slots, and support all four retention modes.

## Layout retention

Training on new data moves existing coding vectors and their
coordinates, so earlier observations can change place after an update.
The optional retention modes follow the opt-in retention of the upstream
branch `UMAP_dispersion` (commits 26b20b7 and 76c768d) and act after the
update:

- `"prototypes"`:

  The coding vectors and coordinates of the model before the update are
  refined towards their previous values, in the input space and in the
  embedding, by minimising
  `kl_weight * KL + position_weight * position KL` with L-BFGS-B. KL is
  the mean Kullback-Leibler divergence between the old and new
  neighbourhood distributions (softmax of negative squared distances at
  a fixed temperature, the median positive squared distance of the old
  layout); position KL is the KL between isotropic Gaussians at the old
  and new positions, a scaled squared displacement. No old input rows
  are needed. songR never reuses coding-vector slots, so the old coding
  vectors keep their indices.

- `"samples"`:

  Uses the anchor rows stored by `song(retention_anchors = )`: each
  anchor is mapped to its nearest coding vector after the update, and
  only the coordinates of those coding vectors are moved so that the
  anchors' layout stays close to their layout after the first fit.
  Coding vectors are not changed. The anchors are kept unchanged through
  later updates.

- `"restore"`:

  Sets the coding vectors and coordinates of the model before the update
  back to their previous values exactly; new coding vectors keep their
  trained values. Upstream reports that this exact restoration retains
  old structure as well as the position KL at lower cost, so it serves
  as the control condition.

After a retention step, `assignments` and `embedding` of `X_new` are
recomputed with the retained codebook, so they agree with
[`predict()`](https://rdrr.io/r/stats/predict.html). Retention trades
some fit to the new data for stability of the old layout; it does not
make earlier projections reusable without reprojection. The dense KL is
quadratic in the number of old coding vectors (or anchors).

## References

Senanayake, D. A., Wang, W., Naik, S. H., & Halgamuge, S. (2021).
Self-Organizing Nebulous Growths for Robust and Incremental Data
Visualization. *IEEE Transactions on Neural Networks and Learning
Systems*, 32(10), 4588–4602.
[doi:10.1109/TNNLS.2020.3023941](https://doi.org/10.1109/TNNLS.2020.3023941)

Upstream Python implementation (BSD-3-Clause): SONG, branch
`UMAP_dispersion` at commit 76c768d (files `song/retention.py` and
`song/song.py`), <https://github.com/damithsenanayake/SONG>.

SONG as an initialization for UMAP: a preliminary MNIST study. Preprint
draft, unpublished and not peer reviewed (revised 24 October 2026;
author list not yet confirmed), file `preprint/SONG_initialized_UMAP.md`
of the upstream branch `UMAP_dispersion` at commit 76c768d, sections 4.2
to 4.4.

## See also

[`song`](https://cttir.github.io/songR/reference/song.md),
[`predict.song_model`](https://cttir.github.io/songR/reference/predict.song_model.md)

## Examples

``` r
model <- song(as.matrix(iris[1:100, 1:4]), epochs = 5L, seed = 42)
#> Epoch 1/5 | CVs: 3 | QE: 1.2359 | so_lr: 1.0000 | lr: 1.0000
#> Epoch 2/5 | CVs: 5 | QE: 0.6649 | so_lr: 0.8187 | lr: 0.8000
#> Epoch 3/5 | CVs: 9 | QE: 0.4649 | so_lr: 0.4493 | lr: 0.6000
#> Epoch 4/5 | CVs: 16 | QE: 0.3477 | so_lr: 0.1653 | lr: 0.4000
#> Epoch 5/5 | CVs: 21 | QE: 0.3056 | so_lr: 0.0408 | lr: 0.2000
#> Running UMAP dispersion step...
model <- update(model, as.matrix(iris[101:150, 1:4]), epochs = 5L)
#> Update Epoch 1/5 | CVs: 21 | QE: 0.5903 | so_lr: 1.0000
#> Update Epoch 2/5 | CVs: 32 | QE: 0.4040 | so_lr: 0.8187
#> Update Epoch 3/5 | CVs: 32 | QE: 0.3603 | so_lr: 0.4493
#> Update Epoch 4/5 | CVs: 32 | QE: 0.3495 | so_lr: 0.1653
#> Update Epoch 5/5 | CVs: 32 | QE: 0.3294 | so_lr: 0.0408

# Keep the old part of the layout in place
old <- song(as.matrix(iris[1:100, 1:4]), epochs = 5L, seed = 1,
            dispersion = FALSE, verbose = FALSE)
new <- update(old, as.matrix(iris[101:150, 1:4]), epochs = 5L,
              verbose = FALSE, retention = "prototypes")
new$retention_result$output$loss_after
#> [1] 1.261822e-06
```
