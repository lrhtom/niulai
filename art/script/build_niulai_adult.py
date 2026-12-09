"""把**牛来升级体（成年体）**的 GLB 装进 `art/blend/char/niulai_adult.blend`
（用户令 2026-09-07：「blender 文件存着 这个是牛来的升级体」）。

    D:/blender.exe -b --factory-startup --python art/script/build_niulai_adult.py
    D:/blender.exe -b --factory-startup --python art/script/build_niulai_adult.py -- preview

模型来路：用户先让我把那张成年体渲染图头顶的金色扣掉
（`D:/destop/niulai_adult_clean.png`），拿干净的图去跑图生 3D，
生成结果就是这个 glb。原件落在 `C:/Users/lrhto/Downloads/sample (1).glb`，
按 `art/blend/README.md` 死规矩第 3 条**复制进 `art/lib/model/niulai/`** 再用，
不许链着 Downloads —— 那边随时会被清掉。

## 为什么要有这个脚本，而不是手动导一次存下来

`art/blend/README.md` 死规矩第 2 条：**能用脚本生成的就不要手搓**，
每个 .blend 都要有对应的 `build_<名字>.py`。跟 `build_papa.py` 同一个路子；
这个模型将来大概率还要调（补骨架、改材质、改朝向），有脚本才不用记
"当初是怎么导进来的"。

## 这个模型是什么（实测，不是猜的）

    网格      geometry_0 -> niulai_adult   2942 顶点 / 4328 面
    材质      Material_0 -> mat_niulai_adult，1 张 1024x1024 内嵌贴图
    骨架      **0 根**
    动画      **0 段**
    包围盒    x 0.189 / y 0.397 / z 0.9995

**它是被归一化成 1.0 高的**，而且**中心在原点**（z 从 -0.4994 到 +0.5001，
脚底在 z=-0.5 而不是 0）。这跟库里另外两组都不一样：

    真实尺寸组   papa-v1 0.831 / wolf-v5 0.877 / snake-v3 0.796   脚底 z≈0
    2 米归一化组 cow-mother / leopard / niulai-front-reference     2.000 x 1.902 x 2.000
    这一个       1.000 高、**原点在体心**

所以：**别拿那 1.0 当身高去摆位**（它是归一化产物），也别假设脚底在 z=0。
`_kit.import_model()` 那条路不受影响 —— 它是现量世界包围盒、
把脚底中心对到 `loc` 的，内部偏移多少都无所谓；
但凡是自己 `bpy.ops.import_scene.gltf` 再手摆的地方，都要先减掉这半米。
`ZERO_FEET` 那一步就是替以后的人把这件事做掉。

## 朝向：脸朝 **-X**，**跟 `papa-v1`（朝 -Y）不一样**

**0.397 是肩宽（沿 Y），0.189 是进深（沿 X）** —— 这一条从一开始就搞反过一次：
照包围盒推成"正面法线在 Y 上、0.397 是鼻尖到后脑的进深"，四视图当场推翻。

**哪一边是脸，2026-09-07 又错了第二次**：当时看四视图挑了 90°，
写成"脸朝 +X"。拿这个数去 `build_char.place()` 摆位，渲出来是**一只后脑勺**
（`art/render/char/niulai_adult/m_cam02_dining.png` 第一版）。回头把四张图的
头部放大拼一起看才清楚：

    0°   相机在 -Y -> 侧脸，口鼻朝画面左
    90°  相机在 +X -> **后脑勺**（只有两只耳朵和颅顶，没有五官）
    180° 相机在 +Y -> 侧脸，口鼻朝画面右
    270° 相机在 -X -> **正脸**（眼睛 + 白口鼻 + 两只角）

所以 **脸朝 -X**，`build_char.CHARS["niulai_adult"]["yaw0"] = 270`。

**教训两条**：① 包围盒只能告诉你哪条边长，说不了哪边是脸；
② 四视图要**放大看头**再下结论 —— 全身缩略图上"正脸"和"后脑勺"的剪影
几乎一样（都是一个圆脑袋加两只角），差别全在那张脸上。

## 它很扁：1.0 米高只有 0.19 米厚

这是**单张正面图生 3D** 的通病 —— 生成器没有侧面信息，出来的是个浮雕式的薄片
（对照：papa-v1 高 0.831、进深 0.30，比例厚得多）。实际影响：

    正面用      立牌 / 商店图 / 跳杀正脸 / 全景里当摆件      没问题
    侧面 / 绕圈  4F 那套按朝向采帧、或者玩家能绕着走的场合   会穿帮

要拿它当能转的角色，得先补厚度（雕刻或者重新用多视角图生成），
不是绑个骨架就能解决的。

## 没有骨架 = 现在只能当静态摆件

跟 `papa-v1` 完全一样的处境：进不了 4F 那套按朝向采帧的角色管线
（`build_f4_char.py` 是从自带 action 里采的）。要让它动起来得先绑骨，
那是另一件事、另一个脚本（照 `build_papa.py` 的 `_build_rig()` 改）。
当静态摆件（商店图、房里的立牌、烤进全景的道具）现在就能用。
"""
import math
import os
import sys

