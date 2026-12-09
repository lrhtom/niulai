# -*- coding: utf-8 -*-
"""
gen_dlg_button.py —— 2F 弹框上那两颗按钮的底板（是 / 否）

产出到 2d/ui/button/：
    dlg_normal.png   371x130
    dlg_hover.png    371x130

## 为什么不用现成的 generic_normal.png

那张是**监控页的选台按钮**（_gen_horror_assets.py 里叫 cam_btn），
上面**烤着 "CAM 00" 四个字**。拿它当通用按钮用，弹框上就会出现
「CAM 00 开始」这种鬼东西 —— 2026-09-01 第一版真这么渲出来过。

顺带说清楚：那张图违反「界面文字一律 Label + 双语，绝不烤进贴图」
（用户令，见 memory/ui-text-label-i18n），是立规矩之前的存量。
所以这一版**只画板子，一个字都不画**，字全部由场景里的 Label 出
（i18n key: F2_ASK_YES / F2_ASK_NO）。

## 尺寸为什么钉死 371x130

就是它在屏幕上的实际大小 —— 场景里 `f2_player/gate/box/panel/yes|no`
的框正好这么大。**按 1:1 出图，引擎一个像素都不用缩**，边框才是干净的一像素。
（371 : 130 也正好是 dialog_panel 那块底板 820x300 的按钮位比例。）

改框大小的话这两个数要跟着改，否则 Godot 会拉伸，圆角和边线跟着糊。

## 配色

跟屏幕上别的东西同一套（gen_tabbar 的 BG/EDGE/INK，也就是门灯面板那套青蓝）：
底是上浅下深的竖向渐变，一圈青蓝描边，顶上一道亮唇线。
hover 就是把描边和唇线提亮 —— **不改形状**，鼠标移上去不该有位移感。

跑：python art/svg/gen_dlg_button.py
"""

import os
import sys

from PIL import Image, ImageDraw

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
# 配色复用横条那份 —— 屏幕上所有"可以点的东西"长成一家人不是巧合
from gen_tabbar import BG_TOP, BG_BOT, EDGE, INK, SS, lerp

PROJ = r"D:/godot/project/exp"
OUT = os.path.join(PROJ, "2d", "ui", "button")

W, H = 371, 130
## 圆角。比横条那档(12)大一点 —— 这颗按钮本身就大三倍，用同样的半径会显得方。
R = 16
## 描边粗细（成品像素）。
LINE = 3


def plate(hover):
    """一颗按钮：竖向渐变 + 一圈描边 + 顶部唇线。SS 倍超采样后缩回去。"""
    w, h, r = W * SS, H * SS, R * SS
    im = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)

    # 底：上浅下深。**渐变要画在圆角矩形里**，先铺满再拿蒙版抠，
    # 否则四个角会留下方方的一块底色。
    grad = Image.new("RGBA", (w, h))
    gd = ImageDraw.Draw(grad)
    for y in range(h):
        # lerp 收的是整个颜色（三元组），不是逐通道 —— 见 gen_tabbar.lerp
        gd.line([(0, y), (w, y)],
                fill=lerp(BG_TOP, BG_BOT, y / float(h - 1)) + (255,))
    mask = Image.new("L", (w, h), 0)
    ImageDraw.Draw(mask).rounded_rectangle([0, 0, w - 1, h - 1], r, fill=255)
    im.paste(grad, (0, 0), mask)

    edge = tuple(min(255, int(c * 1.75)) for c in EDGE) if hover else EDGE
    ink = tuple(min(255, int(c * 1.25)) for c in INK) if hover else INK
    lw = LINE * SS
    d.rounded_rectangle([lw // 2, lw // 2, w - 1 - lw // 2, h - 1 - lw // 2],
                        r, outline=edge + (255,), width=lw)
    # 顶部唇线：**只有上边一道**，让板子看起来是被上方那盏灯照着的。
    # 四边都描的话像个贴纸，一道就成了有厚度的面板。
    pad = r
    d.line([(pad, lw + SS * 2), (w - pad, lw + SS * 2)],
           fill=ink + (70 if not hover else 110,), width=max(1, SS))
    return im.resize((W, H), Image.LANCZOS)


def main():
    if not os.path.isdir(OUT):
        raise SystemExit("没有 %s" % OUT)
    for hover in (False, True):
        p = os.path.join(OUT, "dlg_%s.png" % ("hover" if hover else "normal"))
        plate(hover).save(p)
        print("wrote %s  %dx%d" % (p, W, H))


if __name__ == "__main__":
    main()
