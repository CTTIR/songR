# songR <picture class="cttir-readme-logo"><source class="cttir-logo-dark-source" media="(prefers-color-scheme: dark)" srcset="man/figures/logo-with-name-dark.png" /><img src="man/figures/logo-with-name.png" align="right" alt="songR logo" width="120" height="139" /></picture>


<!-- badges: start -->
[![R-CMD-check](https://github.com/CTTIR/songR/actions/workflows/R-CMD-check.yaml/badge.svg)](https://github.com/CTTIR/songR/actions/workflows/R-CMD-check.yaml)
[![pkgdown](https://github.com/CTTIR/songR/actions/workflows/pkgdown.yaml/badge.svg)](https://cttir.github.io/songR/)
[![Codecov test coverage](https://codecov.io/gh/CTTIR/songR/branch/main/graph/badge.svg)](https://app.codecov.io/gh/CTTIR/songR?branch=main)
[![License: MIT](https://img.shields.io/badge/license-MIT-yellow.svg)](https://opensource.org/licenses/MIT)
[![Lifecycle: experimental](https://img.shields.io/badge/lifecycle-experimental-orange.svg)](https://lifecycle.r-lib.org/articles/stages.html#experimental)
<!-- badges: end -->

Zenodo DOI reserved for the release: `10.5281/zenodo.21889964` (not yet published).

## Overview

**songR** is a SONG-inspired dimensionality-reduction tool for R. It
implements the
[Self-Organizing Nebulous Growths (SONG)](https://doi.org/10.1109/TNNLS.2020.3023941)
algorithm of Senanayake et al. (2021) natively in R and C++ (no Python or
`reticulate`), staying as close to the reference implementation as is feasible.

SONG's key advantages over t-SNE and UMAP:

| Feature | SONG | t-SNE | UMAP |
|---------|------|-------|------|
| **Incremental updates** | Yes | No | No |
| **Parametric model** | Yes (codebook) | No | Optional |
| **Noise robustness** | High | Low | Medium |
| **Global structure** | Good | Poor | Good |

New data can be incorporated by continuing training from an existing model,
making SONG useful for growing datasets and experiments where data arrives in
batches. Updating can move the prototypes and their coordinates. Use `predict()`
with the unchanged model when coordinates must remain in a frozen projection.

## Fidelity to the reference implementation

songR is validated against the original Python SONG with a tiered set of
golden-fixture parity tests. The honest, layer-by-layer picture:

- **Deterministic components** (distances, nearest-coding-vector assignment,
  the rational-quadratic kernel `(a, b)`, growth thresholds) reproduce the
  reference to **≤ 1e-5** (the float32-vs-double floor).
- **The core SONG embedding** (`dispersion = FALSE`) is **statistically
  identical** to the reference — e.g. AMI 0.949 = 0.949.
- **The default visualisation** (`dispersion = TRUE`) uses a **stronger UMAP
  refinement** than the reference's gentle one. songR's raw embedding is more
  collapsed on hard, multi-class data, so the stronger refinement is needed to
  use the full plane — and it **matches or beats the reference's AMI on every
  benchmarked dataset** (MNIST, Fashion-MNIST, COIL-20, Samusik, Wong), while
  staying competitive with t-SNE and UMAP.

Parity covers two upstream states: the `master` branch (1ef8da5) and the
`UMAP_dispersion` branch (76c768d), whose layout retention songR adopts as an
opt-in feature. Bit-identical embeddings are neither targeted nor achievable (the reference is
`float32` + numba `fastmath` + two PRNG streams). See the
[reference-parity summary](https://github.com/CTTIR/songR/blob/main/tests/testthat/fixtures/reference/PARITY.md) and the
parity tests (`tests/testthat/test-reference-parity.R`) for the evidence.

## Installation

```r
# Install the development version from GitHub
# install.packages("pak")
pak::pak("CTTIR/songR")

# Or install the current build from the CTTIR R-universe
install.packages("songR",
                 repos = c("https://cttir.r-universe.dev", getOption("repos")))
```

## Quick start

```r
library(songR)

X <- as.matrix(iris[, 1:4])

# Fit a SONG model on the first 100 flowers
model <- song(X[1:100, ], seed = 42)
plot(model, color_by = iris$Species[1:100])

# Continue training with the remaining 50 flowers (a new model revision)
model <- update(model, X[101:150, ], seed = 42)

# Project all points with the updated model
coords <- predict(model, newdata = X)
```

## Key Features

### Incremental Visualisation

Train on an initial batch, then continue training with new data without
initialising from scratch. An update creates a new model revision; reproject
earlier observations with that revision before combining their coordinates:

```r
# Train on first batch
model <- song(batch1, epochs = 20L, seed = 42)

# Add second batch -- prototype positions may change
model <- update(model, batch2, epochs = 20L)

# Get embedding for ALL points
emb <- predict(model, newdata = rbind(batch1, batch2))
```

After an update, `model$embedding` and `model$assignments` describe the new batch
only; `model$n_input` is the cumulative number of training observations. Plot
colours for batch observations must follow the current batch, or supply one
colour per prototype for a codebook plot. Save the model and its lineage with
each exported projection.

To keep the earlier part of the layout in place, `update()` offers opt-in
layout retention, adapted from the upstream SONG branch `UMAP_dispersion`:

```r
model <- update(model, batch3, epochs = 20L, retention = "prototypes")
model$retention_result   # losses, optimiser diagnostics
```

`"prototypes"` refines the previous coding vectors towards their old
positions, `"samples"` uses anchor rows stored with
`song(retention_anchors = 256L)`, and `"restore"` resets them exactly. The
default, `retention = "none"`, leaves updates unchanged.

### Parametric Projection

Once trained, a SONG model can project unseen data without retraining:

```r
new_coords <- predict(model, newdata = held_out_data)
```

### Bundled Dataset

songR ships with `songR_blobs`, a synthetic 8-cluster dataset in 20
dimensions for quick benchmarking:

```r
data(songR_blobs)
model <- song(songR_blobs$data, epochs = 15L, seed = 42)
plot(model, color_by = songR_blobs$labels)
```

### Interactive Comparison App

Launch a Shiny app comparing SONG, t-SNE, and UMAP side-by-side with
dark mode support:

```r
run_songR_app()
```

The app runs on the built-in example data or an uploaded CSV file, exposes
the main SONG, t-SNE and UMAP hyperparameters, and shows the fitted codebook
graph and model summary. Incremental updates, projection and export are done
in code with `update()`, `predict()` and `saveRDS()`.

## When to Use SONG

- **Incremental/streaming data**: Data arrives in batches and you need a
  stable, growing visualisation.
- **Heterogeneous increments**: New data may contain classes or structures
  not present in the original data.
- **Noisy or mixed clusters**: SONG is more tolerant to noise and cluster
  overlap than t-SNE.
- **Parametric mapping**: SONG retains a codebook model that can project
  new points without retraining.
- **Large-scale cytometry/single-cell**: SONG handles 1M+ cells
  incrementally with stable embeddings (see tutorials).

## Vignettes and Tutorials

### Package Vignettes

- **Introduction to songR** -- Full overview of the API with iris and
  songR_blobs examples
- **Getting Started with songR** -- Quick-start guide covering fitting,
  updating, predicting, and tuning

### pkgdown Articles

- **[Reproducing Paper Figures](https://github.com/CTTIR/songR/blob/main/vignettes/articles/reproducing_paper_figures.Rmd)** --
  Reproduces key experiments from Senanayake et al. (2021) using songR
  (heterogeneous/homogeneous increments, CDY stability, noise tolerance,
  topology preservation, AMI scores)
- **[Interactive Shiny App](https://github.com/CTTIR/songR/blob/main/vignettes/articles/songR_shiny_app.Rmd)** --
  Guide to the built-in comparison app with dark mode

### Full-Scale Tutorial Scripts

The `tutorials/` directory contains scripts for full-scale reproduction
of all paper figures and tables on real datasets (MNIST, Fashion-MNIST,
Wong CyTOF 1.27M cells, COIL-20, Samusik):

| Script | Paper Figure | Dataset |
|--------|-------------|---------|
| `02_fig3_fashion_mnist_heterogeneous.R` | Fig. 3 | Fashion-MNIST (70k) |
| `03_fig4_mnist_heterogeneous.R` | Fig. 4 | MNIST (70k) |
| `04_fig5_wong_homogeneous.R` | Fig. 5 | Wong CyTOF (1.27M) |
| `05_fig6_cdy_lines.R` | Fig. 6 | Multiple |
| `06_fig7_table_IV_noise_tolerance.R` | Fig. 7 / Table IV | Gaussian blobs |
| `07_fig8_coil20_topology.R` | Fig. 8 | COIL-20 (1440) |
| `08_table_II_heterogeneous_ami.R` | Table II | Multiple |
| `09_table_III_homogeneous_ami.R` | Table III | Multiple |
| `11_extra_static_benchmark.R` | -- | All datasets |
| `12_extra_hyperparam_sensitivity.R` | -- | songR_blobs |
| `13_extra_runtime_benchmark.R` | -- | Scaling test |

Run all tutorials:
```r
source("tutorials/00_install_dependencies.R")
source("tutorials/01_prepare_data.R")
# Then source any tutorial script
```

## Key Parameters

| Parameter | Default | Effect |
|-----------|---------|--------|
| `epochs` | 50 | More = better convergence, slower |
| `epsilon` | 0.9 | Edge decay rate (0--1); lower = sparser graph |
| `spread_factor` | 0.5 | Growth threshold; higher = more coding vectors |
| `k` | 3 | Neighbourhood size for graph construction |
| `dispersion` | TRUE | UMAP refinement step for visual quality |
| `dispersion_control` | NULL | Refinement settings or a preset (`"reference"`, `"umap_dispersion"`) |
| `alpha` | 1.0 | Initial learning rate |

## Acknowledgements

This package is an independent R/C++ re-implementation of the SONG
algorithm using [RcppArmadillo](https://cran.r-project.org/package=RcppArmadillo).
The original algorithm was developed by Damith Senanayake, Wei Wang,
Shalin Naik, and Saman Halgamuge at the University of Melbourne.
The original Python implementation is available at
[github.com/damithsenanayake/SONG](https://github.com/damithsenanayake/SONG).

## Citation

If you use `songR` in published research, please cite both this
R package and the underlying SONG algorithm:

**R package:**

> R. Heller (2026). songR: Self-Organizing Nebulous
> Growths for Dimensionality Reduction. R package version 1.0.0.
> https://github.com/CTTIR/songR

**Underlying algorithm:**

> Senanayake, D. A., Wang, W., Naik, S. H., & Halgamuge, S. (2021).
> Self-Organizing Nebulous Growths for Robust and Incremental Data
> Visualization. *IEEE Transactions on Neural Networks and Learning
> Systems*, 32(10), 4588-4602.
> [doi:10.1109/TNNLS.2020.3023941](https://doi.org/10.1109/TNNLS.2020.3023941)

```r
citation("songR")
```

## Licence

MIT (c) Raban Heller

The SONG algorithm implemented here is derived from the reference
implementation of Senanayake et al., which is licensed under the
BSD 3-Clause License (© 2020 Damith A. Senanayake). The upstream copyright
notice and licence are reproduced verbatim in
[`inst/COPYRIGHTS`](https://github.com/CTTIR/songR/blob/main/inst/COPYRIGHTS).

## Use of LLM tools

Where applicable, LLM tools were used for narrowly defined, non-authorial tasks:
copyediting, prose refinement, Markdown/LaTeX formatting, boilerplate scaffolding
(such as CI configurations and build scripts), and code refactoring. Tools included
[Chat AI](https://kisski.gwdg.de/leistungen/2-02-llm-service/), the KISSKI
(GWDG) service, and self-hosted **Mistral Small (24B, Apache-2.0)** served through
a local **vLLM architecture** on an Ubuntu Linux workstation with Intel
processors and NVIDIA GPUs. Self-hosted use also includes models that were
further trained (fine-tuned) or weight-edited in-house for specific tasks.
All self-hosted models ran locally, with no data sent to third parties.

All scientific claims, methodological choices, analyses, interpretations and
conclusions remain the authors' own. Where applicable, LLM-generated material
must be reviewed and revised before inclusion, and references must be verified
against their DOI, arXiv ID or ISBN.

Local software setup: vLLM with Python/PyTorch, plus R and RStudio.

## Branding

Editable R artwork and regeneration instructions are in [tools/branding](https://github.com/CTTIR/songR/blob/main/tools/branding/README.md).
