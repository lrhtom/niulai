"""
art/script/_lib.py —— 所有 Blender 构建脚本的公共底座

在 Blender 里这样用：
    import sys; sys.path.insert(0, r"D:/godot/project/exp/art/script")
    import _lib; import importlib; importlib.reload(_lib)
    from _lib import *

设计约定（跟 art/blend/README.md 一致）：
  · 1 Blender unit = 1 米
  · 场景原点 = 房间地面中心，+Y 是"玩家看过去"的方向，+Z 向上
  · 渲染尺寸只能从 SIZES 取，不许硬写
"""

import math
import os
import sys

import bpy
from mathutils import Euler, Vector

# ---------------------------------------------------------------- 路径
PROJ = r"D:/godot/project/exp"
ART = os.path.join(PROJ, "art")
BLEND = os.path.join(ART, "blend")
RENDER = os.path.join(ART, "render")
LIB = os.path.join(ART, "lib")
TEXTURE = os.path.join(PROJ, "2d")

# ---------------------------------------------------------------- 尺寸表
# 这张表是死的，见 memory/texture-canonical-sizes.md
SIZES = {
    "office":     (2048, 960),   # 2026-08-30 从 720 加高：上下各多拍 120 行
    "cam":        (1280, 720),
    "jumpscare":  (1280, 720),
    "screen":     (1280, 720),
    "char_body":  (360, 380),    # stand / walk / lean / slump / raise
    "char_door":  (560, 640),
    "char_peek":  (420, 420),
    "char_head":  (256, 256),
    "char_icon":  (128, 128),
    "tile":       (128, 128),
    "prop":       (512, 512),
    "newspaper":  (1456, 2038),  # 舆论结局那张报纸：贴图 1400x1960 x 1.04（四周各留 2%），正交正上方拍
}

# 角色贴图的锚点（像素，左上原点）—— 渲完必须验证脚底/头部落在这里
ANCHORS = {
    "char_body": (180, 366),
    "char_door": (280, 624),
    "char_peek": (210, 240),
}

# 办公室门的屏幕矩形（2048x720 内）
OFFICE_DOOR = {
    "left":  dict(x=190,  w=340, top=140, bot=610),
    "right": dict(x=1518, w=340, top=140, bot=610),
}

# 5 只玩具熊
CHARS = ["marlow", "cinder", "puddle", "ollie", "hollow"]


# ================================================================ 场景
def reset(keep_worlds=False, keep_images=True):
    """清空场景。

    **材质必须强制删干净**，不能只删 users==0 的：
    mat() / pbr() 是按名字缓存的（`if name in bpy.data.materials: return`），
    同一个 Blender 会话里改了材质参数再重跑，会拿到上一轮的旧材质，
    改什么都不生效 —— 这个坑吃过一次，别再犯。

    图片默认留着（2K 贴图重载很慢，load(check_existing=True) 会复用）。
    """
    if bpy.context.object and bpy.context.object.mode != "OBJECT":
        bpy.ops.object.mode_set(mode="OBJECT")
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.object.delete(use_global=True, confirm=False)

    # 强制删：这些一律重建
    for coll in (bpy.data.materials, bpy.data.node_groups, bpy.data.meshes,
                 bpy.data.lights, bpy.data.cameras, bpy.data.curves,
                 bpy.data.armatures, bpy.data.objects):
        for item in list(coll):
            try:
                coll.remove(item, do_unlink=True)
            except Exception:
                pass
    if not keep_images:
        for im in list(bpy.data.images):
            if im.users == 0:
                bpy.data.images.remove(im)
    if not keep_worlds:
        for w in list(bpy.data.worlds):
            try:
                bpy.data.worlds.remove(w, do_unlink=True)
            except Exception:
                pass
    for c in list(bpy.context.scene.collection.children):
        bpy.context.scene.collection.children.unlink(c)
    for c in list(bpy.data.collections):
        try:
            bpy.data.collections.remove(c)
        except Exception:
            pass


def setup(size_key, samples=96, transparent=False, engine="EEVEE",
          exposure=0.0, gamma=1.0, look="AgX - Medium High Contrast",
          view="AgX"):
    """一次性配好渲染设置。size_key 取自 SIZES。"""
    sc = bpy.context.scene
    w, h = SIZES[size_key] if isinstance(size_key, str) else size_key

    sc.render.engine = "CYCLES" if engine.upper() == "CYCLES" else "BLENDER_EEVEE"
    sc.render.resolution_x = w
    sc.render.resolution_y = h
    sc.render.resolution_percentage = 100
    sc.render.film_transparent = transparent
    sc.render.image_settings.file_format = "PNG"
    sc.render.image_settings.color_mode = "RGBA" if transparent else "RGB"
    sc.render.image_settings.color_depth = "8"
    sc.render.image_settings.compression = 15

    if sc.render.engine == "CYCLES":
        sc.cycles.samples = samples
        sc.cycles.use_denoising = True
        sc.cycles.max_bounces = 6
        sc.cycles.device = "GPU"
        try:
            prefs = bpy.context.preferences.addons["cycles"].preferences
            prefs.compute_device_type = "ONEAPI"      # Intel Arc
            prefs.get_devices()
            for d in prefs.devices:
                d.use = True
        except Exception as e:
            print("[_lib] Cycles GPU 配置失败，回落 CPU:", e)
    else:
        ee = sc.eevee
        _set(ee, "taa_render_samples", samples)
        _set(ee, "use_raytracing", True)          # EEVEE Next 的屏幕空间光追
        _set(ee, "use_shadows", True)
        _set(ee, "use_volumetric_shadows", True)
        _set(ee, "shadow_ray_count", 2)
        _set(ee, "shadow_step_count", 6)
        _set(ee, "use_bloom", True)               # 4.x 旧字段，5.x 挪到 compositor
        if hasattr(ee, "ray_tracing_options"):
            _set(ee.ray_tracing_options, "use_denoise", True)
            _set(ee.ray_tracing_options, "screen_trace_quality", 0.5)

    # 色彩管理 —— 恐怖片要暗部有细节、高光不糊
    vs = sc.view_settings
    _enum(vs, "view_transform", [view, "AgX", "Filmic", "Standard"])
    _enum(vs, "look", [look, "AgX - Medium High Contrast",
                       "Medium High Contrast", "None"])
    vs.exposure = exposure
    vs.gamma = gamma
    return sc


