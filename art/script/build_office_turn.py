"""
build_office_turn.py —— 值班室**转身**用的 360° 全景条（art/render/office_turn/strip.png）

用户令 2026-09-12：「值班室玩家回头我想添加动画」+「要有动态模糊特效」，选的是**真渲**。

## 为什么是一张 360° 长条，不是一串帧

回头 = 相机绕竖轴转 180°。全景（等距柱状）相机绕竖轴转，画面里**每个像素都只是
横向平移**，没有任何形变 —— 所以整段转身其实是同一张 360° 长条上开一个窗口横着滑。

这样有三个好处：

  1. **一张图**（4915x960）而不是十几张全尺寸帧，磁盘和导入都省；
  2. **动态模糊是横向的、且长度可以现算** —— 每帧转过多少度 x 像素密度 = 模糊多少像素，
     比 Cycles 的运动模糊便宜得多也干净得多（Cycles 那种会带噪点），还能随时调；
  3. **玩家当时左右看到哪儿都成立**：起始角度就是他现在的角度，滑 180° 就完事。
     预渲成帧序列的话只有「正对前方」那一个角度是对的。

真正在屏幕上跑的是 `code/turn_anim.gd`（滑窗口 + 横向糊），这里只负责把料渲出来。

## 怎么把两个 .blend 合成一间屋

`build_office.py` 和 `build_look_back.py` 是**两个 scene**：前者相机朝 +Y 看办公室，
后者把「身后那间堆物间」建在相机前面（它自己的 +Y）。两边都只建了自己那一半，
中间隔着同一面墙（office 的 `wall_front` / look_back 的 `wall_near`，都在 y = -2.40）。

转身要从这面墙**穿过去**，所以这里：

  · 先 `build_office.build()` 建前半间（连同它的相机设置、门、走廊）；
  · 再把 look_back 的零件（外壳 / 杂物 / 玻璃 / 灯）建进同一个 scene，
    **绕相机竖轴转 180°** 挪到身后去；
  · 两半重叠的地板 / 吊顶 / 侧墙按 y 裁开，不然共面 z-fighting；
  · 中间那两面墙**不删，改成 `visible_camera = False`** —— 相机看得穿，
    光照 / 反弹 / 投影一律照旧。这是关键：两半的**布光一个数都没动**，
    所以长条两头截出来的画面跟现有的 room.png / look_back.png 基本对得上，
    转身开头结尾不会「跳一下」。（memory/char-cutout-full-body 那套 visible_camera 的老办法。）

## 堆物间是**黑的**

游戏里回头看到的是「一整块黑 + 亮着的窗户」（`code/look_back.gd`：默认全黑，
按住左键才拿手电筒照出一个洞）。`look_back/room.png` 是「手电筒照到的样子」，
所以它里面有一盏从玩家眼睛位置打出去的补光（`build_look_back.flash()`）。

转身这一段**不要那盏补光**，所以这里只建 `lights()`，不建 `flash()`。

★ 但这还不够：**身后那半边最后是在后期整块压黑的**（用户令 2026-09-12
「回头应该是整个全黑」）。只去掉补光之后，储物间里那扇窗、梯子、纸箱、锥桶
还是亮的（实测 |150..180| 度那一段平均亮度 60，跟正前方的 76 一个量级），
转过去会先亮一下再"啪"地接到全黑。压黑那一步在
`art/script/post_office_turn.py` 的 `back_black()`（按列乘 0，接缝羽化在
|90..105| 度那道隔墙上）—— **渲完一定要跑那个 post**，不然这条穿帮就回来了。
这儿渲出来的原片保持原样（art 是源、2d 是成品）。

在 Blender 里跑：
    D:/blender.exe -b --python art/script/headless.py -- officeturn
    D:/blender.exe -b --python art/script/headless.py -- officeturn preview   # 1/4 尺寸、低采样，验几何用
"""

import importlib
import math
import os
import sys

sys.path.insert(0, r"D:/godot/project/exp/art/script")
import bpy
import mathutils

import _lib
importlib.reload(_lib)
from _lib import *          # noqa: F403
import build_office
importlib.reload(build_office)
import build_look_back
importlib.reload(build_look_back)


# ================================================================ 尺寸
# 像素密度**必须跟现有全景一致**：2048 px / 150° = 13.653 px/°，
# 乘 360° = 4915.2 -> 取 4915（整条差 0.2 px，看不出来）。
# 高度和 vfov 照抄 office：SIZES["office"] = (2048, 960)，vfov = 150 x 960/2048。
SRC_W, SRC_H = 2048, 960
HFOV = build_office.HFOV                     # 150
STRIP_W = int(round(SRC_W * 360.0 / HFOV))   # 4915
STRIP_H = SRC_H
VFOV = HFOV * SRC_H / float(SRC_W)           # 70.3125

## 转身的轴心 = 玩家的眼睛（两个 .blend 共用同一个相机位）
CAM_LOC = build_office.CAM_LOC               # (0, -1.20, 1.15)
## 两半中间那面墙在哪儿（office 的 Y_FRONT / look_back 的 Y_NEAR，两边是同一个数）
Y_SPLIT = build_office.Y_FRONT               # -2.40


def _pivot_180():
    """绕相机竖轴转 180° 的变换矩阵。"""
    piv = mathutils.Vector((CAM_LOC[0], CAM_LOC[1], 0.0))
    R = mathutils.Matrix.Rotation(math.pi, 4, "Z")
    return (mathutils.Matrix.Translation(piv) @ R
            @ mathutils.Matrix.Translation(-piv))


