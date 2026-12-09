"""
render_fix_room.py —— 维修室的两张**普通镜头**照片（不是 360 全景）

    D:/blender.exe -b --python art/script/headless.py -- fixroom

出到 `art/render/f2_eye/`，同时拷一份进 `2d/f2/`：

    fix_room.png        2880x1800   灯亮着
    fix_room_dark.png   2880x1800   停电，几乎全黑，只剩柜面指示灯和出口牌的绿

## 跟 fix.png（那张全景）什么关系

同一间屋、同一个眼高、同一套灯，**只有镜头不一样**：

    fix.png       等距柱状全景  360 x 120 度   给"站着转头看一圈"用
    fix_room.png  普通透视      90 x 64 度     给"从门口看进来"用

用户令 2026-09-01：「广度没有那么高的维修室照片」。全景那张为了把身后的门
也拍进去，代价是墙全是弯的、柜子被压成一条；这张换成 15 mm 普通镜头，
墙是直的，读起来才像**站在屋里**而不是**站在屋子正中转圈**。

## 取景（用户令 2026-09-01 第二版：**要包括门和架子**）

相机**站在南墙那道门洞里**（通东走廊的 core 门，玩家就是从这儿进来的），
平视往北看进屋子：

  · 左边缘   三台配电柜（西墙）—— 一排往里退，把视线带进屋
  · 正中     北头那一堆架子：钢货架、旧铁架、靠墙的梯子、贴墙的层板架
  · 右边缘   通东办公室那扇**虚掩着的门**（东墙，ajar 14 度）
  · 头顶     被拆开的天花风管从左上斜着退进去

## 为什么门只有一扇

这屋四面都有东西：配电柜在西墙、架子在北头、两扇门一南一东。
南门（core）和北头的架子从屋里看是**正相反的两个方向**，一张普通镜头装不下 ——
真要全包就只能退回 360 全景，而那正是这次要避开的。

所以把南门**变成机位**（站在门里往外拍，门框就是画面本身），
画里那扇门取东墙那扇。这样一张图里同时有：门、架子、柜子、风管。

## 焦距 18 mm，不是更广

第一版 20 mm（水平 84 度）站在屋子中间，只装得下柜子墙。
第二版试过 15 mm（100 度）：门和柜子都进来了，但边上那扇门被切掉半扇，
而且广角越大墙越斜，"广度没有那么高"这条要求就白提了。

最后的解法不是换镜头，是**换站位** —— 退进门洞里 0.75 米。
屋里所有东西离得更远、张角更小，最近那台柜子到东墙那扇门从 99 度收到 84 度，
18 mm（90 度）就够，两边还各余 3~5 度。

工程里的监控机位是 17 mm，所以这张跟它基本同宽；离 360 全景差得远。

## 关灯那张：**几乎全黑**（用户令 2026-09-01）

第一版只灭了顶灯，出口牌和门缝光还是把屋子照得挺清楚 —— 那读作"关了盏灯"，
不读作"停电了"。现在四件事一起做：

  1. 顶灯 —— 灯灭 + 灯罩换成不发光材质
     （只灭灯不换材质的话，天花上还挂着一条亮条，读作"灯亮着但不照亮"）
  2. 其余所有灯（出口牌 / 应急灯 / 门缝透进来的走廊光）压到 `DARK_KEEP`
  3. 环境 HDRI 从 0.08 压到 `DARK_HDRI`
  4. 曝光再往下 `DARK_EV` 档

**不做到纯黑**：留一点点是有理由的，也是必须的。
出口牌和应急灯本来就自带电池（断电才是它们存在的理由），柜面那排指示灯走的是
被监测回路 —— 它们的**自发光材质一个都没动**，所以黑屏里唯一还亮的就是
那几排红绿小点。纯黑的一张 PNG 既不吓人也没法用。
"""

import importlib
import os
import shutil
import sys

sys.path.insert(0, r"D:/godot/project/exp/art/script")

import _lib                       # noqa: E402
importlib.reload(_lib)
from _lib import *                # noqa: F403,E402

import _kit                       # noqa: E402
from _kit import mats_all         # noqa: E402