def _set(obj, attr, val):
    if hasattr(obj, attr):
        try:
            setattr(obj, attr, val)
        except Exception:
            pass


def _enum(obj, attr, candidates):
    """按优先级试着设枚举值，都不行就算了。"""
    try:
        valid = {i.identifier for i in obj.bl_rna.properties[attr].enum_items}
    except Exception:
        return
    for c in candidates:
        if c in valid:
            setattr(obj, attr, c)
            return


def render(out_rel, quiet=True):
    """渲染到 art/render/<out_rel>.png，返回绝对路径。"""
    path = os.path.join(RENDER, out_rel)
    if not path.lower().endswith(".png"):
        path += ".png"
    os.makedirs(os.path.dirname(path), exist_ok=True)
    bpy.context.scene.render.filepath = path
    bpy.ops.render.render(write_still=True)
    print("[_lib] rendered ->", path)
    return path


def save_blend(rel):
    """存到 art/blend/<rel>.blend，外部图片一律打包进去。"""
    path = os.path.join(BLEND, rel)
    if not path.lower().endswith(".blend"):
        path += ".blend"
    os.makedirs(os.path.dirname(path), exist_ok=True)
    try:
        bpy.ops.file.pack_all()
    except Exception:
        pass
    bpy.ops.wm.save_as_mainfile(filepath=path)
    print("[_lib] saved ->", path)
    return path



# ---------------------------------------------------------------- 节点查找
# Blender 界面可能是中文的，节点的 .name 会被本地化（"原理化 BSDF"），
# 所以一律按 bl_idname 找，别按名字找。
def node_of(node_tree, idname):
    for n in node_tree.nodes:
        if n.bl_idname == idname:
            return n
    return None


def bsdf_of(material):
    return node_of(material.node_tree, "ShaderNodeBsdfPrincipled")


# ================================================================ 材质
def mat(name, base=(0.5, 0.5, 0.5), rough=0.7, metal=0.0, spec=0.35,
        emit=None, emit_str=1.0, alpha=1.0, ior=1.45, sheen=0.0):
    """建一个 Principled BSDF 材质；同名直接复用。"""
    if name in bpy.data.materials:
        return bpy.data.materials[name]
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    bsdf = bsdf_of(m)
    if bsdf is None:
        return m
    inp = bsdf.inputs

    def put(key, val):
        if key in inp:
            inp[key].default_value = val

    put("Base Color", (*base, 1.0) if len(base) == 3 else base)
    put("Roughness", rough)
    put("Metallic", metal)
    put("IOR", ior)
    put("Alpha", alpha)
    for k in ("Specular IOR Level", "Specular"):
        if k in inp:
            inp[k].default_value = spec
            break
    for k in ("Sheen Weight", "Sheen"):
        if k in inp and sheen:
            inp[k].default_value = sheen
            break
    if emit is not None:
        for k in ("Emission Color", "Emission"):
            if k in inp:
                inp[k].default_value = (*emit, 1.0) if len(emit) == 3 else emit
                break
        put("Emission Strength", emit_str)
    if alpha < 1.0:
        m.blend_method = "BLEND" if hasattr(m, "blend_method") else m.blend_method
    return m


