# -*- coding: utf-8 -*-
"""
gen_balloon_sfx.py —— 4F **吸氧**那一下的气球吹动声（合成的，不是下的素材）

    python art/script/gen_balloon_sfx.py
    -> audio/sfx/balloon_fill.ogg     LOOP_SEC 秒，**无缝循环**

用户令 2026-09-12：「吸氧添加气球吹动音效」。

## 为什么是循环，而且是"平的"

吸氧是**压着鼠标不放**的动作（0.05 秒回一格，空到满 5 秒），所以这条声音
必须能一直接下去 —— 它是个循环，不是一下。

而"气球越吹越紧"那个**变化**不烤进文件里：烤进去就只有一种长度，
补两格和补满一瓶听着一样。变化放在代码里做（`f4_fill.gd` 按氧气量抬
`pitch_scale`，越满越紧），文件本身保持平的、随便从哪儿接都行。

## 三层

    气流   700~5000 Hz 的带通噪声 —— 嘴/瓶口吹进去的那股风，是主体
    橡胶   三条窄谐振（约 320 / 540 / 880 Hz，Q=12）慢慢飘 —— **气球是橡胶的**，
           没有这层就是一条纯风声，听着像漏气不像吹气球
    身子   150 Hz 以下的低通噪声，很轻 —— 球体本身的那点闷

三层的慢起伏（`WOBBLE_HZ`）周期都能整除 LOOP_SEC，所以接缝处**相位是连的**。

## 无缝怎么做（比 gen_breath_sfx 多一道）

那边的呼吸两头本来就是静音，绕回去就行。这条是**从头响到尾**的，
所以 IIR 滤波器的状态也必须首尾接得上：把噪声接成两份连着滤
（`_filt_circ`），只取后一半 —— 这样第 0 个样本的滤波器状态正好是
第 n 个样本之后的状态，环起来是连的。不这么做的话每滤一层就在接缝上
留一个小台阶，三层叠起来就是一声"咔"。

**噪声源本身也要是循环的**：先摇 n 个样本，再把它当成周期信号接两遍，
不是摇 2n 个。

## 响度

峰值 -13 dBFS（art/script/quiet_sfx.py 那条线）。游戏里多响由
`f4_fill.O2_DB` 再定一次。
"""
import math
import os
import subprocess
import sys
import wave

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
PROJ = os.path.abspath(os.path.join(HERE, "..", ".."))
DST = os.path.join(PROJ, "audio", "sfx", "balloon_fill.ogg")
TMP = os.path.join(HERE, "_balloon_tmp.wav")

SR = 44100
LOOP_SEC = 3.0
PEAK_DB = -13.0
SEED = 20260912
## 橡胶那三条谐振（Hz, Q）。**别往高里挪** —— 上到 1.5k 以上就从"橡胶"变成"哨子"
RUBBER = [(320.0, 12.0), (540.0, 14.0), (880.0, 11.0)]
## 慢起伏的频率（Hz）。**必须能整除 1/LOOP_SEC**，否则接缝处相位对不上
WOBBLE_HZ = [1.0 / 3.0, 2.0 / 3.0]


def _loop_noise(rng, n):
    """一段**本身就是周期的**噪声：摇 n 个，要两份就是同一份接两遍。"""
    return rng.standard_normal(n)


def _filt_circ(x, step):
    """把 step（一个逐样本的滤波器函数）**循环地**作用在 x 上。

    做法：接成 [x, x] 连着滤，只取后一半 —— 滤波器跑完第一遍之后状态已经
    收敛到"周期信号的稳态"，第二遍的首尾因此是连的。
    """
    y = step(np.concatenate([x, x]))
    return y[x.size:]


def _lowpass_step(cut):
    a = float(np.exp(-2.0 * np.pi * cut / SR))

    def step(x):
        out = np.empty_like(x)
        acc = 0.0
        for i in range(x.size):
            acc = (1.0 - a) * x[i] + a * acc
            out[i] = acc
        return out
    return step


