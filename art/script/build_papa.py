"""把牛来爸的 GLB 装进 `art/blend/char/papa.blend`（用户令 2026-09-05）。

    D:/blender.exe -b --factory-startup --python art/script/build_papa.py

## 为什么要有这个脚本，而不是手动导一次存下来

`art/blend/README.md` 的死规矩第 2 条：**能用脚本生成的就不要手搓**，
每个 .blend 都要有对应的 `build_<名字>.py`，保证随时能一键重建。
这个模型将来大概率还要调（补骨架、改材质、改朝向），有脚本才不用记
"当初是怎么导进来的"。

## 三条按 README 走的处理

1. **源文件读 `art/lib/model/niulai/papa-v1.glb`，不读 Downloads。**
   死规矩第 3 条：外部素材一律 Pack 或放 `art/lib/`，不许链接到 D 盘别的地方
   —— 链着下载目录的话，换台机器（或者用户清了 Downloads）就断链。
2. **存盘前 `pack_all()`。** glTF 导入时贴图本来就是内嵌的，但 `pack_all`
   是幂等的、也把以后手动加的外部图一起收进来，白做一次不亏。
3. **不动尺度。** 实测这个模型高 0.831 m，跟 `wolf-v5`(0.877) / `snake-v3`(0.796)
   是同一组导出（单网格、无骨架、无动画）；另外三个（cow-mother / leopard /
   niulai-front-reference）被归一化进了 2.000 x 1.902 x 2.000 的盒子，是另一套。
   **别拿 2 米那组当基准去缩放它** —— 那个 2 米是归一化产物，不是真实身高。

## 这个模型没有骨架

2753 顶点 / 4062 面 / 1 张 1024² 贴图 / **0 根骨头 / 0 段动画**。

也就是说它现在**进不了 4F 那套按朝向渲的角色管线**（`build_f4_char.py` 是从
豹拉自带的 Idle/Walk/Interact action 里采帧的）。要让牛来爸动起来，得先绑骨架
—— 那是另一件事，不在这个脚本里。当静态摆件（商店图、房间里的立牌、
5F 那种烤进全景的道具）现在就能用。
"""
import math
import os
import sys

import bpy

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))   # art/
SRC = os.path.join(ROOT, "lib", "model", "niulai", "papa-v1.glb")
OUT = os.path.join(ROOT, "blend", "char", "papa.blend")
## 绑好骨之后再导回一个 glb —— **渲染管线只认 glb，不认 .blend**
## （`_kit.import_model()` 走的是 `bpy.ops.import_scene.gltf`）。
## 所以 papa.blend 是"源"，这个文件是"给 build_char / build_look_back_char /
## build_jumpscare 用的成品"。名字带 v2 是为了跟用户给的 papa-v1.glb 区分：
## v1 无骨架，v2 = v1 + 这个脚本绑的 20 根骨。
RIG_GLB = os.path.join(ROOT, "lib", "model", "niulai", "papa-v2-rigged.glb")

# ============================================================ 骨架
#
# **骨名和层级照抄 cow-mother-v4.glb**（hips / spine / chest / head /
# shoulder_l / upperarm_l / lowerarm_l / hand_l / upperleg_l / lowerleg_l /
# foot_l / toes_l，左右各一套）。抄名字不是为了整齐，是为了**将来能把妈和
# 豹拉那四段 action 重定向到牛来爸身上** —— 重定向靠的就是骨名对得上。
# 妈那套是 28 根（手指还分了三节 bone_10..12），这里只建到 hand，
# 16 根；缺的那几根是手指，牛来爸的手是个圆疙瘩，分不出指节。
#
# **关键高度是从网格现量的，不是写死的**（`_landmarks()`）。写死的话换个
# 模型版本（papa-v2）就得重新对一遍数；量出来的话重跑一次脚本就自适应。
# 下面这些分数是拿 2753 个顶点按高度分带统计出来的：
#
#     0.00~0.25  腿      0.25~0.62  躯干      0.62~0.86  头      0.86~1.00  角
#
# **朝向是 -Y**（嘴筒子朝 -Y 突出）。所以角色的左边是 +X、右边是 -X。
#
# **左右腿不对称，所以按实测摆、不镜像**：这个模型是**迈步姿势**——
# 左脚在前 (y≈-0.03)、右脚在后 (y≈+0.07)，左腿 x≈+0.084、右腿 x≈-0.040。
# 硬镜像的话有一条腿的骨头会插在网格外面，自动权重立刻穿帮。
Z = {  # 相对高度（0 = 脚底，1 = 角尖），乘上实测身高用
    "ankle": 0.06, "knee": 0.14, "hip": 0.26, "waist": 0.40,
    "chest": 0.48, "shoulder": 0.55, "neck": 0.58, "head_top": 0.85,
    "hand": 0.28,
}