def mat_picture(name, path, rough=0.62, value=1.0, emit=0.0):
    """把一张图直接贴成材质（海报 / 照片 / 招贴）。同名复用。

    跟 `pbr()` 不是一回事：`pbr()` 是 art/lib/texture/<id>/ 那种**可平铺**的
    PBR 贴图组，会按 scale 重复；这里是**一张图铺满一个面**，用面自带的
    0..1 UV，不重复。

    ## **只能贴 `plane()`，不能贴 `box()`**（2026-09-07 更正）

    原来这行写的是"`plane()` / `box()` 建出来的面 UV 正好就是 0..1"，
    **box 那半句是错的**。Blender 默认立方体走的是十字展开，
    每个面只分到 0.25 x 0.25 的一块：

        -X  u 0.375..0.625  v 0.00..0.25      +Y  ... v 0.25..0.50
        +X  u 0.375..0.625  v 0.50..0.75      -Y  ... v 0.75..1.00
        -Z  u 0.125..0.375  v 0.50..0.75      +Z  u 0.625..0.875 ...

    所以贴到 box 上看见的是**原图某个 1/16 的角**放大四倍。
    （6F 首席研究员那块 TG STUDIO 的标就是这么翻的车：
    渲出来只剩"一个长方形加一道弧"。）真要贴 box，得自己加一个
    Mapping 节点把那一小块拉回 0..1；一般情况直接用 `plane()`。

    `value` <1 可以把图压暗一档 —— 夜里屋子整体偏暗，原图直接贴上去会
    亮得像自己在发光。`emit` 给一点自发光可以让它在暗处仍然读得出来。

    图找不到就退回一块灰板，**不抛异常** —— 少一张海报不该让整间房建不出来。
    """
    if name in bpy.data.materials:
        return bpy.data.materials[name]
    if not os.path.exists(path):
        print("[_lib] 贴图 %s 不在，用灰板顶上" % path)
        return mat(name, (0.35, 0.34, 0.32), rough=rough)
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    bsdf = bsdf_of(m)
    tex = nt.nodes.new("ShaderNodeTexImage")
    tex.image = bpy.data.images.load(path, check_existing=True)
    tex.location = (-520, 200)
    src = tex.outputs["Color"]
    if value != 1.0:
        mix = nt.nodes.new("ShaderNodeMixRGB")
        mix.blend_type = "MULTIPLY"
        mix.inputs["Fac"].default_value = 1.0
        mix.inputs["Color2"].default_value = (value, value, value, 1.0)
        mix.location = (-280, 200)
        nt.links.new(mix.inputs["Color1"], src)
        src = mix.outputs["Color"]
    if bsdf is not None:
        nt.links.new(bsdf.inputs["Base Color"], src)
        bsdf.inputs["Roughness"].default_value = rough
        if emit:
            for k in ("Emission Color", "Emission"):
                if k in bsdf.inputs:
                    nt.links.new(bsdf.inputs[k], src)
                    break
            if "Emission Strength" in bsdf.inputs:
                bsdf.inputs["Emission Strength"].default_value = emit
    return m


def mat_noise(name, base=(0.3, 0.3, 0.3), rough=0.8, scale=18.0,
              detail=6.0, contrast=0.35, metal=0.0):
    """带程序化噪声脏污的材质 —— 平面墙/地板不至于死板。"""
    if name in bpy.data.materials:
        return bpy.data.materials[name]
    m = mat(name, base=base, rough=rough, metal=metal)
    nt = m.node_tree
    bsdf = bsdf_of(m)
    if bsdf is None:
        return m
    tex = nt.nodes.new("ShaderNodeTexNoise")
    tex.inputs["Scale"].default_value = scale
    tex.inputs["Detail"].default_value = detail
    tex.location = (-760, 220)
    ramp = nt.nodes.new("ShaderNodeValToRGB")
    ramp.location = (-560, 220)
    ramp.color_ramp.elements[0].position = 0.5 - contrast
    ramp.color_ramp.elements[1].position = 0.5 + contrast
    mixn = nt.nodes.new("ShaderNodeMix")
    mixn.data_type = "RGBA"
    mixn.blend_type = "MULTIPLY"
    mixn.location = (-340, 260)
    mixn.inputs["Factor"].default_value = 0.55
    mixn.inputs[6].default_value = (*base, 1.0)
    nt.links.new(tex.outputs["Fac"], ramp.inputs["Fac"])
    nt.links.new(ramp.outputs["Color"], mixn.inputs[7])
    nt.links.new(mixn.outputs[2], bsdf.inputs["Base Color"])
    # 噪声也接一点粗糙度变化
    rr = nt.nodes.new("ShaderNodeMapRange")
    rr.location = (-340, -40)
    rr.inputs["To Min"].default_value = max(0.0, rough - 0.18)
    rr.inputs["To Max"].default_value = min(1.0, rough + 0.18)
    nt.links.new(tex.outputs["Fac"], rr.inputs["Value"])
    nt.links.new(rr.outputs["Result"], bsdf.inputs["Roughness"])
    # 一点凹凸
    bump = nt.nodes.new("ShaderNodeBump")
    bump.location = (-340, -260)
    bump.inputs["Strength"].default_value = 0.12
    nt.links.new(tex.outputs["Fac"], bump.inputs["Height"])
    nt.links.new(bump.outputs["Normal"], bsdf.inputs["Normal"])
    return m


def assign(obj, material):
    obj.data.materials.clear()
    obj.data.materials.append(material)
    return obj


# ================================================================ 几何
def _finish(obj, name, loc, rot, material, scale=None, shade_smooth=False,
            parent=None, collection=None):
    obj.name = name
    obj.location = loc
    obj.rotation_euler = Euler([math.radians(a) for a in rot], "XYZ")
    if scale:
        obj.scale = scale
    if material:
        assign(obj, material)
    if shade_smooth:
        for p in obj.data.polygons:
            p.use_smooth = True
    if parent:
        obj.parent = parent
    if collection:
        for c in obj.users_collection:
            c.objects.unlink(obj)
        collection.objects.link(obj)
    return obj


