# -*- coding: utf-8 -*-
"""
post_cell_anim.py —— 牢房那一屏的动态图层（用户令 2026-09-12「全加」）

    python art/script/post_cell_anim.py

先要有这几样（`headless.py -- ending cell` + `-- ending anim` 渲的）：

    art/render/ending/cell.png            底板
    art/render/ending/cell_notube.png     同一张，走廊灯管关掉
    art/render/ending/cell_noexit.png     同一张，安全出口牌关掉
    art/render/ending/cell_nomoon.png     同一张，高窗月光关掉
    art/render/ending/cell_pass/f000..    走廊过人的逐帧
    art/render/ending/cell_door/f000..    牢门打开的逐帧（贿赂出狱那一下）
    art/render/ending/_cell_door.json     那一段的帧数 / 时长
    art/render/ending/_cell_anim.json     坐标清单（投影算的）

写进游戏目录 `2d/ending/anim/`：

    tube.png            灯管的贡献（整幅，**含地上那排条影**）
    exit.png / .rect    出口牌那点绿（裁到实际范围）
    （高窗月光那一层**没有**：相机背对着窗，实测关掉它画面最大只差 1 个色阶）
    pass_00..35.png     走廊过人的逐帧（RGBA，alpha = 跟底板的差）
    door_00..17.png     牢门打开的逐帧（**一次性**，末帧停在门开着）
    parts.json          上面这些的清单 + 坐标

跑完补一次导入：`Godot --headless --path <proj> --import`

## 「贡献图」怎么用：**加一层还是减一层，看那一刻亮还是暗**

底板 `cell.png` 里**已经包含**了灯管的光。所以想让灯管暗下去，不能"再加一点"，
得**减掉一部分**：屏幕上画的是 `(k-1) x tube`，k<1 走减色、k>1 走加色
（见 `code/ending/prison_anim.gd` 的 `_Layer`）。

这么绕一圈的好处是**底板一个字不用改**：万一图层加载不出来，这一屏
长得跟以前一模一样，不会变成一张缺了灯的怪图。

## 逐帧为什么是"整块换掉"不是"减掉影子"

走廊里过的那个人**既挡光也被光照**：他身后的条影变暗，他自己的身子比
背后的走廊亮。一张只能减的图表达不了"这儿变亮了"。

所以逐帧走的是 gate 那条车的老路（`post_gate_anim.cut`）：
**RGB 直接用那一帧的像素，alpha = 跟底板差多少**，正常混合盖上去。
变了的地方换成新像素，没变的地方 alpha=0 完全看不出来。

## 三道自检（不过就不写 parts.json）

1. 各版尺寸跟底板一致
2. 差分层**真的有东西**（最亮处 > 30 个色阶）—— 忘了关灯的话这儿会红。
   看最大值不看平均：出口牌只是巴掌大一块，整幅平均差才 0.1，那一块差了 130
3. 逐帧的第一帧和最后一帧**几乎是空的**（人走出画面了），否则循环播放会看到
   人"啪"地从右边跳回左边
"""
import json
import os
import sys

import numpy as np
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)

import _anim_post as AP              # noqa: E402

PROJ = os.path.dirname(os.path.dirname(HERE))
SRC = os.path.join(PROJ, "art", "render", "ending")
DST = os.path.join(PROJ, "2d", "ending", "anim")

## 裁贡献图时，亮度超过这个才算"有光"（0..255）
CROP_TH = 5.0
CROP_PAD = 24
## 差分层至少要有这么亮的一个点，否则判定"忘了关"。
##
## **看最大值不看平均**：出口牌只是走廊尽头巴掌大的一块绿，关掉它整幅图的
## 平均差只有 0.1 个色阶 —— 按平均判会误报"没关掉"，可它那一小块实测差了 130。
## 灯管那种照亮整间屋的才有几十的平均差。一个阈值卡不住两种东西，
## 所以判据是"**有没有哪儿明显变暗了**"。
MIN_DIFF_MAX = 30

load = AP.load
contrib = AP.contrib


def bbox(d, th=CROP_TH, pad=CROP_PAD):
    """一张贡献图里"有光"的那一块。裁掉四周的黑能省掉大半个文件。
    （`_anim_post.bbox` 收的是 0..1 的 alpha，这儿是 0..255 的 RGB，换算一下）"""
    return AP.bbox(d.mean(axis=2) / 255.0, th=th / 255.0, pad=pad)


def clamp_rect(r, w, h):
    """meta 里的矩形夹进画面。投影出来的框会越界（光柱那一片就伸到画面下面去了），
    越界的框在 Godot 那边会把粒子撒到看不见的地方。"""
    if not isinstance(r, dict):
        return None
    x = max(0, min(int(r["x"]), w - 1))
    y = max(0, min(int(r["y"]), h - 1))
    x1 = max(x + 1, min(int(r["right"]), w))
    y1 = max(y + 1, min(int(r["bot"]), h))
    return [x, y, x1 - x, y1 - y]


