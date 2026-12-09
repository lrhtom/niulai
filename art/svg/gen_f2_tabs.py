# -*- coding: utf-8 -*-
"""
gen_f2_tabs.py —— 云雀监控屏**左边那三个侧边栏页签**

产出到 2d/f2/：
    tab_sonar{,_hover,_on}.png   148x185   声音探测（地图页）
    tab_fix{,_hover,_on}.png     148x185   系统维护（六条进度）
    tab_help{,_hover,_on}.png    148x185   帮助

对应 floor_scene/fix_room.tscn 的 `bg/cam_yunque/display_screen/sidebar/*`，
逻辑在 code/floor2/tablet_pages.gd。

## 尺寸

同 gen_sonar_btn：平板的缩放链是 bg(x2) -> cam_yunque(x0.74) = **x1.48**，
所以贴图按 1.48 倍做、节点矩形填 100x125，屏幕上才是 1:1 不糊。
148 = 100 x 1.48，185 = 125 x 1.48，都是整数。

## 摆位（display_screen 局部，屏幕面板 x -641..641 / y -355..355）

    页签   x -630..-530（宽 100）
           y -200..-75 / -62.5..62.5 / 75..200
    页面区 x -505..630

地图原来摆在 x -156.76（占 -616.8..303.2），**跟页签重叠**，所以地图
一起右移到 -45（占 -505..415）—— 这不是"修用户摆的位置"，是这次布局本身
要求的（左边多了一条栏）。地图的 14 个标记、蛇的点都是它的子节点，跟着走。

## 选中态用**橙**，不是更亮的青

跟值班室门控面板（gen_ctl_panel）一个语言：橙 = 激活 = 当前生效的那个。
这儿不像开关灯那颗有"图标说暗、颜色说亮"的矛盾（见 gen_light_btn 的注释），
所以照抄那套就对。

## 三个图标都是纯形状，一个字都不烤

按项目那条「界面文字一律 Label + tr()」。页签太窄（屏幕上 148 px）塞不下
两种语言的标题，所以**标题放在页面顶上**那块 Label 里（tablet_pages.gd 填
tr()），页签只认图标：

    声音探测  同心圆 + 一颗小三角（跟 sonar 按钮、地图上的 snack_dot 同形）
    系统维护  齿轮
    帮助      一页写着字的纸（横线是装饰不是文字，不用翻译）

跑：python art/svg/gen_f2_tabs.py
"""

import math
import os
import sys

from PIL import Image, ImageDraw, ImageFilter

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from gen_ctl_panel import (BG_OFF, BG_ON, EDGE_OFF, EDGE_ON, INK_OFF, INK_ON,
                           DIM)

PROJ = r"D:/godot/project/exp"
OUT = os.path.join(PROJ, "2d", "f2")

W, H = 148, 185         # 贴图 = 屏幕像素（节点矩形 100x125 的 1.48 倍）
SS = 4
R = 12
PAD = 4

BLIP = (164, 31, 54)    # 同 gen_sonar_btn：地图上那个 snack_dot 的主色


# ---------------------------------------------------------------- 三个图标
def ic_sonar(d, cx, cy, ink, on):
    for rad, w, a in ((13, 4.0, 255), (26, 3.5, 190), (39, 3.0, 120)):
        r = rad * SS
        d.ellipse([cx - r, cy - r, cx + r, cy + r], outline=ink + (a,),
                  width=int(w * SS))
    r = 5 * SS
    d.ellipse([cx - r, cy - r, cx + r, cy + r], fill=ink + (255,))
    # 那颗被找到的东西 —— 跟 sonar 按钮、地图上的 snack_dot 同一个形状同一个色
    ang = math.radians(-40)
    bx, by = cx + math.cos(ang) * 26 * SS, cy + math.sin(ang) * 26 * SS
    _tri(d, bx, by, 8 * SS, BLIP)
    _tri(d, bx, by + 1 * SS, 4 * SS, (250, 236, 214))


def ic_gear(d, cx, cy, ink, on):
    """齿轮：8 颗齿 + 轮缘 + 轴孔。"""
    ro, ri, hub = 38 * SS, 27 * SS, 12 * SS
    for k in range(8):
        a = math.radians(k * 45)
        # 一颗齿 = 以半径方向为轴的小矩形，四个角自己算，省得转图层
        ca, sa = math.cos(a), math.sin(a)
        px, py = -sa, ca                      # 垂直方向
        pts = []
        for (rr, ww) in ((ri, 9 * SS), (ro, 6.5 * SS)):
            pts.append((cx + ca * rr + px * ww, cy + sa * rr + py * ww))
            pts.append((cx + ca * rr - px * ww, cy + sa * rr - py * ww))
        d.polygon([pts[0], pts[1], pts[3], pts[2]], fill=ink + (255,))
    d.ellipse([cx - ri, cy - ri, cx + ri, cy + ri], outline=ink + (255,),
              width=int(6 * SS))
    d.ellipse([cx - hub, cy - hub, cx + hub, cy + hub],
              fill=(BG_ON if on else BG_OFF) + (255,), outline=ink + (255,),
              width=int(4 * SS))


