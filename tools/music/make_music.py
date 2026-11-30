"""StreetForge-lobbymuziek (versie 2): per thema een naadloos lussende track, volledig met code gemaakt.

Klank: alle instrumenten zijn additief opgebouwd (som van sinussen, nooit boven de Nyquist-frequentie),
dus geen digitale vervorming; stereo met een zachte galm; luidheid gelijkgetrokken zonder clipping.

Elk thema heeft zijn eigen instrumenten:
- lobby (geen thema): kalme lo-fi met elektrische piano, zachte bas en brushes
- kerst: 'Jingle Bells' (James Lord Pierpont, 1857, publiek domein) op celesta, pizzicato en strijkers
- halloween: 'In de hal van de bergkoning' (Edvard Grieg, 1875, publiek domein), pizzicato en orgel
- pasen: eigen wals met harp, klarinet en vogeltjes
- toon: eigen ragtime/cartoon met piano, xylofoon, tuba en een slide-fluitje
- woestijn: eigen western met twangy gitaar, fluitende melodie, galop van paardenhoeven en een kerkklok
- cars: eigen 50s boogie-woogie (Route 66-sfeer) met piano, gitaar, brushes en een claxon
Gebruik: python make_music.py <uitvoermap> [enkel deze tracks]
"""
import os
import subprocess
import sys

import numpy as np
from scipy.signal import fftconvolve, lfilter
import scipy.io.wavfile as wavfile

SR = 44100
NYQ = SR * 0.45
rng = np.random.default_rng(1)


def f(m):
    return 440.0 * 2 ** ((m - 69) / 12)


def tt(n):
    return np.arange(n) / SR


def lp(x, cut, passes=1):
    a = np.exp(-2 * np.pi * cut / SR)
    for _ in range(passes):
        x = lfilter([1 - a], [1, -a], x)
    return x


def hp(x, cut):
    return x - lp(x, cut)


def gate(n, dur, a=0.003, r=0.1):
    """Attack, dan aanhouden tot dur, dan exponentieel loslaten."""
    t = tt(n)
    e = np.ones(n)
    an = max(1, int(a * SR))
    e[:an] = np.linspace(0, 1, an)
    rel = t > dur
    e[rel] *= np.exp(-(t[rel] - dur) / max(r, 1e-3))
    return e


def partials(fr, n, ratios, amps, decays, phase=None):
    """Som van sinussen op fr*ratio met eigen uitsterftijd; boventonen boven de Nyquist vallen weg."""
    t = tt(n)
    x = np.zeros(n)
    for k, (rt, a, d) in enumerate(zip(ratios, amps, decays)):
        if fr * rt >= NYQ or a == 0:
            continue
        ph = 0 if phase is None else phase[k]
        x += a * np.sin(2 * np.pi * fr * rt * t + ph) * np.exp(-t * d)
    return x


def phased(fr_curve, ks, amps):
    """Additief met een frequentieverloop (vibrato, glijden): fr_curve = frequentie per sample."""
    ph = 2 * np.pi * np.cumsum(fr_curve) / SR
    top = fr_curve.max()
    return sum(a * np.sin(k * ph) for k, a in zip(ks, amps) if top * k < NYQ)


# ================================================================ instrumenten: (midi, duur in s) -> mono samples

def celesta(m, dur):
    n = int((dur + 1.6) * SR)
    x = partials(f(m), n, [1, 2, 3, 4.2], [1, 0.22, 0.07, 0.03], [2.0, 4.5, 8, 13])
    return x * gate(n, dur + 0.4, 0.002, 0.5) * 0.45


def glock(m, dur):
    n = int((dur + 1.4) * SR)
    x = partials(f(m), n, [1, 2.76, 5.4], [1, 0.25, 0.08], [2.2, 6, 12])
    return x * gate(n, dur + 0.3, 0.001, 0.4) * 0.3


def epiano(m, dur):
    """Elektrische piano (FM): warm en rond."""
    n = int((dur + 1.0) * SR)
    t = tt(n)
    fc = f(m)
    idx = 1.0 * np.exp(-t * 3.5) + 0.12
    x = np.sin(2 * np.pi * fc * t + idx * np.sin(2 * np.pi * fc * t)) * np.exp(-t * 0.9)
    if fc * 7 < NYQ:
        x += 0.06 * np.sin(2 * np.pi * fc * 7 * t) * np.exp(-t * 14)
    return x * gate(n, dur, 0.004, 0.3) * 0.32


def pizz(m, dur):
    n = int(0.7 * SR)
    ks = range(1, 17)
    x = partials(f(m), n, ks, [1 / k ** 1.5 for k in ks], [7 + 3.5 * k for k in ks])
    return x * gate(n, 1, 0.003) * 0.5


