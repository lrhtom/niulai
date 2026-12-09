"""
art/script/_kit.py —— 「夜里的新式大学」场景工具箱

基调见 memory/art-style-night-campus.md。这里提供两样东西：
  1. 材质：能直接吃 art/lib/texture/<id>/ 里下载的 PolyHaven PBR，
     库里没有的（拉丝铝、穿孔板、玻璃、灯罩）用程序化补
  2. 构件：房间外壳 / 落地玻璃 / 木饰面墙 / 线性灯 / 出口灯 / 裸露管线 /
     课桌排 / 阶梯座椅 / 软座 / 储物柜 / 货架 / 台面 / 白板 / 导视 / 垃圾桶 …

11 个监控房间全部由这些拼出来，改基调只要改这一个文件。
"""

import math
import os

import bpy

import _lib
from _lib import (Euler, Vector, area, box, cyl, cone, group, mat, plane,
                  point, sphere, spot, torus, _set, bsdf_of, node_of,
                  assign)

LIB_TEX = os.path.join(_lib.LIB, "texture")
LIB_MODEL = os.path.join(_lib.LIB, "model")
LIB_HDRI = os.path.join(_lib.LIB, "hdri")

# ---------------------------------------------------------------- 配色
PALETTE_UNI = {
    "concrete":  (0.235, 0.238, 0.245),   # 清水混凝土
    "concrete_l": (0.330, 0.332, 0.340),
    "screed":    (0.170, 0.176, 0.184),   # 自流平地坪
    "ply":       (0.400, 0.268, 0.130),   # 桦木胶合板
    "ply_edge":  (0.470, 0.330, 0.170),
    "white":     (0.620, 0.625, 0.632),   # 白色墙面/吸音板
    "felt":      (0.120, 0.150, 0.178),   # 深灰蓝吸音毡
    "alu":       (0.400, 0.412, 0.425),   # 阳极氧化铝
    "steel":     (0.330, 0.340, 0.350),
    "glass":     (0.022, 0.032, 0.038),
    "accent":    (0.020, 0.300, 0.335),   # 导视青蓝
    "accent2":   (0.700, 0.290, 0.110),   # 导视橙
    "rubber":    (0.055, 0.060, 0.062),
    # ---- 三种光，必须同时在场（本作辨识度的核心）
    "led":       (0.820, 0.885, 1.000),   # 4000K 冷白线性 LED
    "exit":      (0.300, 1.000, 0.500),   # 应急出口绿
    "street":    (1.000, 0.620, 0.280),   # 窗外路灯橙
}
P = PALETTE_UNI

# ---------------------------------------------------------------- 做旧强度
# mats_all() 里给大面积材质挂"用了十年"的噪声（见 grime()）。
# **默认 0 = 老行为**，因为 build_office / build_look_back / build_vent
# 也吃同一个 mats_all()，改成默认开会把那几张已经出片的图一起改掉。
# 需要的调用方自己开：build_cam.py 顶部有一行 `_kit.DIRTY = 1.0`。
DIRTY = 0.0


# ================================================================ PBR 材质
def _img(path, non_color=False):
    if not os.path.exists(path):
        return None
    im = bpy.data.images.load(path, check_existing=True)
    if non_color:
        try:
            im.colorspace_settings.name = "Non-Color"
        except Exception:
            pass
    return im


def _first(folder, stem):
    for ext in (".jpg", ".png"):
        p = os.path.join(folder, stem + ext)
        if os.path.exists(p):
            return p
    return None


def pbr(name, tex_id, scale=1.0, rough_mul=1.0, rough_add=0.0, tint=None,
        metal=0.0, fallback=(0.4, 0.4, 0.4), normal_strength=1.0,
        value=1.0):
    """从 art/lib/texture/<tex_id>/ 建一个 PBR 材质。
    库里没下到就退化成同色的程序化材质，保证脚本永远跑得通。"""
    if name in bpy.data.materials:
        return bpy.data.materials[name]

    folder = os.path.join(LIB_TEX, tex_id)
    diff = _first(folder, "diffuse")
    if diff is None:
        m = _lib.mat_noise(name, base=fallback, rough=min(1.0, 0.6 * rough_mul),
                           scale=12.0, contrast=0.18, metal=metal)
        print("[_kit] 没有 %s，退化成程序化材质" % tex_id)
        return m

    m = mat(name, base=fallback, rough=0.6, metal=metal)
    nt, bsdf = m.node_tree, bsdf_of(m)

    # 用 **Object 坐标 + BOX 三平面投影**，不用 UV。
    # box() 造出来的方块每个面的 UV 都是 0..1，直接贴 UV 会把整张图
    # 拉满每一面 —— 一块 0.3x2 米的木饰面板会变成一根巨型木纹柱子。
    # Object 坐标在 transform_apply 之后就是米，所以 scale 的含义是
    # **每米重复几次**，一面墙和一块小板会用同样的物理纹理密度。
    tc = nt.nodes.new("ShaderNodeTexCoord"); tc.location = (-1400, 0)
    mp = nt.nodes.new("ShaderNodeMapping"); mp.location = (-1200, 0)
    mp.inputs["Scale"].default_value = (scale, scale, scale)
    nt.links.new(tc.outputs["Object"], mp.inputs["Vector"])

    def tex(stem, non_color, y):
        p = _first(folder, stem)
        if not p:
            return None
        n = nt.nodes.new("ShaderNodeTexImage")
        n.image = _img(p, non_color)
        n.projection = "BOX"
        n.projection_blend = 0.30
        n.extension = "REPEAT"
        n.location = (-980, y)
        nt.links.new(mp.outputs["Vector"], n.inputs["Vector"])
        return n

    tdif = tex("diffuse", False, 320)
    trgh = tex("rough", True, 60)
    tnor = tex("normal", True, -200)
    tao = tex("ao", True, -460)

    col_out = tdif.outputs["Color"]
    if tao is not None:                       # AO 乘进底色，暗角更实
        mx = nt.nodes.new("ShaderNodeMix"); mx.data_type = "RGBA"
        mx.blend_type = "MULTIPLY"; mx.location = (-740, 320)
        mx.inputs["Factor"].default_value = 0.6
        nt.links.new(col_out, mx.inputs[6])
        nt.links.new(tao.outputs["Color"], mx.inputs[7])
        col_out = mx.outputs[2]
    if tint is not None:                      # 需要偏色时（比如把锈色格栅调成灰）
        tn = nt.nodes.new("ShaderNodeMix"); tn.data_type = "RGBA"
        tn.blend_type = "COLOR"; tn.location = (-560, 320)
        tn.inputs["Factor"].default_value = 0.85
        nt.links.new(col_out, tn.inputs[6])
        tn.inputs[7].default_value = (*tint, 1.0)
        col_out = tn.outputs[2]
    if value != 1.0:                          # 整体压暗/提亮
        vv = nt.nodes.new("ShaderNodeMix"); vv.data_type = "RGBA"
        vv.blend_type = "MULTIPLY"; vv.location = (-400, 320)
        vv.inputs["Factor"].default_value = 1.0
        nt.links.new(col_out, vv.inputs[6])
        vv.inputs[7].default_value = (value, value, value, 1.0)
        col_out = vv.outputs[2]
    nt.links.new(col_out, bsdf.inputs["Base Color"])

    if trgh is not None:
        rr = nt.nodes.new("ShaderNodeMapRange"); rr.location = (-740, 60)
        rr.inputs["To Min"].default_value = max(0.0, rough_add)
        rr.inputs["To Max"].default_value = min(1.0, rough_mul + rough_add)
        nt.links.new(trgh.outputs["Color"], rr.inputs["Value"])
        nt.links.new(rr.outputs["Result"], bsdf.inputs["Roughness"])
    if tnor is not None:
        nm = nt.nodes.new("ShaderNodeNormalMap"); nm.location = (-740, -200)
        nm.inputs["Strength"].default_value = normal_strength
        nt.links.new(tnor.outputs["Color"], nm.inputs["Color"])
        nt.links.new(nm.outputs["Normal"], bsdf.inputs["Normal"])
    return m


# ---------------------------------------------------------------- 程序化补充
def mat_brushed_alu(name="mat_alu", base=None, rough=0.28, scale=420.0):
    """拉丝阳极氧化铝 —— 竖挺、门框、踢脚。PolyHaven 没有干净的，程序化做。"""
    if name in bpy.data.materials:
        return bpy.data.materials[name]
    m = mat(name, base=base or P["alu"], rough=rough, metal=0.92)
    nt, bsdf = m.node_tree, bsdf_of(m)
    tc = nt.nodes.new("ShaderNodeTexCoord"); tc.location = (-1100, 0)
    mp = nt.nodes.new("ShaderNodeMapping"); mp.location = (-920, 0)
    mp.inputs["Scale"].default_value = (1.0, 260.0, 1.0)   # 单方向拉长 = 拉丝
    nt.links.new(tc.outputs["Object"], mp.inputs["Vector"])
    nz = nt.nodes.new("ShaderNodeTexNoise"); nz.location = (-740, 0)
    nz.inputs["Scale"].default_value = scale
    nz.inputs["Detail"].default_value = 2.0
    nt.links.new(mp.outputs["Vector"], nz.inputs["Vector"])
    rr = nt.nodes.new("ShaderNodeMapRange"); rr.location = (-520, 0)
    rr.inputs["To Min"].default_value = rough - 0.10
    rr.inputs["To Max"].default_value = rough + 0.12
    nt.links.new(nz.outputs["Fac"], rr.inputs["Value"])
    nt.links.new(rr.outputs["Result"], bsdf.inputs["Roughness"])
    bp = nt.nodes.new("ShaderNodeBump"); bp.location = (-520, -240)
    bp.inputs["Strength"].default_value = 0.05
    nt.links.new(nz.outputs["Fac"], bp.inputs["Height"])
    nt.links.new(bp.outputs["Normal"], bsdf.inputs["Normal"])
    return m


