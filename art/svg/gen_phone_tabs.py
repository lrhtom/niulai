# -*- coding: utf-8 -*-
"""
gen_phone_tabs.py —— 2F 屏幕**左边**那两条竖着的悬停条

产出到 2d/ui/button/：
    ptab_in_normal.png   ptab_in_hover.png     98x640    ->  牛来手机翻进来
    ptab_out_normal.png  ptab_out_hover.png    98x1280   <-  翻出去

## 跟值班室那三条什么关系

样子是同一套（gen_tabbar.py 的配色、渐变、唇线、人字箭头带），**摆法转了 90 度**：
值班室的平板从**下面**翻上来，条子贴屏幕底边、横着；2F 的手机从**左边**翻进来，
条子贴屏幕左边、竖着。

所以这里不另画一套，而是**先按横的画完再整体旋转 90 度**：

  · 画的时候「上圆角 + 下平边」，转完就是「右圆角 + 左平边」——
    平的那边正好贴住屏幕左沿，跟横条贴底沿是同一个道理。
  · 箭头画「朝上」，顺时针转完就朝右 = 手机往右滑进来；画「朝下」转完朝左。

顺时针转（rotate(-90)）不能写成逆时针，否则圆角和平边会跑到反面去。

## 为什么没有字

值班室那三条把 "RAISE MONITOR" 之类烤进了贴图 —— 那是立规矩之前的存量。
**界面文字一律 Label + 双语，不烤进贴图**（用户令），所以这两条只画箭头，
字由场景里的 Label 出（i18n key: PH_TAB_IN / PH_TAB_OUT）。

好处不只是能翻译：条子长度一改，烤进去的字就得重新排版，Label 不用管。

跑：python art/svg/gen_phone_tabs.py
"""

import os
import sys

from PIL import Image, ImageDraw, ImageFilter

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
# 配色和画法全部复用横条那份 —— 两套东西长得一样不是巧合，是必须
from gen_tabbar import BG_TOP, BG_BOT, EDGE, INK, SS, R, lerp, chevron

PROJ = r"D:/godot/project/exp"
OUT = os.path.join(PROJ, "2d", "ui", "button")

## 条子的**厚度**，跟值班室横条的高一致（98）。转 90 度之后它是宽。
T = 98

## 每条多长。视口 1600 高，比例照抄横条那套（raise 占 40%、lower 占 80%）：
##   in   640   手机收着的时候露出来，占左沿中间 40%
##   out  1280  手机举着的时候露出来，**故意留长**：这时候玩家只想赶紧收起来，
##              判定区越大越好，左沿也没别人跟它抢。
LEN = {"in": 640, "out": 1280}


def bar(kind, hover):
    """先画横的（长 L x 高 T，上圆角），最后顺时针转 90 度。"""
    L = LEN[kind]
    ink = tuple(min(255, int(c * 1.30)) for c in INK) if hover else INK
    edge = tuple(min(255, int(c * 1.70)) for c in EDGE) if hover else EDGE
    top = tuple(min(255, int(c * 1.55)) for c in BG_TOP) if hover else BG_TOP

    # ---- 底板：上圆角 + 竖向渐变。圆角矩形画到 T+R 那么高再截断，
    # 下半截的圆角就被切掉了 = 只有上面两个角是圆的。
    size = (L * SS, T * SS)
    mask = Image.new("L", size, 0)
    ImageDraw.Draw(mask).rounded_rectangle(
        [0, 0, L * SS - 1, (T + R) * SS], radius=R * SS, fill=255)
    grad = Image.new("RGBA", (1, T), (0, 0, 0, 0))
    for y in range(T):
        grad.putpixel((0, y), lerp(top, BG_BOT, y / float(T - 1)) + (255,))
    grad = grad.resize(size, Image.BILINEAR)
    big = Image.composite(grad, Image.new("RGBA", size, (0, 0, 0, 0)), mask)

    d = ImageDraw.Draw(big)
    d.rounded_rectangle([0, 0, L * SS - 1, (T + R) * SS], radius=R * SS,
                        outline=edge + (255,), width=2 * SS)

    # ---- 箭头带。没有字要绕开，所以从中间一路排到两头，越外越淡。
    # 「一对大的 + 一路小的」这个节奏跟横条一致，只是中间空出来的那块
    # 留给 Label，不再是烤死的标签。
    cy = T // 2
    up = kind == "in"
    for sx in (-1, 1):
        chevron(d, L / 2 + sx * 150, cy, 22, 11, 5, ink + (255,), up)
    x, k = 150 + 76, 0
    while x < L / 2 - 30:
        f = min(1.0, k / 9.0)
        col = lerp(ink, BG_BOT, f) + (255,)
        for sx in (-1, 1):
            chevron(d, L / 2 + sx * x, cy, 13, 7, 3, col, up)
        x += 62
        k += 1

    img = big.resize((L, T), Image.LANCZOS)
    if hover:
        img = Image.alpha_composite(img.filter(ImageFilter.GaussianBlur(5.0)), img)

    # ---- 顺时针 90 度：上圆角 -> 右圆角，下平边 -> 左平边（贴屏幕左沿）；
    # 箭头朝上 -> 朝右（手机往右滑进来），朝下 -> 朝左（滑出去）。
    return img.rotate(-90, expand=True)


if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    for kind in ("in", "out"):
        for hover in (False, True):
            f = "ptab_%s_%s.png" % (kind, "hover" if hover else "normal")
            im = bar(kind, hover)
            im.save(os.path.join(OUT, f))
            print("  %-24s %dx%d  %.1f KB"
                  % (f, im.size[0], im.size[1],
                     os.path.getsize(os.path.join(OUT, f)) / 1024.0))
    print("[gen_phone_tabs] 4 张 -> 2d/ui/button/")
    print()
    print("  floor2.tscn 里 f2_player 底下两个 TextureButton 的矩形")
    print("  （视口 2560x1600，相机局部坐标原点在正中，左沿 = -1280）：")
    for kind in ("in", "out"):
        print("      ptab_%-4s offset_left = -1280  offset_right = %-6d"
              "  offset_top = %-6d offset_bottom = %d"
              % (kind, -1280 + T, -LEN[kind] // 2, LEN[kind] // 2))
