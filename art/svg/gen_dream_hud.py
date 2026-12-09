# -*- coding: utf-8 -*-
"""gen_dream_hud.py —— 梦境「你是牛来妈」的机内视觉 HUD 组件（用户令 2026-09-05）

    python art/svg/gen_dream_hud.py   ->  2d/dream/hud/*.png

    「机器人大量添加动态 svg（png）组件」

出一批**没有文字**的图元，交给 `code/dream/dream_hud.gd` 在运行时转、闪、扫。

## 为什么是一堆小图，不是一张大图

一张画好的 HUD 只能整体淡入淡出；拆成零件之后每一件都能各转各的：
外环慢转、内环反着快转、四角随呼吸开合、扫描条上下跑、警示块按信号强度闪。
**"动态"是零件各自有各自的时间轴带来的**，不是给一张图加个 alpha 动画。

一样的道理决定了尺寸：每件都做成**正方形、居中、留白**，
运行时只管旋转和缩放，不用担心轴心跑偏。

## 一个字都不画

界面文字一律 Label + tr()（memory/ui-text-label-i18n）。所以这里连
"REC" "SIGNAL" 这种看着像装饰的英文都不画 —— 那也是文字，中文档下就成了
一块永远不翻译的英文补丁。要写字，`dream_hud.gd` 用 Label 摆上去。

## 配色

跟 3F 那个机器人视角（`2d/f3/robot_view.gdshader` 的 tint）同一个色系：
青绿。全作里"机器在看"就是这个颜色，梦里她是那台机器，接着用。
琥珀只留给**警示**那一件 —— 整套 HUD 里只有一处暖色，才叫重点。
"""

import math
import os

from PIL import Image, ImageDraw

HERE = os.path.dirname(os.path.abspath(__file__))
PROJ = os.path.dirname(os.path.dirname(HERE))
OUT = os.path.join(PROJ, "2d", "dream", "hud")

SS = 4                            # 超采样：所有东西画 4 倍再缩

## 青绿三档 + 一档琥珀。alpha 留给运行时调，这里一律画不透明。
INK = (128, 240, 216)             # 主线
DIM = (74, 150, 138)              # 次要线 / 刻度
HOT = (198, 255, 240)             # 高亮
WARN = (232, 168, 92)             # 琥珀，只给警示件


def canvas(px):
    im = Image.new("RGBA", (px * SS, px * SS), (0, 0, 0, 0))
    return im, ImageDraw.Draw(im)


def save(im, px, name):
    os.makedirs(OUT, exist_ok=True)
    p = os.path.join(OUT, name + ".png")
    im.resize((px, px), Image.LANCZOS).save(p)
    print("   %-18s %dx%d" % (name + ".png", px, px))
    return p


def save_rect(im, w, h, name):
    os.makedirs(OUT, exist_ok=True)
    p = os.path.join(OUT, name + ".png")
    im.resize((w, h), Image.LANCZOS).save(p)
    print("   %-18s %dx%d" % (name + ".png", w, h))
    return p


def arc_ring(d, box, a0, a1, col, w):
    d.arc([c * SS for c in box], a0, a1, fill=col, width=int(w * SS))


# ---------------------------------------------------------------- 零件
def ring_outer(px=512):
    """外环：一圈断开的弧 + 四个方位刻度。运行时**慢速正转**。

    断口不是装饰：整圈实线转起来看不出在转（圆的旋转对称），
    断口才是让"它在转"这件事读得出来的唯一线索。
    """
    im, d = canvas(px)
    r = px * 0.46
    box = (px / 2 - r, px / 2 - r, px / 2 + r, px / 2 + r)
    for a0, a1 in ((6, 84), (96, 174), (186, 264), (276, 354)):
        arc_ring(d, box, a0, a1, INK, 3)
    # 四个方位上的长刻度
    for a in (0, 90, 180, 270):
        th = math.radians(a)
        p0 = (px / 2 + math.cos(th) * (r - 14), px / 2 + math.sin(th) * (r - 14))
        p1 = (px / 2 + math.cos(th) * (r + 12), px / 2 + math.sin(th) * (r + 12))
        d.line([p0[0] * SS, p0[1] * SS, p1[0] * SS, p1[1] * SS], fill=HOT,
               width=4 * SS)
    return save(im, px, "ring_outer")


def ring_inner(px=384):
    """内环：细密刻度 + 三段粗弧。运行时**反向快转**，跟外环反着走。"""
    im, d = canvas(px)
    r = px * 0.44
    box = (px / 2 - r, px / 2 - r, px / 2 + r, px / 2 + r)
    for a0, a1 in ((20, 70), (140, 190), (260, 310)):
        arc_ring(d, box, a0, a1, DIM, 2)
    for i in range(72):
        th = math.radians(i * 5)
        long_tick = (i % 6 == 0)
        rr = r - (11 if long_tick else 5)
        p0 = (px / 2 + math.cos(th) * rr, px / 2 + math.sin(th) * rr)
        p1 = (px / 2 + math.cos(th) * r, px / 2 + math.sin(th) * r)
        d.line([p0[0] * SS, p0[1] * SS, p1[0] * SS, p1[1] * SS],
               fill=(INK if long_tick else DIM), width=(3 if long_tick else 2) * SS)
    return save(im, px, "ring_inner")