def mat_perforated(name="mat_perf", base=None, holes=110.0, bump=0.35):
    """穿孔金属吊顶。**不用 alpha 真打洞** —— EEVEE 里洞后面是空的，
    渲出来整片天花就是个黑洞。这个尺度下用规则凹凸完全够看。"""
    if name in bpy.data.materials:
        return bpy.data.materials[name]
    m = mat(name, base=base or (0.105, 0.110, 0.116), rough=0.62, metal=0.55)
    nt, bsdf = m.node_tree, bsdf_of(m)
    tc = nt.nodes.new("ShaderNodeTexCoord"); tc.location = (-1000, -200)
    vor = nt.nodes.new("ShaderNodeTexVoronoi"); vor.location = (-800, -200)
    vor.feature = "F1"
    vor.inputs["Scale"].default_value = holes
    vor.inputs["Randomness"].default_value = 0.0     # 规则网格
    nt.links.new(tc.outputs["Object"], vor.inputs["Vector"])
    bp = nt.nodes.new("ShaderNodeBump"); bp.location = (-580, -200)
    bp.inputs["Strength"].default_value = bump
    bp.invert = True
    nt.links.new(vor.outputs["Distance"], bp.inputs["Height"])
    nt.links.new(bp.outputs["Normal"], bsdf.inputs["Normal"])
    rr = nt.nodes.new("ShaderNodeMapRange"); rr.location = (-580, -440)
    rr.inputs["To Min"].default_value = 0.50
    rr.inputs["To Max"].default_value = 0.78
    nt.links.new(vor.outputs["Distance"], rr.inputs["Value"])
    nt.links.new(rr.outputs["Result"], bsdf.inputs["Roughness"])
    return m


def mat_glazing(name="mat_glass", tint=None, rough=0.03, alpha=0.14):
    """落地玻璃 —— 夜里主要是反射室内灯和窗外路灯。"""
    if name in bpy.data.materials:
        return bpy.data.materials[name]
    m = mat(name, base=tint or P["glass"], rough=rough, metal=0.0,
            spec=0.9, alpha=alpha, ior=1.52)
    _set(m, "blend_method", "BLEND")
    _set(m, "shadow_method", "NONE")
    _set(m, "use_backface_culling", False)
    return m


def mat_emit(name, color, strength=6.0, base=None):
    return mat(name, base=base or tuple(min(1.0, c * 0.9) for c in color),
               rough=0.4, emit=color, emit_str=strength)


def mat_screed(name="mat_screed", base=None, rough=0.22):
    """自流平/环氧地坪 —— 微反光，能照出灯带倒影，这点很重要。"""
    if name in bpy.data.materials:
        return bpy.data.materials[name]
    m = _lib.mat_noise(name, base=base or P["screed"], rough=rough,
                       scale=3.5, detail=6.0, contrast=0.10)
    nt, bsdf = m.node_tree, bsdf_of(m)
    for k in ("Specular IOR Level", "Specular"):
        if k in bsdf.inputs:
            bsdf.inputs[k].default_value = 0.62
            break
    return m


def mats_all():
    """一次性建好全部常用材质，房间脚本直接取。"""
    M = {}
    M["floor"] = mat_screed("mat_floor_screed")
    M["floor_tile"] = pbr("mat_floor_tile", "large_floor_tiles_02", scale=0.62,
                          rough_mul=0.55, fallback=(0.30, 0.30, 0.31),
                          value=0.55)
    M["floor_wood"] = pbr("mat_floor_wood", "laminate_floor_02", scale=0.50,
                          rough_mul=0.62, fallback=(0.28, 0.20, 0.12),
                          value=0.52)
    M["floor_rubber"] = pbr("mat_floor_rubber", "rubber_tiles", scale=0.85,
                            rough_mul=0.85, fallback=P["rubber"],
                            tint=(0.42, 0.44, 0.47), value=0.45)
    M["concrete"] = pbr("mat_concrete", "concrete_wall_004", scale=0.34,
                        rough_mul=0.85, fallback=P["concrete"],
                        tint=(0.46, 0.47, 0.50), value=0.60)
    M["concrete2"] = pbr("mat_concrete2", "concrete_panels", scale=0.30,
                         rough_mul=0.85, fallback=P["concrete_l"],
                         tint=(0.48, 0.49, 0.52), value=0.62)
    M["white"] = pbr("mat_wall_white", "white_plaster_02", scale=0.42,
                     rough_mul=0.9, fallback=P["white"], value=0.58)
    M["ply"] = pbr("mat_plywood", "plywood", scale=0.55, rough_mul=0.72,
                   fallback=P["ply"], value=0.42)
    M["oak"] = pbr("mat_oak", "white_oak_veneer", scale=0.75, rough_mul=0.62,
                   fallback=(0.44, 0.32, 0.18), value=0.50)
    M["felt"] = pbr("mat_felt", "poly_wool_herringbone", scale=1.8,
                    rough_mul=1.0, tint=P["felt"], fallback=P["felt"])
    M["fabric"] = pbr("mat_fabric", "cotton_jersey", scale=2.0, rough_mul=1.0,
                      fallback=(0.32, 0.30, 0.26))
    M["tile_wall"] = pbr("mat_tile_wall", "long_white_tiles", scale=1.1,
                         rough_mul=0.4, fallback=(0.55, 0.56, 0.56))
    M["alu"] = mat_brushed_alu("mat_alu")
    M["alu_dark"] = mat_brushed_alu("mat_alu_dark", base=(0.085, 0.090, 0.095),
                                    rough=0.42)
    M["steel"] = mat("mat_steel", P["steel"], rough=0.34, metal=0.9)
    M["perf"] = mat_perforated("mat_perf_ceiling")
    M["glass"] = mat_glazing("mat_glass")
    M["glass_dark"] = mat_glazing("mat_glass_dark", tint=(0.010, 0.014, 0.018),
                                  alpha=0.22)
    M["black"] = mat("mat_black", (0.020, 0.021, 0.023), rough=0.45)
    M["rubber"] = mat("mat_rubber", P["rubber"], rough=0.88)
    M["accent"] = mat("mat_accent", P["accent"], rough=0.42)
    M["accent2"] = mat("mat_accent2", P["accent2"], rough=0.42)
    M["led"] = mat_emit("mat_led", P["led"], 2.2)
    M["exit"] = mat_emit("mat_exit", P["exit"], 0.9)
    M["screen"] = mat_emit("mat_screen", (0.30, 0.52, 0.72), 1.4,
                           base=(0.02, 0.03, 0.04))
    M["whiteboard"] = mat("mat_whiteboard", (0.72, 0.725, 0.730), rough=0.12,
                          spec=0.8)
    M["paper"] = mat("mat_paper", (0.44, 0.44, 0.42), rough=0.92)
    # ---- 细节层要用的几种小材质（2026-08-29）
    M["plastic"] = mat("mat_plastic", (0.470, 0.475, 0.468), rough=0.44,
                       spec=0.42)
    M["plastic_d"] = mat("mat_plastic_d", (0.052, 0.055, 0.058), rough=0.52)
    M["red"] = mat("mat_red", (0.330, 0.028, 0.020), rough=0.38, spec=0.50)
    M["cork"] = mat("mat_cork", (0.215, 0.140, 0.078), rough=0.94)
    M["brass"] = mat("mat_brass", (0.400, 0.288, 0.125), rough=0.34, metal=0.85)
    # 待机指示灯。**很暗**（2.2/1.8）—— 这东西在画面里只该是一颗针尖大的点，
    # 亮一点就变成"屋里有盏红灯"，喧宾夺主。
    M["led_red"] = mat_emit("mat_led_red", (1.00, 0.09, 0.05), 2.2,
                            base=(0.09, 0.010, 0.008))
    M["led_grn"] = mat_emit("mat_led_grn", (0.18, 1.00, 0.34), 1.8,
                            base=(0.010, 0.070, 0.020))

    # ---- 做旧。DIRTY=0 时整段跳过，材质跟以前一模一样。
    # seed 写死不用 hash()：Python 的字符串 hash 每个进程都不同，
    # 拿它当种子会让同一份脚本每次渲出来的脏纹理都不一样。
    if DIRTY > 0:
        for k, amt, sc, sd in (("floor", 0.16, 0.90, 1), ("floor_tile", 0.15, 1.10, 2),
                               ("floor_wood", 0.12, 0.80, 3), ("floor_rubber", 0.17, 1.00, 4),
                               ("concrete", 0.15, 0.55, 5), ("concrete2", 0.15, 0.50, 6),
                               ("white", 0.13, 0.45, 7), ("ply", 0.10, 0.70, 8),
                               ("tile_wall", 0.14, 1.30, 9), ("oak", 0.10, 0.80, 10)):
            grime(M[k], amount=amt * DIRTY, scale=sc, seed=sd * 3.7)
    return M


