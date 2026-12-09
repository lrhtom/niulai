# -*- coding: utf-8 -*-
"""
sheet_f2_eye.py —— 把 2F 的人眼全景标上门，扔到桌面

    python art/script/sheet_f2_eye.py

读 `art/render/f2_eye/` 里的全景和 `_doors.json`（Blender 那边渲的时候
顺手把每扇门的画面坐标算好存下来的 —— Blender 里没有 PIL，画不了标注）。

出到桌面 `2F人眼全景/`：

    <id>_<名字>.png        原图，2880x960 的 360 度全景
    <id>_<名字>_标门.png    同一张，但每扇门画了框和引线
    _总览.png              全部竖着叠一列，一眼看完

## 标注是干什么用的

要求是「拍摄角度要包括**全部的门**，包括人身后的」。全景横向 360 度，
几何上必然全包括 —— 但**光说没用**，得能指着图说"这就是那扇，那就是那扇"。
所以每扇门标一个框 + 通向哪间屋。射线被挡住的门标红。

画面正中 x=1440 是相机正前方（+Y，也就是平面图的北）；
**x=0 和 x=2880 那两条边是正后方**，同一扇门被切成两半是正常的，
标注会自动把它画成两段。
"""

import json
import os
import sys

from PIL import Image, ImageDraw, ImageFont

HERE = os.path.dirname(os.path.abspath(__file__))
PROJ = os.path.dirname(os.path.dirname(HERE))
sys.path.insert(0, HERE)

SRC = os.path.join(PROJ, "art", "render", "f2_eye")
CJK = os.path.join(PROJ, "2d", "ui", "font", "cjk.ttf")

OK_COL = (120, 235, 170)      # 门洞是通的
SHUT_COL = (250, 200, 110)    # 门关着 —— 看得见，但过不去
BAD_COL = (240, 96, 84)       # 真被家具挡住了
INK = (240, 244, 248)
SHADOW = (0, 0, 0)

## 门框画多大：净宽（米）按每度 8 px 换算成像素，需要距离。
## 距离在 _doors.json 里，角宽 = 2*atan(w/2/dist)。
PX_PER_DEG = 2880.0 / 360.0


def desktop():
    """真桌面在哪 —— 现查注册表。这台机器的桌面在 D 盘（见 sheet_f2.py）。"""
    try:
        import winreg
        sub = ("Software\\Microsoft\\Windows\\CurrentVersion"
               "\\Explorer\\User Shell Folders")
        with winreg.OpenKey(winreg.HKEY_CURRENT_USER, sub) as k:
            v, _ = winreg.QueryValueEx(k, "Desktop")
        return os.path.expandvars(v)
    except Exception as e:                       # noqa: BLE001
        print("  (读不到注册表: %s)" % e)
        return os.path.join(os.path.expanduser("~"), "Desktop")


DESK = os.path.join(desktop(), "2F人眼全景")


def _txt(d, xy, s, f, col):
    """带一圈黑描边的字 —— 全景里明暗差别很大，纯色字总有地方看不见。"""
    x, y = xy
    for dx, dy in ((-2, 0), (2, 0), (0, -2), (0, 2)):
        d.text((x + dx, y + dy), s, font=f, fill=SHADOW)
    d.text(xy, s, font=f, fill=col)


