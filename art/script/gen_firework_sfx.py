# -*- coding: utf-8 -*-
"""
gen_firework_sfx.py —— 烟花炸开那一声（**合成的，不是下的素材**）

    python art/script/gen_firework_sfx.py

    -> audio/sfx/firework_1.wav
    -> audio/sfx/firework_2.wav
    -> audio/sfx/firework_3.wav

用户令 2026-09-12：「并且烟花爆炸效果你也找相关音效」。

## 为什么自己合成（同 gen_ending_sfx.py）

`art/lib/audio/` 那几个包里没有烟花：sci-fi-sounds 里那几条 explosionCrunch /
lowFrequency_explosion 是科幻爆炸（一团低频轰鸣），烟花该是**又脆又碎**的 ——
一声炸裂 + 后面一串噼啪的火星。再去下一个包就要再核一次许可
（memory/art-asset-folders），而这一声只有四层，numpy 直接写更省。

## 四层

    1  crack    5 毫秒的宽带炸裂，去掉 400 Hz 以下 —— "啪"那一下
    2  body     90 -> 45 Hz 的下行正弦 + 低通噪声，0.22 秒 —— 胸口那一点闷响
    3  crackle  0.05~1.2 秒之间六七十颗 1~3 毫秒的高频小爆点，越往后越稀越轻 ——
                **没有这层就是一声枪响**；烟花之所以是烟花全靠它
    4  echo     两条延迟（0.13 / 0.21 秒）的低通回声 —— 隔着半个城市听见的那种空间感

## 三条不一样的

一屏 0.34 秒就放一发（`code/fireworks.gd` 的 BURST_EVERY），同一条放五遍
一耳朵就听出来是复制的。所以出三条（种子不同 = 噼啪的点位、body 的音高都不同），
`fireworks.gd` 随机挑一条、再随机变调 0.9~1.15。

## 响度

**文件峰值压到 -13 dBFS**（art/script/quiet_sfx.py 那条线）：烟花是衬在
结算页背后的，不该盖过那声「干得好」。代码里再给 FIRE_DB（-6），
同屏最多五发叠起来也就在 -13 上下。
"""

import math
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
PROJ = os.path.abspath(os.path.join(HERE, "..", ".."))
OUT_DIR = os.path.join(PROJ, "audio", "sfx")
sys.path.insert(0, HERE)
from gen_ending_sfx import _write, _lowpass_fast, SR      # noqa: E402

DUR = 1.60
PEAK = 0.224            ## -13 dBFS
SEEDS = [20260912, 20260913, 20260914]


def one(np, seed):
    n = int(SR * DUR)
    t = np.arange(n) / float(SR)
    rng = np.random.default_rng(seed)
    noise = rng.standard_normal(n)

    # ---- 1 crack：5 毫秒宽带，去掉低频（低频归 body，两层都占的话就成了"噗"）
    crack = noise * np.exp(-t / 0.005)
    crack = crack - _lowpass_fast(crack, 400.0, np)

    # ---- 2 body：90 -> 45 Hz 下行 + 低通噪声，0.22 秒。相位积分（同 gen_ending_sfx 的理由）
    fb = 45.0 + 45.0 * np.exp(-t / 0.08) * float(rng.uniform(0.85, 1.15))
    body = np.sin(2.0 * math.pi * np.cumsum(fb) / float(SR)) * np.exp(-t / 0.22)
    low = _lowpass_fast(noise, 260.0, np)
    low /= max(1e-9, float(np.abs(low).max()))
    body = body * 0.8 + low * np.exp(-t / 0.14) * 0.6

    # ---- 3 crackle：几十颗小爆点，时间按指数分布撒（越往后越稀），振幅也跟着衰
    crk = np.zeros(n)
    for _ in range(int(rng.integers(60, 90))):
        at = 0.05 + float(rng.exponential(0.33))
        if at > DUR - 0.12:
            continue
        i0 = int(at * SR)
        ln = int(rng.uniform(0.001, 0.003) * SR) + 2
        env = np.exp(-np.arange(ln) / (0.0006 * SR))
        crk[i0:i0 + ln] += (rng.standard_normal(ln) * env
                            * float(rng.uniform(0.35, 1.0)) * math.exp(-at / 0.75))
    crk = crk - _lowpass_fast(crk, 1500.0, np)

    dry = crack * 0.9 + body + crk * 1.5

    # ---- 4 echo：两条延迟 + 低通（远处的墙反射回来的，高频先没了）
    def tap(sig, secs, g, cut):
        d = int(secs * SR)
        out = np.zeros(n)
        out[d:] = sig[:n - d] * g
        return _lowpass_fast(out, cut, np)

    wet = tap(dry, 0.13, 0.30, 2200.0) + tap(dry, 0.21, 0.18, 1400.0)
    mix = dry + wet
    # 左右各错开一点点高频 = 天上那一片不是一个点
    d = int(0.006 * SR)
    hi = mix - _lowpass_fast(mix, 500.0, np)
    lo = mix - hi
    hr = np.zeros(n)
    hr[d:] = hi[:n - d]
    left = lo + hi * 0.95
    right = lo + hr * 0.95
    # 尾巴淡掉，别在第 1.6 秒硬断
    fade = np.clip((DUR - t) / 0.25, 0.0, 1.0)
    left *= fade
    right *= fade
    m = max(float(np.abs(left).max()), float(np.abs(right).max()))
    g = PEAK / max(1e-9, m)
    return left * g, right * g


def main():
    try:
        import numpy as np
    except ImportError:
        print("[firework] 需要 numpy")
        return 1
    if not os.path.isdir(OUT_DIR):
        os.makedirs(OUT_DIR)
    for i, sd in enumerate(SEEDS):
        print("[firework] firework_%d" % (i + 1))
        l, r = one(np, sd)
        _write(os.path.join(OUT_DIR, "firework_%d.wav" % (i + 1)), l, r, np)
    return 0


if __name__ == "__main__":
    sys.exit(main())
