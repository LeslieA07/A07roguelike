"""生成占位音效（22050 Hz / 16-bit / 单声道 WAV）。

这些音频用于灰盒阶段的手感验证，不依赖任何外部素材，可随时重跑覆盖：
    python tools/gen_placeholder_sfx.py

正式音效确定后在 assets/audio/ 里替换同名文件即可，游戏代码不用改。
"""

from __future__ import annotations

import math
import random
import struct
import wave
from pathlib import Path

RATE = 22050
OUT_DIR = Path(__file__).resolve().parent.parent / "assets" / "audio"


def _write(name: str, samples: list[float], gain: float = 0.7) -> None:
    peak = max(1e-6, max(abs(s) for s in samples))
    scale = gain / peak
    data = b"".join(struct.pack("<h", int(max(-1.0, min(1.0, s * scale)) * 32767)) for s in samples)
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    with wave.open(str(OUT_DIR / f"{name}.wav"), "wb") as wav:
        wav.setnchannels(1)
        wav.setsampwidth(2)
        wav.setframerate(RATE)
        wav.writeframes(data)
    print(f"{name}.wav  {len(samples) / RATE:.2f}s")


def _length(seconds: float) -> int:
    return int(RATE * seconds)


def _noise(n: int, seed: int) -> list[float]:
    rng = random.Random(seed)
    return [rng.uniform(-1.0, 1.0) for _ in range(n)]


def _env(i: int, n: int, attack: float = 0.01, curve: float = 1.0) -> float:
    t = i / max(1, n - 1)
    a = max(1, int(RATE * attack))
    if i < a:
        return i / a
    return (1.0 - (i - a) / max(1, n - a)) ** curve


def _sweep(n: int, start: float, end: float, shape: str = "sine", curve: float = 1.0) -> list[float]:
    out = []
    phase = 0.0
    for i in range(n):
        t = i / max(1, n - 1)
        freq = start + (end - start) * (t ** curve)
        phase += 2.0 * math.pi * freq / RATE
        if shape == "square":
            out.append(1.0 if math.sin(phase) >= 0.0 else -1.0)
        elif shape == "triangle":
            out.append(2.0 / math.pi * math.asin(math.sin(phase)))
        else:
            out.append(math.sin(phase))
    return out


def _lowpass(samples: list[float], alpha: float) -> list[float]:
    out = []
    prev = 0.0
    for s in samples:
        prev += alpha * (s - prev)
        out.append(prev)
    return out


def _mix(*layers: list[float]) -> list[float]:
    n = max(len(layer) for layer in layers)
    out = [0.0] * n
    for layer in layers:
        for i, s in enumerate(layer):
            out[i] += s
    return out


def make_swing(name: str, seconds: float, seed: int, cutoff: float) -> None:
    n = _length(seconds)
    noise = _lowpass(_noise(n, seed), cutoff)
    shaped = [s * _env(i, n, 0.015, 1.6) for i, s in enumerate(noise)]
    _write(name, shaped, gain=0.55)


def make_hit() -> None:
    n = _length(0.09)
    body = _sweep(n, 170.0, 55.0, curve=0.6)
    click = [s * math.exp(-i / (RATE * 0.012)) for i, s in enumerate(_noise(n, 11))]
    _write("hit", _mix([b * _env(i, n, 0.002, 1.4) for i, b in enumerate(body)], [c * 0.35 for c in click]), gain=0.75)


def make_parry() -> None:
    n = _length(0.28)
    out = [0.0] * n
    for freq, amp, decay in ((1046.5, 0.5, 0.10), (1568.0, 0.35, 0.07), (2093.0, 0.2, 0.045)):
        for i in range(n):
            out[i] += amp * math.sin(2.0 * math.pi * freq * i / RATE) * math.exp(-i / (RATE * decay))
    click = [s * math.exp(-i / (RATE * 0.006)) for i, s in enumerate(_noise(n, 23))]
    _write("parry", _mix(out, [c * 0.25 for c in click]), gain=0.7)


def make_block() -> None:
    n = _length(0.14)
    tone = _sweep(n, 260.0, 90.0, curve=0.5)
    _write("block", [t * _env(i, n, 0.003, 1.8) for i, t in enumerate(tone)], gain=0.65)


def make_burst() -> None:
    n = _length(0.3)
    swell = _noise(n, 31)
    env = [min(1.0, i / (RATE * 0.04)) * ((1.0 - i / max(1, n - 1)) ** 1.2) for i in range(n)]
    sweep = _sweep(n, 420.0, 90.0, curve=0.5)
    _write("burst", _mix([s * e * 0.7 for s, e in zip(swell, env)], [s * e * 0.6 for s, e in zip(sweep, env)]), gain=0.7)


