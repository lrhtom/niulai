# -*- coding: utf-8 -*-
"""
gen_newspaper_tex.py —— 舆论结局那张报纸的**版面贴图**（给 build_newspaper.py 贴到纸上去渲）

用户令 2026-09-11 深夜：
    「打过boss后 解锁舆论结局 搞一个报纸上面写 牛来首席ai训练师被指控人工智能伦理罪
      牛来有限公司陷入大范围与永久的舆论 然后播放滚动列表+感谢游玩」

    python art/script/gen_newspaper_tex.py
    -> art/render/opinion/_tex/page.png      1400x1960 头版（纸 + 半调照片 + 一栏栏"字"）
    -> art/render/opinion/_tex/layout.json   报头 / 大标题 / 副标题三块**留白**的矩形（页面像素）

## 版面上**一个真字都没有**（memory/ui-text-label-i18n）

报头、大标题、副标题三块是**空着的**，字在 Godot 里用 Label + tr() 盖上去（两门语言各一份）。
正文那一栏栏"字"是**伪字形**：一个个小竖块排成词、词排成行，远看是铅字，凑近看不是任何一种文字 ——
跟 codespace 那套 3x5 伪字形一个道理：画面里的字不该有语言。

## 照片

主菜单那张 `2d/gate/gate.png`（牛来那栋楼，玩家看了一整局的那栋）裁一块，转灰度、拉对比，
再打成报纸的**半调网点**（网点大小按暗度）。
"""
import json
import os
import random

from PIL import Image, ImageDraw, ImageFilter

HERE = os.path.dirname(os.path.abspath(__file__))
PROJ = os.path.abspath(os.path.join(HERE, "..", ".."))
OUT = os.path.join(PROJ, "art", "render", "opinion", "_tex")
GATE = os.path.join(PROJ, "2d", "gate", "gate.png")

W, H = 1400, 1960
M = 70                                  # 左右页边
PAPER = (236, 231, 218)
INK = (34, 31, 28)
INK_SOFT = (92, 86, 80)

# 三块留白（字在 Godot 里盖）+ 版面上别的几块。**改这里 layout.json 跟着变，Godot 那边不用动**
MAST = (320, 74, 1080, 250)             # 报头
HEAD = (M, 330, W - M, 640)             # 大标题
SUB = (M, 652, W - M, 772)              # 副标题
PHOTO = (M, 815, 880, 1335)             # 半调照片
RIGHT = (910, 815, W - M, 1890)         # 右边一栏
BOT_L = (M, 1400, 460, 1890)            # 照片底下两栏
BOT_R = (490, 1400, 880, 1890)


