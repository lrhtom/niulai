# -*- coding: utf-8 -*-
"""
post_b2.py —— 把 B2 渲出来的图搬进项目，并把录音烤成**波形数据**

    python art/script/post_b2.py

两件事：

1. `art/render/b2/room.png` -> `2d/b2/room.png`
   满屏底图，2560x1600，1:1 不缩放（同牢房 / 结算屏那几屏的做法）。

2. `audio/ending/ai_ceo_record.wav` -> `code/ending/rec_wave.gd`
   把 78.7 秒的录音压成 `PEAKS`（每格一个 0..1 的峰值）+ `RMS`。

## 波形为什么**烤成常数**而不是运行时算

播放屏上那条声轨要的是「**整条录音**长什么样」——播放头扫到哪儿，
前面已经放过的那一段是亮的。这要求一开始就知道整条的形状。

运行时能拿到的只有 `AudioEffectSpectrumAnalyzer`（当前这一瞬的频谱），
它画得出跳动的柱子，画不出整条轨。而且那条路要动总线布局、
要开 record 效果，代价比一个常数数组大得多。

**烤出来还有一个好处：它是真的。** 那条轨的每一个尖峰都对得上录音里
那一句话的位置，玩家把播放头拖到某个尖峰（如果以后做拖动）就一定有人在说话。
随手画的正弦波做不到这一点。

`N_PEAK` 取 480：播放屏上那条轨宽 1920 px，一格 4 px，
比一格 1 px 省 4 倍数据而肉眼看不出区别。
"""

import io
import os
import shutil
import wave

PROJ = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
SRC = os.path.join(PROJ, "art", "render", "b2", "room.png")
DST_DIR = os.path.join(PROJ, "2d", "b2")
WAV = os.path.join(PROJ, "audio", "ending", "ai_ceo_record.wav")
GD = os.path.join(PROJ, "code", "ending", "rec_wave.gd")

N_PEAK = 480


def move_room():
    os.makedirs(DST_DIR, exist_ok=True)
    dst = os.path.join(DST_DIR, "room.png")
    shutil.copyfile(SRC, dst)
    print("[post_b2] %s  %.1f MB" % (dst, os.path.getsize(dst) / 1048576.0))


def bake_wave():
    w = wave.open(WAV)
    sr, n, ch = w.getframerate(), w.getnframes(), w.getnchannels()
    raw = w.readframes(n)
    # 不引 numpy：这个脚本要能在只有标准库的机器上跑。
    # 16 位小端，逐帧取绝对值，按格求峰值和均方根。
    import array
    a = array.array("h")
    a.frombytes(raw)
    if ch > 1:
        a = a[::ch]
    total = len(a)
    step = total // N_PEAK
    peaks, rms = [], []
    for i in range(N_PEAK):
        s = i * step
        e = total if i == N_PEAK - 1 else s + step
        seg = a[s:e]
        if not seg:
            peaks.append(0.0)
            rms.append(0.0)
            continue
        pk = 0
        acc = 0
        for v in seg:
            av = v if v >= 0 else -v
            if av > pk:
                pk = av
            acc += v * v
        peaks.append(pk / 32768.0)
        rms.append((acc / len(seg)) ** 0.5 / 32768.0)

    def fmt(vals):
        out, line = [], "\t"
        for v in vals:
            s = "%.4f, " % v
            if len(line) + len(s) > 78:
                out.append(line.rstrip())
                line = "\t"
            line += s
        out.append(line.rstrip().rstrip(","))
        return "\n".join(out)

    body = '''extends Object

## ai_ceo_record.wav 的波形 —— **烤出来的，不是运行时算的**
##
## 由 `python art/script/post_b2.py` 生成，**别手改**：改了就跟音频对不上，
## 而对不上的表现是"播放头扫过一个尖峰但没人说话"，很难看出是哪儿错了。
##
## `PEAKS` 每格的峰值（0..1），`RMS` 每格的均方根。声轨画的是 PEAKS
## 的包络，亮度用 RMS —— 只用峰值的话整条轨会是一堵墙（说话的地方峰值
## 几乎都顶格），RMS 才分得出"在喊"和"在念"。
##
## 一共 %d 格，对应 %.2f 秒，一格 %.3f 秒。

const DUR := %.4f
const N := %d

## **写成「带类型标注的 const + 数组字面量」**，不是
## `const PEAKS := PackedFloat32Array([...])` —— 后者是一次构造函数调用，
## GDScript 不认它是常量表达式，整个文件会以
## 「Assigned value for constant isn't a constant expression」拒绝编译。
## 标了类型的字面量则是在解析期就转换好的。
const PEAKS: PackedFloat32Array = [
%s
]

const RMS: PackedFloat32Array = [
%s
]


## 第 i 格覆盖的时间区间的**起点**（秒）。
static func t_of(i: int) -> float:
\treturn DUR * float(i) / float(N)


## `t` 秒落在第几格。夹在 [0, N-1] —— 播放到最后一帧时 t 会等于 DUR。
static func idx_of(t: float) -> int:
\treturn clampi(int(t / DUR * float(N)), 0, N - 1)
''' % (N_PEAK, n / float(sr), n / float(sr) / N_PEAK,
       n / float(sr), N_PEAK, fmt(peaks), fmt(rms))
    io.open(GD, "w", encoding="utf-8", newline="\n").write(body)
    print("[post_b2] %s  %d 格  %.2f 秒" % (GD, N_PEAK, n / float(sr)))


if __name__ == "__main__":
    move_room()
    bake_wave()
