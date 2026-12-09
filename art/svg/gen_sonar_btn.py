# -*- coding: utf-8 -*-
"""
gen_sonar_btn.py —— 云雀监控页上那颗**音波探测**按钮

产出到 2d/f2/：
    sonar.png        296x296   常态
    sonar_hover.png  296x296   悬停
    sonar_off.png    296x296   探测中（按钮不可用的那 3 秒）

对应 floor_scene/fix_room.tscn 的 `bg/cam_yunque/display_screen/sonar_button`，
逻辑在 code/floor2/snack.gd（它管 snack_dot 的显隐，所以顺手也管这颗按钮）。

## 尺寸为什么是 296 而不是 200

这颗按钮挂在平板屏幕里，摊开来的缩放链是
    bg(x2) -> cam_yunque(x0.74)  =  x1.48
所以**贴图要按 1.48 倍做**，节点矩形才是 200x200：296 / 1.48 = 200 整。
按 200 做的话上屏被拉到 296，糊一圈；按 296 做、矩形填 200，屏幕上正好 1:1。

（值班室那些屏幕 UI 没这个问题，它们挂在 CanvasLayer 上、缩放是 1。
  这一台是**屋里的一件道具**，整台平板都被缩着，见 cam_yunque.gd 文件头。）

## 摆在哪：地图右边那条空档

平板屏幕在 display_screen 局部坐标里是 x -641..641、y -355..355（量出来的，
不是拍的：art 里那张 tablet.png 的屏幕面板 + 引擎里实拍反算）。
地图 920x560 摆在 x -616.8..303.2 —— 也就是**贴着左边**，右边留了 330 px 空着。
按钮就放那儿：x 350..550，y -100..100。

## 图标为什么是同心圆 + 一个小三角

同心圆是"发一声、听回音"的通用画法。**中间那颗小三角是关键**：它跟
地图上那个 snack_dot（2d/ui/icon/warning.png，深红三角）是同一个形状 ——
一眼说明白"这颗按钮找的就是那个三角"。没有它的话，同心圆跟任何一个
"扫描 / 刷新 / 信号"图标都长得一样。

探测中那一档**把三角去掉**：正在找，还没找到。

## 不烤字

按项目那条「界面文字一律 Label + tr()，绝不烤进贴图」。要标题就在
fix_room.tscn 里往按钮上挂个 Label，key 加进 i18n/ui.csv。

跑：python art/svg/gen_sonar_btn.py
"""

import math
import os
import sys

from PIL import Image, ImageDraw, ImageFilter

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from gen_ctl_panel import BG_OFF, EDGE_OFF, INK_OFF, DIM

PROJ = r"D:/godot/project/exp"
OUT = os.path.join(PROJ, "2d", "f2")

## 贴图边长 = 屏幕像素（节点矩形 150 x 1.48 = 222）。
## **2026-09-01 从 296 缩到 222**：屏幕左边多了三个页签之后，地图右移到
## x=-45（占 -505..415），右边只剩 415..641 这 226 px。200 的矩形塞进去
## 只剩 1 px 边距，一眼看着就是"顶出去了"。150 的矩形留 46 px 余量。
S = 222
SS = 4
R = 14                  # 圆角
PAD = 5

## 小三角的颜色 = snack_dot 那张 warning.png 的主色，逐像素取的。
## 两处必须同色 —— 它们说的是同一件事。
BLIP = (164, 31, 54)
## 三圈同心圆：半径 / 线宽 / 不透明度（1x 坐标）
RINGS = ((26, 4.0, 255), (48, 3.5, 185), (70, 3.0, 115))


def _tri(d, cx, cy, r, col, a):
    """朝上的等边三角，跟 warning.png 一个姿势。"""
    pts = []
    for k in range(3):
        ang = math.radians(-90 + k * 120)
        pts.append((cx + math.cos(ang) * r, cy + math.sin(ang) * r))
    d.polygon(pts, fill=col + (a,))


def bar(state):
    """state: "normal" / "hover" / "off"（探测中，按钮不可用）"""
    n = S * SS
    img = Image.new("RGBA", (n, n), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)

    # 悬停档**只调亮度，形状一个不动** —— 形状一变，鼠标扫过去牌子会"跳"
    # 一下，读作画面出错而不是可以点。（同 gen_f2_arrow / gen_cam_tab /
    # gen_light_btn。）
    edge, ink, plate = EDGE_OFF, INK_OFF, 200
    if state == "hover":
        edge = tuple(min(255, int(c * 1.45)) for c in edge)
        ink = tuple(min(255, int(c * 1.25)) for c in ink)
        plate = 235
    elif state == "off":
        # 不可用那一档**必须整体压暗**：TextureButton 不像 Button 会自己给
        # disabled 上灰，一点不改的话玩家会一直点、一直没反应。
        edge = tuple(int(c * 0.45) for c in edge)
        ink = DIM
        plate = 150

    p = PAD * SS
    d.rounded_rectangle([p, p, n - p, n - p], radius=R * SS,
                        fill=BG_OFF + (plate,), outline=edge + (255,),
                        width=int(2.5 * SS))

    cx = cy = n / 2.0
    for rad, w, a in RINGS:
        rr = rad * SS
        aa = a if state != "off" else int(a * 0.55)
        d.ellipse([cx - rr, cy - rr, cx + rr, cy + rr],
                  outline=ink + (aa,), width=int(w * SS))
    # 圆心那颗发射点
    dot = 7 * SS
    d.ellipse([cx - dot, cy - dot, cx + dot, cy + dot], fill=ink + (255,))

    # 找到的那个东西。**探测中不画** —— 正在找，还没找到。
    if state != "off":
        ang = math.radians(-38)
        bx = cx + math.cos(ang) * 48 * SS
        by = cy + math.sin(ang) * 48 * SS
        col = BLIP if state != "hover" else tuple(min(255, int(c * 1.3))
                                                  for c in BLIP)
        _tri(d, bx, by, 12 * SS, col, 255)
        _tri(d, bx, by + 1.2 * SS, 6 * SS, (250, 236, 214), 255)

    img = img.resize((S, S), Image.LANCZOS)
    # 外面透一点辉光：压在深色屏幕上，纯线稿的边会被背景吃掉
    blur = {"hover": 5.0, "normal": 3.5, "off": 2.0}[state]
    return Image.alpha_composite(img.filter(ImageFilter.GaussianBlur(blur)),
                                 img)


def main():
    os.makedirs(OUT, exist_ok=True)
    for state, name in (("normal", "sonar"), ("hover", "sonar_hover"),
                        ("off", "sonar_off")):
        f = os.path.join(OUT, name + ".png")
        bar(state).save(f)
        print("  %-18s %dx%d  %.1f KB" % (name + ".png", S, S,
                                          os.path.getsize(f) / 1024.0))
    print("\n  fix_room.tscn 里 sonar_button 的矩形（page_sonar 局部）"
          "（display_screen 局部，屏幕面板是 x -641..641 / y -355..355）：")
    print("    offset_left = 445   offset_right  = 595")
    print("    offset_top  = -75   offset_bottom = 75")
    print("  （矩形 150 x 1.48 = 贴图 222，上屏 1:1）")


if __name__ == "__main__":
    main()
