"""
build_tablet.py —— **横着的工用平板**（从左到右那种），3D 建模 + 渲染

产出 art/render/ui/tablet_frame.png（1480x820，透明底），
再由 post_tablet.py 加丝印、加颗粒，落到 **2d/f2/tablet.png**。

跑：D:/blender.exe -b --python art/script/headless.py -- tablet
    python art/script/post_tablet.py

## 这是第三台机器，别跟前两台搞混

    值班室平板  2d/ui/monitor/frame.png   1400x820   开口 1200x605  从**下面**翻上来
    牛来手机    2d/f2/phone.png            820x1480  开口  720x1280 从**左边**滑进来，竖着
    这一台      2d/f2/tablet.png          1480x820   开口 1280x720  横着

三台是同一家公司发的：壳、拉丝铝边框、四盏产品光、青蓝+琥珀的配色
全部照抄 build_monitor / build_phone，**不该看着像三个游戏里的道具**。
区别只在造型语言：

  · 值班室那台是**固定工位设备** —— 厚、大护角、提手耳、散热槽、一排硬件按键
  · 手机是**配发员工机** —— 薄、圆角夸张、听筒摄像头、下巴压厂标
  · 这一台是**两手端着的现场机** —— 长边窄边框（38mm）、短边宽到能搁手（88mm），
    左右两条边框就是握持区，所有硬件都排在那两条上

## 画布 1480x820、开口 1280x720，一个像素都不许差

    画布 1480x820    开口 1280x720
    开口在 (100, 50) - (1380, 770)      左右边框各 100，上下各 50
    => 3D 里 X -0.640..0.640、Z -0.360..0.360（1 像素 = 1 毫米）

**开口正好是 1280x720** —— 工程里所有"屏幕内容"都是这个尺寸
（`_lib.SIZES["cam"]`，`2d/ui/monitor/*.png` 那一批全是），
所以任何一张现成的屏幕图都能直接铺进来，不用再算缩放。
这跟手机那台（720x1280）是同一个道理，只是转了 90 度。

画面是**盖在这张图上面**的（同 build_monitor / build_phone 的层序），
所以开口里画什么都会被盖掉；边框内沿往里压 LIP=4mm，保证取整误差不露透明缝。

## 机身要比画布小一圈

顶满画布的话圆角、护角、提手耳全被裁在边界外，渲出来是一块四四方方的板
（build_phone 的注释里记着这个坑，这儿照着留 12 px）。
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
import detail_niulai
importlib.reload(detail_niulai)

W, H = 1480, 820                       # 画布 = 毫米（横着）
SW, SH = 1280, 720                     # 屏幕开口 —— 工程的标准屏幕尺寸
SIDE, EDGE = 100, 50                   # 左右边框 / 上下边框，单位 px = mm

# 画布左上角是 (0,0)；3D 里原点在画布正中，+Z 朝上、+X 朝右。
# 开口上下左右都居中，所以这四个数是对称的。
SX0, SX1 = -SW / 2000.0, SW / 2000.0                  # -0.640 .. 0.640
SZ0, SZ1 = -SH / 2000.0, SH / 2000.0                  # -0.360 .. 0.360
LIP = 0.004                            # 边框内沿往里压 4mm，防止露缝

## **机身比画布小一圈**，见文件头。24 px 是量出来的，不是拍的：
## 第一版给 12，提手耳（机身外 +19mm）和顶边按键直接被画布边切平，
## 渲出来左右各贴着一块方方的灰砖。留 24 之后最外侧的零件离画布边还有 9 px。
MARGIN = 0.024
BX, BZ = W / 2000.0 - MARGIN, H / 2000.0 - MARGIN     # 0.716 x 0.386

## 机身半厚。比手机厚（0.0055）、比值班室那台薄（0.028）——
## 现场机要经摔，但还是端在手里的东西。
D = 0.011

## 正面几层的 Y。相机在 -Y 看过来，**越负越靠前**。
## 玻璃要摆在机身正面**之前**，摆之后会被机身自己的正面盖住，
## 渲出来是一整块灰板（build_phone 踩过的坑）。
Y_WELL = -D - 0.0012
Y_GLASS = -D - 0.0022
Y_BEZ = -D - 0.0034                    # 边框最靠前，围出一圈唇


def materials():
    M = mats_all()
    # 跟平板 / 手机同一套（build_monitor.materials）—— 同一家公司发的东西
    M["shell"] = mat("tb_shell", base=(0.021, 0.023, 0.027), rough=0.58,
                     spec=0.22)
    M["bezel"] = mat_brushed_alu("tb_bezel", base=(0.062, 0.066, 0.074),
                                 rough=0.42)
    M["well"] = mat("tb_well", base=(0.008, 0.009, 0.012), rough=0.88)
    M["glass"] = mat("tb_glass", base=(0.010, 0.012, 0.016), rough=0.07,
                     spec=0.55)
    M["rubber"] = mat("tb_rubber", base=(0.030, 0.032, 0.036), rough=0.95,
                      spec=0.08)
    M["led"] = mat_emit("tb_led", color=P["exit"], strength=7.0)
    M["rec"] = mat_emit("tb_rec", color=(1.0, 0.16, 0.16), strength=6.0)
    M["accent"] = mat_emit("tb_accent", color=P["accent"], strength=2.2)
    M["lens"] = mat("tb_lens", base=(0.010, 0.012, 0.020), rough=0.10,
                    spec=0.70)
    detail_niulai.nl_mats(M)           # 牛头那几个色
    return M


def build():
    reset()
    sc = setup("cam", samples=160, transparent=True, engine="CYCLES",
               exposure=-0.55)
    sc.render.resolution_x, sc.render.resolution_y = W, H
    M = materials()
    g = group("tablet")

    cx, cz = (SX0 + SX1) / 2, (SZ0 + SZ1) / 2          # 都是 0，写全是为了照抄好改
    hx, hz = (SX1 - SX0) / 2, (SZ1 - SZ0) / 2
    yb = Y_BEZ

    # 四条边框的**中线**（不是边界）。左右两条是握持区，硬件全排在那儿。
    x_l = ((cx - hx + LIP) + (-BX)) / 2.0              # -0.682
    x_r = (BX + (cx + hx - LIP)) / 2.0                 # +0.682
    z_t = (BZ + cz + hz - LIP) / 2.0
    z_b = ((cz - hz + LIP) - BZ) / 2.0

    # ---- 机身：一块圆角适中的板。
    # bevel 14mm —— 手机是 22（圆得夸张），值班室那台是 10（方正的工位设备），
    # 这台夹在中间：能一眼看出是同一批货，但不是同一台。
    box("shell", (BX, D, BZ), loc=(0, 0, 0), material=M["shell"],
        collection=g, bevel=0.014)
    # 背面收一点腰，侧面才有层次（同前两台）
    box("shell_back", (BX - 0.014, 0.004, BZ - 0.014), loc=(0, D, 0),
        material=M["bezel"], collection=g, bevel=0.010)

    # ---- 屏幕井 + 玻璃
    box("well", (hx + 0.006, 0.0006, hz + 0.006), loc=(cx, Y_WELL, cz),
        material=M["well"], collection=g)
    box("glass", (hx, 0.0006, hz), loc=(cx, Y_GLASS, cz),
        material=M["glass"], collection=g)

    # ---- 边框：四条围着开口。内沿压 LIP，外沿到机身边。
    t = 0.0045
    box("bz_t", (BX, t / 2, (BZ - (cz + hz - LIP)) / 2),
        loc=(0, yb, z_t), material=M["bezel"], collection=g, bevel=0.002)
    box("bz_b", (BX, t / 2, ((cz - hz + LIP) + BZ) / 2),
        loc=(0, yb, z_b), material=M["bezel"], collection=g, bevel=0.002)
    box("bz_l", ((cx - hx + LIP + BX) / 2, t / 2, hz),
        loc=(x_l, yb, cz), material=M["bezel"], collection=g, bevel=0.002)
    box("bz_r", ((BX - (cx + hx - LIP)) / 2, t / 2, hz),
        loc=(x_r, yb, cz), material=M["bezel"], collection=g, bevel=0.002)

    EY = yb - 0.0014                   # 比边框再靠前一点点，才浮得出来

    # ---- 左边框（握持区）：摄像头 + 三颗状态灯，**竖着一排**
    # 竖排不是装饰：这台是横着端的，左手拇指正好压在这一条上，
    # 灯排成竖的才不会被手指整排盖住。
    cyl("cam_ring", r=0.0125, h=0.0018, rot=(90, 0, 0),
        loc=(x_l, EY + 0.0004, 0.235), material=M["bezel"], collection=g,
        verts=24)
    cyl("cam_lens", r=0.0084, h=0.0020, rot=(90, 0, 0),
        loc=(x_l, EY, 0.235), material=M["lens"], collection=g, verts=24)
    for i, z in enumerate((0.055, 0.0, -0.055)):
        cyl("led%d" % i, r=0.0042, h=0.0018, rot=(90, 0, 0),
            loc=(x_l, EY, z), material=M["led"] if i == 0 else M["well"],
            collection=g, verts=16)
    # 底下一条青色指示带，跟值班室那台的 strip 同一个零件
    box("strip_l", (0.0032, 0.0012, 0.030), loc=(x_l, EY, -0.235),
        material=M["accent"], collection=g)

    # ---- 右边框（握持区）：牛头厂标 + REC 灯
    # **牛头直接用 detail_niulai 那只**（全作唯一出处，另画一个就会出现
    # "两只不一样的牛"）。它是"贴墙浮雕"、局部朝 -Y —— 正交相机正好在 -Y。
    # s 是半宽：右边框净宽 76mm，给 48mm 还剩 14mm 余量。
    # **别贪大** —— 60mm 那版几乎顶满边框，读成"贴了张贴纸"而不是"压了个厂标"。
    detail_niulai.nl_bull(g, M, loc=(x_r, EY, 0.0), rot=(0, 0, 0),
                          s=0.024, name="tb_bull", depth=0.0028)
    cyl("rec", r=0.0045, h=0.0018, rot=(90, 0, 0),
        loc=(x_r, EY, 0.235), material=M["rec"], collection=g, verts=16)
    box("plate_r", (0.030, 0.0012, 0.014), loc=(x_r, EY, -0.235),
        material=M["well"], collection=g, bevel=0.002)

    # ---- 上沿：散热槽（横着一排，长边有的是地方）
    for i in range(11):
        box("vent%d" % i, (0.020, 0.004, 0.0028),
            loc=(-0.35 + i * 0.07, yb - 0.002, BZ - 0.014),
            material=M["well"], collection=g)

    # ---- 顶边的按键：电源 + 音量。**都在顶边**，因为这台是横着端的 ——
    # 竖着拿的手机才把音量放侧边（build_phone 那样）。
    # **只让它露 4mm**：露多了在正交正视图里就是两块凭空浮着的灰板
    # （第一版露了 6mm，看着像贴上去的），露 4mm 才读成"边上的按键"。
    box("btn_pwr", (0.026, 0.0040, 0.0030), loc=(-0.52, 0, BZ + 0.0010),
        material=M["bezel"], collection=g, bevel=0.0012)
    for i, x in enumerate((0.44, 0.50)):
        box("btn_vol%d" % i, (0.018, 0.0040, 0.0030),
            loc=(x, 0, BZ + 0.0010), material=M["bezel"], collection=g,
            bevel=0.0012)

    # ---- 底边的扬声器开孔
    for i in range(8):
        cyl("spk%d" % i, r=0.0024, h=0.005, rot=(90, 0, 0),
            loc=(-0.063 + i * 0.018, 0, -BZ - 0.0009),
            material=M["well"], collection=g, verts=10)

    # ---- 两侧提手耳：这是端着走的现场机，跟值班室那台同一个零件
    for sx in (-1, 1):
        box("lug%d" % (sx + 1), (0.009, 0.014, 0.062),
            loc=(sx * (BX + 0.006), 0, 0), material=M["rubber"],
            collection=g, bevel=0.004)

    # ---- 四角橡胶护角：配发的工用机，不是自己买的。
    # 比机身略突出（+2.5mm），所以圆角轮廓上会看到四个小凸起。
    for sx in (-1, 1):
        for sz in (-1, 1):
            box("bump_%d%d" % (sx + 1, sz + 1), (0.040, D + 0.0025, 0.030),
                loc=(sx * (BX - 0.034), 0, sz * (BZ - 0.026)),
                material=M["rubber"], collection=g, bevel=0.013)
    # ---- 挂绳孔：值班配发机都拴一根绳。**打在左下角那块护角上**。
    cyl("lanyard_hole", r=0.0055, h=D * 4, rot=(90, 0, 0),
        loc=(-(BX - 0.034), 0, -(BZ - 0.026)), material=M["well"],
        collection=g, verts=16)

    # ---- 打光：跟前两台同一套（product light，配色是夜校那三光）
    gl = group("lights")
    for n, loc, sz, e, col in (
            ("key", (-1.30, -1.60, 1.10), (1.6, 1.2), 300, P["led"]),
            ("fill", (1.40, -1.30, -0.70), (1.8, 1.4), 80, P["accent"]),
            ("rim", (1.70, 0.80, 1.10), (1.2, 1.0), 220, P["street"]),
            ("top", (0.0, -0.8, 2.10), (2.4, 1.6), 55, P["led"])):
        area(n, loc, size=sz, energy=e, color=col, collection=gl)
        aim(bpy.data.objects[n], (0, 0, 0))
    # 屏幕自己往外打的一点冷光 —— 边框内沿吃到这个才像"屏幕亮着"
    area("scr", (cx, -D - 0.02, cz), rot=(-90, 0, 0), size=(1.15, 0.62),
         energy=26, color=P["led"], collection=gl)
    world((0.010, 0.012, 0.016), strength=1.0)

    # ---- 正交相机，正对机器：1 像素 = 1 毫米。
    # **ortho_scale 走长边**（Blender 的 sensor fit 是 AUTO，按长边定）。
    # 横图长边是宽，所以是 W —— 手机那台是竖的，那边用的是 H。
    c = camera(loc=(0, -3.0, 0), look_at=(0, 0, 0), focal=50)
    c.data.type = "ORTHO"
    c.data.ortho_scale = max(W, H) / 1000.0
    bpy.context.view_layer.update()
    return c


def main():
    build()
    render("ui/tablet_frame")
    save_blend("ui/tablet_frame")
    print("[tablet] 完成 %dx%d（横），屏幕开口 %dx%d @ (%d,%d)"
          % (W, H, SW, SH, SIDE, EDGE))


if __name__ == "__main__" or True:
    print("[build_tablet] 已载入。main()")
