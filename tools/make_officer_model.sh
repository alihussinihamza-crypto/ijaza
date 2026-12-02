#!/usr/bin/env bash
# يحوّل مجسّم رجل المرور الذي زوّده صاحب المشروع (FBX بلا هيكل، ملايين المثلثات) إلى شبكة خفيفة
# مجلودة على هيكل شخصية المرور الحالية، فتعمل عليها حركاتها كلها.
#
#   tools/make_officer_model.sh <model.fbx> <basecolor.jpg>
#
# الناتج في assets/characters/officer_model/ (خارج المستودع العام: المجسّم يحمل ملامح شخص).
# يحتاج: pip install pymeshlab scipy numpy pillow، و apt-get install libopengl0.
# الخطوات: قراءة FBX -> تخفيف إلى 24 ألف مثلث -> وضع وقوف الشخصية الحالية وأوزانها -> نقل الأوزان
# (مع فصل الذراعين الملتحمتين بالجسم) -> بناء الشبكة والجلد -> الخامة 1024.
set -euo pipefail
cd "$(dirname "$0")/.."
# الأفضل (من 0.6.2): GLB مجلود بهيكل Mixamo من Tripo (Rig: Humanoid + Mixamo). يُستعمل هيكله كما هو،
# وتُنقل إليه حركات الشخصية الحالية مسبقاً، وتُصغَّر خاماته.
#   tools/make_officer_model.sh <officer.glb>
if [[ "${1:-}" == *.glb ]]; then
	OUT="assets/characters/officer_model"
	mkdir -p "$OUT"
	godot --headless --import >/dev/null 2>&1 || true
	godot --headless -s tools/officer_model/bake_rigged.gd -- "$(realpath "$1")" "res://$OUT/officer" 2>&1 | grep "^info" || true
	python3 tools/officer_model/textures_from_glb.py "$1" "$OUT"
	godot --headless --import >/dev/null 2>&1 || true
	ls -la "$OUT"
	exit 0
fi
FBX="$1"
TEXTURE="$2"
WORK="$(pwd)/build/officer_model"
OUT="assets/characters/officer_model"
mkdir -p "$WORK" "$OUT"
godot --headless -s tools/officer_model/dump_fbx.gd -- "$FBX" "$WORK/raw" 2>&1 | grep "^info" || true
python3 tools/officer_model/decimate.py "$WORK" 24000 2>&1 | grep -E "^(loaded|welded|result|saved)"
godot --headless -s tools/officer_model/dump_rig.gd -- "$WORK" 2>&1 | grep "^info" || true
python3 tools/officer_model/transfer_weights.py "$WORK"
godot --headless -s tools/officer_model/build_mesh.gd -- "$WORK" "res://$OUT/officer" 2>&1 | grep "^info" || true
python3 -c "
from PIL import Image
import sys
Image.open(sys.argv[1]).convert('RGB').resize((1024, 1024), Image.LANCZOS).save(sys.argv[2], quality=90)
" "$TEXTURE" "$OUT/officer.jpg"
godot --headless --import >/dev/null 2>&1 || true
ls -la "$OUT"
