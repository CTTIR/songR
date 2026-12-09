# Settings of the UMAP refinement ("dispersion") step of song().
#
# "songR" is the package default and reproduces the behaviour of songR 1.0.0
# exactly (200 epochs, learning rate 1, min_dist 0.1, 15 neighbours; a package
# choice validated by benchmark, see tests/testthat/fixtures/reference/PARITY.md).
#
# "reference": upstream SONG master 1ef8da5, song/song.py, SONG.__init__()
# defaults um_epochs = 11, um_lr = 0.01, um_min_dist = 0.001, passed to
# umap.UMAP() in SONG.transform(); n_neighbors is the umap-learn default 15.
#
# "umap_dispersion": upstream SONG branch UMAP_dispersion 76c768d, song/song.py,
# SONG.get_umap_dispersion(): UMAP(min_dist = self.min_dist, learning_rate =
# self.um_lr, n_epochs = self.um_epochs) with the defaults min_dist = 0.1,
# um_lr = 0.01, um_epochs = 11 (configurable since f1b0699; the kernel
# min_dist instead of um_min_dist since 4c711c8); n_neighbors = 15 as above.
#
# adapted: the presets set these four values only. songR keeps its winsorised
# [0, 10] initialisation of the SONG layout (R/song.R); master scales the
# layout to [0, 10] by its range and back afterwards, 76c768d passes the raw
# layout plus U(0, 0.001) jitter.
.song_dispersion_presets <- list(
  songR = list(n_epochs = 200L, learning_rate = 1.0, min_dist = 0.1,
               n_neighbors = 15L),
  reference = list(n_epochs = 11L, learning_rate = 0.01, min_dist = 0.001,
                   n_neighbors = 15L),
  umap_dispersion = list(n_epochs = 11L, learning_rate = 0.01, min_dist = 0.1,
                         n_neighbors = 15L)
)

# Resolve and validate `dispersion_control`: NULL (package default), the name
# of a preset, or a named list overriding some of the package defaults. The
# result is a list with `preset` and the four settings.
.song_dispersion_control <- function(control, call = rlang::caller_env()) {
  presets <- .song_dispersion_presets
  if (is.null(control)) {
    return(c(list(preset = "songR"), presets$songR))
  }
  if (is.character(control)) {
    if (length(control) != 1L || is.na(control) || !control %in% names(presets)) {
      cli::cli_abort(
        "`dispersion_control` must be NULL, a named list or one of {.val {names(presets)}}.",
        call = call
      )
    }
    return(c(list(preset = control), presets[[control]]))
  }
  fields <- names(presets$songR)
  if (!is.list(control) || length(control) == 0L || is.null(names(control)) ||
        anyNA(names(control)) || any(!nzchar(names(control))) ||
        anyDuplicated(names(control))) {
    cli::cli_abort(
      "`dispersion_control` must be NULL, a preset name or a list with unique names.",
      call = call
    )
  }
  unknown <- setdiff(names(control), fields)
  if (length(unknown) > 0L) {
    cli::cli_abort(c(
      "Unknown field{?s} in `dispersion_control`: {.val {unknown}}.",
      "i" = "Allowed fields: {.val {fields}}."
    ), call = call)
  }
  out <- presets$songR
  out[names(control)] <- control
  if (!.song_count(out$n_epochs, 1)) {
    cli::cli_abort("`dispersion_control$n_epochs` must be a positive integer.", call = call)
  }
  if (!.song_scalar(out$learning_rate) || out$learning_rate <= 0) {
    cli::cli_abort("`dispersion_control$learning_rate` must be positive and finite.", call = call)
  }
  # UMAP requires 0 <= min_dist <= spread; songR runs uwot with spread = 1.
  if (!.song_scalar(out$min_dist) || out$min_dist < 0 || out$min_dist > 1) {
    cli::cli_abort("`dispersion_control$min_dist` must be in [0, 1].", call = call)
  }
  if (!.song_count(out$n_neighbors, 2)) {
    cli::cli_abort("`dispersion_control$n_neighbors` must be an integer of at least 2.",
                   call = call)
  }
  out$n_epochs <- as.integer(out$n_epochs)
  out$learning_rate <- as.double(out$learning_rate)
  out$min_dist <- as.double(out$min_dist)
  out$n_neighbors <- as.integer(out$n_neighbors)
  matched <- names(presets)[vapply(presets, identical, logical(1), out)]
  c(list(preset = if (length(matched)) matched[[1L]] else "custom"), out)
}

# One-line description of a resolved control, for print() and summary().
.song_dispersion_label <- function(control) {
  sprintf("preset '%s' (n_epochs = %d, learning_rate = %s, min_dist = %s, n_neighbors = %d)",
          control$preset, control$n_epochs, format(control$learning_rate),
          format(control$min_dist), control$n_neighbors)
}
