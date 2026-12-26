"""내레이션(out/voice*.wav)에 직접 합성한 배경음·효과음을 섞어 out/audio.wav 를 만든다."""
import subprocess
from pathlib import Path
import numpy as np

SR, DUR = 48000, 8.2
OUT = Path(__file__).parent / "out"
N = int(SR * DUR)
rng = np.random.default_rng(3)
mix = np.zeros(N)


def put(sound, at, gain=1.0):
    i = int(at * SR)
    part = sound[: N - i]
    mix[i : i + len(part)] += part * gain


def tt(d):
    return np.arange(int(d * SR)) / SR


def lowpass(x, hz):
    f = np.fft.rfft(x)
    fr = np.fft.rfftfreq(len(x), 1 / SR)
    return np.fft.irfft(f / (1 + (fr / hz) ** 4), len(x))


def fade(x, a=0.01, b=0.05):
    i, o = int(a * SR), int(b * SR)
    x = x.copy()
    x[:i] *= np.linspace(0, 1, i)
    x[-o:] *= np.linspace(1, 0, o)
    return x


def heartbeat():
    t = tt(0.22)
    return np.sin(2 * np.pi * (48 * t + 3 * (1 - np.exp(-t * 30)))) * np.exp(-t * 16)


def creak(d=0.9):
    t = tt(d)
    f = 95 + 60 * np.sin(np.pi * t / d) + 12 * np.sin(2 * np.pi * 7 * t)
    pulses = np.maximum(0, np.sin(2 * np.pi * np.cumsum(f) / SR)) ** 24
    body = lowpass(pulses - pulses.mean(), 2600) * np.sin(2 * np.pi * 640 * t + 2)
    return fade(body * np.sin(np.pi * t / d), 0.05, 0.2)


def coin(k):
    t = tt(0.5)
    f = 1175 * 2 ** (k * 2 / 12)
    return sum(a * np.sin(2 * np.pi * f * m * t) for m, a in ((1, 1), (2.76, 0.45), (5.4, 0.2))) * np.exp(-t * 11)


def thud():
    t = tt(1.1)
    low = np.sin(2 * np.pi * (42 * t + 5 * (1 - np.exp(-t * 18)))) * np.exp(-t * 5)
    return low + lowpass(rng.normal(size=len(t)), 420) * np.exp(-t * 14) * 1.6


def whoosh(d=0.35):
    t = tt(d)
    return lowpass(rng.normal(size=len(t)), 2500) * np.sin(np.pi * t / d) ** 2


# 으스스한 배경
t = tt(DUR)
drone = sum(np.sin(2 * np.pi * f * t + 0.6 * np.sin(2 * np.pi * 0.23 * t + f)) for f in (55, 82.6, 110.7, 130.8)) / 4
wind = lowpass(rng.normal(size=N), 380) * (0.6 + 0.4 * np.sin(2 * np.pi * 0.31 * t))
put(fade(drone, 0.05, 0.3), 0, 0.09)
put(fade(wind, 0.05, 0.3), 0, 0.22)
for b in np.arange(0.05, 3.5, 0.85):
    put(heartbeat(), b, 0.45)
    put(heartbeat(), b + 0.2, 0.28)
put(creak(), 1.3, 0.5)
put(whoosh(), 2.35, 0.3)
put(whoosh(), 3.45, 0.3)
# 코인과 통통 튀는 저음
for k, at in enumerate((5.0, 5.4, 5.8, 6.15, 6.5)):
    put(coin(k), at, 0.13)
for k, at in enumerate(np.arange(3.6, 6.95, 0.42)):
    p = tt(0.16)
    put(np.sin(2 * np.pi * (110, 165, 131, 165)[k % 4] * p) * np.exp(-p * 20), at, 0.2)
put(thud(), 7.05, 0.75)
put(thud(), 7.6, 0.5)

# 내레이션: 앞뒤 무음은 두고 시작 시각만 맞춘다
voice = np.zeros(N)
for i, at in enumerate((0.12, 2.65, 4.85), 1):
    raw = subprocess.run(["ffmpeg", "-v", "error", "-i", str(OUT / f"voice{i}.wav"), "-ac", "1", "-ar", str(SR), "-f", "f32le", "-"], capture_output=True, check=True).stdout
    v = np.frombuffer(raw, np.float32).astype(float)
    v = v / np.abs(v).max() * 0.8
    s = int(at * SR)
    voice[s : s + len(v)] += v[: N - s]
duck = 1 - 0.45 * np.clip(lowpass(np.abs(voice), 4) * 8, 0, 1)
final = np.tanh((mix * duck + voice) * 1.15) * 0.92
raw = (final * 32767).astype("<i2").tobytes()
subprocess.run(["ffmpeg", "-y", "-v", "error", "-f", "s16le", "-ar", str(SR), "-ac", "1", "-i", "-", "-af", "loudnorm=I=-14:TP=-1.5", "-ar", str(SR), "-ac", "2", str(OUT / "audio.wav")], input=raw, check=True)
print("완성: out/audio.wav")