def main():
    base_p = os.path.join(SRC, "cell.png")
    meta_p = os.path.join(SRC, "_cell_anim.json")
    if not os.path.isfile(base_p):
        print("!! 缺底板 %s —— 先跑 headless.py -- ending cell" % base_p)
        return 1
    if not os.path.isfile(meta_p):
        print("!! 缺 %s —— 先跑 headless.py -- ending anim meta" % meta_p)
        return 1
    base = load(base_p)
    h, w = base.shape[:2]
    meta = json.load(open(meta_p, encoding="utf-8"))
    if list(meta["size"]) != [w, h]:
        print("!! 底板 %dx%d 跟 meta 的 %s 对不上" % (w, h, meta["size"]))
        return 1
    os.makedirs(DST, exist_ok=True)
    parts = {"size": [w, h]}

    # ---------------------------------------------------------- 三个贡献层
    print("[差分]")
    # 第四项 = 少了它就不写清单。**月光那一层是可有可无的**：
    # 这一屏是站在后墙边上朝栅栏门看的，高窗在**相机背后**，那盏月光打出去的光
    # 落在镜头看不见的地方 —— 实测关掉它整幅图最大只差 1 个色阶。
    # 不是渲错了，是这个机位本来就看不见月光。所以它缺席不算错，直接跳过。
    for name, key, crop, need in (("notube", "tube", False, True),
                                  ("noexit", "exit", True, True),
                                  ("nomoon", "moon", True, False)):
        p = os.path.join(SRC, "cell_%s.png" % name)
        if not os.path.isfile(p):
            print("!! 缺 %s" % p)
            return 1
        off = load(p)
        if off.shape != base.shape:
            print("!! %s 尺寸 %s 跟底板 %s 对不上" % (name, off.shape, base.shape))
            return 1
        d, m = contrib(base, off, key)
        if int(d.max()) < MIN_DIFF_MAX:
            if need:
                print("!! %s 差得太少（最亮处才 %d < %d，平均 %.2f）—— 是不是没真的关掉？"
                      % (name, int(d.max()), MIN_DIFF_MAX, m))
                return 1
            print("  -- %s 在这个机位上看不见（最亮处才 %d），这一层不写"
                  % (key, int(d.max())))
            continue
        r = bbox(d) if crop else [0, 0, w, h]
        if r is None:
            print("!! %s 裁不出范围" % name)
            return 1
        x, y, cw, ch = r
        Image.fromarray(d[y:y + ch, x:x + cw], "RGB").save(
            os.path.join(DST, "%s.png" % key), optimize=True)
        parts[key] = {"file": "%s.png" % key, "rect": r}
        print("  -> %s.png  %dx%d @ %d,%d" % (key, cw, ch, x, y))

    # ---------------------------------------------------------- 走廊过人的逐帧
    fdir = os.path.join(SRC, "cell_pass")
    n = int(meta.get("pass", {}).get("frames", 0))
    files = [os.path.join(fdir, "f%03d.png" % i) for i in range(n)]
    if n and all(os.path.isfile(p) for p in files):
        print("[逐帧]")
        part = AP.cut_sequence(base, files, DST, "pass_%02d.png", label="走廊过人")
        if part is None:
            return 1
        part["dur"] = float(meta["pass"].get("dur", 3.6))
        parts["pass"] = part
    else:
        have = sum(1 for p in files if os.path.isfile(p))
        print("[逐帧] 还差 %d 张（有 %d / %d），跳过 —— "
              "跑 headless.py -- ending anim pass" % (n - have, have, n))

    # ---------------------------------------------------------- 牢门打开（一次性）
    ddir = os.path.join(SRC, "cell_door")
    dmeta_p = os.path.join(SRC, "_cell_door.json")
    if os.path.isfile(dmeta_p):
        dmeta = json.load(open(dmeta_p, encoding="utf-8"))
        dn = int(dmeta["frames"])
        dfiles = [os.path.join(ddir, "f%03d.png" % i) for i in range(dn)]
        if all(os.path.isfile(q) for q in dfiles):
            print("[牢门]")
            # **loop=False**：这是一次性的动作，末帧停在"门开着"这个新状态上，
            # 不用也不该回到底板（回到底板就等于门又关上了）
            part = AP.cut_sequence(base, dfiles, DST, "door_%02d.png",
                                   label="牢门打开", loop=False)
            if part is None:
                return 1
            part["dur"] = float(dmeta.get("dur", 1.6))
            parts["door"] = part
        else:
            have = sum(1 for q in dfiles if os.path.isfile(q))
            print("[牢门] 还差 %d 张（有 %d / %d），跳过 —— "
                  "跑 headless.py -- ending door" % (dn - have, have, dn))
    else:
        print("[牢门] 没渲，跳过（headless.py -- ending door）")

    # ---------------------------------------------------------- 坐标
    for k in ("bars", "shaft", "tube", "exit"):
        r = clamp_rect(meta.get(k), w, h)
        if r is not None:
            parts.setdefault("at", {})[k] = r
    # `win`（高窗）在**相机背后** —— 这一屏是站在后墙边上朝栅栏门看的，
    # 窗子在脑后。投影出来是一串废数（x 是负几万），所以不导出；
    # 月光那一层照样有用，它画的是光**落在屋里**的那一片。

    with open(os.path.join(DST, "parts.json"), "w", encoding="utf-8") as f:
        json.dump(parts, f, ensure_ascii=False, indent=1)
    print("[写] %s" % os.path.join(DST, "parts.json"))
    return 0


if __name__ == "__main__":
    sys.exit(main())
