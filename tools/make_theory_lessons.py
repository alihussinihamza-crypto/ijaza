#!/usr/bin/env python3
"""يبني دروس الدورة النظرية وموسوعة العلامات المرورية في data/theory_lessons.json من data/theory_guide.json و data/signs.json.

    python3 tools/make_theory_lessons.py
    godot --headless --import

لا نص جديد هنا ولا حقيقة جديدة: الشرائح تُقطَّع من شرح الفصول الذي في theory_guide.json، و«تذكّر» ونقاط الدرس
من سطر key وشرح explain لكل سؤال من الدليل، وأسماء العلامات من جواب الدليل نفسه (مختصرة). كل سؤال من الدليل
يُدرَّس في شريحة واحدة على الأقل (covers)، والاختبار test_theory_lessons.gd يتحقق.

لا مبلغ ولا رقم مادة ولا ذكر لقانون في نص الشرائح: الجملة التي فيها ذلك تُحذف من الشريحة، ويبقى الشرح الكامل
(وفيه ما يقوله القانون) في بطاقة السؤال، تفتحها الشريحة بزر «الشرح الكامل» (more).

الملف المولَّد يُراجَع ويُصلَح باليد عند الحاجة، لكن الأحسن إصلاح المصدر هنا ثم إعادة التوليد.
القرار 200 في docs/DECISIONS.md.
"""
import json, math, os, re
from PIL import Image, ImageDraw

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
guide = json.load(open(os.path.join(ROOT, 'data', 'theory_guide.json'), encoding='utf-8'))
game_signs = json.load(open(os.path.join(ROOT, 'data', 'signs.json'), encoding='utf-8'))

# ما لا يُكتب في نص الشريحة (القرار 200): مبالغ ومواد وقانون. يبقى في بطاقة السؤال.
LEGAL = re.compile(r'دينار|المادة|المادتين|IQD|\d{1,3},\d{3}|قانون المرور رقم|قانون المرور المعمول|في هذه اللعبة|هذا هو القانون')
SLIDE_CHARS = 250      # أطول نص شريحة تقريباً: ما يُقرأ على الهاتف دون تمرير
POINT_CHARS = 150      # شرح النقطة تحت سطرها الأصفر
POINTS_PER_SLIDE = 2
PICTURES_PER_SLIDE = 2
ILLUSTRATIONS = 2      # رسوم تُلحق بشريحة نص تشرحها
ILLUSTRATE_SCORE = 0.16
REMEMBER_SCORE = 0.22


# --- تطبيع بسيط للعربية: يكفي لمطابقة الكلمات بين السؤال والشرح ----------------------------

STOP = set('''في من على الى إلى عن ان أن إن او أو ثم هذا هذه ذلك تلك التي الذي الذين كل لا ما ماذا هل قد لم لن
مع عند بعد قبل حتى كان تكون يكون يجب عليك لك له لها هو هي انت أنت انا أنا نحن هم كما بين اي أي غير اذا إذا
فقط ايضا أيضاً أيضا وهو وهي ولا فلا بل لكن حسب دليل مديرية المرور العامة الدليل تذكر تذكّر انتبه احفظ جواب
الاختبار السؤال الصورة هذة الصوره الجواب'''.split())


def norm(word):
    word = re.sub('[ً-ْـ]', '', word)
    word = re.sub('[أإآ]', 'ا', word).replace('ة', 'ه').replace('ى', 'ي')
    for prefix in ('وال', 'بال', 'فال', 'كال', 'لل', 'ال'):
        if word.startswith(prefix) and len(word) - len(prefix) >= 3:
            word = word[len(prefix):]
            break
    if len(word) > 4 and word[0] in 'وفب':
        word = word[1:]
    for suffix in ('ات', 'ين', 'ون', 'ها', 'ه'):
        if word.endswith(suffix) and len(word) - len(suffix) >= 3:
            word = word[:-len(suffix)]
            break
    return word


def tokens(text):
    words = re.findall(r'[ء-ي٠-٩A-Za-z0-9]+', text)
    return [norm(w) for w in words if w not in STOP and len(w) > 2 and norm(w) not in STOP]