def harp(m, dur):
    n = int((dur + 2.2) * SR)
    ks = range(1, 13)
    x = partials(f(m), n, ks, [abs(np.sin(np.pi * k * 0.2)) / k ** 1.5 for k in ks], [1.0 + 0.9 * k for k in ks])
    return x * gate(n, dur + 1.2, 0.002, 0.6) * 0.42


def twang(m, dur):
    """Twangy elektrische gitaar: helder getokkeld, klein glijtje omhoog, tremolo."""
    n = int((dur + 1.6) * SR)
    t = tt(n)
    bend = 2 ** ((-0.25 * np.exp(-t * 30)) / 12)
    ks = list(range(1, 21))
    amps = [abs(np.sin(np.pi * k * 0.13)) / k for k in ks]
    ph = 2 * np.pi * np.cumsum(f(m) * bend) / SR
    x = sum(a * np.sin(k * ph) * np.exp(-t * (1.4 + 0.55 * k)) for k, a in zip(ks, amps) if f(m) * k < NYQ)
    x *= 1 + 0.22 * np.sin(2 * np.pi * 6.2 * t)
    return x * gate(n, dur + 0.2, 0.002, 0.45) * 0.4


def muted(m, dur):
    """Gedempte gitaarnoot (voor de galop)."""
    n = int(0.22 * SR)
    ks = range(1, 9)
    x = partials(f(m), n, ks, [1 / k for k in ks], [22 + 6 * k for k in ks])
    return x * gate(n, 1, 0.002) * 0.45


def piano(m, dur, honky=0.0):
    """Piano: licht onharmonische boventonen; honky = ontstemming in cent (saloon/cartoon)."""
    n = int((dur + 0.5) * SR)
    t = tt(n)
    fr = f(m)
    ks = range(1, 19)
    B = 0.0003
    ratios = [k * np.sqrt(1 + B * k * k) for k in ks]
    amps = [1 / k ** 1.25 for k in ks]
    dec = [(0.7 + 0.45 * k) * (fr / 262) ** 0.35 for k in ks]
    x = partials(fr, n, ratios, amps, dec)
    if honky:
        x = 0.6 * x + 0.6 * partials(fr * 2 ** (honky / 1200), n, ratios, amps, dec)
    x += lp(rng.standard_normal(n), 1800) * np.exp(-t * 70) * 0.08
    return x * gate(n, dur, 0.002, 0.12) * 0.3


def honky(m, dur):
    return piano(m, dur, honky=9)


def xylo(m, dur):
    n = int(0.7 * SR)
    x = partials(f(m), n, [1, 3.93, 9.0], [1, 0.3, 0.06], [8, 22, 45])
    return x * gate(n, 1, 0.001) * 0.4


def clarinet(m, dur):
    n = int((dur + 0.2) * SR)
    t = tt(n)
    vib = 1 + 0.004 * np.sin(2 * np.pi * 5 * t) * np.clip((t - 0.25) * 3, 0, 1)
    x = phased(f(m) * vib, [1, 2, 3, 4, 5, 7, 9], [1, 0.05, 0.42, 0.04, 0.2, 0.09, 0.04])
    return x * gate(n, dur, 0.05, 0.08) * 0.26


def flute(m, dur):
    n = int((dur + 0.2) * SR)
    t = tt(n)
    vib = 1 + 0.005 * np.sin(2 * np.pi * 5.2 * t) * np.clip((t - 0.15) * 3, 0, 1)
    x = phased(f(m) * vib, [1, 2, 3], [1, 0.16, 0.04])
    x += lp(hp(rng.standard_normal(n), 1500), 5000) * 0.02 * np.exp(-t * 6)
    return x * gate(n, dur, 0.04, 0.08) * 0.3


def whistle(m, dur):
    """Fluiten zoals in een western: glijdt de noot in, vibrato na een tel."""
    n = int((dur + 0.25) * SR)
    t = tt(n)
    glide = 2 ** ((-0.35 * np.exp(-t * 25)) / 12)
    vib = 1 + 0.007 * np.sin(2 * np.pi * 5.6 * t) * np.clip((t - 0.2) * 2.5, 0, 1)
    x = phased(f(m) * glide * vib, [1, 2], [1, 0.03])
    x += lp(hp(rng.standard_normal(n), 2500), 6000) * 0.015
    return x * gate(n, dur, 0.035, 0.1) * 0.3


def organ(m, dur):
    n = int((dur + 0.15) * SR)
    t = tt(n)
    x = partials(f(m), n, [0.5, 1, 2, 3, 4], [0.45, 1, 0.45, 0.25, 0.15], [0] * 5)
    x *= 1 + 0.08 * np.sin(2 * np.pi * 5.8 * t)
    return x * gate(n, dur, 0.012, 0.08) * 0.18


