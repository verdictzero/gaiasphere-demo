#!/usr/bin/env python3
"""The sounds of the multitool landing (SCRIPT_sfx.gd), made from nothing: no
recordings, every one worked out here, three of each so no two blows sound
quite alike (and each is played a little higher or lower again).

    clank_N.wav   metal on stone or on metal: a struck plate's ringing (its
                  partials at a plate's inharmonic ratios, the high ones dying
                  first), a hard click at the start and a short thump under it
    chop_N.wav    a blade into wood: a dull band of noise round the wood's own
                  note, a short low body to it, and the crackle of fibres going
    knock_N.wav   a hammer on a plank: the hollow knock of a board, a click

    python3 tools/build_hit_sounds.py        (writes assets/sfx/*.wav)
"""
import math
import os
import wave

import numpy as np

RATE = 22050
OUT = os.path.join(os.path.dirname(__file__), "..", "assets", "sfx")


def biquad_bandpass(x, f, q):
    w = 2 * math.pi * f / RATE
    alpha = math.sin(w) / (2 * q)
    b0, b1, b2 = alpha, 0.0, -alpha
    a0, a1, a2 = 1 + alpha, -2 * math.cos(w), 1 - alpha
    y = np.zeros_like(x)
    x1 = x2 = y1 = y2 = 0.0
    for i, v in enumerate(x):
        o = (b0 * v + b1 * x1 + b2 * x2 - a1 * y1 - a2 * y2) / a0
        x2, x1, y2, y1 = x1, v, y1, o
        y[i] = o
    return y


def lowpass(x, f):
    k = 1 - math.exp(-2 * math.pi * f / RATE)
    y = np.zeros_like(x)
    acc = 0.0
    for i, v in enumerate(x):
        acc += (v - acc) * k
        y[i] = acc
    return y


def env(t, decay):
    return np.exp(-t / decay)


def clank(rng, f0):
    n = int(RATE * 0.75)
    t = np.arange(n) / RATE
    out = np.zeros(n)
    for ratio, amp, decay in [(1.0, 1.0, 0.22), (2.76, 0.7, 0.13), (5.40, 0.45, 0.07), (8.93, 0.3, 0.04), (13.3, 0.18, 0.025)]:
        f = f0 * ratio * rng.uniform(0.985, 1.015)
        if f > RATE * 0.45:
            continue
        out += amp * np.sin(2 * math.pi * f * t + rng.uniform(0, 6.28)) * env(t, decay)
    click = rng.normal(0, 1, n) * env(t, 0.004)
    thump = np.sin(2 * math.pi * 110 * t) * env(t, 0.03)
    return out * 0.55 + click * 0.9 + thump * 0.5


def chop(rng, note):
    n = int(RATE * 0.4)
    t = np.arange(n) / RATE
    noise = rng.normal(0, 1, n)
    band = biquad_bandpass(noise, note, 1.6) * env(t, 0.05) * 3.0
    body = np.sin(2 * math.pi * note * 0.32 * t) * env(t, 0.07)
    crackle = np.zeros(n)
    for _ in range(14):
        at = int(rng.uniform(0.004, 0.07) * RATE)
        crackle[at:at + 30] += rng.normal(0, 1, 30) * np.exp(-np.arange(30) / 6.0) * rng.uniform(0.3, 1.0)
    crackle = biquad_bandpass(crackle, 2400, 0.9)
    hit = lowpass(rng.normal(0, 1, n), 1800) * env(t, 0.008) * 2.0
    return band + body * 0.9 + crackle * 0.8 + hit


def knock(rng, note):
    n = int(RATE * 0.45)
    t = np.arange(n) / RATE
    board = np.sin(2 * math.pi * note * t) * env(t, 0.09)
    board += 0.5 * np.sin(2 * math.pi * note * 2.3 * t + 1.0) * env(t, 0.05)
    board += 0.25 * np.sin(2 * math.pi * note * 4.1 * t + 2.0) * env(t, 0.03)
    hollow = biquad_bandpass(rng.normal(0, 1, n), note * 1.5, 3.0) * env(t, 0.06) * 2.0
    click = lowpass(rng.normal(0, 1, n), 3000) * env(t, 0.005) * 1.5
    return board + hollow + click


def write(name, x):
    # (A fade over the last few milliseconds, and the loudest point at -3 dB.)
    fade = min(len(x), int(RATE * 0.02))
    x[-fade:] *= np.linspace(1, 0, fade)
    x = x / max(1e-6, np.abs(x).max()) * 0.7
    data = (np.clip(x, -1, 1) * 32767).astype("<i2").tobytes()
    with wave.open(os.path.join(OUT, name), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(RATE)
        w.writeframes(data)
    print(name)


def main():
    os.makedirs(OUT, exist_ok=True)
    rng = np.random.default_rng(2027)
    for i, f0 in enumerate([1180.0, 940.0, 1420.0]):
        write("clank_%d.wav" % (i + 1), clank(rng, f0))
    for i, note in enumerate([520.0, 430.0, 610.0]):
        write("chop_%d.wav" % (i + 1), chop(rng, note))
    for i, note in enumerate([240.0, 290.0, 205.0]):
        write("knock_%d.wav" % (i + 1), knock(rng, note))


main()