def vector(text, idf):
    counts = {}
    for t in tokens(text):
        counts[t] = counts.get(t, 0) + 1
    vec = {t: (1 + math.log(c)) * idf.get(t, 1.0) for t, c in counts.items()}
    size = math.sqrt(sum(v * v for v in vec.values())) or 1.0
    return {t: v / size for t, v in vec.items()}


def cosine(a, b):
    return sum(v * b.get(t, 0.0) for t, v in a.items())


def sentences(text):
    # «أحزمة.ومنها»: نقطة بلا مسافة بعدها في المصدر.
    text = re.sub(r'([.!؟])(?=[\u0621-\u064A])', r'\1 ', text.strip())
    parts = re.split(r'(?<=[.!؟?])\s+', text)
    return [p.strip() for p in parts if p.strip()]


def clean(text):
    """الجمل التي لا تحمل مبلغاً ولا مادة ولا ذكراً للقانون."""
    return [s for s in sentences(text) if not LEGAL.search(s)]


def split_parts(text):
    kept = clean(text)
    if not kept:
        return []
    total = sum(len(s) for s in kept)
    count = max(1, math.ceil(total / SLIDE_CHARS))
    target = total / count
    parts, current = [], []
    for s in kept:
        if current and sum(len(c) for c in current) + len(s) / 2 > target and len(parts) < count - 1:
            parts.append(' '.join(current))
            current = []
        current.append(s)
    parts.append(' '.join(current))
    return parts


def short_explain(text):
    out = ''
    for s in clean(text):
        if out and len(out) + len(s) > POINT_CHARS:
            break
        out = (out + ' ' + s).strip()
    return out


def ar(text):
    return {'ar': text}


def question_text(q):
    return ' '.join([q['q'], q['options'][q['answer']], q['key'], q['explain']])


# --- الدروس --------------------------------------------------------------------------------

questions = guide['questions']
by_id = {q['id']: q for q in questions}
docs = [question_text(q) for q in questions]
for chapter in guide['chapters']:
    docs += [s['title']['ar'] + ' ' + s['text']['ar'] for s in chapter['sections']]
df = {}
for d in docs:
    for t in set(tokens(d)):
        df[t] = df.get(t, 0) + 1
idf = {t: math.log(len(docs) / c) + 1.0 for t, c in df.items()}