def strings(ms, dur):
    """Zachte strijkers/pad: twee licht ontstemde, afgeronde zaagtanden per noot."""
    n = int((dur + 0.7) * SR)
    x = np.zeros(n)
    for m in ms:
        for det in (-0.0035, 0.0035):
            fr = f(m) * (1 + det)
            ks = list(range(1, 25))
            amps = [(1 / k) / (1 + (k * fr / 1600) ** 2) for k in ks]
            x += partials(fr, n, ks, amps, [0] * len(ks), phase=rng.uniform(0, 2 * np.pi, len(ks)))
    return x / (2 * len(ms)) * gate(n, dur, 0.45, 0.5) * 0.4


def upright(m, dur):
    n = int((dur + 0.4) * SR)
    ks = range(1, 9)
    x = partials(f(m), n, ks, [1 / k ** 1.8 for k in ks], [1.8 + 1.6 * k for k in ks])
    return x * gate(n, dur, 0.006, 0.08) * 0.62


def sub(m, dur):
    n = int((dur + 0.2) * SR)
    x = partials(f(m), n, [1, 2], [1, 0.18], [0.4, 1.0])
    return x * gate(n, dur, 0.015, 0.08) * 0.55


def tuba(m, dur):
    n = int((dur + 0.1) * SR)
    ks = range(1, 11)
    x = partials(f(m), n, ks, [1 / k ** 1.7 for k in ks], [3] * 10)
    return x * gate(n, dur, 0.02, 0.05) * 0.5


def timpani(m, dur):
    n = int(1.6 * SR)
    t = tt(n)
    x = partials(f(m), n, [1, 1.5, 1.98, 2.44], [1, 0.45, 0.28, 0.15], [2.2, 3, 4, 5])
    x += lp(rng.standard_normal(n), 300) * np.exp(-t * 25) * 0.6
    return x * 0.55


def church_bell(m, dur):
    n = int(4.5 * SR)
    x = partials(f(m), n, [0.5, 1, 1.19, 1.5, 2, 2.52, 3.0], [0.45, 1, 0.55, 0.35, 0.6, 0.25, 0.15],
                 [0.5, 0.8, 1.1, 1.3, 1.6, 2.4, 3.0])
    return x * gate(n, 9, 0.002) * 0.3


# ---------- slagwerk en effecten (arg wordt genegeerd, behalve bij het slide-fluitje)

def kick(_=None, __=0):
    n = int(0.4 * SR)
    t = tt(n)
    fr = 48 + 70 * np.exp(-t * 28)
    return np.sin(2 * np.pi * np.cumsum(fr) / SR) * np.exp(-t * 8) * 0.75


def brush(_=None, __=0):
    """Zachte snare met brushes."""
    n = int(0.3 * SR)
    t = tt(n)
    x = lp(hp(rng.standard_normal(n), 900), 6000) * (1 - np.exp(-t * 400)) * np.exp(-t * 13) * 0.35
    x += np.sin(2 * np.pi * 185 * t) * np.exp(-t * 32) * 0.18
    return x


def hat(_=None, __=0):
    n = int(0.08 * SR)
    t = tt(n)
    return lp(hp(rng.standard_normal(n), 7000), 12000) * np.exp(-t * 65) * 0.09


def shaker(_=None, __=0):
    n = int(0.08 * SR)
    t = tt(n)
    return lp(hp(rng.standard_normal(n), 4500), 9000) * np.sin(np.pi * t / 0.08) * 0.06


def woodblock(_=None, __=0):
    n = int(0.12 * SR)
    x = partials(1000, n, [1, 1.62], [1, 0.4], [45, 60])
    return x * gate(n, 1, 0.0008) * 0.22


def hoof(_=None, __=0):
    """Paardenhoef (klip-klop)."""
    n = int(0.1 * SR)
    t = tt(n)
    p = rng.uniform(0.92, 1.08)
    x = partials(520 * p, n, [1, 2.2], [1, 0.5], [55, 70])
    x += hp(rng.standard_normal(n), 1500) * np.exp(-t * 150) * 0.25
    return x * gate(n, 1, 0.0008) * 0.3


def sleigh(_=None, __=0):
    """Sleebelletjes: een paar korte, hoge tinkels (zacht)."""
    n = int(0.25 * SR)
    t = tt(n)
    x = np.zeros(n)
    for _k in range(4):
        st = int(rng.uniform(0, 0.025) * SR)
        x[st:] += np.sin(2 * np.pi * rng.uniform(5000, 7200) * t[: n - st]) * np.exp(-t[: n - st] * 32)
    return x * 0.025


