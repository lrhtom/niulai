"""
gen_you_win.py —— 撑到 6 点的通关屏

产出：
    2d/screen/you_win.png    2560x1600，视口原尺寸，静态部分全烤进去

**按钮不在这儿生成** —— 直接复用 gen_gameover.py 出的
`2d/ui/button/go_menu_{normal,hover}.png`。两屏那颗按钮文案（MAIN MENU）和
行为（回主菜单）完全一样，各生成一份只会多一套要同步维护的资源。

版面刻意跟结算屏**逐行对齐**（TITLE_Y / ROW_Y / KV_Y / BTN_Y 全部沿用
gen_gameover 的常量），所以 you_win_demo.tscn 里那几个 Sprite2D 的坐标可以跟
game_over.tscn 一模一样 —— 同一套安防终端，只是这次开的是"当班完成"而不是
"当班中止"。

跟结算屏的区别只有三处：
  1. 标题辉光是**绿的**不是琥珀 —— 这栋楼里绿色一直是"安全/出口"的意思
     （走廊那些 exit sign 就是绿的），红琥珀是告警。
  2. 多一行祝贺。
  3. 键值行报的是"无接触记录"。

动态部分（第几夜、几点收工）不烤进去，由 you_win_demo.tscn 的 Sprite2D 摆，
用的还是 ui/hud/night_*.png + seg_strip.png。

跑：python art/svg/gen_you_win.py
"""

import os
import sys

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from gen_map import text
import gen_gameover as G

PROJ = r"D:/godot/project/exp"
OUT = os.path.join(PROJ, "2d", "screen", "you_win.png")
W, H = G.W, G.H

# 绿色只在这一屏出现：通关 = 安全。别的屏一律琥珀/青蓝/红。
GREEN = (116, 198, 132)
GREEN_DIM = (74, 132, 88)

CONGRATS_Y = 566                      # 夹在副标题(492)和读数行(660)之间


def main():
    img = G.bg()

    # ---- 标题 + 绿色辉光
    glow = Image.new("RGB", (W, H), (0, 0, 0))
    gd = ImageDraw.Draw(glow)
    text(gd, "SHIFT COMPLETE", W / 2, G.TITLE_Y, px=13, col=GREEN,
         anchor="center")
    img = Image.fromarray(np.clip(
        np.asarray(img, dtype=np.float32)
        + np.asarray(glow.filter(ImageFilter.GaussianBlur(16)),
                     dtype=np.float32) * 0.55, 0, 255).astype(np.uint8), "RGB")

    d = ImageDraw.Draw(img)
    G.frame(d)
    text(d, "SHIFT COMPLETE", W / 2, G.TITLE_Y, px=13, col=GREEN,
         anchor="center")

    d.line([(G.COL_K - 130, G.RULE1_Y), (W - G.COL_K + 130, G.RULE1_Y)],
           fill=G.HAIR)
    text(d, "SHIFT LOG - SECURITY LODGE B1.001", W / 2, G.SUB_Y, px=4,
         col=G.DIM, anchor="center")

    # ---- 祝贺
    text(d, "CONGRATULATIONS - YOU MADE IT TO 6 AM", W / 2, CONGRATS_Y, px=6,
         col=G.INK, anchor="center")

    # ---- 键值两行（静态）
    for i, (k, v, col) in enumerate((
            ("STATUS", "WATCH COMPLETE - RELIEF ARRIVED", GREEN),
            ("CONTACT", "NONE RECORDED", G.INK))):
        y = G.KV_Y + i * G.KV_STEP
        text(d, k, G.COL_K, y, px=5, col=G.KEY)
        text(d, v, G.COL_V, y, px=5, col=col)

    d.line([(G.COL_K - 130, G.RULE2_Y), (W - G.COL_K + 130, G.RULE2_Y)],
           fill=G.HAIR)
    text(d, "CLICK TO RETURN TO MAIN MENU", W / 2, G.HINT_Y, px=3,
         col=G.DIM, anchor="center")

    os.makedirs(os.path.dirname(OUT), exist_ok=True)
    img.save(OUT)

    # 槽位跟结算屏完全一致，照抄 game_over.tscn 即可
    dx = 118
    x0 = G.COL_V + 54
    slots = {
        "night": (G.COL_K + 150, G.ROW_Y + 55),
        "h10": (x0, G.ROW_Y + 52),
        "h01": (x0 + dx, G.ROW_Y + 52),
        "colon": (x0 + dx * 2 - 12, G.ROW_Y + 52),
        "m10": (x0 + dx * 2 + 94, G.ROW_Y + 52),
        "m01": (x0 + dx * 3 + 94, G.ROW_Y + 52),
        "am": (x0 + dx * 4 + 128, G.ROW_Y + 52),
        "menu": (W / 2, G.BTN_Y + G.BTN_H / 2),
    }
    print("[gen_you_win] %s  %dx%d  %.0f KB"
          % (OUT, W, H, os.path.getsize(OUT) / 1024))
    print("  槽位（跟 game_over.tscn 完全一致）：")
    for k, v in slots.items():
        print("    %-6s %s" % (k, tuple(int(c) for c in v)))
    print("  按钮复用 2d/ui/button/go_menu_{normal,hover}.png")
    return slots


if __name__ == "__main__":
    main()