import build_f2                   # noqa: E402
importlib.reload(build_f2)

import bpy                        # noqa: E402

EYE = 1.62                        # 眼高，跟全景那张同一个数（render_f2_eye.EYE）
## **跟值班室（监控室）那张底图一个尺寸**（用户令 2026-09-01）。
## 2048x960 是工程的固定档（见 memory/texture-canonical-sizes 和
## `_lib.SIZES["office"]`），`office/room.png` / `look_back.png` / `blackout.png`
## 全是这个数。fix_room 是一间"站在里面左右看"的屋子，跟值班室是同一类东西，
## 尺寸就该同一档 —— 不同档的话两间屋的平移手感、每度多少像素全不一样。
##
## 比例从 16:10 变成 2.13:1 之后**横向一个像素都不动**（Blender 的 sensor_fit
## 是 AUTO，按长边定 FOV，长边一直是宽），只是上下各裁掉一截：
## 竖直视野从 64 度收到 50 度。
W_PX, H_PX = 2048, 960
FOCAL = 18.0                      # 水平 90 度，见文件头
SAMPLES = 96

## 相机站位和看向哪儿（房间局部坐标，屋心为原点）。
##
## 屋子 4.80 x 7.00 x 3.20：配电柜贴西墙 x=-2.22、y 从 -1.35 排到 0.85；
## 架子全在北头 y=+2.05..+3.05；core 门在南墙正中 (0, -3.50) 宽 1.4；
## offe 门在东墙正中 (2.40, 0) 宽 1.3。
##
## 机位**退进 core 门洞里 0.3 米**（门洞 1.4 宽 1.4 深，x 落在 -0.7..0.7 内），
## 往北偏西 4 度看。退进去这一下很值：屋里那些东西全都离得更远、张角更小，
## 于是 18 mm 就装得下，不用把镜头拉到 15。
## 门框本身刚好擦着画面四角过去，看不见框，但站位是"从门口看进去"的站位。
CAM_LOC = (-0.10, -3.80, EYE)
CAM_AIM = (-0.55, 2.68, 1.45)     # 略低于眼高：看屋子而不是看天花

## ---- 关灯那张的四个旋钮，见文件头
## 出口牌 / 应急灯 / 门缝光留多少（顶灯是直接归零，不走这个数）。
DARK_KEEP = 0.08
## 环境 HDRI 强度（亮的那张是 f2_fix 里给的 0.08）。
DARK_HDRI = 0.015
## 曝光再往下几档。
DARK_EV = 1.0

OUT_DIR = os.path.join(_lib.RENDER, "f2_eye")
TEX_DIR = os.path.join(_lib.TEXTURE, "f2")


def _blackout(M):
    """停电：顶灯归零、别的灯压到 DARK_KEEP、环境和曝光一起往下压。

    自发光**材质**一个都不动 —— 柜面那排红绿指示灯和出口牌的绿面
    是黑屏里唯一还亮的东西，也是这张图唯一的信息量。
    """
    off_lights, dimmed, off_tubes = 0, 0, 0
    for o in bpy.data.objects:
        if o.type == "LIGHT":
            if o.name.startswith("ledlight"):
                o.data.energy = 0.0
                off_lights += 1
            else:
                o.data.energy *= DARK_KEEP
                dimmed += 1
        elif o.type == "MESH" and o.name.startswith("leddif"):
            # led_linear 灯灭时用的就是这块材质，跟"本来就没开的那两条"一致
            o.data.materials.clear()
            o.data.materials.append(M["white"])
            off_tubes += 1

    # 环境光。**直接改 Background 节点的强度，不重调 world_hdri()** ——
    # 那个函数每次调用都会往世界里再塞一组 环境贴图/映射/纹理坐标 节点，
    # 调两次就多一份垃圾（最后一条连线赢，所以不会出错，但会越堆越多）。
    sc = bpy.context.scene
    bg = node_of(sc.world.node_tree, "ShaderNodeBackground") if sc.world else None
    if bg is not None:
        bg.inputs[1].default_value = DARK_HDRI
    sc.view_settings.exposure -= DARK_EV
    print("[fixroom] 停电：%d 盏顶灯归零、%d 盏压到 %.0f%%、%d 段灯罩不发光；"
          "HDRI -> %.3f，曝光 -> %+.2f；自发光材质（指示灯/出口牌）全留"
          % (off_lights, dimmed, DARK_KEEP * 100, off_tubes,
             DARK_HDRI, sc.view_settings.exposure))


