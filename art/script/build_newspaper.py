# -*- coding: utf-8 -*-
"""
build_newspaper.py —— 舆论结局那张报纸（**Blender 渲的实物**：折痕、卷边、灯光都是真的；memory/art-pipeline-blender-first）

用户令 2026-09-11 深夜：
    「打过boss后 解锁舆论结局 搞一个报纸上面写 牛来首席ai训练师被指控人工智能伦理罪
      牛来有限公司陷入大范围与永久的舆论 然后播放滚动列表+感谢游玩」「这个是新场景」

    python art/script/gen_newspaper_tex.py                          # 先出版面贴图（art/render/opinion/_tex/）
    D:/blender.exe -b --python art/script/headless.py -- opinion    # -> art/render/opinion/newspaper.png（透明底）
    D:/blender.exe -b --python art/script/headless.py -- opinion preview
    python art/script/post_opinion.py                               # -> 2d/ending/opinion/newspaper.png + layout.json

## 为什么字的位置不用投影

**正交相机正上方往下拍**，纸平铺在画面正中、四周各留 2%（`SIZES["newspaper"]` = 贴图 x 1.04）。
页面像素 (u, v) 在渲出来的图里就是 (MX + u, MY + v)，报头 / 大标题 / 副标题那三块留白直接从
gen_newspaper_tex 的 layout.json 平移过去（post_opinion.py 做）。折痕 / 卷边只在 z 上起伏几毫米到几厘米，
正交拍下去 x、y 不动，字块的位置就不跑。
"""
import math
import os

import bpy

import _lib as L

OUT = "opinion"
TEX = os.path.join(L.RENDER, "opinion", "_tex", "page.png")
## 纸多大（米）：跟贴图 1400x1960 一比一（1 px = 1 mm）
PW, PH = 1.40, 1.96


def _paper():
    bpy.ops.mesh.primitive_grid_add(x_subdivisions=140, y_subdivisions=196, size=1.0, calc_uvs=True)
    ob = bpy.context.object
    ob.name = "paper"
    for v in ob.data.vertices:
        x = v.co.x * PW
        y = v.co.y * PH
        z = 0.0
        # 横着对折过一次：中线往下凹一道（报纸是对折着卖的）
        d = abs(y) / 0.05
        z -= 0.014 * max(0.0, 1.0 - d) ** 2
        # 对折线两边各鼓一点
        z += 0.010 * math.exp(-((abs(y) - 0.18) / 0.14) ** 2)
        # 右下角往上卷
        cx = max(0.0, (x - 0.32) / 0.38)
        cy = max(0.0, (-y - 0.55) / 0.43)
        z += 0.13 * (cx * cy) ** 1.4
        # 左上角轻轻翘
        z += 0.02 * max(0.0, (-x - 0.45) / 0.25) * max(0.0, (y - 0.7) / 0.28)
        # 整张纸轻微起伏
        z += 0.005 * math.sin(x * 7.0 + 1.3) * math.sin(y * 5.0)
        v.co = (x, y, z)
    for p in ob.data.polygons:
        p.use_smooth = True
    L.assign(ob, L.mat_picture("np_page", TEX, rough=0.9, value=1.0))
    return ob


def build(preview=False):
    if not os.path.exists(TEX):
        raise SystemExit("[newspaper] 先跑 python art/script/gen_newspaper_tex.py")
    L.reset()
    w, h = L.SIZES["newspaper"]
    if preview:
        w, h = w // 4, h // 4
    L.setup((w, h), samples=16 if preview else 96, transparent=True, engine="CYCLES",
            view="Standard", look="None", exposure=0.0)
    L.world(color=(0.03, 0.03, 0.035), strength=0.4)
    _paper()
    # 主光：左上一块面光，**压低了斜着扫过去** —— 对折线和卷边才有明暗（第一版从头顶打，纸平得像贴图）
    key = L.area("key", loc=(-2.3, 1.5, 1.15), size=(1.6, 1.6), energy=240.0, color=(1.0, 0.96, 0.90))
    L.aim(key, (0.2, -0.2, 0.0))
    fill = L.area("fill", loc=(1.8, -1.2, 2.4), size=(3.0, 3.0), energy=45.0, color=(0.90, 0.94, 1.0))
    L.aim(fill, (0.0, 0.0, 0.0))
    cam_data = bpy.data.cameras.new("np_cam")
    cam_data.type = "ORTHO"
    cam_data.ortho_scale = PH * 1.04          # 竖幅：正交宽度按长边（高）算
    cam = bpy.data.objects.new("np_cam", cam_data)
    bpy.context.scene.collection.objects.link(cam)
    cam.location = (0.0, 0.0, 4.0)
    cam.rotation_euler = (0.0, 0.0, 0.0)      # 正上方往下看，画面上方 = +Y = 贴图顶
    bpy.context.scene.camera = cam
    L.render("%s/newspaper%s" % (OUT, "_preview" if preview else ""))


def build_all(only=None, preview=False):
    build(preview=preview)


print("[build_newspaper] 已载入。build_all()")