def box(name, size=(1, 1, 1), loc=(0, 0, 0), rot=(0, 0, 0), material=None,
        parent=None, collection=None, bevel=0.0):
    """size 是**半尺寸**（half-extent）：(1,1,1) = 2x2x2 米的方块。
    这样 loc + size 就能直接对上"这面墙从 z=0 到 z=2.75"这种写法。"""
    bpy.ops.mesh.primitive_cube_add(size=2, location=(0, 0, 0))
    o = bpy.context.active_object
    o.scale = size
    bpy.ops.object.transform_apply(scale=True)
    if bevel > 0:
        b = o.modifiers.new("bev", "BEVEL")
        b.width = bevel
        b.segments = 2
        b.limit_method = "ANGLE"
    return _finish(o, name, loc, rot, material, parent=parent,
                   collection=collection)


def plane(name, size=(1, 1), loc=(0, 0, 0), rot=(0, 0, 0), material=None,
          parent=None, collection=None):
    """size 同样是**半尺寸**：(1,1) = 2x2 米的面片。"""
    bpy.ops.mesh.primitive_plane_add(size=2, location=(0, 0, 0))
    o = bpy.context.active_object
    o.scale = (size[0], size[1], 1)
    bpy.ops.object.transform_apply(scale=True)
    return _finish(o, name, loc, rot, material, parent=parent,
                   collection=collection)


def cyl(name, r=0.5, h=1.0, loc=(0, 0, 0), rot=(0, 0, 0), material=None,
        verts=32, parent=None, collection=None, smooth=True):
    bpy.ops.mesh.primitive_cylinder_add(radius=r, depth=h, vertices=verts,
                                        location=(0, 0, 0))
    o = bpy.context.active_object
    return _finish(o, name, loc, rot, material, shade_smooth=smooth,
                   parent=parent, collection=collection)


def sphere(name, r=0.5, loc=(0, 0, 0), rot=(0, 0, 0), material=None,
           segments=32, rings=16, scale=None, parent=None, collection=None):
    bpy.ops.mesh.primitive_uv_sphere_add(radius=r, segments=segments,
                                         ring_count=rings, location=(0, 0, 0))
    o = bpy.context.active_object
    return _finish(o, name, loc, rot, material, scale=scale, shade_smooth=True,
                   parent=parent, collection=collection)


def torus(name, R=0.5, r=0.1, loc=(0, 0, 0), rot=(0, 0, 0), material=None,
          parent=None, collection=None):
    bpy.ops.mesh.primitive_torus_add(major_radius=R, minor_radius=r,
                                     location=(0, 0, 0))
    o = bpy.context.active_object
    return _finish(o, name, loc, rot, material, shade_smooth=True,
                   parent=parent, collection=collection)


def cone(name, r1=0.5, r2=0.0, h=1.0, loc=(0, 0, 0), rot=(0, 0, 0),
         material=None, parent=None, collection=None):
    bpy.ops.mesh.primitive_cone_add(radius1=r1, radius2=r2, depth=h,
                                    location=(0, 0, 0))
    o = bpy.context.active_object
    return _finish(o, name, loc, rot, material, shade_smooth=True,
                   parent=parent, collection=collection)


def empty(name, loc=(0, 0, 0)):
    e = bpy.data.objects.new(name, None)
    e.empty_display_size = 0.2
    e.location = loc
    bpy.context.scene.collection.objects.link(e)
    return e


def group(name):
    """新建一个 Collection 并挂到场景，用来分组开关渲染。"""
    if name in bpy.data.collections:
        c = bpy.data.collections[name]
    else:
        c = bpy.data.collections.new(name)
    if c.name not in bpy.context.scene.collection.children:
        bpy.context.scene.collection.children.link(c)
    return c


def show(collection, visible):
    """开关一个 Collection 的渲染可见性。"""
    collection.hide_render = not visible
    collection.hide_viewport = not visible


# ================================================================ 灯光
def area(name, loc, rot=(0, 0, 0), size=(1, 1), energy=100.0,
         color=(1, 1, 1), spread=180.0, collection=None):
    d = bpy.data.lights.new(name, "AREA")
    d.shape = "RECTANGLE"
    d.size, d.size_y = size
    d.energy = energy
    d.color = color
    _set(d, "spread", math.radians(spread))
    o = bpy.data.objects.new(name, d)
    o.location = loc
    o.rotation_euler = Euler([math.radians(a) for a in rot], "XYZ")
    (collection or bpy.context.scene.collection).objects.link(o)
    return o


def point(name, loc, energy=60.0, color=(1, 1, 1), radius=0.08,
          collection=None):
    d = bpy.data.lights.new(name, "POINT")
    d.energy = energy
    d.color = color
    d.shadow_soft_size = radius
    o = bpy.data.objects.new(name, d)
    o.location = loc
    (collection or bpy.context.scene.collection).objects.link(o)
    return o


def spot(name, loc, rot=(0, 0, 0), energy=200.0, color=(1, 1, 1),
         angle=50.0, blend=0.35, radius=0.05, collection=None):
    d = bpy.data.lights.new(name, "SPOT")
    d.energy = energy
    d.color = color
    d.spot_size = math.radians(angle)
    d.spot_blend = blend
    d.shadow_soft_size = radius
    o = bpy.data.objects.new(name, d)
    o.location = loc
    o.rotation_euler = Euler([math.radians(a) for a in rot], "XYZ")
    (collection or bpy.context.scene.collection).objects.link(o)
    return o


