# -*- coding: utf-8 -*-
"""
build_fire_fx.py —— 自爆结局的**火 / 爆炸 / 烟**：Mantaflow 真模拟，Cycles 渲成序列帧

    D:/blender.exe -b --python art/script/headless.py -- firefx            # 三样全出
    D:/blender.exe -b --python art/script/headless.py -- firefx flame      # 只出火苗
    D:/blender.exe -b --python art/script/headless.py -- firefx boom
    D:/blender.exe -b --python art/script/headless.py -- firefx smoke
    D:/blender.exe -b --python art/script/headless.py -- firefx flame preview   # 小分辨率试一下
    python art/script/post_fire_fx.py                                       # 拼成 8x8 序列图

    -> art/render/fx/flame/f%03d.png    火苗（循环）
    -> art/render/fx/boom/f%03d.png     爆炸（一次）
    -> art/render/fx/smoke/f%03d.png    烟团（循环）

用户令 2026-09-10：「火焰使用真实火焰纹理 并且使用 blender + 2d 场景」。

## 为什么是流体模拟，不是画的也不是噪声算的

之前两版：径向渐变圆点 -> 噪声圆点 -> 噪声算的"火苗"。都是**假的形状**，
放大到两三米、几百颗叠在楼前面就是一片发光的棉花。火焰的形状、
翻滚、撕裂只有真的流体给得出来 —— Blender 自带 Mantaflow，气体 + 燃料
就是火，Cycles 的 Principled Volume 按温度给黑体色。**没有下任何素材**。

## 三个模拟

    flame   一个圆口往上喷燃料，域 1.6 x 1.0 x 2.8 米，正面正交相机
            渲 80 帧，后期把最后 16 帧淡进开头 16 帧 -> 64 帧无缝循环
    boom    球心一下子放出燃料 + 烟（只喷 3 帧），初速朝外，
            域 8 米见方；64 帧一次性：白核 -> 火球 -> 翻成烟 -> 散
    smoke   只有烟、不点火，慢慢往上滚；同 flame 做成循环

## 出图是**带 alpha 的**，Godot 那边当精灵贴

`film_transparent`，体积在透明底上渲出来 alpha 就是密度。
不用抠像、不用黑底相加那套（那样烟就没法做，烟是暗的）。

## 为什么每帧只有 256 像素

火苗在 2880 宽的门口那张图上就一格窗那么大（2F 一格窗约 90 像素高，
火舔上去两三倍也就两三百像素）。256 够；给到 512 序列图就是 4096 见方，
Godot 导进去 64 MB 显存，给一段结局不值。
"""

import importlib
import math
import os
import sys

sys.path.insert(0, r"D:/godot/project/exp/art/script")

import bpy                                      # noqa: E402

import _lib                                     # noqa: E402
importlib.reload(_lib)
from _lib import *                              # noqa: F403,E402

OUT = os.path.join(RENDER, "fx")
CACHE = os.path.join(RENDER, "fx", "_cache")     # Mantaflow 的缓存，几百 MB，不进 git

FRAME_PX = 256
FRAMES = 64          # 序列图 8x8
LOOP_XFADE = 16      # 循环那两条多渲这么多帧，后期淡接
SAMPLES = 48
PREVIEW_SAMPLES = 24

## 三个模拟各自的参数
SIMS = {
    "flame": {
        "dom": (0.8, 0.5, 1.4),          # 域的半尺寸（米）
        "res": 96,
        "loop": True,
        "warm": 24,                      # 先跑这么多帧让火稳定下来再录
        "fps": 24,
    },
    "boom": {
        "dom": (4.2, 4.2, 5.6),          # 高一点：火球烧完变成烟往上冲，别冲出画
        "res": 96,
        "loop": False,
        "warm": 0,
        "fps": 24,
    },
    "smoke": {
        "dom": (2.0, 1.4, 2.6),
        "res": 80,
        "loop": True,
        "warm": 30,
        "fps": 24,
    },
}


