"""Synthesize all game audio (SFX, music loops, console voice) into game/assets/audio.

python3 art/audio/gen_audio.py            # everything
Requires numpy, scipy, ffmpeg (for .ogg) and macOS `say` (for voice).
Everything here is generated from scratch: no third-party samples.
"""
import os
import subprocess
import sys
import tempfile
import wave

import numpy as np
from scipy import signal

SR = 44100
ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "..", "game", "assets", "audio"))
rng = np.random.default_rng(11)


# ---------------------------------------------------------------- helpers
def t_axis(dur):
    return np.arange(int(SR * dur)) / SR


def env_adsr(n, a=0.005, d=0.05, s=0.6, r=0.1):
    a_n, d_n, r_n = int(a * SR), int(d * SR), int(r * SR)
    s_n = max(0, n - a_n - d_n - r_n)
    e = np.concatenate([np.linspace(0, 1, a_n, endpoint=False), np.linspace(1, s, d_n, endpoint=False),
                        np.full(s_n, s), np.linspace(s, 0, r_n)])
    return np.pad(e, (0, max(0, n - len(e))))[:n]


def exp_decay(n, tau):
    return np.exp(-np.arange(n) / (tau * SR))


def osc(freq, dur, kind="sine", phase=0.0):
    t = t_axis(dur)
    if np.isscalar(freq):
        ph = 2 * np.pi * freq * t + phase
    else:
        ph = 2 * np.pi * np.cumsum(freq) / SR + phase
    if kind == "sine":
        return np.sin(ph)
    if kind == "square":
        return signal.square(ph) * 0.6
    if kind == "saw":
        return signal.sawtooth(ph) * 0.6
    if kind == "tri":
        return signal.sawtooth(ph, 0.5)
    raise ValueError(kind)


def noise(dur):
    return rng.standard_normal(int(round(SR * dur)))


def lp(x, cutoff, order=2):
    b, a = signal.butter(order, min(cutoff, SR / 2 - 100) / (SR / 2), "low")
    return signal.lfilter(b, a, x)


def hp(x, cutoff, order=2):
    b, a = signal.butter(order, cutoff / (SR / 2), "high")
    return signal.lfilter(b, a, x)


def bp(x, lo, hi, order=2):
    b, a = signal.butter(order, [lo / (SR / 2), min(hi, SR / 2 - 100) / (SR / 2)], "band")
    return signal.lfilter(b, a, x)


def sweep_lp(x, f0, f1, blocks=64):
    """Time-varying low-pass (block-wise)."""
    out = np.zeros_like(x)
    n = len(x)
    edges = np.linspace(0, n, blocks + 1).astype(int)
    zi = None
    for i in range(blocks):
        f = f0 * (f1 / f0) ** (i / max(1, blocks - 1))
        b, a = signal.butter(2, min(max(f, 30), SR / 2 - 200) / (SR / 2), "low")
        if zi is None:
            zi = signal.lfilter_zi(b, a) * 0
        seg, zi = signal.lfilter(b, a, x[edges[i]:edges[i + 1]], zi=zi)
        out[edges[i]:edges[i + 1]] = seg
    return out


def reverb(x, room=0.5, wet=0.25, tail=1.5):
    n = int(SR * tail)
    ir = rng.standard_normal(n) * np.exp(-np.arange(n) / (room * SR * 0.35))
    ir = lp(ir, 6000)
    ir /= np.sqrt(np.sum(ir ** 2)) + 1e-9
    y = signal.fftconvolve(x, ir)
    dry = np.pad(x, (0, len(y) - len(x)))
    return dry * (1 - wet) + y * wet


def echo(x, delay=0.18, fb=0.35, taps=4):
    d = int(delay * SR)
    out = np.pad(x, (0, d * taps))
    for k in range(1, taps + 1):
        out[d * k: d * k + len(x)] += x * fb ** k
    return out


def norm(x, peak=0.89):
    m = np.max(np.abs(x)) + 1e-9
    return x / m * peak


def fade(x, fin=0.002, fout=0.01):
    a, b = int(fin * SR), int(fout * SR)
    x = x.copy()
    if a:
        x[:a] *= np.linspace(0, 1, a)
    if b:
        x[-b:] *= np.linspace(1, 0, b)
    return x


