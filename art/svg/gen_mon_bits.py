# -*- coding: utf-8 -*-
"""gen_mon_bits.py —— 监控屏上那几关要用的小图

    python art/svg/gen_mon_bits.py

    2d/f3/card_x.svg / .png       128x128   数据准备那关，牌左上角的「丢掉」
    2d/f3/mon_tab_off.svg / .png  420x90    监控三个 tab 的底板（没选中）
    2d/f3/mon_tab_on.svg / .png   420x90    同上（选中）

## tab 底板为什么要自己画一张

工程里现成的 `2d/ui/button/tab_on.png` 上**烤着 "CAMERAS" 四个字母** ——
那是值班室监控专用的。拿来当这三个 tab 的底板，我的 Label 会跟那行烤死的字
叠在一起（实测：「任务描述」压在 "CAMERAS" 上，两层字糊成一团）。
而且烤字本身就违反「界面文字一律 Label + 双语」那条死命令。
所以这儿出一对**纯底板**，字全交给 Label。

## 为什么这个 × 是图不是 Label

工程的死命令是界面文字走 Label + 双语（memory/ui-text-label-i18n）。
但这个 × **不是文字**，是个图标 —— 它在两种语言下长得一模一样、
没有可翻译的内容，做成 Label 反而要给它挑一个能画出「×」的字体
（term5x7 的 69 个字形里没有 ×，会出豆腐块）。

## 为什么带一圈深色描边

牌面是玩具头像，颜色什么都有。纯红的 × 压在浅色毛上会糊掉，
外面套一圈近黑的环，放哪张牌上都读得出来。
"""

import io
import os

import resvg_py
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
PROJ = os.path.dirname(os.path.dirname(HERE))
OUT = os.path.join(PROJ, "2d", "f3")

PX = 128
C = PX / 2.0

RED = "#d8403c"
RIM = "#1a0e0d"
INK = "#ffe4e0"


def card_x():
    a = 30.0                       # 叉的半长
    w = 15.0                       # 笔画宽
    return (
        '<svg xmlns="http://www.w3.org/2000/svg" width="%d" height="%d" '
        'viewBox="0 0 %d %d">' % (PX, PX, PX, PX)
        + '<circle cx="%g" cy="%g" r="56" fill="%s"/>' % (C, C, RIM)
        + '<circle cx="%g" cy="%g" r="48" fill="%s"/>' % (C, C, RED)
        + '<line x1="%g" y1="%g" x2="%g" y2="%g" stroke="%s" '
          'stroke-width="%g" stroke-linecap="round"/>'
          % (C - a, C - a, C + a, C + a, INK, w)
        + '<line x1="%g" y1="%g" x2="%g" y2="%g" stroke="%s" '
          'stroke-width="%g" stroke-linecap="round"/>'
          % (C + a, C - a, C - a, C + a, INK, w)
        + "</svg>"
    )


TAB_W, TAB_H = 420, 90
TEAL = "#123036"
TEAL_ON = "#1c4b52"
EDGE = "#2c6068"
EDGE_ON = "#e8a85c"


def tab(on):
    """一块 tab 底板。选中的那块底色更亮、顶边压一条琥珀。"""
    r = 10
    body = TEAL_ON if on else TEAL
    edge = EDGE_ON if on else EDGE
    return (
        '<svg xmlns="http://www.w3.org/2000/svg" width="%d" height="%d" '
        'viewBox="0 0 %d %d">' % (TAB_W, TAB_H, TAB_W, TAB_H)
        + '<rect x="2" y="2" width="%d" height="%d" rx="%d" fill="%s" '
          'stroke="%s" stroke-width="3"/>'
          % (TAB_W - 4, TAB_H - 4, r, body, edge)
        # 顶边那一条：选中时是实的琥珀，没选中时是暗青的细线
        + '<rect x="%d" y="2" width="%d" height="%d" rx="2" fill="%s"/>'
          % (18, TAB_W - 36, 6 if on else 3, edge)
        + "</svg>"
    )


def main():
    os.makedirs(OUT, exist_ok=True)
    for nm, svg in (("card_x", card_x()), ("mon_tab_off", tab(False)),
                    ("mon_tab_on", tab(True))):
        base = os.path.join(OUT, nm)
        with io.open(base + ".svg", "w", encoding="utf-8", newline="\n") as f:
            f.write(svg)
        w, h = (PX, PX) if nm == "card_x" else (TAB_W, TAB_H)
        raw = resvg_py.svg_to_bytes(svg_string=svg, width=w, height=h)
        if isinstance(raw, list):
            raw = bytes(raw)
        img = Image.open(io.BytesIO(raw)).convert("RGBA")
        if img.size != (w, h):
            img = img.resize((w, h), Image.LANCZOS)
        bb = img.split()[3].getbbox()
        if bb is None:
            raise SystemExit("%s 渲出来是全透明的" % nm)
        img.save(base + ".png")
        print("  %-16s %dx%d  不透明区 %s  %.1f KB"
              % (nm + ".png", w, h, bb,
                 os.path.getsize(base + ".png") / 1024.0))


if __name__ == "__main__":
    main()