# ================================================================ 构件
def room_shell(g, M, w, d, h, floor="floor", wall="concrete",
               ceil_perf=True, origin=(0, 0, 0), t=0.12,
               open_sides=()):
    """房间外壳。w=宽(X) d=深(Y) h=层高。open_sides 里的面不建墙。"""
    ox, oy, oz = origin
    hw, hd = w / 2.0, d / 2.0
    box("floor", (hw + t, hd + t, t / 2), loc=(ox, oy, oz - t / 2),
        material=M[floor], collection=g)
    box("ceiling", (hw + t, hd + t, t / 2), loc=(ox, oy, oz + h + t / 2),
        material=M["perf"] if ceil_perf else M["white"], collection=g)
    faces = {
        "back":  ((hw + t, t / 2, h / 2), (ox, oy + hd + t / 2, oz + h / 2)),
        "front": ((hw + t, t / 2, h / 2), (ox, oy - hd - t / 2, oz + h / 2)),
        "left":  ((t / 2, hd + t, h / 2), (ox - hw - t / 2, oy, oz + h / 2)),
        "right": ((t / 2, hd + t, h / 2), (ox + hw + t / 2, oy, oz + h / 2)),
    }
    for k, (sz, lo) in faces.items():
        if k in open_sides:
            continue
        box("wall_" + k, sz, loc=lo, material=M[wall], collection=g)
    return g


def ply_panels(g, M, x, y0, y1, z0, z1, axis="x", n=6, gap=0.012, t=0.022):
    """木饰面墙：一条条竖板，板缝露出来 —— 新式大学最好认的做法。"""
    span = y1 - y0
    wpan = (span - gap * (n - 1)) / n
    for i in range(n):
        a = y0 + i * (wpan + gap)
        c = a + wpan / 2
        if axis == "x":
            box("ply%d" % i, (t / 2, wpan / 2, (z1 - z0) / 2),
                loc=(x, c, (z0 + z1) / 2), material=M["ply"], collection=g)
        else:
            box("ply%d" % i, (wpan / 2, t / 2, (z1 - z0) / 2),
                loc=(c, x, (z0 + z1) / 2), material=M["ply"], collection=g)


def glazing(g, M, x, y0, y1, z0, z1, axis="x", mull=1.35, frame=0.045,
            dark=False):
    """落地玻璃 + 阳极氧化铝竖挺。窗外的路灯就是从这儿照进来的。"""
    key = "glass_dark" if dark else "glass"
    if axis == "x":
        box("glz", (0.008, (y1 - y0) / 2, (z1 - z0) / 2),
            loc=(x, (y0 + y1) / 2, (z0 + z1) / 2), material=M[key],
            collection=g)
    else:
        box("glz", ((y1 - y0) / 2, 0.008, (z1 - z0) / 2),
            loc=((y0 + y1) / 2, x, (z0 + z1) / 2), material=M[key],
            collection=g)
    n = max(1, int((y1 - y0) / mull))
    for i in range(n + 1):
        c = y0 + i * (y1 - y0) / n
        if axis == "x":
            box("mull%d" % i, (frame, frame, (z1 - z0) / 2),
                loc=(x, c, (z0 + z1) / 2), material=M["alu"], collection=g)
        else:
            box("mull%d" % i, (frame, frame, (z1 - z0) / 2),
                loc=(c, x, (z0 + z1) / 2), material=M["alu"], collection=g)
    for zz in (z0, z1):                     # 上下横挺
        if axis == "x":
            box("trans%d" % int(zz * 100), (frame, (y1 - y0) / 2, frame),
                loc=(x, (y0 + y1) / 2, zz), material=M["alu"], collection=g)
        else:
            box("trans%d" % int(zz * 100), ((y1 - y0) / 2, frame, frame),
                loc=((y0 + y1) / 2, x, zz), material=M["alu"], collection=g)


def led_linear(g, M, loc, length=2.4, axis="y", energy=90.0, on=True,
               lights_collection=None):
    """线性 LED 灯具。夜间模式下只亮一部分 —— on=False 就只有灯具没有光。"""
    lx, ly, lz = loc
    if axis == "y":
        box("ledbody", (0.055, length / 2, 0.030), loc=(lx, ly, lz),
            material=M["alu_dark"], collection=g)
        box("leddif", (0.040, length / 2 - 0.02, 0.010),
            loc=(lx, ly, lz - 0.028),
            material=M["led"] if on else M["white"], collection=g)
        size = (0.09, length)
    else:
        box("ledbody", (length / 2, 0.055, 0.030), loc=(lx, ly, lz),
            material=M["alu_dark"], collection=g)
        box("leddif", (length / 2 - 0.02, 0.040, 0.010),
            loc=(lx, ly, lz - 0.028),
            material=M["led"] if on else M["white"], collection=g)
        size = (length, 0.09)
    if on:
        area("ledlight", (lx, ly, lz - 0.05), size=size, energy=energy,
             color=P["led"], collection=lights_collection or g)


def exit_sign(g, M, loc, rot=(0, 0, 0), energy=14.0, lights_collection=None):
    """应急出口指示灯 —— 断电也亮，是画面里唯一的绿。"""
    x, y, z = loc
    box("exitbox", (0.19, 0.028, 0.085), loc=loc, rot=rot,
        material=M["alu_dark"], collection=g)
    box("exitface", (0.170, 0.006, 0.070), loc=(x, y - 0.032, z), rot=rot,
        material=M["exit"], collection=g)
    area("exitlight", (x, y - 0.10, z), rot=rot, size=(0.5, 0.4),
         energy=energy, color=P["exit"],
         collection=lights_collection or g)


def street_light(g, loc, energy=300.0, size=(3.0, 3.0), rot=(0, 0, 0),
                 collection=None):
    """窗外路灯 —— 斜着从落地玻璃打进来的暖橙。"""
    area("streetlight", loc, rot=rot, size=size, energy=energy,
         color=P["street"], collection=collection or g)


def ceiling_services(g, M, y0, y1, x=0.0, z=2.95, n_pipe=3, side=1):
    """裸露管线 + 桥架。side 决定管子往桥架的哪一侧排 ——
    走廊里要往墙那边排，不然会正好挡在监控镜头前面。"""
    box("tray", (0.16, (y1 - y0) / 2, 0.035), loc=(x, (y0 + y1) / 2, z),
        material=M["steel"], collection=g)
    for i in range(n_pipe):
        cyl("pipe%d" % i, r=0.045, h=(y1 - y0), rot=(90, 0, 0),
            loc=(x + side * (0.30 + i * 0.13), (y0 + y1) / 2, z - 0.06),
            material=M["steel"], collection=g, verts=12)
    for i in range(int((y1 - y0) / 1.8) + 1):
        yy = y0 + i * 1.8
        box("hanger%d" % i, (0.012, 0.012, 0.10), loc=(x, yy, z + 0.13),
            material=M["steel"], collection=g)


def desk_row(g, M, x0, y, n=4, pitch=0.72, top=0.74, chairs=True):
    """课桌排。"""
    for i in range(n):
        x = x0 + i * pitch
        box("dt%d" % i, (0.31, 0.24, 0.014), loc=(x, y, top),
            material=M["ply"], collection=g, bevel=0.006)
        for sx in (-1, 1):
            box("dl%d_%d" % (i, sx), (0.016, 0.016, top / 2),
                loc=(x + sx * 0.26, y, top / 2), material=M["steel"],
                collection=g)
        if chairs:
            box("cs%d" % i, (0.20, 0.19, 0.012), loc=(x, y - 0.52, 0.44),
                material=M["ply"], collection=g)
            box("cb%d" % i, (0.20, 0.012, 0.17), loc=(x, y - 0.68, 0.62),
                material=M["ply"], collection=g)
            for sx in (-1, 1):
                box("cl%d_%d" % (i, sx), (0.012, 0.012, 0.22),
                    loc=(x + sx * 0.16, y - 0.52, 0.22),
                    material=M["steel"], collection=g)


