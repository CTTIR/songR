# The nearest-coding-vector search uses an argmin pass (k = 1) and a partial
# selection (training loop) with a fall-back to the full sort on ties. Both
# must return exactly what the full sort returns.

test_that("argmin search equals the full sort, with and without ties", {
  set.seed(101)
  for (trial in 1:20) {
    C <- matrix(round(stats::runif(40 * 3), 1), 40, 3)   # coarse grid: many ties
    C <- rbind(C, C[1:5, ])                                # exact duplicate rows
    X <- matrix(round(stats::runif(60 * 3), 1), 60, 3)
    X <- rbind(X, C[c(1, 41, 7), ])                        # queries on duplicates
    expect_identical(batch_knn_search_cpp(X, C, 1L)[, 1L], as.vector(nearest_sorted_cpp(X, C)))
    for (i in c(1L, 61L, 62L)) {
      expect_identical(as.vector(knn_search_cpp(X[i, , drop = FALSE], C, 1L)),
                       as.vector(nearest_sorted_cpp(X[i, , drop = FALSE], C)))
    }
  }
  C <- matrix(stats::rnorm(50 * 4), 50, 4)
  X <- matrix(stats::rnorm(30 * 4), 30, 4)
  expect_identical(batch_knn_search_cpp(X, C, 1L)[, 1L], as.vector(nearest_sorted_cpp(X, C)))
  # k > 1 keeps the full sort
  expect_identical(batch_knn_search_cpp(X, C, 3L)[, 1L], as.vector(nearest_sorted_cpp(X, C)))
})

test_that("partial selection equals sort_index(...).head(k)", {
  set.seed(102)
  for (trial in 1:200) {
    n <- sample(c(1:5, 20L, 200L), 1L)
    dist <- if (trial %% 2L) round(stats::runif(n) * 4) else stats::runif(n)
    for (k in unique(pmin(c(1L, 2L, 3L, 5L, 31L, 40L), n))) {
      res <- nearest_k_check_cpp(dist, k)
      expect_identical(res[1L, ], res[2L, ])
    }
  }
})

test_that("distances and nearest search are fractional (no integer truncation)", {
  # Upstream SONG f7d9c38 held nearest distances in an int64 array; songR keeps
  # doubles throughout.
  expect_equal(sq_euclidean_dist_cpp(c(0.3, 0.3), c(0, 0)), 0.18, tolerance = 1e-15)
  # Truncated to integers, both distances below would be 0 and tie at row 1.
  C <- rbind(c(0.9, 0), c(0.5, 0))
  expect_identical(batch_knn_search_cpp(matrix(0, 1, 2), C, 1L)[1, 1], 1)
  m <- song(as.matrix(iris[1:60, 1:4]), epochs = 3L, seed = 3, dispersion = FALSE,
            verbose = FALSE)
  expect_type(m$E_q, "double")
  expect_true(any(m$E_q != round(m$E_q)))
})