import bpy

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))   # art/
SRC = os.path.join(ROOT, "lib", "model", "niulai", "niulai-adult-v1.glb")
OUT = os.path.join(ROOT, "blend", "char", "niulai_adult.blend")
PREVIEW = os.path.join(ROOT, "render", "_preview", "niulai_adult.png")

## 存进 .blend 之前把整只往上抬半米，让**脚底落在 z=0**。
##
## 只动顶层那个空物体的 location，**不 apply 到网格上** ——
## glTF 的场景根带着 +90° X 旋转（Y-up -> Z-up 的转换），
## 动网格等于把那个转换烤死，下次重新导入的结果就跟这个 .blend 对不上了
## （同 build_papa 里那段"留着不动"）。
ZERO_FEET = True


def _rename():
    for o in bpy.data.objects:
        o.name = (o.name.replace("geometry_0", "niulai_adult")
                  .replace("world", "niulai_adult_root"))
    for m in bpy.data.materials:
        m.name = m.name.replace("Material_0", "mat_niulai_adult")
    for i in bpy.data.images:
        i.name = i.name.replace("Image_0", "tex_niulai_adult")


def _shade_smooth(mesh):
    """平滑着色。**不做的话近景全是三角面。**

    照抄 `build_papa._shade_smooth()` 的两步，理由一模一样：
    图生 3D 出来的 glb 带着一套 custom split normals 把 flat 钉死了，
    光翻 `use_smooth` 没用，得先清自定义法线；
    然后**按角度**（40 度）平滑而不是无脑全平滑 ——
    角根、蹄口、耳缘这些真·硬边要留着，全平滑会让角跟脑袋糊成一坨。
    """
    bpy.ops.object.select_all(action="DESELECT")
    mesh.select_set(True)
    bpy.context.view_layer.objects.active = mesh
    bpy.ops.mesh.customdata_custom_splitnormals_clear()
    for op in ("shade_smooth_by_angle", "shade_auto_smooth"):
        fn = getattr(bpy.ops.object, op, None)
        if fn is not None and fn.poll():
            fn(angle=math.radians(40.0))
            print("[niulai_adult] 平滑着色：%s(40 度)" % op)
            return
    bpy.ops.object.shade_smooth()
    print("[niulai_adult] 平滑着色：shade_smooth()（这版没有按角度的算子）")


def _bbox(mesh):
    from mathutils import Vector
    pts = [mesh.matrix_world @ Vector(c) for c in mesh.bound_box]
    xs = [p.x for p in pts]; ys = [p.y for p in pts]; zs = [p.z for p in pts]
    return (min(xs), max(xs)), (min(ys), max(ys)), (min(zs), max(zs))


