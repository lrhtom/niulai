"""
build_monitor.py —— 监控平板的外壳，3D 建模 + 渲染

产出 art/render/ui/monitor_frame.png（1400x820，透明底），
再由 post_monitor.py 加字、调色，落到 2d/ui/monitor/frame.png。

**硬约束：屏幕开口必须精确对上 display_room 覆盖的那块矩形**，
否则边框会压住画面、或者露出一条透明缝。推导：

    display_screen  局部 (1.5915, -11.6711)  scale (0.935, 0.84)
    display_room    1280x720、居中、scale 1
    => 开口在 cam 局部坐标  x -596.8..600.0   y -314.1..290.7

画布定 1400x820、正交相机 ortho_scale = 1.40，于是 **1 像素 = 1 毫米**，
开口对应 3D 里 X -0.5968..0.6000、Z -0.2907..0.3141（注意不居中，
偏了 1.6mm / 11.7mm，这是原场景就有的偏移，照抄即可）。

边框留出 左103 右100 上96 下119 px（屏幕上约 195/189/181/225 px）。

注意 display_room 是**画在这张图上面**的，所以开口内侧的东西一律会被盖掉。
边框内沿故意往里压 4mm，保证任何取整误差都不会露出透明缝。

跑：D:/blender.exe -b --python art/script/headless.py -- monitor
"""

import importlib
import os
import sys

sys.path.insert(0, r"D:/godot/project/exp/art/script")
import _lib
importlib.reload(_lib)
from _lib import *          # noqa: F403
import _kit
importlib.reload(_kit)
from _kit import *          # noqa: F403

W, H = 1400, 820                       # 画布 = 毫米
SX0, SX1 = -0.5968, 0.6000             # 屏幕开口 X
SZ0, SZ1 = -0.2907, 0.3141             # 屏幕开口 Z
LIP = 0.004                            # 边框内沿往里压 4mm，防止露缝
BX, BZ = 0.685, 0.395                  # 机身半宽 / 半高
D = 0.028                              # 机身半厚


def materials():
    M = mats_all()
    # 整体压得很暗 —— 这台机器是在没开灯的值班室里被举起来的，
    # 亮面铝会让它像一块从别的游戏里抠来的贴纸
    M["shell"] = mat("mon_shell", base=(0.021, 0.023, 0.027), rough=0.58,
                     spec=0.22)
    M["bezel"] = mat_brushed_alu("mon_bezel", base=(0.062, 0.066, 0.074),
                                 rough=0.42)
    M["well"] = mat("mon_well", base=(0.008, 0.009, 0.012), rough=0.88)
    M["glass"] = mat("mon_glass", base=(0.010, 0.012, 0.016), rough=0.07,
                     spec=0.55)
    M["bump"] = mat("mon_bump", base=(0.038, 0.040, 0.044), rough=0.95,
                    spec=0.08)
    M["led"] = mat_emit("mon_led", color=P["exit"], strength=7.0)
    M["rec"] = mat_emit("mon_rec", color=(1.0, 0.16, 0.16), strength=6.0)
    M["accent"] = mat_emit("mon_accent", color=P["accent"], strength=2.2)
    return M


