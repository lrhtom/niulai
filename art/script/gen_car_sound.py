# -*- coding: utf-8 -*-
"""
gen_car_sound.py —— 首页那辆车开过去的声音（**合成的，不是下的素材**）

    python art/script/gen_car_sound.py

    -> audio/sfx/car_pass_l2r.wav    从左边开到右边（near 那条道）
    -> audio/sfx/car_pass_r2l.wav    从右边开到左边（far 那条道）

用户令 2026-09-08：「车经过时有声音」。

## 为什么自己合成

`art/lib/audio/` 那五个包（Kenney x5 + bigsoundbank + 用户给的那几个）
里**一条汽车声都没有**，而这一声只要"由远及近再远去"这一件事 ——
宽带轮胎噪 + 一点发动机的基频 + 音量和声像跟着距离走，
拿 numpy 二十行就够，比再下一个包、再登记一次许可省事得多。
自己合成还省掉了许可问题（memory/art-asset-folders：下载素材必须登记）。

## 三件事让它像"一辆车开过去"而不是"一段噪音渐强渐弱"

1. **声像左右扫**（`pan`）。这是最要紧的一件 —— 画面上车从左走到右，
   声音不跟着走就完全不搭。**扫描是烤进立体声文件里的**，不是 Godot 那边
   实时算的：这一屏是 `Node2D` 没有 `Camera2D`，`AudioStreamPlayer2D` 找不到
   听者，位置声像根本不会生效（这个坑不试一次发现不了）。
   所以两个方向各出一个文件。

2. **多普勒**（`ratio`）。迎面来的时候频率高一点，过去之后低一点。
   9.5 m/s 只有 ±2.8%，听着不明显，但**去掉之后就是"一团噪音在动"**。

3. **远处更闷**。空气吸高频：距离越远，高频那一路的权重越低。
   只做音量衰减的话，远处那一声听着像"小声但同样刺耳"，不对。

## 音量给得很轻

这是主菜单的**背景**，不是音效。峰值压到 -16 dBFS 上下 ——
玩家在看菜单，车只是"外面有辆车过去了"，不能盖住点击音。
"""

import io
import math
import os
import struct
import sys
import wave

HERE = os.path.dirname(os.path.abspath(__file__))
PROJ = os.path.abspath(os.path.join(HERE, "..", ".."))
OUT_DIR = os.path.join(PROJ, "audio", "sfx")

SR = 32000
## 一趟多长。画面上车横穿要 3.5~4.0 秒（`build_gate` 那边 84 / 95 帧 @24），
## 声音**要比画面长一点**：车进画之前就该听见了，出画之后还有余音。
DUR = 5.6
## 车速，跟 `build_gate.CAR_SPEED` 一样
V = 9.5
## 最近点离听者多远。相机在 y=-36，车道在 y≈-19，所以是 17 米
DMIN = 17.0
C = 343.0
## 峰值（0..1）。背景音，压得很轻
PEAK = 0.16


def main():
    try:
        import numpy as np
    except ImportError:
        print("[car_sound] 需要 numpy")
        return 1

    n = int(SR * DUR)
    t = np.arange(n, dtype=np.float64) / SR
    # ---- 车在路上的位置：0 = 正对着听者那一刻
    x = V * (t - DUR * 0.5)
    d = np.sqrt(DMIN * DMIN + x * x)
    # 径向速度（离得越来越远时为正）
    vr = V * x / d

    # ---- 发动机：基频 + 几个谐波。**相位要积分出来**，
    # 直接 sin(2*pi*f*t) 在 f 变的时候会跳相位，听着是"咔"一下
    ratio = C / (C + vr)                      # 多普勒
    f0 = 88.0 * ratio                         # 四缸 2600 转左右的点火频率
    ph = np.cumsum(2.0 * np.pi * f0 / SR)
    eng = np.zeros(n)
    for k, amp in ((1, 1.00), (2, 0.55), (3, 0.32), (4, 0.18), (6, 0.09)):
        eng += amp * np.sin(ph * k)
    eng /= 2.2

    # ---- 轮胎/路噪：白噪声整形。用 FFT 一次成型，比串几个 IIR 干净
    rng = np.random.default_rng(20260908)
    noise = rng.standard_normal(n)
    spec = np.fft.rfft(noise)
    fr = np.fft.rfftfreq(n, 1.0 / SR)
    # 200 Hz 以下压掉（那是发动机的活），1 kHz 附近最响，往上缓慢衰减
    shape = (fr / 260.0) ** 2 / (1.0 + (fr / 260.0) ** 2)
    shape *= 1.0 / (1.0 + (fr / 1500.0) ** 1.7)
    tyre = np.fft.irfft(spec * shape, n)
    tyre /= (np.abs(tyre).max() + 1e-9)

    # ---- 远处更闷：把一份**只剩低频**的拷贝按距离混进来
    lo = np.fft.irfft(np.fft.rfft(tyre) / (1.0 + (fr / 420.0) ** 2), n)
    lo /= (np.abs(lo).max() + 1e-9)
    far = np.clip((d - DMIN) / 26.0, 0.0, 1.0)          # 0 = 最近，1 = 很远
    tyre = tyre * (1.0 - far * 0.75) + lo * (far * 0.75)

    # ---- 音量随距离掉。1.6 次方 ≈ 点声源 + 一点地面吸收
    amp = (DMIN / d) ** 1.6
    # 两头再压一个淡入淡出，免得文件头尾"啪"一下
    edge = np.clip(np.minimum(t, DUR - t) / 0.35, 0.0, 1.0)
    amp = amp * edge

    mono = (tyre * 0.72 + eng * 0.28) * amp

    # ---- 声像：等功率左右扫。x/22 米之外就完全偏到一侧
    pan = np.clip(x / 22.0, -1.0, 1.0)
    ang = (pan + 1.0) * (math.pi / 4.0)
    left = mono * np.cos(ang)
    right = mono * np.sin(ang)

    peak = max(np.abs(left).max(), np.abs(right).max()) + 1e-9
    left *= PEAK / peak
    right *= PEAK / peak

    os.makedirs(OUT_DIR, exist_ok=True)
    for name, (l, r) in (("car_pass_l2r", (left, right)),
                         ("car_pass_r2l", (right, left))):
        path = os.path.join(OUT_DIR, name + ".wav")
        data = np.empty(n * 2, dtype=np.int16)
        data[0::2] = np.clip(l * 32767.0, -32768, 32767).astype(np.int16)
        data[1::2] = np.clip(r * 32767.0, -32768, 32767).astype(np.int16)
        with wave.open(path, "wb") as w:
            w.setnchannels(2)
            w.setsampwidth(2)
            w.setframerate(SR)
            w.writeframes(data.tobytes())
        print("[car_sound] -> %s  %.1f 秒  %.0f KB"
              % (path, DUR, os.path.getsize(path) / 1024.0))
    print("[car_sound] 别忘了让 Godot 重新导入")
    return 0


if __name__ == "__main__":
    sys.exit(main())
