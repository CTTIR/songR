test_that("dispersion_control resolves presets and overrides", {
  ctl <- songR:::.song_dispersion_control(NULL)
  expect_identical(ctl, c(list(preset = "songR"),
                          list(n_epochs = 200L, learning_rate = 1, min_dist = 0.1,
                               n_neighbors = 15L)))
  expect_identical(songR:::.song_dispersion_control("songR"), ctl)
  ref <- songR:::.song_dispersion_control("reference")
  expect_identical(ref$n_epochs, 11L)
  expect_identical(ref$learning_rate, 0.01)
  expect_identical(ref$min_dist, 0.001)
  ud <- songR:::.song_dispersion_control("umap_dispersion")
  expect_identical(unlist(ud[-1]), c(n_epochs = 11, learning_rate = 0.01, min_dist = 0.1,
                                     n_neighbors = 15))
  # a list that spells out a preset is recognised as that preset
  expect_identical(songR:::.song_dispersion_control(
    list(n_epochs = 11, learning_rate = 0.01, min_dist = 0.1)
  )$preset, "umap_dispersion")
  custom <- songR:::.song_dispersion_control(list(n_epochs = 50L))
  expect_identical(custom$preset, "custom")
  expect_identical(custom$n_epochs, 50L)
  expect_identical(custom$min_dist, 0.1)
})

test_that("dispersion_control rejects invalid settings", {
  X <- as.matrix(iris[1:40, 1:4])
  bad <- list(
    "nope", c("songR", "reference"), NA_character_, list(), list(1),
    list(n_epochs = 0L), list(n_epochs = 2.5), list(learning_rate = 0),
    list(learning_rate = Inf), list(min_dist = -0.1), list(min_dist = 2),
    list(n_neighbors = 1L), list(spread = 1), list(n_epochs = 5L, n_epochs = 6L), 3
  )
  for (value in bad) {
    expect_error(song(X, epochs = 1L, verbose = FALSE, dispersion_control = value),
                 "dispersion_control")
  }
})

test_that("default dispersion is bit-identical to the explicit songR settings", {
  skip_if_not_installed("uwot")
  X <- as.matrix(iris[1:100, 1:4])
  m0 <- song(X, epochs = 5L, seed = 42, verbose = FALSE)
  m1 <- song(X, epochs = 5L, seed = 42, verbose = FALSE, dispersion_control = "songR")
  m2 <- song(X, epochs = 5L, seed = 42, verbose = FALSE,
             dispersion_control = list(n_epochs = 200L, learning_rate = 1,
                                       min_dist = 0.1, n_neighbors = 15L))
  expect_identical(m0$embedding, m1$embedding)
  expect_identical(m0$Y, m2$Y)
  expect_identical(m0$parameters$dispersion_control$preset, "songR")
  expect_identical(m0$lineage$model_id, m1$lineage$model_id)
})

test_that("dispersion presets change only the refinement", {
  skip_if_not_installed("uwot")
  X <- as.matrix(iris[1:100, 1:4])
  m0 <- song(X, epochs = 5L, seed = 42, verbose = FALSE)
  mr <- song(X, epochs = 5L, seed = 42, verbose = FALSE, dispersion_control = "reference")
  expect_identical(m0$C, mr$C)
  expect_false(identical(m0$Y, mr$Y))
  expect_identical(mr$parameters$dispersion_control$preset, "reference")
  expect_output(print(mr), "Dispersion: preset 'reference'")
  expect_false(any(grepl("Dispersion", utils::capture.output(print(m0)))))
  expect_output(summary(m0), "Dispersion: preset 'songR'")
  # no dispersion: the control is stored but unused
  mn <- song(X, epochs = 5L, seed = 42, verbose = FALSE, dispersion = FALSE,
             dispersion_control = "reference")
  expect_output(summary(mn), "Dispersion: none")
})

test_that("models saved before dispersion_control existed still print", {
  X <- as.matrix(iris[1:60, 1:4])
  m <- song(X, epochs = 2L, seed = 1, verbose = FALSE, dispersion = FALSE)
  m$parameters$dispersion <- TRUE
  m$parameters$dispersion_control <- NULL
  expect_output(summary(m), "preset 'songR'")
  expect_output(print(m), "Coding vectors")
})
