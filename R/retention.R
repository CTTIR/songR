# Opt-in layout retention for update.song_model().
#
# Port of upstream SONG, branch UMAP_dispersion (BSD-3-Clause, see
# inst/COPYRIGHTS):
#   26b20b7 and 76c768d, song/retention.py: neighborhood_temperature(),
#     position_kl_loss_and_grad(), _squared_distances();
#   26b20b7, song/song.py: SONG._apply_retention_kl() ("samples");
#   76c768d, song/song.py: SONG._optimize_prototype_space(),
#     SONG._apply_prototype_retention_kl() ("prototypes");
#   76c768d, reports/song_prototype_kl_seeds.py: exact snapshot restore of
#     the old prototypes, the control condition ("restore").
# The objective is described in the upstream preprint draft "SONG as an
# initialization for UMAP: a preliminary MNIST study", section 4.2 (draft,
# unpublished; revised 24 October 2026).

# Squared Euclidean distances between the rows of P.
# upstream 76c768d song/retention.py _squared_distances(): Gram identity
# ||a||^2 + ||b||^2 - 2 a.b, clamped at zero.
# adapted: rows that are exactly identical get an exact zero. The Gram
# identity leaves rounding residuals at exact ties, which would otherwise count
# as positive distances in .song_neighbour_temperature(); the explicit
# differences used by 26b20b7 are exact there.
.song_sq_dist <- function(P) {
  norms <- rowSums(P * P)
  D <- outer(norms, norms, "+") - 2 * tcrossprod(P)
  D[D < 0] <- 0
  diag(D) <- 0
  if (anyDuplicated(P) > 0L) {
    # Adding zero maps -0 to +0, so the exact hexadecimal keys group equal rows.
    key <- apply(P + 0, 1L, function(row) paste(sprintf("%a", row), collapse = ","))
    group <- match(key, key)
    D[outer(group, group, "==")] <- 0
  }
  D
}

# upstream 26b20b7/76c768d song/retention.py neighborhood_temperature():
# the median of the positive pairwise squared distances of the reference
# layout, or 1 when there is none. It stays fixed during an optimisation, so a
# change of scale cannot silently change the objective.
.song_neighbour_temperature <- function(P) {
  D <- .song_sq_dist(P)
  d <- D[upper.tri(D)]
  d <- d[d > 0]
  if (length(d) > 0L) stats::median(d) else 1
}

# Row-wise log-softmax with the maximum shift of scipy.special.logsumexp().
.song_log_softmax <- function(L) {
  m <- apply(L, 1L, max)
  L - (m + log(rowSums(exp(L - m))))
}

# Retention objective for fixed reference rows.
# upstream 76c768d song/retention.py position_kl_loss_and_grad():
#   q_i = softmax_j(-||r_i - r_j||^2 / T), p_i likewise for the current rows
#   (j != i); KL = mean_i KL(q_i || p_i);
#   position KL = sum ||c_i - r_i||^2 / (2 T n), the KL between isotropic
#   Gaussians with covariance T I (preprint draft section 4.5);
#   loss = kl_weight * KL + position_weight * position KL, with the analytic
#   gradient -2 / (T n) (rowSums(S) c - S c), S = (p - q) + t(p - q), plus
#   position_weight (c - r) / (T n).
# Returns a function of the current rows (n x m matrix).
.song_retention_objective <- function(reference, temperature, kl_weight = 1,
                                      position_weight = 0) {
  if (!is.matrix(reference) || nrow(reference) < 2L ||
        !.song_scalar(temperature) || temperature <= 0 ||
        !.song_scalar(kl_weight) || kl_weight < 0 ||
        !.song_scalar(position_weight) || position_weight < 0) {
    cli::cli_abort(paste("Invalid retention objective: need >= 2 reference rows,",
                         "a positive temperature and non-negative weights."))
  }
  n <- nrow(reference)
  d_ref <- .song_sq_dist(reference)
  diag(d_ref) <- Inf
  logq <- .song_log_softmax(-d_ref / temperature)
  q <- exp(logq)
  mask <- q > 0
  function(current) {
    if (!identical(dim(current), dim(reference))) {
      cli::cli_abort("Current and reference rows must have the same dimensions.")
    }
    d_cur <- .song_sq_dist(current)
    diag(d_cur) <- Inf
    logp <- .song_log_softmax(-d_cur / temperature)
    p <- exp(logp)
    kl <- sum(q[mask] * (logq[mask] - logp[mask])) / n
    residual <- p - q
    symmetric <- residual + t(residual)
    gradient <- (-2 / (temperature * n)) *
      (rowSums(symmetric) * current - symmetric %*% current)
    delta <- current - reference
    position_kl <- sum(delta * delta) / (2 * temperature * n)
    gradient <- kl_weight * gradient + position_weight * delta / (temperature * n)
    list(loss = kl_weight * kl + position_weight * position_kl,
         gradient = gradient, kl = kl, position_kl = position_kl)
  }
}

