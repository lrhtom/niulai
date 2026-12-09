# -*- coding: utf-8 -*-
"""
gen_breath_sfx.py —— 4F 的**喘气**（合成的，不是下的素材）

    python art/script/gen_breath_sfx.py
    -> audio/sfx/breath.ogg     LOOP_SEC 秒，**无缝循环**

用户令 2026-09-12：「喘气音效引入」
                  「并且是氧气低的时候声音慢慢放大（实际上是一直在放只是音量是 0」

所以这条声音的用法是特殊的：**整层从进场到离场一直在放**，只有音量跟着氧气走 ——
氧气足的时候音量是真的 0（-80 dB），越缺氧越响。规则在 `code/floor4/f4_floor.gd`
的 `breath_at()`，不在这个脚本里。

## 为什么自己合成

`art/lib/audio/` 那五个包（Kenney 四个 + BigSoundBank）**一条呼吸都没有** ——
Kenney 全是界面 / 撞击 / 科幻，BigSoundBank 那 16 条抓的是对讲机和电话。
再去下一个包就要再核一次许可（memory/art-asset-folders），而且"人声"类素材
最容易踩到来路不明那一格（audio/SOURCES.md 里 `user` 那包的 ⚠️ 就是这么来的）。

而这一层的设定本来就帮了忙：整层被制氮机压到 15% 氧、**人是背着气瓶的**
（FLOOR4.md 第一节）。背着气瓶的呼吸不是人声，是**面罩里的气流** ——
一段带通噪声加一条包络就够了，合成得出来，还没有任何版权尾巴。

## 一个呼吸循环里有什么

    吸     0.60 秒   400~3000 Hz 的带通噪声，起得快落得慢 —— 面罩里吸气是偏亮的
    呼     0.80 秒   150~1600 Hz，更暖更长，尾巴拖出去 —— 呼气比吸气闷
    气阀   两下      吸和呼各起头 3 毫秒的高频小咔哒，很轻 —— 调节器的那一声
    面罩   全程      很低的一层带通噪声底子 —— 脸上扣着东西这件事本身的声音

## 节奏是**不规整**的

五个循环长度写成 2.20 / 1.95 / 2.10 / 1.85 / 1.90，**加起来正好 10 秒**。
五段不一样长是重点：全写 2.0 秒的话，循环周期听着就是 2 秒一拍的机器，
不是人在喘。加起来是整数只是为了 LOOP_SEC 好写。

## 无缝怎么做

同 `gen_codeflow_bgm.py`：所有东西按 `t % LOOP_SEC` **绕回缓冲区**
（`_wrap_add`），最后那个呼气的尾巴自然接到第 0 秒上。不是靠交叉淡化糊的 ——
淡化会在接缝处把面罩那层底噪压出一个坑，一循环就"咔"一下。

## 响度

文件峰值压到 **-13 dBFS**（art/script/quiet_sfx.py 那条线）。游戏里多响由
`f4_floor.BREATH_DB`（氧气见底那一刻的音量）再定一次，两道都在线下。
"""
import os
import subprocess
import sys
import wave

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
PROJ = os.path.abspath(os.path.join(HERE, "..", ".."))
DST = os.path.join(PROJ, "audio", "sfx", "breath.ogg")
TMP = os.path.join(HERE, "_breath_tmp.wav")

SR = 44100
## 五个循环的长度（秒）。**加起来 = LOOP_SEC**，改了要一起改
CYCLES = [2.20, 1.95, 2.10, 1.85, 1.90]
LOOP_SEC = float(sum(CYCLES))
PEAK_DB = -13.0
SEED = 20260912


def _lowpass(x, cut):
    """一阶 IIR 低通。够用 —— 这条声音要的是"暗一点/亮一点"，不是陡峭的滤波器。"""
    a = float(np.exp(-2.0 * np.pi * cut / SR))
    out = np.empty_like(x)
    acc = 0.0
    for i in range(x.size):
        acc = (1.0 - a) * x[i] + a * acc
        out[i] = acc
    return out


def _band(noise, lo, hi):
    """带通 = 低通(hi) - 低通(lo)。"""
    return _lowpass(noise, hi) - _lowpass(noise, lo)


def _wrap_add(buf, start, seg):
    """把 seg 加到 buf 的 start 处，**超出末尾的部分绕回开头** —— 无缝就靠这个。"""
    n = buf.size
    s = int(start) % n
    m = seg.size
    if m <= 0:
        return
    end = s + m
    if end <= n:
        buf[s:end] += seg
    else:
        k = n - s
        buf[s:] += seg[:k]
        buf[:m - k] += seg[k:]


