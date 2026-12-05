#!/usr/bin/env python3
"""Synthesize the panel's original soft two-tone chime (stdlib only) -> chime.wav.
Two gentle sine notes (E5 then B5) with a few soft overtones and a bell-like decay, played twice."""
import math, struct, sys, wave
RATE = 22050
def note(freq, start, dur, out, amp=0.32):
    n0 = int(start * RATE)
    for i in range(int(dur * RATE)):
        t = i / RATE
        env = min(1.0, t / 0.02) * math.exp(-t * 3.2)          # 20 ms attack, bell decay
        s = (math.sin(2 * math.pi * freq * t) + 0.18 * math.sin(2 * math.pi * freq * 2 * t) * math.exp(-t * 6)
             + 0.06 * math.sin(2 * math.pi * freq * 3 * t) * math.exp(-t * 9))
        out[n0 + i] += amp * env * s
total = 3.4
buf = [0.0] * int(total * RATE)
for base in (0.0, 1.6):
    note(659.25, base + 0.00, 1.2, buf)
    note(987.77, base + 0.30, 1.4, buf)
peak = max(abs(x) for x in buf) or 1
with wave.open(sys.argv[1], "wb") as w:
    w.setnchannels(1); w.setsampwidth(2); w.setframerate(RATE)
    w.writeframes(b"".join(struct.pack("<h", int(x / peak * 0.8 * 32767)) for x in buf))
