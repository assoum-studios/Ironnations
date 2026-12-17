#!/usr/bin/env python3
"""Synthesize the studio's own original sound effects (no third-party audio).

forge_clang.wav : metallic hammer strike (inharmonic partials, fast decay)
drum_low.wav    : low war drum hit
sparks.wav      : short crackle of sparks
ui_click.wav    : soft UI click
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


if __name__ == "__main__":
    OUT.mkdir(parents=True, exist_ok=True)
    write("forge_clang.wav", clang())
    write("drum_low.wav", drum())
    write("sparks.wav", sparks())
    write("ui_click.wav", click())
    print("SFX written to", OUT)
