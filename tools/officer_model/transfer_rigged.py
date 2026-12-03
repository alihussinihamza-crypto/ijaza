"""يجلد مجسّماً بلا هيكل (GLB من Tripo بوضعية T) على هيكل رجل المرور الحالي (Mixamo) فتعمل عليه حركاته المخبوزة.

    python3 tools/officer_model/transfer_rigged.py <مجلد العمل> <model.glb غير مضغوط>

يقرأ <مجلد>/src/ (dump_rig_source.gd): الهيكل في الراحة (وضعية A) والشبكة القديمة وأوزانها.
1. يضع المجسّم في فضاء الهيكل (القدمان على y = 0، والجذع فوق الجذع).
2. وضعية الربط: الهيكل في أول إطار من «الوقوف»، وعظام الذراعين مُدارة حتى تقع على خط وسطهما في المجسّم (وضعية T).
   أطوال العظام لا تتغير، فالحركات المخبوزة (دوران محلي مطلق) تبقى صحيحة.
3. الشبكة القديمة تُحرَّك إلى الوضعية نفسها، وتُنقل أوزانها إلى أقرب نقاطها من المجسّم، مقيَّدة بالجهة
   (ذراع يسرى من الذراع اليسرى فقط، وهكذا) حتى لا يلتصق كف بفخذ، ثم تُنعَّم على الشبكة.
يكتب <مجلد>/rigged/: v n uv i bones weights (للرؤوس) و bind.bin (معكوس وضعية الربط لكل عظمة).
"""
import os, sys
import numpy as np
from scipy.spatial import cKDTree
from scipy.sparse import coo_matrix

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from glb_mesh import read_glb  # noqa: E402

D, GLB = sys.argv[1], sys.argv[2]
S = D + '/src/'
names = open(S + 'names.txt').read().split('\n')
NB = len(names)
parents = np.fromfile(S + 'parents.bin', np.int32)
rest_raw = np.fromfile(S + 'rest.bin', np.float32).reshape(-1, 12).astype(np.float64)
R = np.fromfile(S + 'v.bin', np.float32).reshape(-1, 3).astype(np.float64)
RB = np.fromfile(S + 'bones.bin', np.int32).reshape(-1, 4)
RW = np.fromfile(S + 'weights.bin', np.float32).reshape(-1, 4).astype(np.float64)


def mat(row):
    m = np.eye(4)
    m[:3, 0], m[:3, 1], m[:3, 2], m[:3, 3] = row[0:3], row[3:6], row[6:9], row[9:12]
    return m


rest = np.array([mat(r) for r in rest_raw])
idle = np.array([mat(r) for r in np.fromfile(S + 'idle.bin', np.float32).reshape(-1, 12).astype(np.float64)])
bone = {n: i for i, n in enumerate(names)}
P = 'mixamorig_'

v, nrm, uv, f = read_glb(GLB)
v = v.copy()
v[:, 1] -= v[:, 1].min() - R[:, 1].min()
# الجذع فوق الجذع: منتصف العرض والعمق في حزام الصدر (بلا ذراعين).
band_r = (R[:, 1] > 0.55) & (R[:, 1] < 0.68) & (np.abs(R[:, 2]) < 0.09)
band_n = (v[:, 1] > 0.55) & (v[:, 1] < 0.68) & (np.abs(v[:, 2]) < 0.09)
for axis in (0, 2):
    v[:, axis] += np.median(R[band_r, axis]) - np.median(v[band_n, axis])
print('model in skeleton space', v.min(0).round(3), v.max(0).round(3))
# الأمام عند +X في فضاء الهيكل: أصابع القدمين تبرز إلى الأمام.
feet = v[v[:, 1] < v[:, 1].min() + 0.02]
if feet[:, 0].max() < -feet[:, 0].min():
    sys.exit('model faces -X: turn it before rigging')
# اليسار عند -Z: عظام Left في الهيكل.
if rest[bone[P + 'LeftArm'], 2, 3] > 0:
    sys.exit('unexpected skeleton: LeftArm is not on -Z')

arm_y = np.median(v[np.abs(v[:, 2]) > 0.2, 1]) if (np.abs(v[:, 2]) > 0.2).any() else None
if arm_y is None or arm_y < 0.6:
    sys.exit('no T-pose arms found (vertices beyond |z| 0.2 at shoulder height)')