def mix(*parts):
    n = max(len(p) for p in parts)
    out = np.zeros(n)
    for p in parts:
        out[: len(p)] += p
    return out


def at(x, offset, total=None):
    pad = int(offset * SR)
    y = np.pad(x, (pad, 0))
    if total:
        y = np.pad(y, (0, max(0, int(total * SR) - len(y))))[: int(total * SR)]
    return y


def write_wav(path, x, stereo=None):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    data = np.clip(x, -1, 1)
    ch = 1
    if stereo is not None:
        data = np.stack([np.clip(x, -1, 1), np.clip(stereo, -1, 1)], axis=1).reshape(-1)
        ch = 2
    with wave.open(path, "wb") as w:
        w.setnchannels(ch)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes((data * 32767).astype(np.int16).tobytes())


def write_ogg(path, x, stereo=None, q=5):
    tmp = path[:-4] + ".tmp.wav"
    write_wav(tmp, x, stereo)
    subprocess.run(["ffmpeg", "-loglevel", "error", "-y", "-i", tmp, "-c:a", "libvorbis", "-q:a", str(q), path], check=True)
    os.remove(tmp)


def sfx(name, x):
    write_wav(os.path.join(ROOT, "sfx", name + ".wav"), norm(fade(x)))
    print("sfx", name)


def note(n):
    """MIDI note -> Hz"""
    return 440.0 * 2 ** ((n - 69) / 12)