def world(color=(0.02, 0.02, 0.025), strength=0.15):
    """环境光。恐怖场景默认压得很暗，只留一点点填充。"""
    w = bpy.data.worlds.get("HorrorWorld") or bpy.data.worlds.new("HorrorWorld")
    w.use_nodes = True
    bg = node_of(w.node_tree, "ShaderNodeBackground")
    if bg:
        bg.inputs[0].default_value = (*color, 1.0)
        bg.inputs[1].default_value = strength
    bpy.context.scene.world = w
    return w


# ================================================================ 相机
def camera(loc=(0, -4, 1.5), look_at=(0, 0, 1.2), focal=28.0,
           shift=(0.0, 0.0), sensor=36.0, dof_target=None, fstop=2.8):
    """建相机并对准 look_at。focal 小 = 广角 = 房间显得深。"""
    cd = bpy.data.cameras.new("Cam")
    cd.lens = focal
    cd.sensor_width = sensor
    cd.shift_x, cd.shift_y = shift
    o = bpy.data.objects.new("Cam", cd)
    o.location = loc
    bpy.context.scene.collection.objects.link(o)
    bpy.context.scene.camera = o
    aim(o, look_at)
    if dof_target is not None:
        cd.dof.use_dof = True
        cd.dof.focus_distance = (Vector(loc) - Vector(dof_target)).length
        cd.dof.aperture_fstop = fstop
    return o


def aim(obj, target):
    """把物体的 -Z 轴对准 target（相机/灯都能用）。"""
    d = Vector(target) - obj.location
    obj.rotation_euler = d.to_track_quat("-Z", "Y").to_euler()
    bpy.context.view_layer.update()
    return obj


def cam_1pt(z=1.55, dist=5.2, focal=24.0, look_z=None, shift=(0.0, 0.0)):
    """一点透视：相机放在 -Y 轴上平视，用来拍房间正面。"""
    return camera(loc=(0, -dist, z), look_at=(0, 0, look_z if look_z is not None else z),
                  focal=focal, shift=shift)


# ================================================================ 杂项
def frame_all(margin=1.06):
    """把相机拉到刚好框住全部可见物体（角色贴图常用）。"""
    bpy.ops.object.select_all(action="DESELECT")
    for o in bpy.context.scene.objects:
        if o.type == "MESH" and not o.hide_render:
            o.select_set(True)
    if bpy.context.selected_objects:
        bpy.ops.view3d.camera_to_view_selected()
        cam = bpy.context.scene.camera
        cam.data.sensor_width *= margin
    return bpy.context.scene.camera


def info():
    sc = bpy.context.scene
    return dict(engine=sc.render.engine,
                res=(sc.render.resolution_x, sc.render.resolution_y),
                transparent=sc.render.film_transparent,
                view=sc.view_settings.view_transform,
                look=sc.view_settings.look,
                objects=len(sc.objects))


# ================================================================ 投影校验
def project_px(point, scene=None):
    """把一个 3D 点投影成渲染图上的像素坐标 (px, py)，左上原点。
    用来验证"门到底落在第几列像素"，不用靠肉眼猜。"""
    from bpy_extras.object_utils import world_to_camera_view
    # 直接改过 rotation_euler / location 之后 matrix_world 是脏的，必须先刷依赖图，
    # 否则投影出来是错的（左右会反、坐标会超界）。
    bpy.context.view_layer.update()
    sc = scene or bpy.context.scene
    co = world_to_camera_view(sc, sc.camera, Vector(point))
    w = sc.render.resolution_x * sc.render.resolution_percentage / 100.0
    h = sc.render.resolution_y * sc.render.resolution_percentage / 100.0
    return (co.x * w, (1.0 - co.y) * h, co.z)   # z<0 表示在相机背后


def rect_px(points, scene=None):
    """一组 3D 点的屏幕包围盒 dict(x, y, w, h, right, bot)。"""
    pts = [project_px(p, scene) for p in points]
    xs = [p[0] for p in pts]
    ys = [p[1] for p in pts]
    return dict(x=round(min(xs)), y=round(min(ys)),
                right=round(max(xs)), bot=round(max(ys)),
                w=round(max(xs) - min(xs)), h=round(max(ys) - min(ys)))


# ================================================================ 更多材质
def mat_checker(name, c1=(0.16, 0.16, 0.17), c2=(0.42, 0.40, 0.38),
                scale=9.0, rough=0.42, grime=0.35):
    """棋盘格地板 —— FNAF 那种黑白方砖，再叠一层脏污噪声。"""
    if name in bpy.data.materials:
        return bpy.data.materials[name]
    m = mat(name, base=c1, rough=rough)
    nt = m.node_tree
    bsdf = bsdf_of(m)
    tc = nt.nodes.new("ShaderNodeTexCoord"); tc.location = (-1100, 200)
    chk = nt.nodes.new("ShaderNodeTexChecker"); chk.location = (-880, 200)
    chk.inputs["Scale"].default_value = scale
    chk.inputs["Color1"].default_value = (*c1, 1.0)
    chk.inputs["Color2"].default_value = (*c2, 1.0)
    nt.links.new(tc.outputs["Object"], chk.inputs["Vector"])

    grm = nt.nodes.new("ShaderNodeTexNoise"); grm.location = (-880, -80)
    grm.inputs["Scale"].default_value = 5.0
    grm.inputs["Detail"].default_value = 8.0
    mx = nt.nodes.new("ShaderNodeMix"); mx.data_type = "RGBA"
    mx.blend_type = "MULTIPLY"; mx.location = (-620, 120)
    mx.inputs["Factor"].default_value = grime
    nt.links.new(chk.outputs["Color"], mx.inputs[6])
    nt.links.new(grm.outputs["Color"], mx.inputs[7])
    nt.links.new(mx.outputs[2], bsdf.inputs["Base Color"])

    bmp = nt.nodes.new("ShaderNodeBump"); bmp.location = (-620, -260)
    bmp.inputs["Strength"].default_value = 0.06
    nt.links.new(grm.outputs["Fac"], bmp.inputs["Height"])
    nt.links.new(bmp.outputs["Normal"], bsdf.inputs["Normal"])
    return m


