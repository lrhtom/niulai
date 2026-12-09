# -*- coding: utf-8 -*-
"""
gen_codeflow_bgm.py —— agent boss 战那一屏的背景音：**代码流**（自己合成的，没有第三方素材）

用户令 2026-09-12：「boss战背景音效使用代码流」

（同一天用户给过一条现成素材试了一下，看完说「改回之前的」—— 现在用的还是这个脚本出的这一条。）

    python art/script/gen_codeflow_bgm.py
    -> audio/ambience/code_flow.ogg     LOOP_SEC 秒，**无缝循环**

## 这条声音是什么

值班室是"扭曲的代码空间"（`2d/boss/codespace.gdshader` 那一片一列列往下淌的伪字形）。
这条背景音就是那张画面的声音版，四层：

    底噪    50 / 100 Hz 两条正弦 + 很慢的起伏 —— 机器还开着
    数据流  带通噪声（1.2~4 kHz），按很慢的波涨落 —— 一片字在流
    字粒    16 分音符格子上的短促"嘀"（8~20 ms 的衰减正弦，音高从一组固定音里挑）
            —— 一个字落定一下；密度 ~55%，所以听着是不规则的
    换行    每隔几秒一道往下滑的啾 —— 一行走完了

## 无缝怎么做

**所有事件都按 `t % LOOP_SEC` 写回缓冲区**：一个字粒在第 23.99 秒响、尾巴 20 ms，
那 10 ms 就绕回到第 0 秒上去。底噪那两条正弦的周期也都能整除 LOOP_SEC。
所以首尾是**真的**接得上，不是靠交叉淡化糊过去的（淡化会在接缝处把底噪压出一个坑）。

峰值压到 -16 dBFS；实际在游戏里多响由 `Global.CODE_FLOW_DB` 定（照 room_tone 那条量出来的）。
"""
import os
import subprocess
import sys
import wave

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
PROJ = os.path.abspath(os.path.join(HERE, "..", ".."))
DST = os.path.join(PROJ, "audio", "ambience", "code_flow.ogg")
TMP = os.path.join(HERE, "_codeflow_tmp.wav")

SR = 44100
LOOP_SEC = 24.0
PEAK_DB = -16.0
## 字粒的音高（Hz）—— 一组窄的、偏高的音，像终端里"嘀"的一声
TICK_HZ = [1046.5, 1244.5, 1567.98, 1864.66, 2093.0, 2489.02, 3135.96]
## 一秒几格（16 分音符 @ 120 BPM = 8 格）
GRID = 8.0
TICK_P = 0.55                       # 每格响的概率


def _wrap_add(buf, start, seg):
    """把一段写进环形缓冲（超出末尾的绕回开头）—— 无缝循环靠这个"""
    n = len(buf)
    i = int(start) % n
    if i + len(seg) <= n:
        buf[i:i + len(seg)] += seg
    else:
        k = n - i
        buf[i:] += seg[:k]
        buf[:len(seg) - k] += seg[k:]


def main():
    rng = np.random.default_rng(20260912)
    n = int(SR * LOOP_SEC)
    t = np.arange(n) / SR
    out = np.zeros(n)

    # ---- 底噪：50 / 100 Hz，周期整除 LOOP_SEC；两条很慢的起伏（1/8、1/12 圈）
    slow = 1.0 + 0.25 * np.sin(2 * np.pi * t / LOOP_SEC * 3.0) + 0.15 * np.sin(2 * np.pi * t / LOOP_SEC * 5.0)
    out += 0.20 * slow * np.sin(2 * np.pi * 50.0 * t)
    out += 0.10 * slow * np.sin(2 * np.pi * 100.0 * t + 1.1)

    # ---- 数据流：带通噪声。用 FFT 直接裁频段，首尾天然连续（循环卷积）
    noise = rng.standard_normal(n)
    spec = np.fft.rfft(noise)
    freqs = np.fft.rfftfreq(n, 1.0 / SR)
    band = np.exp(-((np.log(np.clip(freqs, 1e-3, None) / 2200.0)) ** 2) / (2 * 0.55 ** 2))
    stream = np.fft.irfft(spec * band, n)
    stream /= np.abs(stream).max() + 1e-9
    wave_env = 0.35 + 0.65 * (0.5 + 0.5 * np.sin(2 * np.pi * t / LOOP_SEC * 7.0 + 0.7))
    out += 0.16 * stream * wave_env

    # ---- 字粒：格子上的短"嘀"
    steps = int(LOOP_SEC * GRID)
    for s in range(steps):
        if rng.random() > TICK_P:
            continue
        start = (s / GRID + rng.normal(0.0, 0.004)) * SR
        dur = rng.uniform(0.008, 0.020)
        m = int(dur * SR)
        env = np.exp(-np.linspace(0.0, 9.0, m))
        hz = TICK_HZ[rng.integers(0, len(TICK_HZ))]
        seg = 0.11 * rng.uniform(0.5, 1.0) * env * np.sin(2 * np.pi * hz * np.arange(m) / SR)
        _wrap_add(out, start, seg)

    # ---- 换行：每 3~5 秒一道往下滑的啾
    at = rng.uniform(0.0, 3.0)
    while at < LOOP_SEC:
        m = int(0.18 * SR)
        k = np.arange(m) / SR
        f = np.linspace(2400.0, 700.0, m)
        env = np.exp(-np.linspace(0.0, 5.0, m)) * (1.0 - np.exp(-np.linspace(0.0, 40.0, m)))
        seg = 0.06 * env * np.sin(2 * np.pi * np.cumsum(f) / SR)
        _wrap_add(out, at * SR, seg)
        at += rng.uniform(3.0, 5.0)

    out *= (10.0 ** (PEAK_DB / 20.0)) / (np.abs(out).max() + 1e-9)
    pcm = (np.clip(out, -1.0, 1.0) * 32767.0).astype("<i2")
    w = wave.open(TMP, "wb")
    w.setnchannels(1)
    w.setsampwidth(2)
    w.setframerate(SR)
    w.writeframes(pcm.tobytes())
    w.close()
    subprocess.run(["ffmpeg", "-v", "error", "-y", "-i", TMP, "-codec:a", "libvorbis", "-q:a", "5", DST], check=True)
    os.remove(TMP)
    rms = 20 * np.log10(np.sqrt(np.mean(out ** 2)) + 1e-12)
    print("[codeflow] %s  %.0f 秒  峰值 %.1f dBFS  均方 %.1f dB" % (DST, LOOP_SEC, PEAK_DB, rms))
    return 0


if __name__ == "__main__":
    sys.exit(main())
