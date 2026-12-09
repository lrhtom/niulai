# -*- coding: utf-8 -*-
"""
gen_f2_map_labels.py —— 把手机地图上那 14 块 Label **写进场景**

    python art/script/gen_f2_map_labels.py            只打印
    python art/script/gen_f2_map_labels.py --write     写 floor2.tscn

产出（floor2.tscn，`f2_player/phone/map` 底下）：
    lbl_<rid> x 12    每间屋的名字牌
    here_cap          「当前位置」小字
    here_name         当前那间屋的名字，大字

## 为什么改成写进场景（用户令 2026-08-31）

原来这 14 块是 `map_labels.gd` 在 `_ready` 里 `add_child` 出来的。跑起来没问题，
但**在编辑器里根本看不见** —— 打开 floor2.tscn，手机屏幕是空的，想挪一块牌子、
想看排版对不对，只能跑一遍游戏截图。

现在节点、位置、大小、缩放、字体、颜色全部落在 .tscn 里，编辑器里所见即所得；
脚本只剩两件运行时才知道的事：**填翻译**和**按语言降字号**。

## 场景里的 text 是**预览**，不是文案来源

场景里直接写中文（「走廊 西」），这样在 Godot 编辑器里打开 floor2.tscn，
手机屏幕上就是成品的样子 —— 用户要的就是这个（"我要在 godot 里面看到"）。

**但它不是文案来源**：这份字是本脚本从 `i18n/ui.csv` 读出来写进去的，
跑起来会被 `tr()` 按当前语言重新覆盖一遍。改文案永远改 ui.csv，
然后重跑这个脚本把预览刷新。场景里那份改了不算数。

填翻译 key（F2_N07）也能看见节点，但看不出排版对不对 —— key 的长度跟
真名字差很多，挤没挤到一起完全看不出来。预览要有意义就得是真文字。

## 坐标怎么算

`map` 是居中的 Sprite2D（920x560），自己缩放 0.805。Label 挂在它底下：

    位置 = 屋心像素 - (460,280) - 自身大小 x k / 2        k = 1 / 0.805
    缩放 = k                                              让净缩放回到 1

净缩放回到 1 之后**字号就等于屏幕像素**，才能落在 cjk.ttf 的整数倍档上
（12 / 24 / 36）。不抵消的话 24 会变成 19.3，点阵字直接糊。

map 的缩放是从 .tscn 里**读**出来的，不写死 —— 手摆的值改了，重跑一遍就跟上。
"""

import io
import json
import os
import re
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
PROJ = os.path.dirname(os.path.dirname(HERE))

DOORS = os.path.join(PROJ, "2d", "f2", "doors.json")
CSV = os.path.join(PROJ, "i18n", "ui.csv")
TSCN = os.path.join(PROJ, "floor_scene", "floor2.tscn")
MAP_PATH = "f2_player/phone/map"
FONT = "res://2d/ui/font/cjk.ttf"

## 跟 code/floor2/map_labels.gd 里的常量**必须一致**。
## 那边是运行时降档用的，这边是排版用的；对不上的表现是"编辑器里看着挺好，
## 跑起来位置偏一点"，很难注意到。
SIZE = 24
HERE_CAP_SIZE = 24
HERE_SIZE = 48
HERE_GAP = 18.0

COL_INK = "Color(0.588, 0.804, 0.824, 1)"
COL_RED = "Color(0.816, 0.376, 0.29, 1)"
COL_CAP = "Color(0.29, 0.408, 0.431, 1)"
COL_HERE = "Color(0.91, 0.659, 0.361, 1)"
RED_ROOM = "ele"

## Control / Label 那几个枚举在 .tscn 里是数字
ALIGN_CENTER = 1
AUTOWRAP_WORD = 2
MOUSE_IGNORE = 2
NO_AUTO_TR = 2          # Node.AUTO_TRANSLATE_MODE_DISABLED


def preview_text():
    """从 ui.csv 读一份**中文**当编辑器预览。跑起来会被 tr() 覆盖。"""
    out = {}
    for line in io.open(CSV, encoding="utf-8"):
        c = line.rstrip("\r\n").split(",")
        if len(c) >= 3 and (c[0].startswith("F2_N") or c[0] == "F2_HERE"):
            out[c[0]] = c[2]
    return out


def map_scale(src):
    """从 .tscn 里读 map 的缩放。手摆的值，不写死。"""
    m = re.search(r'\[node name="map"[^\]]*\]\n(.*?)(?=\n\[node )', src, re.S)
    if not m:
        raise SystemExit("!! floor2.tscn 里找不到 map 节点")
    s = re.search(r"^scale = Vector2\(([0-9.]+), ([0-9.]+)\)", m.group(1), re.M)
    return (float(s.group(1)), float(s.group(2))) if s else (1.0, 1.0)


