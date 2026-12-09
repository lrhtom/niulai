"""
make_intercom.py —— 从 BigSoundBank 的 CC0 原件做出对讲机铃声 + 挂断音效

产出（44100 Hz 单声道 Ogg Vorbis，跟 audio/ 里已有的成品一致）：
    audio/sfx/intercom_ring.ogg     可循环，2.4 秒一轮（响 0.68s + 静 1.72s）
    audio/sfx/intercom_answer.ogg   一次性，约 0.22 秒，低高两声**上行** = 接通
    audio/sfx/intercom_hangup.ogg   一次性，约 0.22 秒，高低两声**下行** = 结束

原件在 `art/lib/audio/bigsoundbank/`（工程区，被 art/.gdignore 挡着不进 Godot），
按 memory/art-asset-folders.md 的分层，只有这个脚本的产物才进游戏。
来源和许可登记在 audio/SOURCES.md。

## 为什么要处理，不直接拷原件

**铃声**：原件 `intercom_ringtone_3` 是 0.83 秒里带头尾静音的一声，
直接循环会「嘟…嘟…嘟」连成一片、像警报不像来电。真的门口对讲机是
「响一下 — 停一会儿 — 再响」，所以要先把有声段切出来、再自己接一段静音，
把循环周期做到 2.4 秒。**静音必须包在同一个文件里**：Godot 的
AudioStreamPlayer 没有"每隔 N 秒重放一次"的参数，靠脚本起 Timer 的话，
暂停/切场景时节奏就散了；把间隔烤进音频，`loop = true` 一开就是稳的。

**接听 / 挂断**：CC0 源里没有现成的"对讲机接听/挂断"。手上有两类候选：
  · `booth_hung_up_*` —— 公用电话听筒摔回挂钩的**机械咔哒**
  · `wt_keypad_tones` —— 同一台 Midland G7 对讲机自己的**电子按键音**
选了后者。理由：铃声是电子蜂鸣（1615/1254 Hz 双音），配一个机械咔哒
是两种设备的声音拼在一起，听着就散；用对讲机自己的按键音才是同一台机器。
原件 13 段有声区里，前 12 段是同一个按键音（主频 650 Hz），第 13 段不一样
（主频 1950 Hz）。把这两声排成 **低->高 = 接通、高->低 = 结束** ——
这是电话/无线电通用的语汇，不用解释也听得懂；而且接听和挂断同源反向，
一头一尾天然成对，换成别的录音就成了两台机器。

## 挑素材靠量不靠听

我听不到声音，所以全部判断都落在数上（量法见下面的 `_segments`）：
    intercom_ringtone_3   0.83s  有声 20~680ms  主频 1615/1254 Hz  有声占比 80%
    intercom_ringtone_2   0.65s  有声  0~460ms  同上双音          有声占比 74%
    intercom_ringtone_1   0.44s  有声 20~440ms  同上双音          有声占比 53%
挑 3 号是因为它有声段最长（660ms），切出来的一声最完整；1 号只有 420ms，
循环起来像被掐断。

跑：python art/script/make_intercom.py
再跑一次会覆盖，安全。
"""

import os
import subprocess
import sys

import numpy as np

PROJ = r"D:/godot/project/exp"
SRC = os.path.join(PROJ, "art", "lib", "audio", "bigsoundbank")
DST = os.path.join(PROJ, "audio", "sfx")

SR = 44100                      # 跟 audio/ 里已有的成品一致
PEAK = 0.89                     # 归一化目标，约 -1 dBFS；留一点余量防 Vorbis 编码溢出

RING_PERIOD = 2.40              # 铃声循环周期（秒）
RING_FADE_IN = 0.004            # 4ms 淡入，去掉切出来的爆音
RING_FADE_OUT = 0.030
GAP = 0.030                     # 挂断两声之间的间隔


def _ff(args):
    r = subprocess.run(args, capture_output=True)
    if r.returncode != 0:
        sys.exit("ffmpeg 失败：%s" % r.stderr.decode("utf-8", "replace")[-500:])
    return r.stdout


def load(name):
    """解码成 [-1,1] 的单声道 float32。"""
    p = os.path.join(SRC, name + ".ogg")
    if not os.path.isfile(p):
        sys.exit("缺原件 %s —— 先跑 fetch_bigsoundbank.py" % p)
    raw = _ff(["ffmpeg", "-v", "error", "-i", p, "-f", "f32le",
               "-ac", "1", "-ar", str(SR), "-"])
    return np.frombuffer(raw, dtype="<f4").astype(np.float64)


def _segments(x, thr=0.05, win=0.010, min_len=0.02):
    """按短时能量切出有声区间，返回 [(起samp, 止samp), ...]。

    **阈值是相对整段峰值的**，不是绝对值 —— 这批原件录音电平差一倍以上，
    写死绝对阈值会把安静的那几条整条判成静音。
    """
    w = max(1, int(SR * win))
    n = x.size // w * w
    e = np.sqrt((x[:n].reshape(-1, w) ** 2).mean(1) + 1e-12)
    e = e / max(e.max(), 1e-9)
    on = e > thr
    out, s = [], None
    for i, v in enumerate(on):
        if v and s is None:
            s = i
        elif not v and s is not None:
            if (i - s) * w >= SR * min_len:
                out.append((s * w, i * w))
            s = None
    if s is not None:
        out.append((s * w, n))
    return out