def centre(mask):
    pts = v[mask]
    if len(pts) < 8:
        return None
    return 0.5 * (pts.min(0) + pts.max(0))


def arm_centre(side, z):
    return centre((np.abs(v[:, 2] - z) < 0.008) & (v[:, 1] > 0.6) & (np.sign(v[:, 2]) == side))


def arc(a, b):
    a = a / np.linalg.norm(a)
    b = b / np.linalg.norm(b)
    c = np.cross(a, b)
    s, d = np.linalg.norm(c), np.dot(a, b)
    if s < 1e-8:
        return np.eye(3)
    k = c / s
    K = np.array([[0, -k[2], k[1]], [k[2], 0, -k[0]], [-k[1], k[0], 0]])
    return np.eye(3) + s * K + (1 - d) * K @ K


order = []
pending = list(range(NB))
while pending:
    rest_p = []
    for b in pending:
        (order if parents[b] < 0 or parents[b] in order else rest_p).append(b)
    pending = rest_p
# أساس وضعية الربط هو أول إطار من «الوقوف» لا راحة الهيكل: حين يقف رجل المرور (أكثر ما يُرى) تكون عظامه
# حيث رُبطت تماماً فيظهر المجسّم كما صُنع، قدماه مسطّحتان على الأرض وجذعه مستقيم. الذراعان وحدهما تُدار إلى وضعية T.
local = np.array([idle[b] if parents[b] < 0 else np.linalg.inv(idle[parents[b]]) @ idle[b] for b in range(NB)])


# الأهداف: لكل عظمة طرف، أين يجب أن يقع ابنها في المجسّم.
def targets(G):
    out = {}
    for side, s in (('Left', -1.0), ('Right', 1.0)):
        shoulder = G[bone[P + side + 'Arm']][:3, 3]
        upper = np.linalg.norm(local[bone[P + side + 'ForeArm']][:3, 3])
        fore = np.linalg.norm(local[bone[P + side + 'Hand']][:3, 3])
        elbow_z = shoulder[2] + s * upper
        wrist_z = elbow_z + s * fore
        elbow = arm_centre(s, elbow_z)
        wrist = arm_centre(s, wrist_z)
        tip = arm_centre(s, s * (np.abs(v[:, 2]).max() - 0.02))
        if elbow is None or wrist is None or tip is None:
            sys.exit('arm %s not found in model' % side)
        out[side + 'Arm'] = (side + 'ForeArm', elbow)
        out[side + 'ForeArm'] = (side + 'Hand', wrist)
        out[side + 'Hand'] = (side + 'HandMiddle1', tip)
    return out


def pose(turns):
    G = np.zeros((NB, 4, 4))
    for b in order:
        G[b] = local[b] if parents[b] < 0 else G[parents[b]] @ local[b]
        if names[b] in turns:
            G[b][:3, :3] = turns[names[b]] @ G[b][:3, :3]
    return G


# دورتان: الهدف يتبع موضع الكتف والورك بعد الدوران (يتحركان قليلاً بتحريك ما فوقهما).
turns = {}
for _ in range(3):
    G = pose(turns)
    for key, (child, target) in targets(G).items():
        b = bone[P + key]
        c = bone[P + child]
        here = G[b][:3, 3]
        now = G[c][:3, 3] - here
        want = target - here
        turns[P + key] = arc(now, want) @ turns.get(P + key, np.eye(3))
        G = pose(turns)
G = pose(turns)
for key in ('LeftArm', 'LeftForeArm', 'LeftHand', 'LeftUpLeg', 'LeftLeg', 'LeftFoot', 'RightArm', 'RightForeArm', 'RightHand', 'RightUpLeg', 'RightLeg'):
    print('bind %-13s at %s' % (key, G[bone[P + key]][:3, 3].round(3)))

# الشبكة القديمة في وضعية الربط.
skin = np.einsum('bij,bjk->bik', G, np.linalg.inv(rest))
Rh = np.concatenate([R, np.ones((len(R), 1))], 1)
RT = np.zeros_like(R)
for k in range(4):
    RT += RW[:, k:k + 1] * np.einsum('nij,nj->ni', skin[RB[:, k]], Rh)[:, :3]

