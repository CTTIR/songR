blobs_split <- function() {
  path <- file.path("fixtures", "reference")
  X <- as.matrix(utils::read.csv(file.path(path, "tierB_blobs_X.csv"), header = FALSE))
  y <- scan(file.path(path, "tierB_blobs_y.csv"), quiet = TRUE)
  list(old = X[y < 4, ], new = X[y >= 4, ])
}

small_split <- function() {
  X <- as.matrix(iris[, 1:4])
  list(old = X[1:100, ], new = X[101:150, ])
}

test_that("squared distances are exact at ties and non-negative", {
  set.seed(1)
  P <- matrix(stats::rnorm(30), 10, 3)
  P <- rbind(P, P[c(2, 2, 5), ])
  exact <- as.matrix(stats::dist(P))^2
  D <- songR:::.song_sq_dist(P)
  expect_equal(D, exact, tolerance = 1e-12, ignore_attr = TRUE)
  expect_true(all(D >= 0))
  expect_identical(D[2, 11], 0)
  expect_identical(D[11, 12], 0)
  expect_identical(D[5, 13], 0)
  expect_identical(diag(D), rep(0, nrow(P)))
  # signed zeros are equal rows as well
  Z <- rbind(c(0, 1), c(-0, 1), c(1, 1))
  expect_identical(songR:::.song_sq_dist(Z)[1, 2], 0)
})

test_that("temperature is the median positive squared distance", {
  P <- rbind(c(0, 0), c(1, 0), c(0, 2), c(0, 2))
  # positive pairs: 1, 4, 4, 5, 5 -> median 4 (the tie contributes nothing)
  expect_identical(songR:::.song_neighbour_temperature(P), 4)
  expect_identical(songR:::.song_neighbour_temperature(rbind(c(1, 1), c(1, 1))), 1)
})

test_that("retention gradient matches finite differences", {
  set.seed(2)
  ref <- matrix(stats::rnorm(16), 8, 2)
  cur <- ref + matrix(stats::rnorm(16, sd = 0.3), 8, 2)
  t <- songR:::.song_neighbour_temperature(ref)
  for (w in list(c(1, 0), c(0, 1), c(0.6, 0.4))) {
    f <- songR:::.song_retention_objective(ref, t, w[1], w[2])
    g <- f(cur)$gradient
    num <- matrix(0, 8, 2)
    h <- 1e-6
    for (i in seq_len(16)) {
      e <- matrix(0, 8, 2)
      e[i] <- h
      num[i] <- (f(cur + e)$loss - f(cur - e)$loss) / (2 * h)
    }
    expect_equal(g, num, tolerance = 1e-6)
  }
  value <- songR:::.song_retention_objective(ref, t, 1, 1)(ref)
  expect_equal(value$loss, 0, tolerance = 1e-14)
  expect_error(songR:::.song_retention_objective(ref[1, , drop = FALSE], t), "Invalid")
  expect_error(songR:::.song_retention_objective(ref, 0), "Invalid")
  expect_error(songR:::.song_retention_objective(ref, t, -1), "Invalid")
})

test_that("retention = 'none' is bit-identical to the plain update", {
  s <- small_split()
  m <- song(s$old, epochs = 5L, seed = 1, dispersion = FALSE, verbose = FALSE)
  a <- update(m, s$new, epochs = 5L, seed = 2, verbose = FALSE)
  b <- update(m, s$new, epochs = 5L, seed = 2, verbose = FALSE, retention = "none")
  expect_identical(a, b)
  expect_identical(a$parameters$retention, "none")
  expect_null(a$parameters$retention_control)
  expect_null(a$retention_result)
  expect_null(a$retention_anchors)
})

test_that("retention_anchors does not change the fit", {
  s <- small_split()
  m0 <- song(s$old, epochs = 5L, seed = 1, dispersion = FALSE, verbose = FALSE)
  m1 <- song(s$old, epochs = 5L, seed = 1, dispersion = FALSE, verbose = FALSE,
             retention_anchors = 32L)
  for (field in c("C", "Y", "E", "adj", "E_q", "assignments", "embedding")) {
    expect_identical(m0[[field]], m1[[field]])
  }
  expect_identical(m0$lineage$model_id, m1$lineage$model_id)
  a <- m1$retention_anchors
  expect_identical(dim(a$X), c(32L, 4L))
  expect_identical(a$X, s$old[a$rows, , drop = FALSE])
  expect_identical(a$Y, predict(m1, a$X))
  expect_identical(m1$parameters$retention_anchors, 32L)
  # capped at the number of rows
  m2 <- song(s$old[1:20, ], epochs = 2L, seed = 1, dispersion = FALSE, verbose = FALSE,
             retention_anchors = 500L)
  expect_identical(nrow(m2$retention_anchors$X), 20L)
  for (bad in list(1L, -1L, 2.5, NA, "4", c(2L, 3L))) {
    expect_error(song(s$old, epochs = 1L, verbose = FALSE, retention_anchors = bad),
                 "retention_anchors")
  }
})