def build():
    reset()
    sc = setup("cam", samples=160, transparent=True, engine="CYCLES",
               exposure=-0.55)
    sc.render.resolution_x, sc.render.resolution_y = W, H
    M = materials()
    g = group("mon")

    # ---- 机身：一块带圆角的板
    box("shell", (BX, D, BZ), loc=(0, 0, 0), material=M["shell"],
        collection=g, bevel=0.010)
    # 背面稍微收一点腰，侧面才有层次
    box("shell_back", (BX - 0.018, 0.010, BZ - 0.018), loc=(0, D, 0),
        material=M["bezel"], collection=g, bevel=0.006)

    # ---- 屏幕井 + 玻璃
    cx, cz = (SX0 + SX1) / 2, (SZ0 + SZ1) / 2
    hx, hz = (SX1 - SX0) / 2, (SZ1 - SZ0) / 2
    box("well", (hx + 0.006, 0.004, hz + 0.006), loc=(cx, -D + 0.010, cz),
        material=M["well"], collection=g)
    box("glass", (hx, 0.002, hz), loc=(cx, -D + 0.004, cz),
        material=M["glass"], collection=g)

    # ---- 边框：四条，围着开口。内沿压 LIP，外沿到机身边
    t = 0.008
    yb = -D - t / 2
    box("bz_t", (BX, t / 2, (BZ - (cz + hz - LIP)) / 2),
        loc=(0, yb, (BZ + cz + hz - LIP) / 2), material=M["bezel"],
        collection=g, bevel=0.003)
    box("bz_b", (BX, t / 2, ((cz - hz + LIP) + BZ) / 2),
        loc=(0, yb, ((cz - hz + LIP) - BZ) / 2), material=M["bezel"],
        collection=g, bevel=0.003)
    box("bz_l", ((cx - hx + LIP + BX) / 2, t / 2, hz),
        loc=((cx - hx + LIP - BX) / 2, yb, cz), material=M["bezel"],
        collection=g, bevel=0.003)
    box("bz_r", ((BX - (cx + hx - LIP)) / 2, t / 2, hz),
        loc=((BX + cx + hx - LIP) / 2, yb, cz), material=M["bezel"],
        collection=g, bevel=0.003)

    # ---- 四角橡胶护角，比机身略突出
    for sx in (-1, 1):
        for sz in (-1, 1):
            # 原来 0.085x0.070 又顶到画布边，渲出来是四块死黑方块
            box("bump_%d%d" % (sx, sz), (0.062, D + 0.006, 0.050),
                loc=(sx * (BX - 0.056), 0, sz * (BZ - 0.044)),
                material=M["bump"], collection=g, bevel=0.020)

    # ---- 上沿：散热槽 + 状态灯 + REC 灯
    for i in range(9):
        box("vent%d" % i, (0.026, 0.004, 0.0035),
            loc=(-0.20 + i * 0.05, yb - 0.002, BZ - 0.048),
            material=M["well"], collection=g)
    cyl("led", r=0.007, h=0.006, rot=(90, 0, 0),
        loc=(-0.585, yb - 0.004, BZ - 0.048), material=M["led"],
        collection=g, verts=16)
    cyl("rec", r=0.006, h=0.006, rot=(90, 0, 0),
        loc=(0.545, yb - 0.004, BZ - 0.048), material=M["rec"],
        collection=g, verts=16)

    # ---- 下沿：三颗硬件按键 + 一条青色指示带 + 铭牌
    for i, x in enumerate((-0.30, -0.22, -0.14)):
        cyl("btn%d" % i, r=0.016, h=0.010, rot=(90, 0, 0),
            loc=(x, yb - 0.006, -BZ + 0.052), material=M["bezel"],
            collection=g, verts=20)
    box("strip", (0.115, 0.003, 0.005), loc=(0.30, yb - 0.003, -BZ + 0.052),
        material=M["accent"], collection=g)
    box("plate", (0.155, 0.003, 0.021), loc=(0.05, yb - 0.002, -BZ + 0.052),
        material=M["well"], collection=g, bevel=0.002)

    # ---- 两侧：提手耳 + 铰链柱
    for sx in (-1, 1):
        box("lug%d" % sx, (0.012, 0.020, 0.055),
            loc=(sx * (BX + 0.010), 0, 0), material=M["bezel"],
            collection=g, bevel=0.005)

    # ---- 打光：产品光，但配色跟夜校基调同源（冷白主光 + 青补 + 橙轮廓）
    gl = group("lights")
    for n, loc, sz, e, col in (
            ("key", (-1.30, -1.60, 1.10), (1.6, 1.2), 300, P["led"]),
            ("fill", (1.40, -1.30, -0.70), (1.8, 1.4), 80, P["accent"]),
            ("rim", (1.70, 0.80, 1.10), (1.2, 1.0), 220, P["street"]),
            ("top", (0.0, -0.8, 2.10), (2.4, 1.6), 55, P["led"])):
        area(n, loc, size=sz, energy=e, color=col, collection=gl)
        aim(bpy.data.objects[n], (0, 0, 0))
    # 屏幕自己往外打的一点冷光，边框内沿吃到这个才像"屏幕亮着"
    area("scr", (cx, -D - 0.02, cz), rot=(-90, 0, 0), size=(1.10, 0.55),
         energy=26, color=P["led"], collection=gl)
    world((0.010, 0.012, 0.016), strength=1.0)

    # ---- 正交相机，正对机器：1 像素 = 1 毫米
    c = camera(loc=(0, -3.0, 0), look_at=(0, 0, 0), focal=50)
    c.data.type = "ORTHO"
    c.data.ortho_scale = W / 1000.0
    bpy.context.view_layer.update()
    return c


def main():
    build()
    render("ui/monitor_frame")
    save_blend("ui/monitor_frame")
    print("[monitor] 完成")


if __name__ == "__main__" or True:
    print("[build_monitor] 已载入。main()")
