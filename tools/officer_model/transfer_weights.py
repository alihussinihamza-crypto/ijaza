"""ينقل أوزان هيكل شخصية المرور الحالية (في وضع الوقوف) إلى المجسّم الجديد المخفَّف."""
import sys, numpy as np
from scipy.spatial import cKDTree
from scipy.sparse import coo_matrix
from scipy.sparse.csgraph import connected_components

D = sys.argv[1]
R = np.fromfile(D + '/rig/posed.bin', dtype=np.float32).reshape(-1, 3).astype(np.float64)
RB = np.fromfile(D + '/rig/bones.bin', dtype=np.int32).reshape(-1, 4)
RW = np.fromfile(D + '/rig/weights.bin', dtype=np.float32).reshape(-1, 4).astype(np.float64)
names = open(D + '/rig/names.txt').read().split('\n')
NB = len(names)
v = np.load(D + '/low_v.npy').astype(np.float64)
f = np.load(D + '/low_f.npy')
wuv = np.load(D + '/low_wuv.npy')
T = np.stack([v[:, 0], v[:, 2], -v[:, 1]], axis=1)
T *= (R[:, 1].max() - R[:, 1].min()) / (T[:, 1].max() - T[:, 1].min())
T[:, 1] += R[:, 1].min() - T[:, 1].min()
# الجذع فوق الجذع: منتصف العرض والعمق في حزام الصدر.
band_r = (R[:, 1] > 1.0) & (R[:, 1] < 1.3) & (np.abs(R[:, 0]) < 0.15)
band_t = (T[:, 1] > 1.0) & (T[:, 1] < 1.3) & (np.abs(T[:, 0]) < 0.15)
T[:, 0] += 0.5 * (R[band_r, 0].min() + R[band_r, 0].max()) - 0.5 * (T[band_t, 0].min() + T[band_t, 0].max())
T[:, 2] += 0.5 * (R[band_r, 2].min() + R[band_r, 2].max()) - 0.5 * (T[band_t, 2].min() + T[band_t, 2].max())
N = len(T)

# جوار الشبكة.
edges = np.concatenate([f[:, [0, 1]], f[:, [1, 2]], f[:, [2, 0]]])
edges = np.concatenate([edges, edges[:, ::-1]])
A = coo_matrix((np.ones(len(edges)), (edges[:, 0], edges[:, 1])), shape=(N, N)).tocsr()
A.data[:] = 1.0

# الذراعان في المجسّم المولَّد ملتصقتان بالجسم عند الكف (على الفخذ) وعند أعلى الكم، ومنفصلتان في الوسط.
# نبدأ من الجزء المنفصل (بين 1.0 و 1.15) ونمدّه على الشبكة إلى الأسفل والأعلى ما دام خارج خط الجنب،
# ثم نحذف المثلثات التي تصل الكف والساعد بالجسم (وإلا امتدّت غشاءً حين ترتفع اليد).
ARM_LOW, ARM_TOP, WEB_TOP, SIDE_X = 0.60, 1.33, 1.33, 0.20
band = np.nonzero((T[:, 1] > 1.0) & (T[:, 1] < 1.15))[0]
count, labels = connected_components(A[band][:, band], directed=False)
parts = {}
for c in range(count):
    members = band[labels == c]
    if len(members) > 60 and abs(T[members, 0].mean()) > 0.2:
        parts['L' if T[members, 0].mean() > 0 else 'R'] = members
if len(parts) != 2:
    sys.exit('no free stretch of arm found between 1.0 and 1.15')
best_top = ARM_TOP
for side in list(parts):
    sign = 1.0 if side == 'L' else -1.0
    allowed = (T[:, 0] * sign > SIDE_X) & (T[:, 1] > ARM_LOW) & (T[:, 1] < ARM_TOP)
    idx = np.nonzero(allowed)[0]
    count, labels = connected_components(A[idx][:, idx], directed=False)
    seed_label = np.bincount(labels[np.isin(idx, parts[side])]).argmax()
    parts[side] = idx[labels == seed_label]
arm_of = np.zeros(N, dtype=np.int8)
arm_of[parts['L']] = 1
arm_of[parts['R']] = 2
face_arm = arm_of[f]
bridging = (face_arm.max(1) > 0) & (face_arm.min(1) == 0) & (T[f][:, :, 1].max(1) < WEB_TOP)
print('arm vertices', {k: len(m) for k, m in parts.items()}, 'web triangles removed', int(bridging.sum()))
f = f[~bridging]
wuv = wuv.reshape(-1, 3, 2)[~bridging].reshape(-1, 2)
edges = np.concatenate([f[:, [0, 1]], f[:, [1, 2]], f[:, [2, 0]]])
edges = np.concatenate([edges, edges[:, ::-1]])
A = coo_matrix((np.ones(len(edges)), (edges[:, 0], edges[:, 1])), shape=(N, N)).tocsr()
A.data[:] = 1.0