Wr = np.zeros((len(R), NB))
for k in range(4):
    np.add.at(Wr, (np.arange(len(R)), RB[:, k]), RW[:, k])


def group(name):
    n = name.replace(P, '')
    side = 'L' if n.startswith('Left') else ('R' if n.startswith('Right') else '')
    if any(k in n for k in ('Arm', 'Hand')):
        return side + 'arm'
    if any(k in n for k in ('UpLeg', 'Leg', 'Foot', 'Toe')):
        return side + 'leg'
    return 'body'


bone_group = np.array([group(n) for n in names])
src_group = bone_group[RB[np.arange(len(R)), RW.argmax(1)]]

# منطقة كل رأس في المجسّم: الذراعان أبعد من الكتفين، والساقان تحت الحوض، والباقي جسم.
hips_y = G[bone[P + 'Hips']][1, 3]
region = np.full(len(v), 'body', dtype=object)
for side, s in (('L', -1.0), ('R', 1.0)):
    shoulder_z = abs(G[bone[P + ('Left' if side == 'L' else 'Right') + 'Arm']][2, 3])
    region[(v[:, 2] * s > shoulder_z + 0.01) & (v[:, 1] > 0.6)] = side + 'arm'
    region[(v[:, 2] * s > 0.004) & (v[:, 1] < hips_y - 0.06)] = side + 'leg'


def blend(points, cand, k=6):
    tree = cKDTree(RT[cand])
    dist, near = tree.query(points, k=k)
    w = 1.0 / np.maximum(dist, 1e-4) ** 2
    w /= w.sum(1, keepdims=True)
    return np.einsum('nk,nkb->nb', w, Wr[cand][near])


W = np.zeros((len(v), NB))
for name in ('Larm', 'Rarm', 'Lleg', 'Rleg', 'body'):
    pick = np.nonzero(region == name)[0]
    if not len(pick):
        continue
    if name == 'body':
        # بلا عظام الذراع: نقاط من ذراع الشبكة القديمة تقع بعد تحريكها قرب جنب الصدر فتسحبه معها.
        cand = np.nonzero((src_group == 'body') | ((RT[:, 1] > hips_y - 0.08) & (np.char.endswith(src_group.astype(str), 'leg'))))[0]
    else:
        side = name[0]
        part = name[1:]
        cand = np.nonzero((src_group == name) | ((src_group == 'body') & (
            (np.abs(RT[:, 2]) > 0.06) if part == 'arm' else (RT[:, 1] < hips_y + 0.06))))[0]
        cand = cand[np.sign(RT[cand, 2]) == (-1.0 if side == 'L' else 1.0)]
    W[pick] = blend(v[pick], cand)

# الجذع لا يتبع الذراع ولا الفخذ: في الشبكة القديمة كانت الذراع متدلية بجانب الصدر والكف على الفخذ، فحمل
# جنب الصدر شيئاً من وزنهما. في وضعية T تدور الذراع 85 درجة، فيتمزق جنب الصدر بين رأس يحمله ورأس لا يحمله.
arm_bones = np.array([g.endswith('arm') for g in bone_group])
leg_bones = np.array([g.endswith('leg') for g in bone_group])
body_idx = np.nonzero(region == 'body')[0]
W[body_idx[:, None], np.nonzero(arm_bones)[0][None, :]] = 0.0
high = body_idx[v[body_idx, 1] > hips_y + 0.06]
W[high[:, None], np.nonzero(leg_bones)[0][None, :]] = 0.0
W[body_idx] /= np.maximum(W[body_idx].sum(1, keepdims=True), 1e-6)


# الذراع ممدودة في وضعية T وتنزل في الحركات نحو 85 درجة: الأوزان المنقولة تترك حدبة فوق الكتف.
# فوزن الذراع من الكتف إلى الرسغ يُحسب بالبعد عن خط الوسط على امتداد عظامها، بانتقالات ناعمة عند المفاصل،
# والكتف ينتقل من الجذع إلى الذراع على مسافة أطول من فوق (حيث تنثني) منها من تحت.
def smooth(a, b, x):
    t = np.clip((x - a) / (b - a), 0.0, 1.0)
    return t * t * (3 - 2 * t)