chapters_out = []
for chapter in guide['chapters']:
    cid = chapter['id']
    sections = chapter['sections']
    section_vecs = [vector(s['title']['ar'] + ' ' + s['text']['ar'], idf) for s in sections]
    lessons = []
    for index, section in enumerate(sections):
        parts = split_parts(section['text']['ar'])
        lessons.append({'id': '%s_%d' % (cid, index + 1), 'title': ar(section['title']['ar']), 'parts': parts,
                        'part_vecs': [vector(p, idf) for p in parts], 'questions': []})
    # كل سؤال من الفصل إلى الدرس الأقرب إليه، بترتيب الدليل.
    for q in questions:
        if q['chapter'] != cid:
            continue
        v = vector(question_text(q), idf)
        best = max(range(len(sections)), key=lambda i: cosine(v, section_vecs[i]))
        lessons[best]['questions'].append(q)

    lesson_out = []
    for lesson in lessons:
        slides = []
        covered = set()
        text_slides = []
        for part, pvec in zip(lesson['parts'], lesson['part_vecs']):
            slide = {'kind': 'text', 'text': ar(part), 'art': [], 'covers': [], 'motion': 'talk'}
            text_slides.append((slide, pvec))
            slides.append(slide)
        # رسم السؤال الذي يشرحه نص الشريحة يقف بجانبها، وسطره الأصفر تحته.
        drawn = sorted((q for q in lesson['questions'] if q['art']),
                       key=lambda q: -max([cosine(vector(q['key'] + ' ' + q['options'][q['answer']], idf), p) for _, p in text_slides] or [0]))
        for q in drawn:
            qv = vector(q['key'] + ' ' + q['options'][q['answer']], idf)
            scored = [(cosine(qv, p), s) for s, p in text_slides if len(s['art']) < ILLUSTRATIONS]
            if not scored:
                break
            score, slide = max(scored, key=lambda x: x[0])
            if score >= ILLUSTRATE_SCORE:
                slide['art'].append({'image': 'theory/' + q['art'], 'caption': ar(q['key']), 'question': q['id']})
                slide['covers'].append(q['id'])
                slide['motion'] = 'point'
                covered.add(q['id'])
        # «تذكّر» في كل شريحة نص: سطر السؤال الأقرب إلى ما فيها (ويُحسب مدروساً هنا).
        for slide, pvec in text_slides:
            best, best_score = None, 0.0
            for q in lesson['questions']:
                if q['id'] in covered or q['art'] or LEGAL.search(q['key']):
                    continue
                score = cosine(vector(q['key'] + ' ' + q['options'][q['answer']], idf), pvec)
                if score > best_score:
                    best, best_score = q, score
            if best is not None and best_score >= REMEMBER_SCORE:
                slide['remember'] = ar(best['key'])
                slide['covers'].append(best['id'])
                covered.add(best['id'])
        # ما بقي من أسئلة الدرس: نقاط «تذكّر» بعد الشرح، السؤالان المتطابقان نقطة واحدة.
        points, seen = [], {}
        for q in lesson['questions']:
            if q['id'] in covered:
                continue
            same_question = q['q'].strip() + '|' + q['options'][q['answer']].strip()
            same = seen.get(q['key']) or seen.get(same_question)
            if same is not None:
                same['covers'].append(q['id'])
                continue
            explain = short_explain(q['explain'])
            point = {'key': ar(q['key']), 'text': ar(explain), 'covers': [q['id']]}
            if q['art']:
                point['image'] = 'theory/' + q['art']
            if len(clean(q['explain'])) < len(sentences(q['explain'])) or LEGAL.search(q['options'][q['answer']]):
                point['more'] = q['id']
            seen[q['key']] = point
            seen[same_question] = point
            points.append(point)
        pictured = [p for p in points if 'image' in p]
        plain = [p for p in points if 'image' not in p]
        for start in range(0, len(plain), POINTS_PER_SLIDE):
            group = plain[start:start + POINTS_PER_SLIDE]
            slides.append({'kind': 'points', 'points': group, 'covers': sum((p['covers'] for p in group), []), 'motion': 'talk'})
        for start in range(0, len(pictured), PICTURES_PER_SLIDE):
            group = pictured[start:start + PICTURES_PER_SLIDE]
            slides.append({'kind': 'pictures', 'points': group, 'covers': sum((p['covers'] for p in group), []), 'motion': 'point'})
        for number, slide in enumerate(slides):
            slide['id'] = '%s.%d' % (lesson['id'], number + 1)
            if slide['kind'] == 'text' and not slide['art']:
                del slide['art']
        if slides:
            lesson_out.append({'id': lesson['id'], 'title': lesson['title'], 'slides': slides})
    if lesson_out:
        lesson_out[-1]['slides'][-1]['motion'] = 'wave'
    chapters_out.append({'id': cid, 'lessons': lesson_out})


# --- موسوعة العلامات -----------------------------------------------------------------------

