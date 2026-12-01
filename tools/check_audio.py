#!/usr/bin/env python3
"""يقيس أصوات assets/audio/ التي يولّدها tools/make_audio.py ويفشل إن خرج أحدها عن ميزانيته.

    python3 tools/check_audio.py          جدول القياسات ثم OK أو قائمة الإخفاقات
    python3 tools/check_audio.py --quiet  الإخفاقات والسطر الأخير فقط (يناديه tools/build.sh)

لا أحد يسمع الأصوات على جهاز البناء، فالأذن هنا أرقام:
- قص: القمة تحت -1 dBFS.
- المستوى: RMS الملف بين حدّين، والمستوى عند الخرج (levels في data/audio.json) بالنسب المقصودة:
  أجواء الشارع أخفض من خمول المحرك بـ AMBIENCE_BELOW_ENGINE_DB على الأقل، كاملةً ومن سماعة هاتف.
- الالتحام: القفزة بين آخر عيّنة وأولها لا تزيد على أكبر قفزة داخل الملف نفسه.
- «الحدّة» رقم: مركز الطيف (centroid)، تردد الـ 85% (roll-off)، ونسبة الطاقة فوق 2 كيلوهرتز.
- الطنين: أعلى قمة ضيقة في طيف الضجيج فوق طيفه المنعَّم، بالديسيبل (الضجيج لا نغمة فيه).
- المحرك: فرق بين دورة وأخرى (ليس صفارة دورية)، ومكوّنات نصف الرتبة موجودة.
- المزج: تسارع محاكى من 750 إلى 6200 دورة كما تمزجه اللعبة، بلا قفزة مستوى عند تبديل الحلقات
  (--sweep يكتبه في build/engine_sweep.wav لمن يريد أن يسمعه).
- الشارع: لا حدث مفاجئ (أكبر تغيّر بين نافذتين من ربع ثانية)، وانتفاخات بطيئة لها عمق.
«سماعة الهاتف»: ترشيح يقطع ما تحت 350 هرتز بميل 24 dB/أوكتاف، تقريباً لما تُسمعه سماعة هاتف صغيرة.
"""
import json
import sys
import wave
from pathlib import Path

import numpy as np

ROOT = Path(__file__).resolve().parent.parent
AUDIO = ROOT / "assets" / "audio"
DATA = ROOT / "data" / "audio.json"

MAX_TOTAL_KB = 1200
PEAK_CEILING_DB = -1.0
AMBIENCE_BELOW_ENGINE_DB = 20.0
PHONE_HZ = 350.0
## أكبر قفزة مسموح بها في مستوى المحرك أثناء تسارع محاكى (نافذتان من 50 ميلي ثانية).
SWEEP_STEP_DB = 1.5

## الميزانية لكل صوت: (أدنى RMS، أعلى RMS، أعلى مركز طيف، أعلى طاقة فوق 2 كيلوهرتز dB، أعلى طنين dB).
## None: لا حدّ. ما يُقاس على المحرك منفصل أدناه.
BUDGET = {
    "engine_base": (-24, -14, 1100, -12, None),
    "engine_load": (-24, -14, 1800, -6, None),
    "road": (-22, -15, 900, -14, 8),
    "wind": (-22, -15, 1000, -14, 8),
    "squeal": (-22, -15, 1600, -10, None),
    "rain": (-22, -15, 2600, -3, 8),
    "street": (-24, -17, 450, -30, 8),
    "horn": (-20, -12, 2200, -6, None),
    "tick_on": (None, None, 2200, -3, None),
    "tick_off": (None, None, 1800, -5, None),
    "starter": (-24, -14, 1400, -10, None),
    "stop": (-26, -14, 900, -14, None),
}


def read_wav(path):
    with wave.open(str(path), "rb") as source:
        rate = source.getframerate()
        frames = source.readframes(source.getnframes())
    return rate, np.frombuffer(frames, "<i2").astype(float) / 32767.0


def rms(x):
    return float(np.sqrt(np.mean(np.square(x))) + 1e-12)


def db(x):
    return float(20 * np.log10(max(x, 1e-12)))