# ---------------------------------------------------------------- SFX
def make_sfx():
    # UI
    sfx("ui_hover", osc(2400, 0.035, "sine") * exp_decay(int(0.035 * SR), 0.01) * 0.4)
    b = np.concatenate([osc(1200, 0.03, "square"), osc(1800, 0.05, "square")])
    sfx("ui_click", lp(b, 5000) * env_adsr(len(b), 0.001, 0.02, 0.5, 0.03))
    b = np.concatenate([osc(1500, 0.04, "square"), osc(900, 0.06, "square")])
    sfx("ui_back", lp(b, 4000) * env_adsr(len(b), 0.001, 0.02, 0.5, 0.04))
    # Console electronics
    tick = osc(1320, 0.05, "square")
    sfx("target_tick", lp(tick, 6000) * exp_decay(len(tick), 0.02))
    arp = np.concatenate([osc(note(n), 0.06, "square") * exp_decay(int(0.06 * SR), 0.04) for n in (76, 81, 88)])
    sfx("lock_on", echo(lp(arp, 7000), 0.09, 0.3, 2))
    # Power-up: filtered sweep + arpeggio.
    sw = osc(np.linspace(80, 900, int(0.6 * SR)) ** 1.0, 0.6, "saw")
    sw = sweep_lp(sw, 200, 5000) * np.linspace(0.2, 1, len(sw))
    ar = np.concatenate([osc(note(n), 0.09, "square") * exp_decay(int(0.09 * SR), 0.07) for n in (60, 64, 67, 72, 76, 79, 84)])
    sfx("console_boot", reverb(mix(sw * 0.5, at(lp(ar, 6000), 0.55)), 0.4, 0.2, 1.0))
    two = np.concatenate([osc(note(79), 0.12, "tri") * exp_decay(int(0.12 * SR), 0.1), osc(note(84), 0.25, "tri") * exp_decay(int(0.25 * SR), 0.15)])
    sfx("turn_alert", reverb(two, 0.4, 0.25, 0.8))
    enemy = np.concatenate([osc(note(72), 0.12, "tri") * exp_decay(int(0.12 * SR), 0.1), osc(note(67), 0.3, "tri") * exp_decay(int(0.3 * SR), 0.15)])
    sfx("enemy_turn", reverb(enemy, 0.4, 0.25, 0.8))
    # Plastic peg insertion: click transient + resonant body + thunk.
    n = int(0.12 * SR)
    click = hp(noise(0.12), 2500) * exp_decay(n, 0.004)
    body = (osc(3100, 0.12) * 0.4 + osc(4700, 0.12) * 0.2) * exp_decay(n, 0.012)
    thunk = osc(np.linspace(260, 140, n), 0.12) * exp_decay(n, 0.03)
    peg = mix(click, body, thunk * 0.8)
    sfx("peg_insert", mix(peg, at(peg * 0.25, 0.035)))
    n = int(0.2 * SR)
    clack = mix(hp(noise(0.2), 1500) * exp_decay(n, 0.006), osc(np.linspace(380, 220, n), 0.2) * exp_decay(n, 0.04), osc(1900, 0.2) * exp_decay(n, 0.015) * 0.3)
    sfx("piece_place", clack)
    sfx("piece_rotate", hp(noise(0.06), 3000) * exp_decay(int(0.06 * SR), 0.008) + osc(2200, 0.06) * exp_decay(int(0.06 * SR), 0.01) * 0.3)
    sfx("piece_pickup", mix(osc(np.linspace(300, 600, int(0.1 * SR)), 0.1) * exp_decay(int(0.1 * SR), 0.03), hp(noise(0.1), 3000) * exp_decay(int(0.1 * SR), 0.005)))
    sfx("error", lp(np.concatenate([osc(220, 0.09, "square"), np.zeros(int(0.03 * SR)), osc(196, 0.14, "square")]), 2500))
    # Fire button: heavy mechanical clunk + relay.
    n = int(0.3 * SR)
    sfx("fire_button", mix(osc(np.linspace(140, 60, n), 0.3) * exp_decay(n, 0.05), lp(noise(0.3), 1500) * exp_decay(n, 0.02) * 0.5, at(hp(noise(0.05), 4000) * exp_decay(int(0.05 * SR), 0.004) * 0.6, 0.08)))
    # Launch: ignition crack + roaring bandpassed noise sweep.
    d = 2.2
    n = int(d * SR)
    roar = noise(d)
    roar = sweep_lp(roar, 3500, 500, 48) * np.concatenate([np.linspace(0, 1, int(0.05 * SR)), np.ones(n - int(0.05 * SR))]) * exp_decay(n, 0.9)
    rumble = lp(noise(d), 120, 4) * 3 * exp_decay(n, 0.7)
    crack = hp(noise(0.08), 1000) * exp_decay(int(0.08 * SR), 0.015)
    sfx("launch", reverb(mix(roar, rumble, crack * 0.8), 0.6, 0.2, 1.2))
    # Incoming whistle.
    d = 1.3
    f = np.linspace(2200, 700, int(d * SR)) * (1 + 0.01 * np.sin(2 * np.pi * 7 * t_axis(d)))
    wh = osc(f, d) * np.linspace(0.2, 1, int(d * SR)) + bp(noise(d), 1500, 3000) * 0.1
    sfx("incoming", wh)
    # Explosions: sub drop + lowpassed noise + crackle tail.
    for k, (dur, cut, sub) in enumerate([(3.0, 900, 55), (3.4, 700, 45)]):
        n = int(dur * SR)
        boom = osc(np.geomspace(sub * 2.2, sub * 0.6, n), dur) * exp_decay(n, 0.35)
        body = sweep_lp(noise(dur), cut * 3, cut * 0.3, 48) * exp_decay(n, 0.6) * 1.2
        crackle = hp(noise(dur) * (rng.random(n) > 0.995), 2000) * exp_decay(n, 0.8) * 2.5
        att = hp(noise(0.05), 800) * exp_decay(int(0.05 * SR), 0.01)
        x = np.tanh(mix(boom * 1.4, body, crackle, att) * 1.8)
        sfx("explosion_%d" % (k + 1), reverb(x, 0.9, 0.3, 2.0))
    # Distant board-scale "hit" (used on tabletop)
    n = int(1.4 * SR)
    sfx("explosion_far", reverb(lp(mix(osc(np.geomspace(90, 35, n), 1.4) * exp_decay(n, 0.25), lp(noise(1.4), 500) * exp_decay(n, 0.3)), 900), 0.8, 0.35, 1.5))
    # Splash: noise burst shaped + droplets.
    d = 2.4
    n = int(d * SR)
    wash = bp(noise(d), 300, 5000) * (np.minimum(1, t_axis(d) / 0.03)) * exp_decay(n, 0.5)
    drops = np.zeros(n)
    for _ in range(60):
        st = int(rng.uniform(0.15, 2.0) * SR)
        fr = rng.uniform(800, 3000)
        dl = int(0.04 * SR)
        drops[st:st + dl] += osc(np.linspace(fr, fr * 1.6, dl), 0.04) * exp_decay(dl, 0.01) * rng.uniform(0.05, 0.2)
    thump = osc(np.geomspace(120, 40, n), d) * exp_decay(n, 0.12)
    sfx("splash", reverb(mix(wash, drops, thump), 0.6, 0.2, 1.0))
    # Sinking: groaning metal + deep rumble + bubbles.
    d = 5.0
    n = int(d * SR)
    groan = sum(osc(np.linspace(f0, f0 * 0.7, n) * (1 + 0.02 * np.sin(2 * np.pi * 0.7 * t_axis(d) + i)), d, "saw") for i, f0 in enumerate((70, 103, 141)))
    groan = lp(groan, 600) * np.sin(np.linspace(0, np.pi, n)) ** 0.5
    rumble = lp(noise(d), 90, 4) * 4
    bub = np.zeros(n)
    for _ in range(120):
        st = int(rng.uniform(1.0, 4.8) * SR)
        fr = rng.uniform(200, 900)
        dl = int(0.06 * SR)
        bub[st:st + dl] += osc(np.linspace(fr, fr * 2, dl), 0.06) * exp_decay(dl, 0.02) * 0.15
    sfx("sink", reverb(mix(groan * 0.6, rumble * exp_decay(n, 2.5), bub), 1.0, 0.3, 2.0))
    # Klaxon alarm.
    k = np.concatenate([lp(osc(note(64), 0.35, "saw") + osc(note(64) * 1.01, 0.35, "saw"), 2500), np.zeros(int(0.08 * SR))] * 2)
    sfx("alarm", reverb(k * env_adsr(len(k), 0.01, 0.1, 0.9, 0.1), 0.5, 0.2, 0.8))
    # Sonar ping (menu ambience).
    n = int(2.5 * SR)
    ping = osc(1250, 2.5) * exp_decay(n, 0.25) + osc(1250 * 2.01, 2.5) * exp_decay(n, 0.1) * 0.2
    sfx("sonar_ping", reverb(ping, 1.0, 0.45, 2.5))
    # Stingers.
    def brass(freqs, dur):
        n = int(dur * SR)
        x = sum(osc(f, dur, "saw") + osc(f * 1.005, dur, "saw") for f in freqs)
        return sweep_lp(x, 400, 3500, 32) * env_adsr(n, 0.03, 0.2, 0.7, 0.4)
    v = mix(brass([note(60), note(64), note(67)], 0.35), at(brass([note(62), note(65), note(69)], 0.35), 0.3),
            at(brass([note(64), note(67), note(72), note(76)], 1.6), 0.6))
    v = mix(v, at(lp(noise(0.8), 4000) * exp_decay(int(0.8 * SR), 0.15) * 0.4, 0.6))
    sfx("victory", reverb(v, 1.0, 0.3, 2.0))
    v = mix(brass([note(57), note(60), note(64)], 0.6), at(brass([note(55), note(58), note(62)], 0.6), 0.55),
            at(brass([note(52), note(55), note(59)], 2.0), 1.1))
    sfx("defeat", reverb(lp(v, 2500), 1.0, 0.35, 2.0))