## 站在门口那扇门本身，**渲这两张（以及 24 帧动图）之前要删掉**。
##
## 2026-09-02：给 f2_fix 的南墙门洞补了门扇（用户令"有门框的全部带门"）之后，
## 这两张图整个废了 —— 全画面就是一块绿墙。原因是 CAM_LOC 的 y = -3.80，
## 而这间屋半进深 3.50，也就是说**相机就站在那个门洞里**（见 CAM_LOC 上面
## 那句"从门口看进去"）。门扇在 y ≈ -3.44，正好糊在镜头前 36 厘米。
##
## 删掉是对的、不是权宜：人站在门口往里看，那扇门在自己身后（或身侧），
## 本来就不该出现在画面里。全景图那张相机站在屋子正中，照样看得见它。
DOOR_AT_CAM = "dr_core"


def drop_cam_door():
    """把 `DOOR_AT_CAM` 那扇门的所有零件从场景里删掉。build_fix_anim 也调它。"""
    gone = [o for o in bpy.data.objects
            if o.name == DOOR_AT_CAM or o.name.startswith(DOOR_AT_CAM + "_")]
    for o in gone:
        bpy.data.objects.remove(o, do_unlink=True)
    print("[fixroom] 删掉挡镜头的那扇门：%d 个零件" % len(gone))


def shoot(dark=False, preview=False):
    """建屋 -> 换普通镜头 -> 渲一张。`dark=True` 先停电。

    `preview=True` 出四分之一大小、低采样的小图，**只用来看构图**：
    改机位一次全尺寸要十几分钟，光为了确认"门有没有进画"不值当。
    预览图另存 `_preview` 后缀，不覆盖成品，也不往 2d/f2 里拷。
    """
    # **每次都重建**：关灯那张改了材质和灯能量，不重建的话亮的那张会被污染
    build_f2.ROOMS["fix"]()
    drop_cam_door()
    M = mats_all()
    if dark:
        _blackout(M)

    sc = bpy.context.scene
    # f2_fix 收尾时把相机设成了监控机位、engine 设成 EEVEE。
    # 这里覆盖：分辨率、采样、引擎、相机。
    # **曝光和 HDRI 只有停电那张动**，而且是在 `_blackout()` 里动的 ——
    # 放在这儿的话两张图会共用一套参数，就没法只改暗的那张。
    sc.render.resolution_x = W_PX // (4 if preview else 1)
    sc.render.resolution_y = H_PX // (4 if preview else 1)
    sc.render.engine = "CYCLES"
    sc.cycles.samples = 16 if preview else SAMPLES
    sc.cycles.use_denoising = True
    camera(loc=CAM_LOC, look_at=CAM_AIM, focal=FOCAL)
    bpy.context.view_layer.update()

    name = "fix_room_dark" if dark else "fix_room"
    import math
    hfov = math.degrees(2 * math.atan(18.0 / FOCAL))
    print("[fixroom] %s  %dx%d  焦距 %.0fmm(水平 %.0f°)  机位 (%.2f, %.2f, %.2f)"
          % (name + ("_preview" if preview else ""),
             sc.render.resolution_x, sc.render.resolution_y,
             FOCAL, hfov, *CAM_LOC))
    src = render("f2_eye/" + name + ("_preview" if preview else ""))
    if preview:
        return src
    dst = os.path.join(TEX_DIR, name + ".png")
    shutil.copyfile(src, dst)
    print("[fixroom] -> %s" % dst)
    return dst


def main(preview=False):
    if not os.path.isdir(TEX_DIR):
        raise SystemExit("没有 %s" % TEX_DIR)
    shoot(dark=False, preview=preview)
    shoot(dark=True, preview=preview)


if __name__ == "__main__":
    main()
