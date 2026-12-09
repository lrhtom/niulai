# -*- coding: utf-8 -*-
"""
gen_f2_arrow.py —— 2F 门口那个「走过去」箭头

产出：
    2d/f2/arrow.png          96x96   常态
    2d/f2/arrow_hover.png    96x96   鼠标压上去

## 尺寸按什么定

箭头挂在 `bg`（全景 Sprite2D，scale=2）底下，所以贴图按**全景 1x 像素**做，
屏幕上会是两倍。屏幕横向 2560 px 看 160 度 = 16 px/度，96x2=192 px 约 12 度 ——
门在画面里一般占 20~60 度，箭头压在门中间不至于糊住整扇门，又一眼看得见。

## 为什么是"悬空的一块牌子"而不是画在地上的脚印

全景是**一张图**，没有深度也没有地面法线，脚印那种贴地的东西一旦位置不在
正下方就会立刻穿帮。悬空的 HUD 牌子不假装自己在三维空间里，怎么摆都成立。

配色跟值班室那套青蓝同源（gen_tabbar / gen_ctl_panel），
见 memory/art-style-night-campus.md。

跑：python art/svg/gen_f2_arrow.py
"""

import os
import sys

from PIL import Image, ImageDraw, ImageFilter

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from gen_tabbar import EDGE, INK, BG_TOP

PROJ = r"D:/godot/project/exp"
OUT = os.path.join(PROJ, "2d", "f2", "arrow.png")

S = 96                  # 成品边长
SS = 4                  # 超采样
R = 14                  # 圆角


def bar(hover):
    n = S * SS
    img = Image.new("RGBA", (n, n), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    # 悬停档：边框和箭头提亮、底板加深。**只调这三个数**，形状一个不动 ——
    # 形状一变，鼠标扫过去牌子会"跳"一下，读作画面出错而不是可以点。
    edge = tuple(min(255, int(c * 1.75)) for c in EDGE) if hover else EDGE
    ink = tuple(min(255, int(c * 1.35)) for c in INK) if hover else INK
    plate = 205 if hover else 150

    # ---- 底板。**半透明**：它压在房间画面上，实心的会把门口整块挖掉，
    # 玩家就看不出门后面是亮是黑了 —— 而那恰恰是这一层楼唯一的氛围信息。
    pad = 6 * SS
    d.rounded_rectangle([pad, pad, n - pad, n - pad], radius=R * SS,
                        fill=BG_TOP + (plate,), outline=edge + (255,), width=2 * SS)

    # ---- 朝上的人字箭头。**朝上 = 往里走**，是点击式漫游的通用读法；
    # 不用"朝门的方向"是因为门可能在画面任何一侧，箭头指来指去反而乱。
    #
    # **箭头往上让**：牌子下半截要留给房间编号那行字（player_marker 用 Label 画，
    # 字号 28 x bg 缩放 2 = 56 = 点阵字原生档，占纹理上 56..86 那一段）。
    # 箭头原来居中，字画上去正好压在下面那道人字上。
    cx, cy = n / 2.0, n / 2.0
    for k, (dy, a) in enumerate([(-26 * SS, 255), (-12 * SS, 130)]):
        d.line([(cx - 20 * SS, cy + dy + 12 * SS),
                (cx, cy + dy - 6 * SS),
                (cx + 20 * SS, cy + dy + 12 * SS)],
               fill=ink + (a,), width=5 * SS, joint="curve")

    img = img.resize((S, S), Image.LANCZOS)
    # 外面透一点辉光：压在深色房间图上，纯线稿边缘会被背景吃掉
    img = Image.alpha_composite(
        img.filter(ImageFilter.GaussianBlur(5.0 if hover else 3.0)), img)
    return img


def main():
    os.makedirs(os.path.dirname(OUT), exist_ok=True)
    for hover in (False, True):
        f = OUT.replace(".png", "_hover.png") if hover else OUT
        im = bar(hover)
        im.save(f)
        print("  %-24s %dx%d  %.1f KB"
               % (os.path.basename(f), S, S, os.path.getsize(f) / 1024.0))


if __name__ == "__main__":
    main()
