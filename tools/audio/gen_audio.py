#!/usr/bin/env python3
"""Erzeugt alle Audio-Assets reproduzierbar nach game/assets/audio/ (selbst erzeugt, CC0).

SFX  -> WAV 22.05 kHz mono 16 bit (klein, sofort abspielbar)
Musik/Ambiente -> OGG Vorbis (per ffmpeg/libvorbis aus WAV), nahtlose Loops

Benutzung:  .venv/bin/pip install -r tools/audio/requirements.txt && .venv/bin/python tools/audio/gen_audio.py
(ffmpeg mit libvorbis muss im PATH liegen). Feste Seeds => deterministische Ausgabe bei gleicher numpy-Version.
"""
import os
import subprocess
import tempfile
import wave

import numpy as np

SR = 22050
OUT = os.path.join(os.path.dirname(__file__), "..", "..", "game", "assets", "audio")
rng = np.random.default_rng(1234)


# ----------------------------------------------------------------- Bausteine

def t_(dur):
    return np.arange(int(SR * dur)) / SR


def sine(freq, dur, phase=0.0):
    f = np.broadcast_to(freq, (int(SR * dur),)) if np.isscalar(freq) else freq
    return np.sin(2 * np.pi * np.cumsum(f) / SR + phase)


def saw(freq, dur):
    f = np.broadcast_to(freq, (int(SR * dur),)) if np.isscalar(freq) else freq
    ph = np.cumsum(f) / SR
    return 2.0 * (ph % 1.0) - 1.0


def noise(dur):
    return rng.uniform(-1, 1, int(SR * dur))


def sweep(f0, f1, dur):
    t = t_(dur)
    return f0 * (f1 / f0) ** (t / dur)


def env(n, attack=0.004, decay=0.1):
    t = np.arange(n) / SR
    a = np.minimum(1.0, t / max(attack, 1e-4))
    return a * np.exp(-t / max(decay, 1e-4))


def lowpass(x, cutoff):
    """Einpoliger Tiefpass; cutoff Skalar oder Array (Hz)."""
    c = np.broadcast_to(cutoff, x.shape)
    a = 1.0 - np.exp(-2 * np.pi * c / SR)
    y = np.empty_like(x)
    s = 0.0
    for i in range(len(x)):
        s += a[i] * (x[i] - s)
        y[i] = s
    return y


def norm(x, peak=0.8):
    m = np.max(np.abs(x))
    return x * (peak / m) if m > 0 else x


def fade_ends(x, ms=4):
    n = int(SR * ms / 1000)
    x = x.copy()
    x[:n] *= np.linspace(0, 1, n)
    x[-n:] *= np.linspace(1, 0, n)
    return x


def note(freq, dur, decay=0.25, kind="sine"):
    n = int(SR * (dur))
    if kind == "saw":
        w = saw(freq, dur)
    elif kind == "bell":
        w = sine(freq, dur) + 0.4 * sine(freq * 2.01, dur) + 0.15 * sine(freq * 3.97, dur)
    else:
        w = sine(freq, dur) + 0.25 * sine(freq * 2, dur)
    return w * env(n, 0.004, decay)


def seq(notes, gap):
    """notes: Liste (Startzeit, Signal)."""
    total = max(int(SR * s) + len(x) for s, x in notes)
    out = np.zeros(total)
    for s, x in notes:
        i = int(SR * s)
        out[i:i + len(x)] += x
    return out


def hz(midi):
    return 440.0 * 2 ** ((midi - 69) / 12)


# ----------------------------------------------------------------- SFX

