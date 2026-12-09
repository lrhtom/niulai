# -*- coding: utf-8 -*-
"""
gen_cell_door_sfx.py —— 牢门打开那一声（用户令 2026-09-12「出狱的时候有监狱门打开动画 + 声音」）

    python art/script/gen_cell_door_sfx.py --force
    -> audio/sfx/cell_door_open.mp3      约 1.6 秒，跟那 18 帧的时长对上

## ★ 现在游戏里用的**不是这个脚本出的东西**

同一天用户给了一条现成素材（`jail_open.mp3`，5.12 秒）并说「牢房开门使用这个音效」，
已经原件直接拷成 `audio/sfx/cell_door_open.mp3` 了。这个脚本**留着当备份**，
写的是同一个路径 —— 所以**不带 `--force` 它就拒绝跑**，免得哪天谁批量重跑音频脚本
把用户挑的素材静默覆盖掉。

想用回这一条：`python art/script/gen_cell_door_sfx.py --force`。
注意它出的是 1.62 秒、单声道、峰值已经压到 -13 —— 换回去要把 `prison.gd` 的
`S_DOOR_DB` 从 -3.8 改回 0.0，不然会小 3.8 dB。

## 为什么不是直接挑一条现成的

`audio/sfx/` 里跟门有关的只有三条，一条都不对：

    lock_click.mp3          0.82 秒，**一声锁栓**。是开门的第一下，但只有第一下
    door_close.mp3          0.55 秒，一扇门**关上**（0.05 秒就到峰值 -14 dBFS 然后衰）
    elevator_door_open.mp3  2.25 秒，电梯门**滑**开 —— 那是滑轨，不是铰链

牢门是**铰链门**：先一声锁栓，然后铁门带着自重转开（一段金属的呻吟），
最后撞上限位「咣」一下。三段缺一段就不像。

## 所以是拼 + 合成

    0.00 s   锁栓        `lock_click.mp3` 原样（它自己就是这一下）
    0.22 s   转开        **合成**：一串不成谐波的金属分音 + 带通噪声（铁锈摩擦），
                        音高随门速微微上滑再回落，整体一个缓起缓收的包络
    1.28 s   撞限位      `door_close.mp3` 的**前 0.28 秒**（那一声撞击的瞬态）

为什么撞击用 door_close 的头：那一条本来就是「门撞上门框」的采样，0.05 秒
到峰值。整条拿来会多出后面那一截衰减尾巴，跟转开那一段叠在一起变成一团糊，
所以只取瞬态。

## 金属呻吟为什么要合成、不找素材

它得**跟画面对上**：门转 1.6 秒（`build_ending.DOOR_SEC`），呻吟就该是 1.06 秒
（0.22 起、1.28 止）。现成素材长度不对，裁短就把它自己的起止瞬态切没了。
合成的话长度是个参数。

分音挑的是**不成整数比**的一组（见 `GROAN_HZ`）—— 成谐波就成了乐音，
听着像风琴不像铁。

峰值压到 -13 dBFS（全作统一，见 `art/script/quiet_sfx.py`）。
"""
import os
import subprocess
import sys
import wave

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
PROJ = os.path.abspath(os.path.join(HERE, "..", ".."))
SFX = os.path.join(PROJ, "audio", "sfx")
DST = os.path.join(SFX, "cell_door_open.mp3")
TMP = os.path.join(HERE, "_celldoor_tmp.wav")

FF = r"D:/py/Scripts/ffmpeg.exe"
if not os.path.isfile(FF):
    FF = "ffmpeg"

SR = 44100
TOTAL = 1.62                ## 整条多长（秒）。跟 build_ending.DOOR_SEC 对齐
LATCH_AT = 0.00             ## 锁栓
GROAN_AT = 0.22             ## 转开开始
GROAN_END = 1.28            ## 转开结束 = 撞限位
CLANG_KEEP = 0.28           ## 从 door_close 取多长的瞬态
## 撞限位那一下要比转开那段响多少倍（线性）。
##
## **必须按呻吟的峰值现算，不能写死增益**：两段一起归一化到 -13 dBFS 之后，
## 谁原始峰值高谁就占住那个峰，另一段被按下去。第一版没配平，
## 量出来撞击比呻吟低 13 dB —— 「咣」那一下成了最小声的，整条听着有头没尾。
CLANG_OVER = 1.45
## 锁栓那一下也配平一次：它是**开场**，得听得清，但别压过撞限位
LATCH_OVER = 1.10
PEAK_DB = -13.0

## 金属呻吟的分音（Hz）。**故意不成整数比** —— 成谐波就成了乐音
GROAN_HZ = [148.0, 231.0, 367.0, 523.0, 719.0, 1043.0]
GROAN_AMP = [1.00, 0.62, 0.44, 0.30, 0.19, 0.11]


def decode(path):
    """解成单声道 float32 @ SR"""
    r = subprocess.run([FF, "-v", "error", "-i", path, "-f", "f32le",
                        "-ac", "1", "-ar", str(SR), "-"],
                       capture_output=True, check=True)
    return np.frombuffer(r.stdout, dtype="<f4").astype(np.float64)


