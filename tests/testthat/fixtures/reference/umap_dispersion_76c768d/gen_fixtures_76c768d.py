"""Golden fixtures for songR against upstream SONG branch UMAP_dispersion 76c768d.

Upstream: the SONG Python repository named in inst/COPYRIGHTS (BSD-3-Clause),
branch UMAP_dispersion at 76c768d2d1cd08b9f9d4407c6c19af1f9a1bd81c; the exact-difference
temperature of 26b20b7 is read from the same clone with `git show`.
Environment: see ../REFERENCE_ENV.md ("UMAP_dispersion 76c768d").

Run from the songR root with the reference interpreter:
  NUMBA_NUM_THREADS=1 OMP_NUM_THREADS=1 OPENBLAS_NUM_THREADS=1 \\
    python tests/testthat/fixtures/reference/umap_dispersion_76c768d/gen_fixtures_76c768d.py \\
      .archive/SONG-umap-76c768d .archive/SONG-upstream

Writes (all small, synthetic or derived from the committed blobs fixture):
  Tier A  tierA_inputs.csv, tierA_values.csv, tierA_gradients.csv
          tierA_metric_inputs.csv, tierA_metric_values.csv
  Tier B  tierB_incremental_split.csv, tierB_incremental_metrics.csv
"""
import os, sys, subprocess, csv, json
from copy import deepcopy
os.environ.setdefault("NUMBA_NUM_THREADS", "1")
os.environ.setdefault("OMP_NUM_THREADS", "1")
os.environ.setdefault("OPENBLAS_NUM_THREADS", "1")
import numpy as np
import numba
numba.config.THREADING_LAYER = "workqueue"
from scipy.special import logsumexp

UPSTREAM, REPO = sys.argv[1], sys.argv[2]
sys.path.insert(0, UPSTREAM)
from song.song import SONG
from song.retention import neighborhood_temperature, position_kl_loss_and_grad

head = subprocess.run(["git", "-C", UPSTREAM, "rev-parse", "HEAD"], capture_output=True,
                      text=True, check=True).stdout.strip()
assert head == "76c768d2d1cd08b9f9d4407c6c19af1f9a1bd81c", head
ns = {}
exec(subprocess.run(["git", "-C", REPO, "show", "26b20b7:song/retention.py"],
                    capture_output=True, text=True, check=True).stdout, ns)
temperature_26b20b7 = ns["neighborhood_temperature"]   # explicit differences

OUT = "tests/testthat/fixtures/reference/umap_dispersion_76c768d"
FMT = "%.17g"


def write_rows(path, header, rows):
    with open(path, "w", newline="") as f:
        w = csv.writer(f)
        w.writerow(header)
        for r in rows:
            w.writerow([FMT % v if isinstance(v, float) else v for v in r])


# ---------------- Tier A: retention objective ----------------
rng = np.random.default_rng(76)
cases = {}
ref2 = rng.normal(size=(12, 2)) * 2.0
cases["plane"] = (ref2, ref2 + rng.normal(scale=0.4, size=ref2.shape))
ref3 = rng.normal(size=(9, 3))
cases["space"] = (ref3, ref3 + rng.normal(scale=0.3, size=ref3.shape))
# exact ties: anchors that share prototypes ("samples" mode)
proto = rng.normal(size=(6, 2)) * 3.0
ties_ref = proto[np.array([0, 0, 1, 2, 2, 2, 3, 4, 4, 5])]
cases["ties"] = (ties_ref, ties_ref + rng.normal(scale=0.2, size=ties_ref.shape))