def ic_doc(d, cx, cy, ink, on):
    """一页纸 + 折角 + 四条横线。**横线是装饰不是文字** —— 不用翻译。"""
    w, h = 28 * SS, 38 * SS
    fold = 12 * SS
    d.polygon([(cx - w, cy - h), (cx + w - fold, cy - h), (cx + w, cy - h + fold),
               (cx + w, cy + h), (cx - w, cy + h)],
              outline=ink + (255,), width=int(3.5 * SS))
    d.line([(cx + w - fold, cy - h), (cx + w - fold, cy - h + fold),
            (cx + w, cy - h + fold)], fill=ink + (255,), width=int(3 * SS))
    for k in range(4):
        y = cy - 12 * SS + k * 13 * SS
        x1 = cx + w - 8 * SS if k else cx + w - fold - 4 * SS
        d.line([(cx - w + 8 * SS, y), (x1, y)], fill=ink + (190,),
               width=int(3 * SS))


def _tri(d, cx, cy, r, col):
    pts = []
    for k in range(3):
        a = math.radians(-90 + k * 120)
        pts.append((cx + math.cos(a) * r, cy + math.sin(a) * r))
    d.polygon(pts, fill=col + (255,))


ICONS = {"sonar": ic_sonar, "fix": ic_gear, "help": ic_doc}


# ---------------------------------------------------------------- 页签
def tab(kind, state):
    """state: "normal" / "hover" / "on"（这一页正开着）"""
    nw, nh = W * SS, H * SS
    img = Image.new("RGBA", (nw, nh), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)

    on = state == "on"
    edge = EDGE_ON if on else EDGE_OFF
    ink = INK_ON if on else INK_OFF
    bg = BG_ON if on else BG_OFF
    plate = 215 if on else 190
    if state == "hover":
        # **只调亮度，形状一个不动** —— 形状一变，鼠标扫过去牌子会"跳"一下，
        # 读作画面出错而不是可以点。（同 gen_f2_arrow / gen_cam_tab。）
        edge = tuple(min(255, int(c * 1.45)) for c in edge)
        ink = tuple(min(255, int(c * 1.25)) for c in ink)
        bg = tuple(min(255, int(c * 1.35)) for c in bg)
        plate = 228

    p = PAD * SS
    d.rounded_rectangle([p, p, nw - p, nh - p], radius=R * SS,
                        fill=bg + (plate,), outline=edge + (255,),
                        width=int(2.5 * SS))
    # 左边那道色带：照抄门控面板，隔着老远也能靠一条颜色读出哪一页开着
    d.rounded_rectangle([7 * SS, 11 * SS, 12 * SS, (H - 11) * SS],
                        radius=2 * SS, fill=edge + (255,))

    ICONS[kind](d, nw / 2.0 + 4 * SS, nh / 2.0, ink, on)

    # 底下一道细线：留给标题的位置在页面顶上，这儿只暗示"下面还有内容"
    d.line([(28 * SS, (H - 22) * SS), ((W - 20) * SS, (H - 22) * SS)],
           fill=(DIM if not on else edge) + (255,), width=int(2 * SS))

    img = img.resize((W, H), Image.LANCZOS)
    blur = {"hover": 5.0, "on": 4.5, "normal": 3.0}[state]
    return Image.alpha_composite(img.filter(ImageFilter.GaussianBlur(blur)),
                                 img)


def main():
    os.makedirs(OUT, exist_ok=True)
    for kind in ("sonar", "fix", "help"):
        for state, suf in (("normal", ""), ("hover", "_hover"), ("on", "_on")):
            f = os.path.join(OUT, "tab_%s%s.png" % (kind, suf))
            tab(kind, state).save(f)
            print("  %-22s %dx%d  %.1f KB"
                  % (os.path.basename(f), W, H,
                     os.path.getsize(f) / 1024.0))
    print("\n  fix_room.tscn 里 sidebar 三颗按钮的矩形（display_screen 局部）：")
    for i, (kind, top) in enumerate((("sonar", -200.0), ("fix", -62.5),
                                     ("help", 75.0))):
        print("    tab_%-6s offset_left=-630  offset_right=-530  "
              "offset_top=%-7.1f offset_bottom=%.1f" % (kind, top, top + 125))


if __name__ == "__main__":
    main()