def sfx():
    s = {}
    n = int(SR * 0.14)
    s["shot_single"] = (sine(sweep(1100, 380, 0.14), 0.14) * env(n, 0.002, 0.05)
                        + 0.25 * noise(0.14) * env(n, 0.001, 0.015))
    n = int(SR * 0.35)
    boom = lowpass(noise(0.35), 600) * env(n, 0.003, 0.09) * 3.0
    s["shot_area"] = sine(sweep(170, 48, 0.35), 0.35) * env(n, 0.002, 0.10) + boom
    n = int(SR * 0.06)
    s["hit"] = (0.6 * noise(0.06) * env(n, 0.001, 0.012) + sine(720, 0.06) * env(n, 0.001, 0.02)) * 0.8
    n = int(SR * 0.2)
    s["enemy_die"] = sine(sweep(520, 130, 0.2), 0.2) * env(n, 0.002, 0.07) + 0.3 * noise(0.2) * env(n, 0.001, 0.03)
    n = int(SR * 0.45)
    s["base_hit"] = (sine(sweep(95, 50, 0.45), 0.45) * env(n, 0.002, 0.16)
                     + 0.5 * sine(sweep(130, 70, 0.45), 0.45, 1.0) * env(n, 0.002, 0.10)
                     + lowpass(noise(0.45), 400) * env(n, 0.002, 0.07) * 2.0)
    s["buy"] = seq([(0.0, note(hz(72), 0.2, 0.08)), (0.07, note(hz(79), 0.3, 0.12))], 0)
    s["place"] = (sine(sweep(240, 110, 0.12), 0.12) * env(int(SR * 0.12), 0.001, 0.04)
                  + 0.4 * lowpass(noise(0.12), 1500) * env(int(SR * 0.12), 0.001, 0.02))
    s["upgrade"] = seq([(i * 0.07, note(hz(m), 0.3, 0.1, "bell")) for i, m in enumerate([72, 76, 79, 84])], 0)
    s["levelup"] = seq([(i * 0.11, note(hz(m), 0.9, 0.3, "bell")) for i, m in enumerate([67, 72, 76, 79, 84])], 0)
    s["levelup_choice"] = seq([(0.0, note(hz(81), 0.25, 0.08, "bell")), (0.05, note(hz(88), 0.3, 0.1, "bell"))], 0) * 0.7
    s["coin"] = seq([(0.0, note(hz(88), 0.18, 0.05, "bell")), (0.05, note(hz(95), 0.25, 0.08, "bell"))], 0) * 0.6
    s["exp"] = seq([(0.0, note(hz(84), 0.3, 0.12, "bell")), (0.08, note(hz(91), 0.35, 0.14, "bell"))], 0) * 0.55
    n = int(SR * 0.75)
    horn = (saw(sweep(98, 98, 0.75), 0.75) + saw(sweep(147, 147, 0.75), 0.75) * 0.7)
    horn = lowpass(horn, 900 + 600 * np.sin(np.linspace(0, np.pi, n)))
    s["wave_start"] = horn * np.minimum(1, np.arange(n) / (SR * 0.08)) * np.exp(-np.arange(n) / SR / 0.6)
    s["game_over"] = seq([(i * 0.28, note(hz(m), 1.0, 0.35, "saw") * 0.35) for i, m in enumerate([69, 65, 62, 57])], 0)
    s["game_over"] = lowpass(s["game_over"], 1400)
    n = int(SR * 0.04)
    s["ui_click"] = sine(900, 0.04) * env(n, 0.001, 0.012) + 0.2 * noise(0.04) * env(n, 0.001, 0.005)
    n = int(SR * 0.03)
    s["ui_hover"] = sine(1500, 0.03) * env(n, 0.001, 0.008) * 0.5
    return s


# ----------------------------------------------------------------- Musik (nahtlos)

def add_wrap(buf, start, x):
    n = len(buf)
    idx = (start + np.arange(len(x))) % n
    np.add.at(buf, idx, x)


def _circ_ma(a, n):
    """Gleitender Mittelwert (zentriert, zirkulaer: Loop-Naht bleibt stetig)."""
    ext = np.concatenate([a[-n:], a, a[:n]])
    c = np.cumsum(np.concatenate([[0.0], ext]))
    out = (c[n:] - c[:-n]) / n
    start = n - n // 2
    return out[start:start + len(a)]


def level(x, win=0.5, smooth=0.25, lim=(0.5, 2.0)):
    """Statischer Pegelglaetter (offline, keine Laufzeitkosten): gleicht die RMS-Huellkurve an. Die Musik schwankte von Sekunde zu
    Sekunde um 2,3 dB (Akkordwechsel/Bass), das klang wie An-/Abschwellen; danach 0,8 dB. Spitzenpegel bleibt gleich."""
    env = np.sqrt(_circ_ma(x ** 2, int(SR * win)))
    gain = np.clip(np.mean(env) / np.maximum(env, 1e-6), *lim)
    y = x * _circ_ma(gain, int(SR * smooth))
    return y * (np.max(np.abs(x)) / np.max(np.abs(y)))


