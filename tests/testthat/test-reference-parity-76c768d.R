# Parity with the upstream SONG branch UMAP_dispersion at 76c768d (layout
# retention). Fixtures and their generator: fixtures/reference/umap_dispersion_76c768d/;
# environment and bands: fixtures/reference/REFERENCE_ENV.md and PARITY.md.

fx76 <- function(name) file.path("fixtures", "reference", "umap_dispersion_76c768d", name)
have_fx76 <- function(name) file.exists(fx76(name))

tierA_case <- function(inputs, name, role) {
  rows <- inputs[inputs$case == name & inputs$role == role, ]
  M <- matrix(0, max(rows$row), max(rows$col))
  M[cbind(rows$row, rows$col)] <- rows$value
  M
}

test_that("Tier A (76c768d): temperature, KL, position KL and gradient", {
  skip_if_not(have_fx76("tierA_values.csv"), "76c768d fixtures not generated")
  inputs <- utils::read.csv(fx76("tierA_inputs.csv"))
  values <- utils::read.csv(fx76("tierA_values.csv"))
  grads <- utils::read.csv(fx76("tierA_gradients.csv"))
  for (name in unique(values$case)) {
    ref <- tierA_case(inputs, name, "reference")
    cur <- tierA_case(inputs, name, "current")
    t <- songR:::.song_neighbour_temperature(ref)
    v <- values[values$case == name, ]
    # songR's temperature is exact at ties; 76c768d's Gram distances leave
    # rounding residuals there (PARITY.md, deviation R1).
    expect_equal(t, v$temperature_exact[1], tolerance = 1e-8)
    if (name != "ties") expect_equal(t, v$temperature_76c768d[1], tolerance = 1e-8)
    for (i in seq_len(nrow(v))) {
      out <- songR:::.song_retention_objective(ref, v$temperature_exact[i], v$kl_weight[i],
                                               v$position_weight[i])(cur)
      expect_equal(out$loss, v$loss[i], tolerance = 1e-8)
      expect_equal(out$kl, v$kl[i], tolerance = 1e-8)
      expect_equal(out$position_kl, v$position_kl[i], tolerance = 1e-8)
      g <- grads[grads$case == name & grads$combo == v$combo[i], ]
      G <- matrix(0, nrow(cur), ncol(cur))
      G[cbind(g$row, g$col)] <- g$value
      expect_equal(out$gradient, G, tolerance = 1e-8)
    }
  }
})

test_that("Tier A (76c768d): retention metrics match the reference metric code", {
  skip_if_not(have_fx76("tierA_metric_values.csv"), "76c768d fixtures not generated")
  m <- utils::read.csv(fx76("tierA_metric_inputs.csv"))
  ref <- unlist(utils::read.csv(fx76("tierA_metric_values.csv")))
  before <- cbind(m$before_1, m$before_2)
  after <- cbind(m$after_1, m$after_2)
  got <- retention_metrics(before, after, m$label, m$train == 1L)
  expect_equal(got[names(ref)], ref, tolerance = 1e-8)
})

test_that("Tier B (76c768d): incremental retention tracks the reference", {
  skip_on_cran()
  skip_if_not(have_fx76("tierB_incremental_metrics.csv"), "76c768d fixtures not generated")
  path <- file.path("fixtures", "reference")
  X <- as.matrix(utils::read.csv(file.path(path, "tierB_blobs_X.csv"), header = FALSE))
  y <- scan(file.path(path, "tierB_blobs_y.csv"), quiet = TRUE)
  old <- y < 4
  train <- utils::read.csv(fx76("tierB_incremental_split.csv"))$train == 1L
  modes <- c("none", "prototypes", "restore", "samples")
  rows <- list()
  for (seed in 1:5) {
    base <- song(X[old, ], d = 2L, k = 3L, epsilon = 0.9, epochs = 30L, a = 1.577,
                 b = 0.895, spread_factor = 0.5, seed = seed, dispersion = FALSE,
                 verbose = FALSE, retention_anchors = 128L)
    before <- predict(base, X[old, ])
    for (mode in modes) {
      u <- update(base, X[!old, ], epochs = 30L, seed = seed + 100L, verbose = FALSE,
                  retention = mode, update_strategy = "umap_dispersion")
      rows[[length(rows) + 1L]] <- data.frame(
        seed = seed, mode = mode,
        t(retention_metrics(before, predict(u, X[old, ]), y[old], train))
      )
    }
  }
  songr <- do.call(rbind, rows)
  ref <- utils::read.csv(fx76("tierB_incremental_metrics.csv"))
  avg <- function(d, mode, metric) mean(d[d$mode == mode, metric])
  # Pre-registered bands (PARITY.md, "Tier B: layout retention").
  for (mode in modes) {
    expect_lt(abs(avg(songr, mode, "acc_after") - avg(ref, mode, "acc_after")), 0.10)
    expect_lt(abs(avg(songr, mode, "overlap15") - avg(ref, mode, "overlap15")), 0.25)
    drift_s <- avg(songr, mode, "drift")
    drift_r <- avg(ref, mode, "drift")
    if (mode %in% c("prototypes", "restore")) {
      expect_lte(drift_s, 0.15)
      expect_lte(drift_r, 0.15)
      expect_lt(abs(drift_s - drift_r), 0.10)
    } else {
      expect_lt(abs(drift_s - drift_r), 0.30)
    }
  }
  for (d in list(songr, ref)) {
    for (mode in c("prototypes", "restore", "samples")) {
      expect_lte(avg(d, mode, "drift"), avg(d, "none", "drift"))
    }
  }
})