def tiered_seating(g, M, w, y0, rows=5, rise=0.28, depth=0.85, seats=8):
    """报告厅阶梯座椅。"""
    for r in range(rows):
        y = y0 + r * depth
        z = r * rise
        box("step%d" % r, (w / 2, depth / 2, (z + rise) / 2 + 0.01),
            loc=(0, y, (z + rise) / 2), material=M["concrete"], collection=g)
        for s in range(seats):
            x = -w / 2 + (s + 0.5) * (w / float(seats))
            box("seat%d_%d" % (r, s), (w / seats / 2 - 0.03, 0.20, 0.025),
                loc=(x, y - 0.10, z + rise + 0.44), material=M["felt"],
                collection=g)
            box("back%d_%d" % (r, s), (w / seats / 2 - 0.03, 0.025, 0.20),
                loc=(x, y + 0.14, z + rise + 0.62), material=M["felt"],
                collection=g)


## ## ⚠ 下面这几个家具**只会沿 X 长**（2026-09-07 记）
##
##     counter()  soft_seating()  shelving()  lockers(axis="x")  desk_row()
##
## 它们都没有 `rot` 参数，`w` 永远是 X 方向。**摆到东墙或西墙上就是
## 横穿墙壁伸到屋外** —— 而错误发生在墙外面，会被 `black_outside()` 的盒子
## 吃掉，全景渲染图上只看见"那面墙空着"，盯图是盯不出来的。
##
## 6F 第一版就是这么翻的车：3.2 m 的茶水吧台探出东墙 2.12 m，
## 那间屋等于没有吧台；CEO / 创始人的书柜探出 0.7 m；
## 档案室的货架横着摆、两头各插进墙里 0.30 m。
##
## 要沿任意墙摆，用 `f6_props.along(wall, a, o, build)`：
## 先在原点沿 X 建、再整体转到那面墙上。台面上的零碎用同一个
## `Wall.p(沿墙 a, 离墙 o)` 定位，转多少度它们都跟着走。
## 检查用 `f6_props.Site`（摆位台账）+ `art/script/qa_plan.py`（体检报告）。


def soft_seating(g, M, loc, w=1.6, d=0.78, h=0.40, back=True, mat_key="fabric"):
    """学生活动室的软座。"""
    x, y, z = loc
    box("ss_base", (w / 2, d / 2, h / 2), loc=(x, y, z + h / 2),
        material=M[mat_key], collection=g, bevel=0.03)
    if back:
        box("ss_back", (w / 2, 0.09, 0.24), loc=(x, y + d / 2 - 0.09,
                                                 z + h + 0.24),
            material=M[mat_key], collection=g, bevel=0.03)


def lockers(g, M, x, y0, y1, axis="x", h=1.85, cols=None, mat_key="accent"):
    """储物柜/更衣柜阵列。"""
    span = y1 - y0
    cols = cols or max(2, int(span / 0.32))
    wcol = span / cols
    for i in range(cols):
        c = y0 + (i + 0.5) * wcol
        for r in range(2):
            z = 0.06 + r * (h / 2)
            if axis == "x":
                box("lk%d_%d" % (i, r), (0.16, wcol / 2 - 0.006, h / 4 - 0.008),
                    loc=(x, c, z + h / 4), material=M[mat_key], collection=g)
                cyl("lkh%d_%d" % (i, r), r=0.012, h=0.10, rot=(0, 90, 0),
                    loc=(x - 0.17, c + wcol / 4, z + h / 4),
                    material=M["steel"], collection=g, verts=8)
            else:
                box("lk%d_%d" % (i, r), (wcol / 2 - 0.006, 0.16, h / 4 - 0.008),
                    loc=(c, x, z + h / 4), material=M[mat_key], collection=g)


def shelving(g, M, loc, w=1.8, d=0.45, h=2.0, tiers=5, filled=True,
             seed=None, vary=1.0):
    """储藏室钢架货架。

    ## 2026-08-29：箱子不再是一模一样的白方块

    原来每层固定摆 3 只**尺寸、材质、角度全相同**的 `paper` 方块。储藏室里
    6 组货架 x 4 层 x 3 只 = 72 只完全一致的白盒，渲出来是一面"白格子墙"：
    没有深度、没有节奏，一眼假。（子 agent 做 cam10 细节时只能从外面绕 ——
    抽箱、开盖、往上压零碎 —— 根子在这里。）

    现在每一格自己掷骰子：宽度 / 高度 / 深度、绕 Z 的小角度、横向偏移、
    材质（多数是纸箱，混一点胶合板 / 深塑料 / 毛毡），还有**约 12% 的空格**
    —— 空格比箱子更值钱，它让人看见后面那层，货架才有厚度。

    `seed=None` 时按 loc 算一个**整数**种子：同一间屋里每组货架各不相同，
    但同一份脚本每次跑出来一模一样（渲染必须可复现）。
    **不能用 hash(str)** —— Python 的字符串 hash 每个进程都不一样。

    vary=0 退回老行为（整齐的 3 只白盒），需要"新楼刚交付"的场合可以用。
    """
    import random
    x, y, z = loc
    if seed is None:
        seed = (int(round(x * 100)) * 73856093
                ^ int(round(y * 100)) * 19349663
                ^ int(round(w * 100)) * 83492791) & 0x7fffffff
    rng = random.Random(seed)

    for sx in (-1, 1):
        for sy in (-1, 1):
            box("shp%d%d" % (sx, sy), (0.022, 0.022, h / 2),
                loc=(x + sx * w / 2, y + sy * d / 2, z + h / 2),
                material=M["steel"], collection=g)

    # 纸箱为主，掺一点别的 —— 全是纸箱跟全是白盒只差一步
    KEYS = (["paper"] * 6) + ["ply", "plastic_d", "felt", "cork"]
    for t in range(tiers):
        zz = z + 0.12 + t * (h - 0.2) / (tiers - 1)
        box("sht%d" % t, (w / 2, d / 2, 0.012), loc=(x, y, zz),
            material=M["steel"], collection=g)
        if not (filled and t < tiers - 1):
            continue
        gap = (h - 0.2) / (tiers - 1)              # 这一格的净高
        for k in range(3):
            if vary and rng.random() < 0.12 * vary:
                continue                            # 空格
            cx = x - w / 2 + (k + 0.5) * (w / 3.0)
            bw = w / 7.5 * (1.0 + rng.uniform(-0.22, 0.10) * vary)
            bd = (d / 2 - 0.05) * (1.0 + rng.uniform(-0.28, 0.02) * vary)
            # 高度上限卡在层间净高，别让箱子把上一层顶穿
            bh = min(0.11 * (1.0 + rng.uniform(-0.35, 0.55) * vary),
                     gap / 2 - 0.03)
            box("shbox%d_%d" % (t, k),
                (bw, bd, bh),
                loc=(cx + rng.uniform(-0.05, 0.05) * vary * (w / 1.8),
                     y + rng.uniform(-0.04, 0.04) * vary,
                     zz + 0.012 + bh),
                rot=(0, 0, rng.uniform(-7.0, 7.0) * vary),
                material=M[KEYS[rng.randrange(len(KEYS))]], collection=g)


def counter(g, M, loc, w=2.4, d=0.7, h=0.92, steel_top=True):
    """后厨/前台的操作台。"""
    x, y, z = loc
    box("ct_body", (w / 2, d / 2, h / 2 - 0.02), loc=(x, y, z + h / 2 - 0.02),
        material=M["ply"], collection=g)
    box("ct_top", (w / 2 + 0.02, d / 2 + 0.02, 0.022), loc=(x, y, z + h),
        material=M["steel"] if steel_top else M["oak"], collection=g,
        bevel=0.008)
    box("ct_kick", (w / 2 - 0.05, d / 2 - 0.03, 0.05), loc=(x, y, z + 0.05),
        material=M["black"], collection=g)


def whiteboard(g, M, loc, w=2.4, h=1.2, rot=(0, 0, 0)):
    x, y, z = loc
    box("wb", (w / 2, 0.018, h / 2), loc=loc, rot=rot,
        material=M["whiteboard"], collection=g)
    box("wb_frame", (w / 2 + 0.02, 0.024, h / 2 + 0.02), loc=(x, y + 0.006, z),
        rot=rot, material=M["alu"], collection=g)
    box("wb_tray", (w / 2 - 0.1, 0.05, 0.018), loc=(x, y - 0.03, z - h / 2 - 0.04),
        rot=rot, material=M["alu"], collection=g)


def signage(g, M, loc, w=0.34, h=0.10, accent=True):
    """门牌 / 导视牌，本作的房号形如 B1.204。"""
    box("sign", (w / 2, 0.008, h / 2), loc=loc,
        material=M["accent"] if accent else M["white"], collection=g)


def bins(g, M, loc, n=3):
    """彩色分类垃圾桶 —— 大学楼里到处都是，也是少数几个有颜色的东西。"""
    x, y, z = loc
    keys = ["accent", "accent2", "white"]
    for i in range(n):
        cyl("bin%d" % i, r=0.155, h=0.72, loc=(x + i * 0.36, y, z + 0.36),
            material=M[keys[i % 3]], collection=g, verts=16)
        cyl("binlid%d" % i, r=0.165, h=0.04, loc=(x + i * 0.36, y, z + 0.74),
            material=M["black"], collection=g, verts=16)