def slide_whistle(up=True, __=0):
    n = int(0.55 * SR)
    t = tt(n)
    k = t / t[-1]
    k = k if up else 1 - k
    fr = f(72) * 2 ** (k * 1.2) * (1 + 0.01 * np.sin(2 * np.pi * 7 * t))
    return phased(fr, [1, 2], [1, 0.05]) * gate(n, 0.5, 0.03, 0.04) * 0.2


def bird(_=None, __=0):
    """Twee korte vogeltjes-tjirpjes."""
    n = int(0.3 * SR)
    x = np.zeros(n)
    for st in (0.0, 0.13):
        s = int(st * SR)
        m = int(0.07 * SR)
        tm = tt(m)
        fr = 2700 + 1500 * (tm / tm[-1]) ** 0.6
        x[s:s + m] += np.sin(2 * np.pi * np.cumsum(fr) / SR) * np.sin(np.pi * tm / tm[-1]) ** 2
    return x * 0.05


def horn(_=None, __=0):
    """Claxon: twee ontstemde, afgeronde tonen (piep!)."""
    n = int(0.24 * SR)
    t = tt(n)
    x = np.zeros(n)
    for fr in (370, 466):
        bend = 1 - 0.03 * np.exp(-t * 40)
        x += phased(fr * bend, [1, 3, 5, 7, 9], [1, 0.33, 0.18, 0.1, 0.05])
    return x * gate(n, 0.19, 0.008, 0.02) * 0.11


def whip(_=None, __=0):
    """Zweepslag: korte zwiep en een droge knal."""
    n = int(0.35 * SR)
    t = tt(n)
    swish = lp(hp(rng.standard_normal(n), 2000), 7000) * np.clip(t / 0.18, 0, 1) ** 3 * (t < 0.18) * 0.05
    crack = np.zeros(n)
    s = int(0.18 * SR)
    crack[s:] = hp(rng.standard_normal(n - s), 2500) * np.exp(-t[: n - s] * 90) * 0.35
    return swish + crack


# ================================================================ sequencer (stereo, met galm)

def make_ir(seconds, seed, tone=5000):
    r = np.random.default_rng(seed)
    n = int(seconds * SR)
    t = tt(n)
    ir = lp(r.standard_normal(n), tone) * np.exp(-t * 6.9 / seconds)
    ir[: int(0.012 * SR)] = 0  # kleine predelay
    return ir / np.sqrt(np.sum(ir ** 2))


class Song:
    def __init__(self, bpm, beats, reverb=1.8):
        self.spb = 60 / bpm
        self.len = int(round(beats * self.spb * SR))
        extra = int(6 * SR)
        self.dry = np.zeros((2, self.len + extra))
        self.send = np.zeros(self.len + extra)
        self.reverb = reverb

    def add(self, beat, inst, arg, dur_beats=1, vel=1.0, pan=0.0, rev=0.25):
        x = inst(arg, dur_beats * self.spb) * vel
        s = int(round(beat * self.spb * SR))
        e = min(s + len(x), self.dry.shape[1])
        x = x[: e - s]
        gl, gr = np.cos((pan + 1) * np.pi / 4), np.sin((pan + 1) * np.pi / 4)
        self.dry[0, s:e] += x * gl * 1.41
        self.dry[1, s:e] += x * gr * 1.41
        self.send[s:e] += x * rev

    def notes(self, inst, seq, start=0.0, vel=1.0, octave=0, pan=0.0, rev=0.25, legato=0.95):
        b = start
        for m, d in seq:
            if m is not None:
                self.add(b, inst, m + octave, d * legato, vel, pan, rev)
            b += d
        return b

    def render(self, path):
        wet = np.stack([fftconvolve(self.send, make_ir(self.reverb, s))[: self.send.shape[0]] for s in (11, 12)])
        mix = self.dry + wet * 0.9
        y = mix[:, : self.len].copy()
        tail = mix[:, self.len:]
        y[:, : tail.shape[1]] += tail  # naadloos lussen: wat uitklinkt komt vooraan terug
        y = np.stack([hp(ch, 35) for ch in y])
        # luidheid afstemmen op wat een gsm-speaker weergeeft (boven ~150 Hz), zonder te clippen
        rms = np.sqrt(np.mean(hp(y.mean(axis=0), 150) ** 2))
        peak = np.max(np.abs(y))
        g = min(0.085 / rms, 0.78 / peak)  # ruimte voor mp3-overshoot
        y *= g
        wav = path.replace('.mp3', '.wav')
        wavfile.write(wav, SR, (y.T * 32767).astype(np.int16))
        subprocess.run(['ffmpeg', '-y', '-loglevel', 'error', '-i', wav, '-b:a', '128k', path], check=True)
        os.remove(wav)
        print(f'{path}: {self.len / SR:.1f} s, rms {20 * np.log10(np.sqrt(np.mean(y ** 2))):.1f} dBFS, '
              f'piek {20 * np.log10(np.max(np.abs(y))):.1f} dBFS')