def _domain(name, half, res, cache_dir):
    o = box("dom_" + name, half, loc=(0, 0, 0))
    md = o.modifiers.new("fluid", "FLUID")
    md.fluid_type = "DOMAIN"
    ds = md.domain_settings
    ds.domain_type = "GAS"
    ds.resolution_max = res
    ds.use_adaptive_domain = False
    ds.cache_type = "ALL"
    ds.cache_directory = cache_dir
    # 烟和热各自的浮力。热的那一档给大一点，火才往上窜
    ds.alpha = 1.0
    ds.beta = 2.2
    ds.vorticity = 0.15
    ds.flame_smoke = 1.0
    ds.flame_vorticity = 0.45
    ds.flame_ignition = 1.5
    ds.flame_max_temp = 3.0
    ds.burning_rate = 0.75
    ds.use_dissolve_smoke = False
    return o, ds


def _volume_mat(name, density=4.0, emit=6.0, smoke_col=(0.55, 0.5, 0.46), fire=True):
    """域的材质：Principled Volume。

    **不用黑体那一路**（Blackbody Intensity + temperature 属性）：第一版试过，
    预览里一点橙色都没有，只有一团灰噪点。改成把模拟的 `flame` 网格直接
    接到 Emission Strength 上、颜色按 flame 的强弱走一条 ramp（暗红 -> 橙 ->
    黄 -> 近白）—— 火的颜色由自己定，跟温度换算无关，稳。
    烟的密度仍然从 `density` 网格来。
    """
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    for n in list(nt.nodes):
        nt.nodes.remove(n)
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    pv = nt.nodes.new("ShaderNodeVolumePrincipled")
    pv.location = (-300, 0)
    pv.inputs["Color"].default_value = (*smoke_col, 1.0)
    pv.inputs["Blackbody Intensity"].default_value = 0.0
    # 密度 = density 网格 x 系数
    ad = nt.nodes.new("ShaderNodeAttribute")
    ad.attribute_name = "density"
    ad.location = (-900, 200)
    md = nt.nodes.new("ShaderNodeMath")
    md.operation = "MULTIPLY"
    md.inputs[1].default_value = density
    md.location = (-600, 200)
    nt.links.new(ad.outputs["Fac"], md.inputs[0])
    dens_out = md.outputs[0]
    if fire:
        af = nt.nodes.new("ShaderNodeAttribute")
        af.attribute_name = "flame"
        af.location = (-900, -200)
        me = nt.nodes.new("ShaderNodeMath")
        me.operation = "MULTIPLY"
        me.inputs[1].default_value = emit
        me.location = (-600, -200)
        nt.links.new(af.outputs["Fac"], me.inputs[0])
        nt.links.new(me.outputs[0], pv.inputs["Emission Strength"])
        ramp = nt.nodes.new("ShaderNodeValToRGB")
        ramp.location = (-600, -420)
        cr = ramp.color_ramp
        cr.elements[0].position = 0.0
        cr.elements[0].color = (0.70, 0.04, 0.005, 1.0)
        cr.elements[1].position = 1.0
        cr.elements[1].color = (1.0, 0.92, 0.62, 1.0)
        e = cr.elements.new(0.50)
        e.color = (1.0, 0.30, 0.03, 1.0)
        e = cr.elements.new(0.85)
        e.color = (1.0, 0.68, 0.14, 1.0)
        nt.links.new(af.outputs["Fac"], ramp.inputs["Fac"])
        nt.links.new(ramp.outputs["Color"], pv.inputs["Emission Color"])
        # 火自己也要有一点密度，不然透明底上它的 alpha 是 0（发光不遮挡）
        mf = nt.nodes.new("ShaderNodeMath")
        mf.operation = "MULTIPLY"
        mf.inputs[1].default_value = 3.5
        mf.location = (-600, 0)
        nt.links.new(af.outputs["Fac"], mf.inputs[0])
        add = nt.nodes.new("ShaderNodeMath")
        add.operation = "ADD"
        add.location = (-420, 120)
        nt.links.new(md.outputs[0], add.inputs[0])
        nt.links.new(mf.outputs[0], add.inputs[1])
        dens_out = add.outputs[0]
    # **Density 只接一次**：先接一根再想换，`links.new` 不一定会替掉旧的
    # （第二版预览 alpha 一直只有 0.12，就是密度还挂在只有烟的那一路上）。
    nt.links.new(dens_out, pv.inputs["Density"])
    nt.links.new(pv.outputs["Volume"], out.inputs["Volume"])
    return m