def _landmarks(mesh):
    """从网格现量出建骨要用的那几个点。返回一个字典，单位是世界坐标（米）。"""
    import numpy as np
    from mathutils import Vector
    M = mesh.matrix_world
    V = np.array([[*(M @ v.co)] for v in mesh.data.vertices])
    z0, z1 = float(V[:, 2].min()), float(V[:, 2].max())
    H = z1 - z0
    L = {k: z0 + H * f for k, f in Z.items()}
    L["floor"], L["top"], L["height"] = z0, z1, H

    def band(lo, hi):
        return V[(V[:, 2] >= z0 + H * lo) & (V[:, 2] < z0 + H * hi)]

    def two_sides(pts, axis=0):
        """按 X 上最大的空隙把点分成左右两簇，返回 (右簇, 左簇) 的中心。"""
        xs = np.sort(pts[:, axis])
        gaps = np.diff(xs)
        i = int(gaps.argmax())
        cut = (xs[i] + xs[i + 1]) * 0.5
        r, l = pts[pts[:, axis] < cut], pts[pts[:, axis] >= cut]
        return r, l

    ankle = band(0.02, 0.10)
    r, l = two_sides(ankle)
    L["foot_r"] = Vector((float(r[:, 0].mean()), float(r[:, 1].mean()), L["ankle"]))
    L["foot_l"] = Vector((float(l[:, 0].mean()), float(l[:, 1].mean()), L["ankle"]))
    # 胯：腿在这个高度还分得开，取两簇的中心当大腿根
    hip = band(0.24, 0.30)
    r, l = two_sides(hip)
    L["hip_r"] = Vector((float(r[:, 0].mean()) * 0.75, float(r[:, 1].mean()), L["hip"]))
    L["hip_l"] = Vector((float(l[:, 0].mean()) * 0.75, float(l[:, 1].mean()), L["hip"]))
    # 手臂：肩高那一带最外侧的 X，缩到 0.55 当肩点、1.0 当手
    sh = band(Z["waist"], Z["shoulder"])
    L["arm_out_r"] = float(sh[:, 0].min())
    L["arm_out_l"] = float(sh[:, 0].max())
    L["mid_y"] = float(np.median(V[:, 1]))
    L["mid_x"] = float(np.median(V[:, 0]))
    return L