def trim(x, pad_head=0.006, pad_tail=0.040):
    """切掉首尾静音，前后各留一点余量（起音别被削、尾音别被砍）。"""
    segs = _segments(x)
    if not segs:
        return x
    a = max(0, segs[0][0] - int(SR * pad_head))
    b = min(x.size, segs[-1][1] + int(SR * pad_tail))
    return x[a:b].copy()


def fade(x, fin=RING_FADE_IN, fout=RING_FADE_OUT):
    x = x.copy()
    ni, no = int(SR * fin), int(SR * fout)
    if ni > 0:
        x[:ni] *= np.linspace(0.0, 1.0, ni)
    if no > 0:
        x[-no:] *= np.linspace(1.0, 0.0, no)
    return x


def norm(x, peak=PEAK):
    m = float(np.abs(x).max())
    return x * (peak / m) if m > 1e-9 else x


def save(x, rel, note):
    out = os.path.join(DST, rel)
    os.makedirs(os.path.dirname(out), exist_ok=True)
    r = subprocess.run(
        ["ffmpeg", "-v", "error", "-y", "-f", "f32le", "-ac", "1", "-ar", str(SR),
         "-i", "pipe:0", "-c:a", "libvorbis", "-q:a", "5", out],
        input=x.astype("<f4").tobytes(), capture_output=True)
    if r.returncode != 0:
        sys.exit("写 %s 失败：%s" % (out, r.stderr.decode("utf-8", "replace")[-400:]))
    print("  %-24s %5.0f ms  %s" % (rel, x.size / SR * 1000.0, note))


# ---------------------------------------------------------------- 铃声
def build_ring():
    one = norm(fade(trim(load("intercom_ringtone_3"))))
    gap = int(SR * RING_PERIOD) - one.size
    if gap < 0:
        # 有声段比预定周期还长，那就不塞静音，直接循环这一声
        return one
    return np.concatenate([one, np.zeros(gap)])


# ---------------------------------------------------------------- 挂断
def _dominant(seg):
    """这一段的主频。"""
    X = np.abs(np.fft.rfft(seg * np.hanning(seg.size)))
    f = np.fft.rfftfreq(seg.size, 1.0 / SR)
    band = (f > 150) & (f < 5000)
    return float(f[band][int(np.argmax(X[band]))])


def _two_tone(rising):
    """从 wt_keypad_tones 里切两声接起来。rising=True 是低->高，False 是高->低。

    **按主频挑段，不按位置挑**：位置会被余响、静音门限的抖动带偏，频率不会
    （第一版按位置取末段，取到的是尾部一个 20ms 余响，整段只有 120ms）。
    """
    x = load("wt_keypad_tones")
    # min_len 卡到 50ms：原件末尾有个 20ms 的余响小尾巴，
    # **不滤掉的话它会被当成最后一段**，切出来的"高音"只有 20ms，
    # 整个挂断音会短到 120ms、听着像卡了一下（踩过）。
    segs = _segments(x, thr=0.08, min_len=0.05)
    if len(segs) < 2:
        sys.exit("wt_keypad_tones 只切出 %d 段，跟预期的 13 段对不上" % len(segs))
    dom = [_dominant(x[a:b]) for a, b in segs]
    base = float(np.median(dom))          # 12 段普通按键音的主频（约 650 Hz）
    k = int(np.argmax([abs(d - base) for d in dom]))   # "不一样"的那声，约 1950 Hz
    if abs(dom[k] - base) < base * 0.3:
        sys.exit("13 段里找不到明显不同的那一声（主频都在 %.0f Hz 附近）" % base)
    j = int(np.argmin([abs(d - base) for d in dom]))   # 普通按键音
    hi = fade(x[segs[k][0]:segs[k][1]], 0.003, 0.020)
    lo = fade(x[segs[j][0]:segs[j][1]], 0.003, 0.030)
    a, b = (lo, hi) if rising else (hi, lo)
    fa, fb = (dom[j], dom[k]) if rising else (dom[k], dom[j])
    print("     %.0f Hz / %.0f ms  ->  %.0f Hz / %.0f ms" % (
        fa, a.size / SR * 1000, fb, b.size / SR * 1000))
    return norm(np.concatenate([a, np.zeros(int(SR * GAP)), b]))


if __name__ == "__main__":
    print("对讲机音效：")
    save(build_ring(), "intercom_ring.ogg",
         "可循环，%.1fs 一轮（intercom_ringtone_3 + 静音）" % RING_PERIOD)
    save(_two_tone(True), "intercom_answer.ogg",
         "上行两声 = 接通（wt_keypad_tones 低音 -> 高音）")
    save(_two_tone(False), "intercom_hangup.ogg",
         "下行两声 = 结束（wt_keypad_tones 高音 -> 低音）")