def door_set(g, M, loc, w=0.95, h=2.10, glazed=True, rot=(0, 0, 0),
             reveal=0.09):
    """教室门：铝框 + 竖长玻璃观察窗 + 刷卡门禁 + 门号牌。
    整块玻璃的话渲出来就是一块灰板，所以做成实心门芯 + 窄观察窗，
    有边框和把手才看得出是门。"""
    x, y, z = loc
    # 门洞四周的门套（比门大一圈，形成阴影缝）
    box("dr_head", (w / 2 + reveal, 0.06, 0.05),
        loc=(x, y, z + h + 0.05), rot=rot, material=M["alu"], collection=g)
    for sx in (-1, 1):
        box("dr_jamb%d" % sx, (0.045, 0.06, h / 2 + 0.05),
            loc=(x + sx * (w / 2 + reveal - 0.045), y, z + h / 2),
            rot=rot, material=M["alu"], collection=g)
    # 门芯
    box("dr_leaf", (w / 2, 0.021, h / 2 - 0.01), loc=(x, y, z + h / 2),
        rot=rot, material=M["ply"] if not glazed else M["white"],
        collection=g)
    if glazed:
        box("dr_vision", (0.085, 0.026, 0.62), loc=(x + 0.16, y, z + 1.34),
            rot=rot, material=M["glass_dark"], collection=g)
        box("dr_vis_fr", (0.105, 0.023, 0.64), loc=(x + 0.16, y, z + 1.34),
            rot=rot, material=M["alu_dark"], collection=g)
    # 把手 + 门禁 + 门牌
    cyl("dr_handle", r=0.013, h=0.28, rot=(90, 0, 0),
        loc=(x - w / 2 + 0.11, y - 0.055, z + 1.05), material=M["steel"],
        collection=g, verts=10)
    box("dr_reader", (0.032, 0.013, 0.050),
        loc=(x + w / 2 + reveal + 0.10, y - 0.04, z + 1.15),
        material=M["accent"], collection=g)
    box("dr_kick", (w / 2 - 0.02, 0.024, 0.10), loc=(x, y - 0.004, z + 0.16),
        rot=rot, material=M["alu_dark"], collection=g)


def extinguisher(g, M, loc):
    x, y, z = loc
    cyl("ext", r=0.075, h=0.50, loc=(x, y, z + 0.25),
        material=M["accent2"], collection=g, verts=14)
    cyl("ext_neck", r=0.022, h=0.10, loc=(x, y, z + 0.55),
        material=M["black"], collection=g, verts=10)
    box("ext_sign", (0.075, 0.006, 0.10), loc=(x, y + 0.09, z + 1.05),
        material=M["accent2"], collection=g)


def column(g, M, loc, r=0.20, h=3.0, square=True):
    x, y, z = loc
    if square:
        box("col", (r, r, h / 2), loc=(x, y, z + h / 2),
            material=M["concrete"], collection=g)
    else:
        cyl("col", r=r, h=h, loc=(x, y, z + h / 2), material=M["concrete"],
            collection=g)


# ================================================================ 模型导入
def _world_bbox(objs):
    pts = []
    for o in objs:
        if o.type != "MESH":
            continue
        for c in o.bound_box:
            pts.append(o.matrix_world @ Vector(c))
    if not pts:
        return (0.0, 0.0, 0.0), 1.0
    xs = [p.x for p in pts]; ys = [p.y for p in pts]; zs = [p.z for p in pts]
    anchor = ((min(xs) + max(xs)) / 2, (min(ys) + max(ys)) / 2, min(zs))
    dim = max(max(xs) - min(xs), max(ys) - min(ys), max(zs) - min(zs))
    return anchor, dim


def import_model(model_id, loc=(0, 0, 0), rot=(0, 0, 0), scale=1.0,
                 collection=None, name=None, target_size=None, verbose=True,
                 file=None, drop=(), keep=()):
    """把 art/lib/model/<id>/ 的 gltf 导进来，**脚底中心落在 loc**。

    两个坑，都踩过：
    1) glTF 导入器给根物体加了 90° X 旋转做 Y-up→Z-up 转换。直接写
       root.rotation_euler 会把这个修正抹掉，模型躺倒乱转。
    2) 手动改子物体的 location 去对齐，在有旋转/缩放时是错的 ——
       之前一排货架被搞成 19 米高横在镜头前。
    正确做法：把 Empty **建在模型脚底中心那个世界坐标上**，
    用 matrix_parent_inverse 保住子物体的世界变换，然后只动 Empty。

    target_size 给定时按"最大边 = 这个米数"归一化，比手调 scale 靠谱得多。

    ## `keep` —— 模块化套件必须用它（2026-09-01）

    库里 `modular_*` 那几个（cables / pipes / airduct）**不是一件家具，是一排
    零件目录**：50 个小件并排铺开、横跨 2.35 米，外加一颗 2x2x2 米的参考 Cube。
    整包导进来再 `target_size=1.05` 归一化，等于把整张目录缩到一米 ——
    每个零件只剩四厘米，渲出来是地上撒了一把说不清是什么的小玩意儿。
    维修室就这么错了一次（f2_east.f2_fix，用户 2026-09-01 指出来的）。

    `keep=("cable_box_4way",)` 表示**只留名字以这些前缀开头的**，别的全扔。
    留一个之后 `target_size` 归一化的就是那一件的真实尺寸，不会再被目录的
    总跨度或那颗 Cube 带偏。

    `drop` 和 `keep` 可以一起用，先 drop 再 keep。
    """
    folder = os.path.join(LIB_MODEL, model_id)
    if not os.path.isdir(folder):
        print("[_kit] 模型 %s 没下到，跳过" % model_id)
        return None
    gltf = None
    if file:
        # niulai/ 那种一个目录里放好几个 glb 的，必须点名，否则按字母序会
        # 抓到 cow-mother 而不是 niulai
        gltf = os.path.join(folder, file)
        if not os.path.isfile(gltf):
            print("[_kit] %s/%s 不存在" % (model_id, file))
            return None
    else:
        for f in sorted(os.listdir(folder)):
            if f.lower().endswith((".gltf", ".glb")):
                gltf = os.path.join(folder, f)
                break
    if gltf is None:
        print("[_kit] %s 里没有 gltf/glb" % model_id)
        return None

    before = set(bpy.context.scene.objects)
    try:
        bpy.ops.import_scene.gltf(filepath=gltf)
    except Exception as e:
        print("[_kit] 导入 %s 失败: %s" % (model_id, e))
        return None
    new = [o for o in bpy.context.scene.objects if o not in before]
    # drop：导入文件里夹带的杂物，按名字前缀扔掉。
    # niulai 那个 glb 里除了牛本体还有一颗 2 米的"棱角球"，不扔的话
    # target_size 会拿它当最大边归一化 —— 渲出来就是一颗白球。
    if drop:
        # 先按名字挑出来、先把 new 过滤掉，**最后**才 remove ——
        # 反过来的话 new 里留着已删对象的引用，一碰就 StructRNA has been removed
        kill = [o.name for o in new if any(o.name.startswith(d) for d in drop)]
        new = [o for o in new if o.name not in kill]
        for n in kill:
            ob = bpy.data.objects.get(n)
            if ob:
                bpy.data.objects.remove(ob, do_unlink=True)
        if kill and verbose:
            print("[_kit] %s 丢掉夹带物: %s" % (model_id, kill))
    # keep：模块化套件里只留点名的那几件，别的全扔（理由见函数头）。
    # 删法跟 drop 一样：先过滤 new 再 remove，否则 new 里会留着已删对象的引用。
    if keep:
        kill = [o.name for o in new
                if not any(o.name.startswith(k) for k in keep)]
        new = [o for o in new if o.name not in kill]
        for n in kill:
            ob = bpy.data.objects.get(n)
            if ob:
                bpy.data.objects.remove(ob, do_unlink=True)
        if verbose:
            print("[_kit] %s 只留 %s，扔掉其余 %d 件"
                  % (model_id, "/".join(keep), len(kill)))
        if not new:
            print("[_kit] !! %s 里没有名字以 %s 开头的东西，整件跳过"
                  % (model_id, "/".join(keep)))
    if not new:
        return None
    bpy.context.view_layer.update()

    anchor, dim = _world_bbox(new)
    if target_size and dim > 1e-6:
        scale = scale * (target_size / dim)
    elif dim * scale > 4.0:
        # 没给 target_size 又超过 4 米 —— 库里好几个 PolyHaven 资产是按
        # 十几倍尺寸上传的（steel_frame_shelves_01 实测 21.41 米）。
        # 房间里最大的家具也就 3 米出头，超了基本可以断定是这个坑。
        print("[_kit] !! %s 进场尺寸 %.2f 米，没给 target_size —— "
              "很可能是资产本身比例不对，去 art/render/_lib/_dims.json 查原始尺寸"
              % (model_id, dim * scale))

    holder = bpy.data.objects.new(name or (model_id + "_root"), None)
    holder.empty_display_size = 0.15
    bpy.context.scene.collection.objects.link(holder)
    holder.location = anchor                    # 先落在模型脚底中心
    bpy.context.view_layer.update()

    inv = holder.matrix_world.inverted()
    for o in new:
        if o.parent is None:
            o.parent = holder
            o.matrix_parent_inverse = inv       # 保住世界变换，不碰自身 transform

    holder.location = loc
    holder.rotation_euler = Euler([math.radians(a) for a in rot], "XYZ")
    holder.scale = (scale, scale, scale)
    bpy.context.view_layer.update()

    if collection:
        for o in new + [holder]:
            for c in list(o.users_collection):
                c.objects.unlink(o)
            collection.objects.link(o)
        bpy.context.view_layer.update()

    if verbose:
        _, dim2 = _world_bbox(new)
        print("[_kit] %-28s 原始 %.2fm -> scale %.3f -> 现在 %.2fm"
              % (model_id, dim, scale, dim2))
    return holder


