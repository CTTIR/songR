#' Incrementally Update a SONG Model with New Data
#'
#' Adds new data to an existing SONG model. This is the key differentiator
#' of SONG over t-SNE and UMAP: training continues from the existing model.
#' Coding vectors, edges and embedding positions may change. The supplied
#' object is unchanged; use [predict.song_model()] for frozen projection.
#'
#' @param object A \code{"song_model"} object to update.
#' @param X_new Numeric matrix of new data (\code{n_new x D}). Must have
#'   the same number of columns as the original training data.
#' @param epochs Integer. Number of additional training epochs (default: 50).
#' @param alpha Numeric or \code{NULL}. Initial learning rate for the update.
#'   If \code{NULL}, uses the original learning rate (default: NULL).
#' @param verbose Logical. Whether to print progress (default: TRUE).
#' @param ... Ignored.
#' @param seed Optional integer seed for update training. `NULL` preserves the
#'   existing random-stream behaviour; the original fit seed is not reused. A
#'   non-`NULL` seed is passed to [set.seed()] and resets the session's random
#'   number stream.
#' @param feature_manifest The unchanged manifest supplied at training, if any.
#'   Named features must follow training order. See [song()] for the contract.
#' @param retention Layout retention after the update, one of `"none"`
#'   (default: the update as before), `"prototypes"`, `"samples"` or
#'   `"restore"`. See "Layout retention".
#' @param retention_control `NULL` or a list with any of `kl_weight` (default
#'   1), `position_weight` (default 1) and `maxiter` (default 30), used by
#'   `retention = "prototypes"` and `"samples"`. The weights must be
#'   non-negative and not both zero; `maxiter` is the iteration limit of the
#'   L-BFGS-B optimisation.
#' @param update_strategy `"online"` (default) uses the current coding vectors
#'   for every row and caps growth at `ceiling(1.5 * m)`, where `m` is the
#'   number of coding vectors before this update. `"umap_dispersion"` uses
#'   the update schedule of the upstream branch at 76c768d, described below.
#'   Choose the strategy separately on each call.
#'
#' @return An updated \code{"song_model"} object with grown codebook
#'   incorporating the new data. `embedding` and `assignments` describe only
#'   `X_new`; `n_input` counts all training rows across updates. With a
#'   retention mode other than `"none"`, `retention_result` holds the
#'   diagnostics of the retention step (losses before and after, optimiser
#'   evaluations and convergence code, temperature, number of protected or
#'   affected coding vectors) and `parameters$retention` the mode.
#' @details
#' `lineage` schema 1.0.0 records a revision, a deterministic SHA-256 model
#' identifier and its parent identifier. Identifiers bind the ordered projection
#' codebook, coordinates, feature contract and revision ancestry, not the full
#' training history or authenticity of a manually modified object.
#' Each update requires reprojection of all earlier observations with the new
#' model before combining coordinates. Earlier input rows are not retained or
#' automatically reprojected. Initial revisions start at 1. Updates to legacy
#' models start a new revision history at 1 with `parent_history` set to
#' `legacy_unversioned` and a parent projection fingerprint. Save the model
#' together with any exported projection to retain its version.
#' Coincident embedding positions reflect prototype assignment; they do not
#' establish cell contact or physical spatial distance.
#'
#' An update continues the core SONG training from the stored coordinates and
#' does not repeat the UMAP dispersion step of [song()]; the returned
#' coordinates are those of the continued training.
#'
#' With `update_strategy = "umap_dispersion"`, neighbour searches use a
#' snapshot of the coding vectors for each chunk (100 rows in the first
#' epoch, 1000 thereafter). The growth threshold uses the squared median
#' distance to the mean of the new data. Growth can start while there are
#' at most `floor(1.5 * m)` vectors and completes the whole round. This
#' allows up to `2 * floor(1.5 * m)` vectors. Graph memory grows quadratically
#' with this count. As with online updates, the limit in [song()] applies
#' only to the initial fit. Both strategies use raw features, append new
#' vectors without recycling slots, and support all four retention modes.
#'
#' @section Layout retention:
#' Training on new data moves existing coding vectors and their coordinates,
#' so earlier observations can change place after an update. The optional
#' retention modes follow the opt-in retention of the upstream branch
#' `UMAP_dispersion` (commits 26b20b7 and 76c768d) and act after the update:
#' \describe{
#'   \item{`"prototypes"`}{The coding vectors and coordinates of the model
#'     before the update are refined towards their previous values, in the
#'     input space and in the embedding, by minimising
#'     `kl_weight * KL + position_weight * position KL` with L-BFGS-B. KL is
#'     the mean Kullback-Leibler divergence between the old and new
#'     neighbourhood distributions (softmax of negative squared distances at
#'     a fixed temperature, the median positive squared distance of the old
#'     layout); position KL is the KL between isotropic Gaussians at the old
#'     and new positions, a scaled squared displacement. No old input rows
#'     are needed. songR never reuses coding-vector slots, so the old coding
#'     vectors keep their indices.}
#'   \item{`"samples"`}{Uses the anchor rows stored by
#'     `song(retention_anchors = )`: each anchor is mapped to its nearest
#'     coding vector after the update, and only the coordinates of those
#'     coding vectors are moved so that the anchors' layout stays close to
#'     their layout after the first fit. Coding vectors are not changed. The
#'     anchors are kept unchanged through later updates.}
#'   \item{`"restore"`}{Sets the coding vectors and coordinates of the model
#'     before the update back to their previous values exactly; new coding
#'     vectors keep their trained values. Upstream reports that this exact
#'     restoration retains old structure as well as the position KL at lower
#'     cost, so it serves as the control condition.}
#' }
#' After a retention step, `assignments` and `embedding` of `X_new` are
#' recomputed with the retained codebook, so they agree with [predict()].
#' Retention trades some fit to the new data for stability of the old layout;
#' it does not make earlier projections reusable without reprojection. The
#' dense KL is quadratic in the number of old coding vectors (or anchors).
#'
#' @export
#' @examples
#' model <- song(as.matrix(iris[1:100, 1:4]), epochs = 5L, seed = 42)
#' model <- update(model, as.matrix(iris[101:150, 1:4]), epochs = 5L)
#'
#' # Keep the old part of the layout in place
#' old <- song(as.matrix(iris[1:100, 1:4]), epochs = 5L, seed = 1,
#'             dispersion = FALSE, verbose = FALSE)
#' new <- update(old, as.matrix(iris[101:150, 1:4]), epochs = 5L,
#'               verbose = FALSE, retention = "prototypes")
#' new$retention_result$output$loss_after
#'
#' @references
#' Senanayake, D. A., Wang, W., Naik, S. H., & Halgamuge, S. (2021).
#' Self-Organizing Nebulous Growths for Robust and Incremental Data
#' Visualization. \emph{IEEE Transactions on Neural Networks and Learning
#' Systems}, 32(10), 4588--4602. \doi{10.1109/TNNLS.2020.3023941}
#'
#' Upstream Python implementation (BSD-3-Clause): SONG, branch
#' `UMAP_dispersion` at commit 76c768d (files `song/retention.py` and
#' `song/song.py`), \url{https://github.com/damithsenanayake/SONG}.
#'
#' SONG as an initialization for UMAP: a preliminary MNIST study. Preprint
#' draft, unpublished and not peer reviewed (revised 24 October 2026; author
#' list not yet confirmed), file `preprint/SONG_initialized_UMAP.md` of the
#' upstream branch `UMAP_dispersion` at commit 76c768d, sections 4.2 to 4.4.
#'
#' @seealso \code{\link{song}}, \code{\link{predict.song_model}}
update.song_model <- function(object, X_new, epochs = 50L,
                              alpha = NULL, verbose = TRUE, ..., feature_manifest = NULL,
                              seed = NULL,
                              retention = c("none", "prototypes", "samples", "restore"),
                              retention_control = NULL, update_strategy = "online") {
  .song_check_model(object, update = TRUE)
  .song_check_lineage(object)
  X_new <- validate_input(X_new)

  if (ncol(X_new) != object$D) {
    cli::cli_abort("New data must have {object$D} columns (got {ncol(X_new)}).")
  }

  if (is.null(alpha)) {
    alpha <- object$parameters$alpha
  }

  .song_check_features(object, X_new, feature_manifest)

  params <- object$parameters
  validate_params(params$d, params$k, params$epsilon, alpha, params$a, params$b,
                  params$spread_factor, params$neg_sample_rate, params$e_min, epochs)
  lr_sigma <- if (is.null(params$lr_sigma)) 5.0 else params$lr_sigma
  .song_check_decay(lr_sigma)
  .song_check_flag(verbose, "verbose")
  .song_check_seed(seed)
  retention <- .song_retention_mode(retention)
  retention_control <- .song_retention_control(retention_control, retention)
  if (retention == "samples") {
    if (is.null(object$retention_anchors)) {
      cli::cli_abort(c(
        "`retention = \"samples\"` needs anchors stored at the initial fit.",
        "i" = "Fit the model with {.code song(..., retention_anchors = 256L)}."
      ))
    }
    .song_check_anchors(object$retention_anchors, object$D, params$d)
  }
  if (retention == "prototypes" && nrow(object$C) < 2L) {
    cli::cli_abort("`retention = \"prototypes\"` needs at least two coding vectors in the model.")
  }
  if (!.song_scalar(params$epochs) || params$epochs < 1 ||
        params$epochs != trunc(params$epochs)) {
    cli::cli_abort("The stored model has an invalid epoch count.", class = "song_error_model")
  }
  epochs <- as.integer(epochs)
  n_new  <- nrow(X_new)

  if (!is.character(update_strategy) || length(update_strategy) != 1L ||
        !update_strategy %in% c("online", "umap_dispersion")) {
    cli::cli_abort('`update_strategy` must be "online" or "umap_dispersion".')
  }
  chunked <- update_strategy == "umap_dispersion"
  target <- nrow(object$C) * 1.5
  max_protos <- if (chunked) floor(target) else ceiling(target)
  # Allow for a complete growth round and native allocation headroom.
  upper_bound <- if (chunked) 2 * max_protos else max_protos
  if (upper_bound > .Machine$integer.max - 500) {
    cli::cli_abort("The updated codebook would exceed the native size limit.")
  }
  max_protos <- as.integer(max_protos)

  # Reconstruct adj with diagonal if needed (backward compat)
  adj_mat <- if (!is.null(object$adj)) {
    object$adj
  } else {
    a <- object$E
    diag(a) <- 1
    a
  }

  if (!is.null(seed)) {
    set.seed(as.integer(seed))
  }

  result <- .song_native(song_update_cpp(
    X_new          = X_new,
    W              = object$C,
    Y              = object$Y,
    adj_in         = adj_mat,
    E_q_in         = object$E_q,
    d_out          = params$d,
    im_neix        = params$k,
    epsilon        = params$epsilon,
    max_its        = epochs,
    lrst           = alpha,
    a_param        = params$a,
    b_param        = params$b,
    spread_factor  = params$spread_factor,
    ns_rate        = params$neg_sample_rate,
    min_strength   = params$e_min,
    max_prototypes = max_protos,
    lr_sigma       = lr_sigma,
    verbose        = verbose,
    seed           = if (!is.null(seed)) as.integer(seed) else -1L,
    chunked        = chunked
  ), scale = max(abs(X_new), abs(object$C)))

  if (retention != "none") {
    result <- .song_apply_retention(result, object, retention, retention_control, X_new)
  }

  total_epochs <- as.double(params$epochs) + epochs
  params$epochs <- if (total_epochs <= .Machine$integer.max) {
    as.integer(total_epochs)
  } else {
    total_epochs
  }
  params$update_seed <- seed
  params$update_strategy <- if (chunked) update_strategy else NULL
  params$retention <- retention
  params$retention_control <- retention_control
  total_input <- as.double(object$n_input) + n_new
  if (total_input <= .Machine$integer.max) total_input <- as.integer(total_input)
  model <- new_song_model(result, params, total_input, object$D,
                          object$feature_contract)
  model$retention_anchors <- object$retention_anchors
  model$retention_result <- result$retention_result
  model$lineage <- .song_model_lineage(model, parent = object)
  model
}

