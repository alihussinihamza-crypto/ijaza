#!/usr/bin/env python3
"""يولّد أصوات القيادة كلها ملفات WAV صغيرة في assets/audio/، ويكتب data/audio.json.

    python3 tools/make_audio.py      ثم   godot --headless --import

حتمي: البذور ثابتة، فالتشغيل مرتين يعطي الملفات نفسها بايتاً ببايت. numpy وحده، بلا مكتبة صوت.
الحلقات تُبنى دائرية (ترشيح في مجال التردد على طول الحلقة كلها، والأحداث تلتف على نهايتها)،
فآخر عيّنة تتصل بأولها كأنها عيّنة تالية: لا طقّة ولا مزج عند الالتحام.
القياسات وحدودها في tools/check_audio.py. القرار 170 في docs/DECISIONS.md.

المحرك: لكل سرعة دوران من ست حلقتان، «أساس» (المحرك وحده) و«حِمل» (ما يضيفه ضغط الوقود: نبضات أحدّ
وهدير سحب وعادم). أربع أسطوانات بأربعة أشواط: نبضتا احتراق في كل دورة (التردد = الدورات/60×2)،
وفروق ثابتة بين الأسطوانات تُخرج مكوّنات نصف الرتبة، وفروق عشوائية من دورة لأخرى. اللعبة تمزج
حلقتين متجاورتين بحسب الدورات، ولا تحرّك حدّة أي حلقة أكثر من 30% (EngineSound).
"""
import json
import sys
import wave
from pathlib import Path

import numpy as np

ROOT = Path(__file__).resolve().parent.parent
OUT = ROOT / "assets" / "audio"
DATA = ROOT / "data" / "audio.json"

ENGINE_RATE = 16000
## سرعات الحلقات الاسمية. النسبة بين كل اثنتين 1.45: مع حدّ 30% يبقى بينهما مجال مزج.
ENGINE_POINTS = [800, 1160, 1680, 2440, 3540, 5130]
## طول كل حلقة بالثواني تقريباً (يُقرَّب إلى عدد صحيح من الدورات): الخمول أطول، ففرقه بين الدورات أوضح.
ENGINE_LOOP_S = [1.2, 0.9, 0.75, 0.6, 0.5, 0.45]
MAX_SHIFT = 1.3

## المستويات المقصودة عند الخرج (RMS بالديسيبل من أقصى الإشارة، قبل مسارَي الموسيقى والمؤثرات).
## اللعبة تضبط volume_db = المستوى - rms_db للملف، فتبقى النسب كما هنا مهما كان تطبيع الملف.
LEVELS = {
    "engine_idle_db": -20.0,      # الأساس عند الخمول
    "engine_rpm_gain_db": 8.0,    # زيادة الأساس من الخمول إلى 6000 دورة
    "engine_load_db": -21.0,      # طبقة الحِمل عند ضغط كامل (فوق الأساس)
    "engine_overrun_db": -3.0,    # الأساس حين يُرفع القدم والدورات عالية: أخفت
    "road_db": -30.0,             # إطارات على الإسفلت عند 100 كم/س
    "wind_db": -31.0,             # هواء عند 120 كم/س والنافذة مغلقة
    "window_open_db": 6.0,        # النافذة مفتوحة: الهواء والشارع والمطر أعلى
    "squeal_db": -27.0,           # صرير الانزلاق الكامل
    "rain_db": -34.0,             # المطر على السقف
    "street_db": -44.0,           # أجواء مركز المدينة نهاراً؛ الحي (مقدار 0.55) أخفض بـ 5 dB
    "street_night_db": -6.0,      # ليلاً الشارع أهدأ
    "horn_db": -15.0,
    "tick_peak_db": -15.0,        # قمة طقطقة الإشارة
    "starter_db": -20.0,
    "stop_db": -22.0,
    "music_db": -2.0,             # موسيقى القائمة (الملف مطبَّع إلى -16 LUFS عند التحويل، القرار 171)
}


# ---------------------------------------------------------------- أدوات

def freqs(n, rate):
    return np.fft.rfftfreq(n, 1.0 / rate)


def circular_filter(signal, rate, gain):
    """يرشّح الإشارة كأنها دورية: ضرب في مجال التردد على طول الحلقة كلها. gain(f) -> مقدار."""
    spectrum = np.fft.rfft(signal)
    return np.fft.irfft(spectrum * gain(freqs(len(signal), rate)), len(signal))