def _preview(mesh):
    """四视图（前 / 右 / 后 / 左），拼在一张 1280x360 里。

    **这是用来核朝向的**，不是出片。第一版我照包围盒推的朝向就是错的
    （见文件头「朝向」那段），是这四张图当场推翻的。
    推论要有图作证 —— 不然下一个人照着它摆位，摆反了才发现。

    对应关系（相机绕 Z 转）——**放大头部核过的**，见文件头「朝向」：
        0°   相机在 -Y 往 +Y 看 -> 侧脸
        90°  相机在 +X 往 -X 看 -> 后脑勺
        180° 相机在 +Y 往 -Y 看 -> 另一侧侧脸
        270° 相机在 -X 往 +X 看 -> **正脸**
    """
    import mathutils
    sc = bpy.context.scene
    sc.render.engine = "BLENDER_EEVEE"
    sc.render.resolution_x, sc.render.resolution_y = 320, 360
    sc.render.film_transparent = False
    sc.world = bpy.data.worlds.new("prev") if not bpy.data.worlds else bpy.data.worlds[0]
    sc.world.use_nodes = True
    sc.world.node_tree.nodes["Background"].inputs[0].default_value = (.05, .05, .06, 1)
    sc.world.node_tree.nodes["Background"].inputs[1].default_value = 1.0

    (x0, x1), (y0, y1), (z0, z1) = _bbox(mesh)
    cx, cz = (x0 + x1) / 2, (z0 + z1) / 2
    rad = max(x1 - x0, y1 - y0, z1 - z0) * 0.75

    cd = bpy.data.cameras.new("prev_cam")
    cd.type = "ORTHO"
    cd.ortho_scale = (z1 - z0) * 1.25
    cam = bpy.data.objects.new("prev_cam", cd)
    sc.collection.objects.link(cam)
    sc.camera = cam

    lamp = bpy.data.lights.new("key", "SUN")
    lamp.energy = 4.0
    lo = bpy.data.objects.new("key", lamp)
    lo.rotation_euler = (math.radians(58), 0, math.radians(35))
    sc.collection.objects.link(lo)

    os.makedirs(os.path.dirname(PREVIEW), exist_ok=True)
    tiles = []
    for i, ang in enumerate((0, 90, 180, 270)):
        a = math.radians(ang)
        cam.location = (cx + math.sin(a) * rad * 4.0,
                        (y0 + y1) / 2 - math.cos(a) * rad * 4.0, cz)
        d = mathutils.Vector((cx, (y0 + y1) / 2, cz)) - cam.location
        cam.rotation_euler = d.to_track_quat("-Z", "Y").to_euler()
        p = PREVIEW.replace(".png", "_%d.png" % ang)
        sc.render.filepath = p
        bpy.ops.render.render(write_still=True)
        tiles.append(p)
    print("[niulai_adult] 四视图 -> %s（前/右/后/左，0/90/180/270）"
          % os.path.dirname(PREVIEW))
    return tiles


def main() -> int:
    if not os.path.exists(SRC):
        print("[niulai_adult] 找不到 %s —— 先把 GLB 复制进 art/lib/model/niulai/"
              % SRC)
        return 2
    want_preview = "preview" in sys.argv

    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=SRC)
    _rename()

    mesh = next(o for o in bpy.data.objects if o.type == "MESH")
    root = next((o for o in bpy.data.objects if o.type == "EMPTY"), None)
    _shade_smooth(mesh)

    (x0, x1), (y0, y1), (z0, z1) = _bbox(mesh)
    print("[niulai_adult] 导入时包围盒  x %.4f..%.4f  y %.4f..%.4f  z %.4f..%.4f"
          % (x0, x1, y0, y1, z0, z1))
    if ZERO_FEET and root is not None:
        root.location.z -= z0
        bpy.context.view_layer.update()
        (x0, x1), (y0, y1), (z0, z1) = _bbox(mesh)
        print("[niulai_adult] 抬到脚底 z=0 -> z %.4f..%.4f" % (z0, z1))

    arm = [o for o in bpy.data.objects if o.type == "ARMATURE"]
    print("[niulai_adult] %d 顶点 / %d 面 / %d 根骨 / %d 段动画 / %d 张贴图"
          % (len(mesh.data.vertices), len(mesh.data.polygons),
             sum(len(o.data.bones) for o in arm), len(bpy.data.actions),
             sum(1 for i in bpy.data.images if i.size[0] > 0)))
    # **X 是进深、Y 是肩宽**（脸朝 -X），别按直觉写反了 —— 见文件头「朝向」
    print("[niulai_adult] 高 %.4f  肩宽(Y) %.4f  进深(X) %.4f  厚径比 %.2f"
          % (z1 - z0, y1 - y0, x1 - x0, (x1 - x0) / max(y1 - y0, 1e-6)))

    tiles = _preview(mesh) if want_preview else []

    os.makedirs(os.path.dirname(OUT), exist_ok=True)
    # 贴图本来就是内嵌的，`pack_all` 是幂等的，也把以后手动加的外部图收进来
    bpy.ops.file.pack_all()
    bpy.ops.wm.save_as_mainfile(filepath=OUT, compress=True)
    print("[niulai_adult] 存好了 -> %s  %.2f MB"
          % (OUT, os.path.getsize(OUT) / 1048576))
    if tiles:
        print("[niulai_adult] 预览 %d 张" % len(tiles))
    return 0


if __name__ == "__main__":
    sys.exit(main())
