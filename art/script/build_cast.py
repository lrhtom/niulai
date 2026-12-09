# -*- coding: utf-8 -*-
"""build_cast.py —— **角色表那七张全身像**（浏览器里那一页用）

    D:/blender.exe -b --python art/script/headless.py -- cast
    D:/blender.exe -b --python art/script/headless.py -- cast sheet   # 拼一张小样

产出 `art/render/cast/<id>.png`，同时直接写进 `2d/ui/os/cast/<id>.png`
（720x1200 RGBA 透明底）。

## 跟已有的两套角色图都不是一回事

    2d/char/<who>/cam0X.png   按**监控机位的透视**抠的，最大只有 82x122 px
    2d/ui/portrait/*.png      180x180 的**头肩**小头像（自定义夜 / 系统设置用）
    2d/ui/os/cast/*.png       ← 这一套：**整页立绘**，正脸全身

前两套都做不了整页立绘：一个太小、一个只有头。所以这里重渲。

## 正交相机，不是透视

跟 `build_papa_portrait.py` 同一条路：`ortho_scale` 就是画面覆盖多少米，
想让画面从脚底框到头顶就填「身高 x 1.15」，一次就准，不用像透视那样
反复试距离和焦距。代价是没有近大远小 —— 立绘本来就不该有。

## 朝向一只一个

相机固定站在 -Y 看向 +Y。库里大部分模型的**脸朝 -Y**（正对相机），
`yaw` 填 0；成年牛来是图生 3D 出来的那只，**脸朝 -X**，要绕 Z 转 +90
才转得过来（build_char.CHARS 那边记的是 `yaw0=270`，两处的公式不同号，
别照抄数字）。填错了渲出来是后脑勺 —— 所以先跑 `cast sheet` 出一张
七只并排的小样，一眼就看得出谁转反了。
"""

import importlib
import math
import os
import shutil
import sys

sys.path.insert(0, r"D:/godot/project/exp/art/script")

import bpy                                      # noqa: E402

import _lib                                     # noqa: E402
importlib.reload(_lib)
from _lib import *                              # noqa: F403,E402
import _kit                                     # noqa: E402
importlib.reload(_kit)
from _kit import *                              # noqa: F403,E402

PROJ = r"D:/godot/project/exp"
DEST_DIR = os.path.join(PROJ, "2d", "ui", "os", "cast")

## 出图尺寸。5:3 的竖幅 —— 页面上那一栏就是这个比例，
## 渲成 720x1200 让 Godot 那边**只会缩小不会放大**。
OUT_W, OUT_H = 720, 1200
SAMPLES = 96

## 一只一行：glb 文件名 / 身高(米，最大边归一化用) / 绕 Z 转多少度转成正脸。
## `lift` 是取景中心相对身高的偏移（0.5 = 正中）—— 四足的狼和趴着的蛇
## 重心低，框正中会在头顶留一大片空。
## `fit` 是画面覆盖多少倍身高（默认 1.16，四周留一点边）。
CAST = {
    "niulai":       dict(glb="niulai-front-reference-v1-v7.glb",
                         h=1.95, yaw=0.0, lift=0.52),
    "cats":         dict(glb="leopard-v5.glb", h=1.95, yaw=0.0, lift=0.52),
    "wolf":         dict(glb="wolf-v5.glb", h=2.10, yaw=0.0, lift=0.42),
    "cow":          dict(glb="cow-mother-v4.glb", h=2.00, yaw=0.0, lift=0.52),
    # 蛇**必须侧着看**。它是趴着的一条，正面看过去只有一根手指粗的一道 ——
    # 转 90 度让身子横过画面，再把取景放宽到 1.9 倍（`fit`）把长度框进来。
    "snack":        dict(glb="snake-v3.glb", h=1.50, yaw=90.0, lift=0.22,
                         fit=1.90),
    "papa":         dict(glb="papa-v2-rigged.glb", h=2.10, yaw=0.0, lift=0.52),
    "niulai_adult": dict(glb="niulai-adult-v1.glb", h=2.20, yaw=90.0,
                         lift=0.52),
}