# Minimise an objective of a matrix with L-BFGS-B.
# upstream 76c768d song/song.py: scipy.optimize.minimize(method = 'L-BFGS-B',
# jac = True, options = {'maxiter': retention_maxiter}).
# adapted: stats::optim() with scipy's defaults maxcor = 10 (lmm),
# ftol = 2.22e-9 (factr = 1e7 times the machine epsilon) and gtol = 1e-5
# (pgtol). optim() reports evaluation counts, not iterations.
.song_lbfgs <- function(start, objective, maxiter) {
  shape <- dim(start)
  # optim() calls fn and gr separately at the same point; evaluate once.
  last_par <- NULL
  last_value <- NULL
  value_at <- function(par) {
    if (!identical(par, last_par)) {
      last_value <<- objective(matrix(par, shape[1L], shape[2L]))
      last_par <<- par
    }
    last_value
  }
  before <- objective(start)$loss
  fit <- stats::optim(
    as.vector(start),
    fn = function(par) value_at(par)$loss,
    gr = function(par) as.vector(value_at(par)$gradient),
    method = "L-BFGS-B",
    control = list(maxit = maxiter, lmm = 10L, factr = 1e7, pgtol = 1e-5)
  )
  list(par = matrix(fit$par, shape[1L], shape[2L]),
       result = list(loss_before = before, loss_after = fit$value,
                     evaluations = unname(fit$counts[[1L]]),
                     convergence = fit$convergence,
                     success = fit$convergence == 0,
                     message = if (is.null(fit$message)) "" else fit$message))
}

# Optimise rows towards a reference layout (one space of "prototypes").
# upstream 76c768d song/song.py SONG._optimize_prototype_space().
.song_retain_space <- function(current, reference, control) {
  temperature <- .song_neighbour_temperature(reference)
  objective <- .song_retention_objective(reference, temperature,
                                         control$kl_weight, control$position_weight)
  fit <- .song_lbfgs(current, objective, control$maxiter)
  fit$result$temperature <- temperature
  fit
}

.song_retention_modes <- c("none", "prototypes", "samples", "restore")

# Validate the `retention` mode of update().
.song_retention_mode <- function(retention, call = rlang::caller_env()) {
  if (identical(retention, .song_retention_modes)) {
    return("none")
  }
  if (!is.character(retention) || length(retention) != 1L || is.na(retention) ||
        !retention %in% .song_retention_modes) {
    cli::cli_abort("`retention` must be one of {.val {(.song_retention_modes)}}.",
                   call = call)
  }
  retention
}

# Validate `retention_control` for a retention mode. Defaults follow the
# upstream README examples of 26b20b7/76c768d (both weights 1) and the
# upstream default retention_maxiter = 30 (song/song.py SONG.__init__()).
.song_retention_control <- function(control, mode, call = rlang::caller_env()) {
  if (mode %in% c("none", "restore")) {
    if (!is.null(control)) {
      cli::cli_abort("`retention_control` is not used with `retention = \"{mode}\"`.",
                     call = call)
    }
    return(NULL)
  }
  defaults <- list(kl_weight = 1, position_weight = 1, maxiter = 30L)
  if (is.null(control)) control <- list()
  if (!is.list(control) || (length(control) > 0L &&
                              (is.null(names(control)) || anyNA(names(control)) ||
                                 any(!nzchar(names(control))) ||
                                 anyDuplicated(names(control))))) {
    cli::cli_abort("`retention_control` must be a list with unique names.", call = call)
  }
  unknown <- setdiff(names(control), names(defaults))
  if (length(unknown) > 0L) {
    cli::cli_abort(c(
      "Unknown field{?s} in `retention_control`: {.val {unknown}}.",
      "i" = "Allowed fields: {.val {names(defaults)}}."
    ), call = call)
  }
  out <- defaults
  out[names(control)] <- control
  # upstream 26b20b7 song/song.py SONG.__init__(): weights must be
  # non-negative; retention is active only when one of them is positive.
  for (field in c("kl_weight", "position_weight")) {
    if (!.song_scalar(out[[field]]) || out[[field]] < 0) {
      cli::cli_abort("`retention_control${field}` must be finite and non-negative.",
                     call = call)
    }
  }
  if (out$kl_weight == 0 && out$position_weight == 0) {
    cli::cli_abort("At least one of `kl_weight` and `position_weight` must be positive.",
                   call = call)
  }
  # upstream 26b20b7: retention_maxiter >= 1.
  if (!.song_count(out$maxiter, 1)) {
    cli::cli_abort("`retention_control$maxiter` must be a positive integer.", call = call)
  }
  out$kl_weight <- as.double(out$kl_weight)
  out$position_weight <- as.double(out$position_weight)
  out$maxiter <- as.integer(out$maxiter)
  out
}