def _build_rig(mesh):
    """建骨架 + 自动权重蒙皮。返回骨架对象。"""
    from mathutils import Vector
    L = _landmarks(mesh)
    mx, my = L["mid_x"], L["mid_y"]

    arm_data = bpy.data.armatures.new("papa_rig")
    rig = bpy.data.objects.new("papa_rig", arm_data)
    bpy.context.collection.objects.link(rig)
    bpy.context.view_layer.objects.active = rig
    bpy.ops.object.mode_set(mode="EDIT")
    eb = arm_data.edit_bones

    def bone(name, head, tail, parent=None, connect=False):
        b = eb.new(name)
        b.head, b.tail = Vector(head), Vector(tail)
        if parent is not None:
            b.parent = parent
            b.use_connect = connect
        return b

    hips  = bone("hips",  (mx, my, L["hip"]),   (mx, my, L["waist"]))
    spine = bone("spine", (mx, my, L["waist"]), (mx, my, L["chest"]), hips, True)
    chest = bone("chest", (mx, my, L["chest"]), (mx, my, L["neck"]),  spine, True)
    # **head 的尾巴要一直伸到角尖**（`L["top"]`），不是停在头顶。
    # 停在头顶那版实测漏了 59 个顶点没绑上，全在角上 —— 自动权重是热扩散，
    # 骨头够不到的地方权重就是 0，而角离头骨足足 0.145 m。
    # 角是头的刚性部分，本来就该跟 head 一起动，所以延长是对的解法，
    # 不是给角单开一根骨（单开就跟 cow-mother 的骨名对不上了）。
    bone("head", (mx, my, L["neck"]), (mx, my - 0.02, L["top"]), chest, True)

    for s, sign in (("l", 1.0), ("r", -1.0)):
        # **手臂骨要整根待在手臂本体里。** 正交标尺图上量出来：这个角色的
        # 手臂是**贴着身体垂下来的一条极薄的片**，从 0.55 高垂到 0.28 高，
        # 横向只占最外侧不到 10%。
        #
        # 前两版都摆错了地方：55% 那版斜穿躯干（抬手把一大块肚子拽走 + 甩尖刺），
        # 78% 那版还在肚皮里 —— 因为这个角色**肚子跟手臂几乎一样宽**，
        # 拿"躯干高度的最外侧 X"当手臂位置量不准。现在整条链压在 88%~99%，
        # 而且**近乎垂直**（不是斜的），跟实际的手臂片对齐。
        out = L["arm_out_%s" % s]
        ax = lambda f: mx + (out - mx) * f
        sh = bone("shoulder_%s" % s, (ax(0.35), my, L["shoulder"]),
                  (ax(0.88), my, L["shoulder"] - 0.008), chest)
        ua = bone("upperarm_%s" % s, (ax(0.88), my, L["shoulder"] - 0.008),
                  (ax(0.96), my, (L["shoulder"] + L["hand"]) * 0.5), sh, True)
        la = bone("lowerarm_%s" % s, ua.tail,
                  (ax(0.99), my - 0.005, L["hand"] + (L["shoulder"] - L["hand"]) * 0.2), ua, True)
        hd = bone("hand_%s" % s, la.tail, (ax(0.99), my - 0.01, L["hand"]), la, True)
        # **手臂四根一律不参与形变。** 试过三版骨位（外侧 55% / 78% / 88%），
        # 抬手全都撕：这个角色的手臂跟躯干是**连续的一块几何**，而自动权重
        # 靠的是表面热扩散 —— 表面连着就分不开，跟骨头摆哪儿没关系。
        # 强行让它形变的结果是把一大块肚子一起拽走，还甩出尖刺。
        #
        # 骨头**留着不删**：骨名和层级是给以后重定向妈 / 豹拉那四段 action 用的，
        # 删了就对不上。`use_deform = False` 之后它们只是层级里的占位，
        # 手臂几何跟着 `chest` 走 —— 对这种胖身子短手的角色，
        # 手臂几乎不该有独立动作，"不动"比"撕开"对得多。
        for b in (sh, ua, la, hd):
            b.use_deform = False

        hp, ft = L["hip_%s" % s], L["foot_%s" % s]
        knee = Vector(((hp.x + ft.x) * 0.5, (hp.y + ft.y) * 0.5, L["knee"]))
        ul = bone("upperleg_%s" % s, hp, knee, hips)
        ll = bone("lowerleg_%s" % s, knee, Vector((ft.x, ft.y, L["ankle"])), ul, True)
        fo = bone("foot_%s" % s, ll.tail, Vector((ft.x, ft.y - 0.04, L["floor"] + 0.008)), ll, True)
        bone("toes_%s" % s, fo.tail, Vector((ft.x, ft.y - 0.07, L["floor"] + 0.006)), fo, True)

    bpy.ops.object.mode_set(mode="OBJECT")

    # 自动权重。**网格必须先选中、骨架当活动对象**，顺序错了 Blender 会
    # 静默地什么都不做（不报错），表现是"绑完一动骨头网格纹丝不动"。
    bpy.ops.object.select_all(action="DESELECT")
    mesh.select_set(True)
    rig.select_set(True)
    bpy.context.view_layer.objects.active = rig
    bpy.ops.object.parent_set(type="ARMATURE_AUTO")
    _clean_weights(mesh)
    _adopt_orphans(mesh, rig)
    return rig, L


def _clean_weights(mesh):
    """自动权重之后收拾一遍：限根数 -> 去碎权重 -> 平滑。

    **平滑那一步是治尖刺的。** 自动权重偶尔会把个别顶点整个判给一根不相干的
    骨（相邻顶点却判给了别的骨），摆姿势时那一两个点被拉出老远，画面上就是
    一根从身上甩出来的尖刺。平滑把每个顶点的权重往邻居那儿拉一点，
    孤立的错判就被邻居摊平了。

    **顺序不能反**：先 limit_total 再 clean 再 smooth。先平滑的话，
    那些本来要被删掉的碎权重会被抹开、反而糊到更大一片上。
    """
    bpy.ops.object.select_all(action="DESELECT")
    mesh.select_set(True)
    bpy.context.view_layer.objects.active = mesh
    # 一个顶点最多受 4 根骨影响 —— Godot 的蒙皮上限也是 4，超了会被截断，
    # 那就等于引擎里和 Blender 里长得不一样。这儿先截，眼见即所得。
    bpy.ops.object.vertex_group_limit_total(limit=4)
    bpy.ops.object.vertex_group_clean(group_select_mode="ALL", limit=0.01)
    # **smooth 必须在权重绘制模式里跑。** 在物体模式下调它，Blender 会
    # `poll() failed, context is incorrect` 直接抛异常 —— 而且是在最后一步抛，
    # 前面几步已经做完了，很容易误以为"整个清理都没跑"。
    bpy.ops.object.mode_set(mode="WEIGHT_PAINT")
    bpy.ops.object.vertex_group_smooth(group_select_mode="ALL", factor=0.6, repeat=10)
    bpy.ops.object.mode_set(mode="OBJECT")
    bpy.ops.object.vertex_group_normalize_all(lock_active=False)