def music(bars=16, bpm=64):
    beat = 60.0 / bpm
    bar = 4 * beat
    total = int(SR * bar * bars)
    buf = np.zeros(total)
    prog = [(57, [57, 60, 64]), (53, [53, 57, 60]), (48, [48, 52, 55]), (55, [55, 59, 62])]  # Am F C G
    lrng = np.random.default_rng(99)
    for b in range(bars):
        root, chord = prog[b % 4]
        start = int(SR * bar * b)
        d = bar + 1.2
        # Pad: leicht verstimmte Sinus-Paare
        pad = np.zeros(int(SR * d))
        for m in chord:
            for det in (-0.4, 0.4):
                pad += sine(hz(m) * (1 + det / 100), d) * 0.18
        pe = np.minimum(1, np.arange(len(pad)) / (SR * 1.2)) * np.minimum(1, (len(pad) - np.arange(len(pad))) / (SR * 1.2))
        add_wrap(buf, start, pad * pe)
        # Bass
        bn = note(hz(root - 12), bar * 0.95, 1.4)
        add_wrap(buf, start, bn * 0.5)
        # Arpeggio (Achtel), ab Takt 4 etwas lebendiger
        steps = 8
        for k in range(steps):
            if b >= 4 or k % 2 == 0:
                if lrng.random() < (0.85 if b >= 4 else 1.0):
                    m = chord[(k * 2 + b) % 3] + 12 * int(lrng.integers(1, 3))
                    add_wrap(buf, start + int(SR * beat * k / 2), note(hz(m), 1.4, 0.35, "bell") * 0.16)
    return level(norm(buf, 0.5))


def ambience(dur=40.0, fade=3.0):
    """Wind: tiefpass-gefiltertes Rauschen, Grenzfrequenz langsam moduliert; Naht per Crossfade."""
    n = int(SR * (dur + fade))
    x = rng.uniform(-1, 1, n)
    t = np.arange(n) / SR
    cutoff = 450 + 350 * np.sin(2 * np.pi * t / 13.0) + 200 * np.sin(2 * np.pi * t / 5.3 + 1.0)
    cutoff = np.maximum(cutoff, 120.0)   # war bis -100 Hz => instabiler Filter (Ueberlauf), Datei war fast stumm mit einem Knall
    y = lowpass(x, cutoff)
    y *= 0.85 + 0.15 * np.sin(2 * np.pi * t / 9.0 + 2.0)   # sanfter: kein hoerbares An-/Abschwellen
    f = int(SR * fade)
    # Loop-Bild: [0 .. dur): Mitte unverändert, Anfang = Kopf + Schwanz (überblendet)
    out = y[:int(SR * dur)].copy()
    out[:f] = out[:f] * np.linspace(0, 1, f) + y[-f:] * np.linspace(1, 0, f)
    return norm(out, 0.35)


# ----------------------------------------------------------------- Ausgabe

def write_wav(path, x):
    x = np.clip(x, -1, 1)
    with wave.open(path, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes((x * 32767).astype("<i2").tobytes())


def to_ogg(x, path, q=1):
    with tempfile.TemporaryDirectory() as d:
        wav = os.path.join(d, "a.wav")
        write_wav(wav, x)
        subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", wav, "-c:a", "libvorbis", "-q:a", str(q),
                        "-ac", "1", path], check=True)


def main():
    os.makedirs(os.path.join(OUT, "sfx"), exist_ok=True)
    os.makedirs(os.path.join(OUT, "music"), exist_ok=True)
    for name, x in sfx().items():
        write_wav(os.path.join(OUT, "sfx", name + ".wav"), norm(fade_ends(x), 0.8))
    to_ogg(music(), os.path.join(OUT, "music", "calm_loop.ogg"))
    to_ogg(ambience(), os.path.join(OUT, "music", "wind_loop.ogg"))
    print("fertig")


if __name__ == "__main__":
    main()