# Validate `retention_anchors` of song(): 0 (none) or an integer >= 2.
# upstream 26b20b7 song/song.py SONG.__init__(): retention_anchor_count >= 2.
.song_check_anchor_count <- function(x, call = rlang::caller_env()) {
  if (!.song_count(x) || (x > 0 && x < 2)) {
    cli::cli_abort("`retention_anchors` must be 0 or an integer of at least 2.", call = call)
  }
}

# Store anchors for retention = "samples": `count` training rows and the
# coordinates predict() gives them (their nearest coding vector's position).
# upstream 26b20b7 song/song.py SONG.fit(): anchors drawn without replacement
# after the initial fit, count = min(retention_anchor_count, n).
# adapted: drawn from R's random number stream after training and dispersion,
# so the fit itself is unchanged.
.song_store_anchors <- function(X, assignments, Y, count) {
  count <- min(as.integer(count), nrow(X))
  rows <- sample.int(nrow(X), count)
  list(X = X[rows, , drop = FALSE], Y = Y[assignments[rows], , drop = FALSE],
       rows = rows)
}

.song_check_anchors <- function(anchors, D, d, call = rlang::caller_env()) {
  finite_matrix <- function(x) {
    is.matrix(x) && is.numeric(x) && !is.complex(x) && all(is.finite(x))
  }
  if (!is.list(anchors) || !finite_matrix(anchors$X) || !finite_matrix(anchors$Y) ||
        ncol(anchors$X) != D || ncol(anchors$Y) != d ||
        nrow(anchors$X) != nrow(anchors$Y) || nrow(anchors$X) < 2L) {
    cli::cli_abort("The stored retention anchors are malformed.",
                   class = "song_error_model", call = call)
  }
}

# Apply a retention mode to the result of song_update_cpp(). `parent` is the
# model before the update. Rows 1..n_old of the result are the parent's coding
# vectors: songR appends new coding vectors and never reuses slots, so old
# indices are protected by construction (upstream 76c768d protects them
# explicitly with drifters[drifters >= protected]).
.song_apply_retention <- function(result, parent, mode, control, X_new) {
  n_old <- nrow(parent$C)
  if (mode == "restore") {
    shift_C <- sqrt(rowSums((result$C[seq_len(n_old), , drop = FALSE] - parent$C)^2))
    shift_Y <- sqrt(rowSums((result$Y[seq_len(n_old), , drop = FALSE] - parent$Y)^2))
    result$C[seq_len(n_old), ] <- parent$C
    result$Y[seq_len(n_old), ] <- parent$Y
    info <- list(mode = "restore", protected_prototypes = n_old,
                 max_input_shift = max(shift_C), mean_input_shift = mean(shift_C),
                 max_output_shift = max(shift_Y), mean_output_shift = mean(shift_Y))
  } else if (mode == "prototypes") {
    # upstream 76c768d SONG._apply_prototype_retention_kl(); songR has no PCA,
    # so the input space is the raw feature space (upstream's non-PCA branch).
    input <- .song_retain_space(result$C[seq_len(n_old), , drop = FALSE],
                                parent$C, control)
    output <- .song_retain_space(result$Y[seq_len(n_old), , drop = FALSE],
                                 parent$Y, control)
    result$C[seq_len(n_old), ] <- input$par
    result$Y[seq_len(n_old), ] <- output$par
    info <- list(mode = "prototypes", protected_prototypes = n_old,
                 input = input$result, output = output$result)
  } else {
    # upstream 26b20b7 SONG._apply_retention_kl(): map the stored anchors to
    # their current nearest coding vectors and move only those coordinates.
    anchors <- parent$retention_anchors
    nearest <- batch_knn_search_cpp(anchors$X, result$C, 1L)[, 1L] + 1L
    affected <- sort(unique(nearest))
    inverse <- match(nearest, affected)
    temperature <- .song_neighbour_temperature(anchors$Y)
    anchor_objective <- .song_retention_objective(
      anchors$Y, temperature, control$kl_weight, control$position_weight
    )
    objective <- function(positions) {
      value <- anchor_objective(positions[inverse, , drop = FALSE])
      # np.add.at(prototype_gradient, inverse, anchor_gradient)
      value$gradient <- rowsum(value$gradient, inverse, reorder = TRUE)
      value
    }
    fit <- .song_lbfgs(result$Y[affected, , drop = FALSE], objective, control$maxiter)
    result$Y[affected, ] <- fit$par
    info <- c(list(mode = "samples"), fit$result,
              list(temperature = temperature, anchor_count = nrow(anchors$X),
                   affected_prototypes = length(affected)))
  }
  if (!all(is.finite(result$C)) || !all(is.finite(result$Y))) {
    cli::cli_abort("Layout retention produced nonfinite coordinates.",
                   class = "song_error_diverged")
  }
  # The update batch is projected with the retained codebook, so that the
  # returned embedding agrees with predict().
  nearest <- batch_knn_search_cpp(X_new, result$C, 1L)[, 1L] + 1L
  result$assignments <- nearest
  result$embedding <- result$Y[nearest, , drop = FALSE]
  result$retention_result <- c(info, control)
  result
}