def mat_stripe(name, c1=(0.30, 0.28, 0.24), c2=(0.20, 0.19, 0.17),
               scale=26.0, rough=0.62, axis="Z"):
    """条纹墙裙 / 瓷砖墙。"""
    if name in bpy.data.materials:
        return bpy.data.materials[name]
    m = mat(name, base=c1, rough=rough)
    nt = m.node_tree
    bsdf = bsdf_of(m)
    tc = nt.nodes.new("ShaderNodeTexCoord"); tc.location = (-1100, 200)
    sep = nt.nodes.new("ShaderNodeSeparateXYZ"); sep.location = (-900, 200)
    nt.links.new(tc.outputs["Object"], sep.inputs["Vector"])
    wav = nt.nodes.new("ShaderNodeTexWave"); wav.location = (-700, 200)
    wav.wave_type = "BANDS"; wav.bands_direction = axis
    wav.inputs["Scale"].default_value = scale
    wav.wave_profile = "SAW"
    nt.links.new(tc.outputs["Object"], wav.inputs["Vector"])
    ramp = nt.nodes.new("ShaderNodeValToRGB"); ramp.location = (-500, 200)
    ramp.color_ramp.interpolation = "CONSTANT"
    ramp.color_ramp.elements[0].color = (*c1, 1.0)
    ramp.color_ramp.elements[1].position = 0.5
    ramp.color_ramp.elements[1].color = (*c2, 1.0)
    nt.links.new(wav.outputs["Fac"], ramp.inputs["Fac"])
    nt.links.new(ramp.outputs["Color"], bsdf.inputs["Base Color"])
    return m


# ================================================================ Marlow's 专用材质
# 基调见 memory/art-style-marlows.md：1970s 英国海滨游乐厅
# 芥末黄 + 鸭蛋青 + 锈橙；钠灯橙对撞应急灯绿

PALETTE = {
    "cream":     (0.470, 0.395, 0.258),   # 米白涂料（受潮发黄）
    "teal":      (0.055, 0.190, 0.185),   # 鸭蛋青搪瓷漆
    "teal_lit":  (0.090, 0.270, 0.258),
    "mustard":   (0.520, 0.360, 0.070),   # 芥末黄压边
    "rust":      (0.230, 0.098, 0.040),   # 锈橙
    "green_mtl": (0.048, 0.088, 0.062),   # 锤纹漆深绿
    "brass":     (0.480, 0.330, 0.115),   # 黄铜投币口
    "terrazzo":  (0.300, 0.278, 0.228),   # 水磨石米黄底
    "felt_tan":  (0.270, 0.185, 0.110),   # 布偶毛毡
    "sodium":    (1.000, 0.720, 0.360),   # 钠灯
    "emergency": (0.350, 1.000, 0.550),   # 应急指示灯
}


def mat_terrazzo(name, base=None, chip_scale=48.0, chip_amount=0.55,
                 rough=0.30, wear=0.30):
    """水磨石地面：米黄底 + 随机色石子。本作地面统一用这个，不许再用棋盘格。"""
    if name in bpy.data.materials:
        return bpy.data.materials[name]
    base = base or PALETTE["terrazzo"]
    m = mat(name, base=base, rough=rough, spec=0.5)
    nt, bsdf = m.node_tree, bsdf_of(m)
    tc = nt.nodes.new("ShaderNodeTexCoord"); tc.location = (-1300, 200)

    vor = nt.nodes.new("ShaderNodeTexVoronoi"); vor.location = (-1100, 300)
    vor.feature = "F1"; vor.inputs["Scale"].default_value = chip_scale
    vor.inputs["Randomness"].default_value = 1.0
    nt.links.new(tc.outputs["Object"], vor.inputs["Vector"])

    hsv = nt.nodes.new("ShaderNodeHueSaturation"); hsv.location = (-900, 360)
    hsv.inputs["Saturation"].default_value = 0.30
    hsv.inputs["Value"].default_value = 0.45
    nt.links.new(vor.outputs["Color"], hsv.inputs["Color"])

    # 石子内部 vs 水泥缝
    edge = nt.nodes.new("ShaderNodeValToRGB"); edge.location = (-900, 120)
    edge.color_ramp.elements[0].position = 0.02
    edge.color_ramp.elements[1].position = 0.16
    nt.links.new(vor.outputs["Distance"], edge.inputs["Fac"])

    mix1 = nt.nodes.new("ShaderNodeMix"); mix1.data_type = "RGBA"
    mix1.location = (-660, 300); mix1.inputs["Factor"].default_value = chip_amount
    mix1.inputs[6].default_value = (*base, 1.0)
    nt.links.new(hsv.outputs["Color"], mix1.inputs[7])

    grout = nt.nodes.new("ShaderNodeMix"); grout.data_type = "RGBA"
    grout.location = (-460, 300)
    nt.links.new(edge.outputs["Color"], grout.inputs["Factor"])
    grout.inputs[6].default_value = (base[0] * 0.55, base[1] * 0.55, base[2] * 0.55, 1.0)
    nt.links.new(mix1.outputs[2], grout.inputs[7])

    # 磨损：中间走道被踩得发亮
    wr = nt.nodes.new("ShaderNodeTexNoise"); wr.location = (-1100, -140)
    wr.inputs["Scale"].default_value = 2.4
    wr.inputs["Detail"].default_value = 6.0
    rr = nt.nodes.new("ShaderNodeMapRange"); rr.location = (-660, -140)
    rr.inputs["To Min"].default_value = max(0.02, rough - wear)
    rr.inputs["To Max"].default_value = min(1.0, rough + wear)
    nt.links.new(wr.outputs["Fac"], rr.inputs["Value"])
    nt.links.new(rr.outputs["Result"], bsdf.inputs["Roughness"])
    nt.links.new(grout.outputs[2], bsdf.inputs["Base Color"])

    bmp = nt.nodes.new("ShaderNodeBump"); bmp.location = (-460, -320)
    bmp.inputs["Strength"].default_value = 0.05
    nt.links.new(edge.outputs["Color"], bmp.inputs["Height"])
    nt.links.new(bmp.outputs["Normal"], bsdf.inputs["Normal"])
    return m