def mark(im, marks, rooms):
    """在全景上把每扇门框出来。**跨接缝的门画成两段** —— 360 度的图
    左右边是连着的，一扇正后方的门会被切开，只画一半会看着像漏了一扇。"""
    im = im.convert("RGB")
    d = ImageDraw.Draw(im)
    W, H = im.size
    f = ImageFont.truetype(CJK, 30)
    # **标签要错行**：两扇门在画面里挨着的时候（西廊的经理办公室和中央路口
    # 就差 140 px），两条标签会叠成一团谁也看不清。按 x 排序，跟前一条离得
    # 太近就往上再抬一行。
    marks = sorted(marks, key=lambda m: m["x"])
    prev_x, tier = -1e9, 0
    for m in marks:
        # 三态：通的（绿）/ 关着的（琥珀）/ 被挡的（红）。
        # **"关着"不是问题** —— 门在画面里看得见，只是门板挡住了射线。
        # 第一版没分这一层，六扇关着的门全被标成红的，看着像六个 bug。
        col = BAD_COL if not m["ok"] else (
            SHUT_COL if m.get("shut") else OK_COL)
        # 门的角宽 -> 像素宽
        import math
        half = math.degrees(math.atan2(m["w"] / 2.0,
                                       max(m["dist"], 0.3))) * PX_PER_DEG
        hh = H * 0.22
        cx, cy = m["x"], m["y"]
        tier = (tier + 1) % 3 if cx - prev_x < 420 else 0
        prev_x = cx
        for off in (-W, 0, W):                  # 接缝两侧各画一遍
            x0, x1 = cx + off - half, cx + off + half
            if x1 < -20 or x0 > W + 20:
                continue
            d.rectangle([x0, cy - hh, x1, cy + hh], outline=col, width=5)
            lab = "-> %s" % rooms.get(m["other"], m["other"])
            if not m["ok"]:
                lab += "（被挡）"
            elif m.get("shut"):
                lab += "（关着）"
            _txt(d, (x0 + 6, cy - hh - 40 - tier * 38), lab, f, col)
    return im


def main():
    if not os.path.isdir(SRC):
        print("!! %s 还没有，全景还没渲出来" % SRC)
        return 1
    jp = os.path.join(SRC, "_doors.json")
    if not os.path.isfile(jp):
        print("!! 没有 %s，先跑 headless.py -- f2eye" % jp)
        return 1
    data = {r["id"]: r for r in json.load(open(jp, encoding="utf-8"))}

    import floor2f_geom as G
    names = {k: v[4] for k, v in G.ROOMS.items()}
    os.makedirs(DESK, exist_ok=True)

    f_t = ImageFont.truetype(CJK, 40)
    sheets, nbad = [], 0
    for rid in G.__dict__.get("ORDER", []) or [
            "lobby", "hub", "rest", "offw", "mgr", "corw", "stw",
            "fix", "offe", "core", "ste"]:
        p = os.path.join(SRC, rid + ".png")
        if not os.path.isfile(p) or rid not in data:
            continue
        im = Image.open(p)
        nm = names[rid].replace("/", "-").strip()
        im.convert("RGB").save(os.path.join(DESK, "%s_%s.png" % (rid, nm)))
        marks = data[rid]["marks"]
        mk = mark(im, marks, names)
        mk.save(os.path.join(DESK, "%s_%s_标门.png" % (rid, nm)))
        bad = sum(1 for m in marks if not m["ok"])
        shut = sum(1 for m in marks if m.get("shut"))
        nbad += bad
        sheets.append((rid, nm, mk, len(marks), bad, shut))
        print("  %-6s %-14s %d 扇门，全都看得见%s%s" %
              (rid, names[rid], len(marks),
               "（%d 扇关着）" % shut if shut else "",
               "  !! %d 扇被挡" % bad if bad else ""))

    if not sheets:
        print("!! 一张全景都没有")
        return 1

    # 总览：缩到 1/3 竖着叠
    tw = sheets[0][2].size[0] // 3
    th = sheets[0][2].size[1] // 3
    HEAD = 52
    out = Image.new("RGB", (tw, len(sheets) * (th + HEAD)), (20, 22, 26))
    d = ImageDraw.Draw(out)
    for i, (rid, nm, mk, n, bad, shut) in enumerate(sheets):
        y = i * (th + HEAD)
        d.text((14, y + 8), "%s  %s   %d 扇门 全在画面里%s%s" %
               (rid, names[rid], n,
                "（%d 扇关着）" % shut if shut else "",
                "  !! %d 扇被挡" % bad if bad else ""),
               font=f_t, fill=BAD_COL if bad else INK)
        out.paste(mk.resize((tw, th), Image.LANCZOS), (0, y + HEAD))
    op = os.path.join(DESK, "_总览.png")
    out.save(op)
    print("桌面 -> %s  (%dx%d)" % (op, out.size[0], out.size[1]))
    print("     %d 间 x 2 张（原图 + 标门）也复制过去了" % len(sheets))
    if nbad:
        print("     !! 一共 %d 扇门被家具挡住，标门图上是红框" % nbad)
    return 0


if __name__ == "__main__":
    sys.exit(main())