def make_slam() -> None:
    n = _length(0.32)
    body = _sweep(n, 110.0, 32.0, curve=0.55)
    body = [s * _env(i, n, 0.004, 1.5) for i, s in enumerate(body)]
    rumble = _lowpass(_noise(n, 41), 0.08)
    rumble = [s * _env(i, n, 0.005, 2.0) * 0.8 for i, s in enumerate(rumble)]
    _write("slam", _mix(body, rumble), gain=0.8)


def make_hurt() -> None:
    n = _length(0.2)
    body = _sweep(n, 340.0, 140.0, shape="square", curve=0.7)
    body = _lowpass([s * _env(i, n, 0.004, 1.3) for i, s in enumerate(body)], 0.35)
    _write("hurt", body, gain=0.55)


def make_enemy_die() -> None:
    n = _length(0.26)
    body = _sweep(n, 260.0, 60.0, curve=0.6)
    body = [s * _env(i, n, 0.004, 1.4) for i, s in enumerate(body)]
    noise = _lowpass(_noise(n, 53), 0.3)
    noise = [s * _env(i, n, 0.01, 1.8) * 0.7 for i, s in enumerate(noise)]
    _write("enemy_die", _mix(body, noise), gain=0.6)


def make_dash() -> None:
    n = _length(0.14)
    noise = _lowpass(_noise(n, 61), 0.5)
    shaped = [s * _env(i, n, 0.01, 2.0) for i, s in enumerate(noise)]
    _write("dash", shaped, gain=0.45)


def make_offering() -> None:
    n = _length(0.9)
    out = [0.0] * n
    for freq, amp, decay in ((523.25, 0.5, 0.35), (784.0, 0.32, 0.25), (1046.5, 0.22, 0.18), (1318.5, 0.14, 0.12)):
        for i in range(n):
            out[i] += amp * math.sin(2.0 * math.pi * freq * i / RATE) * math.exp(-i / (RATE * decay))
    _write("offering", out, gain=0.65)


def make_door() -> None:
    n = _length(0.18)
    body = _sweep(n, 150.0, 62.0, curve=0.6)
    body = [s * _env(i, n, 0.004, 1.6) for i, s in enumerate(body)]
    click = [s * math.exp(-i / (RATE * 0.008)) for i, s in enumerate(_noise(n, 71))]
    _write("door", _mix(body, [c * 0.3 for c in click]), gain=0.6)


def make_warn() -> None:
    n = _length(0.09)
    tone = _sweep(n, 880.0, 880.0)
    _write("warn", [t * _env(i, n, 0.002, 2.0) for i, t in enumerate(tone)], gain=0.4)


def _make_charge_chime(name: str, seconds: float, voices: tuple[tuple[float, float, float], ...], seed: int) -> None:
    n = _length(seconds)
    out = [0.0] * n
    for freq, amp, decay in voices:
        for i in range(n):
            attack = min(1.0, i / (RATE * 0.004))
            out[i] += amp * attack * math.sin(2.0 * math.pi * freq * i / RATE) * math.exp(-i / (RATE * decay))
    shimmer = _lowpass(_noise(n, seed), 0.35)
    for i in range(n):
        out[i] += shimmer[i] * 0.12 * math.exp(-i / (RATE * 0.035))
    _write(name, out, gain=0.6)


def make_charge_ready() -> None:
    # 一段：较短、清亮的双音提示。
    _make_charge_chime("charge_ready", 0.24, ((659.25, 0.46, 0.085), (987.77, 0.38, 0.070), (1318.51, 0.24, 0.052)), 83)


def make_charge_max() -> None:
    # 二段：更亮、更长的三和弦加高八度泛音，听感明显高过一段。
    _make_charge_chime("charge_max", 0.38, ((783.99, 0.38, 0.14), (1046.5, 0.36, 0.12), (1567.98, 0.30, 0.095), (2093.0, 0.20, 0.07), (2637.0, 0.12, 0.05)), 89)


def main() -> None:
    make_swing("swing_devout", 0.18, 3, 0.12)
    make_swing("swing_defiant", 0.11, 5, 0.3)
    make_hit()
    make_parry()
    make_block()
    make_burst()
    make_slam()
    make_hurt()
    make_enemy_die()
    make_dash()
    make_offering()
    make_door()
    make_warn()
    make_charge_ready()
    make_charge_max()


if __name__ == "__main__":
    main()