def world_hdri(hdri_id="modern_evening_street", strength=0.35, rotation=0.0):
    """用夜景 HDRI 当环境 —— 窗外该有城市和路灯，不该是纯黑。"""
    path = os.path.join(LIB_HDRI, hdri_id + ".hdr")
    w = bpy.data.worlds.get("UniNight") or bpy.data.worlds.new("UniNight")
    w.use_nodes = True
    nt = w.node_tree
    bg = node_of(nt, "ShaderNodeBackground")
    if not os.path.exists(path):
        print("[_kit] HDRI %s 没下到，退化成纯色环境" % hdri_id)
        bg.inputs[0].default_value = (0.012, 0.016, 0.024, 1.0)
        bg.inputs[1].default_value = strength
    else:
        env = nt.nodes.new("ShaderNodeTexEnvironment")
        env.image = bpy.data.images.load(path, check_existing=True)
        env.location = (-420, 0)
        mp = nt.nodes.new("ShaderNodeMapping"); mp.location = (-620, 0)
        mp.inputs["Rotation"].default_value = (0, 0, math.radians(rotation))
        tc = nt.nodes.new("ShaderNodeTexCoord"); tc.location = (-820, 0)
        nt.links.new(tc.outputs["Generated"], mp.inputs["Vector"])
        nt.links.new(mp.outputs["Vector"], env.inputs["Vector"])
        nt.links.new(env.outputs["Color"], bg.inputs[0])
        bg.inputs[1].default_value = strength
    bpy.context.scene.world = w
    return w


# ================================================================ 细节层构件
#
# 2026-08-29 用户令：「给 11 个监控房间加细节 / 纹理优化，**但不要改变大致
# 布局**」。这一整段就是那条线的下半截 ——
#   布局（房间尺寸、相机、角色槽位、灯带节奏）留在 build_cam.py；
#   细节（插座、告示板、烟感、洒水喷头、踢脚线…）用这里的构件、在
#   art/script/detail_*.py 里往房间上贴。
#
# 判断一个构件该不该进这里：把它全删掉，房间的**构图**应该几乎不变，
# 只是显得干净、空、假。
#
# 所有构件共同的硬约束：**不许插进角色站的地方**。
# 角色站哪见 build_cam.ROOMS[name]()["slots3d"]；查工具见 _slotguard.py。
#
# 朝向约定跟 whiteboard()/signage() 一致：默认作者视角是「贴在 +Y 那面墙上、
# 面朝 -Y」，rot=(0,0,rz) 绕 Z 转到别的墙。壁挂件的局部坐标是
# (u 沿墙, v 竖直)，_wall() 负责换算到世界坐标。

def _sockset(node, key, val):
    """给节点插槽写默认值，插槽名各版本有出入，取不到就跳过。"""
    if key in node.inputs:
        node.inputs[key].default_value = val


def _rot2(u, v, deg):
    """把局部 (u, v) 按 Z 轴转 deg 度。"""
    a = math.radians(deg)
    return (u * math.cos(a) - v * math.sin(a),
            u * math.sin(a) + v * math.cos(a))


def _wall(loc, rot, u, out=0.0, v=0.0):
    """壁挂件的局部 -> 世界。u 沿墙、v 竖直、out 是「往屋里凸出多少」。"""
    rz = rot[2] if len(rot) > 2 else 0.0
    dx, dy = _rot2(u, -out, rz)
    return (loc[0] + dx, loc[1] + dy, loc[2] + v)


def _aim(p0, p1):
    """把 cyl 的 +Z 轴指向 p0->p1，返回度数 euler 和长度。"""
    d = Vector((p1[0] - p0[0], p1[1] - p0[1], p1[2] - p0[2]))
    L = d.length
    if L < 1e-6:
        return (0.0, 0.0, 0.0), 0.0
    e = d.to_track_quat("Z", "Y").to_euler()
    return tuple(math.degrees(a) for a in e), L


# ---------------------------------------------------------------- 建筑收口
def skirting(g, M, p0, p1, h=0.09, t=0.014, mat_key="alu_dark", name="skirt"):
    """踢脚线。墙和地之间那条线是「这是个真房间」最便宜的信号 ——
    没有它，墙就像直接从地里长出来的。p0/p1 取墙脚线的两个端点 (x, y)。"""
    x0, y0 = p0[0], p0[1]
    x1, y1 = p1[0], p1[1]
    dx, dy = x1 - x0, y1 - y0
    L = math.hypot(dx, dy)
    if L < 1e-4:
        return None
    return box(name, (L / 2, t, h / 2),
               loc=((x0 + x1) / 2, (y0 + y1) / 2, h / 2),
               rot=(0, 0, math.degrees(math.atan2(dy, dx))),
               material=M[mat_key], collection=g)


# ---------------------------------------------------------------- 墙上的电气
def socket_plate(g, M, loc, rot=(0, 0, 0), kind="power", name=None):
    """墙面板：power=双孔插座 / data=网口 / switch=灯开关。
    一面三米高的白墙上有没有这几个四厘米的小方块，观感差得很远。"""
    name = name or ("sock_" + kind)
    w = 0.043 if kind != "switch" else 0.041
    box(name, (w, 0.006, w), loc=loc, rot=rot, material=M["plastic"],
        collection=g, bevel=0.004)
    if kind == "power":
        for du in (-0.019, 0.019):
            box(name + "_h", (0.012, 0.004, 0.014),
                loc=_wall(loc, rot, du, out=0.008), rot=rot,
                material=M["plastic_d"], collection=g)
    elif kind == "data":
        box(name + "_j", (0.011, 0.004, 0.013),
            loc=_wall(loc, rot, 0.0, out=0.008), rot=rot,
            material=M["plastic_d"], collection=g)
    else:                                     # switch：一个凸起的翘板
        box(name + "_r", (0.017, 0.005, 0.022),
            loc=_wall(loc, rot, 0.0, out=0.007, v=0.004), rot=rot,
            material=M["plastic"], collection=g, bevel=0.003)


def fire_alarm(g, M, loc, rot=(0, 0, 0), name="fa"):
    """手动火警报警器：红盒 + 白色击碎片 + 上面一颗待机灯。"""
    box(name, (0.048, 0.014, 0.048), loc=loc, rot=rot, material=M["red"],
        collection=g, bevel=0.004)
    box(name + "_g", (0.030, 0.006, 0.030), loc=_wall(loc, rot, 0, out=0.017),
        rot=rot, material=M["plastic"], collection=g)
    box(name + "_led", (0.004, 0.004, 0.003),
        loc=_wall(loc, rot, 0.030, out=0.016, v=0.036), rot=rot,
        material=M["led_red"], collection=g)


def sanitiser(g, M, loc, rot=(0, 0, 0), name="san"):
    """壁挂免洗洗手液。疫情之后每层楼都有，是「当代校园」很强的一个符号。"""
    box(name, (0.048, 0.038, 0.115), loc=loc, rot=rot, material=M["plastic"],
        collection=g, bevel=0.008)
    box(name + "_win", (0.026, 0.006, 0.075),
        loc=_wall(loc, rot, 0, out=0.040), rot=rot, material=M["glass_dark"],
        collection=g)
    box(name + "_lv", (0.032, 0.028, 0.010),
        loc=_wall(loc, rot, 0, out=0.028, v=-0.128), rot=rot,
        material=M["plastic_d"], collection=g)


def wall_clock(g, M, loc, rot=(0, 0, 0), r=0.15, name="clock"):
    """挂钟。指针固定在 3 点差一点 —— 监控图里能看出「时间停住了」。"""
    cyl(name, r=r, h=0.035, loc=loc, rot=(90 + rot[0], rot[1], rot[2]),
        material=M["plastic"], collection=g, verts=24)
    cyl(name + "_f", r=r * 0.86, h=0.008,
        loc=_wall(loc, rot, 0, out=0.020), rot=(90 + rot[0], rot[1], rot[2]),
        material=M["white"], collection=g, verts=24)
    box(name + "_min", (0.007, 0.003, r * 0.30),
        loc=_wall(loc, rot, 0.0, out=0.026, v=r * 0.28), rot=rot,
        material=M["plastic_d"], collection=g)
    box(name + "_hr", (r * 0.21, 0.003, 0.008),
        loc=_wall(loc, rot, r * 0.20, out=0.026, v=-0.030), rot=rot,
        material=M["plastic_d"], collection=g)