# ---------------------------------------------------------------- Music
def pad_chord(notes, dur, cutoff=1200, detune=0.004):
    t = t_axis(dur)
    x = np.zeros(len(t))
    for n_ in notes:
        f = note(n_)
        for dt in (-detune, 0, detune):
            x += osc(f * (1 + dt), dur, "saw", rng.uniform(0, 6.28))
    x = lp(x, cutoff)
    lfo = 0.75 + 0.25 * np.sin(2 * np.pi * 0.18 * t)
    return x * lfo * env_adsr(len(x), 0.8, 0.5, 0.85, 1.2)


def make_music():
    bpm = 96
    beat = 60 / bpm
    bar = beat * 4
    # Menu: brooding pad progression + sonar-ish arps, 8 bars loop.
    prog = [[45, 52, 57, 60, 64], [41, 48, 53, 57, 60], [48, 55, 60, 64, 67], [43, 50, 55, 59, 62]] * 2
    total = bar * len(prog)
    L = np.zeros(int(total * SR) + SR * 3)
    R = np.zeros_like(L)
    for i, ch in enumerate(prog):
        p = pad_chord(ch, bar + 1.2, 900 + 300 * (i % 2)) * 0.25
        s = int(i * bar * SR)
        L[s:s + len(p)] += p
        R[s:s + len(p)] += np.roll(p, 300)
        # Arp: plucked tri notes
        for k in range(8):
            nn = ch[(k * 3) % len(ch)] + 12
            d = beat / 2
            pl = osc(note(nn), d * 1.5, "tri") * exp_decay(int(d * 1.5 * SR), 0.12) * 0.12
            st = s + int(k * d * SR)
            pan = 0.5 + 0.4 * np.sin(k)
            L[st:st + len(pl)] += pl * (1 - pan)
            R[st:st + len(pl)] += pl * pan
        # Low pulse on beat 1 and 3
        for k in (0, 2):
            n_ = int(beat * SR)
            kick = osc(np.geomspace(90, 40, n_), beat) * exp_decay(n_, 0.12) * 0.35
            st = s + int(k * beat * SR)
            L[st:st + n_] += kick
            R[st:st + n_] += kick
    L, R = _loopify(L, R, total)
    L, R = reverb(L, 1.2, 0.35, 3)[: len(L)], reverb(R, 1.25, 0.35, 3)[: len(R)]
    pk = max(np.abs(L).max(), np.abs(R).max())
    write_ogg(os.path.join(ROOT, "music", "menu.ogg"), L / pk * 0.8, R / pk * 0.8)
    print("music menu")

    # Battle: driving ostinato, toms, tension pad. 120 bpm, 8 bars.
    bpm = 120
    beat = 60 / bpm
    bar = beat * 4
    prog = [33, 33, 29, 31, 33, 33, 36, 34]
    total = bar * len(prog)
    L = np.zeros(int(total * SR) + SR * 3)
    R = np.zeros_like(L)
    for i, root in enumerate(prog):
        s = int(i * bar * SR)
        # 16th-note bass ostinato
        for k in range(16):
            d = beat / 4
            nn = root + (12 if k % 4 == 2 else 0) + (7 if k in (6, 14) else 0)
            b = lp(osc(note(nn), d, "saw") + osc(note(nn) * 0.5, d, "square") * 0.5, 700) * env_adsr(int(d * SR), 0.003, 0.05, 0.4, 0.02) * 0.32
            st = s + int(k * d * SR)
            L[st:st + len(b)] += b
            R[st:st + len(b)] += b
        # Toms / taiko on 1, 2.5, 3, 4.75
        for pos, pitch in ((0, 70), (1.5, 90), (2, 70), (3.75, 110)):
            n_ = int(0.5 * SR)
            tom = (osc(np.geomspace(pitch * 1.6, pitch, n_), 0.5) * exp_decay(n_, 0.13) + lp(noise(0.5), 1200) * exp_decay(n_, 0.04) * 0.4) * 0.55
            st = s + int(pos * beat * SR)
            L[st:st + n_] += tom * 0.9
            R[st:st + n_] += tom
        # Snare-ish rim on 2 and 4
        for pos in (1, 3):
            n_ = int(0.18 * SR)
            sn = bp(noise(0.18), 1500, 7000) * exp_decay(n_, 0.04) * 0.18
            st = s + int(pos * beat * SR)
            L[st:st + n_] += sn
            R[st:st + n_] += sn
        # Hats
        for k in range(8):
            n_ = int(0.05 * SR)
            hh = hp(noise(0.05), 8000) * exp_decay(n_, 0.01) * (0.08 if k % 2 else 0.05)
            st = s + int(k * beat / 2 * SR)
            L[st:st + n_] += hh * 0.7
            R[st:st + n_] += hh
        p = pad_chord([root + 24, root + 31, root + 36, root + 39], bar + 1.0, 1400) * 0.12
        L[s:s + len(p)] += p
        R[s:s + len(p)] += np.roll(p, 400)
    # Rising swell into the loop point.
    sw_d = bar
    sw = sweep_lp(noise(sw_d), 200, 6000, 64) * np.linspace(0, 1, int(sw_d * SR)) ** 2 * 0.15
    s = int((total - sw_d) * SR)
    L[s:s + len(sw)] += sw
    R[s:s + len(sw)] += sw
    L, R = _loopify(L, R, total)
    L, R = reverb(L, 0.7, 0.2, 2)[: len(L)], reverb(R, 0.75, 0.2, 2)[: len(R)]
    pk = max(np.abs(L).max(), np.abs(R).max())
    write_ogg(os.path.join(ROOT, "music", "battle.ogg"), np.tanh(L / pk * 1.2) * 0.8, np.tanh(R / pk * 1.2) * 0.8)
    print("music battle")


