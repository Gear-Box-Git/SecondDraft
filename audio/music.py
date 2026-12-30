"""The score. Everything is written here as notes and rendered by instruments.py.
Run: python audio/music.py [cue ...]

The idea: a four-bar phrase in two drafts. The first draft falls short (D A G, E). The second keeps the same
opening and changes one thing (D A C, D). Every cue uses it: the yard hums it, battle shouts it, the rewind plays it
backwards, defeat is left with the first draft only, and the Foreman never revises a note."""
import re
import sys
import time

from instruments import *

NOTE = {"C": 0, "D": 2, "E": 4, "F": 5, "G": 7, "A": 9, "B": 11}


def pc(s):
    return (NOTE[s[0]] + s.count("#") - s[1:].count("b")) % 12


def midi(s):
    m = re.match(r"([A-G][#b]*)(-?\d)$", s)
    return NOTE[m[1][0]] + m[1].count("#") - m[1][1:].count("b") + 12 * (int(m[2]) + 1)


def hz(m):
    return 440 * 2 ** ((m - 69) / 12)


def line(s, tr=0, v=.7):
    """'D4:1.5 A4:.5 r:2' -> [(beat, beats, midi, strength)]. Bars are checked: | must fall on a bar."""
    out, b = [], 0.0
    for w in s.split():
        if w == "|":
            assert abs(b / 4 - round(b / 4)) < 1e-6, f"bar out of step at {b}: {s}"
            continue
        n, d = w.split(":")
        k = v
        if d.endswith("!"):
            d, k = d[:-1], min(1, v + .2)
        d = float(d)
        for q in n.split("+"):
            if q != "r":
                out.append((b, d, midi(q) + tr, k))
        b += d
    assert abs(b / 4 - round(b / 4)) < 1e-6, f"line ends off the bar ({b}): {s}"
    return out


QUAL = {"": (0, 4, 7), "m": (0, 3, 7), "7": (0, 4, 7, 10), "m7": (0, 3, 7, 10), "maj7": (0, 4, 7, 11), "9": (0, 4, 7, 14), "m9": (0, 3, 7, 10, 14),
        "sus": (0, 5, 7), "sus2": (0, 2, 7), "5": (0, 7), "maj9": (0, 4, 7, 11, 14), "6": (0, 4, 7, 9), "add9": (0, 4, 7, 14), "madd9": (0, 3, 7, 14)}


def chord(s):
    top, _, b = s.partition("/")
    m = re.match(r"([A-G][#b]?)(.*)", top)
    root = pc(m[1])
    return [(root + i) % 12 for i in QUAL[m[2]]], pc(b) if b else root


def chords(s):
    """'Dm*2 C/E' -> one entry per bar."""
    out = []
    for w in s.split():
        n, _, k = w.partition("*")
        out += [n] * int(k or 1)
    return out


def voice_lead(names, lo, hi, n):
    """Pad voicings which move as little as possible from chord to chord."""
    from itertools import combinations
    out, last = [], None
    for name in names:
        pcs, b = chord(name)
        pool = [m for m in range(lo, hi + 1) if m % 12 in pcs]
        best = None
        for c in combinations(pool, n):
            have = {m % 12 for m in c}
            miss = len(set(pcs[:4]) - have)
            gaps = [c[i + 1] - c[i] for i in range(n - 1)]
            cost = miss * 9 + sum(4 for g in gaps if g < 3) + sum(2 for g in gaps if g > 9)
            cost += sum(14 for x in range(n) for y in range(x) if c[x] - c[y] in (1, 13))
            cost += sum(abs(a - z) for a, z in zip(c, last)) * .7 if last else abs(np.mean(c) - (lo + hi) / 2) * .5
            if best is None or cost < best[0]:
                best = (cost, c)
        last = best[1]
        out.append(last)
    return out


def pad(names, lo="F3", hi="E5", n=4, v=.5):
    names = chords(names)
    vs = voice_lead(names, midi(lo), midi(hi), n)
    out, i = [], 0
    while i < len(names):
        j = i
        while j + 1 < len(names) and names[j + 1] == names[i]:
            j += 1
        out += [(i * 4, (j - i + 1) * 4, m, v) for m in vs[i]]
        i = j + 1
    return out


def arp(names, pat, step=.5, lo="D3", v=.6, dur=None, accent=(1, .7)):
    """pat: numbers climb the chord from lo upwards, '.' rests. Repeats to fill each bar."""
    out = []
    pat = pat.split()
    for bar_, name in enumerate(chords(names)):
        pcs, _b = chord(name)
        tones = [m for m in range(midi(lo), midi(lo) + 40) if m % 12 in pcs]
        for i in range(int(4 / step)):
            p = pat[(i + bar_ * int(4 / step)) % len(pat)]
            if p != ".":
                out.append((bar_ * 4 + i * step, dur or step, tones[int(p)], v * accent[i % len(accent)]))
    return out


def low(names, rhythm, oct_=2, v=.7):
    """Bass. rhythm: [(beat, beats, semitones above, strength)], once per bar."""
    out = []
    for i, name in enumerate(chords(names)):
        _p, b = chord(name)
        m = b + 12 * (oct_ + 1)
        if oct_ == 2 and b > 9:
            m -= 12
        out += [(i * 4 + a, d, m + up, v * k) for a, d, up, k in rhythm]
    return out


def hits(bars_, grid, f=60.0, v=.8, every=1, fill=None):
    """grid: a bar of 'X' loud, 'x' middle, 'o' soft, '.' none; may span several bars split by '|'."""
    g = [b.strip().replace(" ", "") for b in grid.split("|")]
    out = []
    for i in range(bars_):
        b = g[i % len(g)]
        if fill and (i + 1) % 8 == 0:
            b = fill.replace(" ", "")
        st = 4 / len(b)
        out += [(i * 4 + k * st, st, f, v * {"X": 1, "x": .72, "o": .42}[c]) for k, c in enumerate(b) if c != "."]
    return out


HITTERS = {big_drum, tom, anvil, sheet, ratchet, shaker, press, swell, crash}


def quick_loud(x):
    from synth import _K1, _K2
    y = signal.sosfilt(_K2, signal.sosfilt(_K1, x, axis=0), axis=0)
    h = S(.1)
    m = len(y) // h
    p = (y[: m * h] ** 2).reshape(m, h, 2).mean(1).sum(1)
    p = np.convolve(p, np.ones(4) / 4, "same")
    p = p[p > p.max() * 10 ** -1.6]
    return -.691 + 10 * np.log10(p.mean() + 1e-12)