def _clip_y(obj, ymin):
    """把一个盒子沿 y 裁到 [ymin, 上沿]（**转之前**的坐标系里）。

    地板 / 吊顶 / 侧墙两边都建了一整条，摞在一起会共面 z-fighting ——
    身后那一半只留超出分界墙的部分。

    **量尺寸走 bound_box 不走 dimensions**：对象刚建出来、depsgraph 还没刷之前
    `obj.dimensions` 读回来是 0，于是 new_half 算出来也是 0，这个函数当场返回、
    一个字都没改 —— 第一版就是这么"裁了个寂寞"的（渲出来身后那间屋的地板和侧墙
    整条压在办公室上面，把灯全挡了，前半间暗了一半）。"""
    ys = [(obj.matrix_world @ mathutils.Vector(c)).y for c in obj.bound_box]
    y0, y1 = min(ys), max(ys)
    half = (y1 - y0) / 2.0
    if half <= 0.001 or y1 <= ymin:
        return
    ny0 = max(y0, ymin)
    new_half = (y1 - ny0) / 2.0
    if new_half <= 0.001:
        return
    obj.scale.y = obj.scale.y * (new_half / half)
    obj.location.y += ((y1 + ny0) / 2.0) - ((y1 + y0) / 2.0)


def build(preview=False):
    # ---- 前半间：原样建（连 setup / 世界 / 相机都是 build_office 那一套）
    S1 = build_office.build()

    # ---- 后半间：只建零件，不走它的 build()（那里面 reset() 会把前半间清空）
    M2 = build_look_back.materials()
    g_room2 = group("lb_room")
    build_look_back.shell(M2, g_room2)
    build_look_back.window_frame(M2, g_room2)
    g_clutter2 = group("lb_clutter")
    build_look_back.clutter(M2, g_clutter2)
    g_glass2 = group("lb_glass")
    build_look_back.pane(M2, g_glass2)
    g_light2 = group("lb_lights")
    build_look_back.lights(M2, g_light2)
    # **不建 flash()** —— 那是手电筒那张图专用的补光，转身时身后是黑的

    # 刚建完必须刷一次 depsgraph，不然下面量 matrix_world / bound_box 全是旧的
    bpy.context.view_layer.update()

    # ---- 身后那间屋自带的「相机前面那面封光墙」删掉：转过去它会落在办公室正中间
    #      （y = 0），虽然相机看不见它，但**它照样挡光** —— 前半间会被它切成两半。
    #      两边的光封在哪儿由 office 自己的 wall_front 负责（下面改成看得穿）。
    for o in list(g_room2.all_objects):
        if o.name.split(".")[0] == "wall_near":
            bpy.data.objects.remove(o, do_unlink=True)

    # ---- 裁掉跟前半间重叠的那一段（还在 look_back 自己的朝向里，转之前裁）
    #      地板 / 吊顶 / 楼板收到分界墙外沿，侧墙收到分界墙内沿（跟前半间的侧墙接上）
    for o in list(g_room2.all_objects):
        nm = o.name.split(".")[0]
        if nm in ("floor", "ceiling", "slab"):
            _clip_y(o, 0.30)       # 转过去 = y' <= -2.70，正好接上前半间地板的边
        elif nm in ("wall_L", "wall_R"):
            _clip_y(o, 0.0)        # 转过去 = y' <= -2.40，跟前半间的侧墙接上

    # ---- 整体绕相机转 180°，挪到玩家身后
    T = _pivot_180()
    for g in (g_room2, g_clutter2, g_glass2, g_light2):
        for o in g.all_objects:
            if o.parent is None:
                o.matrix_world = T @ o.matrix_world

    # ---- 中间那两面墙：相机看得穿，但**照样挡光、照样反弹**
    hidden = 0
    for g, names in ((S1["room"], ("wall_front",)),):
        for o in g.all_objects:
            if o.name.split(".")[0] in names:
                o.visible_camera = False
                hidden += 1
    print("[turn] 分界墙改成看得穿：%d 面" % hidden)

    # ---- 一台 360° 的相机
    for o in list(bpy.data.objects):
        if o.type == "CAMERA":
            bpy.data.objects.remove(o, do_unlink=True)
    w = STRIP_W // 4 if preview else STRIP_W
    h = STRIP_H // 4 if preview else STRIP_H
    sc = bpy.context.scene
    sc.render.resolution_x = w
    sc.render.resolution_y = h
    # 身后那半间只有窗户那一点光，噪点最难看 —— 采样比 office 那 72 再高一档
    sc.cycles.samples = 16 if preview else 128
    cam = cam_pano(loc=CAM_LOC, hfov=360.0, vfov=VFOV, res=(w, h))
    print("[turn] 长条 %dx%d  hfov=360 vfov=%.3f  (%.4f px/度)"
          % (w, h, VFOV, w / 360.0))
    return dict(office=S1, lb_room=g_room2, lb_clutter=g_clutter2,
                lb_glass=g_glass2, lb_lights=g_light2, cam=cam)


def render_all(preview=False, save=True):
    S = build(preview=preview)
    render("office_turn/strip" + ("_preview" if preview else ""))
    if save and not preview:
        save_blend("office/office_turn")
    return S


if __name__ == "__main__":
    render_all(preview="preview" in sys.argv)
