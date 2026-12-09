test_that("song() errors on non-numeric input", {
  expect_error(song(matrix("a", 5, 3)), "numeric")
})

test_that("song() errors on matrix with NAs", {
  m <- as.matrix(iris[1:10, 1:4])
  m[1, 1] <- NA
  expect_error(song(m), "NA")
})

test_that("song() errors on k < d + 1", {
  expect_error(song(as.matrix(iris[, 1:4]), k = 2L, d = 2L),
               "k.*must be >= d \\+ 1")
})

test_that("song() handles single-column input", {
  m <- matrix(rnorm(50), ncol = 1)
  model <- song(m, d = 1L, k = 2L, epochs = 3L, seed = 42, verbose = FALSE)
  expect_s3_class(model, "song_model")
  expect_equal(ncol(model$embedding), 1)
})

test_that("song() handles very small input", {
  # The warning comes from the optional UMAP dispersion step.
  skip_if_not_installed("uwot")
  m <- matrix(rnorm(15), ncol = 3)
  expect_warning(
    model <- song(m, d = 2L, k = 3L, epochs = 3L, seed = 42, verbose = FALSE),
    "dispersion failed"
  )
  expect_s3_class(model, "song_model")
})

test_that("song() errors on Inf values", {
  m <- as.matrix(iris[1:10, 1:4])
  m[1, 1] <- Inf
  expect_error(song(m), "Inf")
})

test_that("song() errors on single row", {
  expect_error(song(matrix(1:4, nrow = 1)), "at least 2 rows")
})

test_that("song() errors on negative max_age", {
  expect_error(
    song(as.matrix(iris[, 1:4]), max_age = -1L, epochs = 3L, verbose = FALSE),
    "max_age"
  )
})

test_that("song() errors on non-positive max_prototypes", {
  expect_error(
    song(as.matrix(iris[, 1:4]), max_prototypes = 0L, epochs = 3L,
         verbose = FALSE),
    "max_prototypes"
  )
})

test_that("small inputs fit, project and update without dispersion", {
  # Sizes of the upstream small-data regression tests (SONG 3ce02a0,
  # tests/test_small_data.py): 3 to 30 rows, 1 to 3 columns.
  set.seed(7)
  for (n in c(3L, 5L, 10L, 30L)) {
    for (D in 1:3) {
      X <- matrix(stats::runif(n * D), n, D)
      m <- song(X, epochs = 3L, seed = 1, dispersion = FALSE, verbose = FALSE)
      expect_identical(dim(m$embedding), c(n, 2L))
      expect_true(all(is.finite(m$embedding)))
      expect_identical(dim(predict(m, X)), c(n, 2L))
      u <- update(m, X, epochs = 2L, seed = 2, verbose = FALSE)
      expect_true(all(is.finite(u$Y)))
    }
  }
})

test_that("a 200-point swiss roll embeds without dispersion", {
  set.seed(8)
  t <- 1.5 * pi * (1 + 2 * stats::runif(200))
  X <- cbind(t * cos(t), 21 * stats::runif(200), t * sin(t))
  m <- song(X, epochs = 10L, seed = 1, dispersion = FALSE, verbose = FALSE)
  expect_identical(dim(m$embedding), c(200L, 2L))
  expect_true(all(is.finite(m$embedding)))
})
