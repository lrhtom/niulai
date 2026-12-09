"""**独立 .blend 里那几只**的自定义夜头像 —— 180x180 透明底。

    D:/blender.exe -b --factory-startup --python art/script/build_papa_portrait.py
    D:/blender.exe -b --factory-startup --python art/script/build_papa_portrait.py -- niulai_adult

第一只是牛来爸（用户令 2026-09-05）；2026-09-07 加了成年牛来（牛来升级体），
两只的处境一模一样 —— **各自有一个独立 .blend、身上没有跳杀那套标定数据**，
所以都走这条正交相机的路，而不是 build_icon 那条（50mm 长焦 + 脸心标定）。
一只一个脚本只会让这段取景逻辑分叉，所以做成 `CHARS` 一张表。

**朝向一只一个**：牛来爸面朝 -Y，成年牛来面朝 -X（四视图核过，
见 build_niulai_adult.py 的「朝向」那段）。`face` 那一列就是"相机该站在
哪个方位角"，填错了渲出来是后脑勺。

产出 `art/render/portrait/papa.png`，跟另外五张（`2d/ui/portrait/*.png`）同规格：
**180x180 RGBA、透明底、头肩特写**。

## 为什么用正交相机

另外五张是从跳杀那套机器（50mm 长焦 + 脸心标定）派生出来的。这一只不走那条路
—— 它的 .blend 是独立的（`char/papa.blend`），身上没有跳杀那套标定数据。
正交相机可以**按米直接框**：`ortho_scale` 就是画面覆盖多少米，
想让画面从胸口 (Z≈0) 框到角尖 (Z≈0.43) 就填 0.46，一次就准，
不用像透视那样反复试距离和焦距。

代价是没有近大远小 —— 对一张 180px 的小头像看不出来。

## 角要完整入框

牛来爸的角比另外几只都张扬（角尖到 0.432，占身高的 14%）。框小了会切角尖，
而角是这个角色在 180px 下**唯一的辨识特征**（身子在这个尺寸上就是一团橙色）。
所以取景以角尖为上边界，往下框到胸口，头在画面里偏下一点。
"""
import math
import os
import shutil
import sys

import bpy
from mathutils import Matrix, Vector

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))   # art/

## 一只一行：[.blend 文件名, 画面覆盖多少米, 相机方位角(度), 灯光倍率]
##
## `face` = 相机绕 Z 站在哪个方位。0 = 站在 -Y 那边（模型面朝 -Y 时的正脸），
## -90 = 站在 -X 那边（模型面朝 -X 时的正脸）。**这一项跟模型的朝向绑定**，
## 不是构图偏好；构图上那点"别太证件照"的侧转由 `YAW_DEG` 统一叠。
##
## `light` 是三盏灯的**总倍率**。牛来爸那身棕褐色吃得住 1.0；成年牛来的
## 贴图本身橙得多，1.0 打上去直接洗成一张惨白的粉脸（对照 build_char.CHARS
## 里那段"降饱和会提亮"的教训，是同一件事的另一头）。0.55 才回到
## 「深橙棕的成年牛」，跟 2d/char/niulai_adult/ 那批房间图对得上。
CHARS = {
    "papa": dict(blend="papa.blend", frame=0.46, face=0.0, light=1.00),
    # 成年牛来：脑袋大、角横张，0.47 正好框到角尖和下巴，再宽头就小了。
    "niulai_adult": dict(blend="niulai_adult.blend", frame=0.47, face=-90.0,
                         light=0.30),
}
WHO = "papa"
## 成品直接落到游戏目录 —— 另外五张头像就在这儿，自定义夜那一屏 preload 的
## 也是这个路径。**不落这一份的话这个脚本等于白跑**：art/ 不进 Godot 的导入，
## 渲完还要手动拷一次，而"手动拷一次"迟早会忘。
SIZE = 180
## 镜头稍微偏一点，正对着渲出来太证件照；另外五张也都是微侧的。
## **叠在各自的 `face` 上**，不是绝对方位角。
YAW_DEG = 18.0