def mat_enamel(name, base=None, rough=0.22, scale=6.0, streak=0.30):
    """搪瓷漆墙裙：半光、有竖向水渍条纹（海边潮气顺墙往下流）。"""
    if name in bpy.data.materials:
        return bpy.data.materials[name]
    base = base or PALETTE["teal"]
    m = mat(name, base=base, rough=rough, spec=0.62)
    nt, bsdf = m.node_tree, bsdf_of(m)
    tc = nt.nodes.new("ShaderNodeTexCoord"); tc.location = (-1200, 160)
    st = nt.nodes.new("ShaderNodeMapping"); st.location = (-1020, 160)
    st.inputs["Scale"].default_value = (7.0, 7.0, 0.35)   # 竖向拉长 = 流痕
    nt.links.new(tc.outputs["Object"], st.inputs["Vector"])
    nz = nt.nodes.new("ShaderNodeTexNoise"); nz.location = (-840, 160)
    nz.inputs["Scale"].default_value = scale
    nz.inputs["Detail"].default_value = 8.0
    nt.links.new(st.outputs["Vector"], nz.inputs["Vector"])
    mx = nt.nodes.new("ShaderNodeMix"); mx.data_type = "RGBA"
    mx.blend_type = "MULTIPLY"; mx.location = (-620, 200)
    mx.inputs["Factor"].default_value = streak
    mx.inputs[6].default_value = (*base, 1.0)
    nt.links.new(nz.outputs["Color"], mx.inputs[7])
    nt.links.new(mx.outputs[2], bsdf.inputs["Base Color"])
    rr = nt.nodes.new("ShaderNodeMapRange"); rr.location = (-620, -60)
    rr.inputs["To Min"].default_value = rough
    rr.inputs["To Max"].default_value = min(1.0, rough + 0.45)
    nt.links.new(nz.outputs["Fac"], rr.inputs["Value"])
    nt.links.new(rr.outputs["Result"], bsdf.inputs["Roughness"])
    return m


def mat_hammerite(name, base=None, rough=0.46, metal=0.72, scale=90.0,
                  bump=0.22):
    """锤纹漆金属：门、门框、机柜。深绿，表面是一颗颗锤打凹坑。"""
    if name in bpy.data.materials:
        return bpy.data.materials[name]
    base = base or PALETTE["green_mtl"]
    m = mat(name, base=base, rough=rough, metal=metal)
    nt, bsdf = m.node_tree, bsdf_of(m)
    tc = nt.nodes.new("ShaderNodeTexCoord"); tc.location = (-1000, 60)
    vor = nt.nodes.new("ShaderNodeTexVoronoi"); vor.location = (-800, 60)
    vor.feature = "SMOOTH_F1"
    vor.inputs["Scale"].default_value = scale
    if "Smoothness" in vor.inputs:
        vor.inputs["Smoothness"].default_value = 1.0
    nt.links.new(tc.outputs["Object"], vor.inputs["Vector"])
    bmp = nt.nodes.new("ShaderNodeBump"); bmp.location = (-580, 60)
    bmp.inputs["Strength"].default_value = bump
    nt.links.new(vor.outputs["Distance"], bmp.inputs["Height"])
    nt.links.new(bmp.outputs["Normal"], bsdf.inputs["Normal"])
    rr = nt.nodes.new("ShaderNodeMapRange"); rr.location = (-580, -180)
    rr.inputs["To Min"].default_value = rough - 0.12
    rr.inputs["To Max"].default_value = rough + 0.16
    nt.links.new(vor.outputs["Distance"], rr.inputs["Value"])
    nt.links.new(rr.outputs["Result"], bsdf.inputs["Roughness"])
    return m