def paper():
    rnd = random.Random(7)
    im = Image.new("RGB", (W, H), PAPER)
    # 细颗粒
    noise = Image.effect_noise((W, H), 18).convert("L")
    im = Image.composite(Image.new("RGB", (W, H), (224, 218, 204)), im,
                         noise.point(lambda v: 40 if v > 150 else 0))
    # 大块的发黄 / 发灰（低频）
    blot = Image.effect_noise((W // 40, H // 40), 60).resize((W, H), Image.BICUBIC).filter(ImageFilter.GaussianBlur(30))
    tint = Image.new("RGB", (W, H), (214, 204, 182))
    im = Image.composite(tint, im, blot.point(lambda v: int(max(0, v - 110) * 0.35)))
    # 四边往里一点点变暗
    edge = Image.new("L", (W, H), 0)
    d = ImageDraw.Draw(edge)
    for k in range(40):
        a = int(60 * (1 - k / 40.0) ** 2)
        d.rectangle((k, k, W - 1 - k, H - 1 - k), outline=a)
    im = Image.composite(Image.new("RGB", (W, H), (196, 186, 164)), im, edge)
    _ = rnd
    return im


def glyph_line(d, x0, y, x1, rnd, h=9, bold=False, col=INK_SOFT):
    """一行伪字：竖块排成词，词之间空一格。返回画到哪儿了"""
    x = x0
    while x < x1:
        wl = rnd.randint(2, 9)                    # 一个词几个"字母"
        for _ in range(wl):
            cw = rnd.choice((2, 3, 3, 4, 5)) + (2 if bold else 0)
            if x + cw > x1:
                return
            top = y + rnd.choice((0, 0, 0, 2, 3))    # 有的"字母"矮一点 / 有的出头
            bot = y + h + rnd.choice((0, 0, 0, 0, 3))
            d.rectangle((x, top, x + cw - 1, bot), fill=col)
            x += cw + 2
        x += rnd.randint(7, 11)


def column(d, box, rnd, lh=22, first_bold=True, indent=True):
    x0, y0, x1, y1 = box
    y = y0
    if first_bold:
        # 栏头的小标题：粗一点、两行
        for _ in range(2):
            glyph_line(d, x0, y, x1 - rnd.randint(0, 120), rnd, h=16, bold=True, col=INK)
            y += 30
        y += 10
    para_left = rnd.randint(3, 8)
    while y + lh <= y1:
        left = x0 + (26 if indent and para_left == 0 else 0)
        right = x1 if para_left > 0 else x0 + rnd.randint(int((x1 - x0) * 0.3), int((x1 - x0) * 0.8))
        glyph_line(d, left, y, right, rnd)
        y += lh
        if para_left == 0:
            para_left = rnd.randint(4, 9)
            y += 6
        else:
            para_left -= 1


def halftone(box):
    x0, y0, x1, y1 = box
    w, h = x1 - x0, y1 - y0
    src = Image.open(GATE).convert("L")
    sw, sh = src.size
    # 裁楼那一块：主菜单构图里楼在中间偏右，门头「牛来科技」那块灯箱在下三分之一
    cw = int(sw * 0.72)
    ch = int(cw * h / w)
    cx, cy = int(sw * 0.58), int(sh * 0.52)
    crop = src.crop((cx - cw // 2, cy - ch // 2, cx + cw // 2, cy + ch // 2)).resize((w, h), Image.LANCZOS)
    # 夜景太黑：先拉满直方图、再提亮，网点才有层次（窗灯、门厅、路灯要跳出来）
    from PIL import ImageOps
    crop = ImageOps.autocontrast(crop, cutoff=1)
    crop = crop.point(lambda v: int(min(255, (v / 255.0) ** 0.45 * 255)))
    tile = Image.new("RGB", (w, h), PAPER)
    d = ImageDraw.Draw(tile)
    step = 7
    px = crop.load()
    for yy in range(0, h, step):
        off = (step // 2) if (yy // step) % 2 else 0     # 错开半格，网点排成斜网
        for xx in range(off, w, step):
            v = px[min(w - 1, xx), min(h - 1, yy)]
            r = (1.0 - v / 255.0) ** 0.9 * step * 0.72
            if r > 0.35:
                d.ellipse((xx - r, yy - r, xx + r, yy + r), fill=INK)
    return tile


def main():
    os.makedirs(OUT, exist_ok=True)
    rnd = random.Random(20260911)
    im = paper()
    d = ImageDraw.Draw(im)

    # ---- 报头：上一道细线；左右两个"耳朵"小框（伪字）；报头字留空
    d.rectangle((M, 58, W - M, 60), fill=INK)
    for bx in ((M, 88, 300, 234), (1100, 88, W - M, 234)):
        d.rectangle(bx, outline=INK, width=2)
        y = bx[1] + 16
        while y + 16 < bx[3]:
            glyph_line(d, bx[0] + 14, y, bx[2] - 14, rnd, h=9)
            y += 22
    # 报头底下：粗线 + 一行日期 / 期号（伪字）+ 细线
    d.rectangle((M, 258, W - M, 267), fill=INK)
    glyph_line(d, M + 6, 279, M + 420, rnd, h=9)
    glyph_line(d, W - M - 300, 279, W - M - 6, rnd, h=9)
    d.rectangle((M, 304, W - M, 305), fill=INK)
    # ---- 大标题 / 副标题：留白（Label 盖）；副标题底下一道细线
    d.rectangle((M, 790, W - M, 791), fill=INK_SOFT)
    # ---- 照片 + 图说
    im.paste(halftone(PHOTO), PHOTO[:2])
    d.rectangle(PHOTO, outline=INK, width=2)
    glyph_line(d, PHOTO[0], PHOTO[3] + 14, PHOTO[0] + 560, rnd, h=9)
    # ---- 栏线 + 三栏正文
    d.rectangle((895, 815, 896, 1890), fill=INK_SOFT)
    d.rectangle((474, 1400, 475, 1890), fill=INK_SOFT)
    column(d, BOT_L, rnd)
    column(d, BOT_R, rnd, first_bold=False)
    column(d, (RIGHT[0], RIGHT[1], RIGHT[2], 1480), rnd)
    # 右栏中间一块灰底的"边栏"
    sb = (RIGHT[0], 1500, RIGHT[2], 1700)
    d.rectangle(sb, fill=(214, 208, 194))
    column(d, (sb[0] + 16, sb[1] + 16, sb[2] - 16, sb[3] - 12), rnd, lh=20)
    column(d, (RIGHT[0], 1720, RIGHT[2], RIGHT[3]), rnd, first_bold=False)
    d.rectangle((M, 1905, W - M, 1906), fill=INK)

    # 墨色压一点点糊（印刷的吃墨），纸纹再轻轻叠一层
    im = im.filter(ImageFilter.GaussianBlur(0.6))
    im.save(os.path.join(OUT, "page.png"))
    lay = {"page": [W, H], "mast": list(MAST), "head": list(HEAD), "sub": list(SUB)}
    with open(os.path.join(OUT, "layout.json"), "w", encoding="utf-8") as f:
        json.dump(lay, f, indent=1)
    print("[gen_newspaper_tex] ->", os.path.join(OUT, "page.png"))


if __name__ == "__main__":
    main()