OUT = sys.argv[1] if len(sys.argv) > 1 else '/tmp/music/out'
os.makedirs(OUT, exist_ok=True)


# ================================================================ lobby: kalme lo-fi (eigen compositie)
def lobby():
    s = Song(74, 64, reverb=2.2)
    # Fmaj9 - Em7 - Dm9 - G13, elk één maat; voicings zonder grondtoon (die speelt de bas)
    chords = [([57, 60, 64, 67], 41), ([55, 59, 62, 64], 40), ([53, 57, 60, 64], 38), ([53, 57, 59, 64], 43)]
    A = [(None, 1), (76, 1), (79, 1), (81, 1), (79, 2), (76, 2), (74, 1), (76, 1), (77, 1), (74, 1), (79, 3), (None, 1)]
    B = [(None, 1), (76, 1), (79, 1), (84, 1), (83, 2), (79, 2), (81, 1), (79, 1), (77, 1), (76, 1), (74, 3), (None, 1)]
    s.notes(celesta, A, start=0, vel=0.7, pan=0.25, rev=0.5)
    s.notes(celesta, B, start=16, vel=0.7, pan=0.25, rev=0.5)
    # maten 9-12 enkel akkoorden, dan A nog eens
    s.notes(celesta, A, start=48, vel=0.6, pan=0.25, rev=0.5)
    for bar in range(16):
        voicing, root = chords[bar % 4]
        b = bar * 4
        for k, m in enumerate(voicing):
            s.add(b + 0.04 * k, epiano, m, 2.6, 0.9 if k == 0 else 0.75, -0.2 + 0.12 * k, 0.3)  # licht gestrumd
        for m in voicing[1:3]:
            s.add(b + 2.5, epiano, m, 1.3, 0.45, 0.1, 0.3)
        s.add(b, sub, root + 12, 2.4, 0.4, 0, 0.05)
        s.add(b + 2.5, sub, (root + 7 if bar % 2 else root) + 12, 1.3, 0.3, 0, 0.05)
        s.add(b, kick, None, vel=0.25, rev=0.05)
        s.add(b + 2.5, kick, None, vel=0.15, rev=0.05)
        s.add(b + 1, brush, None, vel=0.55, pan=0.1, rev=0.2)
        s.add(b + 3, brush, None, vel=0.55, pan=0.1, rev=0.2)
        for k in range(8):
            sw = 0.08 if k % 2 else 0  # lichte swing
            s.add(b + k * 0.5 + sw, shaker, None, vel=0.8 if k % 2 == 0 else 0.5, pan=0.35, rev=0.15)
    s.render(f'{OUT}/lobby.mp3')


# ================================================================ kerst: Jingle Bells (publiek domein)
def christmas():
    s = Song(150, 64, reverb=2.0)
    B, C, D, G, A = 71, 72, 74, 67, 69
    mel = [(B, 1), (B, 1), (B, 2), (B, 1), (B, 1), (B, 2), (B, 1), (D, 1), (G, 1.5), (A, .5), (B, 4),
           (C, 1), (C, 1), (C, 1.5), (C, .5), (C, 1), (B, 1), (B, 1), (B, .5), (B, .5), (B, 1), (A, 1), (A, 1), (B, 1),
           (A, 2), (D, 2),
           (B, 1), (B, 1), (B, 2), (B, 1), (B, 1), (B, 2), (B, 1), (D, 1), (G, 1.5), (A, .5), (B, 4),
           (C, 1), (C, 1), (C, 1.5), (C, .5), (C, 1), (B, 1), (B, 1), (B, .5), (B, .5), (D, 1), (D, 1), (C, 1), (A, 1),
           (G, 4)]
    s.notes(celesta, mel, vel=1.0, octave=12, pan=0.2, rev=0.4)
    s.notes(clarinet, mel, vel=0.45, pan=-0.2, rev=0.3, legato=0.9)
    roots = [55, 55, 55, 55, 60, 55, 57, 50, 55, 55, 55, 55, 60, 55, 50, 55]
    kinds = [(0, 4, 7)] * 6 + [(0, 4, 7, 10)] * 2 + [(0, 4, 7)] * 6 + [(0, 4, 7, 10), (0, 4, 7)]
    for i, (r, iv) in enumerate(zip(roots, kinds)):
        b = i * 4
        s.add(b, pizz, r - 12, vel=1.0, pan=-0.1, rev=0.2)
        s.add(b + 2, pizz, r - 5, vel=0.9, pan=-0.1, rev=0.2)
        for off in (1, 3):
            for k, d in enumerate(iv[1:3]):
                s.add(b + off, pizz, r + d, vel=0.45, pan=0.3 - 0.2 * k, rev=0.25)
        s.add(b, strings, [r + d for d in iv], 4, 0.55, 0, 0.4)
    for beat in range(64):
        s.add(beat, sleigh, None, vel=1.0 if beat % 2 == 0 else 0.7, pan=0.5, rev=0.3)
    s.render(f'{OUT}/christmas.mp3')