def reticle(px=256):
    """正中那个准星：十字 + 一个小方框 + 四个角点。**不转**，只随呼吸缩放。

    转的东西已经有两圈了；正中这个必须钉死，否则整块屏幕没有一个静止的
    参照物，看久了会晕（这是 HUD 设计的老规矩，不是审美偏好）。
    """
    im, d = canvas(px)
    c = px / 2
    gap, arm = 16, 54
    for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
        d.line([(c + dx * gap) * SS, (c + dy * gap) * SS,
                (c + dx * arm) * SS, (c + dy * arm) * SS], fill=INK, width=3 * SS)
    s = 26
    d.rectangle([(c - s) * SS, (c - s) * SS, (c + s) * SS, (c + s) * SS],
                outline=DIM, width=2 * SS)
    for sx in (-1, 1):
        for sy in (-1, 1):
            d.line([(c + sx * s) * SS, (c + sy * s) * SS,
                    (c + sx * (s - 12)) * SS, (c + sy * s) * SS],
                   fill=HOT, width=3 * SS)
            d.line([(c + sx * s) * SS, (c + sy * s) * SS,
                    (c + sx * s) * SS, (c + sy * (s - 12)) * SS],
                   fill=HOT, width=3 * SS)
    return save(im, px, "reticle")


def corner(px=192):
    """画面四角那个直角括号。**只做一个**，运行时靠 flip_h/flip_v 摆四个角。

    做四张等于把同一份数据抄四遍，改一次线宽要改四个文件。
    """
    im, d = canvas(px)
    pad, arm = 18, 96
    d.line([pad * SS, pad * SS, (pad + arm) * SS, pad * SS], fill=INK, width=4 * SS)
    d.line([pad * SS, pad * SS, pad * SS, (pad + arm) * SS], fill=INK, width=4 * SS)
    # 里面一道短的，跟外面那道错开 —— 单线太单薄，两道才有"仪器"味
    d.line([(pad + 14) * SS, (pad + 14) * SS, (pad + 14 + arm * 0.45) * SS,
            (pad + 14) * SS], fill=DIM, width=3 * SS)
    d.line([(pad + 14) * SS, (pad + 14) * SS, (pad + 14) * SS,
            (pad + 14 + arm * 0.45) * SS], fill=DIM, width=3 * SS)
    return save(im, px, "corner")