#' Project New Points into a SONG Embedding
#'
#' Maps new data points into an existing SONG embedding by assigning each
#' point to its nearest coding vector and returning that coding vector's
#' embedding coordinates. This does not train or mutate the model.
#' Multiple points assigned to one prototype have identical coordinates; these
#' coordinates are not physical locations or evidence of contact.
#'
#' @param object A trained \code{"song_model"} object.
#' @param newdata Numeric matrix of new data (\code{n_new x D}).
#'   A single observation is accepted as a one-row matrix or data frame.
#' @param ... Ignored.
#' @param feature_manifest The unchanged manifest supplied at training, if any.
#'   Named features must follow training order. See [song()] for the contract.
#'
#' @return A numeric matrix (\code{n_new x d}) of embedding coordinates.
#'
#' @export
#' @examples
#' model <- song(as.matrix(iris[1:120, 1:4]), epochs = 5L, seed = 42)
#' new_coords <- predict(model, newdata = as.matrix(iris[121:150, 1:4]))
#'
#' @references
#' Senanayake, D. A., Wang, W., Naik, S. H., & Halgamuge, S. (2021).
#' Self-Organizing Nebulous Growths for Robust and Incremental Data
#' Visualization. \emph{IEEE Transactions on Neural Networks and Learning
#' Systems}, 32(10), 4588--4602. \doi{10.1109/TNNLS.2020.3023941}
#'
#' @seealso \code{\link{song}}, \code{\link{update.song_model}}
predict.song_model <- function(object, newdata, ..., feature_manifest = NULL) {
  .song_check_model(object)
  newdata <- validate_input(newdata, min_rows = 1L)

  if (ncol(newdata) != object$D) {
    cli::cli_abort("newdata must have {object$D} columns (got {ncol(newdata)}).")
  }

  .song_check_features(object, newdata, feature_manifest)

  # Find nearest coding vector for each new point
  nn_idx <- batch_knn_search_cpp(newdata, object$C, 1L)

  # Map to embedding coordinates (nn_idx is 0-indexed from C++)
  object$Y[nn_idx[, 1] + 1L, , drop = FALSE]
}