def _loopify(L, R, total):
    """Fold the tail past the loop point back onto the start so the loop is seamless."""
    n = int(total * SR)
    tail_L, tail_R = L[n:], R[n:]
    L, R = L[:n].copy(), R[:n].copy()
    L[: len(tail_L)] += tail_L
    R[: len(tail_R)] += tail_R
    return L, R


# ---------------------------------------------------------------- Voice
VOICE = "Daniel"
LINES = {
    "hit": "Direct hit!",
    "miss": "Miss.",
    "we_hit": "We've been hit!",
    "they_missed": "They missed.",
    "your_turn": "Your turn, Admiral.",
    "enemy_turn": "Enemy is targeting.",
    "player1_turn": "Player one. Your turn.",
    "player2_turn": "Player two. Your turn.",
    "deploy": "Deploy your fleet.",
    "fleet_ready": "Fleet deployed. Battle stations!",
    "victory": "Victory! The enemy fleet has been destroyed.",
    "defeat": "Our fleet has been destroyed.",
    "welcome": "Warship Battle.",
    "target_locked": "Target locked.",
    "connected": "Opponent connected.",
    "disconnected": "Connection lost.",
}
for _sid, _name in [("carrier", "carrier"), ("battleship", "battleship"), ("cruiser", "cruiser"), ("submarine", "submarine"), ("destroyer", "destroyer")]:
    LINES["sunk_" + _sid] = "Enemy %s destroyed!" % _name
    LINES["lost_" + _sid] = "We've lost our %s!" % _name