def _adopt_orphans(mesh, rig):
    """把自动权重漏掉的顶点就近认领给最近的一根骨（权重 1.0）。

    **这是兜底，不是主力。** 主力是把骨头摆到位（见 head 那条注释）；
    但自动权重在非流形面、内部面、离骨太远的犄角旮旯上总会漏几个，
    而漏掉的顶点在摆姿势时会**留在原地不动**——那种穿帮要摆完姿势
    才看得见，静态图上完全正常。所以宁可在这儿花几十毫秒兜住。

    距离算的是**点到骨线段**，不是点到骨头两端：细长的骨（比如延伸到角尖的
    head）用端点算的话，正对着骨腰的点会被判给别的骨。
    """
    from mathutils import Vector
    from mathutils.geometry import intersect_point_line

    # **只看 use_deform 的骨。** 手臂那四根是 False（见建骨那段），把顶点判给
    # 它们等于没判 —— 蒙皮修改器根本不看它们，那些点摆姿势时会留在原地。
    names = {b.name for b in rig.data.bones if b.use_deform}
    idx = {g.index for g in mesh.vertex_groups if g.name in names}
    orphans = [v for v in mesh.data.vertices
               if not any(g.group in idx and g.weight > 0.0 for g in v.groups)]
    if not orphans:
        return 0
    M = mesh.matrix_world
    segs = [(b.name, rig.matrix_world @ b.head_local, rig.matrix_world @ b.tail_local)
            for b in rig.data.bones if b.use_deform]
    buckets = {}
    for v in orphans:
        p = M @ v.co
        best, bn = 1e9, segs[0][0]
        for nm, h, t in segs:
            q, f = intersect_point_line(p, h, t)
            if f < 0.0:
                q = h
            elif f > 1.0:
                q = t
            d = (p - q).length
            if d < best:
                best, bn = d, nm
        buckets.setdefault(bn, []).append(v.index)
    for bn, vids in buckets.items():
        g = mesh.vertex_groups.get(bn) or mesh.vertex_groups.new(name=bn)
        g.add(vids, 1.0, "REPLACE")
    print("[papa] 兜底认领 %d 个顶点：%s"
          % (len(orphans), "，".join("%s %d" % (k, len(v)) for k, v in buckets.items())))
    return len(orphans)


def _shade_smooth(mesh):
    """把这个模型改成平滑着色。**不做的话近景全是三角面。**

    用户给的 glb 里 4062 个面只有 137 个是 smooth 的，其余全是 flat，
    而且带着一套 custom split normals 把这件事钉死了 —— 光把 use_smooth
    翻成 True 没用，自定义法线优先级更高，渲出来还是一片片棱。

    小尺寸看不出来（商店图 192 px、监控画面里一百多像素），
    **跳杀是致命的**：一张脸糊满 1280x800，每个多边形都看得见，
    整只牛像块碎玻璃。（第一版就是这么渲出来的，f08/f15 对照图为证。）

    做法两步，顺序不能反：
      1. `customdata_custom_splitnormals_clear()` 清掉自定义法线；
      2. 按角度平滑（40 度）而不是无脑全平滑 —— 角根、蹄口、耳缘这些
         真·硬边留着，只有本该连续的曲面被抹平。全平滑的话角会跟脑袋
         糊成一坨。
    """
    bpy.ops.object.select_all(action="DESELECT")
    mesh.select_set(True)
    bpy.context.view_layer.objects.active = mesh
    bpy.ops.mesh.customdata_custom_splitnormals_clear()
    # Blender 4.1 起 auto-smooth 从网格属性变成了修改器；两个算子名在不同
    # 版本里各有各的叫法，谁在就用谁，都不在就退回无脑全平滑。
    for op in ("shade_smooth_by_angle", "shade_auto_smooth"):
        fn = getattr(bpy.ops.object, op, None)
        if fn is not None and fn.poll():
            fn(angle=math.radians(40.0))
            print("[papa] 平滑着色：%s(40 度)" % op)
            break
    else:
        bpy.ops.object.shade_smooth()
        print("[papa] 平滑着色：shade_smooth()（这版 Blender 没有按角度的算子）")


