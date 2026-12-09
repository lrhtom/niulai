# -*- coding: utf-8 -*-
"""
bake_agent_void.py —— B2 agent 牛来黑屏那一段：把两段音频**烤成时间表**

    python art/script/bake_agent_void.py

    audio/ending/agent_voice.wav   -> VOICE_SEGS   人声里每个词在哪一段（秒）
    audio/ending/agent_break.mp3   -> FLASHES      碎裂声里哪几下要闪（秒, 强度 0..1）
                                      ENV          整条碎裂声的响度包络（20 毫秒一格，0..1）
    -> code/floor_b2/agent_void_data.gd

用户令 2026-09-10：

    「现在玩家如果买了牛来 agent 升级系统 并且点击 b2 楼中间的牛来 会跳转到一个完全黑的空间
      然后播放音频 音频内容是 human cannot replace ai, ai can replace human
      根据音频一点一点的打出来 然后 2 秒后根据后面 mp3 音频闪烁 然后黑屏」
    随后更正：「ai can replace human,human cannot replace ai 是对的」

## 字怎么跟着声音走

人声 6.55 秒，按 10 毫秒一格求响度，-36 dB 以上算"在说话"，间隔短于 70 毫秒的并起来、
短于 50 毫秒的碎片扔掉（逗号停顿里那一口气）、紧挨着下一个词的短碎片并进那个词
（can 前面那个 k）—— **正好切出 8 段，对上那句话的 8 个词**
（ai / can / replace / human, / human / cannot / replace / ai），逗号那儿有一段 0.44 秒的停顿。
每段起点往前让 40 毫秒：h / c / p 这几个清辅音太弱，门限切不进去。

Godot 那边**按半句**走：最长的那段停顿（逗号）把 8 段劈成前后两半（`CLAUSE_SPLIT`），
第一行的字按"前半句已经说过的有声时长 / 前半句总有声时长"冒出来，第二行同理 ——
**不按词对齐**，所以中文译文不用跟英文一个词一个词地对，也不管两种语言的逗号落在
全句的几成：停顿的时候字正好停在逗号上，说话的时候字往外冒。

## 闪哪几下

碎裂声 4.03 秒里有二十来下爆点。**不是每一下都闪**：挑响度的局部峰值（前后 60 毫秒里最响、
而且过了半程响度），两次闪之间**至少隔 0.34 秒**（冲突时留响的那下）——
一秒不超过三次，是光敏癫痫那条通行的线（WCAG 2.3.1）。其余那些小爆点交给
字的抖动去演（`ENV`），那是一小块字，不是整屏。
"""

import io
import os
import subprocess
import sys
import tempfile
import wave

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
PROJ = os.path.abspath(os.path.join(HERE, "..", ".."))
VOICE = os.path.join(PROJ, "audio", "ending", "agent_voice.wav")
BREAK = os.path.join(PROJ, "audio", "ending", "agent_break.mp3")
OUT = os.path.join(PROJ, "code", "floor_b2", "agent_void_data.gd")

WORDS = 8
GATE_DB = -36.0
MERGE = 0.07
MIN_SEG = 0.05
## 短于这个、又紧挨着下一段的碎片，算下一个词的**词头辅音**（can 前面那个 k），并过去
CONSONANT = 0.12
CONSONANT_GAP = 0.15
LEAD = 0.04
FLASH_GAP = 0.34
FLASH_MIN = 0.5
ENV_HOP = 0.02


def _load(path):
    w = wave.open(path)
    sr, n, ch = w.getframerate(), w.getnframes(), w.getnchannels()
    a = np.frombuffer(w.readframes(n), dtype=np.int16).astype(np.float32) / 32768.0
    if ch > 1:
        a = a.reshape(-1, ch).mean(axis=1)
    return a, sr


def _rms_db(a, sr, hop_s):
    hop = int(sr * hop_s)
    n = len(a) // hop
    r = np.sqrt((a[:n * hop].reshape(n, hop) ** 2).mean(axis=1))
    return 20.0 * np.log10(r + 1e-9)


def voice():
    a, sr = _load(VOICE)
    db = _rms_db(a, sr, 0.01)
    on = db > GATE_DB
    segs = []
    i = 0
    while i < len(on):
        if on[i]:
            j = i
            while j < len(on) and on[j]:
                j += 1
            segs.append([i * 0.01, j * 0.01])
            i = j
        else:
            i += 1
    merged = []
    for s in segs:
        if merged and s[0] - merged[-1][1] < MERGE:
            merged[-1][1] = s[1]
        else:
            merged.append(s)
    merged = [s for s in merged if s[1] - s[0] >= MIN_SEG]
    glued = []
    k = 0
    while k < len(merged):
        s = list(merged[k])
        if (s[1] - s[0] < CONSONANT and k + 1 < len(merged)
                and merged[k + 1][0] - s[1] < CONSONANT_GAP):
            s[1] = merged[k + 1][1]
            k += 1
        glued.append(s)
        k += 1
    merged = glued
    # 逗号停顿里那一口气（40 毫秒）被 MIN_SEG 扔了，can 前面那个 k 并进了 can；
    # 剩下的应该正好是 8 个词
    if len(merged) != WORDS:
        print("[agent_void] !! 人声切出 %d 段，不是 %d 个词 —— 检查 GATE_DB / MERGE"
              % (len(merged), WORDS))
    out = [[round(max(0.0, s[0] - LEAD), 3), round(s[1], 3)] for s in merged]
    # 逗号 = 最长的那段停顿；返回后半句第一段的下标
    gaps = [out[i + 1][0] - out[i][1] for i in range(len(out) - 1)]
    split = 1 + max(range(len(gaps)), key=lambda i: gaps[i]) if gaps else len(out)
    return out, len(a) / float(sr), split