GROUPS = [
    ('warning', 'العلامات التحذيرية', 'Warning signs',
     'مثلث بإطار أحمر ورسمة سوداء: انتبه، أمامك خطر. لا تمنعك ولا تأمرك، بل تقول لك خفّف وافتح عينيك.'),
    ('priority', 'علامات الأسبقية', 'Priority signs',
     'قف، وأعطِ الطريق، والطريق الرئيسي ونهايته: هذه تقول لك من يمرّ أولاً.'),
    ('prohibitory', 'علامات المنع', 'Prohibitory signs',
     'دائرة بإطار أحمر: لا تفعل. تمنع الدخول أو الاستدارة أو الاجتياز أو نوعاً من المركبات، أو تضع حدّاً للسرعة والوزن والقياس.'),
    ('mandatory', 'علامات الإلزام', 'Mandatory signs',
     'دائرة زرقاء فيها سهم أبيض: هكذا يجب أن تسير.'),
    ('info', 'العلامات الإرشادية', 'Information signs',
     'مربع أو مستطيل أزرق: يدلّك على مكان أو خدمة أو نوع الطريق.'),
    ('markings', 'العلامات الأرضية', 'Road markings',
     'خطوط على أرض الطريق: المتقطع يسمح، والمستمر يمنع، والمنطقة المخطّطة لا يُسار فوقها.'),
    ('lights_officer', 'الإشارة الضوئية ورجل المرور', 'Lights and the traffic officer',
     'إشارة رجل المرور اليدوية لها الأسبقية على الإشارة الضوئية وعلى علامات الطرق.'),
    ('car', 'سيارتك من الداخل وتحت الغطاء', 'Your car inside and under the bonnet',
     'المرايا والمقود وما تحت غطاء المحرك كما في رسوم الدليل.'),
    ('scenes', 'مواقف على الطريق', 'Situations on the road',
     'صور الدليل للمواقف: من يسبق، ومتى تجتاز، وأين تقف.'),
]

