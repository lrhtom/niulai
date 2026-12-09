# -*- coding: utf-8 -*-
"""
gen_virus_pop_sfx.py —— 狼维修室里**打爆病毒**那一声像素爆破（合成的，不是下的素材）

    python art/script/gen_virus_pop_sfx.py

    -> audio/sfx/virus_pop_1.wav
    -> audio/sfx/virus_pop_2.wav
    -> audio/sfx/virus_pop_3.wav

用户令 2026-09-12：「第3夜里面狼修理室打爆病毒会有像素爆破的声音」。

## 为什么自己合成

`art/lib/audio/` 那几个 CC0 包里没有「像素」爆炸：sci-fi-sounds 的 explosionCrunch /
lowFrequency_explosion 是录出来的科幻爆炸（连续、厚、有混响），digital-audio 的 spaceTrash
是一团带宽很宽的电子噪声。**像素味儿**来自红白机那块声卡本身的限制，而那几条限制
正好是几行代码就能模仿的东西（同 gen_firework_sfx.py 的理由：再下一个包还要再核一次许可）。

## 照红白机（2A03）的做法，三层

    1  pop      方波，1400 -> 160 Hz 往下掉，70 毫秒 —— 病毒图标被戳破的那一下「啵」
    2  burst    **15 位 LFSR 噪声**（2A03 噪声通道的原理），时钟频率每 1/60 秒往下跳一档
                （从 7600~10500 Hz 往下掉到 300 Hz 封底），**阶梯式地**越来越粗 —— 这一层就是「爆」
    3  debris   0.09 秒以后两到四颗很短的「短周期 LFSR」小爆点（2A03 噪声通道的 93 位模式，
                出来是带金属味儿的嘶嘶），像碎掉的像素块往外崩

**三条让它听起来像像素、而不是普通爆炸的规矩**（少一条就不像）：

  · **音量是 4 位的**：15 档，每 1/60 秒才变一次（2A03 的包络就是按帧走的）——
    平滑的指数衰减一听就是现代合成器
  · **噪声是采样保持的**：LFSR 两次时钟之间输出不变，不插值 —— 这就是那股「颗粒感」
  · **不加低通、不加混响**：红白机里没有这些

## 三条不一样的

一关里病毒是 5~10 秒长一个，玩家常常连着戳好几个。同一条连放三遍一耳朵就听出来，
所以出三条（LFSR 初值、pop 的起始音高、噪声往下掉的速度都不同），
`wolf_pov.gd` 随机挑一条、再随机变调 0.94~1.08。

## 响度

**文件峰值压到 -13 dBFS**（art/script/quiet_sfx.py 那条线），代码里不再加减。
"""

import math
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
PROJ = os.path.abspath(os.path.join(HERE, "..", ".."))
OUT_DIR = os.path.join(PROJ, "audio", "sfx")
sys.path.insert(0, HERE)
from gen_ending_sfx import _write, SR      # noqa: E402

DUR = 0.46
PEAK = 0.224            ## -13 dBFS
FRAME = 1.0 / 60.0      ## 2A03 的包络 / 时钟都是按帧改的
## 每条：(LFSR 初值, pop 起始 Hz, 噪声时钟起点 Hz, 每帧往下掉的比例, 碎块时刻)
VARIANTS = [
    (0x4A31, 1400.0, 9000.0, 0.86, [0.10, 0.17, 0.25]),
    (0x1D07, 1150.0, 7600.0, 0.84, [0.09, 0.19]),
    (0x6B55, 1650.0, 10500.0, 0.88, [0.11, 0.16, 0.22, 0.30]),
]


def _quant4(v):
    """音量量化到 4 位（0..15）"""
    return round(max(0.0, min(1.0, v)) * 15.0) / 15.0


def _pop(np, n, f0):
    """方波往下掉。相位按瞬时频率积分，不会爆音"""
    out = np.zeros(n)
    dur = 0.07
    ph = 0.0
    for i in range(min(n, int(SR * dur))):
        t = i / SR
        k = t / dur
        f = f0 * (160.0 / f0) ** k
        ph += f / SR
        frame = int(t / FRAME)
        vol = _quant4(1.0 - frame / 5.0)
        out[i] = (1.0 if (ph % 1.0) < 0.5 else -1.0) * vol * 0.55
    return out


def _lfsr_noise(np, n, seed, clock0, drop, t0=0.0, frames=24, short=False, gain=1.0):
    """2A03 噪声通道：15 位 LFSR，时钟频率按帧往下跳，输出采样保持，音量 4 位按帧衰减。

    short=True 用 93 位的短周期模式（反馈取第 6 位而不是第 1 位），出来带点音高、发金属味儿
    """
    out = np.zeros(n)
    reg = seed & 0x7FFF or 1
    tap = 6 if short else 1
    start = int(t0 * SR)
    acc = 0.0
    bit = 1.0
    for i in range(start, n):
        t = (i - start) / SR
        frame = int(t / FRAME)
        if frame >= frames:
            break
        clock = max(300.0, clock0 * (drop ** frame))
        acc += clock / SR
        while acc >= 1.0:
            acc -= 1.0
            fb = ((reg & 1) ^ ((reg >> tap) & 1)) & 1
            reg = (reg >> 1) | (fb << 14)
            bit = 1.0 if (reg & 1) else -1.0
        # 平方着往下掉：前几帧顶住、尾巴快收 —— 线性掉的话一整段都一样响，听着是「沙——」不是「嘭」
        vol = _quant4((1.0 - frame / float(frames)) ** 2)
        out[i] = bit * vol * gain
    return out


def one(np, v):
    seed, pop_f, clock0, drop, debris = v
    n = int(SR * DUR)
    x = _pop(np, n, pop_f)
    x += _lfsr_noise(np, n, seed, clock0, drop, t0=0.004, frames=26, gain=0.85)
    for j, td in enumerate(debris):
        x += _lfsr_noise(np, n, seed ^ (0x155 * (j + 1)), 5200.0 - 600.0 * j, 0.93,
                         t0=td, frames=4, short=True, gain=0.40 - 0.06 * j)
    # 轻轻削一点：红白机的混音器是非线性的，叠在一起会顶住。
    # **别削狠了**：第一版用 tanh(x*1.6)，4 位包络那一格一格往下掉的台阶全被压平，
    # 头 250 毫秒峰值纹丝不动（-13 -13 -13 -14 -14），听着就是一段平的噪声
    x = np.tanh(x * 0.8)
    x *= PEAK / max(1e-9, float(np.abs(x).max()))
    # 最后 3 毫秒收个口，免得截断出一声「嗒」
    m = int(0.003 * SR)
    x[-m:] *= np.linspace(1.0, 0.0, m)
    return x


def main():
    try:
        import numpy as np
    except ImportError:
        print("!! 要 numpy")
        return 1
    os.makedirs(OUT_DIR, exist_ok=True)
    for i, v in enumerate(VARIANTS):
        x = one(np, v)
        _write(os.path.join(OUT_DIR, "virus_pop_%d.wav" % (i + 1)), x, x, np)
    return 0


if __name__ == "__main__":
    sys.exit(main())
