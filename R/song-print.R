#' Print a SONG Model
#'
#' Prints a concise summary of a \code{"song_model"} object: the class in the
#' header line, then the input size, the number of coding vectors and edges,
#' the output dimensionality and the number of epochs. Non-default dispersion
#' settings, stored retention anchors and the outcome of a retention step of
#' [update.song_model()] follow when present.
#'
#' @param x A \code{"song_model"} object.
#' @param ... Ignored.
#' @return Invisible \code{x}.
#' @export
#' @examples
#' model <- song(as.matrix(iris[, 1:4]), epochs = 5L, seed = 42)
#' print(model)
#'
#' @references
#' Senanayake, D. A., Wang, W., Naik, S. H., & Halgamuge, S. (2021).
#' Self-Organizing Nebulous Growths for Robust and Incremental Data
#' Visualization. \emph{IEEE Transactions on Neural Networks and Learning
#' Systems}, 32(10), 4588--4602. \doi{10.1109/TNNLS.2020.3023941}
print.song_model <- function(x, ...) {
  n_coding <- nrow(x$C)
  n_edges <- sum(x$E_s[upper.tri(x$E_s)] > 0)
  # Models saved before the `converged` field existed report "max epochs".
  converge_str <- if (isTRUE(x$converged)) "converged" else "max epochs"

  cat("<song_model> SONG model\n")
  cat("  Input:", x$n_input, "points in", x$D, "dimensions\n")
  cat("  Coding vectors:", n_coding, "\n")
  cat("  Edges:", n_edges, "\n")
  cat("  Output dimensionality:", x$parameters$d, "\n")
  cat("  Epochs:", x$n_epochs, paste0("(", converge_str, ")"), "\n")
  # Non-default settings only, so the output of default models is unchanged.
  control <- x$parameters$dispersion_control
  if (isTRUE(x$parameters$dispersion) && !is.null(control) &&
        !identical(control$preset, "songR")) {
    cat("  Dispersion:", .song_dispersion_label(control), "\n")
  }
  .song_print_retention(x)
  invisible(x)
}

.song_print_retention <- function(x) {
  if (!is.null(x$retention_anchors)) {
    cat("  Retention anchors:", nrow(x$retention_anchors$X), "\n")
  }
  info <- x$retention_result
  if (is.null(info)) {
    return(invisible(NULL))
  }
  loss <- function(part) {
    sprintf("loss %.4g -> %.4g", part$loss_before, part$loss_after)
  }
  detail <- switch(
    info$mode,
    prototypes = sprintf("%d protected coding vectors; input %s, output %s",
                         info$protected_prototypes, loss(info$input), loss(info$output)),
    samples = sprintf("%d anchors on %d coding vectors; %s",
                      info$anchor_count, info$affected_prototypes, loss(info)),
    restore = sprintf("%d coding vectors restored", info$protected_prototypes),
    ""
  )
  cat("  Retention:", info$mode, paste0("(", detail, ")"), "\n")
  invisible(NULL)
}

#' Summarise a SONG Model
#'
#' Provides a detailed summary of a \code{"song_model"} object, including
#' quantisation error and edge statistics, the dispersion settings and, when
#' present, retention anchors and the outcome of a retention step.
#'
#' @param object A \code{"song_model"} object.
#' @param ... Ignored.
#' @return Invisible \code{object}.
#' @export
#' @examples
#' model <- song(as.matrix(iris[, 1:4]), epochs = 5L, seed = 42)
#' summary(model)
#'
#' @references
#' Senanayake, D. A., Wang, W., Naik, S. H., & Halgamuge, S. (2021).
#' Self-Organizing Nebulous Growths for Robust and Incremental Data
#' Visualization. \emph{IEEE Transactions on Neural Networks and Learning
#' Systems}, 32(10), 4588--4602. \doi{10.1109/TNNLS.2020.3023941}
summary.song_model <- function(object, ...) {
  n_coding <- nrow(object$C)
  es_upper <- object$E_s[upper.tri(object$E_s)]
  edge_vals <- es_upper[es_upper > 0]
  n_edges <- length(edge_vals)
  converge_str <- if (isTRUE(object$converged)) "converged" else "max epochs"

  cat("SONG model summary\n")
  cat("==================\n")
  cat("  Input:", object$n_input, "points in", object$D, "dimensions\n")
  cat("  Coding vectors:", n_coding, "\n")
  cat("  Compression ratio:", sprintf("%.1f:1", object$n_input / n_coding), "\n")
  cat("  Edges:", n_edges, "\n")
  if (n_edges > 0) {
    cat("  Mean edge strength:", sprintf("%.4f", mean(edge_vals)), "\n")
  }
  cat("  Output dimensionality:", object$parameters$d, "\n")
  cat("  Epochs:", object$n_epochs, paste0("(", converge_str, ")"), "\n")
  cat("\nParameters:\n")
  cat("  k =", object$parameters$k,
      "| epsilon =", object$parameters$epsilon,
      "| spread_factor =", object$parameters$spread_factor, "\n")
  cat("  a =", object$parameters$a,
      "| b =", object$parameters$b,
      "| alpha =", object$parameters$alpha, "\n")
  if (isTRUE(object$parameters$dispersion)) {
    # Models saved before dispersion_control existed used the songR settings.
    control <- object$parameters$dispersion_control
    if (is.null(control)) control <- .song_dispersion_control(NULL)
    cat("  Dispersion:", .song_dispersion_label(control), "\n")
  } else if (identical(object$parameters$dispersion, FALSE)) {
    cat("  Dispersion: none\n")
  }
  .song_print_retention(object)
  invisible(object)
}