for side, s in (('Left', -1.0), ('Right', 1.0)):
    joints = [abs(G[bone[P + side + k]][2, 3]) for k in ('Arm', 'ForeArm', 'Hand')]
    centre_y = G[bone[P + side + 'Arm']][1, 3] + 0.015
    t = v[:, 2] * s
    zone = (t > joints[0] - 0.05) & (v[:, 1] > 0.66) & (t < joints[2] + 0.02)
    idx = np.nonzero(zone)[0]
    if not len(idx):
        continue
    tt = t[idx]
    above = np.clip((v[idx, 1] - centre_y) / 0.04, -1.0, 1.0)
    # الانتقال يبدأ عند المفصل: ما فوقه من الكتف يبقى مع الجذع وإلا دار مع الذراع إلى الخارج حدبةً.
    start = joints[0] + 0.005 - 0.005 * above
    arm = smooth(start, start + 0.075 + 0.015 * above, tt)
    fore = smooth(joints[1] - 0.03, joints[1] + 0.03, tt)
    hand = smooth(joints[2] - 0.02, joints[2] + 0.02, tt)
    chain = np.zeros((len(idx), NB))
    chain[:, bone[P + side + 'Arm']] = 1 - fore
    chain[:, bone[P + side + 'ForeArm']] = fore * (1 - hand)
    chain[:, bone[P + side + 'Hand']] = fore * hand
    torso = W[idx].copy()
    for b in range(NB):
        if bone_group[b].endswith('arm'):
            torso[:, b] = 0.0
    torso /= np.maximum(torso.sum(1, keepdims=True), 1e-6)
    W[idx] = (1 - arm)[:, None] * torso + arm[:, None] * chain

# تنعيم على الشبكة (الرؤوس المتطابقة الموضع عند حدود الخامة تُلحم للجوار).
key = np.round(v / 1e-5).astype(np.int64)
_, weld = np.unique(key, axis=0, return_inverse=True)
weld = weld.ravel()
NW = weld.max() + 1
fw = weld[f]
edges = np.concatenate([fw[:, [0, 1]], fw[:, [1, 2]], fw[:, [2, 0]]])
edges = np.concatenate([edges, edges[:, ::-1]])
A = coo_matrix((np.ones(len(edges)), (edges[:, 0], edges[:, 1])), shape=(NW, NW)).tocsr()
A.data[:] = 1.0
degree = np.maximum(np.asarray(A.sum(1)).ravel(), 1)
Ww = np.zeros((NW, NB))
np.add.at(Ww, weld, W)
Ww /= np.bincount(weld, minlength=NW)[:, None]
for _ in range(6):
    Ww = 0.5 * Ww + 0.5 * (A @ Ww) / degree[:, None]
W = Ww[weld]
order4 = np.argsort(-W, axis=1)[:, :4]
top = np.take_along_axis(W, order4, axis=1)
top[top < 0.01] = 0.0
top /= top.sum(1, keepdims=True)

out = D + '/rigged/'
os.makedirs(out, exist_ok=True)
v.astype(np.float32).tofile(out + 'v.bin')
(nrm / np.linalg.norm(nrm, axis=1, keepdims=True)).astype(np.float32).tofile(out + 'n.bin')
uv.astype(np.float32).tofile(out + 'uv.bin')
f.astype(np.int32).tofile(out + 'i.bin')
order4.astype(np.int32).tofile(out + 'bones.bin')
top.astype(np.float32).tofile(out + 'weights.bin')
bind = np.linalg.inv(G)
np.stack([bind[:, :3, 0], bind[:, :3, 1], bind[:, :3, 2], bind[:, :3, 3]], 1).reshape(NB, 12).astype(np.float32).tofile(out + 'bind.bin')
heavy = np.bincount(order4[:, 0], minlength=NB)
print('vertices', len(v), 'triangles', len(f), 'regions', {n: int((region == n).sum()) for n in ('Larm', 'Rarm', 'Lleg', 'Rleg', 'body')})
print('dominant bones:', ', '.join('%s=%d' % (names[b].replace(P, ''), heavy[b]) for b in np.argsort(-heavy)[:20]))