def radio(x):
    x = bp(x, 280, 3600, 3)
    x = np.tanh(x / (np.max(np.abs(x)) + 1e-9) * 2.2)
    # light bitcrush for the "electronic unit" character
    steps = 48
    x = np.round(x * steps) / steps
    x = x + bp(rng.standard_normal(len(x)), 1000, 5000) * 0.015
    sq = bp(noise(0.06), 2000, 6000) * exp_decay(int(0.06 * SR), 0.02) * 0.25
    return np.concatenate([sq, x, sq * 0.6])


def make_voice():
    if sys.platform != "darwin":
        print("voice: skipped (needs macOS say)")
        return
    with tempfile.TemporaryDirectory() as td:
        for key, text in LINES.items():
            aiff = os.path.join(td, key + ".aiff")
            wav = os.path.join(td, key + ".wav")
            subprocess.run(["say", "-v", VOICE, "-r", "185", "-o", aiff, text], check=True)
            subprocess.run(["ffmpeg", "-loglevel", "error", "-y", "-i", aiff, "-ar", str(SR), "-ac", "1", wav], check=True)
            with wave.open(wav) as w:
                d = np.frombuffer(w.readframes(w.getnframes()), dtype=np.int16).astype(np.float64) / 32768
            out = radio(d)
            write_wav(os.path.join(ROOT, "voice", key + ".wav"), norm(fade(out, 0.002, 0.02), 0.9))
            print("voice", key)


if __name__ == "__main__":
    what = sys.argv[1:] or ["sfx", "music", "voice"]
    if "sfx" in what:
        make_sfx()
    if "music" in what:
        make_music()
    if "voice" in what:
        make_voice()
