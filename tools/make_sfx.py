#!/usr/bin/env python3
"""Synthesize the studio's own original sound effects (no third-party audio).

forge_clang.wav : metallic hammer strike (inharmonic partials, fast decay)
drum_low.wav    : low war drum hit
sparks.wav      : short crackle of sparks
ui_click.wav    : soft UI click
Battle and match (milestone 4): clash_0/1 (swords), bow, musket, cannon, hit, fall, collapse,
build_done, horn (attack alert), bell (capture), chime (age / research), fanfare (victory),
defeat, ui_open, ui_error, coin (trade).
Run: python3 tools/make_sfx.py   (needs numpy)
"""
from pathlib import Path
import wave
import numpy as np

SR = 44100
OUT = Path(__file__).resolve().parent.parent / "assets" / "audio" / "sfx"
rng = np.random.default_rng(1217)


def write(name: str, x: np.ndarray) -> None:
    x = x / max(1e-6, np.max(np.abs(x))) * 0.89
    data = (x * 32767).astype(np.int16)
    with wave.open(str(OUT / name), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(data.tobytes())


def env(n: int, attack: float, decay: float) -> np.ndarray:
    t = np.arange(n) / SR
    a = np.clip(t / max(attack, 1e-4), 0, 1)
    return a * np.exp(-t / decay)


def clang() -> np.ndarray:
    n = int(SR * 1.6)
    t = np.arange(n) / SR
    base = 523.0
    x = np.zeros(n)
    for ratio, amp, dec in [(1.0, 1.0, 0.55), (2.76, 0.6, 0.35), (5.40, 0.45, 0.22), (8.93, 0.3, 0.12), (13.3, 0.2, 0.07), (1.5, 0.35, 0.8)]:
        x += amp * np.sin(2 * np.pi * base * ratio * t + rng.uniform(0, 6)) * np.exp(-t / dec)
    hit = rng.normal(0, 1, n) * np.exp(-t / 0.012)
    body = np.sin(2 * np.pi * 90 * t) * np.exp(-t / 0.09) * 0.8
    return x * env(n, 0.001, 0.9) + hit * 0.7 + body


def drum() -> np.ndarray:
    n = int(SR * 1.4)
    t = np.arange(n) / SR
    f = 55 + 60 * np.exp(-t / 0.05)
    phase = 2 * np.pi * np.cumsum(f) / SR
    x = np.sin(phase) * np.exp(-t / 0.45)
    x += rng.normal(0, 1, n) * np.exp(-t / 0.02) * 0.25
    return x


def sparks() -> np.ndarray:
    n = int(SR * 0.6)
    x = np.zeros(n)
    for _ in range(40):
        s = int(rng.uniform(0, n - 600))
        l = int(rng.uniform(80, 500))
        x[s:s + l] += rng.normal(0, 1, l) * np.exp(-np.arange(l) / (l / 4)) * rng.uniform(0.2, 1.0)
    # high-pass-ish: difference
    x = np.diff(np.concatenate([[0], x]))
    return x * env(n, 0.001, 0.25)


def click() -> np.ndarray:
    n = int(SR * 0.08)
    t = np.arange(n) / SR
    return np.sin(2 * np.pi * 1800 * t) * np.exp(-t / 0.008) + np.sin(2 * np.pi * 900 * t) * np.exp(-t / 0.015) * 0.5


def _t(sec):
    n = int(SR * sec); return n, np.arange(n) / SR


def lowpass(x, a):
    y = np.zeros_like(x); acc = 0.0
    for i in range(len(x)): acc += a * (x[i] - acc); y[i] = acc
    return y


def clash(seed):
    r = np.random.default_rng(seed); n, t = _t(0.55); base = r.uniform(1900, 2500); x = np.zeros(n)
    for ratio, amp, dec in [(1.0, 1.0, 0.16), (1.47, 0.7, 0.11), (2.31, 0.5, 0.07), (3.7, 0.35, 0.05), (0.62, 0.4, 0.2)]:
        x += amp * np.sin(2 * np.pi * base * ratio * t + r.uniform(0, 6)) * np.exp(-t / dec)
    x += r.normal(0, 1, n) * np.exp(-t / 0.006) * 1.2
    return x * env(n, 0.0005, 0.3) * 0.8


def bow():
    n, t = _t(0.35); f = 180 + 60 * np.exp(-t / 0.03)
    tw = np.sin(2 * np.pi * np.cumsum(f) / SR) * np.exp(-t / 0.07)
    wh = lowpass(rng.normal(0, 1, n), 0.25) * np.exp(-((t - 0.12) / 0.08) ** 2) * 0.8
    return tw + wh


def musket():
    n, t = _t(0.9); crack = rng.normal(0, 1, n) * np.exp(-t / 0.015)
    boom = lowpass(rng.normal(0, 1, n), 0.05) * np.exp(-t / 0.18) * 3.0
    return crack + boom


def cannon():
    n, t = _t(1.8); f = 38 + 50 * np.exp(-t / 0.06)
    thump = np.sin(2 * np.pi * np.cumsum(f) / SR) * np.exp(-t / 0.5) * 1.4
    rumble = lowpass(rng.normal(0, 1, n), 0.02) * np.exp(-t / 0.6) * 5.0
    crack = rng.normal(0, 1, n) * np.exp(-t / 0.02) * 0.7
    return thump + rumble + crack


def hit():
    n, t = _t(0.18); f = 120 + 90 * np.exp(-t / 0.02)
    return np.sin(2 * np.pi * np.cumsum(f) / SR) * np.exp(-t / 0.05) + lowpass(rng.normal(0, 1, n), 0.3) * np.exp(-t / 0.02) * 0.6


def fall():
    n, t = _t(0.5); x = lowpass(rng.normal(0, 1, n), 0.08) * np.exp(-t / 0.08) * 2.0
    x += np.sin(2 * np.pi * 70 * t) * np.exp(-((t - 0.05) / 0.06) ** 2)
    k = int(0.22 * SR); x[k:] += (lowpass(rng.normal(0, 1, n - k), 0.1) * np.exp(-np.arange(n - k) / SR / 0.05))
    return x


def collapse():
    n, t = _t(2.2); x = lowpass(rng.normal(0, 1, n), 0.03) * env(n, 0.05, 0.7) * 4.0
    for _ in range(26):
        s = int(rng.uniform(0, n * 0.75)); l = int(rng.uniform(800, 4000)); g = rng.uniform(0.2, 0.8)
        x[s:s + l] += lowpass(rng.normal(0, 1, l), 0.25) * np.exp(-np.arange(l) / (l / 5)) * g
    return x


def tone(freqs, sec, dec, att=0.005, harm=((1, 1.0), (2, 0.35), (3, 0.15))):
    n, t = _t(sec); x = np.zeros(n)
    for f in freqs:
        for h, a in harm: x += a * np.sin(2 * np.pi * f * h * t)
    return x * env(n, att, dec)


def seq(parts):
    out = np.zeros(int(SR * max(s + len(p) / SR for s, p in parts)) + 1)
    for s, p in parts: k = int(s * SR); out[k:k + len(p)] += p
    return out


def horn():
    n, t = _t(1.1); f = 233 * (1 + 0.01 * np.sin(2 * np.pi * 5 * t)); ph = 2 * np.pi * np.cumsum(f) / SR
    x = sum(a * np.sin(ph * h) for h, a in ((1, 1), (2, .6), (3, .45), (4, .25), (5, .15)))
    a = np.clip(t / 0.08, 0, 1) * np.clip((1.1 - t) / 0.25, 0, 1)
    return seq([(0, x * a * 0.6), (0.55, x * a)])


def bell():
    n, t = _t(2.0); x = np.zeros(n)
    for ratio, amp, dec in [(1, 1, 1.2), (2.0, .5, .8), (2.76, .4, .5), (5.4, .2, .25), (0.5, .3, 1.5)]:
        x += amp * np.sin(2 * np.pi * 392 * ratio * t) * np.exp(-t / dec)
    return x * env(n, 0.002, 2.0)


def chime(): return seq([(0, tone([523.3], .9, .35)), (0.12, tone([659.3], .9, .35)), (0.24, tone([784.0], 1.2, .5))])
def build_done(): return seq([(0, clang()[:int(SR * .3)] * .5), (0.18, tone([587.3, 880], .7, .25))])
def fanfare():
    b = ((1, 1.0), (2, .7), (3, .5), (4, .3), (5, .2))
    return seq([(0, tone([392], .3, .2, .02, b)), (.25, tone([392], .3, .2, .02, b)), (.5, tone([523.3], .5, .3, .02, b)), (.9, tone([523.3, 659.3, 784], 1.6, .8, .03, b))])
def defeat():
    b = ((1, 1.0), (2, .5), (3, .3))
    return seq([(0, tone([392], .6, .4, .03, b)), (.5, tone([349.2], .6, .4, .03, b)), (1.0, tone([261.6, 311.1], 1.8, .9, .05, b)), (0, drum() * .6)])
def ui_open(): return tone([1046.5], .12, .03) * .6 + tone([1568], .12, .02) * .3
def ui_error(): return seq([(0, tone([220], .12, .05)), (.1, tone([196], .16, .06))])
def coin():
    return seq([(0, tone([2093, 2637], .3, .08, .001, ((1, 1), (2.7, .4)))), (.07, tone([2349, 3136], .35, .1, .001, ((1, 1), (2.7, .4))))])


if __name__ == "__main__":
    OUT.mkdir(parents=True, exist_ok=True)
    write("forge_clang.wav", clang())
    write("drum_low.wav", drum())
    write("sparks.wav", sparks())
    write("ui_click.wav", click())
    for name, f in dict(clash_0=lambda: clash(3), clash_1=lambda: clash(8), bow=bow, musket=musket, cannon=cannon, hit=hit, fall=fall,
                        collapse=collapse, build_done=build_done, horn=horn, bell=bell, chime=chime, fanfare=fanfare, defeat=defeat,
                        ui_open=ui_open, ui_error=ui_error, coin=coin).items():
        write(name + ".wav", f())
    print("SFX written to", OUT)