test_that("'restore' resets old coding vectors exactly and keeps new ones", {
  s <- small_split()
  m <- song(s$old, epochs = 5L, seed = 1, dispersion = FALSE, verbose = FALSE)
  n_old <- nrow(m$C)
  plain <- update(m, s$new, epochs = 5L, seed = 2, verbose = FALSE)
  r <- update(m, s$new, epochs = 5L, seed = 2, verbose = FALSE, retention = "restore")
  expect_identical(r$C[seq_len(n_old), ], m$C)
  expect_identical(r$Y[seq_len(n_old), ], m$Y)
  expect_identical(nrow(r$C), nrow(plain$C))
  rows_new <- seq_len(nrow(r$C))[-seq_len(n_old)]
  expect_identical(r$C[rows_new, ], plain$C[rows_new, ])
  expect_identical(r$embedding, predict(r, s$new))
  expect_identical(r$retention_result$mode, "restore")
  expect_identical(r$retention_result$protected_prototypes, n_old)
  expect_identical(r$parameters$retention, "restore")
  expect_null(r$parameters$retention_control)
})

test_that("'prototypes' keeps old indices and lowers the retention loss", {
  s <- blobs_split()
  m <- song(s$old, epochs = 10L, seed = 1, dispersion = FALSE, verbose = FALSE)
  n_old <- nrow(m$C)
  plain <- update(m, s$new, epochs = 10L, seed = 2, verbose = FALSE)
  p <- update(m, s$new, epochs = 10L, seed = 2, verbose = FALSE, retention = "prototypes")
  info <- p$retention_result
  expect_identical(info$mode, "prototypes")
  expect_identical(info$protected_prototypes, n_old)
  for (space in c("input", "output")) {
    expect_lt(info[[space]]$loss_after, info[[space]]$loss_before)
    expect_gt(info[[space]]$temperature, 0)
    expect_true(info[[space]]$evaluations >= 1L)
  }
  shift <- function(model) sum((model$Y[seq_len(n_old), ] - m$Y)^2)
  expect_lt(shift(p), shift(plain))
  expect_identical(nrow(p$C), nrow(plain$C))
  rows_new <- seq_len(nrow(p$C))[-seq_len(n_old)]
  expect_identical(p$C[rows_new, ], plain$C[rows_new, ])
  expect_identical(p$embedding, predict(p, s$new))
  expect_identical(p$parameters$retention_control,
                   list(kl_weight = 1, position_weight = 1, maxiter = 30L))
  expect_output(print(p), "Retention: prototypes")
  # deterministic for a fixed seed
  expect_identical(p, update(m, s$new, epochs = 10L, seed = 2, verbose = FALSE,
                             retention = "prototypes"))
  # only the KL term, fewer iterations
  k <- update(m, s$new, epochs = 10L, seed = 2, verbose = FALSE, retention = "prototypes",
              retention_control = list(position_weight = 0, maxiter = 3L))
  expect_identical(k$retention_result$position_weight, 0)
  expect_false(identical(k$Y, p$Y))
})

test_that("'samples' moves only coordinates of the anchors' coding vectors", {
  s <- blobs_split()
  m <- song(s$old, epochs = 10L, seed = 1, dispersion = FALSE, verbose = FALSE,
            retention_anchors = 64L)
  plain <- update(m, s$new, epochs = 10L, seed = 2, verbose = FALSE)
  u <- update(m, s$new, epochs = 10L, seed = 2, verbose = FALSE, retention = "samples")
  expect_identical(u$C, plain$C)
  touched <- sort(unique(batch_knn_search_cpp(m$retention_anchors$X, u$C, 1L)[, 1L] + 1L))
  expect_identical(u$Y[-touched, ], plain$Y[-touched, ])
  info <- u$retention_result
  expect_identical(info$mode, "samples")
  expect_identical(info$anchor_count, 64L)
  expect_identical(info$affected_prototypes, length(touched))
  expect_lt(info$loss_after, info$loss_before)
  expect_identical(u$retention_anchors, m$retention_anchors)
  expect_identical(u$embedding, predict(u, s$new))
  # repeated updates keep the original anchors
  u2 <- update(u, s$new[1:100, ], epochs = 5L, seed = 3, verbose = FALSE,
               retention = "samples")
  expect_identical(u2$retention_anchors, m$retention_anchors)
  expect_identical(u2$lineage$parent_model_id, u$lineage$model_id)
})

