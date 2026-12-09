"""
gen_vent_buttons.py —— 风管那 4 个监控按钮 + 地图上的「切换」按钮

产出到 2d/ui/button/：
    cam/cam12_{normal,hover,active,off}.png   240x76   VENT NW
    cam/cam13_*                               240x76   VENT NE
    cam/cam14_*                               240x76   VENT SW
    cam/cam15_*                               240x76   VENT SE
    map_mode_room_{normal,hover}.png          132x40   当前在看房间 -> 点了切到风管
    map_mode_vent_{normal,hover}.png          132x40   当前在看风管 -> 点了切回房间

（云雀音频探测那颗键**不在这儿出图**：main.tscn 里那颗 `yunque_detect_button`
用的是 2F 音波探测键的 2d/f2/sonar*.png —— 同一件事共用同一套图标，
我一度在这儿另做了一套 echo_scan_*，发现重复之后撤掉了。）

## 为什么不直接改 2d/_gen_horror_assets.py 的 CAM_META

那个模块的 main() 末尾会重写 2d/manifest.json，会把 post_cam.py 回写进去的
角色槽位冲掉（art/svg/gen_bars.py 的注释里已经踩过一次）。所以这里只 import
它拿画图的零件（rect / text5 / dark_defs / svg_doc），自己拼 SVG、自己渲，
一个字都不碰 manifest。

## 风管按钮为什么是琥珀色

房间那 11 个按钮是青绿描边（BTN_STATES 里的 #2c5f5c / #7fd6c6）。风管在地图上
画的是琥珀（gen_map.VENT = #de a2 60），按钮跟着走同一个色 —— 这样玩家不用读字
就知道"这一批是另一套系统"。选中态仍然用绿（#79c46a），跟房间按钮一致：
**"哪个是当前频道"这件事的表达方式全场必须一样**，不能一套系统一个规矩。

跑：python art/svg/gen_vent_buttons.py
"""

import io
import os
import sys

PROJ = r"D:/godot/project/exp"
sys.path.insert(0, os.path.join(PROJ, "2d"))

import _gen_horror_assets as G          # noqa: E402
import resvg_py                          # noqa: E402
from PIL import Image                    # noqa: E402

OUT = os.path.join(PROJ, "2d", "ui", "button")
BTN_W, BTN_H = G.BTN_W, G.BTN_H

# 四个机位。id 接着房间那 11 个往下排 —— 游戏里 Global.player_view_cam
# 是 1..15 一个连续的编号，不分两套。
VENTS = [
    ("cam12", "VENT NW", "12"),
    ("cam13", "VENT NE", "13"),
    ("cam14", "VENT SW", "14"),
    ("cam15", "VENT SE", "15"),
]

## 跟房间按钮同结构，只把青绿换成琥珀。选中态（active）保持绿 —— 见文件头。
VENT_STATES = (
    # name      底色       描边       文字       左侧色条
    ("normal", "#1a150e", "#6b4a1e", "#c79a5a", "#6b4a1e"),
    ("hover",  "#2c2113", "#dea260", "#f4f2ea", "#dea260"),
    ("active", "#1b4442", "#79c46a", "#f4f2ea", "#79c46a"),
    ("off",    "#161a1e", "#33393f", "#4a5158", "#33393f"),
)

MODE_W, MODE_H = 132, 40


def vent_button(key, label, num, state, bg, bd, tx, accent):
    """跟 _gen_horror_assets.build_cam_buttons() 同一套版式，逐行对齐 ——
    两批按钮尺寸、圆角、扫描线、色条位置必须完全一致，不然并排放会看出错位。"""
    b = [G.rect(2, 2, BTN_W - 4, BTN_H - 4, bg, 9),
         G.rect(2, 2, BTN_W - 4, BTN_H - 4, "none", 9,
                'stroke="%s" stroke-width="3"' % bd)]
    if state in ("hover", "active"):
        b.append(G.rect(7, 7, BTN_W - 14, 22, G.WHITE, 8, 'opacity="0.07"'))
    b += [G.rect(5, 12 + i * 8, BTN_W - 10, 2, "#000000", 0, 'opacity="0.10"')
          for i in range(7)]
    b.append(G.rect(13, 16, 7, BTN_H - 32, accent, 3))
    b.append(G.text5("CAM " + num, 32, 15, 4, tx))
    b.append(G.text5(label, 32, 46, 3, tx, extra='opacity="0.85"'))
    if state == "active":
        b.append(G.circ(BTN_W - 26, 21, 6, G.RED))
        b.append(G.circ(BTN_W - 26, 21, 11, G.RED,
                        'opacity="0.45" filter="url(#d_b3)"'))
    if state == "off":
        b.append(G.line(30, 20, BTN_W - 30, BTN_H - 22, "#3f464d", 3,
                        'opacity="0.7"'))
    # 右下角一个小小的管道剖面记号：两条平行线 + 三道横档，
    # 跟地图上画风管用的是同一套语言
    if state != "off":
        for i in range(2):
            b.append(G.rect(BTN_W - 46, 50 + i * 13, 32, 2, accent, 0))
        for i in range(3):
            b.append(G.rect(BTN_W - 42 + i * 10, 52, 2, 11, accent, 0,
                            'opacity="0.75"'))
    return G.svg_doc(BTN_W, BTN_H, "".join(b), G.dark_defs())