def brk():
    tmp = os.path.join(tempfile.gettempdir(), "agent_break_mono.wav")
    subprocess.run(["ffmpeg", "-loglevel", "error", "-y", "-i", BREAK, "-ac", "1",
                    "-ar", "32000", tmp], check=True)
    a, sr = _load(tmp)
    db = _rms_db(a, sr, 0.01)
    lo, hi = -42.0, float(db.max())
    env = np.clip((db - lo) / (hi - lo), 0.0, 1.0)
    # 峰值：前后 60 毫秒里最大、过半程
    cand = []
    for i in range(len(env)):
        w0, w1 = max(0, i - 6), min(len(env), i + 7)
        if env[i] >= FLASH_MIN and env[i] == env[w0:w1].max():
            cand.append((i * 0.01, float(env[i])))
    # 最小间隔：按强度从大到小挑，跟已挑的撞了就不要
    keep = []
    for t, s in sorted(cand, key=lambda x: -x[1]):
        if all(abs(t - k[0]) >= FLASH_GAP for k in keep):
            keep.append((t, s))
    keep.sort()
    # 包络按 20 毫秒一格存
    k = int(ENV_HOP / 0.01)
    env2 = [float(env[i:i + k].max()) for i in range(0, len(env), k)]
    return [[round(t, 3), round(s, 3)] for t, s in keep], env2, len(a) / float(sr)


def _fmt(vals, per=12):
    lines, cur = [], []
    for v in vals:
        cur.append("%.3f" % v)
        if len(cur) == per:
            lines.append("\t" + ", ".join(cur) + ",")
            cur = []
    if cur:
        lines.append("\t" + ", ".join(cur) + ",")
    return "\n".join(lines)


def main():
    segs, vdur, split = voice()
    flashes, env, bdur = brk()
    voiced = sum(b - a for a, b in segs)
    body = '''extends Object

## B2 agent 牛来黑屏那一段的时间表 —— **烤出来的，别手改**
##
## 由 `python art/script/bake_agent_void.py` 从两段音频算出来。改了音频就重跑一次；
## 手改的话字和声音、闪和碎裂声就对不上了，而对不上的表现是"字自己在跑"，很难看出原因。

## 人声总长（秒）/ 人声里有声的那 %d 段（每段 [起, 止]，秒）
const VOICE_DUR := %.3f
const VOICE_SEGS := %s
## 有声部分加起来多长（秒）
const VOICED := %.3f
## 后半句从第几段开始（逗号 = 最长的那段停顿）。第一行的字跟前半句走、第二行跟后半句走
const CLAUSE_SPLIT := %d

## 碎裂声总长（秒）/ 要闪的那几下（[时刻, 强度 0..1]，两下之间至少 %.2f 秒）
const BREAK_DUR := %.3f
const FLASHES := %s
## 碎裂声的响度包络，%d 毫秒一格，0..1 —— 字跟着抖
const ENV_HOP := %.3f
const ENV: PackedFloat32Array = [
%s
]


## 碎裂声第 `t` 秒有多响（0..1）。
static func env_at(t: float) -> float:
	var i := int(t / ENV_HOP)
	if i < 0 or i >= ENV.size():
		return 0.0
	return ENV[i]


## 人声第 `t` 秒时，第 i0..i1-1 段里已经说过的有声时长（秒）。缺省 = 全部。
static func voiced_at(t: float, i0 := 0, i1 := -1) -> float:
	if i1 < 0:
		i1 = VOICE_SEGS.size()
	var s := 0.0
	for i in range(i0, i1):
		var seg: Array = VOICE_SEGS[i]
		s += clampf(t - float(seg[0]), 0.0, float(seg[1]) - float(seg[0]))
	return s


## 半句 `c`（0 = 逗号前，1 = 逗号后）说到几成了（0..1）。
static func clause_progress(t: float, c: int) -> float:
	var i0 := 0 if c == 0 else CLAUSE_SPLIT
	var i1 := CLAUSE_SPLIT if c == 0 else VOICE_SEGS.size()
	var tot := voiced_at(1e9, i0, i1)
	return 1.0 if tot <= 0.0 else voiced_at(t, i0, i1) / tot


## 人声最后一个字说完的时刻（秒）。
static func last_word_end() -> float:
	return float((VOICE_SEGS[VOICE_SEGS.size() - 1] as Array)[1])
''' % (len(segs), vdur, segs, voiced, split, FLASH_GAP, bdur, flashes,
       int(ENV_HOP * 1000), ENV_HOP, _fmt(env))
    io.open(OUT, "w", encoding="utf-8", newline="\n").write(body)
    print("[agent_void] 人声 %.2f 秒，%d 段（有声 %.2f 秒），后半句从第 %d 段起：%s"
          % (vdur, len(segs), voiced, split, segs))
    print("[agent_void] 碎裂声 %.2f 秒，闪 %d 下：%s" % (bdur, len(flashes), flashes))
    print("[agent_void] -> %s" % OUT)
    return 0


if __name__ == "__main__":
    sys.exit(main())
