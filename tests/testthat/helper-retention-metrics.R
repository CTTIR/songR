# Layout-retention metrics, the R twins of metrics() in
# fixtures/reference/umap_dispersion_76c768d/gen_fixtures_76c768d.py, which
# follow the upstream SONG reports at 76c768d (reports/song_prototype_kl_seeds.py,
# song_increment_mnist.py, song_rehearsal_optimization.py).
# adapted: brute-force neighbours with a stable order (ties by row number) and
# majority votes with ties to the smallest label; the Procrustes alignment uses
# all old points (upstream: a 1000-point subsample of larger data).

retention_sq <- function(P, x) {
  out <- 0
  for (j in seq_len(ncol(P))) out <- out + (P[, j] - x[j])^2
  out
}

retention_knn_probe <- function(coords, labels, train) {
  tr <- which(train)
  te <- which(!train)
  classes <- sort(unique(labels))
  correct <- vapply(te, function(i) {
    nn <- tr[order(retention_sq(coords[tr, , drop = FALSE], coords[i, ]),
                   method = "radix")[1:5]]
    counts <- tabulate(match(labels[nn], classes), length(classes))
    classes[which.max(counts)] == labels[i]
  }, logical(1))
  mean(correct)
}

retention_align <- function(before, after) {
  Ac <- colMeans(before)
  Bc <- colMeans(after)
  A0 <- sweep(before, 2, Ac)
  B0 <- sweep(after, 2, Bc)
  s <- svd(crossprod(B0, A0))
  sweep(B0 %*% (s$u %*% t(s$v)) * (sum(s$d) / sum(B0^2)), 2, Ac, "+")
}

retention_drift <- function(before, aligned, labels) {
  classes <- sort(unique(labels))
  centre <- function(P) {
    t(vapply(classes, function(k) colMeans(P[labels == k, , drop = FALSE]), numeric(ncol(P))))
  }
  spread <- sqrt(mean(rowSums(sweep(before, 2, colMeans(before))^2)))
  sqrt(mean(rowSums((centre(aligned) - centre(before))^2))) / spread
}

retention_overlap15 <- function(before, after) {
  nn <- function(Y) {
    lapply(seq_len(nrow(Y)), function(i) order(retention_sq(Y, Y[i, ]), method = "radix")[2:16])
  }
  a <- nn(before)
  b <- nn(after)
  mean(mapply(function(u, v) length(intersect(u, v)) / 15, a, b))
}

retention_log_softmax <- function(L) {
  m <- apply(L, 1L, max)
  L - (m + log(rowSums(exp(L - m))))
}

retention_anchor_kl <- function(before, aligned) {
  sq <- function(P) {
    D <- vapply(seq_len(nrow(P)), function(i) retention_sq(P, P[i, ]), numeric(nrow(P)))
    diag(D) <- Inf
    D
  }
  D0 <- sq(before)
  tau <- stats::median(D0[is.finite(D0) & D0 > 0])
  logP0 <- retention_log_softmax(-D0 / tau)
  logP1 <- retention_log_softmax(-sq(aligned) / tau)
  P0 <- exp(logP0)
  mask <- P0 > 0
  sum(P0[mask] * (logP0[mask] - logP1[mask])) / nrow(P0)
}

retention_metrics <- function(before, after, labels, train) {
  aligned <- retention_align(before, after)
  c(acc_before = retention_knn_probe(before, labels, train),
    acc_after = retention_knn_probe(after, labels, train),
    drift = retention_drift(before, aligned, labels),
    overlap15 = retention_overlap15(before, after),
    anchor_kl = retention_anchor_kl(before, aligned))
}