def power_spectrum(x, rate, segment=2048):
    """طيف ويلش (نوافذ متداخلة بنافذة هان): مستقر بما يكفي لقياس الطنين."""
    segment = min(segment, len(x))
    hop = segment // 2
    window = np.hanning(segment)
    total = np.zeros(segment // 2 + 1)
    count = 0
    for start in range(0, len(x) - segment + 1, hop):
        total += np.abs(np.fft.rfft(x[start:start + segment] * window)) ** 2
        count += 1
    return np.fft.rfftfreq(segment, 1 / rate), total / max(count, 1)


def centroid(f, p):
    return float((f * p).sum() / p.sum())


def rolloff(f, p, share=0.85):
    return float(f[np.searchsorted(np.cumsum(p), share * p.sum())])


def above_db(f, p, hz):
    return 10 * np.log10(max(p[f >= hz].sum() / p.sum(), 1e-12))


def tonal_db(f, p):
    """أعلى قمة فوق وسيط ثلث أوكتاف حولها، بين 60 هرتز و 6 كيلوهرتز."""
    worst = 0.0
    for i in range(len(f)):
        if f[i] < 60 or f[i] > min(6000, f[-1] * 0.9):
            continue
        band = (f > f[i] / 1.12) & (f < f[i] * 1.12)
        worst = max(worst, 10 * np.log10(p[i] / np.median(p[band])))
    return worst


def phone(x, rate):
    spectrum = np.fft.rfft(x)
    f = np.fft.rfftfreq(len(x), 1 / rate)
    ratio = (f / PHONE_HZ) ** 4
    return np.fft.irfft(spectrum * np.sqrt(ratio / (1 + ratio)), len(x))


def seam_ratio(x):
    """قفزة الالتحام مقسومة على أكبر قفزة بين عيّنتين داخل الملف. 1 أو أقل: لا يميزها شيء عن موجته."""
    steps = np.abs(np.diff(x))
    return float(abs(x[0] - x[-1]) / (np.max(steps) + 1e-12))


def envelope_db(x, rate, window_s):
    size = int(rate * window_s)
    blocks = len(x) // size
    return np.array([db(rms(x[i * size:(i + 1) * size])) for i in range(blocks)])


def main():
    quiet = "--quiet" in sys.argv
    failures = []

    def check(ok, message):
        if not ok:
            failures.append(message)

    doc = json.loads(DATA.read_text(encoding="utf-8"))
    levels = doc["levels"]
    rows = []
    files = []
    engine = doc["engine"]
    max_shift = float(engine["max_shift"])

    # ---- المحرك
    layers = engine["layers"]
    rpms = [float(layer["rpm"]) for layer in layers]
    for low, high in zip(rpms, rpms[1:]):
        check(high / low < max_shift ** 2 / 1.05,
              f"engine layers {low:.0f} and {high:.0f} rpm are too far apart for a ±{(max_shift - 1) * 100:.0f}% shift")
    idle_phone_db = None
    for layer in layers:
        for kind in ("base", "load"):
            name = layer[kind]["file"]
            rate, x = read_wav(AUDIO / name)
            files.append(name)
            cycle = int(layer["cycle_samples"])
            check(len(x) == cycle * int(layer["cycles"]), f"{name}: length is not a whole number of engine cycles")
            f, p = power_spectrum(x, rate)
            row = measure(name, rate, x, f, p, True)
            budget = BUDGET["engine_" + kind]
            apply_budget(check, name, row, budget)
            cycles = x[:cycle * int(layer["cycles"])].reshape(-1, cycle)
            corr = np.mean([np.corrcoef(a, b)[0, 1] for a, b in zip(cycles, cycles[1:])])
            row["cycle_corr"] = corr
            # مكوّنات نصف الرتبة: خطوط عند مضاعفات (الدورات/120) بين خطوط الاحتراق (الدورات/30).
            spec = np.abs(np.fft.rfft(x)) ** 2
            k = int(layer["cycles"])                       # خط الدورة الواحدة في الطيف = k
            orders = {o: spec[o * k] for o in range(1, 41)}
            firing = sum(v for o, v in orders.items() if o % 4 == 0)
            half = sum(v for o, v in orders.items() if o % 4 != 0)
            row["half_order_db"] = 10 * np.log10(half / firing)
            if kind == "base":
                check(0.55 < corr < 0.985, f"{name}: cycle-to-cycle correlation {corr:.3f} (1.0 = a buzzer, low = not an engine)")
                check(-30 < row["half_order_db"] < -3, f"{name}: half-order components {row['half_order_db']:.1f} dB")
            if kind == "base" and layer is layers[0]:
                idle_phone_db = levels["engine_idle_db"] + row["phone_db"] - row["rms_db"]
            rows.append(row)

    # ---- البقية
    for sound_id, info in doc["sounds"].items():
        name = info["file"]
        rate, x = read_wav(AUDIO / name)
        files.append(name)
        f, p = power_spectrum(x, rate, 2048 if len(x) > 4096 else 512)
        row = measure(name, rate, x, f, p, bool(info["loop"]))
        apply_budget(check, name, row, BUDGET[sound_id])
        if BUDGET[sound_id][4] is not None:
            row["tonal_db"] = tonal_db(f, p)
            check(row["tonal_db"] <= BUDGET[sound_id][4], f"{name}: tonal peak {row['tonal_db']:.1f} dB above its noise")
        if not info["loop"]:
            check(abs(x[0]) < 0.01 and abs(x[-1]) < 0.01, f"{name}: a one-shot must start and end at silence")
        if sound_id == "street":
            quarter = envelope_db(x, rate, 0.25)
            seconds = envelope_db(x, rate, 1.0)
            row["step_db"] = float(np.max(np.abs(np.diff(np.append(quarter, quarter[0])))))
            row["swell_db"] = float(seconds.max() - seconds.min())
            check(row["step_db"] <= 2.5, f"{name}: a sudden change of {row['step_db']:.1f} dB within a quarter second")
            check(2.0 <= row["swell_db"] <= 9.0, f"{name}: swells of {row['swell_db']:.1f} dB (want 2..9)")
            street_db = levels["street_db"]
            check(levels["engine_idle_db"] - street_db >= AMBIENCE_BELOW_ENGINE_DB,
                  f"street {street_db} dB is less than {AMBIENCE_BELOW_ENGINE_DB} dB under engine idle")
            street_phone = street_db + row["phone_db"] - row["rms_db"]
            row["below_idle_phone_db"] = idle_phone_db - street_phone
            check(row["below_idle_phone_db"] >= AMBIENCE_BELOW_ENGINE_DB,
                  f"street on a phone speaker is only {row['below_idle_phone_db']:.1f} dB under engine idle")
        rows.append(row)

    sweep, sweep_step = engine_sweep(doc)
    check(sweep_step <= SWEEP_STEP_DB, f"engine sweep: level jumps {sweep_step:.2f} dB between consecutive 100 ms windows")
    if "--sweep" in sys.argv:
        # للاستماع على جهاز آخر: تسارع محاكى بطبقة الأساس، خارج المستودع.
        target = ROOT / "build" / "engine_sweep.wav"
        target.parent.mkdir(exist_ok=True)
        pcm = np.clip(sweep * 32767, -32768, 32767).astype("<i2")
        with wave.open(str(target), "wb") as out:
            out.setnchannels(1)
            out.setsampwidth(2)
            out.setframerate(22050)
            out.writeframes(pcm.tobytes())

    total_kb = sum((AUDIO / name).stat().st_size for name in files) / 1024
    check(total_kb <= MAX_TOTAL_KB, f"generated audio is {total_kb:.0f} KB (budget {MAX_TOTAL_KB} KB)")

    if not quiet:
        print(f"{'file':26} {'s':>5} {'peak':>6} {'rms':>6} {'phone':>6} {'centr':>6} {'roll85':>6} {'>2k':>6} {'seam':>5}  extra")
        for row in rows:
            extra = "  ".join(f"{k}={row[k]:.3g}" for k in ("cycle_corr", "half_order_db", "tonal_db", "step_db", "swell_db", "below_idle_phone_db") if k in row)
            seam = f"{row['seam']:.2f}" if row["seam"] is not None else "-"
            print(f"{row['name']:26} {row['seconds']:5.2f} {row['peak_db']:6.1f} {row['rms_db']:6.1f} {row['phone_db']:6.1f} "
                  f"{row['centroid']:6.0f} {row['rolloff']:6.0f} {row['above_2k']:6.1f} {seam:>5}  {extra}")
        print(f"total {total_kb:.0f} KB in {len(files)} files; engine sweep 750->6200 rpm: largest step between 100 ms windows {sweep_step:.2f} dB")
    for message in failures:
        print("AUDIO CHECK FAILED:", message)
    if failures:
        return 1
    print(f"AUDIO OK ({len(files)} files, {total_kb:.0f} KB)")
    return 0


def crossfade_weights(layer_rpm, max_shift, rpm):
    """نسخة من EngineSound.weights (scripts/audio/engine_sound.gd) لمحاكاة المحرك خارج اللعبة."""
    out = np.zeros(len(layer_rpm))
    if rpm <= layer_rpm[0]:
        out[0] = 1
        return out
    if rpm >= layer_rpm[-1]:
        out[-1] = 1
        return out
    low = max(i for i in range(len(layer_rpm) - 1) if rpm >= layer_rpm[i])
    a, b = np.log(layer_rpm[low]), np.log(layer_rpm[low + 1])
    half = max((np.log(max_shift) - (b - a) * 0.5) * 0.9, 0.001)
    t = np.clip((np.log(rpm) - ((a + b) * 0.5 - half)) / (2 * half), 0, 1)
    t = t * t * (3 - 2 * t)
    out[low], out[low + 1] = np.cos(t * np.pi / 2), np.sin(t * np.pi / 2)
    return out


def engine_sweep(doc, seconds=8.0, rate=22050):
    """يحاكي تسارعاً من 750 إلى 6200 دورة بضغط كامل كما تمزجه اللعبة (طبقة الأساس، حدّة بالتمديد،
    أوزان منعَّمة كل إطار). يعيد الإشارة وأكبر قفزة في مستواها بين نافذتين متتاليتين (كل 50 ميلي ثانية):
    قفزة كبيرة تعني أن المزج بين حلقتين يُسمع تبدّلاً."""
    layers = doc["engine"]["layers"]
    layer_rpm = [float(layer["rpm"]) for layer in layers]
    max_shift = float(doc["engine"]["max_shift"])
    sources = [read_wav(AUDIO / layer["base"]["file"]) for layer in layers]
    rms_db = [float(layer["base"]["rms_db"]) for layer in layers]
    n = int(seconds * rate)
    t = np.arange(n) / rate
    rpm = 750 * (6200 / 750) ** (t / seconds)
    out = np.zeros(n)
    frame = rate // 60
    gains = crossfade_weights(layer_rpm, max_shift, rpm[0])
    positions = np.zeros(len(layers))
    for start in range(0, n, frame):
        stop = min(start + frame, n)
        target = crossfade_weights(layer_rpm, max_shift, rpm[start])
        new_gains = gains + (target - gains) * (1 - np.exp(-(1 / 60) / 0.05))
        ramp = np.linspace(0, 1, stop - start, endpoint=False)
        for i, (src_rate, src) in enumerate(sources):
            if gains[i] < 1e-4 and new_gains[i] < 1e-4:
                continue
            pitch = np.clip(rpm[start] / layer_rpm[i], 1 / max_shift, max_shift)
            step = pitch * src_rate / rate
            where = positions[i] + step * np.arange(stop - start)
            index = np.floor(where).astype(int)
            frac = where - index
            chunk = src[index % len(src)] * (1 - frac) + src[(index + 1) % len(src)] * frac
            level = 10 ** ((-20.0 - rms_db[i]) / 20)
            out[start:stop] += chunk * level * (gains[i] + (new_gains[i] - gains[i]) * ramp)
            positions[i] = (positions[i] + step * (stop - start)) % len(src)
        gains = new_gains
    # المستوى هنا ثابت (-20 لكل حلقة): ما يتغير هو ما يضيفه المزج وحده. نافذة 100 ميلي ثانية تحوي ثلاث
    # نبضات احتراق على الأقل عند الخمول، فلا تُحسب النبضات نفسها قفزات.
    window = int(rate * 0.1)
    hop = int(rate * 0.05)
    levels = np.array([db(rms(out[i:i + window])) for i in range(0, n - window, hop)])
    return out, float(np.max(np.abs(np.diff(levels))))


def measure(name, rate, x, f, p, loop):
    return {
        "name": name,
        "seconds": len(x) / rate,
        "peak_db": db(np.max(np.abs(x))),
        "rms_db": db(rms(x)),
        "phone_db": db(rms(phone(x, rate))),
        "centroid": centroid(f, p),
        "rolloff": rolloff(f, p),
        "above_2k": above_db(f, p, 2000),
        "seam": seam_ratio(x) if loop else None,
    }


def apply_budget(check, name, row, budget):
    low, high, max_centroid, max_above, _ = budget
    check(row["peak_db"] <= PEAK_CEILING_DB, f"{name}: peak {row['peak_db']:.2f} dBFS clips")
    if low is not None:
        check(low <= row["rms_db"] <= high, f"{name}: RMS {row['rms_db']:.1f} dBFS outside {low}..{high}")
    check(row["centroid"] <= max_centroid, f"{name}: spectral centroid {row['centroid']:.0f} Hz above {max_centroid}")
    check(row["above_2k"] <= max_above, f"{name}: {row['above_2k']:.1f} dB of its energy above 2 kHz (max {max_above})")
    if row["seam"] is not None:
        check(row["seam"] <= 1.0, f"{name}: the loop seam jumps {row['seam']:.2f}x its largest steps")


if __name__ == "__main__":
    sys.exit(main())