def mode_button(mode, hover):
    """地图右上角那个切换按钮。

    **写的是"点了会去哪"，不是"现在在哪"** —— 这类只有两个状态的开关，
    标当前状态的话玩家永远要多想一步（"它说 ROOMS，那我现在看的是 ROOMS
    还是点了会变成 ROOMS？"）。写目的地就没有歧义。
    """
    to_vent = (mode == "room")           # 现在看房间 -> 点了去风管
    accent = "#dea260" if to_vent else "#7fd6c6"
    bg = "#241a10" if to_vent else "#0e1c24"
    if hover:
        bg = "#3a2916" if to_vent else "#17323c"
    tx = G.WHITE if hover else ("#c79a5a" if to_vent else "#6fb8ae")
    b = [G.rect(1, 1, MODE_W - 2, MODE_H - 2, bg, 7),
         G.rect(1, 1, MODE_W - 2, MODE_H - 2, "none", 7,
                'stroke="%s" stroke-width="2"' % accent)]
    b += [G.rect(4, 6 + i * 8, MODE_W - 8, 2, "#000000", 0, 'opacity="0.10"')
          for i in range(4)]
    # 左边一个小图标：去风管画管道剖面，回房间画一个房间框
    if to_vent:
        for i in range(2):
            b.append(G.rect(10, 13 + i * 13, 24, 2, accent, 0))
        for i in range(3):
            b.append(G.rect(13 + i * 8, 15, 2, 11, accent, 0, 'opacity="0.75"'))
    else:
        b.append(G.rect(11, 13, 23, 15, "none", 2,
                        'stroke="%s" stroke-width="2"' % accent))
        b.append(G.rect(15, 17, 15, 7, accent, 1, 'opacity="0.55"'))
    b.append(G.text5("VENTS" if to_vent else "ROOMS", 44, 15, 3, tx))
    return G.svg_doc(MODE_W, MODE_H, "".join(b), G.dark_defs())


def _save(svg, w, h, rel):
    d = os.path.join(OUT, os.path.dirname(rel))
    os.makedirs(d, exist_ok=True)
    p = os.path.join(OUT, rel + ".png")
    raw = resvg_py.svg_to_bytes(svg_string=svg, width=w, height=h)
    if isinstance(raw, list):
        raw = bytes(raw)
    img = Image.open(io.BytesIO(raw)).convert("RGBA")
    if img.size != (w, h):
        img = img.resize((w, h), Image.LANCZOS)
    img.save(p)
    print("  %-34s %dx%d  %.1f KB"
          % (rel + ".png", w, h, os.path.getsize(p) / 1024.0))


def main():
    G.build_ui()                          # 只填 G.A，不写盘（拿 defs / 字体）
    n = 0
    for key, label, num in VENTS:
        for state, bg, bd, tx, accent in VENT_STATES:
            _save(vent_button(key, label, num, state, bg, bd, tx, accent),
                  BTN_W, BTN_H, "cam/%s_%s" % (key, state))
            n += 1
    for mode in ("room", "vent"):
        for hover in (False, True):
            _save(mode_button(mode, hover), MODE_W, MODE_H,
                  "map_mode_%s_%s" % (mode, "hover" if hover else "normal"))
            n += 1
    print("[gen_vent_buttons] %d 张 -> 2d/ui/button/" % n)


if __name__ == "__main__":
    main()