def scan_bar(w=1024, h=64):
    """横向扫描条：中间亮、两头淡出。运行时**从上往下（或反过来）匀速跑**。"""
    im = Image.new("RGBA", (w * SS, h * SS), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    cy = h * SS / 2
    d.line([0, cy, w * SS, cy], fill=INK + (255,), width=3 * SS)
    d.line([0, cy - 7 * SS, w * SS, cy - 7 * SS], fill=DIM + (140,), width=SS)
    d.line([0, cy + 7 * SS, w * SS, cy + 7 * SS], fill=DIM + (140,), width=SS)
    # 两头淡出：横向的 alpha 渐变，别让扫描条硬邦邦地怼在画面边上
    a = im.split()[3]
    px = a.load()
    fade = int(w * SS * 0.22)
    for x in range(fade):
        k = x / float(fade)
        for y in range(h * SS):
            px[x, y] = int(px[x, y] * k)
            px[w * SS - 1 - x, y] = int(px[w * SS - 1 - x, y] * k)
    im.putalpha(a)
    return save_rect(im, w, h, "scan_bar")


def bar_seg(w=256, h=32):
    """分段电平条（空的）。运行时按"信号强度"点亮前几格。"""
    im = Image.new("RGBA", (w * SS, h * SS), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    n, gap = 12, 4
    bw = (w - gap * (n - 1)) / float(n)
    for i in range(n):
        x0 = i * (bw + gap)
        d.rectangle([x0 * SS, 0, (x0 + bw) * SS, h * SS], outline=DIM,
                    width=2 * SS)
    return save_rect(im, w, h, "bar_seg")


def bar_fill(w=256, h=32):
    """上面那条的**实心版**，运行时按比例裁一段盖上去 = 点亮。"""
    im = Image.new("RGBA", (w * SS, h * SS), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    n, gap = 12, 4
    bw = (w - gap * (n - 1)) / float(n)
    for i in range(n):
        x0 = i * (bw + gap)
        d.rectangle([x0 * SS, 0, (x0 + bw) * SS, h * SS], fill=INK)
    return save_rect(im, w, h, "bar_fill")


def sig_bars(w=120, h=64, name="sig_on", solid=True):
    """5 格信号图标（用户令 2026-09-06：「5 格子信号 png 图标」）。

    左低右高的五根柱子 —— 手机信号那个符号，不用教。
    出两张：`sig_off` 是五个空框（底），`sig_on` 是五根实心（面）。
    运行时拿一个会裁剪的容器盖住 `sig_on`，露出前 N 根 = 现在还剩几格；
    颜色也在运行时染（1 格红 / 3 格黄），所以这里一律画成白的。

    **画成白的不是青的**：这两张要被 `modulate` 染成红 / 黄 / 青三种颜色，
    底色带青的话染出来的红是脏的。
    """
    n, gap = 5, 4
    bw = (w - gap * (n - 1)) / float(n)
    im = Image.new("RGBA", (w * SS, h * SS), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    for i in range(n):
        x0 = i * (bw + gap)
        # 高度从 34% 一路涨到 100%
        bh = h * (0.34 + 0.66 * i / float(n - 1))
        box = [x0 * SS, (h - bh) * SS, (x0 + bw) * SS, h * SS]
        if solid:
            d.rectangle(box, fill=(255, 255, 255, 255))
        else:
            d.rectangle(box, outline=(255, 255, 255, 255), width=2 * SS)
    return save_rect(im, w, h, name)


def target_box(px=192):
    """套在门/风口上的目标框：四个角 + 四条边的中点短线。运行时**开合呼吸**。"""
    im, d = canvas(px)
    m, arm = 20, 44
    for sx, x in ((1, m), (-1, px - m)):
        for sy, y in ((1, m), (-1, px - m)):
            d.line([x * SS, y * SS, (x + sx * arm) * SS, y * SS], fill=INK,
                   width=4 * SS)
            d.line([x * SS, y * SS, x * SS, (y + sy * arm) * SS], fill=INK,
                   width=4 * SS)
    c = px / 2
    for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
        p0 = (c + dx * (c - m), c + dy * (c - m))
        d.line([p0[0] * SS, p0[1] * SS,
                (p0[0] - dx * 14) * SS, (p0[1] - dy * 14) * SS],
               fill=DIM, width=3 * SS)
    return save(im, px, "target_box")


def warn_tri(px=128):
    """警示三角（**整套里唯一的琥珀**）。运行时按信号丢失闪。"""
    im, d = canvas(px)
    c, r = px / 2, px * 0.40
    pts = [(c, c - r), (c - r * 0.92, c + r * 0.72), (c + r * 0.92, c + r * 0.72)]
    d.polygon([(x * SS, y * SS) for x, y in pts], outline=WARN, width=4 * SS)
    d.line([c * SS, (c - r * 0.30) * SS, c * SS, (c + r * 0.22) * SS],
           fill=WARN, width=4 * SS)
    d.ellipse([(c - 3) * SS, (c + r * 0.38) * SS,
               (c + 3) * SS, (c + r * 0.38 + 6) * SS], fill=WARN)
    return save(im, px, "warn_tri")


def dial(px=256):
    """半圆刻度盘。运行时指针（代码画的一条线）在上面扫。"""
    im, d = canvas(px)
    r = px * 0.42
    box = (px / 2 - r, px / 2 - r, px / 2 + r, px / 2 + r)
    arc_ring(d, box, 200, 340, INK, 3)
    for i in range(15):
        a = math.radians(200 + i * 10)
        rr = r - (14 if i % 5 == 0 else 7)
        p0 = (px / 2 + math.cos(a) * rr, px / 2 + math.sin(a) * rr)
        p1 = (px / 2 + math.cos(a) * r, px / 2 + math.sin(a) * r)
        d.line([p0[0] * SS, p0[1] * SS, p1[0] * SS, p1[1] * SS],
               fill=(HOT if i % 5 == 0 else DIM), width=(3 if i % 5 == 0 else 2) * SS)
    return save(im, px, "dial")


def grid(px=512):
    """很淡的一层网格，垫在整块 HUD 底下 —— "这画面是被机器采样过的"。"""
    im, d = canvas(px)
    step = 32
    for i in range(0, px + 1, step):
        d.line([i * SS, 0, i * SS, px * SS], fill=DIM + (46,), width=SS)
        d.line([0, i * SS, px * SS, i * SS], fill=DIM + (46,), width=SS)
    return save(im, px, "grid")


def main():
    print("[dream_hud] ->", OUT)
    ring_outer()
    ring_inner()
    reticle()
    corner()
    scan_bar()
    bar_seg()
    bar_fill()
    sig_bars(name="sig_on", solid=True)
    sig_bars(name="sig_off", solid=False)
    target_box()
    warn_tri()
    dial()
    grid()
    print("[dream_hud] 13 件。一个字都没画（文字走 Label + tr，"
          "见 memory/ui-text-label-i18n）")


if __name__ == "__main__":
    main()
