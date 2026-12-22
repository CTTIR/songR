# Getting Started with songR

![songR logo](figures/logo.svg)![songR logo](figures/logo-dark.svg)

The Zenodo DOI `10.5281/zenodo.21889964` is reserved for `songR` and
will resolve after publication.

[![R-CMD-check](https://github.com/CTTIR/songR/actions/workflows/R-CMD-check.yaml/badge.svg)](https://github.com/CTTIR/songR/actions/workflows/R-CMD-check.yaml)
[![pkgdown](https://github.com/CTTIR/songR/actions/workflows/pkgdown.yaml/badge.svg)](https://cttir.github.io/songR/)
[![Codecov test
coverage](https://codecov.io/gh/CTTIR/songR/branch/main/graph/badge.svg)](https://app.codecov.io/gh/CTTIR/songR?branch=main)
[![License:
MIT](https://img.shields.io/badge/license-MIT-yellow.svg)](https://opensource.org/licenses/MIT)
[![Lifecycle:
experimental](https://img.shields.io/badge/lifecycle-experimental-orange.svg)](https://lifecycle.r-lib.org/articles/stages.html#experimental)

## What is SONG?

**SONG** (Self-Organizing Nebulous Growths) is a parametric,
incremental, noise-tolerant dimensionality reduction technique for data
visualisation. Unlike t-SNE and UMAP, SONG retains a parametric model
that can be updated with new data without reinitialising the entire
embedding. These properties make SONG particularly suitable for
streaming data, incremental analysis and noisy datasets.

The algorithm was developed by [Senanayake et
al. (2021)](https://doi.org/10.1109/TNNLS.2020.3023941) and published in
IEEE Transactions on Neural Networks and Learning Systems. `songR` is a
SONG-inspired tool that implements this algorithm natively in R and C++
(via RcppArmadillo), staying as close to the reference implementation as
is feasible. Its deterministic components match the reference to within
1e-5 and its clustering quality is statistically identical; the default
UMAP-dispersed visualisation is close in global structure but not
identical in absolute layout. See the `Reproducing Paper Figures`
article for the full, evidence-backed fidelity comparison.

## Installation

``` r

# Development version from GitHub:
# install.packages("pak")
pak::pak("CTTIR/songR")

# Or the current build from the CTTIR R-universe:
install.packages("songR",
                 repos = c("https://cttir.r-universe.dev", getOption("repos")))
```

## Quick Start on Iris

The simplest way to use songR is the
[`song()`](https://cttir.github.io/songR/reference/song.md) function,
which fits a SONG model and returns an embedding:

``` r

library(songR)

model <- song(as.matrix(iris[, 1:4]),
              epochs = 10L,
              seed = 42,
              verbose = FALSE)

print(model)
#> <song_model> SONG model
#>   Input: 150 points in 4 dimensions
#>   Coding vectors: 28 
#>   Edges: 49 
#>   Output dimensionality: 2 
#>   Epochs: 10 (max epochs)
```

The model contains the 2D embedding for all input points. The result can
be visualised as follows:

``` r

plot(model, color_by = iris$Species)
```

![Scatter plot of the two-dimensional SONG embedding of the iris data,
with the three species forming separate groups and a legend naming
them.](songR_quickstart_files/figure-html/iris-plot-1.png)

Each colour represents a different iris species. SONG discovers the
natural cluster structure in the 4-dimensional data and maps it to 2D.

## Bundled Dataset

songR ships with `songR_blobs`, a synthetic 8-cluster dataset in 20
dimensions designed for quick testing:

``` r

data(songR_blobs)
cat("Data:", nrow(songR_blobs$data), "x", ncol(songR_blobs$data), "\n")
#> Data: 1600 x 20
cat("Clusters:", length(unique(songR_blobs$labels)), "\n")
#> Clusters: 8

model_blobs <- song(songR_blobs$data,
                    epochs = 15L,
                    seed = 42,
                    verbose = FALSE)

plot(model_blobs, color_by = songR_blobs$labels)
```

![Scatter plot of the SONG embedding of the bundled blobs data: eight
compact, well separated clusters, one color per
cluster.](songR_quickstart_files/figure-html/blobs-1.png)

## Incremental Visualisation

The key advantage of SONG is incremental updating. After initial
training on one batch, subsequent data can be added without repeating
the complete calculation. Training continues from the existing model, so
the layout stays close to the previous one, although prototypes and
their coordinates may move. Use
[`predict()`](https://rdrr.io/r/stats/predict.html) with the unchanged
model when coordinates must stay frozen.

``` r

# Split iris into two halves
X1 <- as.matrix(iris[1:75, 1:4])
X2 <- as.matrix(iris[76:150, 1:4])
labels1 <- iris$Species[1:75]
labels2 <- iris$Species[76:150]

# Fit on first half
model_v1 <- song(X1, epochs = 10L, seed = 42, verbose = FALSE)
emb_v1 <- model_v1$embedding
cat("After batch 1:", nrow(model_v1$C), "coding vectors\n")
#> After batch 1: 17 coding vectors

# Update with second half (NO reinit!)
model_v2 <- update(model_v1, X2, epochs = 10L, verbose = FALSE)
cat("After batch 2:", nrow(model_v2$C), "coding vectors\n")
#> After batch 2: 26 coding vectors

# Get embeddings for ALL points after update
emb_v2_all <- predict(model_v2, newdata = rbind(X1, X2))
```

Let’s see the before/after:

``` r

par(mfrow = c(1, 2), mar = c(2, 2, 3, 1))

# Species colors from the color-blind-safe Okabe-Ito palette
# Before: only first 75 points
cols1 <- c(setosa = "#E69F00", versicolor = "#56B4E9",
           virginica = "#009E73")[as.character(labels1)]
plot(emb_v1, pch = 16, col = cols1, cex = 0.8,
     main = "Step 1: First 75 points",
     xlab = "", ylab = "", bty = "n")
legend("topleft", legend = levels(labels1)[1:2],
       col = c("#E69F00", "#56B4E9"), pch = 16, bty = "n")

# After: all 150 points
cols_all <- c(setosa = "#E69F00", versicolor = "#56B4E9",
              virginica = "#009E73")[as.character(iris$Species)]
plot(emb_v2_all, pch = 16, col = cols_all, cex = 0.8,
     main = "Step 2: All 150 points",
     xlab = "", ylab = "", bty = "n")
legend("bottomleft", legend = levels(iris$Species),
       col = c("#E69F00", "#56B4E9", "#009E73"), pch = 16, bty = "n")
```

![Two scatter plots side by side: the SONG embedding of the first 75
iris flowers, and the embedding of all 150 flowers after the incremental
update, colored by
species.](songR_quickstart_files/figure-html/incremental-plot-1.png)

The first 75 points retain their approximate positions while the new
data is smoothly integrated. This stability is measured by the **CDY**
(Consecutive Displacement of Y) metric.

## Projecting New Points

Once trained, a SONG model can project unseen data into the embedding
space without retraining:

``` r

# Train on 80% of iris
set.seed(42)
train_idx <- sample(150, 120)
test_idx <- setdiff(1:150, train_idx)

model_train <- song(as.matrix(iris[train_idx, 1:4]),
                    epochs = 10L, seed = 42, verbose = FALSE)

# Project the held-out 20%
new_coords <- predict(model_train, newdata = as.matrix(iris[test_idx, 1:4]))

cat("Projected", nrow(new_coords), "new points into",
    ncol(new_coords), "dimensions\n")
#> Projected 30 new points into 2 dimensions
```

``` r

# Plot training points (circles) and projected points (triangles)
emb_train <- model_train$embedding

cols_train <- c(setosa = "#E69F00", versicolor = "#56B4E9",
                virginica = "#009E73")[as.character(iris$Species[train_idx])]
cols_test <- c(setosa = "#E69F00", versicolor = "#56B4E9",
               virginica = "#009E73")[as.character(iris$Species[test_idx])]

plot(rbind(emb_train, new_coords),
     pch = c(rep(16, nrow(emb_train)), rep(17, nrow(new_coords))),
     col = c(cols_train, cols_test),
     cex = c(rep(0.7, nrow(emb_train)), rep(1.2, nrow(new_coords))),
     main = "Training (circles) + Projected (triangles)",
     xlab = "SONG 1", ylab = "SONG 2", bty = "n")
legend("topleft", legend = levels(iris$Species),
       col = c("#E69F00", "#56B4E9", "#009E73"), pch = 16, bty = "n")
```

![Scatter plot of the SONG embedding of 120 training flowers as circles
and 30 projected held-out flowers as larger triangles, colored by
species, with the projected points on top of training
groups.](songR_quickstart_files/figure-html/predict-plot-1.png)

## Model Inspection

``` r

summary(model_blobs)
#> SONG model summary
#> ==================
#>   Input: 1600 points in 20 dimensions
#>   Coding vectors: 136 
#>   Compression ratio: 11.8:1 
#>   Edges: 536 
#>   Mean edge strength: 0.6720 
#>   Output dimensionality: 2 
#>   Epochs: 15 (max epochs) 
#> 
#> Parameters:
#>   k = 3 | epsilon = 0.9 | spread_factor = 0.5 
#>   a = 1.577 | b = 0.895 | alpha = 1 
#>   Dispersion: preset 'songR' (n_epochs = 200, learning_rate = 1, min_dist = 0.1, n_neighbors = 15)
```

## Key Parameters

| Parameter       | Default | Effect                                         |
|-----------------|---------|------------------------------------------------|
| `epochs`        | 50      | More epochs = better convergence, slower       |
| `epsilon`       | 0.9     | Edge decay: lower = sparser graph              |
| `spread_factor` | 0.5     | Growth threshold: higher = more coding vectors |
| `k`             | 3       | Neighbourhood size for graph construction      |
| `dispersion`    | TRUE    | UMAP refinement step for visual quality        |
| `alpha`         | 1.0     | Initial learning rate                          |

## When to Use SONG vs t-SNE vs UMAP

| Feature | SONG | t-SNE | UMAP |
|----|----|----|----|
| Incremental updates | Yes | No | No |
| Parametric model | Yes | No | No |
| Noise tolerance | High | Low | Medium |
| Global structure | Good | Poor | Good |
| Speed (large data) | Medium | Slow | Fast |
| Best for | Streaming, incremental | Static, local detail | Static, fast overview |

## Citation

If you use songR in your research, please cite:

``` r

citation("songR")
```

> Senanayake, D. A., Wang, W., Naik, S. H., & Halgamuge, S. (2021).
> Self-Organizing Nebulous Growths for Robust and Incremental Data
> Visualization. *IEEE Transactions on Neural Networks and Learning
> Systems*, 32(10), 4588-4602.
> [doi:10.1109/TNNLS.2020.3023941](https://doi.org/10.1109/TNNLS.2020.3023941)

## Session Info

``` r

sessionInfo()
#> R version 4.6.2 (2026-10-29)
#> Platform: x86_64-pc-linux-gnu
#> Running under: Ubuntu 26.04.1 LTS
#> 
#> Matrix products: default
#> BLAS:   /usr/lib/x86_64-linux-gnu/openblas-pthread/libblas.so.3 
#> LAPACK: /usr/lib/x86_64-linux-gnu/openblas-pthread/libopenblasp-r0.3.32.so;  LAPACK version 3.12.0
#> 
#> locale:
#>  [1] LC_CTYPE=C.UTF-8       LC_NUMERIC=C           LC_TIME=C.UTF-8       
#>  [4] LC_COLLATE=C.UTF-8     LC_MONETARY=C.UTF-8    LC_MESSAGES=C.UTF-8   
#>  [7] LC_PAPER=C.UTF-8       LC_NAME=C              LC_ADDRESS=C          
#> [10] LC_TELEPHONE=C         LC_MEASUREMENT=C.UTF-8 LC_IDENTIFICATION=C   
#> 
#> time zone: UTC
#> tzcode source: system (glibc)
#> 
#> attached base packages:
#> [1] stats     graphics  grDevices utils     datasets  methods   base     
#> 
#> other attached packages:
#> [1] songR_1.0.0
#> 
#> loaded via a namespace (and not attached):
#>  [1] vctrs_0.7.4        cli_3.6.6          knitr_1.52         rlang_1.3.0       
#>  [5] xfun_0.64          otel_0.3.0         S7_1.0.1           textshaping_1.1.0 
#>  [9] jsonlite_2.0.0     glue_1.8.1         htmltools_0.5.9    ragg_1.6.0        
#> [13] sass_0.5.0         uwot_0.2.5         scales_1.4.0       rmarkdown_2.32    
#> [17] grid_4.6.2         evaluate_1.0.5     jquerylib_0.1.4    fastmap_1.2.0     
#> [21] yaml_2.3.12        lifecycle_1.0.5    FNN_1.1.4.1        compiler_4.6.2    
#> [25] RColorBrewer_1.1-3 fs_2.1.0           Rcpp_1.1.2         lattice_0.23-1    
#> [29] farver_2.1.2       systemfonts_1.3.6  digest_0.6.39      R6_2.6.1          
#> [33] Matrix_1.7-6       bslib_0.12.0       gtable_0.3.6       tools_4.6.2       
#> [37] pkgdown_2.2.1      ggplot2_4.0.5      cachem_1.1.0       desc_1.4.3
```