input_rows, value_rows, grad_rows = [], [], []
combos = [(1.0, 0.0), (0.0, 1.0), (0.7, 0.3), (1.0, 1.0)]
for name, (ref, cur) in cases.items():
    for role, mat in (("reference", ref), ("current", cur)):
        for i in range(mat.shape[0]):
            for j in range(mat.shape[1]):
                input_rows.append([name, role, i + 1, j + 1, float(mat[i, j])])
    t76 = neighborhood_temperature(ref)
    t_exact = temperature_26b20b7(ref)
    for c, (wk, wp) in enumerate(combos, start=1):
        # songR follows the exact temperature at ties (see PARITY.md); both are recorded.
        t = t_exact
        loss, grad, kl, pkl = position_kl_loss_and_grad(cur, ref, t, wk, wp)
        value_rows.append([name, c, wk, wp, float(t76), float(t_exact), float(loss), float(kl), float(pkl)])
        for i in range(grad.shape[0]):
            for j in range(grad.shape[1]):
                grad_rows.append([name, c, i + 1, j + 1, float(grad[i, j])])
write_rows(f"{OUT}/tierA_inputs.csv", ["case", "role", "row", "col", "value"], input_rows)
write_rows(f"{OUT}/tierA_values.csv",
           ["case", "combo", "kl_weight", "position_weight", "temperature_76c768d",
            "temperature_exact", "loss", "kl", "position_kl"], value_rows)
write_rows(f"{OUT}/tierA_gradients.csv", ["case", "combo", "row", "col", "value"], grad_rows)
print("Tier A retention OK", flush=True)


# ---------------- metrics (upstream reports 1bdd3ab / 76c768d) ----------------
def knn_probe(coords, labels, train):
    """5-NN label probe, as KNeighborsClassifier(n_neighbors=5) with uniform
    votes (ties -> smallest label); brute-force distances, stable order."""
    tr = np.where(train)[0]; te = np.where(~train)[0]
    correct = 0
    for i in te:
        d = np.sum((coords[tr] - coords[i]) ** 2, axis=1)
        nn = tr[np.argsort(d, kind="stable")[:5]]
        vals, counts = np.unique(labels[nn], return_counts=True)
        correct += vals[np.argmax(counts)] == labels[i]
    return correct / len(te)


def align_drift(before, after, labels):
    # reports/song_prototype_kl_seeds.py: Procrustes alignment on old points,
    # RMS class-centroid movement normalised by the initial RMS spread.
    A = before.astype(np.float64); Ac = A.mean(axis=0)
    B = after.astype(np.float64); Bc = B.mean(axis=0)
    u, s, vt = np.linalg.svd((B - Bc).T @ (A - Ac), full_matrices=False)
    aligned = (B - Bc) @ (u @ vt) * (s.sum() / np.sum((B - Bc) ** 2)) + Ac
    classes = np.unique(labels)
    c0 = np.stack([A[labels == c].mean(axis=0) for c in classes])
    c1 = np.stack([aligned[labels == c].mean(axis=0) for c in classes])
    spread = np.sqrt(np.mean(np.sum((A - Ac) ** 2, axis=1)))
    return float(np.sqrt(np.mean(np.sum((c1 - c0) ** 2, axis=1))) / spread), aligned


def overlap15(before, after):
    # reports/song_increment_mnist.py retention(): 16 nearest, first dropped.
    def nn(Y):
        out = []
        for i in range(len(Y)):
            d = np.sum((Y - Y[i]) ** 2, axis=1)
            out.append(np.argsort(d, kind="stable")[:16][1:])
        return out
    a, b = nn(before), nn(after)
    return float(np.mean([len(set(u) & set(v)) / 15 for u, v in zip(a, b)]))


def anchor_kl(before, aligned):
    # reports/song_rehearsal_optimization.py metrics(): exact differences.
    D0 = np.sum((before[:, None, :] - before[None, :, :]) ** 2, axis=2)
    np.fill_diagonal(D0, np.inf)
    tau = float(np.median(D0[np.isfinite(D0) & (D0 > 0)]))
    L0 = -D0 / tau; logP0 = L0 - logsumexp(L0, axis=1, keepdims=True); P0 = np.exp(logP0)
    D1 = np.sum((aligned[:, None, :] - aligned[None, :, :]) ** 2, axis=2)
    np.fill_diagonal(D1, np.inf)
    L1 = -D1 / tau; logP1 = L1 - logsumexp(L1, axis=1, keepdims=True)
    mask = P0 > 0
    return float(np.sum(P0[mask] * (logP0[mask] - logP1[mask])) / len(P0))


