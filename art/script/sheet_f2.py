# -*- coding: utf-8 -*-
"""
sheet_f2.py —— 把 2F 渲出来的房间图拼成一张联系表，扔到桌面上看

    python art/script/sheet_f2.py

产出两样，都在桌面的 `2F建模/` 里（桌面路径现查注册表，见 desktop()）：

    _联系表.png       11 间屋拼成一张，每格带 id / 中文名 / 分区 / 亮度
    <id>_<名字>.png   每间屋的原图（1280x720），要放大看细节就点这个

**亮度那一行不是装饰**：这批图分三种配光（西翼冷白 / 东翼应急绿 / 中轴路灯橙），
东翼本来就该偏暗，但"偏暗"和"渲糊了一片黑"在缩略图上看着一样。
把均值和标准差印在格子上，一眼能分出来 —— 均值趋近 0 或者标准差极小
（画面没内容）都会被标红。
"""

import os
import shutil
import sys

import numpy as np
from PIL import Image, ImageDraw, ImageFont

HERE = os.path.dirname(os.path.abspath(__file__))
PROJ = os.path.dirname(os.path.dirname(HERE))
sys.path.insert(0, HERE)

SRC = os.path.join(PROJ, "art", "render", "f2")
CJK = os.path.join(PROJ, "2d", "ui", "font", "cjk.ttf")


def desktop():
    """真桌面在哪 —— **现查注册表，别写死 C:/Users/<name>/Desktop**。

    这台机器的桌面被挪到了 D 盘的 destop（拼错的，少个 k），
    C 盘那个 Desktop 只是个没人用的残留壳。写死的话图会扔进一个
    用户根本看不到的目录里，还以为脚本没跑。

    顺带一提：Godot 就装在那个目录下（Godot_v4.7.1-stable_win64.exe）
    —— 它本来就在桌面上，不是巧合。
    """
    try:
        import winreg
        sub = ("Software\\Microsoft\\Windows\\CurrentVersion"
               "\\Explorer\\User Shell Folders")
        with winreg.OpenKey(winreg.HKEY_CURRENT_USER, sub) as k:
            v, _ = winreg.QueryValueEx(k, "Desktop")
        return os.path.expandvars(v)
    except Exception as e:                       # noqa: BLE001
        print("  (读不到注册表里的桌面路径: %s，退回用户目录)" % e)
        return os.path.join(os.path.expanduser("~"), "Desktop")


DESK = os.path.join(desktop(), "2F建模")

COLS = 3
THUMB_W = 520
PAD, LABEL_H, TOP = 16, 52, 74
BG = (22, 24, 28)
INK = (214, 222, 228)
DIM = (128, 134, 142)
WARN = (216, 96, 84)
ZONE_COL = {"west": (150, 190, 235), "east": (140, 214, 160),
            "axis": (238, 190, 130)}

## 亮度红线。低于这两个数就是"这张图有问题"，不是"这张图暗"。
MEAN_MIN = 6.0        # 0..255。真·全黑
STD_MIN = 8.0         # 画面里没有任何结构（一整块纯色怼镜头）


def _rooms():
    """房间元数据从 floor2f_geom 现读 —— 名字和分区只有那一处出处。"""
    sys.path.insert(0, HERE)
    import floor2f_geom as G
    return G.ROOMS, G.__dict__.get("ORDER") or [
        "lobby", "hub", "rest", "offw", "mgr", "corw", "stw",
        "fix", "offe", "core", "ste"]


def main():
    rooms, order = _rooms()
    if not os.path.isdir(SRC):
        print("!! %s 还没有，agent 那边还没渲出来" % SRC)
        return 1
    os.makedirs(DESK, exist_ok=True)

    found = []
    for rid in order:
        p = os.path.join(SRC, rid + ".png")
        if os.path.isfile(p):
            found.append((rid, p))
    if not found:
        print("!! %s 里一张图都没有" % SRC)
        return 1

    f_id = ImageFont.truetype(CJK, 22)
    f_sub = ImageFont.truetype(CJK, 16)
    f_title = ImageFont.truetype(CJK, 30)

    cells = []
    for rid, p in found:
        im = Image.open(p).convert("RGB")
        g = np.asarray(im.convert("L"), dtype=np.float32)
        mean, std = float(g.mean()), float(g.std())
        bad = mean < MEAN_MIN or std < STD_MIN
        th = int(THUMB_W * im.size[1] / im.size[0])
        cells.append((rid, im.resize((THUMB_W, th), Image.LANCZOS),
                      mean, std, bad, im.size))
        # 原图也复制一份出去，要放大看就点它
        nm = rooms[rid][4].replace("/", "-").strip()
        shutil.copy2(p, os.path.join(DESK, "%s_%s.png" % (rid, nm)))

    tw = cells[0][1].size[0]
    th = cells[0][1].size[1]
    rows = (len(cells) + COLS - 1) // COLS
    W = COLS * tw + (COLS + 1) * PAD
    H = TOP + rows * (th + LABEL_H + PAD) + PAD
    sheet = Image.new("RGB", (W, H), BG)
    d = ImageDraw.Draw(sheet)
    d.text((PAD, 20), "2F 员工办公区 —— %d/11 间已建" % len(cells),
           font=f_title, fill=INK)

    nbad = 0
    for i, (rid, im, mean, std, bad, size) in enumerate(cells):
        cx = PAD + (i % COLS) * (tw + PAD)
        cy = TOP + (i // COLS) * (th + LABEL_H + PAD)
        sheet.paste(im, (cx, cy))
        zone = rooms[rid][6]
        d.rectangle([cx, cy, cx + tw - 1, cy + th - 1],
                    outline=WARN if bad else ZONE_COL[zone], width=2)
        d.text((cx + 2, cy + th + 6),
               "%s  %s" % (rid, rooms[rid][4]), font=f_id, fill=INK)
        note = "%s   %dx%d   亮度 %.1f  对比 %.1f" % (
            {"west": "西翼 冷白", "east": "东翼 应急绿",
             "axis": "中轴 路灯橙"}[zone], size[0], size[1], mean, std)
        if bad:
            note += "   <-- 太黑/没内容"
            nbad += 1
        d.text((cx + 2, cy + th + 32), note, font=f_sub,
               fill=WARN if bad else DIM)

    out = os.path.join(DESK, "_联系表.png")
    sheet.save(out)
    print("桌面 -> %s  (%dx%d)" % (out, W, H))
    print("     另外 %d 张原图也复制过去了" % len(cells))
    miss = [r for r in order if r not in {c[0] for c in cells}]
    if miss:
        print("     还缺：%s" % " ".join(miss))
    if nbad:
        print("     !! %d 张亮度不对劲，联系表上标红了" % nbad)
    return 0


if __name__ == "__main__":
    sys.exit(main())