def node(name, uid, off, scale, fs, col, text, wrap):
    """一块 Label 的 .tscn 片段。"""
    out = ['[node name="%s" type="Label" parent="%s" unique_id=%d]'
           % (name, MAP_PATH, uid)]
    for k, v in zip(("offset_left", "offset_top", "offset_right", "offset_bottom"), off):
        out.append("%s = %g" % (k, round(v, 2)))
    out.append("scale = Vector2(%g, %g)" % (round(scale, 6), round(scale, 6)))
    out.append("mouse_filter = %d" % MOUSE_IGNORE)
    out.append("auto_translate_mode = %d" % NO_AUTO_TR)
    out.append('theme_override_colors/font_color = %s' % col)
    out.append('theme_override_font_sizes/font_size = %d' % fs)
    out.append('theme_override_fonts/font = ExtResource("24_cjk")')
    out.append('text = "%s"' % text)
    out.append("horizontal_alignment = %d" % ALIGN_CENTER)
    out.append("vertical_alignment = %d" % ALIGN_CENTER)
    if wrap:
        out.append("autowrap_mode = %d" % AUTOWRAP_WORD)
    return "\n".join(out)


def build(d, ms):
    tx = preview_text()
    k = 1.0 / ms
    mw, mh = d["map"]["w"], d["map"]["h"]
    half = (mw / 2.0, mh / 2.0)
    blocks = []
    uid = 784000100
    rows = []
    for rid, r in d["rooms"].items():
        mp, msz = r["map_px"], r["map_size"]
        avail = msz[0] * ms                      # 屋子在屏幕上有多宽
        w, h = avail, SIZE * 2.2
        x = mp[0] - half[0] - w * k * 0.5
        y = mp[1] - half[1] - h * k * 0.5
        uid += 1
        blocks.append(node("lbl_" + rid, uid, (x, y, x + w, y + h), k, SIZE,
                           COL_RED if rid == RED_ROOM else COL_INK,
                           tx.get(r["name_key"], r["name_key"]), True))
        rows.append((rid, r["name_key"], round(avail), round(x), round(y)))

    # 「当前位置」两行，压在图的下边缘之下
    w = mw * ms
    y0 = half[1] + HERE_GAP
    dy = 0.0
    for nm, fs, col, txt in (("here_cap", HERE_CAP_SIZE, COL_CAP, "F2_HERE"),
                             ("here_name", HERE_SIZE, COL_HERE, "F2_N02")):
        h = fs * 1.3
        x = -w * k * 0.5
        uid += 1
        blocks.append(node(nm, uid, (x, y0 + dy, x + w, y0 + dy + h), k, fs, col,
                           tx.get(txt, txt), False))
        dy += h * k
    return "\n\n".join(blocks), rows


def main():
    d = json.load(io.open(DOORS, encoding="utf-8"))
    src = io.open(TSCN, encoding="utf-8", newline="").read()
    ms = map_scale(src)[0]
    txt, rows = build(d, ms)

    print("[maplabels] map 缩放 %.3f -> 每块牌子 scale %.4f（净缩放 1，字号=屏幕像素）"
          % (ms, 1.0 / ms))
    for rid, key, avail, x, y in rows:
        print("   lbl_%-6s %-8s 屋宽 %3d px   位置 (%5d,%5d)" % (rid, key, avail, x, y))
    print("   here_cap / here_name 压在图下边缘 +%.0f" % HERE_GAP)

    if "--write" not in sys.argv:
        print("\n（没加 --write，什么都没写）")
        return 0

    nl = "\r\n" if "\r\n" in src else "\n"
    if "24_cjk" not in src:
        last = src.rindex("[ext_resource")
        end = src.index("\n", last)
        src = (src[:end + 1]
               + '[ext_resource type="FontFile" path="%s" id="24_cjk"]' % FONT
               + nl + src[end + 1:])
    # **先剥掉上一批**，做到可重跑。挂在 map 底下、名字是 lbl_* / here_* 的都算。
    src = re.sub(
        r'\[node name="(?:lbl_[a-z]+|here_cap|here_name)" type="Label" '
        r'parent="%s"[^\]]*\]\r?\n(?:[^\[\r\n][^\r\n]*\r?\n|\r?\n)*' % re.escape(MAP_PATH),
        "", src)
    src = src.rstrip("\r\n") + nl + nl + txt.replace("\n", nl) + nl
    io.open(TSCN, "w", encoding="utf-8", newline="").write(src)
    print("\n-> %s（14 块 Label）" % TSCN)
    return 0


if __name__ == "__main__":
    sys.exit(main())