dominant = RB[np.arange(len(R)), RW.argmax(1)]
dom_name = np.array([names[b] for b in dominant])
is_lower_arm = np.array([any(k in n for k in ('Forearm', 'Hand', 'Finger')) for n in dom_name])
is_upper_arm = np.array(['UpperArm' in n for n in dom_name])
side_of = np.array(['L' if ' L ' in n else ('R' if ' R ' in n else '') for n in dom_name])

Wr = np.zeros((len(R), NB))
for k in range(4):
    np.add.at(Wr, (np.arange(len(R)), RB[:, k]), RW[:, k])

def blend(points, candidates, k=4):
    tree = cKDTree(R[candidates])
    dist, near = tree.query(points, k=k)
    w = 1.0 / np.maximum(dist, 1e-4) ** 2
    w /= w.sum(1, keepdims=True)
    return np.einsum('nk,nkb->nb', w, Wr[candidates][near])

W = np.zeros((N, NB))
arm_mask = np.zeros(N, dtype=bool)
for side, members in parts.items():
    arm_mask[members] = True
    cand = np.nonzero((side_of == side) & (is_lower_arm | is_upper_arm))[0]
    pts = T[members].copy()
    # الذراع الجديدة فوق الذراع الحالية: منتصف العرض والعمق عند الساعد.
    low_t = pts[:, 1] < 1.05
    low_r = R[cand][:, 1] < 1.05
    pts[:, 0] += R[cand][low_r, 0].mean() - pts[low_t, 0].mean()
    pts[:, 2] += R[cand][low_r, 2].mean() - pts[low_t, 2].mean()
    pts[:, 1] += R[cand][:, 1].min() - pts[:, 1].min()
    W[members] = blend(pts, cand)
body = np.nonzero(~arm_mask)[0]
body_cand = ~is_lower_arm & ~(is_upper_arm & (R[:, 1] < best_top - 0.02))
for sign, name in ((1, 'L'), (-1, 'R'), (0, '')):
    if sign == 0:
        pick = body[T[body, 1] >= 0.86]
        cand = np.nonzero(body_cand)[0]
    else:
        pick = body[(T[body, 1] < 0.86) & (np.sign(T[body, 0]) == sign)]
        cand = np.nonzero(body_cand & (np.sign(R[:, 0]) == sign) & (R[:, 1] < 0.95))[0]
    if len(pick):
        W[pick] = blend(T[pick], cand)
# من وقع على خط الوسط تماماً تحت الحوض.
left = body[(T[body, 1] < 0.86) & (T[body, 0] == 0)]
if len(left):
    W[left] = blend(T[left], np.nonzero(body_cand)[0])

# تنعيم الأوزان على الشبكة: يذيب الحدّ بين الذراع والكتف وضجيج النقل.
degree = np.asarray(A.sum(1)).ravel()
for _ in range(10):
    W = 0.5 * W + 0.5 * (A @ W) / np.maximum(degree, 1)[:, None]
order = np.argsort(-W, axis=1)[:, :4]
top = np.take_along_axis(W, order, axis=1)
top /= top.sum(1, keepdims=True)

# رأس لكل (موضع، إحداثي خامة).
corner_v = f.reshape(-1)
keys = np.concatenate([corner_v[:, None].astype(np.float64), np.round(wuv, 5)], axis=1)
uniq, inverse = np.unique(keys, axis=0, return_inverse=True)
src = uniq[:, 0].astype(np.int64)
out = D + '/rigged'
import os
os.makedirs(out, exist_ok=True)
T[src].astype(np.float32).tofile(out + '/v.bin')
uniq[:, 1:3].astype(np.float32).tofile(out + '/uv.bin')
inverse.astype(np.int32).tofile(out + '/i.bin')
order[src].astype(np.int32).tofile(out + '/bones.bin')
top[src].astype(np.float32).tofile(out + '/weights.bin')
used = sorted(set(order[src].reshape(-1).tolist()))
print('vertices', len(src), 'triangles', len(f), 'bones used', len(used))
heavy = np.bincount(order[:, 0], minlength=NB)
print('dominant bones:', ', '.join('%s=%d' % (names[b].replace('Bip01 ', ''), heavy[b]) for b in np.argsort(-heavy)[:24]))
