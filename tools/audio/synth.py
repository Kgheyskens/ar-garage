"""StreetForge — realistische auto-geluiden synthetiseren (flat-six, zoals een 911).
Maakt naadloze loops per toerental (gas / geen gas) en losse effecten.
Gebruik: python synth.py uitmap"""
import sys, os, numpy as np
from scipy import signal
from scipy.io import wavfile

SR = 44100
OUT = sys.argv[1]; os.makedirs(OUT, exist_ok=True)
rng = np.random.default_rng(11)


def bandpass(x, lo, hi, order=2):
    sos = signal.butter(order, [lo, hi], 'bandpass', fs=SR, output='sos'); return signal.sosfilt(sos, x)


def lowpass(x, f, order=2):
    sos = signal.butter(order, f, 'lowpass', fs=SR, output='sos'); return signal.sosfilt(sos, x)


def highpass(x, f, order=2):
    sos = signal.butter(order, f, 'highpass', fs=SR, output='sos'); return signal.sosfilt(sos, x)


def peak(x, f, q, gain_db):
    b, a = signal.iirpeak(f, q, fs=SR)
    g = 10 ** (gain_db / 20) - 1
    return x + g * signal.lfilter(b, a, x)


def make_loop(x, fade=0.08):
    """naadloze lus: laatste stuk overvloeien in het begin."""
    n = int(fade * SR)
    head, body, tail = x[:n], x[n:-n] if n else x, x[-n:]
    w = np.linspace(0, 1, n)
    mixed = tail * (1 - w) + head * w
    return np.concatenate([mixed, x[n:-n]])


def save(name, x, peak_level=0.89):
    x = x / (np.max(np.abs(x)) + 1e-9) * peak_level
    wavfile.write(os.path.join(OUT, name + '.wav'), SR, (x * 32767).astype(np.int16))


def engine(rpm, load, seconds=2.4):
    """flat-six: 3 ontstekingen per omwenteling, twee cilinderbanken met eigen uitlaat."""
    cyc = 120.0 / rpm                        # één volledige cyclus (2 omwentelingen)
    ncyc = max(2, int(round(seconds / cyc)))
    n = int(round(ncyc * cyc * SR))
    t = np.arange(n) / SR
    out_l = np.zeros(n); out_r = np.zeros(n)
    fire = cyc / 6
    # vaste kleine verschillen per cilinder (geeft het "brommende" karakter)
    amp = 1 + rng.normal(0, 0.12 if load > 0.5 else 0.22, 6)
    jit = rng.normal(0, 0.03, 6) * fire
    order = [0, 3, 1, 4, 2, 5]               # afwisselend links/rechts
    plen = int(0.012 * SR)
    pt = np.arange(plen) / SR
    for c in range(ncyc):
        for k in range(6):
            cyl = order[k]
            start = int(((c * 6 + k) * fire + jit[cyl]) * SR)
            start = max(0, start)
            if start >= n: continue
            tau = (0.0018 + 0.0022 * load) * (3000 / rpm) ** 0.3
            env = np.exp(-pt / tau) * (1 - np.exp(-pt / 0.00015))
            # drukgolf: scherpe klap (veel boventonen) + lagere "bonk" + ruis van de verbranding
            sharp = np.exp(-pt / 0.0004) * (1 - np.exp(-pt / 0.00005))
            burst = env * (0.6 * np.sin(2 * np.pi * (140 + 60 * load) * pt) + rng.normal(0, 1, plen) * (0.3 + 0.35 * load)) \
                + sharp * (0.9 + 0.8 * load)
            a = amp[cyl] * (0.35 + 0.65 * load)
            if load < 0.3 and rng.random() < 0.06:          # af en toe een sputter bij gas los
                a *= 2.2
            seg = burst[:max(0, min(plen, n - start))] * a
            (out_l if cyl % 2 == 0 else out_r)[start:start + len(seg)] += seg
    # uitlaat per bank: resonanties van de pijpen
    def exhaust(x, f0):
        y = peak(x, f0, 3.0, 9)
        y = peak(y, f0 * 2.4, 4.0, 6)
        y = peak(y, 420, 2.0, 4)
        return y
    ex = exhaust(out_l, 95) + exhaust(out_r, 105)
    # demper: helderder bij gas, dof zonder
    ex = lowpass(ex, 1400 + 2600 * load + rpm * 0.15, 2)
    ex = highpass(ex, 35)
    # inlaatgeruis gemoduleerd op het ontstekingsritme
    fire_hz = rpm / 20.0
    mod = 0.6 + 0.4 * np.sin(2 * np.pi * fire_hz * t)
    intake = bandpass(rng.normal(0, 1, n), 500, 2500) * mod * (0.05 + 0.18 * load) * (rpm / 8000) ** 0.7
    # mechanisch getik van de kleppen (licht)
    tick = bandpass(rng.normal(0, 1, n), 3000, 7000) * 0.02 * (rpm / 8000)
    x = ex + intake * np.std(ex) * 4 + tick * np.std(ex) * 4
    # lichte vervorming = "vet" geluid
    x = np.tanh(x / (np.std(x) * (1.3 if load > 0.5 else 1.8))) * 0.9
    return make_loop(x)


rpms = [900, 2000, 3000, 4000, 5000, 6000, 7000, 8200]
for r in rpms:
    save(f'engine_on_{r}', engine(r, 1.0))
    save(f'engine_off_{r}', engine(r, 0.15), 0.6)
    print('engine', r)

# ---- banden: piepend/ruisend, licht tonaal
n = int(2.0 * SR); t = np.arange(n) / SR
sq = bandpass(rng.normal(0, 1, n), 700, 1900, 4)
tone = np.sin(2 * np.pi * (1050 + 60 * np.sin(2 * np.pi * 3.1 * t)) * t) * 0.35
squeal = (sq * (0.7 + 0.3 * np.sin(2 * np.pi * 7 * t)) + tone * np.std(sq) * 2)
save('tire_squeal', make_loop(squeal), 0.7)

# ---- gerommel (kerbs/grind): lage ruis met ritmische tikken
rumb = lowpass(rng.normal(0, 1, n), 250, 4) + 0.6 * bandpass(rng.normal(0, 1, n), 80, 400) * (np.sin(2 * np.pi * 18 * t) > 0.3)
save('rumble', make_loop(rumb), 0.7)

# ---- rijwind: breed ruisgeluid
wind = bandpass(rng.normal(0, 1, n), 200, 3000, 1) * (0.85 + 0.15 * np.sin(2 * np.pi * 0.7 * t))
save('wind', make_loop(wind), 0.6)

# ---- klap tegen de vangrail
m = int(0.6 * SR); tt = np.arange(m) / SR
thud = (lowpass(rng.normal(0, 1, m), 300) * 3 + np.sin(2 * np.pi * 70 * tt)) * np.exp(-tt / 0.08)
metal = bandpass(rng.normal(0, 1, m), 1500, 5000) * np.exp(-tt / 0.15) * 0.5
save('crash', thud + metal)

# ---- knallen uit de uitlaat (bij schakelen / gas los)
for k in range(3):
    m = int(0.18 * SR); tt = np.arange(m) / SR
    pop = (rng.normal(0, 1, m) * np.exp(-tt / (0.012 + 0.006 * k)))
    pop = peak(lowpass(pop, 1800 + 500 * k), 110 + 30 * k, 2, 10)
    save(f'pop_{k}', pop)

# ---- schakelklik
m = int(0.12 * SR); tt = np.arange(m) / SR
save('shift', bandpass(rng.normal(0, 1, m), 600, 3000) * np.exp(-tt / 0.02), 0.5)
print('klaar')
