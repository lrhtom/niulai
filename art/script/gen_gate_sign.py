# -*- coding: utf-8 -*-
"""
gen_gate_sign.py —— 牛来公司门口那几块**招牌贴图**（PIL，不进 Blender）

    python art/script/gen_gate_sign.py

产出到 `art/render/gate/`，由 `build_gate.py` 当自发光材质贴到墙上：

    sign_main.png   雨篷上方那条主招牌  「牛来科技」+ NIULAI TECHNOLOGY
    sign_door.png   玻璃门旁边的小铭牌  楼号 + 24 小时安保
    sign_notice.png 门口立牌            夜间出入须知

## 为什么用点阵字，而且是**故意**的

界面那套 `2d/ui/font/cjk.ttf` 是 12px 的 fusion-pixel。把它放到几百像素高，
每个像素会变成一个实心方块 —— 这**正好就是 LED 点阵招牌**长的样子，
中国的写字楼门头几乎全是这种。所以这里不但不该换成平滑的黑体，
点阵才是对的：它同时解决了三件事

    1. 招牌的材质语言（灯箱 / 点阵管）自洽，不用另做发光贴图
    2. 跟游戏界面用的是**同一套字**，门口和菜单是一个世界
    3. 字体是项目自带的开源字（fusion-pixel，SIL OFL），不引外部字体

**渲染方式**：先用小字号把字画在小画布上（一个字模像素 = 一个点），
再用 NEAREST 整数倍放大 —— 直接按大字号 `truetype()` 会让 FreeType
去做灰度抗锯齿，点阵就糊成一团灰边，那就前功尽弃了。

## 招牌上是**中英双语**，两种语言下都不用换图

memory/ui-text-label-i18n 那条管的是**界面文字**（菜单、提示、HUD）——
那些必须是 Label + tr()。招牌是**世界里的实物**，跟 build_beginning_floor
里那条「计算机学会」横幅同一类，本来就该烤进渲染图。
写成「牛来科技 / NIULAI TECHNOLOGY」上下两行，中英玩家看到的是同一块牌子。

**公司全名：牛来科技有限公司**（用户令 2026-09-08）。门头挂简称、
门边铭牌印全称，理由见 `sign_main()`。
"""

import os

from PIL import Image, ImageDraw, ImageFont

HERE = os.path.dirname(os.path.abspath(__file__))
PROJ = os.path.abspath(os.path.join(HERE, "..", ".."))
OUT = os.path.join(PROJ, "art", "render", "gate")

## 界面用的那套 12px 点阵中文字。招牌跟菜单必须是同一套字（见文件头）。
FONT_CJK = os.path.join(PROJ, "2d", "ui", "font", "cjk.ttf")
## 拉丁那行用同一族的等宽 latin，字形风格才对得上
FONT_LAT = os.path.join(
    PROJ, "art", "lib", "font",
    "fusion-pixel-font-12px-monospaced-v2026.08.11",
    "fusion-pixel-12px-monospaced-latin.ttf")

## 字模原生像素高。**必须是 12** —— fusion-pixel 是 12px 网格的点阵字，
## 填别的数会让 FreeType 缩放字模、点阵立刻糊掉（见文件头）。
NATIVE = 12

## 导视青蓝（`_kit.PALETTE_UNI["accent"]` 的 sRGB 版）。招牌亮的就是这个色 ——
## 全作导视统一用它，门口这块是玩家看到的第一块，更不能换色。
C_ACCENT = (60, 190, 215)
## 灯箱底板：近黑，不是纯黑 —— 纯黑在 AgX 下会和夜空糊成一片
C_PLATE = (10, 12, 14)
C_WHITE = (222, 230, 236)
C_DIM = (120, 132, 140)


def _dot_text(text, font_path, dots, color, pad=1):
    """把一行字画成**点阵**：先按原生 12px 画，再整数倍 NEAREST 放大。

    `dots` = 一个字模像素放大成几个真实像素。返回 RGBA 图。
    """
    f = ImageFont.truetype(font_path, NATIVE)
    # 先量尺寸。textbbox 给的是 (l, t, r, b)，左上可能是负的，要减掉。
    probe = Image.new("RGBA", (8, 8))
    box = ImageDraw.Draw(probe).textbbox((0, 0), text, font=f)
    w = max(1, box[2] - box[0]) + pad * 2
    h = max(1, box[3] - box[1]) + pad * 2
    small = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    ImageDraw.Draw(small).text((pad - box[0], pad - box[1]), text,
                               font=f, fill=color + (255,))
    # **NEAREST**：换成默认的双线性就会把点阵糊成灰边，白做（见文件头）
    return small.resize((w * dots, h * dots), Image.NEAREST)