test_that("retention arguments are validated", {
  s <- small_split()
  m <- song(s$old, epochs = 3L, seed = 1, dispersion = FALSE, verbose = FALSE)
  up <- function(...) update(m, s$new, epochs = 2L, seed = 2, verbose = FALSE, ...)
  expect_error(up(retention = "samples"), "anchors")
  expect_error(up(retention = "bogus"), "retention")
  expect_error(up(retention = c("none", "restore")), "retention")
  expect_error(up(retention = NA_character_), "retention")
  expect_error(up(retention = "restore", retention_control = list(maxiter = 3L)),
               "not used")
  expect_error(up(retention_control = list(maxiter = 3L)), "not used")
  bad <- list(list(kl = 1), list(kl_weight = -1), list(position_weight = NA),
              list(kl_weight = 0, position_weight = 0), list(maxiter = 0L),
              list(maxiter = 1.5), list(1), "x")
  for (value in bad) {
    expect_error(up(retention = "prototypes", retention_control = value),
                 "retention_control|kl_weight|position_weight|maxiter")
  }
  one <- m
  one$C <- m$C[1, , drop = FALSE]
  one$Y <- m$Y[1, , drop = FALSE]
  one$E <- m$E[1, 1, drop = FALSE]
  one$E_s <- m$E_s[1, 1, drop = FALSE]
  one$adj <- m$adj[1, 1, drop = FALSE]
  one$E_q <- m$E_q[1]
  expect_error(update(one, s$new, epochs = 2L, verbose = FALSE, retention = "prototypes"),
               "at least two coding vectors")
  broken <- song(s$old, epochs = 2L, seed = 1, dispersion = FALSE, verbose = FALSE,
                 retention_anchors = 8L)
  broken$retention_anchors$Y <- broken$retention_anchors$Y[, 1, drop = FALSE]
  expect_error(update(broken, s$new, epochs = 2L, verbose = FALSE, retention = "samples"),
               class = "song_error_model")
})

test_that("retained models survive saveRDS/readRDS and further updates", {
  s <- small_split()
  m <- song(s$old, epochs = 5L, seed = 1, dispersion = FALSE, verbose = FALSE,
            retention_anchors = 16L)
  p <- update(m, s$new, epochs = 5L, seed = 2, verbose = FALSE, retention = "prototypes")
  path <- tempfile(fileext = ".rds")
  on.exit(unlink(path))
  saveRDS(p, path)
  q <- readRDS(path)
  expect_identical(q, p)
  expect_identical(predict(q, s$old), predict(p, s$old))
  a <- update(q, s$old[1:30, ], epochs = 2L, seed = 4, verbose = FALSE, retention = "samples")
  b <- update(p, s$old[1:30, ], epochs = 2L, seed = 4, verbose = FALSE, retention = "samples")
  expect_identical(a, b)
  expect_output(summary(a), "Retention: samples")
})

test_that("the reference update takes distance snapshots and completes growth rounds", {
  x <- as.matrix(iris[1:30, 1:4])
  base <- song(x, epochs = 1L, seed = 4L, dispersion = FALSE, verbose = FALSE)
  batch <- round(x[rep(1L, 101L), , drop = FALSE] * 2) / 2
  up <- function(model, ..., epochs = 1L) {
    update(model, batch, seed = 3L, epochs = epochs, verbose = FALSE, ...)
  }
  expect_identical(up(base), up(base, update_strategy = "online"))
  for (bad in list(NA_character_, c("online", "umap_dispersion"), "umap", 1, NULL)) {
    expect_error(up(base, update_strategy = bad), "update_strategy")
  }

  # The first 100 identical rows see the original distance. With alpha = 1
  # the winning vector reaches the row before the final one-row chunk.
  u <- up(base, update_strategy = "umap_dispersion")
  dist2 <- rowSums(sweep(base$C, 2L, batch[1L, ], "-")^2)
  expect_gt(min(dist2), 0)
  expect_equal(sum(u$E_q - base$E_q), 100 * min(dist2))
  expect_identical(u$parameters$update_strategy, "umap_dispersion")
  expect_identical(up(u), up(u, update_strategy = "online"))
  expect_null(up(u)$parameters$update_strategy)

  # Zero radius gives a zero growth threshold. All unit self-edges qualify.
  m <- nrow(base$C)
  grown <- up(base, update_strategy = "umap_dispersion", epochs = 2L)
  expect_identical(nrow(grown$C), 2L * m)
  expect_lte(nrow(up(base, epochs = 2L)$C), ceiling(1.5 * m))
  expect_identical(grown$embedding, predict(grown, batch))
  expect_identical(grown, up(base, update_strategy = "umap_dispersion", epochs = 2L))
})