def _flow(name, loc, r, kind="BOTH", fuel=1.0, temp=1.5, vel=0.0, vrand=0.0):
    o = sphere("flow_" + name, r=r, loc=loc)
    o.display_type = "WIRE"
    o.hide_render = True
    mf = o.modifiers.new("fluid", "FLUID")
    mf.fluid_type = "FLOW"
    fs = mf.flow_settings
    fs.flow_type = kind                 # FIRE / SMOKE / BOTH
    fs.flow_behavior = "INFLOW"
    fs.fuel_amount = fuel
    fs.temperature = temp
    fs.density = 1.0
    fs.surface_distance = 0.6
    if vel > 0.0:
        fs.use_initial_velocity = True
        fs.velocity_normal = vel
        fs.velocity_random = vrand
    return o, fs


def _ortho_cam(half):
    """正对着 -Y 看的正交相机，画幅正好框住域（方形：按最长边）。"""
    hx, hy, hz = half
    cam = camera(loc=(0.0, -hy - 6.0, 0.0), look_at=(0.0, 0.0, 0.0), focal=50.0)
    cam.data.type = "ORTHO"
    cam.data.ortho_scale = 2.0 * max(hx, hz) * 1.04
    cam.data.clip_end = 100.0
    return cam


def _setup_sim(name, preview):
    p = SIMS[name]
    reset()
    sc = bpy.context.scene
    sc.render.fps = p["fps"]
    cache_dir = os.path.join(CACHE, name)
    os.makedirs(cache_dir, exist_ok=True)
    dom, ds = _domain(name, p["dom"], p["res"], cache_dir)

    if name == "flame":
        # 底下一个圆口往上喷燃料。**口子压在域的底边上**，火从"地面"长起来
        # 口子是**横着的一块**（压扁的球），火才是一片而不是一根蜡烛
        fl, fs = _flow(name, (0.0, 0.0, -p["dom"][2] + 0.16), 0.30, kind="FIRE",
                       fuel=0.6, temp=1.6, vel=0.6, vrand=1.2)
        fl.scale = (2.1, 1.0, 0.45)
        # **燃料量要脉动**：恒定的口子喷出来的是一根稳稳的火柱（像喷灯），
        # 每隔几帧随机改一档，火才会一舔一舔地往上窜。
        import random
        rr = random.Random(7)
        for f in range(1, 200, 3):
            fs.fuel_amount = rr.uniform(0.25, 1.0)
            fs.keyframe_insert("fuel_amount", frame=f)
        ds.vorticity = 0.45
        ds.flame_vorticity = 0.9
        ds.beta = 3.0
        ds.use_noise = True
        ds.noise_scale = 2
        ds.noise_strength = 0.9
        ds.noise_pos_scale = 2.5
        ds.noise_time_anim = 0.2
        dom.data.materials.append(_volume_mat("vol_flame", density=5.0, emit=7.0,
                                              smoke_col=(0.35, 0.32, 0.30)))
        ds.flame_smoke = 0.35            # 火苗那张烟要少，烟另有一张
    elif name == "boom":
        # 球心一下子放出来，只喷 2 帧，**初速要大**（第一版 7 米/秒的球
        # 原地不动、十几帧就散了 —— 那不是炸，是打了个嗝）
        fl, fs = _flow(name, (0.0, 0.0, -2.6), 1.0, kind="BOTH",
                       fuel=1.4, temp=4.0, vel=6.0, vrand=5.0)
        fs.density = 1.8                  # 烟：火球里要有黑烟卷进来才有明暗，全亮就是一个太阳
        fs.surface_distance = 0.5
        # **让球自己胀开**：`velocity_normal` 那点初速推不动（第二版预览里火球
        # 原地不动十几帧）。把发射球在头 5 帧从 0.3 米胀到 3 米，
        # `velocity_factor` 把球面自己的运动速度传给气体 —— 气体是被球面
        # 推出去的，这才是"炸开"。
        fs.velocity_factor = 2.0
        # 燃料**不是均匀灌满球的**：拿一张云纹理调制，火球里才有亮暗翻滚，
        # 不然头十几帧是一块平平的橙饼（第三版预览）。
        tex = bpy.data.textures.new("boom_clouds", "CLOUDS")
        tex.noise_scale = 0.55
        tex.noise_depth = 3
        fs.use_texture = True
        fs.noise_texture = tex
        fs.texture_size = 1.6
        fs.use_inflow = True
        fs.keyframe_insert("use_inflow", frame=1)
        fs.use_inflow = False
        fs.keyframe_insert("use_inflow", frame=7)
        # Blender 5 的 action 是分层的，`action.fcurves` 没了 —— 插关键帧之前
        # 把默认插值改成线性，就不用事后去翻曲线。
        bpy.context.preferences.edit.keyframe_new_interpolation_type = "LINEAR"
        fl.scale = (0.3, 0.3, 0.3)
        fl.keyframe_insert("scale", frame=1)
        fl.scale = (2.2, 2.2, 2.2)
        fl.keyframe_insert("scale", frame=6)
        dom.data.materials.append(_volume_mat("vol_boom", density=5.0, emit=3.0,
                                              smoke_col=(0.40, 0.36, 0.33)))
        ds.flame_smoke = 2.2              # 烧过的地方翻成黑烟，火球里才有明暗翻滚
        # **烧得慢**：0.5 的话火球只亮 8 帧（32 fps 下 0.25 秒）就全黑了，
        # 画面上是一个红饼一闪。0.25 能亮到二十帧上下。
        ds.burning_rate = 0.25
        ds.flame_ignition = 1.0
        ds.beta = 3.5                     # 热得往上冲，最后是一朵蘑菇
        ds.vorticity = 0.8
        ds.flame_vorticity = 1.2
        ds.use_noise = True
        ds.noise_scale = 2
        ds.noise_strength = 1.0
        ds.noise_pos_scale = 2.0
        # 后半程烟要散：对数溶解，64 帧结束时只剩一点
        ds.use_dissolve_smoke = True
        ds.use_dissolve_smoke_log = True
        ds.dissolve_speed = 30
    elif name == "smoke":
        fl, fs = _flow(name, (0.0, 0.0, -p["dom"][2] + 0.5), 0.6, kind="SMOKE",
                       fuel=0.0, temp=0.9, vel=0.6, vrand=0.5)
        fs.density = 1.4
        ds.use_noise = True
        ds.noise_scale = 2
        ds.noise_strength = 0.7
        dom.data.materials.append(_volume_mat("vol_smoke", density=5.0, fire=False,
                                              smoke_col=(0.58, 0.55, 0.52)))
        ds.beta = 1.2
        ds.vorticity = 0.30
        # 烟要有光照才有体积：一盏暖光从右下打过来（楼底下的火），一盏冷天光
        point("smk_warm", (2.5, -3.0, -1.5), energy=900.0, color=(1.0, 0.55, 0.25),
              radius=0.8)
        point("smk_cool", (-2.0, -4.0, 3.0), energy=200.0, color=(0.55, 0.65, 0.85),
              radius=1.5)

    total = p["warm"] + FRAMES + (LOOP_XFADE if p["loop"] else 0)
    sc.frame_start = 1
    sc.frame_end = total
    ds.cache_frame_start = 1
    ds.cache_frame_end = total
    return dom, ds, p, total


