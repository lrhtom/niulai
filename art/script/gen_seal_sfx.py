# -*- coding: utf-8 -*-
"""
gen_seal_sfx.py —— 代码封印（数码屏蔽）被**砸开**那一下：从 `audio/ending/agent_break.mp3` 里截一段

用户令 2026-09-12：「agent_break截出一段用来当玩家突破代码封印的音效」

    python art/script/gen_seal_sfx.py
    -> audio/sfx/seal_crack.mp3     0.22 秒，玩家每按一下空格响一声

## 为什么截 2.60 ~ 2.82 秒那一段

`agent_break.mp3` 一共 4.03 秒，是一串噼里啪啦的碎裂 / 乱码音（失败屏那一下整段放）。
每 50 ms 量一次峰值可以看出它中间有几处**真正的静音**（2.50~2.60、2.82~2.90 各有一段），
夹在中间的 2.60~2.82 正好是一记**独立的、前后都不粘连的爆响** —— 截出来不用切在别的响声中间，
听着就是"咔"一下裂开，而不是从一段连续噪声里剪了一刀。

前 3 ms 淡入、后 30 ms 淡出：mp3 解出来的头尾不为零，硬切会多一声"啪"（那是数字咔哒，不是内容）。

峰值压到 **-13 dBFS**（全作音效那条线，见 memory/scene-bgm-routing 和 art/script/quiet_sfx.py）。
原件在 `audio/ending/` 里，`quiet_sfx.py` 的 SKIP_DIRS 跳过那个目录，所以只压这一份截出来的。
"""
import os
import subprocess
import sys
import wave

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
PROJ = os.path.abspath(os.path.join(HERE, "..", ".."))
SRC = os.path.join(PROJ, "audio", "ending", "agent_break.mp3")
DST = os.path.join(PROJ, "audio", "sfx", "seal_crack.mp3")
TMP = os.path.join(HERE, "_seal_tmp.wav")

CUT = (2.60, 2.82)          # 截哪一段（秒）
FADE_IN = 0.003
FADE_OUT = 0.030
PEAK_DB = -13.0             # 全作音效统一的峰值


def ffmpeg(*args):
    subprocess.run(["ffmpeg", "-v", "error", "-y", *args], check=True)


def main():
    ffmpeg("-i", SRC, "-ac", "1", "-ar", "44100", TMP)
    w = wave.open(TMP)
    sr = w.getframerate()
    d = np.frombuffer(w.readframes(w.getnframes()), dtype="<i2").astype(np.float64) / 32768.0
    w.close()
    a, b = int(CUT[0] * sr), int(CUT[1] * sr)
    seg = d[a:b].copy()
    n_in, n_out = int(FADE_IN * sr), int(FADE_OUT * sr)
    seg[:n_in] *= np.linspace(0.0, 1.0, n_in)
    seg[-n_out:] *= np.linspace(1.0, 0.0, n_out)
    peak = float(np.abs(seg).max())
    if peak <= 0.0:
        raise SystemExit("[seal] 截出来是空的，CUT 选错了")
    seg *= (10.0 ** (PEAK_DB / 20.0)) / peak
    out = (np.clip(seg, -1.0, 1.0) * 32767.0).astype("<i2")
    wv = wave.open(TMP, "wb")
    wv.setnchannels(1)
    wv.setsampwidth(2)
    wv.setframerate(sr)
    wv.writeframes(out.tobytes())
    wv.close()
    ffmpeg("-i", TMP, "-codec:a", "libmp3lame", "-q:a", "4", DST)
    os.remove(TMP)
    print("[seal] %s  %.3f 秒  峰值 %.1f dBFS" % (DST, len(seg) / sr, PEAK_DB))
    return 0


if __name__ == "__main__":
    sys.exit(main())
