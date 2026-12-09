# Reference environment for golden fixtures

The fixtures in this directory are generated from the vendored reference
implementation at `.archive/SONG-master/SONG-master/song/` (`song.py`,
`util.py`) — Senanayake et al., BSD-3-Clause.

## Single pinned environment

All fixtures are generated from **one** conda env, `songref`, pinned in
[`data-raw/reproduction/environment.yml`](../../../../data-raw/reproduction/environment.yml).

```bash
conda env create -f data-raw/reproduction/environment.yml      # or: conda env update
"<miniforge>/envs/songref/python.exe" tests/testthat/fixtures/reference/smoke_test.py    # must print SMOKE_OK
"<miniforge>/envs/songref/python.exe" tests/testthat/fixtures/reference/gen_fixtures.py  # regenerates every fixture
```

Key versions: python 3.11, numpy 2.4.6, scipy 1.17.1, scikit-learn 1.9.0,
numba 0.65.1, llvmlite 0.47.0, umap-learn 0.5.12, pynndescent 0.5.13, all on
**OpenBLAS** (`libopenblas 0.3.33`, `libblas/liblapack 3.11.0 *_openblas`).

## BLAS root cause and fix

The first build of `songref` aborted (`exit 127`, no traceback) on every
LAPACK call — `scipy.optimize.curve_fit`, `sklearn` PCA/KMeans, and
`umap-learn`. Root cause: a **mixed BLAS** env — `numpy`/`scikit-learn`/`numba`
were conda-forge builds linked against **MKL** (`libblas 3.11.0 *_mkl`,
`mkl 2026.0.0`), while `scipy` was a **pip** wheel bundling its own **OpenBLAS**.
Two BLAS runtimes (MKL + OpenBLAS) loaded into one process abort on the first
LAPACK entry.

Fix: recreate the env from conda-forge only with the BLAS variant pinned to
OpenBLAS (`libblas=*=*openblas`), so numpy/scipy/scikit-learn all resolve to a
single OpenBLAS. The `smoke_test.py` gate (curve_fit + PCA + KMeans + UMAP)
must pass before generating fixtures.

## Determinism

- `random_seed=1` for SONG; `np.random.seed(0)` for the Tier-A sample matrices.
- `NUMBA_NUM_THREADS=1`, `THREADING_LAYER='workqueue'`, `OMP/MKL_NUM_THREADS=1`,
  `KMP_DUPLICATE_LIB_OK=TRUE` to keep the numba paths deterministic and suppress
  any residual duplicate-OpenMP aborts on Windows.

## What each fixture is

- `tierA_*` — `find_spread_tightness` (scipy), the `thresh_g/prototypes/...`
  scalars, and the numba `sq_eucl_opt` / `get_closest` kernels.
- `tierB_blobs_*` — raw-space SONG (`reduction=None`, no UMAP) on an 800×20
  blobs set; the apples-to-apples match for songR `dispersion=FALSE`. Nearest-CV
  mapping is done directly via `get_closest_for_inputs` to avoid
  `SONG.transform()`'s dense-input `.toarray()` bug.
- `tierB_{mnist,fmnist}_*` — UMAP-dispersed reference embeddings
  (`dispersion_method='UMAP'`, `um_epochs=11, um_lr=0.01, um_min_dist=0.001`) on
  1500-row PCA→20 subsamples (exported from R). AMI is computed in R (`aricode`)
  for both reference and songR so the metric is identical on both sides.

## Second reference state: `UMAP_dispersion` 76c768d

The fixtures in [`umap_dispersion_76c768d/`](umap_dispersion_76c768d/) cover
the opt-in layout retention of the upstream branch `UMAP_dispersion` at commit
`76c768d2d1cd08b9f9d4407c6c19af1f9a1bd81c` (BSD-3-Clause; the exact-difference
temperature of commit `26b20b7` is read from the same clone with `git show`).
The fixtures above (`master` 1ef8da5 semantics) are unchanged.

```bash
git clone <SONG repository URL from inst/COPYRIGHTS> .archive/SONG-upstream
git -C .archive/SONG-upstream worktree add ../SONG-umap-76c768d 76c768d
NUMBA_NUM_THREADS=1 OMP_NUM_THREADS=1 OPENBLAS_NUM_THREADS=1 \
  <python> tests/testthat/fixtures/reference/umap_dispersion_76c768d/gen_fixtures_76c768d.py \
    .archive/SONG-umap-76c768d .archive/SONG-upstream
```

Environment: a Python 3.11.18 virtual environment from PyPI wheels (macOS
arm64, Accelerate/OpenBLAS as bundled by the wheels) with numpy 2.4.6, scipy
1.17.1, scikit-learn 1.9.0, numba 0.65.1, llvmlite 0.47.0, umap-learn 0.5.12,
pynndescent 0.5.13 and pytest 9.1.1 (the versions of the `songref`
environment above). The upstream test suite passes at 76c768d in this
environment (13 passed, 1 expected failure).

- `tierA_inputs.csv`, `tierA_values.csv`, `tierA_gradients.csv`: fixed
  synthetic reference and current layouts (2-D, 3-D and a case with exactly
  repeated rows) and, for four weight combinations, the loss, neighbourhood
  KL, position KL and gradient of `song/retention.py`
  `position_kl_loss_and_grad()`, with both temperatures (76c768d Gram form and
  26b20b7 exact differences).
- `tierA_metric_inputs.csv`, `tierA_metric_values.csv`: the retention metrics
  (5-NN probe, Procrustes-aligned centroid drift, overlap@15, neighbourhood KL)
  on fixed synthetic coordinates, so the R metric code is checked against the
  Python one.
- `tierB_incremental_split.csv`, `tierB_incremental_metrics.csv`: the
  pre-registered incremental scenario on the shared blobs (classes 0-3, then
  4-7; 30 training steps each; no dispersion; 128 anchors), retention modes
  none / prototypes / restore / samples, seeds 1 to 5; only summary metrics
  are stored.
