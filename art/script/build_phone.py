"""
build_phone.py —— **牛来手机**：2F 上代替监控平板的那台机器，3D 建模 + 渲染

产出 art/render/ui/phone_frame.png（820x1480，透明底），
再由 post_phone.py 加丝印、加颗粒，落到 **2d/f2/phone.png**（用户令）。

## 竖着拿（用户令 2026-08-31）

第一版建成了横的 —— 理由是"替平板，平板是横的、画面源也是横的"。
用户要竖的，那就是竖的：**这是手机，握姿是竖的**，横过来那版看着像块小平板。

竖屏反而更顺：720x1280 是真实存在的手机分辨率，而且屏幕这么高，
2F 地图（920x560）按宽度铺进去只占上面 438 px，**下面还剩 842 px 给控件**
（房间列表、电量、信号、切换键）—— 横屏那版没有这块地方。

## 屏幕开口 720x1280，一个像素都不许差

    画布 820x1480    开口 720x1280
    开口在 (50, 80) - (770, 1360)
    => 左右边框各 50 px，额头 80 px，下巴 120 px
    => 3D 里 X -0.360..0.360、Z -0.620..0.660（1 像素 = 1 毫米）

**下巴比额头厚**是故意的：厂标（牛头）和丝印都印在下巴上，额头只放
听筒/摄像头/状态灯。这也正好是廉价工用机的长相。

边框内沿往里压 LIP=4mm，保证取整误差不会露出透明缝 —— 跟平板一个道理。
画面是**盖在这张图上面**的（同 build_monitor 的层序），所以开口里画什么都会被盖掉。

## 跟平板是同一家公司的东西

材质、灯光、配色全部照抄 build_monitor.py：一样的深灰壳、拉丝铝边框、
一样那四盏产品光（冷白主光 + 青补 + 橙轮廓）。**不该看着像两个游戏里的道具**。
区别在造型语言：平板是工业设备（提手耳、护角、散热槽），手机是配发的员工机
（挂绳孔、听筒、摄像头、侧键），下巴压一个牛头浮雕当厂标。

牛头直接用 detail_niulai.nl_bull —— 全作的牛头只有那一处出处，
另画一个就会出现"两只不一样的牛"。

跑：D:/blender.exe -b --python art/script/headless.py -- phone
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

W, H = 820, 1480                       # 画布 = 毫米（竖着）
SW, SH = 720, 1280                     # 屏幕开口
FOREHEAD, CHIN = 80, 120               # 额头 / 下巴，单位 px = mm

# 画布左上角是 (0,0)；3D 里原点在画布正中，+Z 朝上、+X 朝右。
SX0, SX1 = -SW / 2000.0, SW / 2000.0                  # -0.360 .. 0.360
SZ1 = H / 2000.0 - FOREHEAD / 1000.0                  #  0.660（开口上沿）
SZ0 = SZ1 - SH / 1000.0                               # -0.620（开口下沿）
LIP = 0.004                            # 边框内沿往里压 4mm，防止露缝

## **机身要比画布小一圈。** 顶满画布的话圆角、护角、侧键全被裁在边界外，
## 渲出来是一块四四方方的板（第一版就这么翻过一次）。留 20 px。
MARGIN = 0.020
BX, BZ = W / 2000.0 - MARGIN, H / 2000.0 - MARGIN

D = 0.0055                             # 机身半厚 —— 手机比平板薄得多

## 正面几层的 Y。相机在 -Y 看过来，**越负越靠前**。
## 玻璃要摆在机身正面**之前**，摆之后会被机身自己的正面盖住，
## 渲出来是一整块灰板（第一版的第二个坑）。
Y_WELL = -D - 0.0010                   # 熄屏的黑面
Y_GLASS = -D - 0.0018                  # 盖在上面的玻璃
Y_BEZ = -D - 0.0028                    # 边框最靠前，围出一圈唇


def materials():
    M = mats_all()
    # 跟平板同一套（build_monitor.materials）——同一家公司发的东西
    M["shell"] = mat("ph_shell", base=(0.021, 0.023, 0.027), rough=0.58,
                     spec=0.22)
    M["bezel"] = mat_brushed_alu("ph_bezel", base=(0.062, 0.066, 0.074),
                                 rough=0.42)
    M["well"] = mat("ph_well", base=(0.008, 0.009, 0.012), rough=0.88)
    M["glass"] = mat("ph_glass", base=(0.010, 0.012, 0.016), rough=0.07,
                     spec=0.55)
    M["rubber"] = mat("ph_rubber", base=(0.030, 0.032, 0.036), rough=0.95,
                      spec=0.08)
    M["led"] = mat_emit("ph_led", color=P["exit"], strength=7.0)
    M["rec"] = mat_emit("ph_rec", color=(1.0, 0.16, 0.16), strength=6.0)
    M["accent"] = mat_emit("ph_accent", color=P["accent"], strength=2.2)
    M["lens"] = mat("ph_lens", base=(0.010, 0.012, 0.020), rough=0.10,
                    spec=0.70)
    detail_niulai.nl_mats(M)           # 牛头那几个色
    return M


def build():
    reset()
    sc = setup("cam", samples=160, transparent=True, engine="CYCLES",
               exposure=-0.55)
    sc.render.resolution_x, sc.render.resolution_y = W, H
    M = materials()
    g = group("phone")

    cx, cz = (SX0 + SX1) / 2, (SZ0 + SZ1) / 2
    hx, hz = (SX1 - SX0) / 2, (SZ1 - SZ0) / 2
    yb = Y_BEZ

    # 额头 / 下巴的**中线**（不是边界）。开口上沿到机身上沿之间那一条。
    z_top = (BZ + cz + hz - LIP) / 2.0
    z_chin = ((cz - hz + LIP) - BZ) / 2.0

    # ---- 机身：一块圆角很大的薄板。
    # bevel 给到 22mm —— 手机的圆角比平板夸张得多，这是它最好认的一处轮廓。
    box("shell", (BX, D, BZ), loc=(0, 0, 0), material=M["shell"],
        collection=g, bevel=0.022)
    # 背面收一点腰，侧面才有层次（同平板）
    box("shell_back", (BX - 0.010, 0.0018, BZ - 0.010), loc=(0, D, 0),
        material=M["bezel"], collection=g, bevel=0.016)

    # ---- 屏幕井 + 玻璃
    box("well", (hx + 0.006, 0.0004, hz + 0.006), loc=(cx, Y_WELL, cz),
        material=M["well"], collection=g)
    box("glass", (hx, 0.0004, hz), loc=(cx, Y_GLASS, cz),
        material=M["glass"], collection=g)

    # ---- 边框：四条围着开口。内沿压 LIP，外沿到机身边。
    t = 0.0035
    box("bz_t", (BX, t / 2, (BZ - (cz + hz - LIP)) / 2),
        loc=(0, yb, z_top), material=M["bezel"], collection=g, bevel=0.002)
    box("bz_b", (BX, t / 2, ((cz - hz + LIP) + BZ) / 2),
        loc=(0, yb, z_chin), material=M["bezel"], collection=g, bevel=0.002)
    box("bz_l", ((cx - hx + LIP + BX) / 2, t / 2, hz),
        loc=((cx - hx + LIP - BX) / 2, yb, cz), material=M["bezel"],
        collection=g, bevel=0.002)
    box("bz_r", ((BX - (cx + hx - LIP)) / 2, t / 2, hz),
        loc=((BX + cx + hx - LIP) / 2, yb, cz), material=M["bezel"],
        collection=g, bevel=0.002)

    EY = yb - 0.0012                   # 比边框再靠前一点点，才浮得出来

    # ---- 额头：摄像头 / 听筒 / 状态灯，横着一排
    cyl("cam_ring", r=0.0115, h=0.0016, rot=(90, 0, 0),
        loc=(-0.120, EY + 0.0004, z_top), material=M["bezel"], collection=g,
        verts=24)
    cyl("cam_lens", r=0.0076, h=0.0018, rot=(90, 0, 0),
        loc=(-0.120, EY, z_top), material=M["lens"], collection=g, verts=24)
    # 听筒条：**横的**，手机最好认的特征之一
    box("earpiece", (0.048, 0.0010, 0.0045), loc=(0, EY, z_top),
        material=M["well"], collection=g, bevel=0.0015)
    cyl("led", r=0.0040, h=0.0016, rot=(90, 0, 0),
        loc=(0.120, EY, z_top), material=M["led"], collection=g, verts=16)

    # ---- 下巴：牛头厂标（居中）+ 两侧各一个小件
    # **牛头直接用 detail_niulai 那只**（全作唯一出处，另画一个就会出现
    # "两只不一样的牛"）。它是"贴墙浮雕"、局部朝 -Y —— 正交相机正好在 -Y。
    # s 是**半宽**，0.020 = 40mm，落在 100mm 高的下巴里还留得下余量。
    detail_niulai.nl_bull(g, M, loc=(0, EY, z_chin), rot=(0, 0, 0),
                          s=0.020, name="ph_bull", depth=0.0024)
    cyl("rec", r=0.0040, h=0.0016, rot=(90, 0, 0),
        loc=(-0.140, EY, z_chin), material=M["rec"], collection=g, verts=16)
    box("strip", (0.026, 0.0010, 0.0030), loc=(0.140, EY, z_chin),
        material=M["accent"], collection=g)

    # ---- 侧键：电源在右侧、音量在左侧（竖着拿的标准布局）
    box("btn_pwr", (0.0035, 0.0035, 0.034), loc=(BX + 0.0016, 0, 0.20),
        material=M["bezel"], collection=g, bevel=0.0012)
    for i, z in enumerate((0.24, 0.185)):
        box("btn_vol%d" % i, (0.0035, 0.0035, 0.026),
            loc=(-BX - 0.0016, 0, z), material=M["bezel"], collection=g,
            bevel=0.0012)

    # ---- 底边的扬声器开孔
    for i in range(6):
        cyl("spk%d" % i, r=0.0022, h=0.004, rot=(90, 0, 0),
            loc=(-0.045 + i * 0.018, 0, -BZ - 0.0008),
            material=M["well"], collection=g, verts=10)

    # ---- 四角橡胶护角：这是配发的工用机，不是自己买的。
    # 比机身略突出（+4mm），所以圆角轮廓上会看到四个小凸起。
    for sx in (-1, 1):
        for sz in (-1, 1):
            box("bump_%d%d" % (sx, sz), (0.024, D + 0.0016, 0.030),
                loc=(sx * (BX - 0.020), 0, sz * (BZ - 0.026)),
                material=M["rubber"], collection=g, bevel=0.011)
    # ---- 挂绳孔：值班配发机都拴一根绳。**打在左下角那块护角上**。
    cyl("lanyard_hole", r=0.0050, h=D * 4, rot=(90, 0, 0),
        loc=(-(BX - 0.020), 0, -(BZ - 0.026)), material=M["well"],
        collection=g, verts=16)

    # ---- 打光：跟平板同一套（product light，但配色是夜校那三光）
    gl = group("lights")
    for n, loc, sz, e, col in (
            ("key", (-1.30, -1.60, 1.10), (1.6, 1.2), 300, P["led"]),
            ("fill", (1.40, -1.30, -0.70), (1.8, 1.4), 80, P["accent"]),
            ("rim", (1.70, 0.80, 1.10), (1.2, 1.0), 220, P["street"]),
            ("top", (0.0, -0.8, 2.10), (2.4, 1.6), 55, P["led"])):
        area(n, loc, size=sz, energy=e, color=col, collection=gl)
        aim(bpy.data.objects[n], (0, 0, 0))
    # 屏幕自己往外打的一点冷光 —— 边框内沿吃到这个才像"屏幕亮着"
    area("scr", (cx, -D - 0.02, cz), rot=(-90, 0, 0), size=(0.60, 1.05),
         energy=26, color=P["led"], collection=gl)
    world((0.010, 0.012, 0.016), strength=1.0)

    # ---- 正交相机，正对机器：1 像素 = 1 毫米。
    # **ortho_scale 走长边**（Blender 是按 sensor fit AUTO 取长边的），
    # 竖图长边是高，所以用 H 不是 W —— 用 W 的话整台机器会被放大 1.8 倍出血。
    c = camera(loc=(0, -3.0, 0), look_at=(0, 0, 0), focal=50)
    c.data.type = "ORTHO"
    c.data.ortho_scale = max(W, H) / 1000.0
    bpy.context.view_layer.update()
    return c


def main():
    build()
    render("ui/phone_frame")
    save_blend("ui/phone_frame")
    print("[phone] 完成 %dx%d（竖），屏幕开口 %dx%d @ (%d,%d)"
          % (W, H, SW, SH, (W - SW) // 2, FOREHEAD))


if __name__ == "__main__" or True:
    print("[build_phone] 已载入。main()")