## 三盏灯，**跟全作的三光对撞对齐**（memory/art-style-night-campus）：
## 冷白主光在左前上、暖橙补光在右后、顶上一条很弱的天光把轮廓提出来。
## 立绘要看得清，所以比场景里亮得多 —— 它不是夜景的一部分，
## 是"档案里贴的一张照片"。
KEY = dict(loc=(-2.6, -3.4, 2.9), e=900.0, col=(0.88, 0.93, 1.00), size=3.0)
FILL = dict(loc=(3.0, -1.4, 1.4), e=320.0, col=(1.00, 0.72, 0.42), size=2.4)
TOP = dict(loc=(0.0, -1.0, 4.2), e=260.0, col=(0.80, 0.86, 1.00), size=3.2)


def build(who):
    c = CAST[who]
    reset()
    g = group("cast")
    # **`drop` 不能少。** 库里那几个 glb 里除了角色还躺着一颗低模球
    # （原始文件的参考体），不扔掉的话 `target_size` 归一化的是"球 + 角色"
    # 的总包围盒 —— 渲出来是一颗占满画面的白球，角色缩到看不见。
    # 这张名单直接用 build_char 那份（同一批模型、同一个坑）。
    o = import_model("niulai", loc=(0.0, 0.0, 0.0), target_size=c["h"],
                     collection=g, name="who", file=c["glb"],
                     drop=("棱角球", "Icosphere", "Sphere"))
    if o is not None:
        o.rotation_euler[2] = math.radians(c["yaw"])
    for spec in (KEY, FILL, TOP):
        area("l_%d" % id(spec), spec["loc"], size=(spec["size"], spec["size"]),
             energy=spec["e"], color=spec["col"], collection=g)
        # 面光默认朝自己的 -Z 出光，得让它看向模型 —— 直接用 track 太重，
        # 这里用"看向原点上方一点"的欧拉角算一次。
        lo = spec["loc"]
        d = (0.0 - lo[0], 0.0 - lo[1], c["h"] * c["lift"] - lo[2])
        n = math.sqrt(sum(v * v for v in d)) or 1.0
        lamp = bpy.data.objects["l_%d" % id(spec)]
        lamp.rotation_euler = (math.acos(max(-1.0, min(1.0, -d[2] / n))),
                               0.0, math.atan2(-d[0], d[1]))
    return c


def shoot(who, out_rel, w=OUT_W, h=OUT_H, samples=SAMPLES):
    c = build(who)
    sc = setup((w, h), samples=samples, transparent=True, engine="CYCLES",
               exposure=0.0)
    sc.cycles.max_bounces = 4
    cam = camera(loc=(0.0, -8.0, c["h"] * c["lift"]),
                 look_at=(0.0, 0.0, c["h"] * c["lift"]), focal=50.0)
    cd = cam.data
    cd.type = "ORTHO"
    # 竖幅：ortho_scale 管的是**长边**，也就是画面的高度覆盖多少米。
    cd.ortho_scale = c["h"] * float(c.get("fit", 1.16))
    bpy.context.view_layer.update()
    return render(out_rel)


def main(sheet=False, only=None):
    os.makedirs(DEST_DIR, exist_ok=True)
    names = [only] if only else list(CAST)
    if sheet:
        # 小样：一只 240x400，横着拼七张，只为看朝向对不对
        paths = []
        for k in names:
            paths.append(shoot(k, "cast_sheet/" + k, 240, 400, 24))
        try:
            from PIL import Image
            ims = [Image.open(p).convert("RGBA") for p in paths]
            out = Image.new("RGBA", (240 * len(ims), 400), (24, 26, 30, 255))
            for i, im in enumerate(ims):
                out.alpha_composite(im, (240 * i, 0))
            p = os.path.join(RENDER, "cast_sheet", "_sheet.png")
            out.convert("RGB").save(p)
            print("[cast] 小样 -> %s" % p)
        except ImportError:
            print("[cast] 没有 PIL，小样没拼")
        return
    for k in names:
        p = shoot(k, "cast/" + k)
        d = os.path.join(DEST_DIR, k + ".png")
        shutil.copyfile(p, d)
        print("[cast] %-14s -> %s  %.0f KB"
              % (k, d, os.path.getsize(d) / 1024.0))


print("[build_cast] 已载入。main() / main(sheet=True)")
