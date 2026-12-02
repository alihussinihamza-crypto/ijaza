#!/usr/bin/env python3
"""يجمع الدورة النظرية الرسمية في data/theory_guide.json ورسوم أسئلتها في assets/theory/.

    python3 tools/make_theory_guide.py <مجلد العمل>
    godot --headless --import

مجلد العمل (خارج المستودع) يحوي:
  all.json        أسئلة دليل مديرية المرور العامة كما نُسخت من الدليل (431: mechanics 1-281، signs 1-150)
  explain/*.json  شرح كل سؤال وفصله (items: section, n, chapter, explain, key, review, art)
  chapters.json   الفصول: id, title, intro, sections [{title, text}] بصوت رجل المرور
  svg/            رسوم الإشارات والمواقف التي أعدنا رسمها (sign_<n>.svg)، تُحوَّل إلى PNG بارتفاع 360
النصوص والأجوبة من الدليل كما هي. ما في review ملاحظات للمراجع، لا تُعرض.
"""
import json, os, shutil, sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
work = sys.argv[1]
questions = json.load(open(os.path.join(work, 'all.json'), encoding='utf-8'))
explained = {}
for name in sorted(os.listdir(os.path.join(work, 'explain'))):
    if name.endswith('.json'):
        for item in json.load(open(os.path.join(work, 'explain', name), encoding='utf-8'))['items']:
            explained[(item['section'], int(item['n']))] = item
chapters = json.load(open(os.path.join(work, 'chapters.json'), encoding='utf-8'))
chapter_ids = [c['id'] for c in chapters]
art_dir = os.path.join(ROOT, 'assets', 'theory')
shutil.rmtree(art_dir, ignore_errors=True)
os.makedirs(art_dir, exist_ok=True)

# بأمر صاحب المشروع (القرار 152) تُذكر مديرية المرور العامة وحدها: ثلاثة نصوص في الدليل تسمّي إقليماً بعينه
# فتُصاغ صياغة وطنية. الجواب المعلَّم لا يتغير في أي منها.
NATIONAL = {
    ('mechanics', 49): {'q': 'ما هي اقصى سرعة مسموح بها للمركبات في الطرق السريعة؟'},
    ('mechanics', 55): {'replace': ('إقليم كوردستان / العراق', 'العراق')},
    ('signs', 57): {'option': (0, 'نعم يسمح شرط أن يكون العلم علماً رسمياً')},
}
out, missing, review = [], [], []
for q in questions:
    key = (q['section'], int(q['n']))
    item = explained.get(key)
    if item is None or item.get('chapter') not in chapter_ids:
        missing.append(key)
        continue
    fix = NATIONAL.get(key, {})
    if 'q' in fix:
        q = dict(q, q=fix['q'])
    if 'replace' in fix:
        q = dict(q, q=q['q'].replace(*fix['replace']))
    if 'option' in fix:
        options = list(q['options'])
        options[fix['option'][0]] = fix['option'][1]
        q = dict(q, options=options)
    record = {
        'id': ('g%d' if q['section'] == 'mechanics' else 's%d') % q['n'],
        'section': q['section'], 'n': q['n'], 'page': q['page'], 'chapter': item['chapter'],
        'q': q['q'], 'options': q['options'], 'answer': q['answer'],
        'explain': item['explain'], 'key': item.get('key', ''), 'art': None,
    }
    if item.get('art'):
        src = os.path.join(work, 'svg', item['art'])
        if os.path.exists(src):
            # يُرسم إلى PNG هنا: مستورد SVG في المحرك لا يرسم النصوص (STOP، أرقام السرعة). يحتاج cairosvg وخط DejaVu Sans.
            import cairosvg
            png = os.path.splitext(item['art'])[0] + '.png'
            cairosvg.svg2png(url=src, write_to=os.path.join(art_dir, png), output_height=360)
            record['art'] = png
    if item.get('review'):
        review.append('%s %s: %s' % (record['id'], q['q'][:60], item['review']))
    out.append(record)

doc = {
    'schema_version': 1,
    'note': 'Official theory-exam question guide of the General Traffic Directorate, supplied by the owner on 2026-12-01. Questions, options and marked answers are as printed in the guide; explanations, chapters and drawings are ours (tools/make_theory_guide.py). Not checked against federal Iraqi law.',
    'source': {
        'title': {'ar': 'دليل الأسئلة والأجوبة للاختبار النظري لإجازة السوق، مديرية المرور العامة', 'en': 'Question and answer guide for the driving-licence theory exam, General Traffic Directorate'},
        'note': {'ar': 'الأسئلة وأجوبتها كما في دليل مديرية المرور العامة، والشرح والرسوم من اللعبة. حين يختلف رقم في الدليل عن قانون المرور رقم 8 لسنة 2019 الذي في اللعبة يذكر الشرح ما في القانون.', 'en': 'Questions and answers as in the General Traffic Directorate guide; explanations and drawings are the game\'s. Where a figure in the guide differs from Traffic Law No. 8 of 2019 in the game, the explanation gives the law\'s figure.'},
        'welcome': {'ar': 'هذه أسئلة الاختبار النظري كلها، من دليل المديرية نفسه، ولا ينقص منها سؤال. سأعلّمك ما فيها فصلاً فصلاً ودرساً درساً، بكلام بسيط وبالرسوم والعلامات. بعد دروس كل فصل نتحقق معاً بأسئلة منه، وحين تنهي دروس الفصول كلها يُفتح لك الاختبار التجريبي.', 'en': 'These are all the theory exam questions, from the directorate\'s own guide, none left out. I will teach you what is in them chapter by chapter and lesson by lesson, in plain words, with the drawings and the signs. After each chapter\'s lessons we check together with its questions, and once you finish the lessons of every chapter the practice exam opens.'},
        'verified_date': '2026-12-01',
    },
    'exam': {'questions': 30, 'minutes': 30, 'pass_percent': 80,
             'pass_source': 'guide question 24 (mechanics): marked answer 80%',
             'note': {'ar': 'درجة النجاح 80% من الدليل (السؤال 24). عدد أسئلة الاختبار ووقته من اللعبة، لا من مصدر رسمي.', 'en': 'The 80% pass mark is from the guide (question 24). The number of questions and the time are the game\'s, not official.'}},
    'practice': {'questions': 12, 'pass_percent': 80},
    'chapters': chapters,
    'questions': out,
}
json.dump(doc, open(os.path.join(ROOT, 'data', 'theory_guide.json'), 'w', encoding='utf-8'), ensure_ascii=False, indent=1)
open(os.path.join(ROOT, 'docs', 'THEORY_REVIEW.md'), 'w', encoding='utf-8').write(
    '# مراجعة الدورة النظرية\n\nأسئلة من الدليل علّم عليها كاتب الشرح للمراجعة (جواب الدليل يبدو مشكوكاً، أو يحتاج رأي مختص). الأجوبة في اللعبة كما في الدليل.\n\n'
    + '\n'.join('- ' + line for line in review) + '\n')
print('questions', len(out), 'missing', len(missing), missing[:10], 'review', len(review), 'art', sum(1 for r in out if r['art']))