# رسم الدليل -> (المجموعة، الاسم المختصر من جواب الدليل). ما لم يُذكر هنا موقف، واسمه سطر «تذكّر».
SIGNS = {
    2: ('warning', 'طريق زلق'), 3: ('warning', 'تقاطع مع فرعين، والأسبقية لطريقك'),
    5: ('warning', 'طريق فرعي إلى اليسار'), 6: ('warning', 'تقاطع بإشارة ضوئية'),
    12: ('warning', 'مخاطر متنوعة'), 15: ('warning', 'الطريق يضيق من اليمين'),
    17: ('warning', 'الطريق يضيق من الجانبين'), 20: ('warning', 'الطريق يضيق من اليسار'),
    22: ('warning', 'تساقط صخور من اليسار'), 25: ('warning', 'مطبات اصطناعية'), 26: ('warning', 'نفق'),
    27: ('warning', 'توخَّ الحذر'), 29: ('warning', 'طريق باتجاهين'), 32: ('warning', 'عبور الدراجات الهوائية'),
    59: ('warning', 'طيران منخفض'), 61: ('warning', 'جسر'), 73: ('warning', 'التفافات، الأولى إلى اليمين'),
    75: ('warning', 'التفافات، الأولى إلى اليسار'), 85: ('warning', 'منحدر خطير'), 96: ('warning', 'مرتفع شديد'),
    98: ('warning', 'حصى على الطريق'), 100: ('warning', 'أعمال إنشائية'), 102: ('warning', 'التفافة إلى اليسار'),
    109: ('warning', 'عبور أطفال المدارس'), 111: ('warning', 'حيوانات داجنة'), 125: ('warning', 'عبور مشاة'),
    129: ('warning', 'الطريق يضيق: ماذا تفعل؟'), 131: ('warning', 'طريق زلق: ماذا تفعل؟'),
    8: ('priority', 'أعطِ الأسبقية'), 9: ('priority', 'قف'), 84: ('priority', 'أعطِ الأسبقية (في دائرة)'),
    72: ('priority', 'طريق الأسبقية'), 142: ('priority', 'نهاية طريق الأسبقية'),
    33: ('prohibitory', 'ممنوع الاجتياز'), 36: ('prohibitory', 'نهاية منع الاجتياز'),
    38: ('prohibitory', 'ممنوع اجتياز الشاحنات'), 40: ('prohibitory', 'نهاية منع اجتياز الشاحنات'),
    44: ('prohibitory', 'ممنوع السيارات الصغيرة والدراجات النارية'), 48: ('prohibitory', 'ممنوع المرور في الاتجاهين'),
    51: ('prohibitory', 'أقصى سرعة للسيارات والشاحنات'), 54: ('prohibitory', 'ممنوع الوقوف والانتظار'),
    58: ('prohibitory', 'ممنوع الوقوف أكثر من 5 دقائق'), 60: ('prohibitory', 'ممنوع الاستدارة إلى اليسار'),
    63: ('prohibitory', 'ممنوع الاستدارة إلى اليمين'), 64: ('prohibitory', 'ممنوع الاستدارة'),
    65: ('prohibitory', 'حدّ الوزن 10 أطنان'), 66: ('prohibitory', 'حدّ العرض 2.5 متر'),
    68: ('prohibitory', 'حدّ الارتفاع 3.5 متر'), 69: ('prohibitory', 'ممنوع بوق التنبيه'),
    71: ('prohibitory', 'التصوير ممنوع'), 79: ('prohibitory', 'ممنوع المركبات الكبيرة (التريلة)'),
    80: ('prohibitory', 'ممنوع الجرارات'), 83: ('prohibitory', 'الدخول ممنوع'),
    104: ('prohibitory', 'أقصى سرعة 60'), 106: ('prohibitory', 'حدّ الطول 10 أمتار'),
    107: ('prohibitory', 'مسافة أمان 70 متراً'), 108: ('prohibitory', 'حدّ الحمولة 2 طن'),
    10: ('mandatory', 'المرور من الاتجاهين فقط'), 13: ('mandatory', 'دوّار'),
    16: ('mandatory', 'الاستدارة إلى الاتجاه المعاكس'), 77: ('mandatory', 'إلى الأمام فقط'),
    31: ('info', 'الطريق مراقب بالرادار'), 41: ('info', 'الطريق السريع'), 43: ('info', 'نهاية الطريق السريع'),
    45: ('info', 'موقف سيارات'), 47: ('info', 'مستشفى'), 49: ('info', 'طريق مسدود'), 50: ('info', 'عبور مشاة'),
    53: ('info', 'منطقة وزن الشاحنات'), 55: ('info', 'موقف ذوي الاحتياجات الخاصة'), 56: ('info', 'موقف سيارات الأجرة'),
    76: ('info', 'محطة وقود'), 82: ('info', 'طريق باتجاه واحد'),
    18: ('markings', 'خطان مستمران في الوسط'), 21: ('markings', 'خط متقطع'),
    23: ('markings', 'متقطع إلى جانبك الأيمن ومستمر إلى الأيسر'), 30: ('markings', 'متقطع إلى جانبك الأيسر'),
    34: ('markings', 'جزيرة مخطّطة بين خطين مستمرين'), 37: ('markings', 'بداية اندماج طريقين'),
    39: ('markings', 'نهاية اندماج طريقين'),
    116: ('lights_officer', 'إشارة رجل المرور اليدوية'),
    95: ('car', 'ضبط المرايا'), 113: ('car', 'مسك المقود'), 135: ('car', 'خزان سائل الباور'),
    137: ('car', 'خزان سائل البريك'), 138: ('car', 'فلتر الهواء'), 139: ('car', 'الباتري'),
    140: ('car', 'مقياس زيت المحرك'), 141: ('car', 'خزان سائل الماسحات'),
}
# أسئلة الدليل بلا رسم تُضاف إلى بطاقة علامة تشرحها.
EXTRA = {116: ['g74']}
GAME_GROUP = {'regulatory': 'prohibitory', 'mandatory': 'mandatory', 'warning': 'warning', 'guide': 'info'}
GAME_PRIORITY = {'stop', 'give_way'}

entries = []
for q in sorted((q for q in questions if q['art']), key=lambda q: int(re.findall(r'\d+', q['art'])[0])):
    number = int(re.findall(r'\d+', q['art'])[0])
    group, name = SIGNS.get(number, ('scenes', q['key']))
    entries.append({
        'id': 'guide_%d' % number, 'group': group, 'source': 'guide', 'image': 'theory/' + q['art'],
        'name': ar(name), 'meaning': ar(q['key']), 'action': ar(short_explain(q['explain'])),
        'questions': [q['id']] + EXTRA.get(number, []),
    })

