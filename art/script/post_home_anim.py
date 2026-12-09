# -*- coding: utf-8 -*-
"""
post_home_anim.py —— 「回家」那间屋的动态图层（用户令 2026-09-10）
    python art/script/post_home_anim.py

先要有这几样（build_home 渲的）：
    art/render/home/room.png           底板
    art/render/home/room_nolamp.png    同一张，屋里两盏灯全关
    art/render/home/_anim.json         烟感灯位置 / 风那一块的矩形（投影算的）
    art/render/home_gust/f000..f039    风那一块的逐帧

写进游戏目录：
    2d/home/anim/lamp_l.png            灯的贡献 = 底板 - 关灯版（灯光呼吸用）
    2d/home/anim/gust_00..39.png       风那一块，四周羽化成透明（接缝看不出来）
    2d/home/anim/parts.json            上面这些的清单 + 坐标

跑完还要：Godot --headless --path <proj> --import（新图不导入，游戏里是空的）

## 三道自检（任何一道不过就不写 parts.json —— 宁可屋里不动，也别动得穿帮）

1. 逐帧图的尺寸 = _anim.json 里那块矩形的尺寸
2. **第 0 帧跟底板那一块几乎一样**（平均差 < 1.5 个色阶）：这一块在游戏里
   一直盖在底板上，静止时就是第 0 帧；两边差得多，屋里就会多一块颜色
   不对的方块。种子钉死（build_home: sc.cycles.seed = 0）就是为了这一条
3. 最后一帧也回到静止（跟第 0 帧差 < 1.5）：整阵风播完直接跳回第 0 帧
"""
import json
import os
import sys

import numpy as np
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
PROJ = os.path.dirname(os.path.dirname(HERE))
SRC = os.path.join(PROJ, "art", "render", "home")
GUST = os.path.join(PROJ, "art", "render", "home_gust")
DST = os.path.join(PROJ, "2d", "home", "anim")

## 羽化宽度（像素）。矩形四周本来就留了 GUST_MARGIN（40）的空，布进不到这圈里；
## 羽化只在这圈里做，布动的地方永远是不透明的。
FEATHER = 30
## 静止帧跟底板允许差多少（0..255 的平均绝对差）
REST_TOL = 1.5


def load(p):
    return np.asarray(Image.open(p).convert("RGB")).astype(np.int16)


def feather_mask(w, h, f):
    x = np.minimum(np.arange(w), np.arange(w)[::-1]).astype(np.float32)
    y = np.minimum(np.arange(h), np.arange(h)[::-1]).astype(np.float32)
    mx = np.clip(x / f, 0.0, 1.0)
    my = np.clip(y / f, 0.0, 1.0)
    m = np.outer(my, mx)
    # smoothstep，别让羽化那条边是一道直的斜坡
    return m * m * (3.0 - 2.0 * m)


def main():
    need = [os.path.join(SRC, n) for n in ("room.png", "room_nolamp.png",
                                           "_anim.json")]
    for p in need:
        if not os.path.isfile(p):
            print("!! 缺 %s" % p)
            return 1
    meta = json.load(open(need[2], encoding="utf-8"))
    base = load(need[0])
    nolamp = load(need[1])
    if base.shape != nolamp.shape or base.shape[:2] != (meta["pano"][1], meta["pano"][0]):
        print("!! 底板 %s / 关灯版 %s / pano %s 对不上" % (base.shape, nolamp.shape, meta["pano"]))
        return 1
    os.makedirs(DST, exist_ok=True)

    # ---- 灯的贡献
    lamp = np.clip(base - nolamp, 0, 255).astype(np.uint8)
    Image.fromarray(lamp, "RGB").save(os.path.join(DST, "lamp_l.png"), optimize=True)
    lum = lamp.mean(axis=2)
    print("lamp_l.png  灯的贡献：平均 %.1f  最大 %d  超过 20 的像素占 %.0f%%"
          % (lum.mean(), lum.max(), 100.0 * (lum > 20).mean()))

    # ---- 风那一块
    g = meta["gust"]
    x, y, w, h = g["rect"]
    n = int(g["frames"])
    mask = (feather_mask(w, h, FEATHER) * 255.0).round().astype(np.uint8)
    crop = base[y:y + h, x:x + w]
    frames = []
    for i in range(n):
        p = os.path.join(GUST, "f%03d.png" % i)
        if not os.path.isfile(p):
            print("!! 缺第 %d 帧 %s" % (i, p))
            return 1
        f = load(p)
        if f.shape[:2] != (h, w):
            print("!! 第 %d 帧是 %s，矩形是 %dx%d" % (i, f.shape[:2], w, h))
            return 1
        frames.append(f)
    d0 = np.abs(frames[0] - crop).mean()
    dn = np.abs(frames[-1] - frames[0]).mean()
    peak = max(range(n), key=lambda i: np.abs(frames[i] - frames[0]).mean())
    dp = np.abs(frames[peak] - frames[0]).mean()
    # 羽化那一圈里有没有东西在动（布越界了的话这里会大）
    ring = mask < 250
    moving_ring = max(np.abs(frames[i] - frames[0]).max(axis=2)[ring].mean()
                      for i in range(n))
    print("风那一块 %dx%d @(%d,%d)  %d 帧" % (w, h, x, y, n))
    print("  第 0 帧 vs 底板      平均差 %.2f（要 < %.1f）" % (d0, REST_TOL))
    print("  最后一帧 vs 第 0 帧  平均差 %.2f（要 < %.1f）" % (dn, REST_TOL))
    print("  最猛那一帧（第 %d 帧）vs 第 0 帧  平均差 %.2f" % (peak, dp))
    print("  羽化圈里的逐帧变化（平均最大差）%.2f" % moving_ring)
    if d0 >= REST_TOL or dn >= REST_TOL:
        print("!! 静止帧对不上底板，没写 parts.json（种子 / 采样数 / 底板是不是同一版？）")
        return 1
    for i, f in enumerate(frames):
        rgba = np.dstack([f.astype(np.uint8), mask])
        Image.fromarray(rgba, "RGBA").save(os.path.join(DST, "gust_%02d.png" % i),
                                           optimize=True)

    parts = {
        "pano": meta["pano"],
        "led": meta["led"],
        "lamp": "lamp_l.png",
        "gust": {"rect": [x, y, w, h], "frames": n, "dur": g["dur"],
                 "files": "gust_%02d.png", "feather": FEATHER},
    }
    with open(os.path.join(DST, "parts.json"), "w", encoding="utf-8") as fp:
        json.dump(parts, fp, ensure_ascii=False, indent=1)
    size = sum(os.path.getsize(os.path.join(DST, fn)) for fn in os.listdir(DST))
    print("-> %s（%d 个文件，%.1f MB）" % (DST, len(os.listdir(DST)), size / 1e6))
    print("别忘了补导入：Godot --headless --path <proj> --import")
    return 0


if __name__ == "__main__":
    sys.exit(main())