def _bake(dom):
    with bpy.context.temp_override(object=dom, active_object=dom, selected_objects=[dom]):
        bpy.ops.fluid.free_all()
        r = bpy.ops.fluid.bake_all()
    print("[firefx] bake ->", r)


def _render_frames(name, p, total, preview):
    """出帧。

    ## 火的颜色要在**黑底**上渲，不能用透明底

    透明底下体积的 alpha 只来自密度，火焰发光不挡光、alpha 很低；而 PNG 存的是
    straight alpha —— 颜色被除以一个很小的 alpha，火心全被拉成白的、噪点也被
    放大（第三版预览就是这样）。黑底上渲出来的 RGB 就是火真正发出的光，
    alpha 后期按亮度算（火是加法的，本来就该这么合）。

    烟不一样：烟是挡光的，透明底的 alpha 就是它的密度，直接用；它的颜色是
    散射出来的，straight alpha 下也不会翻车。爆炸两样都有：黑底一张要颜色、
    透明底一张只要 alpha，后期合并（`post_fire_fx.py`）。
    """
    px = FRAME_PX if not preview else FRAME_PX // 2
    # **view 用 Standard 不用 AgX**：AgX 把亮而饱和的橙压成近白。
    sc = setup((px, px), samples=(PREVIEW_SAMPLES if preview else SAMPLES),
               transparent=False, engine="CYCLES", exposure=0.0,
               view="Standard", look="None")
    sc.cycles.volume_bounces = 2
    sc.cycles.volume_step_rate = 0.5
    sc.cycles.volume_max_steps = 1024
    _ortho_cam(p["dom"])
    # **世界是全黑的**：这几张图是要贴到别的画面上的，任何环境光都会把烟染成
    # 那个环境的颜色。火自己发光，烟由那两盏灯照。
    # Blender 5 新建的 world 不一定自带 Background 节点，没有就自己接。
    w = bpy.data.worlds.new("fx_world")
    w.use_nodes = True
    nt = w.node_tree
    bg = nt.nodes.get("Background")
    if bg is None:
        bg = nt.nodes.new("ShaderNodeBackground")
        out = nt.nodes.get("World Output") or nt.nodes.new("ShaderNodeOutputWorld")
        nt.links.new(bg.outputs["Background"], out.inputs["Surface"])
    bg.inputs[0].default_value = (0, 0, 0, 1)
    bg.inputs[1].default_value = 0.0
    sc.world = w
    bpy.context.view_layer.update()
    n = FRAMES + (LOOP_XFADE if p["loop"] else 0)
    sub = name + ("_preview" if preview else "")
    os.makedirs(os.path.join(OUT, sub), exist_ok=True)
    passes = {"flame": ("f",), "boom": ("f", "a"), "smoke": ("a",)}[name]
    for i in range(n):
        f = p["warm"] + 1 + i
        sc.frame_set(f)
        for tag in passes:
            sc.render.film_transparent = tag == "a"
            sc.render.image_settings.color_mode = "RGBA" if tag == "a" else "RGB"
            render("fx/%s/%s%03d" % (sub, tag, i))
        if i % 16 == 0:
            print("[firefx] %s %d / %d" % (name, i, n))
    print("[firefx] %s -> %s（%d 帧）" % (name, os.path.join(OUT, sub), n))


def main(names=None, preview=False):
    names = names or list(SIMS)
    for nm in names:
        if nm not in SIMS:
            print("[firefx] 没有 %s 这个模拟，有：%s" % (nm, " ".join(SIMS)))
            continue
        print("[firefx] === %s（%s）===" % (nm, "预览" if preview else "正式"))
        dom, ds, p, total = _setup_sim(nm, preview)
        _bake(dom)
        _render_frames(nm, p, total, preview)


print("[build_fire_fx] 已载入。main(['flame']) / main()")