def main(who=WHO) -> int:
    c = CHARS[who]
    blend = os.path.join(ROOT, "blend", "char", c["blend"])
    out = os.path.join(ROOT, "render", "portrait", who + ".png")
    ## 成品直接落到游戏目录 —— 另外几张头像就在这儿，自定义夜那一屏读的
    ## 也是这个路径。**不落这一份的话这个脚本等于白跑**。
    dest = os.path.join(os.path.dirname(ROOT), "2d", "ui", "portrait",
                        who + ".png")
    frame_m = float(c["frame"])
    yaw_deg = YAW_DEG + float(c["face"])
    light_k = float(c.get("light", 1.0))
    globals().update(BLEND=blend, OUT=out, DEST=dest, FRAME_M=frame_m)
    if not os.path.exists(BLEND):
        print("[portrait] 没有 %s —— 先跑对应的 build_*.py" % BLEND)
        return 2
    bpy.ops.wm.open_mainfile(filepath=BLEND)
    mesh = next(o for o in bpy.data.objects if o.type == "MESH")
    for o in bpy.data.objects:
        if o.type == "ARMATURE":
            o.hide_render = True

    pts = [mesh.matrix_world @ v.co for v in mesh.data.vertices]
    top = max(p.z for p in pts)
    mid_x = sum(p.x for p in pts) / len(pts)
    # 取景中心：以角尖为上边界往下推半个画幅
    ctr = Vector((mid_x, 0.0, top - FRAME_M * 0.5))

    def aim(ob, target):
        ob.rotation_euler = (target - ob.location).to_track_quat("-Z", "Y").to_euler()

    cd = bpy.data.cameras.new("cam")
    cd.type = "ORTHO"
    cd.ortho_scale = FRAME_M
    cam = bpy.data.objects.new("cam", cd)
    bpy.context.collection.objects.link(cam)
    a = math.radians(yaw_deg)
    Rz = Matrix.Rotation(math.radians(float(c["face"])), 3, "Z")
    cam.location = ctr + Vector((math.sin(a), -math.cos(a), 0.10)) * 2.0
    aim(cam, ctr)
    bpy.context.scene.camera = cam

    # 三点光：主光偏左上、补光偏右、轮廓光在后面把角的边缘挑出来
    for pos, energy, size in [((1.2, -1.6, 1.4), 260, 1.2),
                              ((-1.6, -0.8, 0.4), 90, 1.6),
                              ((-0.4, 1.6, 0.9), 130, 1.2)]:
        lt = bpy.data.lights.new("l", "AREA")
        lt.energy, lt.size = energy * light_k, size
        ob = bpy.data.objects.new("l", lt)
        bpy.context.collection.objects.link(ob)
        # **灯要跟着相机转。** 这三个方位是照"相机站在 -Y"写的；成年牛来的
        # 相机站在 -X，不转的话主光从侧后方来，正脸全在阴影里。
        ob.location = ctr + (Rz @ Vector(pos).normalized()) * 1.4
        aim(ob, ctr)

    sc = bpy.context.scene
    try:
        sc.render.engine = "BLENDER_EEVEE_NEXT"
    except Exception:
        sc.render.engine = "BLENDER_EEVEE"
    sc.render.resolution_x = sc.render.resolution_y = SIZE * 4   # 渲 4 倍再缩，边缘干净
    sc.render.film_transparent = True
    sc.render.image_settings.file_format = "PNG"
    sc.render.image_settings.color_mode = "RGBA"
    os.makedirs(os.path.dirname(OUT), exist_ok=True)
    sc.render.filepath = OUT
    bpy.ops.render.render(write_still=True)

    # 缩到 180。**不直接渲 180**：角尖那种一两像素宽的结构会闪烁；
    # 渲 720 再缩下来才是实的。
    #
    # **Blender 自带的 Python 没有 Pillow**，所以这里有两条路：
    # 有 Pillow 就用 LANCZOS（更锐），没有就用 Blender 自己的 Image.scale()。
    # 后者是双线性、锐度差一点点，但 180px 的小头像上看不出来 ——
    # 关键是**必须有个能落地的结果**，不能像第一版那样打印一句
    # "自己缩一下" 就撒手（那次渲完 2d/ui/portrait/papa.png 根本没更新，
    # 界面上还是上一版的图，而且不报错）。
    try:
        from PIL import Image
        im = Image.open(OUT)
        im.resize((SIZE, SIZE), Image.LANCZOS).save(OUT)
        how = "Pillow LANCZOS"
    except ImportError:
        img = bpy.data.images.load(OUT, check_existing=False)
        img.scale(SIZE, SIZE)
        img.filepath_raw = OUT
        img.file_format = "PNG"
        img.save()
        bpy.data.images.remove(img)
        how = "Blender Image.scale（没装 Pillow）"

    os.makedirs(os.path.dirname(DEST), exist_ok=True)
    shutil.copyfile(OUT, DEST)
    print("[portrait] %s 头像 %dx%d（%s）-> %s"
          % (who, SIZE, SIZE, how, DEST))
    return 0


if __name__ == "__main__":
    # `--` 后面点名要出哪一只；不点名就是牛来爸（老的调用方式照样能跑）
    args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    sys.exit(main(args[0] if args and args[0] in CHARS else WHO))