def _plate(w, h, radius=0):
    img = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    if radius > 0:
        d.rounded_rectangle([0, 0, w - 1, h - 1], radius, fill=C_PLATE + (255,))
    else:
        d.rectangle([0, 0, w - 1, h - 1], fill=C_PLATE + (255,))
    return img


def _paste_center(dst, src, cy, cx=None):
    x = (dst.width - src.width) // 2 if cx is None else cx - src.width // 2
    dst.alpha_composite(src, (x, cy - src.height // 2))


def sign_main(path):
    """雨篷上方那条主招牌。灯箱底板 + 点阵「牛来科技」+ 下面一行 NIULAI。

    ## 版面是按「字要撑满板子」定的，别照抄常见的 8:1 门头比例

    第一版 2048x256（8:1）+ 两个字「牛来」，字只占了宽度的 13%，
    整块板子看着是一条黑带子中间浮着两个小字 —— 远看根本认不出是招牌
    （memory/props-must-be-recognizable：认得出才算做完）。
    两个汉字**撑不满** 8:1 的板子，这是算术问题不是字号问题。

    改法两条一起上：门头用公司**简称的四个字**（牛来科技），
    板子收到 896x288（约 3:1）。现在中文那行占宽度 70%、拉丁行 64%，
    两端各留 15% —— 这才是灯箱该有的样子。

    **全称「牛来科技有限公司」不上门头**（用户令 2026-09-08 给的公司名）。
    八个字塞进 3:1 的板子，每个字只剩三十几像素高，点阵直接糊成一排麻点。
    真实的写字楼门头也是这个规矩：门头挂简称，全称印在门边那块铭牌上
    —— 所以全称在 `sign_door()` 里，一个字不少。
    """
    W, H = 896, 288
    img = _plate(W, H)
    cn = _dot_text("牛来科技", FONT_CJK, dots=13, color=C_ACCENT)
    en = _dot_text("NIULAI TECHNOLOGY", FONT_LAT, dots=6, color=C_WHITE)
    # 中文那行压在偏上，拉丁那行贴着它下面 —— 门头招牌的常规排法
    _paste_center(img, cn, cy=int(H * 0.40))
    _paste_center(img, en, cy=int(H * 0.78))
    # 灯箱两端的固定件，让它看着是**挂在墙上的一块板**不是贴上去的图
    d = ImageDraw.Draw(img)
    for x in (18, W - 19):
        d.line([(x, 12), (x, H - 13)], fill=C_DIM + (255,), width=3)
    img.save(path)
    return img.size


def sign_door(path):
    """玻璃门旁那块小铭牌：楼号 + 一行英文。冷白，不发光。"""
    W, H = 512, 640
    img = _plate(W, H, radius=10)
    rows = [
        (_dot_text("牛来科技", FONT_CJK, dots=6, color=C_WHITE), 0.12),
        (_dot_text("有限公司", FONT_CJK, dots=6, color=C_WHITE), 0.23),
        (_dot_text("NIULAI TECHNOLOGY CO LTD", FONT_LAT, dots=2,
                   color=C_DIM), 0.34),
        (_dot_text("B1 - 6F", FONT_LAT, dots=5, color=C_ACCENT), 0.57),
        (_dot_text("24H  SECURITY", FONT_LAT, dots=3, color=C_DIM), 0.72),
        (_dot_text("夜间由值班室登记", FONT_CJK, dots=3, color=C_DIM), 0.85),
    ]
    for im, fy in rows:
        _paste_center(img, im, cy=int(H * fy))
    d = ImageDraw.Draw(img)
    d.line([(60, int(H * 0.47)), (W - 60, int(H * 0.47))],
           fill=C_DIM + (255,), width=2)
    img.save(path)
    return img.size


def sign_notice(path):
    """门口那块立牌 —— 夜间出入须知。字小、灰，只为让门口不空。"""
    W, H = 512, 700
    img = _plate(W, H, radius=8)
    _paste_center(img, _dot_text("夜间出入须知", FONT_CJK, dots=4,
                                 color=C_ACCENT), cy=70)
    lines = ["一 刷卡进入 请勿尾随", "二 22:00 后大门落锁",
             "三 访客登记后由保安带入", "四 请勿在门厅停留", "五 有事找值班室"]
    y = 190
    for s in lines:
        im = _dot_text(s, FONT_CJK, dots=3, color=C_WHITE)
        img.alpha_composite(im, (46, y))
        y += im.height + 46
    img.save(path)
    return img.size


def main():
    os.makedirs(OUT, exist_ok=True)
    for fn, nm in ((sign_main, "sign_main"), (sign_door, "sign_door"),
                   (sign_notice, "sign_notice")):
        p = os.path.join(OUT, nm + ".png")
        print("[gate-sign] %-12s %s" % (nm, fn(p)), "->", p)


if __name__ == "__main__":
    main()