def _reson_step(f0, q):
    """双二阶带通（RBJ bandpass，峰值增益 1）。窄 = 有音高感 = 听着像橡胶在绷。"""
    w0 = 2.0 * math.pi * f0 / SR
    alpha = math.sin(w0) / (2.0 * q)
    b0, b1, b2 = alpha, 0.0, -alpha
    a0, a1, a2 = 1.0 + alpha, -2.0 * math.cos(w0), 1.0 - alpha
    b0, b1, b2 = b0 / a0, b1 / a0, b2 / a0
    a1, a2 = a1 / a0, a2 / a0

    def step(x):
        out = np.empty_like(x)
        x1 = x2 = y1 = y2 = 0.0
        for i in range(x.size):
            xv = x[i]
            yv = b0 * xv + b1 * x1 + b2 * x2 - a1 * y1 - a2 * y2
            x2, x1 = x1, xv
            y2, y1 = y1, yv
            out[i] = yv
        return out
    return step


def _wobble(t, rng, depth):
    """几条慢正弦叠起来的起伏（均值 1）。周期整除 LOOP_SEC，所以自己就是循环的。

    **相位随机、频率不随机**：频率一旦不是 1/LOOP_SEC 的整数倍，接缝处就对不上了。
    """
    w = np.ones_like(t)
    for hz in WOBBLE_HZ:
        ph = rng.uniform(0.0, 2 * math.pi)
        w += depth * np.sin(2 * math.pi * hz * t + ph)
    return w


def main():
    rng = np.random.default_rng(SEED)
    n = int(LOOP_SEC * SR)
    t = np.arange(n) / float(SR)
    src = _loop_noise(rng, n)

    # ---- 气流：带通 700~5000
    air = _filt_circ(src, _lowpass_step(5000.0)) - _filt_circ(src, _lowpass_step(700.0))
    air *= _wobble(t, rng, 0.18)

    # ---- 橡胶：三条窄谐振，各自用不同的噪声，各自慢慢飘
    rub = np.zeros(n)
    for f0, q in RUBBER:
        s = _loop_noise(rng, n)
        r = _filt_circ(s, _reson_step(f0, q))
        r *= _wobble(t, rng, 0.35)
        rub += r / (np.abs(r).max() + 1e-9)

    # ---- 身子：很低的一点闷
    body = _filt_circ(_loop_noise(rng, n), _lowpass_step(150.0))

    air /= (np.abs(air).max() + 1e-9)
    rub /= (np.abs(rub).max() + 1e-9)
    body /= (np.abs(body).max() + 1e-9)
    out = air * 0.72 + rub * 0.30 + body * 0.16

    out *= (10.0 ** (PEAK_DB / 20.0)) / (np.abs(out).max() + 1e-9)
    pcm = (np.clip(out, -1.0, 1.0) * 32767.0).astype("<i2")
    w = wave.open(TMP, "wb")
    w.setnchannels(1)
    w.setsampwidth(2)
    w.setframerate(SR)
    w.writeframes(pcm.tobytes())
    w.close()
    subprocess.run(["ffmpeg", "-v", "error", "-y", "-i", TMP,
                    "-codec:a", "libvorbis", "-q:a", "5", DST], check=True)
    os.remove(TMP)

    # 接缝自检：这条是**从头响到尾**的，所以环点的样本跳变必须跟普通相邻样本一个量级
    d = np.abs(np.diff(out))
    wrap = abs(float(out[0] - out[-1]))
    p99 = float(np.percentile(d, 99))
    rms = 20 * np.log10(np.sqrt(np.mean(out ** 2)) + 1e-12)
    print("[balloon] %s" % DST)
    print("[balloon] %.2f 秒   峰值 %.1f dBFS   均方 %.1f dB" % (LOOP_SEC, PEAK_DB, rms))
    print("[balloon] 环点跳变 %.5f   相邻样本 99 分位 %.5f   -> %s"
          % (wrap, p99, "接得上" if wrap <= p99 else "有咔哒，查 _filt_circ"))
    return 0


if __name__ == "__main__":
    sys.exit(main())