def add(buf, at, seg, gain=1.0):
    i = int(at * SR)
    n = min(len(seg), len(buf) - i)
    if n > 0:
        buf[i:i + n] += seg[:n] * gain


def groan(dur):
    """铁门转开那一段金属呻吟。

    三层：
      · 不成谐波的分音，音高**随门速走**（中间快两头慢，跟 build_cell_door
        那条 smoothstep 的导数一个形状）—— 转得快的时候摩擦音调略高
      · 带通噪声，铁锈刮擦
      · 很轻的低频「吱」，一秒抖几下，像铰链一格一格地让
    """
    n = int(dur * SR)
    t = np.arange(n) / SR
    k = t / dur
    # 门速 ∝ smoothstep 的导数 = 6k(1-k)，归一到 0..1
    speed = 6.0 * k * (1.0 - k)
    speed /= speed.max()
    # 整体包络：缓起缓收，中段最响
    env = np.clip(speed, 0.0, 1.0) ** 0.65
    # 分音：音高跟着速度上滑一点（最多 +9%）
    bend = 1.0 + 0.09 * speed
    out = np.zeros(n)
    ph = np.cumsum(bend) / SR
    for hz, amp in zip(GROAN_HZ, GROAN_AMP):
        out += amp * np.sin(2 * np.pi * hz * ph)
    out *= 0.30
    # 铁锈刮擦：带通噪声（FFT 裁频段），中心 2.2 kHz
    rng = np.random.default_rng(20260912)
    spec = np.fft.rfft(rng.standard_normal(n))
    freqs = np.fft.rfftfreq(n, 1.0 / SR)
    band = np.exp(-((np.log(np.clip(freqs, 1e-3, None) / 2200.0)) ** 2) / (2 * 0.6 ** 2))
    out += 0.22 * np.fft.irfft(spec * band, n)
    # 铰链一格一格地让：6.5 Hz 的轻微抖动叠在包络上
    jitter = 1.0 + 0.16 * np.sin(2 * np.pi * 6.5 * t + 0.4)
    return out * env * jitter


def main():
    # **不带 --force 不许跑**：这个路径上现在放的是用户给的素材，见文件头
    if "--force" not in sys.argv:
        print("[celldoor] 拒绝跑：%s 现在是**用户给的素材**"
              "（jail_open.mp3，用户令「牢房开门使用这个音效」）。" % DST)
        print("[celldoor] 真要用回我拼的那一条：加 --force，"
              "并把 prison.gd 的 S_DOOR_DB 从 -3.8 改回 0.0")
        return 1
    for p in (os.path.join(SFX, "lock_click.mp3"), os.path.join(SFX, "door_close.mp3")):
        if not os.path.isfile(p):
            print("!! 缺 %s" % p)
            return 1
    n = int(TOTAL * SR)
    buf = np.zeros(n)

    # 先把呻吟放进去，它的峰值是后面两下配平的基准
    gr = groan(GROAN_END - GROAN_AT)
    gp = float(np.abs(gr).max()) + 1e-12
    add(buf, GROAN_AT, gr, 1.0)

    latch = decode(os.path.join(SFX, "lock_click.mp3"))
    add(buf, LATCH_AT, latch, LATCH_OVER * gp / (float(np.abs(latch).max()) + 1e-12))

    clang = decode(os.path.join(SFX, "door_close.mp3"))[:int(CLANG_KEEP * SR)]
    # 尾巴 30 ms 淡出，免得截断出一声"啪"
    m = int(0.03 * SR)
    clang[-m:] *= np.linspace(1.0, 0.0, m)
    add(buf, GROAN_END, clang, CLANG_OVER * gp / (float(np.abs(clang).max()) + 1e-12))

    # 整条尾巴淡出
    m2 = int(0.06 * SR)
    buf[-m2:] *= np.linspace(1.0, 0.0, m2)

    buf *= (10.0 ** (PEAK_DB / 20.0)) / (np.abs(buf).max() + 1e-12)
    pcm = (np.clip(buf, -1.0, 1.0) * 32767.0).astype("<i2")
    w = wave.open(TMP, "wb")
    w.setnchannels(1)
    w.setsampwidth(2)
    w.setframerate(SR)
    w.writeframes(pcm.tobytes())
    w.close()
    subprocess.run([FF, "-v", "error", "-y", "-i", TMP, "-codec:a", "libmp3lame",
                    "-q:a", "3", DST], check=True)
    os.remove(TMP)
    rms = 20 * np.log10(np.sqrt(np.mean(buf ** 2)) + 1e-12)
    print("[celldoor] %s  %.2f 秒  峰值 %.1f dBFS  均方 %.1f dB"
          % (DST, TOTAL, PEAK_DB, rms))
    print("[celldoor] 锁栓 %.2fs  转开 %.2f..%.2fs  撞限位 %.2fs"
          % (LATCH_AT, GROAN_AT, GROAN_END, GROAN_END))
    return 0


if __name__ == "__main__":
    sys.exit(main())
