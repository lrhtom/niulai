# -*- coding: utf-8 -*-
"""
gen_turn_sfx.py —— 转身那一下的声音（**合成的，不是下的素材**）

    python art/script/gen_turn_sfx.py

    -> audio/sfx/turn_whoosh.wav

用户令 2026-09-12：值班室回头要有动画。原来转身是硬切、**一点声音都没有**；
加了 0.36 秒的甩头之后没声更空，所以配一条。

## 为什么自己合成

`art/lib/audio/` 那几个包里没有"转椅带着人转半圈"这种声音；去下一个包就要再核一次
许可（memory/art-asset-folders），而这一声只有三层，numpy 直接写更省
（同 gen_firework_sfx.py / gen_ending_sfx.py）。

## 三层

    1  whoosh   耳边掠过的风：带通噪声，中心频率 700 -> 260 Hz 扫下来，
                包络跟转身那条**两头慢中间快**的曲线对齐（code/turn_anim.gd 的 _ease），
                所以听起来是"跟着头一起甩过去"，不是一段平铺的沙沙
    2  chair    转椅底盘：一声很短的低频"咚" + 一点轴承的干磨，压在开头 60 毫秒
    3  cloth    衣服蹭椅背：两小撮高频噪声，撒在中段

## 长度和响度

0.42 秒 —— 比动画（0.36）长一点点，尾巴自己淡掉，不会在转完那一帧硬断。
**文件峰值 -13 dBFS**（art/script/quiet_sfx.py 那条线），代码里再给 -4 dB。
"""

import math
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
PROJ = os.path.abspath(os.path.join(HERE, "..", ".."))
OUT_DIR = os.path.join(PROJ, "audio", "sfx")
sys.path.insert(0, HERE)
from gen_ending_sfx import _write, _lowpass_fast, SR      # noqa: E402

DUR = 0.42
PEAK = 0.224            ## -13 dBFS
SEED = 20260912


def _ease(k):
    """跟 code/turn_anim.gd 的 _ease 一模一样：两头慢中间快。"""
    return 4.0 * k ** 3 if k < 0.5 else 1.0 - (-2.0 * k + 2.0) ** 3 * 0.5


def build(np):
    n = int(SR * DUR)
    t = np.arange(n) / float(SR)
    rng = np.random.default_rng(SEED)
    noise = rng.standard_normal(n)

    # ---- 1 whoosh：转多快就多响。速度 = 那条曲线的导数，直接数值差分
    k = np.clip(t / 0.36, 0.0, 1.0)
    pos = np.array([_ease(float(x)) for x in k])
    spd = np.gradient(pos) * SR / 180.0          # 归一化到 0..1 上下
    spd = np.clip(spd / max(1e-9, float(spd.max())), 0.0, 1.0)
    # 带通：低通一次去掉嘶声，再减一次低通去掉闷响 = 中间那一段
    hi = _lowpass_fast(noise, 900.0, np)
    lo = _lowpass_fast(noise, 240.0, np)
    band = hi - lo
    band /= max(1e-9, float(np.abs(band).max()))
    # 扫频：开头亮、转过去闷下来（远离耳朵）
    tilt = 1.0 - 0.45 * k
    whoosh = band * spd * tilt

    # ---- 2 chair：一声闷"咚" + 轴承干磨，只在开头
    thud_f = 70.0 + 40.0 * np.exp(-t / 0.03)
    thud = np.sin(2.0 * math.pi * np.cumsum(thud_f) / float(SR)) * np.exp(-t / 0.035)
    grind = _lowpass_fast(noise, 2600.0, np) - _lowpass_fast(noise, 1100.0, np)
    grind /= max(1e-9, float(np.abs(grind).max()))
    # 底盘那一声压住：它在最前面，太响的话整条听着像「咚」不像「转」
    chair = thud * 0.30 + grind * np.exp(-t / 0.05) * 0.16

    # ---- 3 cloth：两小撮高频，撒在中段（衣服蹭椅背）
    cloth = np.zeros(n)
    for at in (0.09, 0.17):
        i0 = int((at + float(rng.uniform(-0.01, 0.02))) * SR)
        ln = int(0.05 * SR)
        if i0 + ln >= n:
            continue
        env = np.exp(-np.arange(ln) / (0.012 * SR))
        cloth[i0:i0 + ln] += rng.standard_normal(ln) * env * 0.5
    cloth = cloth - _lowpass_fast(cloth, 2200.0, np)

    mix = whoosh * 1.7 + chair + cloth * 0.5
    # 左右各错开一点：声音是从一侧扫到另一侧的
    d = int(0.004 * SR)
    right = np.zeros(n)
    right[d:] = mix[:n - d]
    left = mix
    fade = np.clip((DUR - t) / 0.08, 0.0, 1.0)
    left = left * fade
    right = right * fade
    m = max(float(np.abs(left).max()), float(np.abs(right).max()))
    g = PEAK / max(1e-9, m)
    return left * g, right * g


def main():
    import numpy as np
    os.makedirs(OUT_DIR, exist_ok=True)
    l, r = build(np)
    p = os.path.join(OUT_DIR, "turn_whoosh.wav")
    _write(p, l, r, np)
    import wave
    with wave.open(p) as w:
        print("[turn] %s  %.2f 秒  峰值 -13 dBFS" % (p, w.getnframes() / float(w.getframerate())))


if __name__ == "__main__":
    main()
