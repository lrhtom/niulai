"""
build_start_addon.py —— start 场景（B1 活动室）的**补件**，单出一个小 glb

    3d/start_addon.glb   ->  start.tscn 里当 PackedScene 实例挂上去

装两样东西：
  · 牛来主题装潢（海报 / 三角旗 / 吉祥物浮雕）
  · 前墙右侧的**安全出口**（用户令 2026-08-30）—— 门 + 应急指示灯，
    「退出」那个热点就摆在它前面，点门=退出游戏。

跑：
    D:/blender.exe -b --python art/script/build_start_addon.py

## 为什么不直接改 start_room.glb

`start.tscn` 用的是**实时 3D**，房间是 `3d/start_room.glb` 的 **instance 引用**，
而且场景里对它的子节点做了一堆**材质覆盖**（电梯门那套 eledoor_*、
地面 room_floor_*），碰撞则是逐物手摆的 BoxShape3D。重导那个 56 MB 的 glb 要冒
三重险：① 覆盖是按节点路径匹配的，节点一改就掉；② 导出前还得复刻
"贴图先降到 1024" 那一步（那步只写在 build_beginning_floor 的文件头里，
脚本里没有），漏了就是 95 MB；③ 一次全量导出失败，整个开场屏就没了。

装潢是**纯附加**的东西，单出一个几十 KB 的小 glb 挂上去，
上面三条全都不沾。房间本体一个字节都不用动。

## 只放**不需要碰撞**的东西

start.tscn 的碰撞是一个物件配一个 BoxShape3D 手摆的。所以这里只挂
**墙上的海报**和**天花下的三角旗** —— 前者贴着墙（玩家本来就被墙挡住），
后者在 2.5 米高（玩家视点 1.62）。落地立牌需要单配碰撞盒，先不放；
何况这屋里已经有一尊 1.4 米的牛来雕像当落地元素了（build_beginning_floor.statue）。

## 坐标系跟 build_beginning_floor 一致

    W=7.20 -> x∈[-3.6, 3.6]   D=11.00 -> y∈[-5.5, 5.5]   H=2.72
墙内表面就是 ±3.6 / ±5.5（room_shell 的墙盒在外侧）。

避开的东西：左墙有 power_box(y=4.35) / fire_alarm(y=-3.60) / 货架(y=1.75~3.30)，
右墙有 wall_clock(y=3.95) 和两簇掉漆(y=-0.4~1.5、1.9~2.7)，
天花两排日光灯在 x=-1.70/1.60、y=-3.0/-0.1/2.8、底面 z=2.564。
"""

import importlib
import os
import sys

import bpy

sys.path.insert(0, r"D:/godot/project/exp/art/script")
import _lib                                                  # noqa: E402
importlib.reload(_lib)
from _lib import *          # noqa: F403,E402
import _kit                                                  # noqa: E402
importlib.reload(_kit)
from _kit import *          # noqa: F403,E402
import detail_niulai as NL                                   # noqa: E402
importlib.reload(NL)

OUT = r"D:/godot/project/exp/3d/start_addon.glb"

H = 2.72
HX, HY = 3.60, 5.50

## 墙上三张海报。图跟办公室 / 11 间监控房**全不重样**（用户令）。
## rot 用 detail_niulai 那四个常量：左墙 +90、右墙 -90。
POSTERS = [
    # 左墙：一横一方
    dict(loc=(-HX + 0.012, -1.10, 1.62), w=0.78, h=0.56, rot=NL.LEFT,
         img="still_douban_07", name="nlst_p1"),
    dict(loc=(-HX + 0.012, 0.40, 1.62), w=0.70, h=0.62, rot=NL.LEFT,
         img="still_douban_05", name="nlst_p2"),
    # 右墙：挑掉漆那两簇之外的位置
    dict(loc=(HX - 0.012, -2.90, 1.60), w=0.76, h=0.55, rot=NL.RIGHT,
         img="still_douban_10", name="nlst_p3"),
]