def _env(n, rise, fall):
    """包络：前 rise 起、后 fall 落，中间平。rise / fall 是**占比**（0..1）。"""
    t = np.linspace(0.0, 1.0, n)
    up = np.clip(t / max(1e-6, rise), 0.0, 1.0)
    dn = np.clip((1.0 - t) / max(1e-6, fall), 0.0, 1.0)
    # 平方一下 = 两头更软，听着不像被门限切出来的
    return (up * dn) ** 1.6


def _puff(rng, dur, lo, hi, rise, fall, tilt):
    """一口气：带通噪声 + 包络。tilt > 0 = 过程中越来越亮（吸气），< 0 = 越来越闷（呼气）。"""
    n = int(dur * SR)
    noise = rng.standard_normal(n)
    # 两个亮度不同的带通，按 tilt 在这一口气里交叉过去 —— 一口气的音色是会动的
    a = _band(noise, lo, hi)
    b = _band(noise, lo * 0.7, hi * 0.45)
    k = np.linspace(0.0, 1.0, n)
    mix = k if tilt > 0 else (1.0 - k)
    sig = a * (1.0 - mix * abs(tilt)) + b * (mix * abs(tilt))
    return sig * _env(n, rise, fall)


def _valve(rng):
    """气阀那一下：3 毫秒的高频小咔哒。很轻 —— 它只是让"这是个装置"这件事成立。"""
    n = int(0.003 * SR)
    x = rng.standard_normal(n)
    x = x - _lowpass(x, 2000.0)
    return x * np.exp(-np.linspace(0.0, 6.0, n))


def main():
    rng = np.random.default_rng(SEED)
    n = int(LOOP_SEC * SR)
    out = np.zeros(n)

    # ---- 面罩底噪：全程一层很低的带通噪声（也顺手盖住接缝）
    hiss = _band(rng.standard_normal(n), 500.0, 5000.0)
    hiss *= 0.055 / (np.abs(hiss).max() + 1e-9)
    out += hiss

    at = 0.0
    for i, cyc in enumerate(CYCLES):
        # 每个循环的口气长短、亮度都摇一点 —— 五口气不能是同一口气复制五遍
        inh = 0.60 * rng.uniform(0.92, 1.08)
        exh = 0.80 * rng.uniform(0.92, 1.08)
        gap = 0.06
        hi_in = 3000.0 * rng.uniform(0.9, 1.12)
        hi_out = 1600.0 * rng.uniform(0.9, 1.12)

        # 吸：起得快（0.18）落得慢（0.45），越吸越亮
        s_in = _puff(rng, inh, 400.0, hi_in, 0.18, 0.45, +0.55)
        s_in *= 0.62 / (np.abs(s_in).max() + 1e-9)
        _wrap_add(out, at * SR, s_in)
        _wrap_add(out, at * SR, _valve(rng) * 0.20)

        # 呼：起得慢落得更慢，越呼越闷；比吸气略响一点（面罩里呼气本来就更冲）
        t_out = at + inh + gap
        s_out = _puff(rng, exh, 150.0, hi_out, 0.30, 0.62, -0.60)
        s_out *= 0.70 / (np.abs(s_out).max() + 1e-9)
        _wrap_add(out, t_out * SR, s_out)
        _wrap_add(out, t_out * SR, _valve(rng) * 0.12)

        at += cyc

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

    # 接缝自检：**比的是环点那一个样本的跳变**，不是首尾的能量。
    #
    # 第一版比的是"开头 50 毫秒 vs 末尾 50 毫秒的能量"，那条判据是错的：
    # 循环点落在停顿里、紧接着第 0 秒就起一口吸气 —— 首尾能量本来就该差一大截，
    # 那是**呼吸该有的样子**，不是接缝坏了。听得出来的"咔"是**波形断层**，
    # 所以判据是：环点 |x[0] - x[-1]| 不超过普通相邻样本跳变的 99 分位。
    d = np.abs(np.diff(out))
    wrap = abs(float(out[0] - out[-1]))
    p99 = float(np.percentile(d, 99))
    rms = 20 * np.log10(np.sqrt(np.mean(out ** 2)) + 1e-12)
    print("[breath] %s" % DST)
    print("[breath] %.2f 秒 / %d 口气   峰值 %.1f dBFS   均方 %.1f dB"
          % (LOOP_SEC, len(CYCLES), PEAK_DB, rms))
    print("[breath] 环点跳变 %.5f   相邻样本 99 分位 %.5f   -> %s"
          % (wrap, p99, "接得上" if wrap <= p99 else "有咔哒，查 _wrap_add"))
    return 0


if __name__ == "__main__":
    sys.exit(main())
