"""Synthesize Ridge Rush SFX (pure Python, no deps). Writes 22.05 kHz mono 16-bit WAVs."""
import math
import os
import random
import struct
import wave

OUT = r"E:/GODOT/RidgeRush/assets/audio"
SR = 22050
random.seed(77)


def write(name, samples):
    peak = max(1e-6, max(abs(s) for s in samples))
    if peak > 0.98:
        samples = [s / peak * 0.98 for s in samples]
    path = os.path.join(OUT, name)
    with wave.open(path, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(b"".join(struct.pack("<h", int(max(-1, min(1, s)) * 32767)) for s in samples))
    print("wrote", name, len(samples))


def env(i, n, a=0.01, r=0.2):
    t = i / float(n)
    att = min(1.0, t / max(a, 1e-4))
    rel = min(1.0, (1.0 - t) / max(r, 1e-4))
    return att * rel


def tone(freq, dur, vol=0.5, shape="sine", decay=4.0, freq_end=None, harm=0.0):
    n = int(SR * dur)
    out = []
    ph = 0.0
    for i in range(n):
        t = i / float(SR)
        f = freq if freq_end is None else freq + (freq_end - freq) * (i / float(n)) ** 1.6
        ph += 2 * math.pi * f / SR
        if shape == "sine":
            v = math.sin(ph)
        elif shape == "tri":
            v = 2 / math.pi * math.asin(math.sin(ph))
        elif shape == "saw":
            v = 0.6 * ((ph / math.pi) % 2.0 - 1.0)
        else:  # square-ish soft
            v = math.tanh(3.0 * math.sin(ph))
        if harm > 0:
            v += harm * math.sin(ph * 2.0) + harm * 0.5 * math.sin(ph * 3.0)
        e = math.exp(-decay * t) * env(i, n, 0.004, 0.12)
        out.append(v * e * vol)
    return out


def mix(parts, total=None):
    if total is None:
        total = max(len(p[0]) + p[1] for p in parts)
    buf = [0.0] * total
    for seq, start in parts:
        for i, s in enumerate(seq):
            if start + i < total:
                buf[start + i] += s
    return buf


def noise_burst(dur, vol=0.4, lp=0.25, decay=3.0, rise=0.15, freq_band=0.2):
    """Filtered noise, band-passed via simple 2-pole state filters."""
    n = int(SR * dur)
    out = []
    l1 = 0.0
    l2 = 0.0
    l3 = 0.0
    for i in range(n):
        x = random.uniform(-1, 1)
        l1 += (x - l1) * lp
        l2 += (l1 - l2) * lp
        l3 += (l2 - l3) * freq_band
        v = (l2 - l3) * 3.2
        t = i / float(n)
        e = min(1.0, t / rise) if rise > 0 else 1.0
        e *= math.exp(-decay * t) * min(1.0, (1.0 - t) / 0.15)
        out.append(v * e * vol)
    return out


def build():
    os.makedirs(OUT, exist_ok=True)
    # jump / whoosh (rising swoosh)
    write("sfx_whoosh.wav", noise_burst(0.34, 0.7, lp=0.22, decay=2.5, rise=0.25, freq_band=0.55))
    # land (soft thump + snow crunch)
    write("sfx_land.wav", mix([(tone(110, 0.20, 0.85, "sine", 16, 55), 0), (noise_burst(0.16, 0.45, lp=0.12, decay=7.0, rise=0.01), 0)], int(SR * 0.26)))
    # trick chime (bright 4-note arpeggio)
    notes = [523.25, 659.25, 783.99, 1046.5]
    parts = [(tone(f, 0.30, 0.34, "tri", 6.0, harm=0.35), int(SR * 0.065 * k)) for k, f in enumerate(notes)]
    write("sfx_trick.wav", mix(parts))
    # combo upgrade (two rising chimes)
    write("sfx_combo.wav", mix([(tone(783.99, 0.26, 0.32, "tri", 6.0, harm=0.3), 0), (tone(1174.66, 0.34, 0.34, "tri", 5.0, harm=0.3), int(SR * 0.08))]))
    # star earn (shimmer sparkle)
    parts = []
    for k, f in enumerate([1318.5, 1567.98, 2093.0, 2637.02]):
        parts.append((tone(f, 0.42, 0.26, "sine", 5.0, harm=0.2), int(SR * 0.045 * k)))
    parts.append((noise_burst(0.5, 0.16, lp=0.5, decay=4.0, rise=0.25, freq_band=0.85), int(SR * 0.05)))
    write("sfx_star.wav", mix(parts))
    # crash (fabric/impact + low wobble)
    cr = mix([(noise_burst(0.55, 0.8, lp=0.10, decay=5.0, rise=0.01), 0), (tone(180, 0.5, 0.5, "sine", 6, 60), 0)])
    write("sfx_crash.wav", cr)
    # ring pass (clean two-tone ping)
    write("sfx_ring.wav", mix([(tone(880.0, 0.24, 0.34, "tri", 8.0, harm=0.25), 0), (tone(1318.5, 0.30, 0.30, "tri", 7.0, harm=0.25), int(SR * 0.055))]))
    # dash (fast rising whoosh)
    write("sfx_dash.wav", mix([(noise_burst(0.40, 0.55, lp=0.35, decay=3.0, rise=0.12, freq_band=0.7), 0), (tone(220, 0.34, 0.32, "saw", 3.5, 520), 0)]))
    # ui click
    write("sfx_click.wav", tone(900, 0.07, 0.45, "tri", 24, harm=0.2))
    # countdown beep / go
    write("sfx_beep.wav", mix([(tone(440, 0.22, 0.42, "sine", 6, harm=0.5), 0)]))
    write("sfx_go.wav", mix([(tone(880, 0.42, 0.42, "sine", 5, harm=0.5), 0), (tone(1318.5, 0.36, 0.30, "tri", 5, harm=0.3), int(SR * 0.05))]))
    # finish fanfare
    fn = [523.25, 659.25, 783.99, 1046.5, 1318.5]
    parts = [(tone(f, 0.42, 0.32, "tri", 3.6, harm=0.35), int(SR * 0.10 * k)) for k, f in enumerate(fn)]
    parts.append((noise_burst(0.7, 0.2, lp=0.4, decay=3.0, rise=0.15, freq_band=0.8), int(SR * 0.36)))
    write("sfx_finish.wav", mix(parts))


if __name__ == "__main__":
    build()