class Cue:
    def __init__(self, name, bpm, bars_, loop=True, tail=0.0, seed=""):
        self.name, self.bpm, self.bars, self.loop = name, bpm, bars_, loop
        spb = SR * 240 / bpm
        assert abs(spb - round(spb)) < 1e-6, "a bar must be a whole number of samples"
        self.bar = int(round(spb))
        self.n = self.bar * bars_ + (0 if loop else S(tail))
        self.stems, self.sends, self.log = {}, {}, []
        self.r = rng_for("music/" + name + seed)
        self.extra = []

    def part(self, stem, player, at, notes, level, send=.25, human=.012, gain_to=None, **kw):
        """Render notes from bar `at`, then set their loudness while playing to `level` LUFS: mixing by number."""
        r = self.r
        if stem not in self.stems:
            self.stems[stem] = np.zeros((self.n, 2), np.float32)
            self.sends[stem] = np.zeros((self.n, 2), np.float32)
        beat = self.bar / 4
        end = max(b + d for b, d, *_ in notes)
        buf = np.zeros((int(end * beat) + S(14), 2), np.float32)
        far = 0
        for b, d, m, v in notes:
            f = m if player in HITTERS else hz(m)
            sec = d * beat / SR
            x = player(f, sec, float(np.clip(v * (1 + r.normal(0, .06)), .03, 1)), r, **kw)
            i = max(0, int(b * beat + r.normal(0, human) * SR * (1 if at or b else 0)))
            buf[i : i + len(x)] += x[: len(buf) - i]
            far = max(far, i + len(x))
            if player not in HITTERS:
                self.log.append((at * 4 + b, d, m, stem, player.__name__))
        buf = buf[:far]
        buf *= db(level - quick_loud(buf))
        i = at * self.bar
        if self.loop:
            cadd(self.stems[stem], buf, i)
            cadd(self.sends[stem], buf, i, send)
        else:
            m = min(len(buf), self.n - i)
            self.stems[stem][i : i + m] += buf[:m]
            self.sends[stem][i : i + m] += buf[:m] * send

    def clashes(self):
        """Held notes a semitone (or a ninth less one) apart for a beat or more."""
        bad = {}
        L = sorted(self.log)
        for i, a in enumerate(L):
            for b in L[i + 1:]:
                if b[0] >= a[0] + a[1]:
                    break
                ov = min(a[0] + a[1], b[0] + b[1]) - b[0]
                if ov >= 1 and abs(a[2] - b[2]) in (1, 13):
                    k = (int(b[0] // 4) + 1, *sorted((a[4] + "/" + a[3], b[4] + "/" + b[3])))
                    bad[k] = (min(a[2], b[2]), max(a[2], b[2]))
        return bad

    def finish(self, target=-18.0, colour=(), t60=2.6, wet=.55):
        ir = np.stack([room_ir(self.r, t60, 4200, .018) for _i in range(2)], 1).astype(np.float32)
        out = {}
        f = sfft.rfftfreq(self.n, 1 / SR)
        shape = (1 / np.sqrt(1 + (28 / np.maximum(f, .01)) ** 6)).astype(np.float32)[:, None]
        for s in self.stems:
            w = hp(self.sends[s], 140)
            if self.loop:
                w = cconv(w, ir)
                x = self.stems[s] + wet * w
                x = sfft.irfft(sfft.rfft(x, axis=0) * shape, self.n, axis=0)
            else:
                w = np.stack([signal.fftconvolve(w[:, c], ir[:, c])[: self.n] for c in (0, 1)], 1)
                x = hp(self.stems[s] + wet * w, 28)
                k = S(1.5)
                x[-k:] *= (np.cos(np.linspace(0, np.pi, k)) * .5 + .5)[:, None]
            out[s] = x.astype(np.float32)
        base = [s for s in out if s not in colour]
        for _i in range(3):
            full = sum(out[s] for s in base)
            g = db(target - loud_int(full))
            everything = sum(out.values()) * g
            lg = limit_gain(everything, db(-2.0), .004, .10, self.loop).astype(np.float32)[:, None]
            for s in out:
                out[s] *= g * lg
        return out


# ---- shared themes ------------------------------------------------------
FIRST = "D4:1.5 A4:.5 G4:2 | E4:4"
SECOND = "D4:1.5 A4:.5 C5:2 | D5:4"
THEME_A = FIRST + " | " + SECOND + " | D4:1.5 A4:.5 G4:2 | F4:1 E4:1 C4:2 | D4:1.5 F4:.5 A4:1 G4:1 | A4:4"
HARM_A = "Dm C/E F G Bb F/A Gm A"
THEME_A2 = FIRST + " | " + SECOND + " | F5:1.5 E5:.5 D5:2 | C5:1 E5:1 G5:2 | F5:1.5 E5:.5 D5:1 A4:1 | D5:4"
HARM_A2 = "Dm C/E F G Bb C Dm Dm"
THEME_B = "A4:1 C5:1 F5:2 | E5:1.5 D5:.5 C5:2 | D5:1 C5:1 Bb4:2 | A4:4 | Bb4:1 D5:1 G5:2 | F5:1.5 E5:.5 C5:2 | E5:1 D5:1 C5:1 G4:1 | D5:4"
HARM_B = "F C/E Bb F/A Gm F/A C Dm"
# The main phrase at half speed, for things that hang above
LONG = "D5:3 A5:1 | G5:4 | E5:8 | D5:3 A5:1 | C6:4 | D6:8"


def menu():
    c = Cue("menu", 72, 48)
    B, L = "menu_bed", "menu_tune"
    forms = ["Dm*2 Bbmaj7*2 F*2 C/E G", HARM_A, HARM_B, HARM_A2, "Bbmaj7 C Am7 Dm Bbmaj7 F/A Gm7 Am7", "Dm C/E Bbmaj7*2 Gm7*2 Asus A"]
    for i, h in enumerate(forms):
        c.part(B, strings, i * 8, pad(h, "D3", "D5", 4, (.4, .45, .55, .7, .4, .4)[i]), (-29, -28, -26.5, -25, -28, -29)[i], .4, bright=(.25, .3, .4, .55, .3, .25)[i], att=.9, rel=.9)
        c.part(B, bass, i * 8, low(h, [(0, 3.9, 0, 1)], 2 if i in (2, 3) else 1 if i in (1, 5) else 2, .5), (-31, -29, -27, -26, -28, -31)[i], .1, att=.2)
    c.part(B, voices, 24, pad(HARM_A2, "A3", "F5", 3, .5), -29, .6)
    c.part(B, voices, 40, pad(forms[5].replace("maj7", ""), "A3", "D5", 3, .35), -32, .6)
    # far work: hammer on the slip, once in a while
    c.part(B, big_drum, 0, [(k * 16, 1, 52., .35) for k in range(12)], -31, .7)
    c.part(B, big_drum, 24, hits(8, "X...|....|x.....x.|....", 48., .55), -29, .6)
    c.part(B, anvil, 16, hits(8, "........|......o.", 392., .4) + [(32 + b, d, f, v) for b, d, f, v in hits(8, "..o.....|......o.", 392., .4)], -37, .9)
    c.part(B, swell, 23, [(0, 4, 0, .6)], -33, .4)
    c.part(B, ratchet, 24, hits(16, "o.x.o.x.o.x.o.xx", 1900., .4), -42, .3)
    # tune
    c.part(L, felt, 0, line("D4:1.5 A4:.5 G4:2 | r:4 | D4:1.5 A4:.5 G4:1 F4:1 | r:4 | D4:1.5 A4:.5 C5:2 | r:4 | r:2 G4:1 E4:1 | D4:4", v=.5), -24, .5)
    c.part(L, felt, 0, line("D2+D3:8 | Bb1+Bb2:8 | F2+C3:8 | C2+G2:4 | G2+D3:4", v=.35), -30, .4)
    c.part(L, horn, 8, line(THEME_A, v=.5), -22.5, .55)
    c.part(L, felt, 8, arp(HARM_A, "0 2 3 4 5 4 3 2", .5, "D3", .4), -30, .5)
    c.part(L, strings, 16, line(THEME_B, v=.6), -21, .45, bright=.6, players=7)
    c.part(L, felt, 16, arp(HARM_B, "0 2 3 5 4 3 2 3", .5, "C3", .45), -29, .5)
    c.part(L, horn, 16, line("F4:4 | G4:4 | F4:4 | C4:4 | D4:4 | C4:4 | E4:4 | F4:4", v=.4), -27, .5)
    c.part(L, strings, 24, line(THEME_A2, 12, .7), -21, .45, bright=.65, players=7)
    c.part(L, horn, 24, line("r:4 | G4:2 C5:2 | A4:4 | B4:2 G4:2 | D5:4 | E5:2 C5:2 | A4:4 | F4:2 A4:2", v=.55), -24, .5)
    c.part(L, bars, 24, arp(HARM_A2, "5 . 3 . 4 . 3 .", .5, "D4", .35), -32, .6)
    c.part(L, felt, 32, line("r:2 F5:1 E5:1 | E5:1.5 D5:.5 C5:2 | r:2 C5:1 G4:1 | A4:4 | D5:1.5 A5:.5 F5:2 | C5:4 | Bb4:1.5 D5:.5 F5:2 | E5:4", v=.45), -24, .55)
    c.part(L, felt, 32, arp(forms[4], "0 . 2 . 3 . 2 .", .5, "A2", .35), -30, .5)
    c.part(L, bars, 32, line("r:4 | r:4 | r:4 | A5:2 D6:2 | r:4 | r:2 A5:2 | r:4 | r:4", v=.3), -34, .8)
    c.part(L, reed, 40, line("D4:1.5 A4:.5 G4:2 | E4:4 | r:4 | D4:1.5 A4:.5 F4:2 | D4:4 | r:4 | r:4 | r:4", v=.4), -26, .6)
    c.part(L, felt, 40, line("r:4 | r:4 | r:2 D5:1 A4:1 | r:4 | r:4 | Bb3+D4+F4:4 | A3+D4+E4:4 | A3+C#4+E4:4", v=.35), -27, .5)
    return c, (), {}


def yard():
    c = Cue("yard", 84, 56)
    B, W, U = "yard_bed", "yard_work", "yard_tune"
    H = ["Dm7*2 G/D*2 Fmaj7*2 C*2", "Bbmaj7*2 C*2 Am7*2 Dm7*2", HARM_B, "Dm7*2 G/D*2 Fmaj7*2 C*2", "Gm7*2 C*2 Fmaj7*2 Bbmaj7*2", HARM_A2, "Bbmaj7*2 F/A*2 Gm7*2 C*2"]
    for i, h in enumerate(H):
        c.part(B, strings, i * 8, pad(h, "F3", "E5", 4, .4), -28, .4, bright=.3, att=1.1, rel=1.0)
        c.part(B, bass, i * 8, low(h, [(0, 2.4, 0, 1), (2.5, 1.4, 0, .6)] if i % 2 else [(0, 3.8, 0, 1)], 2, .5), -27, .1, att=.04)
        c.part(B, felt, i * 8, [(b + (.0 if k % 2 else .02), 3.6, m, .32) for k, (b, d, m, v) in enumerate(pad(h.replace("maj7", ""), "C3", "C5", 3, .4))], -29, .5)
    # work: a line shaft turning over, bench hammers answering
    for i, h in enumerate(H):
        c.part(W, pluck, i * 8, arp(h, ("0 . 2 3 . 2 4 .", "0 2 . 3 2 . 4 3", "0 . 3 2 4 . 3 2")[i % 3], .5, "A2", .55), -26, .3)
        if i not in (0, 4):
            c.part(W, bars, i * 8, arp(h, ("5 . . 3 . . 4 .", ". 4 . . 3 . . 5")[i % 2], .5, "C4", .3), -31, .6)
    c.part(W, ratchet, 0, hits(56, "x.o.o.o.x.o.o.oo|x.o.o.o.x.oox.o.", 1500., .5), -38, .25)
    c.part(W, shaker, 8, hits(24, "o.x.o.x.o.x.o.x."), -40, .2)
    c.part(W, shaker, 40, hits(16, "o.x.o.x.o.x.o.x."), -40, .2)
    c.part(W, tom, 0, hits(56, "x.....o.|x...o...", 82., .4), -32, .35)
    c.part(W, anvil, 8, hits(48, "....|..o.|....|...o", 466.2, .4), -39, .8)
    c.part(W, press, 0, hits(56, "........|......x.|........|..o.....", 0, .6), -40, .4)
    c.part(W, sheet, 16, hits(32, "..o.", 150., .35), -39, .5)
    # tune: hummed over the bench
    c.part(U, felt, 0, line("r:4 | r:4 | r:4 | r:2 A4:1 G4:1 | D4:1.5 A4:.5 G4:2 | r:4 | E4:3 G4:1 | r:4", v=.42), -24.5, .5)
    c.part(U, felt, 8, line("D4:1.5 A4:.5 C5:2 | D5:2 A4:2 | G4:1.5 E4:.5 C4:2 | r:4 | E5:1.5 D5:.5 C5:2 | A4:4 | D4:1.5 A4:.5 C5:1 A4:1 | D5:4", v=.45), -24, .5)
    c.part(U, reed, 16, line(THEME_B, v=.45), -24.5, .5)
    c.part(U, bars, 24, line("r:4 | D5:1.5 A5:.5 G5:2 | r:4 | D5:1.5 A5:.5 B5:2 | r:4 | C6:1 A5:1 E5:2 | r:4 | G5:1.5 E5:.5 D5:2", v=.4), -28, .7)
    c.part(U, felt, 32, line("Bb4:1.5 D5:.5 F5:2 | r:2 D5:1 Bb4:1 | E5:1.5 D5:.5 G4:2 | r:4 | A4:1.5 C5:.5 E5:2 | C5:4 | D5:1.5 A4:.5 F4:2 | r:4", v=.42), -24.5, .5)
    c.part(U, horn, 40, line(THEME_A2, v=.35), -25, .6)
    c.part(U, felt, 40, line("r:4 | r:2 G5:1 E5:1 | r:4 | r:2 B4:1 D5:1 | r:4 | r:4 | r:2 A4:2 | D5:1 E5:1 F5:2", v=.35), -28, .5)
    c.part(U, strings, 48, line("D5:4 | F5:4 | C5:4 | A4:4 | Bb4:4 | D5:4 | C5:4 | G4:4", v=.4), -26, .6, bright=.4, players=5)
    return c, (), {}


def map_():
    c = Cue("map", 75, 48)
    C, P, X = "map_calm", "map_pulse", "map_tense"
    H = ["Dm9*4 Bbmaj7*4", "Gm9*4 Asus*2 Am7*2", "F*2 C/E*2 Dm9*4", "Bbmaj9*4 C*2 Dm*2", "Gm9*4 Dm/F*2 Am7*2", "Bbmaj7*4 Asus*4"]
    for i, h in enumerate(H):
        c.part(C, strings, i * 8, pad(h, "D3", "E5", 4, .35), -26.5, .6, bright=.22, att=2.2, rel=1.8)
        c.part(C, voices, i * 8, pad(h, "D4", "A5", 2, .3), -32, .8)
        c.part(C, bass, i * 8, low(h, [(0, 3.95, 0, 1)], 1, .35), -29, .1, att=.6)
    c.part(C, bars, 0, line("r:4 | D5:1.5 A5:.5 G5:2 | r:4 | r:4 | r:4 | D5:1.5 A5:.5 F5:2 | r:4 | r:4 | r:4 | r:4 | D5:1.5 A5:.5 G5:2 | r:4 | r:4 | E5:4 | r:4 | r:4", v=.35), -29, .9)
    c.part(C, felt, 16, line("r:4 | C5:1 A4:1 F4:2 | r:4 | G4:1 E4:1 C4:2 | r:4 | D4:1.5 A4:.5 C5:2 | D5:4 | r:4", v=.35), -27, .7)
    c.part(C, bars, 24, line("r:4 | F5:2 D5:2 | r:4 | A5:2 C6:2 | r:4 | r:4 | A5:4 | r:4", v=.3), -30, .9)
    c.part(C, reed, 32, line("D5:3 C5:1 | Bb4:4 | r:4 | r:4 | D4:1.5 A4:.5 F4:2 | r:4 | r:2 E4:2 | G4:4", v=.35), -28, .7)
    c.part(C, felt, 40, line("r:4 | D5:1 F5:1 A5:2 | r:4 | r:4 | E5:4 | r:2 D5:2 | r:4 | r:4", v=.3), -29, .7)
    # pulse: ships under way
    for i, h in enumerate(H):
        c.part(P, pluck, i * 8, arp(h, "0 . 1 . 2 . 1 . 0 . 1 . 3 . 1 2", .25 if i % 2 else .5, "D2", .5), -27, .35)
        c.part(P, spicc, i * 8, arp(h, "0 0 2 0 0 2 0 2", .5, "D3", .3, accent=(1, .5, .7, .5)), -31, .4, bright=.35)
    c.part(P, big_drum, 0, hits(48, "x.......|....o...", 50., .4), -29, .5)
    c.part(P, ratchet, 0, hits(48, "o...o...o...o.o.", 1200., .4), -41, .4)
    # tense: somebody is out there.
    c.part(X, tremolo, 0, pad("Dm*4 Bb*4 Gm*4 Asus*4 F*2 C/E*2 Dm*4 Bb*4 C*2 Dm*2 Gm*4 Dm*2 Am*2 Bb*4 Asus*4", "D3", "D4", 3, .5), -25, .4)
    c.part(X, big_drum, 0, hits(48, "X.x.....|........|X.x...o.|....o...", 44., .7), -25, .4)
    c.part(X, low_brass, 0, line("r:4 | r:4 | r:4 | D2:4 | r:4 | r:4 | r:4 | Bb1:2 F2:2", v=.4), -27, .6)
    c.part(X, low_brass, 8, line("r:4 | G2:4 | r:4 | D2:1.5 A2:.5 G2:2 | r:4 | E2:4 | r:4 | r:4", v=.45), -27, .6)
    c.part(X, low_brass, 16, line("r:4 | r:4 | r:4 | r:4 | D2:1.5 A2:.5 G2:2 | F2:4 | r:4 | D2:4", v=.45), -27, .6)
    c.part(X, low_brass, 24, line("r:4 | Bb1:4 | r:4 | r:4 | C2:4 | r:4 | D2:1.5 A2:.5 C3:2 | D3:4", v=.45), -27, .6)
    c.part(X, low_brass, 32, line("r:4 | G2:4 | r:4 | r:4 | r:4 | F2:1.5 A2:.5 D3:2 | A2:4 | r:4", v=.45), -27, .6)
    c.part(X, low_brass, 40, line("r:4 | r:4 | Bb1:1.5 F2:.5 D2:2 | r:4 | A1:4 | r:4 | D2:1.5 A2:.5 G2:2 | E2:4", v=.5), -27, .6)
    c.part(X, swell, 0, [(b, 8, 0, .5) for b in (24, 56, 88, 120, 152, 184)], -31, .5)
    c.part(X, spicc, 0, arp("Dm*4 Bb*4 Gm*4 Asus*4 F*2 C/E*2 Dm*4 Bb*4 C*2 Dm*2 Gm*4 Dm*2 Am*2 Bb*4 Asus*4", "0 0 . 0 0 . 0 .", .5, "D2", .6), -27, .3, bright=.5)
    return c, (), {}


BATTLE = ["Dm*4 Bb*2 C*2", "Dm*2 F*2 Gm*2 A*2", HARM_A, HARM_A2, "Bb*2 C*2 Am*2 Dm*2", "Gm*2 Dm/F*2 Eb*2 A*2", HARM_B, HARM_A2, "Bb*2 C*2 Gm*2 A*2"]


def battle():
    c = Cue("battle", 112, 72)
    A, B, C, HA, EM = "battle_1", "battle_2", "battle_3", "battle_halyard", "battle_ember"
    R = [(0, .45, 0, 1), (1.5, .45, 0, .9), (3, .45, 0, .8)]  # 3+3+2, the engine's limp
    for i, h in enumerate(BATTLE):
        a = i * 8
        soft = i == 4
        c.part(A, spicc, a, arp(h, "0 0 0 0 0 0 0 0" if soft else "0 0 0 1 0 0 1 0", .5, "D2", .75, accent=(1, .5, .55, .95, .5, .55, .9, .5)), -24, .25, bright=.55)
        c.part(A, bass, a, low(h, [(0, 3.7, 0, 1)] if soft else R, 1, .6), -25.5, .05)
        c.part(A, big_drum, a, hits(8, "x...|...." if soft else "x..o..o.|x..o....", 46., .6), -26, .35)
        c.part(A, strings, a, pad(h, "A3", "D5", 3, .35), -31, .5, bright=.3, att=.7)
        # middle: the fight is joined
        c.part(B, spicc, a, arp(h, ("0 2 1 2 3 2 1 2", "0 1 2 3 2 1 2 1", "3 2 1 0 1 2 1 2")[i % 3], .25, "D3", .6, accent=(1, .45, .6, .45)), -26, .3, bright=.6)
        c.part(B, strings, a, pad(h, "D3", "F5", 4, .6), -26, .4, bright=.5, att=.15, rel=.3)
        if not soft:
            c.part(B, tom, a, hits(8, "x..xo.x.x..xo.xo", 98., .8, fill="x.xx o.xx X.xx XXXX"), -26, .25)
            c.part(B, tom, a, hits(8, "..o...o...o..xo.", 164., .6, fill="..o. xx.. o.xx .x.x"), -31, .25)
            c.part(B, sheet, a, hits(8, "....X.......X...", 130., .8), -29, .3)
        c.part(B, ratchet, a, hits(8, "x.oox.oox.oox.oo", 1700., .7), -36, .2)
        # full
        c.part(C, big_drum, a, hits(8, "X.......|......x." if soft else "X.....x...x.....|X.....x...x.x.x.", 52., 1, fill=None if soft else "X..x..x.X.x.XxXX"), -23, .3)
        c.part(C, crash, a, [(0, 4, 0, .8)], -29, .3)
        c.part(C, swell, a + 7, [(0, 4, 0, .8)], -28, .3)
        if not soft:
            c.part(C, low_brass, a, low(h, [(0, .8, 0, 1), (1.5, .4, 0, .8), (3, .7, 0, .9)], 1 if i % 2 else 2, .75), -25, .3)
    # the tune
    c.part(B, horn, 0, line("r:4 | r:4 | r:4 | r:4 | D4:1.5 A4:.5 F4:2 | r:4 | E4:1.5 G4:.5 C4:2 | r:4", v=.5), -25, .4)
    c.part(B, horn, 32, line("D4:3 F4:1 | D4:4 | E4:3 G4:1 | E4:4 | E4:3 A4:1 | C5:4 | D4:1.5 A4:.5 C5:2 | D5:4", v=.45), -24, .5)
    c.part(C, horn, 8, line("D4:1.5 A4:.5 F4:2 | r:4 | F4:1.5 C5:.5 A4:2 | r:4 | G4:1.5 D5:.5 Bb4:2 | r:4 | A4:1.5 E5:.5 C#5:2 | E5:4", v=.75), -22, .35)
    c.part(C, horn, 16, line(THEME_A, v=.85), -20.5, .35, players=4)
    c.part(C, strings, 24, line(THEME_A2, 12, .85), -21, .35, bright=.8, players=8, att=.08)
    c.part(C, horn, 24, line(THEME_A2, 0, .8), -22, .35)
    c.part(C, strings, 32, line("F5:8 | G5:8 | E5:8 | F5:4 | D5:4", v=.6), -25, .5, bright=.6)
    c.part(C, horn, 40, line("G4:1.5 D5:.5 Bb4:2 | r:4 | F4:1.5 D5:.5 A4:2 | r:4 | G4:1.5 Bb4:.5 Eb5:2 | r:2 D5:1 Bb4:1 | A4:1.5 C#5:.5 E5:2 | A4:4", v=.8), -21.5, .35)
    c.part(C, strings, 40, line("Bb5:8 | A5:8 | G5:8 | E5:8", v=.6), -26, .5, bright=.7)
    c.part(C, horn, 48, line(THEME_B, v=.85), -20.5, .35, players=4)
    c.part(C, strings, 48, line("C6:4 | G5:4 | F5:4 | C6:4 | D6:4 | C6:4 | G5:4 | A5:4", v=.7), -24, .4, bright=.7)
    c.part(C, strings, 56, line(THEME_A2, 12, .9), -21, .35, bright=.85, players=8, att=.08)
    c.part(C, horn, 56, line("r:4 | " + FIRST.replace("E4:4", "D4:4").replace("G4:2", "C5:2") + " | r:2 G4:1 B4:1 | Bb4:4 | G4:2 C5:2 | A4:2 D5:2 | A4:4", v=.8), -22, .35)
    c.part(C, horn, 64, line("F4:1.5 Bb4:.5 D5:2 | F5:4 | G4:1.5 C5:.5 E5:2 | G5:4 | G4:1.5 Bb4:.5 D5:2 | G5:4 | A4:2 C#5:2 | E5:4", v=.85), -21, .35, players=4)
    # Halyard: high, level, cold. The phrase at half speed, in fifths, on glass and voices.
    for a, tr in ((0, 0), (8, 0), (16, 0), (24, 0), (32, 0), (40, 0), (48, 0), (56, 0), (64, 0)):
        i = a // 8
        h = BATTLE[i]
        c.part(HA, voices, a, pad(h, "A4", "A5", 2, .6), -25, .7)
        c.part(HA, bars, a, arp(h, ("4 . . 5 . . 3 .", "3 . 5 . 4 . 5 .")[i % 2], .5, "D4", .5), -29, .6)
        top = [(b, d, m, .55) for b, d, m, v in pad(h, "E5", "E6", 1, .55)]
        c.part(HA, strings, a, top, -27, .7, bright=.75, players=5, att=.6)
    # Ember: forge floor. Low stabs off the beat, anvils, breath.
    for i, h in enumerate(BATTLE):
        a = i * 8
        c.part(EM, low_brass, a, low(h, [(0, .35, 0, 1), (.75, .35, 0, .8), (1.5, .8, 0, 1), (2.75, .35, 7, .7), (3.25, .5, 0, .9)], 2, .9), -23.5, .25)
        c.part(EM, anvil, a, hits(8, "..X...X...X..x..|..X...X...Xx.x.x", 311., .85), -29, .4)
        c.part(EM, sheet, a, hits(8, "X.......X.....x.", 88., .9), -27, .3)
        c.part(EM, press, a, hits(8, "....x.......x...", 0, .9), -35, .4)
        c.part(EM, big_drum, a, hits(8, "x..x..x.x..x..x.", 62., .8), -27, .2)
    return c, (HA, EM), {}


def foreman():
    c = Cue("foreman", 96, 56)
    A, B, C = "foreman_1", "foreman_2", "foreman_3"
    # His phrase never changes. The ground under it does.
    H = ["Dm C Dm C Dm C Dm C", "Dm C Bb Am Gm A Dm A", "Dm C Bb Am Gm A Dm A", "Bb*2 Gm*2 Eb*2 A*2", "Dm C Bb Am Gm A Dm A", "Gm*2 Dm/F*2 Eb*2 A*2", "Dm C Bb C Dm C Bb A"]
    same = " | ".join([FIRST] * 4)
    for i, h in enumerate(H):
        a = i * 8
        c.part(A, ratchet, a, hits(8, "X.o.x.o.X.o.x.o.", 1050., .8), -34, .25, human=0)
        c.part(A, bass, a, low(h, [(0, .9, 0, 1), (1, .9, 0, .6), (2, .9, 0, .8), (3, .9, 0, .6)], 1, .6), -25, .05, human=.002)
        c.part(A, organ, a, low(h, [(0, 3.9, 0, 1)], 2, .4), -28, .5, human=.002)
        if i not in (3, 5):
            c.part(A, organ, a, line(same, 0, .5), -23.5, .5, human=.002)
        c.part(A, big_drum, a, hits(8, "x...|....", 42., .7), -27, .5, human=0)
        c.part(B, spicc, a, arp(h, "0 1 2 1 3 1 2 1", .25, "D3", .6, accent=(1, .5, .7, .5)), -26, .3, human=.003)
        c.part(B, strings, a, pad(h, "D3", "D5", 4, .5), -27, .45, bright=.4)
        c.part(B, tom, a, hits(8, "X...x...X...x.x.", 82., .8), -26, .3, human=0)
        c.part(B, anvil, a, hits(8, "....x.......x...", 294., .7), -31, .6, human=0)
        c.part(C, big_drum, a, hits(8, "X.......X.......|X.......X...x...", 48., 1, fill="X...X...X.X.X.X."), -23, .35, human=.002)
        c.part(C, low_brass, a, low(h, [(0, 1.7, 0, 1), (2, 1.7, 0, .8)], 1, .8), -25, .35, human=.003)
        c.part(C, crash, a, [(0, 4, 0, .8)], -30, .4)
        c.part(C, swell, a + 7, [(0, 4, 0, .7)], -29, .3)
    c.part(B, voices, 24, pad(H[3], "D4", "F5", 3, .6), -27, .7)
    c.part(B, voices, 40, pad(H[5], "D4", "F5", 3, .6), -27, .7)
    c.part(C, horn, 8, line(same, 0, .8), -22, .4, human=.003)
    c.part(C, organ, 16, line(same, 12, .7), -23, .5, human=.003)
    c.part(C, low_brass, 16, line(same, -12, .8), -24, .4, human=.003)
    c.part(C, horn, 24, line("F4:4 | D4:4 | G4:4 | Bb4:4 | Bb4:4 | G4:4 | E4:4 | C#4:4", v=.75), -22, .45)
    c.part(C, organ, 32, line(same, 12, .7), -23, .5, human=.003)
    c.part(C, horn, 32, line(same, 0, .8), -22, .4, human=.003)
    c.part(C, horn, 40, line("Bb4:4 | D5:4 | A4:4 | D5:4 | Bb4:4 | Eb5:4 | E5:4 | C#5:4", v=.8), -21.5, .45)
    # The last eight bars answer him: yours is the second draft.
    c.part(C, strings, 48, line("r:4 | r:4 | " + SECOND + " | r:4 | r:4 | D4:1.5 A4:.5 D5:2 | E5:4", 12, .85), -20.5, .4, bright=.8, players=8, att=.08)
    return c, (), {}


def rewind():
    c = Cue("rewind", 60, 24)
    R = "rewind"
    H = ["Dm9*2 Bbmaj7*2 F*2 C*2", "Gm9*2 Dm/F*2 Bbmaj7*2 Asus*2", "Bbmaj7*2 C*2 Am7*2 Dm9*2"]
    back = ["E4:4 | G4:2 A4:.5 D4:1.5 | D5:4 | C5:2 A4:.5 D4:1.5 | A4:4 | C5:2 G4:.5 F4:1.5 | G4:4 | E4:4",
            "D5:4 | Bb4:2 A4:.5 G4:1.5 | A4:4 | F4:2 E4:.5 D4:1.5 | D5:4 | C5:2 A4:.5 D4:1.5 | E4:4 | D4:4",
            "D5:4 | A4:2 F4:.5 D4:1.5 | E4:4 | G4:2 E4:.5 C4:1.5 | C5:4 | G4:2 E4:.5 A3:1.5 | A4:4 | D4:4"]
    for i, h in enumerate(H):
        c.part(R, strings, i * 8, pad(h, "D3", "E5", 4, .35), -26, .6, bright=.25, att=1.8, rel=1.6)
        c.part(R, bass, i * 8, low(h, [(0, 3.9, 0, 1)], 1, .4), -28, .1, att=.8)
        c.part(R, reverse(felt), i * 8, line(back[i], v=.5), -23, .6, human=.004)
        c.part(R, reverse(bars), i * 8, arp(h, "3 . 5 . 4 . . .", .5, "D4", .4, dur=1.5), -31, .8, human=.004)
        c.part(R, ratchet, i * 8, hits(8, "o...o...o...o...", 1250., .4), -40, .4)
    return c, (), {}


def victory():
    c = Cue("victory", 84, 12, loop=False, tail=6)
    V = "victory"
    H = "D A/C# Bm G D/F# A Bm G Em7 Asus D*2"
    tune = "D4:1.5 A4:.5 G4:1 F#4:1 | E4:4 | D4:1.5 A4:.5 C#5:2 | D5:4 | D5:1.5 A5:.5 G5:1 F#5:1 | E5:4 | D5:1.5 F#5:.5 A5:2 | B5:4 | G5:1.5 F#5:.5 E5:2 | D5:2 E5:2 | D5:8"
    c.part(V, strings, 0, pad(H, "D3", "F#5", 4, .7), -24, .4, bright=.55)
    c.part(V, horn, 0, line(tune, 0, .85)[:9], -20, .4, players=4)
    c.part(V, strings, 4, [(b - 16, d, m, v) for b, d, m, v in line(tune, 0, .85) if b >= 16], -20, .4, bright=.8, players=8, att=.08)
    c.part(V, horn, 4, [(b - 16, d, m - 12, v) for b, d, m, v in line(tune, 0, .8) if b >= 16], -22.5, .4, players=4)
    c.part(V, low_brass, 0, low(H, [(0, 3.6, 0, 1)], 2, .7), -25, .35)
    c.part(V, bass, 0, low(H, [(0, 3.8, 0, 1)], 1, .6), -26, .05)
    c.part(V, big_drum, 0, hits(10, "X.....x.|X...x.x.", 55., .9) + [(40, 1, 55., 1.), (43, .5, 55., .6), (43.5, .5, 55., .7), (44, 1, 55., 1.)], -24, .4)
    c.part(V, spicc, 0, arp("D A/C# Bm G D/F# A Bm G Em7 Asus", "0 2 1 2 3 2 1 2", .25, "D3", .5, accent=(1, .5, .6, .5)), -28, .3)
    c.part(V, bars, 4, arp("D/F# A Bm G Em7 Asus D", "5 . 3 . 4 . 3 .", .5, "D4", .5), -28, .6)
    c.part(V, crash, 0, [(0, 4, 0, .7), (16, 4, 0, .8), (40, 4, 0, .9)], -29, .4)
    c.part(V, swell, 9, [(0, 4, 0, .8)], -28, .3)
    c.part(V, voices, 8, pad("Em7 Asus D*2", "D4", "A5", 3, .7), -26, .7)
    return c, (), {}


def defeat():
    c = Cue("defeat", 60, 8, loop=False, tail=6)
    D = "defeat"
    H = "Dm C/E Bb Gm Dm/A A Dm*2"
    c.part(D, strings, 0, pad(H, "D3", "A4", 4, .4), -25, .5, bright=.25, att=1.2, rel=1.2)
    c.part(D, reed, 0, line(FIRST + " | D4:1.5 A4:.5 F4:2 | D4:4 | r:4 | r:4 | r:4 | r:4", v=.5), -22, .6)
    c.part(D, felt, 0, line("r:4 | r:4 | r:4 | r:4 | D4:1.5 A4:.5 G4:1 F4:1 | E4:4 | D3+A3:8", v=.4), -23, .6)
    c.part(D, bass, 0, low(H, [(0, 3.9, 0, 1)], 1, .45), -27, .1, att=.4)
    c.part(D, big_drum, 0, [(0, 1, 44., .7), (8, 1, 44., .5), (16, 1, 44., .6), (24, 1, 44., .5)], -26, .8)
    return c, (), {}


def ending_mend():
    """Leave the belt whole: warm, major, settled."""
    c = Cue("ending_mend", 72, 28, loop=False, tail=7)
    E = "ending_mend"
    H = ["Dm C/E F G", "Bbmaj7 F/A Gm7 Asus", "D A/C# G D/F# Em D/F# A Bm", "G D/F# Em7 A", "D5 C/E F G Bb C D*2"]
    at = [0, 4, 8, 16, 20]
    for a, h, v in zip(at, H, (.35, .4, .55, .5, .8)):
        c.part(E, strings, a, pad(h, "D3", "F#5", 4, v), (-29, -27, -25, -25, -23)[at.index(a)], .5, bright=.2 + v * .5, att=.7, rel=.9)
        c.part(E, bass, a, low(h, [(0, 3.9, 0, 1)], 2, .5), (-31, -29, -27, -27, -25)[at.index(a)], .1, att=.1)
    c.part(E, felt, 0, line(FIRST + " | " + SECOND + " | D5:1.5 A5:.5 G5:2 | F5:1 E5:1 C5:2 | D5:1.5 F5:.5 A4:1 G4:1 | A4:4", v=.45), -23, .55)
    c.part(E, felt, 4, arp(H[1], "0 2 3 4 5 4 3 2", .5, "D3", .35), -30, .5)
    c.part(E, strings, 8, line(THEME_B.replace("F", "F").replace("D5:4", "D5:4"), -3, .6), -21, .45, bright=.55, players=7)
    c.part(E, felt, 8, arp(H[2], "0 2 3 5 4 3 2 3", .5, "D3", .4), -29, .5)
    c.part(E, horn, 16, line("B4:1.5 D5:.5 G5:2 | F#5:2 D5:2 | E5:1.5 D5:.5 B4:2 | C#5:4", v=.55), -22, .5)
    c.part(E, bars, 16, arp(H[3], "5 . 3 . 4 . 3 .", .5, "D4", .4), -30, .7)
    fin = "D5:1.5 A5:.5 G5:2 | E5:4 | D5:1.5 A5:.5 C6:2 | D6:4 | F5:1.5 D5:.5 Bb5:2 | G5:2 C6:2 | A5:8"
    c.part(E, strings, 20, line(fin, 0, .8), -20.5, .45, bright=.7, players=8)
    c.part(E, horn, 20, line(fin, -12, .7), -23, .45, players=4)
    c.part(E, voices, 20, pad(H[4], "D4", "A5", 3, .7), -25, .7)
    c.part(E, big_drum, 20, hits(6, "X...|x.x.", 52., .7) + [(24, 1, 52., .9)], -27, .5)
    c.part(E, swell, 19, [(0, 4, 0, .7)], -29, .4)
    c.part(E, swell, 25, [(0, 4, 0, .7)], -29, .4)
    c.part(E, bars, 26, line("D5:.5 F#5:.5 A5:.5 D6:.5 F#6:2 | r:4", v=.4), -29, .8)
    return c, (), {}


def ending_forge():
    """Take the belt and keep building: strong, unresolved, the hammers do not stop."""
    c = Cue("ending_forge", 84, 32, loop=False, tail=7)
    E = "ending_forge"
    H = ["Dm*4", HARM_A, HARM_A2, "Bb*2 C*2", "Gm F/A Bb C", "D5*4"]
    at = [0, 4, 12, 20, 24, 28]
    for k, (a, h, v) in enumerate(zip(at, H, (.4, .55, .75, .7, .8, .8))):
        n = len(chords(h))
        c.part(E, strings, a, pad(h, "D3", "F5", 4, v), (-29, -27, -24.5, -25, -23.5, -23.5)[k], .4, bright=.25 + v * .5)
        c.part(E, bass, a, low(h, [(0, 1.4, 0, 1), (1.5, 1.4, 0, .8), (3, .9, 0, .8)], 1, .6), (-28, -27, -25, -25, -24, -25)[k], .05)
        c.part(E, big_drum, a, hits(n, "x..x..x.", 48., .5 + .1 * k), (-28, -27, -25, -25, -23.5, -25)[k], .35)
        if k:
            c.part(E, sheet, a, hits(n, "....x.......x...", 110., .8), (-34, -34, -30, -30, -29, -32)[k], .4)
            c.part(E, spicc, a, arp(h, "0 1 2 1 2 1 2 1", .25, "D3", .55, accent=(1, .5, .6, .5)), (-30, -30, -27, -27, -26, -28)[k], .3)
    c.part(E, anvil, 0, hits(31, "..x...x.|......x.", 392., .7), -32, .6)
    c.part(E, ratchet, 0, hits(31, "x.oox.oox.oox.oo", 1600., .5), -38, .25)
    c.part(E, horn, 4, line(THEME_A, v=.65), -21.5, .45, players=3)
    c.part(E, horn, 12, line(THEME_A2, v=.8), -21, .4, players=4)
    c.part(E, strings, 12, line(THEME_A2, 12, .75), -21.5, .4, bright=.7, players=8, att=.1)
    c.part(E, horn, 20, line("D4:1.5 F4:.5 Bb4:2 | D5:4 | E4:1.5 G4:.5 C5:2 | E5:4", v=.8), -21, .4, players=4)
    c.part(E, low_brass, 20, low("Bb*2 C*2 Gm F/A Bb C D5*3", [(0, 1.3, 0, 1), (1.5, 1.2, 0, .8), (3, .8, 0, .9)], 2, .8), -24, .35)
    c.part(E, strings, 24, line("Bb5:4 | A5:4 | D6:4 | C6:4 | D6:12 | r:4", v=.85), -21, .45, bright=.8, players=8)
    c.part(E, horn, 24, line("D5:4 | C5:4 | F5:2 D5:2 | G4:2 C5:2 | " + "D4:1.5 A4:.5 G4:2 | D4:1.5 A4:.5 C5:2 | D5:8", v=.8), -21, .45, players=4)
    c.part(E, crash, 12, [(0, 4, 0, .7), (32, 4, 0, .7), (48, 4, 0, .8), (64, 4, 0, .9)], -29, .4)
    c.part(E, swell, 23, [(0, 4, 0, .8), (16, 4, 0, .8)], -28, .4)
    c.part(E, big_drum, 31, [(0, 1, 44., 1.)], -22, .6)
    return c, (), {}


def credits():
    c = Cue("credits", 84, 56, loop=False, tail=7)
    K = "credits"
    H = [HARM_A, HARM_A2, "Bbmaj7*2 C*2 Am7*2 Dm7*2", HARM_B, HARM_A2, "D A/C# G D/F# Em D/F# A Bm", "G D/F# Em7 A D C G D"]
    for i, h in enumerate(H):
        a = i * 8
        c.part(K, strings, a, pad(h, "D3", "F#5", 4, .35 + .07 * i), -29 + .8 * i, .45, bright=.25 + .06 * i, att=.6, rel=.8)
        c.part(K, bass, a, low(h, [(0, 2.4, 0, 1), (2.5, 1.4, 0, .6)] if i else [(0, 3.9, 0, 1)], 2, .55), -28 + .5 * i, .1)
        if i:
            c.part(K, pluck, a, arp(h, ("0 . 2 3 . 2 4 .", "0 2 . 3 2 . 4 3")[i % 2], .5, "A2", .5), -27, .3)
            c.part(K, ratchet, a, hits(8 if i < 6 else 7, "x.o.o.o.x.o.o.oo", 1500., .5), -38, .25)
            c.part(K, tom, a, hits(8 if i < 6 else 7, "x.....o.|x...o...", 82., .5), -31 + .4 * i, .35)
        if i > 2:
            c.part(K, spicc, a, arp(h, "0 1 2 1 3 1 2 1", .25, "D3", .5, accent=(1, .5, .6, .5)), -30 + .3 * i, .3)
            c.part(K, big_drum, a, hits(8 if i < 6 else 7, "X.....x.|x.......", 50., .6), -28, .4)
            c.part(K, sheet, a, hits(8 if i < 6 else 7, "..x.", 130., .5), -35, .4)
    c.part(K, felt, 0, line(THEME_A, v=.45), -23, .55)
    c.part(K, felt, 0, arp(HARM_A, "0 . 2 . 3 . 2 .", .5, "D3", .35), -30, .5)
    c.part(K, reed, 8, line(THEME_A2, v=.5), -23, .5)
    c.part(K, bars, 8, arp(HARM_A2, "5 . . 3 . . 4 .", .5, "C4", .35), -30, .6)
    c.part(K, felt, 16, line("D5:1.5 F5:.5 A5:2 | F5:2 D5:2 | E5:1.5 D5:.5 G4:2 | C5:4 | E5:1.5 C5:.5 A4:2 | G4:2 E4:2 | D4:1.5 A4:.5 C5:2 | D5:4", v=.5), -23, .5)
    c.part(K, voices, 16, pad(H[2], "D4", "A5", 2, .4), -31, .8)
    c.part(K, strings, 24, line(THEME_B, v=.65), -21, .45, bright=.6, players=7)
    c.part(K, horn, 24, line("F4:4 | G4:4 | F4:4 | C4:4 | D4:4 | C4:4 | E4:4 | F4:4", v=.45), -26, .5)
    c.part(K, horn, 32, line(THEME_A2, v=.75), -21, .45, players=4)
    c.part(K, bars, 32, arp(HARM_A2, "5 . 3 . 4 . 3 .", .5, "D4", .4), -29, .6)
    c.part(K, strings, 40, line(THEME_B, -3, .7), -20.5, .45, bright=.65, players=8)
    c.part(K, horn, 40, line("D4:4 | E4:4 | D4:4 | A4:4 | B4:4 | A4:4 | C#5:4 | B4:4", v=.6), -24, .5)
    c.part(K, voices, 40, pad(H[5], "D4", "A5", 3, .6), -27, .7)
    end = "B4:1.5 D5:.5 G5:2 | F#5:2 D5:2 | E5:1.5 F#5:.5 G5:2 | E5:2 C#5:2 | D5:1.5 A5:.5 F#5:2 | E5:4 | D5:1.5 G5:.5 B5:2 | A5:4"
    c.part(K, strings, 48, line(end, 0, .8), -20, .45, bright=.7, players=8)
    c.part(K, horn, 48, line(end, -12, .75), -22.5, .45, players=4)
    c.part(K, voices, 48, pad(H[6], "D4", "A5", 3, .7), -26, .7)
    c.part(K, swell, 47, [(0, 4, 0, .7)], -29, .4)
    c.part(K, crash, 48, [(0, 4, 0, .7), (28, 4, 0, .8)], -30, .4)
    return c, (), {}


CUES = {"menu": menu, "yard": yard, "map": map_, "battle": battle, "foreman": foreman, "rewind": rewind, "victory": victory,
        "defeat": defeat, "ending_mend": ending_mend, "ending_forge": ending_forge, "credits": credits}


def main(want):
    path = os.path.join(HERE, "music_table.json")
    table = json.load(open(path)) if os.path.exists(path) else {}
    for name in want or CUES:
        t0 = time.time()
        c, colour, _o = CUES[name]()
        cl = c.clashes()
        out = c.finish(-18.0, colour) if c.loop else c.finish(-18.0, colour, 4.2, .85)
        full = sum(v for k, v in out.items() if k not in colour)
        every = sum(out.values())
        row = {"bpm": c.bpm, "bars": c.bars, "loop": c.loop, "samples": c.n, "length": round(c.n / SR, 1), "stems": list(out), "colour": list(colour),
               "lufs": round(float(loud_int(full)), 1), "peak": round(float(true_peak(every)), 1), "stem_lufs": {}}
        for s, x in out.items():
            write_ogg(os.path.join(OUT, "music", s + ".ogg"), x, 3)
            if c.loop:
                row.setdefault("cut", {})[s] = round(edge_error(x, read_ogg(os.path.join(OUT, "music", s + ".ogg"))), 1)
            row["stem_lufs"][s] = round(float(loud_int(x)), 1)
        table = json.load(open(path)) if os.path.exists(path) else {}
        table[name] = row
        print(f"{name}: {row['length']} s, full {row['lufs']} LUFS, peak {row['peak']} dBTP, stems {row['stem_lufs']}, cut {row.get('cut')}, {time.time() - t0:.0f} s")
        for k, v in list(cl.items())[:40]:
            print("   close notes: bar", *k, v)
        save_json(path, {k: table[k] for k in CUES if k in table})


if __name__ == "__main__":
    main(sys.argv[1:])
