# -*- coding: utf-8 -*-
"""
post_gate_boom.py —— 自爆结局的图层：楼断电 / 楼在烧，按楼层切成横带

    python art/script/post_gate_boom.py

    art/render/gate/gate.png          底板（主菜单那张，原来就有）
    art/render/gate/gate_dark.png     楼断电            (headless -- gate dark)
    art/render/gate/gate_fire.png     断电 + 整栋楼在烧  (headless -- gate fire)
    art/render/gate/boom_layout.json  每层在画面上的横带  (headless -- gate points)

    -> 2d/ending/boom/dark_<层>.png   这一层"灭"的样子（alpha = 跟底板差多少）
    -> 2d/ending/boom/fire_<层>.png   这一层"烧"的样子（alpha = 跟 dark 差多少）
    -> 2d/ending/boom/fire_ground.png 广场被火照亮的那一块
    -> 2d/ending/boom/layout.json     每一层的矩形 / 窗带 / 门 / 招牌，Godot 读

用户令 2026-09-10（自爆结局改成「blender + 2d 场景」）。

## 做法跟主菜单的动态图层一模一样（post_gate_anim.py）

同一个场景多渲两张，**逐像素相减**找出"哪儿变了"，差得多的地方切出来存成带
alpha 的小图，Godot 那边叠回底板上。alpha 按差值软过渡，边上不会有硬缝；
"灯灭了顺带变暗的窗台窗楣"自动圈进去，不用一个个量。

## 为什么按楼层切

「由下到上炸」= 一层一层地把"灭"和"烧"淡进来。楼层在画面上就是一条条横带
（`boom_layout.json` 里每层的 `rect`，Blender 那边投影出来的），
每条带子单独切一张，Godot 按层号挨个开。带子之间**留 6 像素重叠**，
上下两层同时亮着的时候接缝处不会漏一条底板的颜色。

## 两张图各减谁

    dark_k = dark  - base    这一层的灯灭了、窗黑了
    fire_k = fire  - dark    在灭的基础上被火照亮

Godot 叠的顺序也是这个：先叠 dark_k（这一层炸了），过一会儿再叠 fire_k
（烧起来了）。fire_k 减的是 dark 不是 base，所以它只包含"火带来的光"，
不会把"灯灭了"那部分再叠一遍。
"""

import json
import os
import sys

import numpy as np
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
PROJ = os.path.abspath(os.path.join(HERE, "..", ".."))
SRC = os.path.join(PROJ, "art", "render", "gate")
DST = os.path.join(PROJ, "2d", "ending", "boom")

## 差多少算"变了"（0..255 的三通道绝对差之和）：LO 以下 alpha=0，HI 以上 alpha=1，
## 中间线性 —— 同 post_gate_anim.py
LO, HI = 6.0, 30.0
## 带子上下各多留几像素，跟邻层重叠
OVERLAP = 6


def _img(name):
    p = os.path.join(SRC, name + ".png")
    if not os.path.exists(p):
        print("[boom] 缺 %s，先渲：headless -- gate %s" % (p, name.replace("gate_", "")))
        return None
    return np.asarray(Image.open(p).convert("RGB")).astype(np.float32)


def _layer(a, b, rect, out):
    """a 减 b，只取 rect 那一块，alpha 按差值。返回非空像素比例。"""
    x, y, w, h = rect
    H, W = a.shape[:2]
    y0, y1 = max(0, y - OVERLAP), min(H, y + h + OVERLAP)
    x0, x1 = max(0, x), min(W, x + w)
    if y1 <= y0 or x1 <= x0:
        return 0.0
    ca = a[y0:y1, x0:x1]
    cb = b[y0:y1, x0:x1]
    d = np.abs(ca - cb).sum(axis=2)
    alpha = np.clip((d - LO) / (HI - LO), 0.0, 1.0)
    # 软化一下：3x3 均值，边缘不出锯齿
    pad = np.pad(alpha, 1, mode="edge")
    alpha = sum(pad[i:i + alpha.shape[0], j:j + alpha.shape[1]] for i in range(3) for j in range(3)) / 9.0
    rgba = np.zeros((y1 - y0, x1 - x0, 4), dtype=np.uint8)
    rgba[..., :3] = np.clip(ca + 0.5, 0, 255).astype(np.uint8)
    rgba[..., 3] = np.clip(alpha * 255.0 + 0.5, 0, 255).astype(np.uint8)
    Image.fromarray(rgba, "RGBA").save(out)
    return float((alpha > 0.05).mean()), [x0, y0, x1 - x0, y1 - y0]


def main():
    base = _img("gate")
    dark = _img("gate_dark")
    fire = _img("gate_fire")
    lp = os.path.join(SRC, "boom_layout.json")
    if base is None or dark is None or fire is None or not os.path.exists(lp):
        return 1
    with open(lp, encoding="utf-8") as f:
        lay = json.load(f)
    if base.shape != dark.shape or base.shape != fire.shape:
        print("[boom] 三张图尺寸不一样：%s %s %s" % (base.shape, dark.shape, fire.shape))
        return 1
    os.makedirs(DST, exist_ok=True)
    out = {"size": lay["size"], "floors": [], "door": lay["door"], "sign": lay["sign"]}
    for fl in lay["floors"]:
        nm = fl["name"]
        r1, rect_d = _layer(dark, base, fl["rect"], os.path.join(DST, "dark_%s.png" % nm))
        r2, rect_f = _layer(fire, dark, fl["rect"], os.path.join(DST, "fire_%s.png" % nm))
        print("[boom] %-4s 灭 %4.0f%%  烧 %4.0f%%   带 %s  窗 %s"
              % (nm, r1 * 100, r2 * 100, rect_d, fl["win"]))
        out["floors"].append({"name": nm, "kind": fl["kind"], "rect": rect_d,
                              "win": fl["win"], "dark": "dark_%s.png" % nm,
                              "fire": "fire_%s.png" % nm})
    rg, rect_g = _layer(fire, dark, lay["ground"], os.path.join(DST, "fire_ground.png"))
    print("[boom] 地面 烧 %4.0f%%  %s" % (rg * 100, rect_g))
    out["ground"] = {"rect": rect_g, "fire": "fire_ground.png"}
    with open(os.path.join(DST, "layout.json"), "w", encoding="utf-8") as f:
        json.dump(out, f, ensure_ascii=False, indent=1)
    total = sum(os.path.getsize(os.path.join(DST, x)) for x in os.listdir(DST))
    print("[boom] -> %s  共 %.1f MB" % (DST, total / 1048576.0))
    return 0


if __name__ == "__main__":
    sys.exit(main())