def lowpass(f, cutoff, order=2):
    return 1.0 / np.sqrt(1.0 + (f / cutoff) ** (2 * order))


def highpass(f, cutoff, order=2):
    ratio = (np.maximum(f, 1e-6) / cutoff) ** order
    return ratio / np.sqrt(1.0 + ratio ** 2)


def resonance(f, center, q):
    safe = np.maximum(f, 1e-3)
    return 1.0 / np.sqrt(1.0 + (q * (safe / center - center / safe)) ** 2)


def pink(f, floor=20.0):
    return np.sqrt(floor / np.maximum(f, floor))


def noise(n, rate, rng, gain):
    shaped = circular_filter(rng.standard_normal(n), rate, gain)
    return shaped / rms(shaped)


def smooth_periodic(n, rng, max_cycles, slope=1.0):
    """تغيّر بطيء عشوائي يعود إلى أوله في آخر الحلقة: مكوّنات بين دورة و max_cycles على طولها."""
    spectrum = np.zeros(n // 2 + 1, complex)
    for k in range(1, max_cycles + 1):
        spectrum[k] = rng.standard_normal() + 1j * rng.standard_normal()
        spectrum[k] /= k ** slope
    wave_ = np.fft.irfft(spectrum, n)
    return wave_ / (np.std(wave_) + 1e-12)


def place(n, rate, times, amps, kernel, length_s):
    """يضع نسخة من kernel(t) عند كل زمن، ملتفّة على نهاية الحلقة."""
    out = np.zeros(n)
    span = int(length_s * rate) + 2
    for start, amp in zip(times, amps):
        first = int(np.floor(start * rate))
        index = np.arange(first, first + span)
        local = index / rate - start
        values = np.where(local >= 0.0, kernel(np.maximum(local, 0.0)), 0.0)
        np.add.at(out, index % n, amp * values)
    return out


def rms(x):
    return float(np.sqrt(np.mean(np.square(x))) + 1e-12)


def db(x):
    return float(20.0 * np.log10(max(x, 1e-12)))


def fade_edges(x, rate, fade_in_s, fade_out_s):
    out = x.copy()
    a = max(1, int(fade_in_s * rate))
    b = max(1, int(fade_out_s * rate))
    out[:a] *= 0.5 - 0.5 * np.cos(np.linspace(0, np.pi, a))
    out[-b:] *= 0.5 + 0.5 * np.cos(np.linspace(0, np.pi, b))
    return out


def normalize(x, target_rms_db, ceiling_db=-1.5):
    """إلى RMS مقصود، إلا إن تجاوزت القمة السقف فتُخفض حتى السقف."""
    gain = 10 ** (target_rms_db / 20) / rms(x)
    peak = np.max(np.abs(x)) * gain
    ceiling = 10 ** (ceiling_db / 20)
    if peak > ceiling:
        gain *= ceiling / peak
    return x * gain


def write_wav(path, samples, rate, loop):
    """WAV أحادي 16 بت. الحلقات تحمل مقطع smpl بنقطتي الحلقة فيقرؤه مستورد Godot."""
    pcm = np.clip(np.round(samples * 32767.0), -32768, 32767).astype("<i2")
    path.parent.mkdir(parents=True, exist_ok=True)
    with wave.open(str(path), "wb") as out:
        out.setnchannels(1)
        out.setsampwidth(2)
        out.setframerate(rate)
        out.writeframes(pcm.tobytes())
    if loop:
        smpl = np.array([0, 0, int(1e9 / rate), 60, 0, 0, 0, 1, 0], "<u4").tobytes()
        smpl += np.array([0, 0, 0, len(pcm) - 1, 0, 0], "<u4").tobytes()
        raw = bytearray(path.read_bytes())
        raw += b"smpl" + len(smpl).to_bytes(4, "little") + smpl
        raw[4:8] = (len(raw) - 8).to_bytes(4, "little")
        path.write_bytes(bytes(raw))
    return pcm.astype(float) / 32767.0


# ---------------------------------------------------------------- المحرك

def exhaust_response(f, bright_hz):
    """لون عام للمحرك (للمشغّل والإطفاء): رنينات عريضة وقطع عالٍ يحدد السطوع."""
    body = 0.25
    for center, gain, q in [(95, 0.45, 1.4), (240, 0.55, 2.2), (520, 0.9, 2.4), (1150, 0.65, 2.2), (2400, 0.22, 2.0)]:
        body = body + gain * resonance(f, center, q)
    return body * highpass(f, 40, 2) * lowpass(f, bright_hz, 2)


## أنماط رنين أنبوب العادم وحجرات الكاتم: (التردد، زمن الخمود بالثانية، الشدة في الأساس، الشدة في الحِمل).
## كل احتراق يقرعها فترنّ بعده بضع ميلي ثوانٍ («براب» المحرك). تُبنى سببية في الزمن: الترشيح في
## مجال التردد بلا طور كان يرنّ قبل النبضة وبعدها معاً، فيُسمع صفيراً لا انفجاراً.
PIPE_MODES = [(175, 0.010, 0.75, 0.5), (410, 0.0075, 1.0, 1.0), (690, 0.005, 0.7, 0.9),
              (1050, 0.0035, 0.42, 0.75), (1550, 0.0024, 0.25, 0.55), (2300, 0.0015, 0.1, 0.3)]


def modal_kernel(rng, column, attack_s, rpm):
    phases = rng.uniform(0, 2 * np.pi, len(PIPE_MODES))
    # النمط الأدنى يقع على تردد الاحتراق عند الدورات العالية فيطنّ وحده: يخفت معها.
    lowest = float(np.interp(rpm, [800, 5000], [1.0, 0.35]))

    def kernel(t):
        out = np.zeros_like(t)
        for index, ((hz, decay, *gains), phase) in enumerate(zip(PIPE_MODES, phases)):
            gain = gains[column] * (lowest if index == 0 else 1.0)
            out += gain * np.sin(2 * np.pi * hz * t + phase) * np.exp(-t / decay)
        return out * (1.0 - np.exp(-t / attack_s))
    return kernel


def blowdown_kernel(width):
    """نبضة ضغط ناعمة: ترتفع في ربع عرضها، تهبط، ثم انخفاض أصغر (سحب) فلا يبقى ضغط مستمر."""
    def kernel(t):
        x = t / width
        rise = np.sin(0.5 * np.pi * np.clip(x / 0.25, 0, 1)) ** 2
        fall = np.where(x < 0.25, 1.0, 0.5 + 0.5 * np.cos(np.pi * np.clip((x - 0.25) / 0.75, 0, 1)))
        suction = np.where(x > 1.0, np.sin(np.pi * np.clip((x - 1.0) / 1.2, 0, 1)) ** 2, 0.0)
        return rise * fall - 0.42 * suction
    return kernel


def render_engine(nominal_rpm, loop_s, seed):
    rate = ENGINE_RATE
    rng = np.random.default_rng(seed)
    cycle = int(round(rate * 120.0 / nominal_rpm))      # دورة الأشواط الأربعة = دورتان للعمود
    rpm = rate * 120.0 / cycle
    cycles = max(4, int(round(loop_s * rate / cycle)))
    n = cycles * cycle
    interval_s = cycle / 4.0 / rate                      # بين احتراقين
    # فرق ثابت بين الأسطوانات (يتكرر كل دورتين: مكوّنات نصف الرتبة)، وفرق عشوائي من دورة لأخرى.
    cylinder_amp = 1.0 + 0.08 * rng.standard_normal(4)
    cylinder_time = 0.015 * rng.standard_normal(4)
    variation = float(np.interp(rpm, [800, 5000], [0.11, 0.045]))
    times, amps = [], []
    for c in range(cycles):
        for j in range(4):
            jitter = cylinder_time[j] + 0.008 * rng.standard_normal()
            times.append((c * cycle) / rate + (j + jitter) * interval_s)
            amps.append(cylinder_amp[j] * (1.0 + variation * rng.standard_normal()))
    times = np.array(times) % (n / rate)
    amps = np.array(amps)

    def burst(width):
        return lambda t: np.exp(-t / width)

    smooth_top = lambda f: lowpass(f, 1400.0 + 0.25 * rpm, 2) * highpass(f, 35, 2)
    # الدفعة المنخفضة: نبضة التفريغ بعرض ثلث الفاصل بين احتراقين.
    width = float(np.clip(0.3 * interval_s, 0.002, 0.011))
    body = place(n, rate, times, amps, blowdown_kernel(width), width * 2.3)
    ring_length = 6 * PIPE_MODES[0][1]
    ring = place(n, rate, times, amps, modal_kernel(rng, 0, 0.0004, rpm), ring_length)
    base = circular_filter(body / rms(body) + 1.1 * ring / rms(ring), rate, smooth_top)
    # هدير الاحتراق: ضجيج في حزمة متوسطة تحمله النبضات نفسها.
    roar_env = place(n, rate, times, amps, burst(0.35 * interval_s), interval_s * 3) + 0.25
    roar = noise(n, rate, rng, lambda f: highpass(f, 260, 2) * lowpass(f, 2400, 2) * pink(f, 300)) * roar_env
    # صمامات وأجزاء متحركة: طقطقة خفيفة جداً تجعله آلة لا نغمة.
    valve_times = (times + 0.5 * interval_s) % (n / rate)
    mech_env = place(n, rate, valve_times, np.ones_like(amps), burst(0.0012), 0.01) + 0.1
    mech = noise(n, rate, rng, lambda f: highpass(f, 2200, 2) * lowpass(f, 5000, 2)) * mech_env
    base_layer = base / rms(base) + 0.22 * roar / rms(roar) + 0.035 * mech / rms(mech)

    # طبقة الحِمل: الأحداث نفسها (فتبقى متزامنة مع الأساس) بأنماط أسطع وهدير سحب وعادم أعلى.
    bark = place(n, rate, times, amps ** 1.5, modal_kernel(rng, 1, 0.00025, rpm), ring_length)
    bark = circular_filter(bark, rate, lambda f: lowpass(f, 3200, 2) * highpass(f, 120, 2))
    intake_env = place(n, rate, times, amps ** 2, burst(0.25 * interval_s), interval_s * 3) + 0.35
    intake = noise(n, rate, rng, lambda f: highpass(f, 350, 2) * lowpass(f, 3600, 2) * pink(f, 400)) * intake_env
    load_layer = bark / rms(bark) + 0.6 * intake / rms(intake)
    return rpm, cycle, cycles, normalize(base_layer, -18.0), normalize(load_layer, -18.0)


# ---------------------------------------------------------------- الطريق والجو

def render_road(rng):
    rate, seconds = 11025, 4.0
    n = int(rate * seconds)
    shape = lambda f: pink(f, 120) * highpass(f, 70, 2) * (0.35 + resonance(f, 650, 0.9)) * lowpass(f, 1600, 2)
    rumble = noise(n, rate, rng, shape)
    # خشونة الإسفلت: تغيّر بطيء في الشدة.
    grain = 1.0 + 0.12 * smooth_periodic(n, rng, 12)
    return rate, normalize(rumble * grain, -18.0)


def render_wind(rng):
    rate, seconds = 11025, 5.0
    n = int(rate * seconds)
    air = noise(n, rate, rng, lambda f: pink(f, 200) * highpass(f, 150, 2) * lowpass(f, 1400, 2))
    gusts = np.clip(1.0 + 0.3 * smooth_periodic(n, rng, 4), 0.4, 2.0)
    return rate, normalize(air * gusts, -18.0)


def render_squeal(rng):
    rate, seconds = 16000, 2.0
    n = int(rate * seconds)
    t = np.arange(n) / rate
    base_hz = 980.0                                       # base_hz × seconds عدد صحيح: الطور يعود إلى أوله
    drift = 60.0 * smooth_periodic(n, rng, 6)
    drift -= drift.mean()
    phase = 2 * np.pi * np.cumsum(base_hz + drift) / rate
    phase -= phase[-1] - 2 * np.pi * base_hz * seconds    # يغلق الطور على عدد صحيح من الدورات
    tone = np.sin(phase) + 0.3 * np.sin(2 * phase) + 0.08 * np.sin(3 * phase)
    tone *= np.clip(1.0 + 0.25 * smooth_periodic(n, rng, 10), 0.3, 1.7)
    hiss = noise(n, rate, rng, lambda f: resonance(f, 1000, 5) + 0.5 * resonance(f, 2000, 5))
    mixed = tone / rms(tone) + 0.35 * hiss
    _ = t
    return rate, normalize(circular_filter(mixed, rate, lambda f: lowpass(f, 3500, 2)), -18.0)


def render_rain(rng):
    rate, seconds = 16000, 5.0
    n = int(rate * seconds)
    wash = noise(n, rate, rng, lambda f: pink(f, 400) * highpass(f, 300, 2) * lowpass(f, 4500, 2))
    count = int(seconds * 220)
    times = rng.uniform(0, seconds, count)
    amps = rng.lognormal(0.0, 0.55, count) * rng.choice([-1.0, 1.0], count)
    drops = np.zeros(n)
    for hz_low, hz_high, share in [(1200, 2400, 0.6), (2400, 3800, 0.4)]:
        pick = rng.random(count) < share
        hz = rng.uniform(hz_low, hz_high)
        kernel = lambda t, hz=hz: np.sin(2 * np.pi * hz * t) * np.exp(-t / 0.0025) * np.minimum(t / 0.0004, 1.0)
        drops += place(n, rate, times[pick], amps[pick], kernel, 0.02)
    drops = circular_filter(drops, rate, lambda f: lowpass(f, 4500, 2) * highpass(f, 500, 1))
    return rate, normalize(wash + 0.5 * drops / rms(drops), -18.0)


def render_street(rng):
    """أجواء مدينة بعيدة: هدير مرور منخفض، تعلو عليه مركبات تمر بعيداً ببطء. بلا منبّهات ولا صفارات."""
    rate, seconds = 11025, 14.0
    n = int(rate * seconds)
    t = np.arange(n) / rate
    bed = noise(n, rate, rng, lambda f: pink(f, 40) * highpass(f, 45, 2) * lowpass(f, 420, 4))
    presence = noise(n, rate, rng, lambda f: highpass(f, 300, 2) * lowpass(f, 800, 4))
    drift = 1.0 + 0.12 * smooth_periodic(n, rng, 3)
    mix = (bed + 0.22 * presence) * drift
    # مركبات تمر بعيداً: انتفاخ بطيء (غاوسي بعرض ثانيتين تقريباً)، ملتف على الحلقة.
    for _ in range(6):
        center = rng.uniform(0, seconds)
        width = rng.uniform(1.4, 2.6)
        distance = (t - center + seconds / 2) % seconds - seconds / 2
        envelope = np.exp(-0.5 * (distance / width) ** 2)
        cutoff = rng.uniform(450, 750)
        swish = noise(n, rate, rng, lambda f, c=cutoff: pink(f, 60) * highpass(f, 60, 2) * lowpass(f, c, 3))
        mix += rng.uniform(0.6, 1.0) * envelope * swish
    return rate, normalize(mix, -20.0)


# ---------------------------------------------------------------- أصوات قصيرة

def render_horn():
    rate = 22050
    n = 4410                                              # 0.2 ث = 21 دورة من 105 هرتز (420 و 525 بنسبة 4:5)
    t = np.arange(n) / rate
    tones = np.sin(2 * np.pi * 420 * t) + 0.85 * np.sin(2 * np.pi * 525 * t)
    driven = np.tanh(1.6 * tones)
    voiced = circular_filter(driven, rate, lambda f: (0.6 + resonance(f, 2100, 1.3)) * lowpass(f, 4200, 2) * highpass(f, 250, 2))
    return rate, normalize(voiced, -16.0)


def render_tick(low):
    """طقطقة مرحّل الإشارة: أنماط قصيرة مخمَّدة حول 1 كيلوهرتز، بلا نغمة صافية حادة."""
    rate = 22050
    n = int(rate * 0.045)
    t = np.arange(n) / rate
    modes = [(820, 0.006, 1.0), (1650, 0.004, 0.6), (2900, 0.0025, 0.3)] if low else \
        [(1050, 0.005, 1.0), (2100, 0.0035, 0.55), (3400, 0.002, 0.25)]
    click = sum(a * np.sin(2 * np.pi * hz * t) * np.exp(-t / d) for hz, d, a in modes)
    click *= np.minimum(t / 0.0003, 1.0)
    click = fade_edges(click, rate, 0.0002, 0.012)
    return rate, click / np.max(np.abs(click)) * 10 ** (-1.5 / 20)


def render_starter(rng):
    """المشغّل: محرك كهربائي يدير المحرك ببطء (ضغط الأسطوانات يبطئه كل ربع دورة)، ثم يلتقط المحرك."""
    rate, seconds = 16000, 0.8
    n = int(rate * seconds)
    t = np.arange(n) / rate
    crank_hz = 230 / 60 * 2                               # نحو 7.7 ضغطة في الثانية
    load = 0.5 + 0.5 * np.cos(2 * np.pi * crank_hz * t)
    whine_hz = 140 + 30 * np.minimum(t / 0.15, 1.0) - 18 * load
    phase = 2 * np.pi * np.cumsum(whine_hz) / rate
    whine = sum(np.sin(k * phase) / k for k in range(1, 8))
    whine += 0.4 * noise(n, rate, rng, lambda f: highpass(f, 400, 2) * lowpass(f, 2500, 2))
    whine *= 0.55 + 0.45 * (1 - load)
    crank = whine * np.clip((0.62 - t) / 0.08, 0.0, 1.0)
    # الالتقاط: ثلاث نبضات احتراق تتسارع.
    catch_times = np.array([0.56, 0.62, 0.665, 0.70, 0.73])
    pulses = place(n, rate, catch_times, np.linspace(1.0, 0.7, 5), lambda x: (x / 0.0012) * np.exp(1 - x / 0.0012), 0.02)
    fired = circular_filter(pulses, rate, lambda f: exhaust_response(f, 1800))
    out = crank / rms(crank) + 1.2 * fired / (np.max(np.abs(fired)) + 1e-9) * 3
    return rate, normalize(fade_edges(out, rate, 0.01, 0.08), -18.0)


def render_stop(rng):
    """الإطفاء: آخر نبضات تتباطأ وارتجاف قصير، ثم سكون."""
    rate, seconds = 16000, 0.5
    n = int(rate * seconds)
    times = np.array([0.0, 0.05, 0.11, 0.19, 0.29])
    pulses = place(n, rate, times + 0.005, np.array([1.0, 0.8, 0.6, 0.4, 0.22]),
                   lambda x: (x / 0.0016) * np.exp(1 - x / 0.0016), 0.03)
    body = circular_filter(pulses, rate, lambda f: exhaust_response(f, 1100))
    shudder = noise(n, rate, rng, lambda f: highpass(f, 60, 2) * lowpass(f, 300, 2)) * np.exp(-np.arange(n) / rate / 0.12)
    out = body / (np.max(np.abs(body)) + 1e-9) + 0.15 * shudder
    return rate, normalize(fade_edges(out, rate, 0.003, 0.15), -20.0)


# ---------------------------------------------------------------- الكتابة

def measured(samples):
    return {"rms_db": round(db(rms(samples)), 2), "peak_db": round(db(np.max(np.abs(samples))), 2)}


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    doc = {
        "_note": "Written by tools/make_audio.py. Edit LEVELS there and re-run, then godot --headless --import.",
        "levels": LEVELS,
        "engine": {"max_shift": MAX_SHIFT, "layers": []},
        "sounds": {},
    }
    total = 0
    for index, (nominal, loop_s) in enumerate(zip(ENGINE_POINTS, ENGINE_LOOP_S)):
        rpm, cycle, cycles, base, load = render_engine(nominal, loop_s, 1000 + index)
        layer = {"rpm": round(rpm, 3), "cycle_samples": cycle, "cycles": cycles, "rate": ENGINE_RATE}
        for kind, samples in [("base", base), ("load", load)]:
            name = f"engine_{nominal:04d}_{kind}.wav"
            stored = write_wav(OUT / name, samples, ENGINE_RATE, True)
            layer[kind] = {"file": name, **measured(stored)}
            total += (OUT / name).stat().st_size
        doc["engine"]["layers"].append(layer)

    rng = np.random.default_rng(7)
    jobs = [
        ("road", render_road(rng), True),
        ("wind", render_wind(rng), True),
        ("squeal", render_squeal(rng), True),
        ("rain", render_rain(rng), True),
        ("street", render_street(rng), True),
        ("horn", render_horn(), True),
        ("tick_on", render_tick(False), False),
        ("tick_off", render_tick(True), False),
        ("starter", render_starter(rng), False),
        ("stop", render_stop(rng), False),
    ]
    for sound_id, (rate, samples), loop in jobs:
        name = f"{sound_id}.wav"
        stored = write_wav(OUT / name, samples, rate, loop)
        doc["sounds"][sound_id] = {"file": name, "rate": rate, "loop": loop, "seconds": round(len(stored) / rate, 4), **measured(stored)}
        total += (OUT / name).stat().st_size

    DATA.write_text(json.dumps(doc, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    print(f"wrote {len(doc['engine']['layers']) * 2 + len(jobs)} files, {total / 1024:.0f} KB, and {DATA.relative_to(ROOT)}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