def emergency_light(g, M, loc, rot=(0, 0, 0), name="emlt"):
    """双头应急照明（白盒子 + 两个可调灯头）。**不发光** ——
    真发光就抢了出口绿的戏，这里只要它在墙上占个位置。"""
    box(name, (0.11, 0.045, 0.055), loc=loc, rot=rot, material=M["plastic"],
        collection=g, bevel=0.008)
    for du in (-0.055, 0.055):
        cyl(name + "_h%d" % int(du * 1000), r=0.026, h=0.045,
            loc=_wall(loc, rot, du, out=0.058), rot=(90, 0, rot[2]),
            material=M["plastic"], collection=g, verts=14)
    box(name + "_led", (0.004, 0.004, 0.003),
        loc=_wall(loc, rot, 0.088, out=0.040), rot=rot,
        material=M["led_grn"], collection=g)


# ---------------------------------------------------------------- 天花板
def smoke_detector(g, M, loc, name="smoke"):
    """吸顶烟感：白圆盘 + 一颗红色待机灯。loc 给天花板面的高度。
    夜里天花板是一整片黑，几颗红针尖是这批图最有性价比的恐怖细节。"""
    x, y, z = loc
    cyl(name, r=0.062, h=0.026, loc=(x, y, z - 0.013), material=M["plastic"],
        collection=g, verts=20)
    cyl(name + "_b", r=0.044, h=0.018, loc=(x, y, z - 0.034),
        material=M["plastic"], collection=g, verts=20)
    # LED **按目标分辨率定尺寸，不按实物**。真的待机灯是 3 毫米；
    # 1 厘米的方块在 8 米外、17mm 镜头、1280 宽的画幅上是 0.93 像素 ——
    # 抗锯齿一平均就什么都不剩（做 cam01 报告厅时实测：整层天花一颗红点没有）。
    # 2.4 厘米折算约 2.3 像素，刚好读得出"黑天花板上几颗红针尖"。
    box(name + "_led", (0.012, 0.012, 0.006), loc=(x + 0.030, y, z - 0.044),
        material=M["led_red"], collection=g)


def sprinkler(g, M, loc, name="sprk", drop=0.09):
    """下垂式洒水喷头：铜接头 + 溅水盘 + 玻璃泡。"""
    x, y, z = loc
    cyl(name + "_n", r=0.011, h=drop, loc=(x, y, z - drop / 2),
        material=M["brass"], collection=g, verts=10)
    cyl(name + "_d", r=0.026, h=0.004, loc=(x, y, z - drop - 0.002),
        material=M["brass"], collection=g, verts=12)
    cyl(name + "_b", r=0.004, h=0.026, loc=(x, y, z - drop + 0.012),
        material=M["red"], collection=g, verts=8)


def ac_diffuser(g, M, loc, size=(0.30, 0.30), name="diff", blades=4):
    """方形送风口。这批图最「假」的地方之一就是天花板大片空白。"""
    x, y, z = loc
    w, d = size
    box(name, (w / 2, d / 2, 0.016), loc=(x, y, z - 0.016),
        material=M["alu"], collection=g)
    box(name + "_p", (w / 2 - 0.028, d / 2 - 0.028, 0.020),
        loc=(x, y, z - 0.044), material=M["plastic_d"], collection=g)
    for i in range(blades):
        f = (i + 0.5) / blades
        box("%s_bl%d" % (name, i), (w / 2 - 0.030, 0.006, 0.016),
            loc=(x, y - d / 2 + 0.030 + f * (d - 0.060), z - 0.038),
            rot=(28, 0, 0), material=M["alu"], collection=g)


def ceiling_speaker(g, M, loc, name="spk"):
    """吸顶广播喇叭。"""
    x, y, z = loc
    cyl(name, r=0.075, h=0.020, loc=(x, y, z - 0.010), material=M["white"],
        collection=g, verts=20)
    cyl(name + "_c", r=0.055, h=0.010, loc=(x, y, z - 0.024),
        material=M["perf"], collection=g, verts=20)


def dome_cam(g, M, loc, name="dome"):
    """吸顶半球监控。这是个监控游戏 —— 屋里看得见摄像头本身才对味，
    而且它天然解释了「玩家现在正在从哪看」。"""
    x, y, z = loc
    cyl(name + "_b", r=0.075, h=0.026, loc=(x, y, z - 0.013),
        material=M["white"], collection=g, verts=20)
    sphere(name, r=0.070, loc=(x, y, z - 0.026), scale=(1, 1, 0.62),
           material=M["glass_dark"], collection=g, segments=20, rings=10)
    box(name + "_led", (0.004, 0.004, 0.003), loc=(x + 0.070, y, z - 0.020),
        material=M["led_red"], collection=g)


def cable_drop(g, M, loc, h=0.40, n=2, name="cdrop", spread=0.03):
    """天花板垂下来的线。**只挂在桥架/管线旁边**，别吊在画面正中 ——
    悬空的细线在 1280x720 上会被抗锯齿糊成一条脏痕。"""
    x, y, z = loc
    for i in range(n):
        du = (i - (n - 1) / 2.0) * spread
        rot, L = _aim((x + du, y, z), (x + du * 2.4, y + spread, z - h))
        cyl("%s%d" % (name, i), r=0.005, h=L,
            loc=(x + du * 1.7, y + spread / 2, z - h / 2), rot=rot,
            material=M["plastic_d"], collection=g, verts=8)


# ---------------------------------------------------------------- 墙上的人味
def notice_board(g, M, loc, w=1.20, h=0.90, rot=(0, 0, 0), n=7, seed=3,
                 name="board", key="felt"):
    """毛毡告示板 + 一堆钉歪的 A5。走廊和门厅最典型的「有人来过」。"""
    import random
    rng = random.Random(seed)
    box(name, (w / 2, 0.016, h / 2), loc=loc, rot=rot, material=M[key],
        collection=g)
    box(name + "_fr", (w / 2 + 0.018, 0.020, h / 2 + 0.018),
        loc=_wall(loc, rot, 0, out=-0.004), rot=rot, material=M["alu"],
        collection=g)
    keys = ["paper", "paper", "paper", "white", "accent", "accent2"]
    for i in range(n):
        pw, ph = 0.105, 0.148
        u = rng.uniform(-w / 2 + pw + 0.02, w / 2 - pw - 0.02)
        v = rng.uniform(-h / 2 + ph + 0.02, h / 2 - ph - 0.02)
        tilt = rng.uniform(-6.0, 6.0)
        box("%s_p%d" % (name, i), (pw, 0.002, ph),
            loc=_wall(loc, rot, u, out=0.019, v=v),
            rot=(rot[0], tilt, rot[2]),
            material=M[keys[rng.randrange(len(keys))]], collection=g)


def poster(g, M, loc, w=0.42, h=0.59, rot=(0, 0, 0), key="paper", tilt=0.0,
           name="poster"):
    """贴墙海报（默认 A2）。给个 accent 色的就是社团招新。"""
    box(name, (w / 2, 0.002, h / 2), loc=loc, rot=(rot[0], tilt, rot[2]),
        material=M[key], collection=g)


def wall_vent(g, M, loc, rot=(0, 0, 0), w=0.40, h=0.24, louvres=5,
              name="wvent"):
    """墙上的回风格栅 —— 顺带跟 cam12..15 那几段风管在设定上接上。"""
    box(name, (w / 2, 0.014, h / 2), loc=loc, rot=rot, material=M["plastic_d"],
        collection=g)
    box(name + "_fr", (w / 2 + 0.014, 0.010, h / 2 + 0.014),
        loc=_wall(loc, rot, 0, out=0.006), rot=rot, material=M["alu"],
        collection=g)
    for i in range(louvres):
        v = -h / 2 + (i + 0.5) * (h / louvres)
        box("%s_l%d" % (name, i), (w / 2 - 0.016, 0.010, h / louvres * 0.30),
            loc=_wall(loc, rot, 0, out=0.014, v=v),
            rot=(rot[0] + 32, rot[1], rot[2]), material=M["alu"],
            collection=g)


def radiator(g, M, loc, w=1.0, h=0.52, rot=(0, 0, 0), fins=None, name="rad"):
    """柱式暖气片。靠墙的低处从此不再是一堵空墙，而且它会挡出一道横影。"""
    fins = fins or max(6, int(w / 0.08))
    box(name + "_bk", (w / 2, 0.035, h / 2), loc=loc, rot=rot,
        material=M["white"], collection=g)
    for i in range(fins):
        u = -w / 2 + (i + 0.5) * (w / fins)
        box("%s_f%d" % (name, i), (w / fins * 0.34, 0.028, h / 2 - 0.02),
            loc=_wall(loc, rot, u, out=0.048), rot=rot, material=M["white"],
            collection=g, bevel=0.006)
    cyl(name + "_v", r=0.012, h=0.10,
        loc=_wall(loc, rot, w / 2 + 0.03, out=0.02, v=-h / 2 - 0.05),
        material=M["brass"], collection=g, verts=8)


