// [[Rcpp::depends(RcppArmadillo)]]
#include <RcppArmadillo.h>

// Index of the row of C nearest to x (squared Euclidean distance), 0-indexed.
//
// The distances are computed exactly as in the full search below (arma::dot
// of the same difference vector, here held in a preallocated buffer), and a
// single argmin pass replaces the full sort. When the minimum is attained more
// than once, or a distance is NaN, the original sort_index() path decides, so
// indices and tie-breaks are identical to the full search by construction.
// (Upstream SONG 63b43ba/00fa006 reports a faster exact nearest-prototype
// search with identical assignments; this is songR's own variant.)
static arma::uword nearest_row(const arma::rowvec& x, const arma::mat& C,
                               arma::vec& dists, arma::rowvec& diff) {
  const arma::uword n = C.n_rows;
  double best = 0.0;
  arma::uword best_i = 0;
  bool ambiguous = false;
  for (arma::uword i = 0; i < n; i++) {
    diff = x - C.row(i);
    const double d = arma::dot(diff, diff);
    dists(i) = d;
    if (d != d) {
      ambiguous = true;  // NaN: let sort_index() report it as before
    } else if (i == 0 || d < best) {
      best = d;
      best_i = i;
    } else if (d == best) {
      ambiguous = true;
    }
  }
  if (ambiguous || n == 0) {
    arma::uvec order = arma::sort_index(dists);
    return order(0);
  }
  return best_i;
}

// Brute-force k-nearest neighbor search among coding vectors
// Returns 0-indexed indices of k nearest rows in C to query point x
// [[Rcpp::export]]
arma::uvec knn_search_cpp(const arma::rowvec& x, const arma::mat& C, int k) {
  int n = C.n_rows;
  if (k > n) k = n;

  if (k == 1) {
    arma::vec dists(n);
    arma::rowvec diff(x.n_elem);
    arma::uvec out(1);
    out(0) = nearest_row(x, C, dists, diff);
    return out;
  }

  arma::vec dists(n);
  for (int i = 0; i < n; i++) {
    arma::rowvec diff = x - C.row(i);
    dists(i) = arma::dot(diff, diff);
  }

  // Get indices of k smallest distances
  arma::uvec sorted_idx = arma::sort_index(dists);
  return sorted_idx.head(k);
}

// Batch k-NN: for each row of X, find k nearest rows in C
// Returns n_X x k matrix of 0-indexed indices
// [[Rcpp::export]]
arma::umat batch_knn_search_cpp(const arma::mat& X, const arma::mat& C, int k) {
  int n = X.n_rows;
  int nc = C.n_rows;
  if (k > nc) k = nc;

  arma::umat result(n, k);
  if (k == 1) {
    arma::vec dists(nc);
    arma::rowvec x(X.n_cols);
    arma::rowvec diff(X.n_cols);
    for (int i = 0; i < n; i++) {
      x = X.row(i);
      result(i, 0) = nearest_row(x, C, dists, diff);
    }
    return result;
  }
  for (int i = 0; i < n; i++) {
    arma::vec dists(nc);
    for (int j = 0; j < nc; j++) {
      arma::rowvec diff = X.row(i) - C.row(j);
      dists(j) = arma::dot(diff, diff);
    }
    arma::uvec sorted_idx = arma::sort_index(dists);
    result.row(i) = sorted_idx.head(k).t();
  }
  return result;
}

// Reference full-sort nearest search (k = 1), kept for the equality tests of
// the argmin path above.
// [[Rcpp::export]]
arma::uvec nearest_sorted_cpp(const arma::mat& X, const arma::mat& C) {
  int n = X.n_rows;
  int nc = C.n_rows;
  arma::uvec result(n);
  for (int i = 0; i < n; i++) {
    arma::vec dists(nc);
    for (int j = 0; j < nc; j++) {
      arma::rowvec diff = X.row(i) - C.row(j);
      dists(j) = arma::dot(diff, diff);
    }
    arma::uvec sorted_idx = arma::sort_index(dists);
    result(i) = sorted_idx(0);
  }
  return result;
}