## 后墙（电梯那面）左侧一个吉祥物浮雕。那面墙是**视线终点** ——
## 相机朝它看、门口还有一盏筒灯打亮，是全屋最值得放东西的位置。
## x 选 -3.00 是为了躲开 wall_dressing 那两张白纸通知（-2.45/-2.05）
## 和电梯门洞（0.05~2.25）；y 用真墙面 5.5 减掉浮雕自己的半厚。
RELIEF = dict(loc=(-3.00, HY - 0.025, 1.45), s=0.32, rot=NL.BACK,
              depth=0.05, name="nlst_bull")

## ---- 安全出口（用户令 2026-08-30「退出按钮下面应该是一个安全出口」）
##
## 位置：前墙**右侧**那块空当。前墙中间被「计算机学会」横幅占了
## （x -2.25~2.25、z 0.80~2.76），左侧又有一簇掉漆（x -2.30~-1.60），
## 只有右边 x 2.25~3.6 这 1.35 米是干净的。门连门套宽 0.88+2*0.09=1.06，
## 摆在 2.95 两边各留 12 厘米。
EXIT_X = 2.95
EXIT_W = 0.88
EXIT_H = 2.10
## 门芯正面贴着墙内表面（-5.5）往里 21mm，就是门芯自己的半厚
EXIT_Y = -HY + 0.03
EXIT_SIGN_Z = 2.34          # 门套顶在 2.20，指示灯挂它上面

## ---- 回家的门（用户令 2026-09-03「离开的门旁边(镜像位置)添加一个回家的门」）
##
## 摆在安全出口的**镜像位置**：x = -EXIT_X。前墙左侧那块空当刚好够 ——
## 门连门套 1.06 米，摆在 -2.95 就是 -3.48~-2.42，左边到墙角（-3.60）还有
## 12 厘米，右边离那簇掉漆（-2.30 起）还有 12 厘米，两头都不碰。
##
## **门型跟安全出口一模一样**：同一栋楼的同一批门，换个样式反而奇怪。
## 两扇门靠**灯的颜色**和牌子上的字区分（绿 = 退出游戏，暖琥珀 = 回家）——
## 那两样都在 start.tscn 里，不在这个 glb 里。
##
## **不给它配 exit_sign**：那是绿色的安全出口灯，挂在回家的门上会被读成
## "第二个安全出口"。它的照明在 Godot 那边用一盏暖色 OmniLight3D 打。
HOME_X = -EXIT_X

## 两道横跨房间的三角旗。z 取 2.50：日光灯底面在 2.564，
## 玩家视点 1.62，挂在这个高度既不穿灯也不糊脸。
BUNTING = [
    dict(x0=-3.30, x1=3.30, y=-1.60, z=2.50, n=11, sag=0.13, size=0.075,
         name="nlst_fa"),
    dict(x0=-3.30, x1=3.30, y=1.40, z=2.50, n=11, sag=0.13, size=0.075,
         name="nlst_fb"),
]


def _mirror_y(g, before, c):
    """把这一批新建的物件绕 y=c 平面镜像。

    `door_set` / `exit_sign` 是按**房间在 -Y 那一侧**写死的（门把手在
    y-0.055、门禁在 y-0.04、指示灯发光面在 y-0.032）。这间屋的前墙在
    y=-5.5，房间在它的 **+Y** 侧，正好反过来 —— 直接摆的话把手和指示灯
    全埋进墙里。传 `rot=(0,0,180)` 也纠不过来：那些偏移是按**世界轴**算的，
    转零件不动偏移（跟 detail_niulai._rot_xy 那条注释是同一个坑）。

    好在这些零件在 Y 方向**全是对称的**盒子和圆柱，所以只要把**位置**
    反射过去就等于整体镜像 —— 形状不用动，也就不会出现负缩放翻法线、
    glTF 导出后正反面发黑那类问题。
    """
    for o in g.objects:
        if o.name not in before:
            o.location.y = 2.0 * c - o.location.y