# ================================================================ halloween: In de hal van de bergkoning (Grieg, publiek domein)
def halloween():
    s = Song(120, 64, reverb=2.6)

    def phrase(base):
        A, B, C, D, E, Ds, Bb, Ah, G = base, base + 2, base + 3, base + 5, base + 7, base + 6, base + 1, base + 12, base + 10
        return [(A, .5), (B, .5), (C, .5), (D, .5), (E, .5), (C, .5), (E, 1),
                (Ds, .5), (B, .5), (Ds, 1), (D, .5), (Bb, .5), (D, 1),
                (A, .5), (B, .5), (C, .5), (D, .5), (E, .5), (C, .5), (E, .5), (Ah, .5),
                (G, .5), (E, .5), (C, .5), (E, .5), (G, 2)]

    s.notes(pizz, phrase(57), start=0, vel=1.0, pan=0.15, rev=0.3)
    s.notes(pizz, phrase(64), start=16, vel=1.0, pan=0.15, rev=0.3)
    s.notes(clarinet, phrase(52), start=16, vel=0.5, pan=-0.3, rev=0.3, legato=0.8)
    s.notes(organ, phrase(57), start=32, vel=1.0, pan=0, rev=0.45, legato=0.85)
    s.notes(organ, phrase(64), start=48, vel=1.0, pan=0, rev=0.45, legato=0.85)
    s.notes(pizz, phrase(64), start=48, vel=0.6, octave=12, pan=0.3, rev=0.3)
    for bar in range(16):
        root = 45 if (bar // 4) % 2 == 0 else 52
        b = bar * 4
        for k in range(4):
            s.add(b + k, pizz, root - 12 if k % 2 == 0 else root - 5, vel=0.85, pan=-0.15, rev=0.15)
        s.add(b, strings, [root, root + 3, root + 7], 4, 0.3, 0, 0.5)
        s.add(b, timpani, root - 12, vel=0.55 if bar % 2 == 0 else 0.35, rev=0.3)
    s.render(f'{OUT}/halloween.mp3')


# ================================================================ pasen: lentewals (eigen compositie, 3/4)
def easter():
    s = Song(144, 96, reverb=2.0)
    F, Bb, C7, Dm = (53, (0, 4, 7)), (58, (0, 4, 7)), (48, (0, 4, 7, 10)), (50, (0, 3, 7))
    prog = [F, F, Bb, F, C7, C7, F, C7, Dm, Bb, F, C7, F, Bb, C7, F]
    mel = [(72, 2), (69, 1), (77, 2), (76, .5), (74, .5), (74, 2), (70, 1), (72, 3),
           (76, 2), (74, .5), (72, .5), (70, 2), (67, 1), (69, 1), (72, 1), (77, 1), (76, 3),
           (77, 2), (74, 1), (74, 2), (70, 1), (72, 1), (69, 1), (72, 1), (70, 2), (67, 1),
           (69, 1), (72, 1), (77, 1), (79, 1.5), (77, .5), (74, 1), (76, 1), (72, 1), (70, 1), (69, 3)]
    s.notes(clarinet, mel, start=0, vel=1.0, pan=-0.15, rev=0.35, legato=0.92)
    s.notes(flute, mel, start=48, vel=0.9, octave=12, pan=0.15, rev=0.35, legato=0.92)
    s.notes(glock, mel, start=48, vel=0.35, octave=12, pan=0.35, rev=0.4)
    for loop in range(2):
        for i, (r, iv) in enumerate(prog):
            b = loop * 48 + i * 3
            arp = [r, r + iv[2], r + 12, r + 12 + iv[1], r + 12, r + iv[2]]
            for k, m in enumerate(arp):
                s.add(b + k * 0.5, harp, m + 12, 0.5, 0.65, 0.3, 0.45)
            s.add(b, pizz, r - 12 + (12 if r < 50 else 0), vel=0.9, pan=-0.1, rev=0.2)
            for off in (1, 2):
                for d in iv[1:3]:
                    s.add(b + off, pizz, r + d, vel=0.3, pan=0.1, rev=0.25)
    for beat in (5, 29, 53, 77):
        s.add(beat + 0.5, bird, None, vel=1.0, pan=0.7 if beat % 2 else -0.7, rev=0.4)
    s.render(f'{OUT}/easter.mp3')


# ================================================================ toon: ragtime-cartoon (eigen compositie)
def toon():
    s = Song(132, 64, reverb=1.2)
    C, G7, C7, F, Fd, A7, D7 = (48, (0, 4, 7)), (43, (0, 4, 7, 10)), (48, (0, 4, 7, 10)), (41, (0, 4, 7)), \
        (42, (0, 3, 6, 9)), (45, (0, 4, 7, 10)), (50, (0, 4, 7, 10))
    harmony = [[C], [C], [G7], [G7], [C], [C7], [F], [Fd], [C], [A7], [D7], [G7], [C], [A7], [D7, G7], [C]]
    bar1 = [(76, .5), (77, .5), (78, .5), (79, 1.5), (76, 1)]
    mel = (bar1 + [(84, .5), (83, .5), (84, 1), (79, 1), (None, 1)]
           + [(79, .5), (77, .5), (74, .5), (71, .5), (74, 1), (77, 1)] + [(79, 1.5), (77, .5), (74, 2)]
           + bar1 + [(84, .5), (82, .5), (79, 1), (76, 1), (None, 1)]
           + [(77, .5), (81, .5), (84, 1), (81, 1), (77, 1)] + [(78, .5), (81, .5), (84, 1.5), (None, 1.5)]
           + [(84, .5), (79, .5), (76, .5), (79, .5), (84, 1), (None, 1)] + [(85, 1), (81, 1), (79, 1), (76, 1)]
           + [(78, .5), (81, .5), (84, 1), (78, 1), (81, 1)] + [(79, 1), (77, .5), (74, .5), (71, 1), (None, 1)]
           + bar1 + [(85, 1), (81, .5), (79, .5), (76, 2)]
           + [(74, .5), (78, .5), (81, 1), (79, .5), (77, .5), (74, 1)] + [(72, 1), (76, 1), (72, 1), (None, 1)])
    s.notes(honky, mel, vel=1.0, pan=0.15, rev=0.2, legato=0.85)
    # tweede helft: de xylofoon speelt mee
    b, half = 0.0, []
    for m, d in mel:
        if b >= 32:
            half.append((m, d))
        b += d
    s.notes(xylo, half, start=32, vel=0.7, octave=12, pan=0.4, rev=0.25)
    for bar, chs in enumerate(harmony):
        b = bar * 4
        halves = [(chs[0], 0, 4)] if len(chs) == 1 else [(chs[0], 0, 2), (chs[1], 2, 2)]
        for (r, iv), off, ln in halves:
            for k in range(0, ln, 2):
                low = (r if (k + off) % 4 == 0 else r + iv[2]) - 12 + (12 if r < 44 else 0)
                s.add(b + off + k, honky, low, 0.8, 0.7, -0.2, 0.15)       # stride: bas op 1 en 3
                s.add(b + off + k, tuba, low, 0.45, 0.3, -0.1, 0.1)
                for d in iv[1:]:
                    s.add(b + off + k + 1, honky, r + 12 + d, 0.5, 0.45, -0.05, 0.15)  # akkoord op 2 en 4
        s.add(b + 0.5, woodblock, None, vel=0.6, pan=0.5)
        s.add(b + 2.5, woodblock, None, vel=0.6, pan=0.5)
        s.add(b + 1, brush, None, vel=0.5, pan=0.1)
        s.add(b + 3, brush, None, vel=0.5, pan=0.1)
    s.add(29.5, slide_whistle, True, rev=0.3, pan=-0.3)
    s.add(62.0, slide_whistle, False, rev=0.3, pan=0.3)
    s.render(f'{OUT}/toon.mp3')


# ================================================================ woestijn: western (eigen compositie)
def desert():
    s = Song(100, 64, reverb=3.0)
    Dm, C, Bb, A, Gm = (50, (0, 3, 7)), (48, (0, 4, 7)), (46, (0, 4, 7)), (45, (0, 4, 7)), (43, (0, 3, 7))
    prog = [Dm, Dm, C, C, Bb, Bb, A, A, Dm, Dm, Gm, Gm, Bb, C, A, A]
    guitar_mel = [(62, .5), (65, .5), (69, 2), (None, 1), (74, 1.5), (72, .5), (69, 2),
                  (72, .5), (67, .5), (64, 1), (67, 2), (None, 1), (64, .5), (67, .5), (72, 2),
                  (74, 1.5), (70, .5), (65, 2), (70, .5), (74, .5), (77, 3),
                  (76, 1.5), (73, .5), (69, 2), (73, .5), (76, .5), (69, 3)]
    whistle_mel = [(74, 3), (77, 1), (76, .5), (74, .5), (69, 3), (70, 3), (74, 1), (72, .5), (70, .5), (67, 3),
                   (65, 1), (70, 1), (74, 2), (76, 1), (72, 1), (79, 2), (81, 2), (76, 1), (73, 1), (69, 3), (None, 1)]
    s.notes(twang, guitar_mel, start=0, vel=1.0, octave=-12, pan=-0.25, rev=0.55)
    s.notes(whistle, whistle_mel, start=32, vel=1.6, pan=0.15, rev=0.5, legato=0.97)
    # de gitaar antwoordt kort in de pauzes van het fluiten
    for beat, ms in ((39, [69, 74]), (47, [67, 70]), (63, [69, 73])):
        for k, m in enumerate(ms):
            s.add(beat + k * 0.33, twang, m - 12, 0.6, 0.6, -0.3, 0.55)
    for bar, (r, iv) in enumerate(prog):
        b = bar * 4
        for beat in range(4):
            # galop: ta-ka-TOK
            for off, v in ((0, 0.9), (0.5, 0.55), (0.75, 0.7)):
                s.add(b + beat + off, hoof, None, vel=v, pan=0.45, rev=0.25)
            s.add(b + beat, muted, r - 12 + (12 if r < 46 else 0), vel=0.5, pan=-0.45, rev=0.15)
            s.add(b + beat + 0.75, muted, r - 5 + (12 if r < 46 else 0), vel=0.35, pan=-0.45, rev=0.15)
        s.add(b, upright, r - 12, 1.8, 0.9, 0, 0.1)
        s.add(b + 2, upright, r - 5, 1.8, 0.7, 0, 0.1)
        if bar >= 8:
            s.add(b, strings, [r + 12 + d for d in iv], 4, 0.4, 0, 0.5)  # "aah"-achtige achtergrond
    s.add(0, church_bell, 50, vel=0.9, pan=0.3, rev=0.6)
    s.add(32, church_bell, 50, vel=0.9, pan=0.3, rev=0.6)
    s.add(30.4, whip, None, vel=0.4, pan=-0.5, rev=0.4)
    s.render(f'{OUT}/desert.mp3')


# ================================================================ cars: 50s boogie-woogie (eigen compositie, 12-maten blues)
def cars():
    s = Song(160, 96, reverb=1.4)
    A, D, E = 45, 50, 52
    blues = [A, A, A, A, D, D, A, A, E, D, A, E]
    voicing = {A: [61, 64, 67], D: [60, 66, 69], E: [62, 68, 71]}  # A7, D7, E7 zonder grondtoon
    sw = 2 / 3  # swing: de achtste na de tel valt op 2/3

    def pos(eighth):
        return eighth // 2 + (sw if eighth % 2 else 0)

    lick = [(76, 0, sw), (79, sw, 1 - sw), (81, 1, sw), (79, 1 + sw, 1 - sw), (76, 2, 1)]
    for chorus in range(2):
        for i, r in enumerate(blues):
            b = chorus * 48 + i * 4
            for k, iv in enumerate([0, 4, 7, 9, 10, 9, 7, 4]):  # boogie-bas
                s.add(b + pos(k), piano, r + iv - 12 + (12 if r < 48 else 0), 0.45, 0.85, -0.25, 0.12)
            s.add(b, upright, r - 12, 0.9, 0.35, 0, 0.05)
            s.add(b + 2, upright, r - 12 + 7, 0.9, 0.3, 0, 0.05)
            if chorus == 0:
                for at in (1 + sw, 3):
                    for m in voicing[r]:
                        s.add(b + at, piano, m, 0.35, 0.55, 0.2, 0.2)
            else:
                off = {A: 0, D: 5, E: 7}[r]
                for m, at, d in lick:
                    s.add(b + at, twang, m + off - 12, d * 0.9, 0.85, 0.3, 0.35)
            for at in (0, 1, 1 + sw, 2, 3, 3 + sw):
                s.add(b + at, hat, None, vel=1.0 if at in (1, 3) else 0.7, pan=0.35, rev=0.1)
            s.add(b + 1, brush, None, vel=0.8, pan=0.1, rev=0.15)
            s.add(b + 3, brush, None, vel=0.8, pan=0.1, rev=0.15)
            s.add(b, kick, None, vel=0.35, rev=0.05)
            s.add(b + 2, kick, None, vel=0.25, rev=0.05)
        s.add(chorus * 48 + 46, horn, None, vel=1.0, pan=0.25, rev=0.3)  # piep piep!
        s.add(chorus * 48 + 46.7, horn, None, vel=1.0, pan=0.25, rev=0.3)
    s.render(f'{OUT}/cars.mp3')


ONLY = sys.argv[2:] if len(sys.argv) > 2 else None
for fn in (lobby, christmas, halloween, easter, toon, desert, cars):
    if ONLY is None or fn.__name__ in ONLY:
        fn()