# ---------------------------------------------------------------- 地面 / 杂物
def floor_tape(g, M, p0, p1, w=0.05, key="accent2", name="tape"):
    """地面警示胶带 / 分区线。储藏室、后台这种作业区必备。"""
    x0, y0 = p0[0], p0[1]
    x1, y1 = p1[0], p1[1]
    dx, dy = x1 - x0, y1 - y0
    L = math.hypot(dx, dy)
    if L < 1e-4:
        return
    box(name, (L / 2, w / 2, 0.0015),
        loc=((x0 + x1) / 2, (y0 + y1) / 2, 0.0025),
        rot=(0, 0, math.degrees(math.atan2(dy, dx))), material=M[key],
        collection=g)


def paper_scatter(g, M, center, n=4, r=0.7, seed=5, name="litter"):
    """地上散落的纸。**贴着地** —— 抬高一点点就会在 CCTV 图上变成飘着的白片。"""
    import random
    rng = random.Random(seed)
    for i in range(n):
        a = rng.uniform(0, 6.283)
        d = r * math.sqrt(rng.random())
        box("%s%d" % (name, i), (0.105, 0.148, 0.0008),
            loc=(center[0] + math.cos(a) * d, center[1] + math.sin(a) * d,
                 0.0018 + i * 0.0006),
            rot=(0, 0, rng.uniform(0, 180)), material=M["paper"],
            collection=g)


def chair_stack(g, M, loc, n=5, rot=(0, 0, 0), name="cstack", key="plastic"):
    """叠起来的塑料椅 —— 报告厅、活动室的角落。"""
    x, y, z = loc
    for i in range(n):
        zz = z + 0.44 + i * 0.075
        cx, cy = x + i * 0.012, y + i * 0.006
        box("%s_s%d" % (name, i), (0.215, 0.215, 0.014), loc=(cx, cy, zz),
            rot=rot, material=M[key], collection=g, bevel=0.008)
        box("%s_b%d" % (name, i), (0.205, 0.016, 0.190),
            loc=_wall((cx, cy, zz + 0.18), rot, 0.0, out=-0.20),
            rot=(rot[0] - 8, rot[1], rot[2]), material=M[key], collection=g,
            bevel=0.008)
    for du, dv in ((-0.18, -0.18), (0.18, -0.18), (-0.18, 0.18), (0.18, 0.18)):
        cyl("%s_l%d%d" % (name, int(du * 100), int(dv * 100)), r=0.011, h=0.44,
            loc=(x + du, y + dv, z + 0.22), material=M["steel"], collection=g,
            verts=8)


def mop_set(g, M, loc, rot=(0, 0, 0), name="mop"):
    """拖把桶 + 靠墙的拖把杆。夜班清洁工刚走 —— 这条叙事只要两个物件。"""
    x, y, z = loc
    box(name + "_bkt", (0.19, 0.14, 0.16), loc=(x, y, z + 0.16), rot=rot,
        material=M["accent"], collection=g, bevel=0.02)
    box(name + "_wr", (0.13, 0.11, 0.09), loc=(x, y, z + 0.36), rot=rot,
        material=M["plastic_d"], collection=g, bevel=0.015)
    for i, du in enumerate((-0.16, 0.16)):
        cyl("%s_w%d" % (name, i), r=0.030, h=0.024,
            loc=(x + du, y, z + 0.030), rot=(90, 0, rot[2]),
            material=M["plastic_d"], collection=g, verts=10)
    rot_h, L = _aim((x + 0.10, y + 0.02, z), (x - 0.02, y - 0.16, z + 1.28))
    cyl(name + "_h", r=0.016, h=L, loc=(x + 0.04, y - 0.07, z + 0.64),
        rot=rot_h, material=M["alu"], collection=g, verts=10)
    cyl(name + "_hd", r=0.055, h=0.16, loc=(x + 0.095, y + 0.005, z + 0.08),
        rot=rot_h, material=M["felt"], collection=g, verts=10)


def wall_pipe(g, M, p0, p1, r=0.022, mat_key="steel", clips=3, name="wpipe"):
    """明装管线（消防立管 / 给水）。p0/p1 是 3D 端点。"""
    rot, L = _aim(p0, p1)
    if L < 1e-4:
        return
    mid = tuple((p0[i] + p1[i]) / 2.0 for i in range(3))
    cyl(name, r=r, h=L, loc=mid, rot=rot, material=M[mat_key], collection=g,
        verts=12)
    for i in range(clips):
        f = (i + 0.5) / clips
        p = tuple(p0[j] + (p1[j] - p0[j]) * f for j in range(3))
        cyl("%s_c%d" % (name, i), r=r * 1.5, h=0.022, loc=p, rot=rot,
            material=M["alu"], collection=g, verts=12)


# ---------------------------------------------------------------- 材质做旧
def grime(m, amount=0.16, scale=0.8, rough_break=0.12, seed=0.0):
    """给已经建好的材质加一层「用了十年」。

    做两件事：
      1) 一张**大尺度**噪声乘进底色（脏、水渍、褪色不匀）
      2) 同一张噪声正负抖动粗糙度（有的地方被摸亮了，有的地方发涩）

    大尺度是关键。跟贴图本身同频的噪声只会让画面糊；
    要的是「这面墙左半边比右半边脏」这种米级的不匀。

    ## 坑：找上游节点不能用 `is`
    bpy 的 Python 包装对象每次访问现造，`link.to_node is bsdf` 永远匹配不上
    （build_char.char_look / build_look_back_char.darken 都栽过）。
    这里一律从**插槽自己的 links** 取。
    """
    b = bsdf_of(m)
    if b is None or not m.use_nodes:
        return m
    nt = m.node_tree

    tc = nt.nodes.new("ShaderNodeTexCoord")
    tc.location = (-1900, -820)
    mp = nt.nodes.new("ShaderNodeMapping")
    mp.location = (-1700, -820)
    mp.inputs["Scale"].default_value = (scale, scale, scale)
    mp.inputs["Location"].default_value = (seed, seed * 1.7, seed * 2.3)
    nt.links.new(tc.outputs["Object"], mp.inputs["Vector"])

    nz = nt.nodes.new("ShaderNodeTexNoise")
    nz.location = (-1500, -820)
    _sockset(nz, "Detail", 5.0)
    _sockset(nz, "Roughness", 0.62)
    nt.links.new(mp.outputs["Vector"], nz.inputs["Vector"])

    rg = nt.nodes.new("ShaderNodeMapRange")
    rg.location = (-1300, -700)
    rg.inputs["From Min"].default_value = 0.32
    rg.inputs["From Max"].default_value = 0.72
    # **正负都要有，不能只往暗里压**。第一版写的是 [1-amount, 1.0]，
    # 等于把每一面墙都乘了个小于 1 的数，走廊整体暗了 20.6%（实测）——
    # 那不是"做旧"，那是"把灯关小"。做旧要的是不匀：有的地方脏了发暗，
    # 有的地方被手摸/被拖把蹭得反而发亮，均值保持在 1 附近。
    rg.inputs["To Min"].default_value = max(0.0, 1.0 - amount)
    rg.inputs["To Max"].default_value = 1.0 + amount * 0.85
    rg.clamp = True
    nt.links.new(nz.outputs["Fac"], rg.inputs["Value"])

    bc = b.inputs["Base Color"]
    mx = nt.nodes.new("ShaderNodeMix")
    mx.data_type = "RGBA"
    mx.blend_type = "MULTIPLY"
    mx.location = (-1100, -620)
    mx.inputs["Factor"].default_value = 1.0
    if bc.is_linked:
        nt.links.new(bc.links[0].from_socket, mx.inputs[6])
    else:
        c = bc.default_value
        mx.inputs[6].default_value = (c[0], c[1], c[2], 1.0)
    nt.links.new(rg.outputs["Result"], mx.inputs[7])
    nt.links.new(mx.outputs[2], bc)

    if rough_break > 0 and "Roughness" in b.inputs:
        rr = b.inputs["Roughness"]
        rb = nt.nodes.new("ShaderNodeMapRange")
        rb.location = (-1300, -960)
        rb.inputs["From Min"].default_value = 0.32
        rb.inputs["From Max"].default_value = 0.72
        rb.inputs["To Min"].default_value = -rough_break
        rb.inputs["To Max"].default_value = rough_break
        rb.clamp = True
        nt.links.new(nz.outputs["Fac"], rb.inputs["Value"])
        ad = nt.nodes.new("ShaderNodeMath")
        ad.operation = "ADD"
        ad.use_clamp = True
        ad.location = (-1100, -960)
        if rr.is_linked:
            nt.links.new(rr.links[0].from_socket, ad.inputs[0])
        else:
            ad.inputs[0].default_value = rr.default_value
        nt.links.new(rb.outputs["Result"], ad.inputs[1])
        nt.links.new(ad.outputs["Value"], rr)
    return m