def build():
    reset()
    setup("screen", samples=32, engine="EEVEE")
    bpy.context.scene.name = "start addon"
    M = mats_all()
    NL.nl_mats(M)
    g = group("niulai")
    for p in POSTERS:
        p = dict(p)
        NL.nl_poster(g, M, p.pop("loc"), rot=(0, 0, p.pop("rot")), **p)
    for b in BUNTING:
        NL.nl_bunting(g, M, **b)
    r = dict(RELIEF)
    NL.nl_bull(g, M, r.pop("loc"), rot=(0, 0, r.pop("rot")), **r)

    # ---- 安全出口：**用库里现成的 door_set + exit_sign**，不另造轮子。
    # 建完整体绕门面镜像一次，理由见 _mirror_y。
    before = set(o.name for o in g.objects)
    door_set(g, M, (EXIT_X, EXIT_Y, 0.0), w=EXIT_W, h=EXIT_H, glazed=True)
    # exit_sign 会顺手建一盏面光。glTF 不支持面光、导出也关着 export_lights，
    # 所以它到不了 Godot —— 绿光全靠 M["exit"] 那个 mat_emit 的自发光，
    # 那个是能过 glTF 的（emissive）。
    exit_sign(g, M, (EXIT_X, EXIT_Y, EXIT_SIGN_Z))
    # 回家的门：同一批门、镜像位置、不配安全出口灯（见 HOME_X 那段）。
    # 放在 _mirror_y 之前 —— 它跟安全出口一样是按"房间在 -Y 侧"写死的，
    # 得跟着一起镜像回来，不然把手和门禁会埋进墙里。
    door_set(g, M, (HOME_X, EXIT_Y, 0.0), w=EXIT_W, h=EXIT_H, glazed=True)
    _mirror_y(g, before, EXIT_Y)
    return g


MAX_TEX = 1024


def shrink_images():
    """导出前把贴图降到 MAX_TEX。

    安全出口那扇门用的是库里的 PBR 材质（alu / ply / white / glass_dark /
    steel），PolyHaven 那批是 2K~4K 的。不降的话这个几十 KB 的补件 glb
    会被撑到 6.5 MB —— 而门在画面里也就巴掌大。
    build_beginning_floor 的文件头记的"贴图先降到 1024 再导"说的就是这件事，
    只是那边没写进脚本，这里补上。

    海报那三张本来就 ≤768，跳过。
    """
    n = 0
    for im in bpy.data.images:
        w, h = im.size
        if max(w, h) <= MAX_TEX or w == 0:
            continue
        f = MAX_TEX / float(max(w, h))
        im.scale(max(1, int(w * f)), max(1, int(h * f)))
        n += 1
    print("[start_addon] 降采样贴图 %d 张 -> 最长边 %d" % (n, MAX_TEX))


def export():
    shrink_images()
    # 导出参数跟 build_beginning_floor 文件头里那套一致。
    # **export_lights / export_cameras 必须 False**：面光 glTF 不支持，
    # 唯一能过去的 spot 会被换算成坎德拉，把场景冲白（那边踩过）。
    # 这个 glb 本来也没有灯，写死是防止以后有人往里加。
    bpy.ops.export_scene.gltf(filepath=OUT, export_format="GLB",
                              export_image_format="JPEG",
                              export_jpeg_quality=88,
                              export_lights=False, export_cameras=False,
                              export_apply=True, export_yup=True)
    print("[start_addon] -> %s  %.0f KB"
          % (OUT, os.path.getsize(OUT) / 1024.0))


if __name__ == "__main__" or True:
    g = build()
    n = len([o for o in bpy.context.scene.objects])
    pics = [o.name for o in bpy.context.scene.objects if o.name.endswith("_img")]
    print("[start_addon] 物件 %d 个，海报 %d 张 %s" % (n, len(pics), pics))
    export()
