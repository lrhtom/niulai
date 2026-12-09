"""
gen_font.py —— 把游戏里那套 5x7 点阵字导成 Godot 能直接用的字体

产出：
    2d/ui/font/term5x7.png    字形图集（白色实心，颜色靠 Label 的 modulate 给）
    2d/ui/font/term5x7.fnt    BMFont 文本格式，Godot 4 的字体导入器直接吃

## 为什么要这一步

全游戏的字到现在为止都是**烤进 PNG 里的**（gen_map.text 逐像素画）——
好处是跟画面语言完全一致，坏处是**在引擎里改不了**：想挪一个字、改一句话，
都要回 Python 重出整张图。

用户 2026-08-28：「主界面的字体引擎里面可以编辑的」。所以把同一套字模导成
真正的字体资源，之后 Label 就能用它 —— 在编辑器里所见即所得地改文案和位置，
而**字形跟烤出来的那批一模一样**（同一个 _F 表），两种画法混在一屏也看不出来。

## 尺寸

字模是 5x7，这里按 SCALE=8 放大栅格化，所以一个字符 40x56 像素。
Label 想要别的字号就在 Label 里设 font_size，Godot 会整数倍缩放 ——
**只用 8 的整数倍**（40 / 80 / 120…）才不会糊，因为点阵字没有抗锯齿余地。

字距跟 gen_map.text 保持一致：字宽 5 + 间隙 1 = 6 格，所以 xadvance = 6*SCALE。

跑：
    python art/svg/gen_font.py
"""

import os
import sys

from PIL import Image, ImageDraw

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from gen_map import _F                 # noqa: E402  唯一的字模来源

PROJ = r"D:/godot/project/exp"
OUT_DIR = os.path.join(PROJ, "2d", "ui", "font")
NAME = "term5x7"

SCALE = 8                              # 一格点阵 = 8x8 像素
CW, CH = 5 * SCALE, 7 * SCALE          # 字形 40x56
ADV = 6 * SCALE                        # 步进 = 字宽 5 + 间隙 1
COLS = 8                               # 图集列数


def main():
    chars = sorted(_F.keys())
    rows = (len(chars) + COLS - 1) // COLS
    W, H = COLS * CW, rows * CH
    img = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)

    lines = []
    for i, ch in enumerate(chars):
        gx, gy = (i % COLS) * CW, (i // COLS) * CH
        for ry, row in enumerate(_F[ch].split("/")):
            for cx in range(5):
                if row[cx] == "1":
                    d.rectangle([gx + cx * SCALE, gy + ry * SCALE,
                                 gx + cx * SCALE + SCALE - 1,
                                 gy + ry * SCALE + SCALE - 1],
                                fill=(255, 255, 255, 255))
        lines.append(
            "char id=%-5d x=%-4d y=%-4d width=%-4d height=%-4d xoffset=0 "
            "yoffset=0 xadvance=%-4d page=0 chnl=15"
            % (ord(ch), gx, gy, CW, CH, ADV))

    # 小写也映射到同一批字形 —— 这套字模只有大写，不加的话 Label 里打小写会
    # 全变成豆腐块。ASCII 小写直接复用对应大写的图集位置。
    for i, ch in enumerate(chars):
        if "A" <= ch <= "Z":
            gx, gy = (i % COLS) * CW, (i // COLS) * CH
            lines.append(
                "char id=%-5d x=%-4d y=%-4d width=%-4d height=%-4d xoffset=0 "
                "yoffset=0 xadvance=%-4d page=0 chnl=15"
                % (ord(ch.lower()), gx, gy, CW, CH, ADV))

    os.makedirs(OUT_DIR, exist_ok=True)
    png = os.path.join(OUT_DIR, NAME + ".png")
    img.save(png)

    fnt = os.path.join(OUT_DIR, NAME + ".fnt")
    head = [
        'info face="%s" size=%d bold=0 italic=0 charset="" unicode=1 '
        'stretchH=100 smooth=0 aa=1 padding=0,0,0,0 spacing=0,0' % (NAME, CH),
        # base = 基线到字顶的距离。点阵字没有下伸部，base 就等于字高，
        # 这样 Label 的垂直居中才不会莫名其妙偏一截。
        'common lineHeight=%d base=%d scaleW=%d scaleH=%d pages=1 packed=0'
        % (CH + SCALE, CH, W, H),
        'page id=0 file="%s.png"' % NAME,
        'chars count=%d' % len(lines),
    ]
    with open(fnt, "w", encoding="utf-8", newline="\n") as f:
        f.write("\n".join(head + lines) + "\n")

    print("[gen_font] %s  %dx%d  %d 个字形（含小写别名共 %d 条）"
          % (png, W, H, len(chars), len(lines)))
    print("           %s" % fnt)
    print("  Label 里设 font = res://2d/ui/font/%s.fnt；"
          "font_size **只用 %d 的整数倍**（%d / %d / %d…），"
          "别的倍数点阵会糊。" % (NAME, CH, CH, CH * 2, CH * 3))


if __name__ == "__main__":
    main()