def _export_glb(mesh, rig):
    """把绑好骨的模型导成 glb，给三条渲染管线用。

    ## 为什么不让渲染管线直接读 papa.blend

    `_kit.import_model()` 是整个 art/ 唯一的模型入口，它只会
    `bpy.ops.import_scene.gltf`。给它开一条"也能 append .blend"的岔路，
    等于让每条管线各自处理两种来源 —— 而 glb 这一路已经调好了
    （夹带物过滤 drop/keep、脚底中心锚点、target_size 归一化）。
    多导一个文件比多一条代码分支便宜。

    ## 两个不能省的开关

    · `export_skins=True` —— 不带蒙皮的话导出来是一具静止姿势的尸体，
      风管里那套爬行姿势（build_char.crawl）直接摆不了。
    · `use_selection=True` + 只选中网格和骨架 —— 场景里还有 `papa_root`
      那个 glTF 场景根空物体，导出时它会变成又一层 +90° X 旋转的嵌套，
      再导进来就是躺倒的。
    """
    for o in bpy.data.objects:
        o.select_set(False)
    mesh.select_set(True)
    rig.select_set(True)
    bpy.context.view_layer.objects.active = rig
    os.makedirs(os.path.dirname(RIG_GLB), exist_ok=True)
    bpy.ops.export_scene.gltf(
        filepath=RIG_GLB, export_format="GLB", use_selection=True,
        export_skins=True, export_animations=False,
        export_apply=False, export_yup=True)
    print("[papa] 绑骨版 glb -> %s  %.2f MB"
          % (RIG_GLB, os.path.getsize(RIG_GLB) / 1048576))


def main() -> int:
    if not os.path.exists(SRC):
        print("[papa] 找不到 %s —— 先把 GLB 放进 art/lib/model/niulai/" % SRC)
        return 2

    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=SRC)

    # 顶层那个 `world` 空物体是 glTF 的场景根，导进来会带一个 +90° 的 X 旋转
    # （glTF 是 Y-up、Blender 是 Z-up）。**留着不动** —— 它是正确的转换，
    # 删了或者 apply 掉之后，下次重新导入的结果就跟这个 .blend 对不上了。
    for o in bpy.data.objects:
        o.name = o.name.replace("geometry_0", "papa").replace("world", "papa_root")
    for m in bpy.data.materials:
        m.name = m.name.replace("Material_0", "mat_papa")
    for i in bpy.data.images:
        i.name = i.name.replace("Image_0", "tex_papa")

    mesh = next(o for o in bpy.data.objects if o.type == "MESH")
    _shade_smooth(mesh)
    rig, L = _build_rig(mesh)

    # **自检：有没有没被任何骨头带上的顶点。** 自动权重在非流形 / 内部面上
    # 会悄悄漏掉一些顶点，表现是"动起来有几块不跟着走"——而那种 bug 要摆完
    # 姿势才看得见。这儿一次数清楚，漏了就报出来。
    names = {b.name for b in rig.data.bones if b.use_deform}
    idx = {g.index for g in mesh.vertex_groups if g.name in names}
    orphan = sum(1 for v in mesh.data.vertices
                 if not any(g.group in idx and g.weight > 0.0 for g in v.groups))
    print("[papa] 骨架 %d 根骨；顶点 %d 个，其中没有权重的 %d 个"
          % (len(rig.data.bones), len(mesh.data.vertices), orphan))
    if orphan:
        print("[papa] ⚠ 有 %d 个顶点没绑上，摆姿势时会掉队" % orphan)

    os.makedirs(os.path.dirname(OUT), exist_ok=True)
    bpy.ops.file.pack_all()
    bpy.ops.wm.save_as_mainfile(filepath=OUT, compress=True)
    # **先存盘再导出。** export_scene.gltf 会动选中状态和 active object，
    # 存盘在后的话这些临时状态会被一起存进 .blend 里。
    _export_glb(mesh, rig)
    print("[papa] 存好了 -> %s  %.2f MB（身高 %.3f m）"
          % (OUT, os.path.getsize(OUT) / 1048576, L["height"]))
    return 1 if orphan else 0


if __name__ == "__main__":
    sys.exit(main())