def metrics(before, after, labels, train):
    drift, aligned = align_drift(before, after, labels)
    return dict(acc_before=knn_probe(before, labels, train), acc_after=knn_probe(after, labels, train),
                drift=drift, overlap15=overlap15(before, after), anchor_kl=anchor_kl(before, aligned))


# Tier A for the metric code itself (tie-free synthetic coordinates).
mrng = np.random.default_rng(1001)
lab = np.repeat(np.arange(3), 20)
bef = mrng.normal(size=(60, 2)) + lab[:, None] * 2.5
aft = bef @ np.array([[0.8, -0.6], [0.6, 0.8]]) * 1.3 + mrng.normal(scale=0.5, size=bef.shape) + 4.0
train = np.zeros(60, dtype=bool); train[mrng.permutation(60)[:45]] = True
write_rows(f"{OUT}/tierA_metric_inputs.csv", ["before_1", "before_2", "after_1", "after_2", "label", "train"],
           [[float(bef[i, 0]), float(bef[i, 1]), float(aft[i, 0]), float(aft[i, 1]), int(lab[i]), int(train[i])]
            for i in range(60)])
mv = metrics(bef, aft, lab, train)
write_rows(f"{OUT}/tierA_metric_values.csv", list(mv.keys()), [[float(v) for v in mv.values()]])
print("Tier A metrics OK", mv, flush=True)

# ---------------- Tier B: incremental retention on the shared blobs ----------------
FX = "tests/testthat/fixtures/reference"
X = np.loadtxt(f"{FX}/tierB_blobs_X.csv", delimiter=",").astype(np.float32)
y = np.loadtxt(f"{FX}/tierB_blobs_y.csv", dtype=np.int64)
old = y < 4
X_old, X_new, y_old = X[old], X[~old], y[old]
srng = np.random.default_rng(4)
train = np.zeros(len(X_old), dtype=bool)
for c in np.unique(y_old):                      # stratified 80/20 split
    idx = np.where(y_old == c)[0]
    train[srng.permutation(idx)[: int(round(0.8 * len(idx)))]] = True
write_rows(f"{OUT}/tierB_incremental_split.csv", ["train"], [[int(t)] for t in train])

SONG(so_steps=2, final_vector_count=16, dispersion_method='none').fit_transform(X_old[:80])  # JIT warm-up
rows = []
for seed in [1, 2, 3, 4, 5]:
    base = SONG(n_components=2, n_neighbors=1, epsilon=0.9, spread_factor=0.5, so_steps=30,
                a=1.577, b=0.895, random_seed=seed, dispersion_method='none',
                retention_kl_weight=1.0, retention_position_weight=1.0,
                retention_anchor_count=128, retention_maxiter=30)
    base.fit(X_old)
    before = base.transform(X_old).astype(np.float64)
    n_old = len(base.W)
    W0, Y0 = base.W.copy(), base.Y.copy()
    for mode in ["none", "prototypes", "restore", "samples"]:
        model = deepcopy(base)
        if mode == "none":
            model.retention_kl_weight = model.retention_position_weight = 0.0
        elif mode == "prototypes":
            model.retention_source = "prototypes"
        elif mode == "restore":
            model.retention_source = "prototypes"
            model.retention_kl_weight = model.retention_position_weight = 0.0
        model.fit(X_new)
        if mode == "restore":   # reports/song_prototype_kl_seeds.py control
            model.W[:n_old] = W0
            model.Y[:n_old] = Y0
        after = model.transform(X_old).astype(np.float64)
        m = metrics(before, after, y_old, train)
        rows.append([seed, mode, n_old, len(model.W)] + [float(v) for v in m.values()])
        print(seed, mode, n_old, len(model.W), m, flush=True)
write_rows(f"{OUT}/tierB_incremental_metrics.csv",
           ["seed", "mode", "n_prototypes_old", "n_prototypes_after", "acc_before", "acc_after",
            "drift", "overlap15", "anchor_kl"], rows)
print("FIXTURES 76c768d OK", flush=True)