def mat_plaster(name, base=None, rough=0.90, peel=0.35):
    """受潮起皮的糙面涂料 —— 墙裙以上的部分。"""
    if name in bpy.data.materials:
        return bpy.data.materials[name]
    base = base or PALETTE["cream"]
    m = mat_noise(name, base=base, rough=rough, scale=7.0, detail=9.0,
                  contrast=0.22)
    nt, bsdf = m.node_tree, bsdf_of(m)
    # 再叠一层大块的水渍
    st = nt.nodes.new("ShaderNodeTexMusgrave") if hasattr(bpy.types, "ShaderNodeTexMusgrave") \
        else nt.nodes.new("ShaderNodeTexNoise")
    st.location = (-1000, -420)
    if "Scale" in st.inputs:
        st.inputs["Scale"].default_value = 2.1
    bmp = nt.nodes.new("ShaderNodeBump"); bmp.location = (-780, -460)
    bmp.inputs["Strength"].default_value = peel * 0.5
    nt.links.new(st.outputs[0], bmp.inputs["Height"])
    return m


# ================================================================ 全景相机
# 办公室那张 2048x720 在 Godot 里是被相机横向平移着看的。
# 用普通直线透视渲，平移起来像在推一张平面照片；
# 换成等距柱状投影(equirectangular)后，横向像素 ∝ 水平角度，
# 平移就等于"转头"，这才有全景感。竖线保持竖直，只有横线会轻微弯曲。
# 代价：只有 Cycles 支持全景相机，EEVEE 会当普通透视渲。

def cam_pano(loc=(0.0, -1.2, 1.15), hfov=150.0, vfov=None, res=None,
             heading=0.0):
    """建一个等距柱状全景相机，朝 +Y。
    hfov/vfov 单位是度；vfov 不给就按渲染分辨率的宽高比算，保证像素不被拉伸。"""
    sc = bpy.context.scene
    w = res[0] if res else sc.render.resolution_x
    h = res[1] if res else sc.render.resolution_y
    if vfov is None:
        vfov = hfov * h / float(w)

    cd = bpy.data.cameras.new("PanoCam")
    cd.type = "PANO"
    # 4.3 起全景参数从 data.cycles.* 挪到了 data.*，两边都试
    targets = [cd] + ([cd.cycles] if hasattr(cd, "cycles") else [])
    for t in targets:
        _enum(t, "panorama_type", ["EQUIRECTANGULAR"])
        _set(t, "longitude_min", math.radians(-hfov / 2))
        _set(t, "longitude_max", math.radians(hfov / 2))
        _set(t, "latitude_min", math.radians(-vfov / 2))
        _set(t, "latitude_max", math.radians(vfov / 2))

    o = bpy.data.objects.new("PanoCam", cd)
    o.location = loc
    # 全景相机的默认朝向是 -Z；转成"平视 +Y"，再叠一个可选的水平转角
    o.rotation_euler = Euler((math.radians(90), 0.0,
                              math.radians(heading)), "XYZ")
    sc.collection.objects.link(o)
    sc.camera = o
    sc.render.engine = "CYCLES"
    bpy.context.view_layer.update()
    o["hfov"] = hfov
    o["vfov"] = vfov
    return o


def project_px_pano(point, cam=None, scene=None):
    """全景相机的投影必须自己算 —— world_to_camera_view 只认透视相机。
    返回 (px, py, dist)。"""
    sc = scene or bpy.context.scene
    cam = cam or sc.camera
    hfov = math.radians(cam.get("hfov", 150.0))
    vfov = math.radians(cam.get("vfov", hfov * sc.render.resolution_y
                                / float(sc.render.resolution_x)))
    # **必须换到相机局部坐标再算** —— 不能拿世界方位当经度。
    # 老版写的是 `lon = atan2(d.x, d.y)`，那等于假定相机 heading 永远是 0。
    # cam_pano 支持 heading（2F 那批全景靠它把接缝甩到没门的墙上），
    # 一旦 heading 非 0，老公式算出来的还是**没转之前**的角度 ——
    # 表现是每扇门都报在 180 度（接缝上），而图里它们明明已经挪开了。
    #
    # Blender 相机的局部朝向：**前方 -Z、上方 +Y、右手 +X**。
    # cam_pano 把相机绕 X 转了 90 度让它"平视 +Y"，再叠 heading 绕 Z ——
    # 这两步都在 matrix_world 里，取逆一次全都算进去了，不用自己推符号。
    #
    # heading=0 时这套公式**跟老版逐字等价**（Rx(90) 把局部 (x,y,z) 映到
    # 世界 (x,-z,y)，代进去正好还原成 atan2(wx, wy)），所以办公室和回头看
    # 那两张全景不受影响。
    local = cam.matrix_world.inverted() @ Vector(point)
    lon = math.atan2(local.x, -local.z)
    lat = math.atan2(local.y, math.hypot(local.x, local.z))
    w, h = sc.render.resolution_x, sc.render.resolution_y
    # 距离用 local.length —— 旋转不改变模长，跟原来的 d.length 完全等价
    return ((0.5 + lon / hfov) * w, (0.5 - lat / vfov) * h, local.length)


def rect_px_pano(points, cam=None, scene=None):
    pts = [project_px_pano(p, cam, scene) for p in points]
    xs = [p[0] for p in pts]
    ys = [p[1] for p in pts]
    return dict(x=round(min(xs)), y=round(min(ys)),
                right=round(max(xs)), bot=round(max(ys)),
                w=round(max(xs) - min(xs)), h=round(max(ys) - min(ys)))
