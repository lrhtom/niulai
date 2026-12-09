# -*- coding: utf-8 -*-
"""
_anim_post.py —— 动态图层后期的共用件（用户令 2026-09-12「全加」）

给 `post_cell_anim.py`（牢房走廊过人）和 `post_b2_turn.py`（B2 那只牛来转一下）
用的同一套东西。以后再有「底图上多出点什么、逐帧盖上去」的活也走这儿。

## 两种图层，别混

**贡献图**（`contrib`）：底板减掉"关掉某盏灯"的版本 = 那一盏贡献了多少光。
只能是非负的，用的时候按 `(k-1) x 贡献图` 加或减。适合"这盏灯的光**打在整间屋子上**"。

**逐帧补丁**（`cut_sequence`）：RGB 直接用那一帧的像素、alpha = 跟底板差多少，
正常混合盖上去。适合"多出一个东西"——它既可能挡光（变暗）也可能被光照（变亮），
一张只能减的贡献图表达不了后者。

## 逐帧那三道自检（不过就不该写清单）

1. 各帧尺寸跟底板一致
2. **首帧和末帧几乎是空的**：循环播放的时候，末帧要能无缝接回首帧。
   剩着东西的话玩家会看见它"啪"地跳回起点
3. 至少有一帧是真的有东西的（不然就是渲的时候忘了把东西放进去，
   或者幅度小到画面上根本看不出来）

2 和 3 都**按像素个数算，不按整幅平均** —— 见 `END_PX` 那段说明。
"""
import os

import numpy as np
from PIL import Image

## 逐帧的 alpha 软边：差多少开始算"变了"，差多少算"全换"
LO, HI = 6.0, 26.0
## 首尾允许剩多少、最满的那帧至少要有多少（**按像素个数算，不按整幅平均**）
##
## 一开始这两道都是拿"整幅平均 alpha"判的，**对小范围的动作会判错**：
## B2 那只牛来只占画面 164x419，转 4 度峰值实实在在动了 4954 个像素、最大差 90，
## 可摊到 2560x1600 上平均才 0.0005 —— 跟"一帧都没变"分不开。
## 牢房那个走廊过人占了 1063x1259，同一套阈值又松得离谱。
## 数像素跟东西多大无关，两边都能用。
END_PX = 200            ## 首尾还剩这么多"实打实变了"的像素就算没走干净
MIN_PX = 300            ## 至少要有一帧变了这么多像素，否则就是根本没动
SOLID = 0.5             ## alpha 超过多少才算"实打实变了"
## 裁剪时四周留多少像素
PAD = 16


def load(p):
    return np.asarray(Image.open(p).convert("RGB")).astype(np.int16)


def bbox(mask, th=0.008, pad=PAD):
    """一张 0..1 的图里"有东西"的那一块"""
    ys, xs = np.where(mask > th)
    if len(xs) == 0:
        return None
    h, w = mask.shape
    x0 = max(0, int(xs.min()) - pad)
    y0 = max(0, int(ys.min()) - pad)
    x1 = min(w, int(xs.max()) + 1 + pad)
    y1 = min(h, int(ys.max()) + 1 + pad)
    return [x0, y0, x1 - x0, y1 - y0]


def contrib(base, off, name=""):
    """底板 - 关掉版 = 这一盏的贡献。**负的夹成 0** —— 关掉一盏灯不可能让别处变亮，
    负值只能是噪点或者反弹光的舍入。返回 (uint8 图, 平均差)"""
    d = np.clip(base - off, 0, 255)
    m = float(d.mean())
    if name:
        print("  %-6s 贡献：平均 %.1f  最大 %d  >20 的像素 %.1f%%"
              % (name, m, int(d.max()), float((d.mean(axis=2) > 20).mean() * 100.0)))
    return d.astype(np.uint8), m


def cut_sequence(base, files, out_dir, name_fmt, lo=LO, hi=HI,
                 pad=PAD, label="逐帧", loop=True):
    """把一串"底图上多了点什么"的帧切成 RGBA 补丁。

    `loop=True`（默认）是**循环播**的那种：走廊过个人、牛来转个身 ——
    末帧必须能无缝接回首帧，所以首尾都要求几乎是空的。

    `loop=False` 是**一次性**的：牢门打开。它结束在一个**新状态**上
    （门开着），末帧当然不是空的 —— 那时候只查首帧，另外要求末帧
    **确实变了**（不然就是根本没动）。

    返回 `dict(files=, frames=, rect=)`；任何一道自检不过返回 None。

    **所有帧共用一个裁剪框**（各帧 alpha 的并集）。每帧各裁各的话，
    Godot 那边每帧都要换一次位置和大小，接缝处会抖。
    """
    n = len(files)
    if n == 0:
        return None
    bf = base.astype(np.float32)
    alphas = []
    for p in files:
        a = np.asarray(Image.open(p).convert("RGB")).astype(np.float32)
        if a.shape != bf.shape:
            print("!! %s 尺寸 %s 跟底板 %s 对不上" % (p, a.shape, bf.shape))
            return None
        d = np.abs(a - bf).max(axis=2)
        alphas.append(np.clip((d - lo) / (hi - lo), 0.0, 1.0))

    uni = np.maximum.reduce(alphas)
    r = bbox(uni, th=0.008, pad=pad)
    if r is None:
        print("!! %s 每一帧都跟底板一模一样 —— 东西是不是没放进场景？" % label)
        return None
    solid = [int((a > SOLID).sum()) for a in alphas]
    e0, e1 = solid[0], solid[-1]
    mid = max(solid)
    print("  %s %d 帧  首帧剩 %d 个像素  末帧剩 %d（%s）  最满的一帧 %d（要 > %d）"
          % (label, n, e0, e1,
             ("要 < %d" % END_PX) if loop else ("一次性的，要 > %d" % MIN_PX),
             mid, MIN_PX))
    bad_ends = max(e0, e1) > END_PX if loop else e0 > END_PX
    if bad_ends:
        if loop:
            print("!! %s 首尾还剩着东西，循环播会看见它瞬移回起点" % label)
        else:
            print("!! %s 首帧就跟底板不一样了 —— 第一帧该是「还没开始」的样子" % label)
        return None
    if not loop and e1 < MIN_PX:
        print("!! %s 末帧才变了 %d 个像素 —— 一次性的动作最后该停在新状态上"
              % (label, e1))
        return None
    if mid < MIN_PX:
        print("!! %s 最满的一帧才变了 %d 个像素 —— 幅度太小，画面上看不出来"
              % (label, mid))
        return None

    os.makedirs(out_dir, exist_ok=True)
    x, y, w, h = r
    for i, p in enumerate(files):
        rgb = np.asarray(Image.open(p).convert("RGB")).astype(np.uint8)[y:y + h, x:x + w]
        a = (alphas[i][y:y + h, x:x + w] * 255.0).astype(np.uint8)
        Image.fromarray(np.dstack([rgb, a]), "RGBA").save(
            os.path.join(out_dir, name_fmt % i), optimize=True)
    print("  -> %s  %dx%d @ %d,%d" % (name_fmt % 0, w, h, x, y))
    return {"files": name_fmt, "frames": n, "rect": r, "loop": loop}