# الضوء الأصفر المتقطع: الدليل يسأل عنه (g34) بلا رسم، فنرسمه هنا: إشارة بمصباح أصفر وحده مضاء.
light = os.path.join(ROOT, 'assets', 'encyclopedia', 'light_flashing_yellow.png')
os.makedirs(os.path.dirname(light), exist_ok=True)
SCALE = 4  # يُرسم كبيراً ثم يُصغَّر: حواف ناعمة
canvas = Image.new('RGBA', (360 * SCALE, 360 * SCALE), (0, 0, 0, 0))
pen = ImageDraw.Draw(canvas)
pen.rounded_rectangle([118 * SCALE, 14 * SCALE, 242 * SCALE, 346 * SCALE], radius=26 * SCALE, fill=(24, 24, 26, 255))
for row, colour in enumerate([(78, 78, 80, 255), (247, 186, 18, 255), (78, 78, 80, 255)]):
    cy = (70 + row * 110) * SCALE
    if row == 1:
        for ring, alpha in ((52, 60), (46, 110)):
            pen.ellipse([180 * SCALE - ring * SCALE, cy - ring * SCALE, 180 * SCALE + ring * SCALE, cy + ring * SCALE],
                        fill=(247, 186, 18, alpha))
    pen.ellipse([140 * SCALE, cy - 40 * SCALE, 220 * SCALE, cy + 40 * SCALE], fill=colour)
canvas.resize((360, 360), Image.LANCZOS).save(light)
g34 = by_id['g34']
entries.append({
    'id': 'light_flashing_yellow', 'group': 'lights_officer', 'source': 'guide', 'image': 'encyclopedia/light_flashing_yellow.png',
    'name': ar('الضوء الأصفر المتقطع'), 'meaning': ar(g34['key']), 'action': ar(short_explain(g34['explain'])),
    'questions': ['g34'],
})

for sign in game_signs['records']:
    group = 'priority' if sign['id'] in GAME_PRIORITY else GAME_GROUP[sign['category']]
    entries.append({
        'id': 'game_' + sign['id'], 'group': group, 'source': 'game', 'image': sign['image'],
        'name': sign['name'], 'meaning': sign['meaning'], 'sign': sign['id'],
    })

for entry in entries:
    for field in ('name', 'meaning', 'action'):
        if field in entry and LEGAL.search(entry[field]['ar']):
            raise SystemExit('legal text in %s.%s' % (entry['id'], field))

doc = {
    'schema_version': 1,
    'note': 'Lessons of the official theory course and the traffic-sign encyclopedia, generated by tools/make_theory_lessons.py '
            'from data/theory_guide.json (chapter texts, keys and explanations of the guide questions) and data/signs.json. '
            'No new facts: slides re-cut the existing texts; sentences with amounts, articles or law references stay in the '
            'question cards (field "more"). Every guide question is covered by at least one slide (covers). Decision 200.',
    'chapters': chapters_out,
    'encyclopedia': {
        'groups': [{'id': g, 'name': {'ar': a, 'en': e}, 'intro': ar(i)} for g, a, e, i in GROUPS],
        'entries': entries,
    },
}
for chapter in chapters_out:
    for lesson in chapter['lessons']:
        for slide in lesson['slides']:
            for text in [slide.get('text', {}).get('ar', ''), slide.get('remember', {}).get('ar', '')] + \
                    [p['key']['ar'] + p['text']['ar'] for p in slide.get('points', [])]:
                if LEGAL.search(text):
                    raise SystemExit('legal text in slide %s: %s' % (slide['id'], text[:80]))

json.dump(doc, open(os.path.join(ROOT, 'data', 'theory_lessons.json'), 'w', encoding='utf-8'), ensure_ascii=False, indent=1)

covered = {i for c in chapters_out for l in c['lessons'] for s in l['slides'] for i in s['covers']}
kinds = {}
for c in chapters_out:
    for l in c['lessons']:
        for s in l['slides']:
            kinds[s['kind']] = kinds.get(s['kind'], 0) + 1
print('lessons', sum(len(c['lessons']) for c in chapters_out), 'slides', sum(kinds.values()), kinds,
      'covered', len(covered), '/', len(questions), 'entries', len(entries),
      {g[0]: sum(1 for e in entries if e['group'] == g[0]) for g in GROUPS})
missing = [q['id'] for q in questions if q['id'] not in covered]
if missing:
    raise SystemExit('uncovered: %s' % missing)
