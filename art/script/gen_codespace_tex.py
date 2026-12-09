# -*- coding: utf-8 -*-
"""
gen_codespace_tex.py —— 代码空间的**字块贴图**（Blender 渲 boss 战场景之前先跑）

    python art/script/gen_codespace_tex.py

    -> art/render/boss/_tex/panel_<key>_<0..5>.png  竖板：一列列伪字形（512x1228，贴 1.0x2.4 m 的板）
    -> art/render/boss/_tex/floor_<key>.png    地砖：发光网格 + 零星字块（512x512）

用户令 2026-09-11：「保安室是扭曲的代码空间」「场景使用 blender3d 渲染」。

## 字为什么不是真字

这些板子是 agent 脑子里的"数据"，不该有语言（中英切换时它不能变）。
所以画的是 **3x5 点阵的伪字形** —— 跟 `2d/boss/codespace.gdshader` 和 `glitch_niulai.gdshader`
里哈希出来的是同一套语言，静态的板子和动态的乱码牛来站在一起才像一回事。
点阵语言也跟全作的 term5x7 一脉相承。

## 一个 key 一个色

    ink     青绿（全作"机器在看"那个色）—— 大多数板子
    amber   琥珀 —— 少数板子 + 门框
    dark    几乎不发光的暗板 —— 远处 / 坏掉的板
    p1..p6  六个人格的点色（跟 boss_world.PERSONA[].hue 一样的数）—— 各自那间屋的板

贴图本身是**亮度图叠色**：黑底上字块用 key 的颜色，亮度按列随机、按格衰减，
Blender 那边当自发光贴（`mat_picture(..., emit=)`），黑的地方不发光。
"""

import os
import random

from PIL import Image, ImageDraw

HERE = os.path.dirname(os.path.abspath(__file__))
PROJ = os.path.abspath(os.path.join(HERE, "..", ".."))
OUT = os.path.join(PROJ, "art", "render", "boss", "_tex")

## 跟 code/boss/boss_world.gd 的 PERSONA[].hue 和 boss_office/monitor 的 C_INK / C_AMBER 一个数
COLORS = {
    "ink": (128, 240, 216),
    "amber": (232, 168, 92),
    "dark": (70, 110, 104),
    "p1": (232, 168, 92),
    "p2": (102, 178, 255),
    "p3": (208, 96, 74),
    "p4": (184, 133, 242),
    "p5": (242, 217, 89),
    "p6": (242, 115, 158),
}
PANEL = (512, 1228)
## 每个颜色几种板。值班室那一张只用前 3 种（build_boss_room.Panels 默认 variants=3，
## 这样重渲值班室时摆法不变）；72 间屋用满 6 种，才不会一眼看出是同一批板
VARIANTS = 6
FLOOR = (512, 512)
CELL = 24            # 一格多少像素（字形 3x5 点阵占格子的 2/3）


def glyph_bits(rng):
    return [[rng.random() < 0.55 for _ in range(3)] for _ in range(5)]


def draw_glyph(d, x, y, cell, bits, col):
    dot = cell // 6
    ox = x + (cell - dot * 3) // 2
    oy = y + (cell - dot * 5) // 2
    for r in range(5):
        for c in range(3):
            if bits[r][c]:
                d.rectangle((ox + c * dot, oy + r * dot, ox + (c + 1) * dot - 1, oy + (r + 1) * dot - 1), fill=col)


def panel(key, seed):
    rng = random.Random(seed)
    w, h = PANEL
    base = COLORS[key]
    # 底不是纯黑：给 7% 的底色，板子在渲染里才读作"一块暗板"而不是"板与板之间的缝"
    bg = tuple(int(ch * 0.07) for ch in base)
    im = Image.new("RGB", (w, h), bg)
    d = ImageDraw.Draw(im)
    cols = w // CELL
    rows = h // CELL
    for c in range(cols):
        # 每列自己的亮度和"头"的位置：头亮、往下渐暗，读作往下淌
        cb = 0.45 + 0.55 * rng.random()
        head = rng.randrange(rows)
        dead = rng.random() < 0.07          # 有的列整列不亮
        for r in range(rows):
            if dead:
                continue
            k = ((r - head) % rows) / float(rows)
            b = cb * (0.28 + 0.72 * (1.0 - k) ** 1.6)
            if rng.random() < 0.14:
                b *= 0.3
            if b < 0.08:
                continue
            col = tuple(min(255, int(ch * b)) for ch in base)
            if rng.random() < 0.06:
                d.rectangle((c * CELL + 2, r * CELL + 2, (c + 1) * CELL - 3, (r + 1) * CELL - 3), fill=col)
            else:
                draw_glyph(d, c * CELL, r * CELL, CELL, glyph_bits(rng), col)
    # 板子四边一圈细线，读作"一块板"
    edge = tuple(int(ch * 0.55) for ch in base)
    d.rectangle((0, 0, w - 1, h - 1), outline=edge, width=3)
    return im


def floor_tile(key, seed):
    rng = random.Random(seed)
    w, h = FLOOR
    base = COLORS[key]
    im = Image.new("RGB", (w, h), tuple(int(ch * 0.05) for ch in base))
    d = ImageDraw.Draw(im)
    line = tuple(int(ch * 0.55) for ch in base)
    n = 4
    for i in range(n + 1):
        p = min(w - 1, int(i * w / n))
        d.line((p, 0, p, h), fill=line, width=3)
        d.line((0, p, w, p), fill=line, width=3)
    # 格子里零星几个字块
    for _ in range(14):
        x = rng.randrange(0, w - CELL)
        y = rng.randrange(0, h - CELL)
        b = 0.3 + 0.7 * rng.random()
        col = tuple(min(255, int(ch * b)) for ch in base)
        draw_glyph(d, x, y, CELL, glyph_bits(rng), col)
    return im


def main():
    os.makedirs(OUT, exist_ok=True)
    seed = 20260911
    for i, key in enumerate(COLORS):
        for k in range(VARIANTS):
            p = os.path.join(OUT, "panel_%s_%d.png" % (key, k))
            panel(key, seed + i * 10 + k).save(p)
        floor_tile(key, seed + 500 + i).save(os.path.join(OUT, "floor_%s.png" % key))
    print("[codespace_tex] %d 色 x %d 板 + 地砖 -> %s" % (len(COLORS), VARIANTS, os.path.relpath(OUT, PROJ)))


if __name__ == "__main__":
    main()
