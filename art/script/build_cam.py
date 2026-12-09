"""
build_cam.py —— 11 个监控房间  texture/cam/camNN_*.png (1280x720)

基调：memory/art-style-night-campus.md「夜里的新式大学」。
房间 id 和文件名沿用原有的（cam01_stage 等，GDScript 里写死了），
但内容按大学重新诠释：

    cam01_stage       报告厅讲台      Lecture Theatre      B1.101
    cam02_dining      食堂            Refectory            B1.120
    cam03_party       学生活动室      Common Room          B1.140
    cam04_backstage   后台/器材间     AV Store             B1.105
    cam05_kitchen     后厨            Kitchen              B1.126
    cam06_west_hall   西走廊          West Corridor
    cam07_west_corner 西楼梯厅        West Stair Lobby
    cam08_east_hall   东走廊          East Corridor
    cam09_east_corner 东楼梯厅        East Stair Lobby
    cam10_storage     储藏室          Store                B1.150
    cam11_arcade      电竞/休闲房     Games Room           B1.145

**每个房间必须同时有三种光**（这是本作辨识度的核心）：
    冷白 LED 灯带（夜间只亮一部分）/ 应急出口绿 / 窗外路灯橙

跑：
    exec(open(r"D:/godot/project/exp/art/script/build_cam.py", encoding="utf-8").read())
    build_all()          # 全部 11 个
    build_one("cam06_west_hall")
"""

import importlib
import json
import math
import os
import sys

sys.path.insert(0, r"D:/godot/project/exp/art/script")
import _lib
importlib.reload(_lib)
from _lib import *          # noqa: F403
import _kit
importlib.reload(_kit)
from _kit import *          # noqa: F403

# 大面积材质做旧（_kit.grime）。**只有监控房间开** ——
# build_office / build_look_back / build_vent 吃同一个 mats_all()，
# 在 _kit 里默认开会把那几张已经出片、已经调过色的图一起改掉。
_kit.DIRTY = 1.0

CAM_W, CAM_H = SIZES["cam"]
FIGURE_H = 310.0            # 角色贴图里"人"的像素高，见 manifest characters[].figure_height
PERSON_M = 1.78             # 玩具熊按 1.78 米算


# ================================================================ 公共
def cctv(loc, look_at, focal=20.0):
    """监控探头视角：装在墙角高处，略微俯视，广角。"""
    return camera(loc=loc, look_at=look_at, focal=focal)


def slot_of(pt):
    """把一个地面 3D 点换算成角色贴图的落位 dict(x, y, scale)。
    scale 是按"人在这个位置该有多高"反推的，所以远近自动正确。"""
    foot = project_px(pt)
    head = project_px((pt[0], pt[1], pt[2] + PERSON_M))
    px_h = abs(foot[1] - head[1])
    return dict(x=round(foot[0], 1), y=round(foot[1], 1),
                scale=round(px_h / FIGURE_H, 3))


def three_light(g, M, gl, glaze=None, exits=(), leds=(), street=None):
    """三光对撞的统一入口。glaze/street 给 None 表示这屋没有外窗。"""
    for spec in leds:
        led_linear(g, M, spec["loc"], length=spec.get("len", 2.4),
                   axis=spec.get("axis", "y"), energy=spec.get("e", 90.0),
                   on=spec.get("on", True), lights_collection=gl)
    for spec in exits:
        exit_sign(g, M, spec["loc"], rot=spec.get("rot", (0, 0, 0)),
                  energy=spec.get("e", 14.0), lights_collection=gl)
    if street:
        street_light(g, street["loc"], energy=street.get("e", 260.0),
                     size=street.get("size", (3.0, 3.0)),
                     rot=street.get("rot", (0, 0, 0)), collection=gl)


## ================================================================ 细节层
## 2026-08-29 用户令：「加细节 / 纹理优化，**但不要改变大致布局**」。
## 那条线就划在这里：
##   本文件 = 布局。房间尺寸、相机位、角色槽位、灯带节奏、大件家具。
##   detail_*.py = 细节。插座、告示板、烟感、喷淋、踢脚线、地上的纸……
## 想回到没细节的版本，把 DETAIL_MODULES 清空就行，本文件一个字不用改。
##
## 细节脚本的硬约束（**会真的影响玩法，不是美术洁癖**）：
##   build_char.py 是拿 build_cam.ROOMS[name]() 重建同一个场景、再把角色摆
##   进去渲的（build_char.SCENES）。所以往房间里加东西 = 真的可能把角色埋进
##   柜子里、或者挡在角色前面。加完必须跑：
##       D:/blender.exe -b --python art/script/_slotguard.py -- after
##       python art/script/_slotguard.py            # 跟 baseline 比
## 牛来主题装潢层。跟 DETAIL 那套并列但**不按房间名分发** ——
## 它自己有一张摆位表，见 detail_niulai.dress。
try:
    _NIULAI = importlib.import_module("detail_niulai")
    importlib.reload(_NIULAI)
except Exception as _e:                           # noqa: BLE001
    _NIULAI = None
    print("[cam] 牛来装潢层没载入: %s" % _e)

DETAIL_MODULES = ("detail_a", "detail_b", "detail_c", "detail_d")
DETAIL = {}
for _m in DETAIL_MODULES:
    try:
        _mod = importlib.import_module(_m)
        importlib.reload(_mod)
        DETAIL.update(_mod.HOOKS)
    except Exception as _e:                       # noqa: BLE001
        print("[cam] 细节模块 %s 没载入: %s" % (_m, _e))


def detail(name, g, gl, M, **kw):
    """房间细节层入口。没有对应细节脚本时什么也不做 —— 房间照样建得出来。

    最后统一挂一层**牛来主题装潢**（用户令 2026-08-30：全部 2D 场景都要更切题）。
    放在这儿而不是往 11 个房间函数里各插一行：装潢是**跨房间的一套东西**，
    摆位表集中在 detail_niulai.dress 里一眼能看全，加减房间也不用动布局文件。
    """
    fn = DETAIL.get(name)
    if fn is not None:
        fn(g, gl, M, **kw)
    if _NIULAI is not None:
        _NIULAI.dress(name, g, M, **kw)


def clearance(min_d=0.60):
    """相机前方净空自检。
    第一次做走廊就把镜头怼进了电缆桥架里（距离 6 厘米），整个下半幅是块黑板。
    这里从画面中心和四角各打一条射线，太近就报警。"""
    sc = bpy.context.scene
    cam = sc.camera
    deps = bpy.context.evaluated_depsgraph_get()
    mw = cam.matrix_world
    vf = 2 * math.atan(18 * (sc.render.resolution_y / float(sc.render.resolution_x))
                       / cam.data.lens)
    hf = 2 * math.atan(18 / cam.data.lens)
    bad = []
    for lx, ly, tag in ((0, 0, "中心"), (-0.46, -0.46, "左下"), (0.46, -0.46, "右下"),
                        (-0.46, 0.46, "左上"), (0.46, 0.46, "右上")):
        d_local = Vector((math.tan(lx * hf), math.tan(ly * vf), -1.0)).normalized()
        d = (mw.to_3x3() @ d_local).normalized()
        hit, loc, _, _, obj, _ = sc.ray_cast(deps, mw.translation, d)
        if hit:
            dist = (loc - mw.translation).length
            if dist < min_d:
                bad.append((tag, obj.name, round(dist, 2)))
    if bad:
        print("[cam] !! 镜头被挡住: %s" % bad)
    return bad


def finish(name, slots3d, hdri="modern_evening_street", hdri_str=0.30,
           exposure=-0.25, samples=96):
    """统一收尾：设渲染参数、算槽位、返回给调用方。"""
    sc = setup("cam", samples=samples, engine="EEVEE", exposure=exposure)
    world_hdri(hdri, strength=hdri_str)
    bpy.context.view_layer.update()
    blocked = clearance()
    # slots3d 一起存 —— build_char.py 要拿它把角色摆到同一个位置上
    return dict(id=name, slots=[slot_of(p) for p in slots3d],
                slots3d=[list(p) for p in slots3d],
                cam=list(bpy.context.scene.camera.location),
                blocked=blocked)


# ================================================================ 房间
def cam01_stage():
    """报告厅：阶梯座椅 + 讲台 + 投影幕。夜里只留讲台上方一条灯带。"""
    reset()
    M = mats_all()
    g, gl = group("room"), group("lights")
    W, D, H = 11.0, 13.0, 4.4
    room_shell(g, M, W, D, H, floor="floor_wood", wall="concrete",
               ceil_perf=False)
    tiered_seating(g, M, 9.6, -3.4, rows=5, rise=0.30, depth=0.92, seats=9)
    # 讲台
    box("stage", (4.4, 1.5, 0.22), loc=(0, 5.0, 0.22), material=M["floor_wood"],
        collection=g)
    box("lectern", (0.34, 0.24, 0.55), loc=(-2.3, 4.6, 0.99),
        material=M["ply"], collection=g, bevel=0.02)
    # 后墙：木饰面 + 投影幕
    #
    # **axis 必须是 "y"**（2026-08-30 修）。ply_panels 的第一个参数是那面墙的
    # **固定坐标**，axis 决定它是 x 还是 y：axis="x" 时板子薄在 X 上、立在
    # x=<第一个参数> 的墙上。这里传的 6.42 是后墙的 **y**，却写成了 axis="x"，
    # 于是 9 块板被摆到 x=6.42 —— 房间只到 x=5.5，整面木饰面在右墙**外面**，
    # 屋里一块也看不见，而注释里说的后墙一直是素混凝土。
    # 顺手从 6.42 挪到 6.46：投影幕占 y 6.37~6.43，6.42 会跟它穿模。
    ply_panels(g, M, 6.46, -4.6, 4.6, 0.0, 3.2, axis="y", n=9)
    box("screen", (3.3, 0.03, 1.85), loc=(0, 6.4, 2.35), material=M["white"],
        collection=g)
    box("screen_fr", (3.36, 0.05, 1.91), loc=(0, 6.45, 2.35),
        material=M["alu_dark"], collection=g)
    whiteboard(g, M, (3.9, 6.35, 1.75), w=2.2, h=1.15)
    ceiling_services(g, M, -6.0, 6.0, x=-4.2, z=H - 0.35)
    for x in (-4.9, 4.9):
        column(g, M, (x, 1.0, 0), r=0.24, h=H)
    signage(g, M, (4.9, 6.36, 2.05))
    bins(g, M, (-4.4, 5.2, 0), n=2)
    import_model("plastic_monobloc_chair_01", loc=(2.6, 4.9, 0.22),
                 rot=(0, 0, -22), scale=1.0, collection=g)
    import_model("Television_01", loc=(-4.4, 6.2, 1.0), rot=(0, 0, 4),
                 scale=0.9, collection=g)

    detail("cam01_stage", g, gl, M, W=W, D=D, H=H)

    three_light(g, M, gl,
                leds=[dict(loc=(0, 5.2, H - 0.22), len=6.4, axis="x", e=520),
                      dict(loc=(0, 1.4, H - 0.22), len=6.4, axis="x", e=0,
                           on=False),
                      dict(loc=(0, -2.6, H - 0.22), len=6.4, axis="x", e=104)],
                exits=[dict(loc=(5.2, -6.3, 2.5), e=30)])
    area("stage_wash", (0, 4.4, H - 0.6), size=(4.0, 2.0), energy=220,
         color=P["led"], collection=gl)
    cctv((-5.0, -6.0, 3.9), (0.6, 3.0, 1.0), focal=17.0)
    return finish("cam01_stage",
                  [(-2.4, 4.3, 0.22), (0.4, 4.3, 0.22), (2.9, 4.4, 0.22),
                   (0.0, -1.6, 1.55)])


def cam02_dining():
    """食堂：整面落地玻璃，窗外路灯是主要光源；桌椅摆得整整齐齐。"""
    reset()
    M = mats_all()
    g, gl = group("room"), group("lights")
    W, D, H = 14.0, 11.0, 3.6
    room_shell(g, M, W, D, H, floor="floor_tile", wall="white",
               ceil_perf=True, open_sides=("right",))
    glazing(g, M, 7.0, -5.5, 5.5, 0.0, H - 0.25, axis="x", mull=1.5)
    ply_panels(g, M, -6.92, -5.4, 5.4, 0.0, 2.6, axis="x", n=12)
    # 餐桌阵列
    for r in range(3):
        for c in range(4):
            x, y = -4.6 + c * 3.0, -3.2 + r * 3.1
            box("dtop%d%d" % (r, c), (1.05, 0.42, 0.022), loc=(x, y, 0.75),
                material=M["ply"], collection=g, bevel=0.01)
            for sx in (-1, 1):
                box("dleg%d%d%d" % (r, c, sx), (0.04, 0.36, 0.365),
                    loc=(x + sx * 0.92, y, 0.375), material=M["steel"],
                    collection=g)
            for sy in (-1, 1):
                box("bench%d%d%d" % (r, c, sy), (1.05, 0.16, 0.02),
                    loc=(x, y + sy * 0.72, 0.45), material=M["oak"],
                    collection=g)
    counter(g, M, (-5.4, 4.4, 0), w=5.0, d=0.8, h=0.95)
    box("servery_hood", (2.6, 0.5, 0.16), loc=(-5.4, 4.4, 2.55),
        material=M["steel"], collection=g)
    bins(g, M, (5.0, -4.6, 0), n=3)
    extinguisher(g, M, (-6.7, -3.2, 0))
    signage(g, M, (-6.85, 3.0, 2.1))
    ceiling_services(g, M, -5.0, 5.0, x=2.4, z=H - 0.30)
    import_model("round_wooden_table_01", loc=(3.6, 3.4, 0), scale=1.0,
                 collection=g)
    import_model("SchoolChair_01", loc=(2.7, 3.2, 0), rot=(0, 0, 62),
                 collection=g)
    import_model("potted_plant_02", loc=(6.1, -4.4, 0), scale=1.2,
                 collection=g)
    import_model("WetFloorSign_01", loc=(0.6, -4.2, 0), rot=(0, 0, 28),
                 collection=g)

    detail("cam02_dining", g, gl, M, W=W, D=D, H=H)

    three_light(g, M, gl,
                leds=[dict(loc=(-4.0, 0, H - 0.20), len=8.0, axis="y", e=440),
                      dict(loc=(0.0, 0, H - 0.20), len=8.0, axis="y", e=0,
                           on=False),
                      dict(loc=(4.0, 0, H - 0.20), len=8.0, axis="y", e=136)],
                exits=[dict(loc=(-6.6, -5.2, 2.4), e=30)],
                street=dict(loc=(10.5, 0.5, 3.2), rot=(0, -66, 0),
                            size=(6.0, 5.0), e=700))
    cctv((-6.4, -4.9, 3.25), (2.2, 2.4, 1.0), focal=18.0)
    return finish("cam02_dining",
                  [(-4.6, -0.2, 0), (-1.0, 1.1, 0), (2.2, -1.4, 0),
                   (5.2, 2.2, 0)], hdri_str=0.45)


def cam03_party():
    """学生活动室：软座、矮桌、涂鸦白板墙，角落一台自动售货机。"""
    reset()
    M = mats_all()
    g, gl = group("room"), group("lights")
    W, D, H = 10.0, 9.0, 3.3
    room_shell(g, M, W, D, H, floor="floor_wood", wall="white",
               ceil_perf=False, open_sides=("left",))
    glazing(g, M, -5.0, -4.5, 4.5, 0.0, H - 0.30, axis="x", mull=1.4,
            dark=True)
    ply_panels(g, M, 4.92, -4.4, 4.4, 0.0, H - 0.4, axis="x", n=10)
    # 吸音毡拼块
    for i in range(6):
        box("felt%d" % i, (0.62, 0.02, 0.62),
            loc=(-2.6 + i * 1.05, 4.42, 2.05), material=M["felt"],
            collection=g)
    soft_seating(g, M, (-1.6, 1.2, 0), w=2.2, d=0.85, h=0.40)
    soft_seating(g, M, (1.9, 1.2, 0), w=2.2, d=0.85, h=0.40, mat_key="felt")
    soft_seating(g, M, (0.2, -2.2, 0), w=2.8, d=0.85, h=0.40, back=False)
    whiteboard(g, M, (2.4, 4.36, 1.60), w=3.0, h=1.35)
    # 自动售货机
    box("vend", (0.45, 0.36, 0.95), loc=(4.1, -3.2, 0.95),
        material=M["alu_dark"], collection=g, bevel=0.02)
    box("vend_glass", (0.36, 0.02, 0.72), loc=(4.1, -3.57, 1.15),
        material=M["glass_dark"], collection=g)
    box("vend_led", (0.30, 0.01, 0.05), loc=(4.1, -3.58, 1.80),
        material=M["screen"], collection=g)
    bins(g, M, (-4.2, -3.6, 0), n=3)
    signage(g, M, (4.86, 3.4, 2.05))
    ceiling_services(g, M, -4.2, 4.2, x=-3.2, z=H - 0.28)
    import_model("modern_coffee_table_01", loc=(0.2, 0.0, 0), scale=1.0,
                 collection=g)
    import_model("modern_arm_chair_01", loc=(3.0, -0.6, 0), rot=(0, 0, -140),
                 collection=g)
    import_model("Ottoman_01", loc=(-3.1, -0.4, 0), scale=1.0, collection=g)
    import_model("potted_plant_01", loc=(-4.3, 3.4, 0), scale=1.3,
                 collection=g)
    import_model("potted_plant_04", loc=(4.3, 1.6, 0), scale=1.0,
                 collection=g)

    detail("cam03_party", g, gl, M, W=W, D=D, H=H)

    three_light(g, M, gl,
                leds=[dict(loc=(-2.2, 0, H - 0.18), len=6.0, axis="y", e=190),
                      dict(loc=(1.4, 0, H - 0.18), len=6.0, axis="y", e=0,
                           on=False)],
                exits=[dict(loc=(4.6, -4.3, 2.35), e=30)],
                street=dict(loc=(-8.2, -0.6, 2.9), rot=(0, 62, 0),
                            size=(5.0, 4.0), e=660))
    point("vend_glow", (4.1, -3.9, 1.5), energy=45, color=(0.35, 0.6, 0.85),
          radius=0.4, collection=gl)
    cctv((4.6, -4.2, 3.0), (-1.6, 2.2, 1.0), focal=19.0)
    return finish("cam03_party",
                  [(-1.8, 2.6, 0), (1.2, 0.2, 0), (3.4, 2.8, 0)],
                  hdri_str=0.38)


def cam04_backstage():
    """后台/器材间：航空箱、灯架、线缆、一排更衣柜。灯只亮一盏。"""
    reset()
    M = mats_all()
    g, gl = group("room"), group("lights")
    W, D, H = 7.0, 6.0, 3.4
    room_shell(g, M, W, D, H, floor="floor_rubber", wall="concrete",
               ceil_perf=False)
    lockers(g, M, -3.30, -2.6, 2.6, axis="x", h=1.9, mat_key="accent")
    shelving(g, M, (2.4, 2.2, 0), w=2.6, d=0.5, h=2.1, tiers=4)
    # 航空箱堆
    for i, (x, y, z, s) in enumerate([(0.2, -1.8, 0, 1.0), (0.2, -1.8, 0.62, 0.9),
                                      (1.5, -2.0, 0, 1.0)]):
        box("flight%d" % i, (0.52 * s, 0.34 * s, 0.30 * s),
            loc=(x, y, z + 0.30 * s), material=M["black"], collection=g,
            bevel=0.02)
        box("flight%d_bd" % i, (0.54 * s, 0.36 * s, 0.03),
            loc=(x, y, z + 0.60 * s), material=M["alu"], collection=g)
    # 灯架
    for i in range(2):
        cyl("stand%d" % i, r=0.03, h=2.2, loc=(-1.4 + i * 0.9, 1.8, 1.1),
            material=M["black"], collection=g, verts=10)
        box("fixture%d" % i, (0.14, 0.10, 0.12), loc=(-1.4 + i * 0.9, 1.8, 2.28),
            material=M["black"], collection=g)
    extinguisher(g, M, (3.2, -2.5, 0))
    signage(g, M, (-3.42, 1.6, 2.05))
    ceiling_services(g, M, -2.8, 2.8, x=1.2, z=H - 0.26)
    import_model("cardboard_box_01", loc=(-2.2, 2.3, 0), rot=(0, 0, 18),
                 collection=g)
    import_model("plastic_crate_01", loc=(-1.5, 2.4, 0), rot=(0, 0, -12),
                 collection=g)
    import_model("power_box_01", loc=(3.36, 0.8, 1.5), rot=(0, 0, -90),
                 collection=g)

    detail("cam04_backstage", g, gl, M, W=W, D=D, H=H)

    three_light(g, M, gl,
                leds=[dict(loc=(0, 0, H - 0.20), len=3.6, axis="y", e=190),
                      dict(loc=(-2.2, 0, H - 0.20), len=3.6, axis="y", e=0,
                           on=False)],
                exits=[dict(loc=(-3.0, -2.9, 2.4), e=30)])
    return _fin_cctv(g, "cam04_backstage",
                     cam=((-3.1, -2.7, 3.05), (2.0, 2.0, 0.9), 19.0),
                     slots=[(0.0, 0.4, 0), (-2.0, 0.8, 0), (2.2, -1.0, 0)],
                     hdri_str=0.16)


def cam05_kitchen():
    """后厨：不锈钢台面、抽油烟罩、白瓷砖墙。冷冰冰的，反光最多的一间。"""
    reset()
    M = mats_all()
    g, gl = group("room"), group("lights")
    W, D, H = 8.0, 6.5, 3.2
    room_shell(g, M, W, D, H, floor="floor_tile", wall="tile_wall",
               ceil_perf=False)
    counter(g, M, (-2.2, 2.6, 0), w=4.6, d=0.8, h=0.92)
    counter(g, M, (2.6, -0.4, 0), w=3.0, d=0.75, h=0.92)
    box("hood", (2.2, 0.55, 0.22), loc=(-2.2, 2.5, 2.15), material=M["steel"],
        collection=g)
    box("hood_skirt", (2.2, 0.55, 0.30), loc=(-2.2, 2.5, 1.85),
        material=M["steel"], collection=g)
    for i in range(4):
        cyl("hob%d" % i, r=0.13, h=0.02, loc=(-3.4 + i * 0.62, 2.6, 0.94),
            material=M["black"], collection=g, verts=16)
    # 挂钩上的锅
    for i in range(5):
        cyl("pan%d" % i, r=0.13 - i * 0.012, h=0.10,
            loc=(-3.6 + i * 0.42, 3.0, 1.72), rot=(90, 0, 0),
            material=M["steel"], collection=g, verts=14)
    # 冷藏柜
    box("fridge", (0.42, 0.38, 1.05), loc=(3.3, 2.2, 1.05),
        material=M["steel"], collection=g, bevel=0.02)
    box("fridge_h", (0.03, 0.03, 0.7), loc=(2.94, 1.83, 1.25),
        material=M["alu"], collection=g)
    shelving(g, M, (-3.4, -2.2, 0), w=1.8, d=0.42, h=1.9, tiers=4)
    bins(g, M, (1.4, -2.6, 0), n=2)
    extinguisher(g, M, (3.6, -2.6, 0))
    ceiling_services(g, M, -3.0, 3.0, x=0.6, z=H - 0.24)

    detail("cam05_kitchen", g, gl, M, W=W, D=D, H=H)

    three_light(g, M, gl,
                leds=[dict(loc=(-2.2, 0, H - 0.18), len=4.2, axis="y", e=480),
                      dict(loc=(1.8, 0, H - 0.18), len=4.2, axis="y", e=0,
                           on=False)],
                exits=[dict(loc=(3.4, -3.0, 2.35), e=30)])
    area("hood_lamp", (-2.2, 2.5, 1.80), size=(1.8, 0.4), energy=150,
         color=(0.95, 0.97, 1.0), collection=gl)
    return _fin_cctv(g, "cam05_kitchen",
                     cam=((3.5, -2.9, 2.95), (-1.6, 2.0, 0.9), 18.0),
                     slots=[(-1.0, 1.0, 0), (1.4, 1.2, 0)], hdri_str=0.14)


def _corridor(name, mirror=False, hdri_rot=0.0):
    """东/西走廊共用一套：长向纵深、一侧落地玻璃、一侧木饰面 + 门。
    这是玩家最常盯的两张图，所以纵深和灯带节奏最重要。"""
    reset()
    M = mats_all()
    g, gl = group("room"), group("lights")
    s = -1.0 if mirror else 1.0
    W, D, H = 3.6, 20.0, 3.2
    room_shell(g, M, W, D, H, floor="floor_rubber", wall="concrete",
               ceil_perf=True, open_sides=("right" if not mirror else "left",
                                           "front"))
    gx = s * (W / 2)
    glazing(g, M, gx, -9.5, 9.5, 0.0, H - 0.35, axis="x", mull=1.5)
    ply_panels(g, M, -gx + s * 0.06, -9.4, 9.4, 0.0, H - 0.5, axis="x", n=16)
    # 对侧一排门
    for i in range(4):
        y = -6.5 + i * 4.2
        door_set(g, M, (-gx + s * 0.14, y, 0), w=0.95, h=2.10)
        signage(g, M, (-gx + s * 0.10, y + 0.72, 2.05))
    # 尽头的墙 + 出口门
    box("endwall", (W / 2 + 0.14, 0.10, H / 2), loc=(0, 10.0, H / 2),
        material=M["white"], collection=g)
    door_set(g, M, (0, 9.86, 0), w=1.6, h=2.20)
    extinguisher(g, M, (-gx + s * 0.22, 1.8, 0))
    bins(g, M, (-gx + s * 0.45, -3.4, 0), n=2)
    ceiling_services(g, M, -9.5, 9.5, x=-gx + s * 0.72, z=H - 0.12,
                     side=-s)          # 管子往墙那边排，别挡镜头
    import_model("WetFloorSign_01", loc=(s * 0.5, 2.2, 0), rot=(0, 0, 40),
                 collection=g)
    import_model("potted_plant_02", loc=(-gx + s * 0.55, 6.6, 0), scale=1.2,
                 collection=g)

    # 灯带隔一段亮一段 —— 走廊的恐怖感全在这个节奏上
    leds = []
    for i, y in enumerate(range(-8, 10, 3)):
        leds.append(dict(loc=(0, y, H - 0.22), len=2.4, axis="y",
                         e=[420, 0, 150, 0, 360, 0][i % 6],
                         on=(i % 2 == 0)))
    detail(name, g, gl, M, W=W, D=D, H=H, s=s, gx=gx)

    three_light(g, M, gl, leds=leds,
                exits=[dict(loc=(0, 9.78, 2.45), e=30),
                       dict(loc=(-gx + s * 0.12, -7.4, 2.40), e=26)],
                street=dict(loc=(s * 7.0, 2.0, 3.0), rot=(0, -s * 64, 0),
                            size=(4.0, 12.0), e=520))
    cctv((s * -0.75, -9.35, 2.82), (s * 0.20, 1.2, 0.50), focal=15.0)
    return finish(name, [(s * 0.2, -4.0, 0), (s * -0.4, 0.6, 0),
                         (s * 0.3, 4.4, 0), (0.0, 8.4, 0)],
                  hdri_str=0.14)


def cam06_west_hall():
    return _corridor("cam06_west_hall", mirror=False)


def cam08_east_hall():
    return _corridor("cam08_east_hall", mirror=True)


def _stair_lobby(name, mirror=False):
    """走廊尽头的楼梯厅：混凝土楼梯、玻璃栏板、一整面外窗。
    这是玩具熊逼近办公室前的最后一站，所以要显得开阔又没处躲。"""
    reset()
    M = mats_all()
    g, gl = group("room"), group("lights")
    s = -1.0 if mirror else 1.0
    W, D, H = 8.0, 8.0, 4.6
    room_shell(g, M, W, D, H, floor="floor_rubber", wall="concrete",
               ceil_perf=False, open_sides=("back",))
    glazing(g, M, 4.0, -3.9, 3.9, 0.0, H - 0.4, axis="y", mull=1.6)
    # 楼梯（一跑 + 平台）
    #
    # 2026-08-27 修：原来这段有三个建模错误，渲出来是「一根斜棍插进墙里」——
    #   1) 扶手 rot=(78,0,0)。cyl 的轴是 Z，绕 X 转 78 度只斜了 12 度，
    #      而梯段坡度是 atan(0.175/0.29) = 31.1 度，要转 90-31.1 = 58.9 度。
    #   2) 扶手 h=5.6，梯段沿坡才 3.73 米，多出来的一米八直接捅穿了侧墙。
    #   3) 平台 box 半高 0.12 却把中心写在 steps*rise+0.12，顶面比末级踏面
    #      高出 0.24 米，等于最后一级凭空多了个坎；而且远端悬空没有支撑。
    steps, rise, run = 11, 0.175, 0.29
    for i in range(steps):
        box("st%d" % i, (1.3, run / 2, (i + 1) * rise / 2),
            loc=(s * -2.0, -1.6 + i * run, (i + 1) * rise / 2),
            material=M["concrete"], collection=g)
    TOP = steps * rise                       # 平台面高 = 末级踏面 1.925
    box("landing", (1.5, 1.1, 0.12), loc=(s * -2.0, 2.1, TOP - 0.12),
        material=M["concrete"], collection=g)
    box("landing_leg", (1.5, 0.14, TOP / 2), loc=(s * -2.0, 3.05, TOP / 2),
        material=M["concrete"], collection=g)

    # 栏板 + 扶手，跟着 31.1 度的坡走
    ang = math.degrees(math.atan2(rise, run))
    L = math.hypot(steps * run, steps * rise)          # 沿坡长
    my, mz = (-1.745 + 1.445) / 2.0, TOP / 2.0         # 梯段坡线中点
    XR = s * -0.74                                     # 临空那一侧
    # 偏移量必须是**竖直**的，不能沿坡面法线偏 —— 沿法线偏 0.88 米会把整段
    # 顺着坡推下去 0.45 米，下端伸出最后一级悬空、上端够不到平台。
    HR = 0.95                                          # 扶手高（自踏面量起）
    box("balus", (0.012, L / 2, 0.45), loc=(XR, my, mz + 0.47),
        rot=(ang, 0, 0), material=M["glass"], collection=g)
    # 注意符号：cyl 的轴是 +Z，绕 X 转 **+φ** 得到 (0, -sinφ, cosφ)，是沿 -Y
    # 爬升；楼梯是沿 +Y 爬升，所以必须转 **-φ**。圆柱只是绕自身轴对称，
    # 换符号拿到的是另一条**镜像**轴线，不是同一条 —— 之前扶手就是这么
    # 反着挂上去、看着"乱飞"的。
    for hh, rr in ((HR, 0.024), (0.10, 0.016)):        # 上扶手 + 下横杆
        cyl("rail_%d" % int(hh * 100), r=rr, h=L, rot=(-(90 - ang), 0, 0),
            loc=(XR, my, mz + hh), material=M["alu"], collection=g, verts=12)
    # 立柱是**竖**的、不跟着坡转；两端各一根落到底，否则扶手下端悬在半空
    for f in (0.0, 0.2, 0.4, 0.6, 0.8, 1.0):
        cyl("post%d" % int(f * 100), r=0.018, h=HR,
            loc=(XR, -1.745 + f * steps * run, f * TOP + HR / 2),
            material=M["alu"], collection=g, verts=10)
    # 平台那段是平的，单独一段
    box("balus_l", (0.012, 0.85, 0.45), loc=(XR, 2.35, TOP + 0.47),
        material=M["glass"], collection=g)
    for hh, rr in ((HR, 0.024), (0.10, 0.016)):
        cyl("rail_l%d" % int(hh * 100), r=rr, h=1.7, rot=(90, 0, 0),
            loc=(XR, 2.35, TOP + hh), material=M["alu"], collection=g, verts=12)
    cyl("post_l", r=0.018, h=HR, loc=(XR, 3.15, TOP + HR / 2),
        material=M["alu"], collection=g, verts=10)

    # 楼梯通向的地方：平台尽头一堵墙 + 一扇门。
    # 没有它的话楼梯爬上去就撞进一片黑，看不出是「通楼上」还是断头路。
    box("up_wall", (1.75, 0.08, H / 2), loc=(s * -2.0, 3.52, H / 2),
        material=M["concrete"], collection=g)
    door_set(g, M, (s * -2.0, 3.42, TOP), w=1.05, h=2.10, glazed=True)
    signage(g, M, (s * -0.85, 3.40, TOP + 2.25))
    ply_panels(g, M, s * -3.92, -3.6, 3.6, 0.0, 2.8, axis="x", n=8)
    signage(g, M, (s * -3.86, 2.9, 2.15))
    extinguisher(g, M, (s * 3.5, -3.4, 0))
    bins(g, M, (s * 2.4, 3.2, 0), n=2)
    import_model("potted_plant_01", loc=(s * 3.2, 1.6, 0), scale=1.4,
                 collection=g)
    ceiling_services(g, M, -3.6, 3.6, x=s * 1.6, z=H - 0.30)

    detail(name, g, gl, M, W=W, D=D, H=H, s=s, TOP=TOP)

    three_light(g, M, gl,
                leds=[dict(loc=(0, 0, H - 0.24), len=4.4, axis="y", e=312),
                      dict(loc=(s * 2.2, 0, H - 0.24), len=4.4, axis="y",
                           e=0, on=False)],
                exits=[dict(loc=(s * -3.4, -3.85, 2.5), e=30),
                       dict(loc=(s * 1.2, 3.85, 2.5), rot=(0, 0, 180), e=30)],
                street=dict(loc=(0.0, 8.5, 3.4), rot=(66, 0, 0),
                            size=(7.0, 5.0), e=700))
    cctv((s * 3.4, -3.5, 4.1), (s * -1.4, 2.0, 1.0), focal=18.0)
    return finish(name, [(s * 0.6, -1.2, 0), (s * -1.9, -0.9, 0.18),
                         (s * 2.2, 1.6, 0)], hdri_str=0.5)


def cam07_west_corner():
    return _stair_lobby("cam07_west_corner", mirror=False)


def cam09_east_corner():
    return _stair_lobby("cam09_east_corner", mirror=True)


def cam10_storage():
    """储藏室：一排排货架挤成窄过道，最容易藏东西的一间。灯只有一盏在闪。"""
    reset()
    M = mats_all()
    g, gl = group("room"), group("lights")
    W, D, H = 7.5, 9.0, 3.4
    room_shell(g, M, W, D, H, floor="floor",
               wall="concrete", ceil_perf=False)
    for i in range(3):
        x = -2.4 + i * 2.4
        shelving(g, M, (x, 1.6, 0), w=1.9, d=0.55, h=2.4, tiers=5)
        shelving(g, M, (x, -1.6, 0), w=1.9, d=0.55, h=2.4, tiers=5)
    for i, (x, y, r) in enumerate([(2.9, 3.4, 12), (2.4, 3.6, -26),
                                   (-3.0, -3.4, 8)]):
        import_model("cardboard_box_01", loc=(x, y, 0), rot=(0, 0, r),
                     collection=g, name="cbx%d" % i)
    import_model("plastic_crate_01", loc=(-2.2, -3.6, 0), rot=(0, 0, 20),
                 collection=g)
    # target_size **必须给**：PolyHaven 这个资产是按大约 12 倍尺寸上传的，
    # 不归一化的话进场就是 5.02 x 10.97 x **21.41 米** —— 一个穿透天花板、
    # 横跨半个房间的巨型货架（2026-08-29 用 preview_models.py 扫出来的，
    # 它从一开始就是错的，只是黑房间里不容易一眼看出来）。
    # import_model 的注释里记的"19 米高横在镜头前"说的就是这一类，
    # 当时修的是**摆位**，尺寸这一半漏了。
    import_model("steel_frame_shelves_01", loc=(3.2, -2.0, 0), rot=(0, 0, -90),
                 target_size=1.90, collection=g)
    import_model("power_box_01", loc=(-3.6, 3.2, 1.5), rot=(0, 0, 90),
                 collection=g)
    door_set(g, M, (0, -4.36, 0), w=1.1, h=2.15, glazed=False)
    signage(g, M, (-0.9, -4.34, 2.25))
    extinguisher(g, M, (2.0, -4.2, 0))
    ceiling_services(g, M, -4.0, 4.0, x=-3.0, z=H - 0.24)

    detail("cam10_storage", g, gl, M, W=W, D=D, H=H)

    three_light(g, M, gl,
                leds=[dict(loc=(0, 0, H - 0.20), len=3.4, axis="y", e=190),
                      dict(loc=(-2.4, 0, H - 0.20), len=3.4, axis="y", e=0,
                           on=False),
                      dict(loc=(2.4, 0, H - 0.20), len=3.4, axis="y", e=0,
                           on=False)],
                exits=[dict(loc=(0.9, -4.30, 2.45), e=30)])
    return _fin_cctv(g, "cam10_storage",
                     cam=((-3.2, -4.0, 3.05), (1.6, 2.6, 0.9), 17.0),
                     slots=[(-1.2, 0.0, 0), (1.2, 0.0, 0), (0.0, 3.0, 0)],
                     hdri_str=0.12)


def cam11_arcade():
    """电竞/休闲房：一排带灯带的机位、投影墙、软座。屏幕的蓝光是这屋的第四种光。"""
    reset()
    M = mats_all()
    g, gl = group("room"), group("lights")
    W, D, H = 10.5, 8.5, 3.2
    room_shell(g, M, W, D, H, floor="floor_wood", wall="white",
               ceil_perf=True, open_sides=("right",))
    glazing(g, M, 5.25, -4.2, 4.2, 0.0, H - 0.35, axis="x", mull=1.5,
            dark=True)
    ply_panels(g, M, -5.18, -4.1, 4.1, 0.0, H - 0.5, axis="x", n=12)
    for i in range(5):
        box("acoustic%d" % i, (0.55, 0.02, 0.90),
            loc=(-2.6 + i * 1.30, 4.16, 1.85), material=M["felt"],
            collection=g)
    # 一排电竞机位
    for i in range(5):
        x = -3.4 + i * 1.7
        box("gdesk%d" % i, (0.72, 0.36, 0.020), loc=(x, 2.5, 0.74),
            material=M["black"], collection=g, bevel=0.008)
        box("gmon%d" % i, (0.55, 0.03, 0.22), loc=(x, 2.80, 1.06),
            material=M["screen" if i in (1, 3) else "black"], collection=g)
        box("gmon%d_st" % i, (0.10, 0.12, 0.10), loc=(x, 2.78, 0.84),
            material=M["alu_dark"], collection=g)
        box("gstrip%d" % i, (0.70, 0.02, 0.012), loc=(x, 2.16, 0.70),
            material=M["accent"], collection=g)
        # 椅子
        box("gseat%d" % i, (0.24, 0.24, 0.03), loc=(x, 1.75, 0.46),
            material=M["felt"], collection=g)
        box("gback%d" % i, (0.24, 0.03, 0.32), loc=(x, 1.53, 0.86),
            material=M["felt"], collection=g)
        cyl("gpost%d" % i, r=0.045, h=0.42, loc=(x, 1.75, 0.22),
            material=M["steel"], collection=g, verts=10)
    box("bigscreen", (2.0, 0.03, 1.15), loc=(0, 4.14, 1.85),
        material=M["black"], collection=g)
    soft_seating(g, M, (-2.4, -2.2, 0), w=2.4, d=0.9, h=0.40)
    soft_seating(g, M, (1.6, -2.4, 0), w=2.0, d=0.9, h=0.40, mat_key="felt")
    bins(g, M, (4.4, -3.6, 0), n=2)
    signage(g, M, (-5.12, 3.2, 2.10))
    ceiling_services(g, M, -4.0, 4.0, x=3.4, z=H - 0.26)
    import_model("modern_coffee_table_01", loc=(-0.4, -2.4, 0), collection=g)
    import_model("potted_plant_04", loc=(4.6, 2.4, 0), scale=1.0, collection=g)

    detail("cam11_arcade", g, gl, M, W=W, D=D, H=H)

    three_light(g, M, gl,
                leds=[dict(loc=(-2.6, 0, H - 0.20), len=5.6, axis="y", e=190),
                      dict(loc=(1.2, 0, H - 0.20), len=5.6, axis="y", e=0,
                           on=False)],
                exits=[dict(loc=(4.9, -4.0, 2.40), e=30)],
                street=dict(loc=(8.6, 0.0, 2.9), rot=(0, -64, 0),
                            size=(5.0, 5.0), e=600))
    for i in (1, 3):
        point("scr%d" % i, (-3.4 + i * 1.7, 2.4, 1.15), energy=26,
              color=(0.32, 0.55, 0.95), radius=0.35, collection=gl)
    return _fin_cctv(g, "cam11_arcade",
                     cam=((-4.9, -3.9, 2.95), (1.8, 2.4, 1.0), 18.0),
                     slots=[(-2.4, 0.6, 0), (0.8, 0.4, 0), (3.2, -1.6, 0)],
                     hdri_str=0.30)


def _fin_cctv(g, name, cam, slots, hdri_str=0.3):
    """给没有单独摆相机的房间用的收尾（cam=(loc, look_at, focal)）。"""
    cctv(cam[0], cam[1], cam[2])
    return finish(name, slots, hdri_str=hdri_str)


# ================================================================ 驱动
ROOMS = {
    "cam01_stage": cam01_stage,
    "cam02_dining": cam02_dining,
    "cam03_party": cam03_party,
    "cam04_backstage": cam04_backstage,
    "cam05_kitchen": cam05_kitchen,
    "cam06_west_hall": cam06_west_hall,
    "cam07_west_corner": cam07_west_corner,
    "cam08_east_hall": cam08_east_hall,
    "cam09_east_corner": cam09_east_corner,
    "cam10_storage": cam10_storage,
    "cam11_arcade": cam11_arcade,
}
ORDER = ["cam%02d_%s" % (i, s) for i, s in enumerate(
    ["stage", "dining", "party", "backstage", "kitchen", "west_hall",
     "west_corner", "east_hall", "east_corner", "storage", "arcade"], 1)]


def build_one(name, do_render=True, do_save=True):
    info = ROOMS[name]()
    if do_render:
        render("cam/" + name)
    if do_save:
        save_blend("cam/" + name)
    print("[cam] %s slots=%s" % (name, info["slots"]))
    return info


def build_all(do_render=True, do_save=True, only=None):
    out = []
    for name in (only or ORDER):
        try:
            out.append(build_one(name, do_render, do_save))
        except Exception as e:
            import traceback
            traceback.print_exc()
            print("[cam] !! %s 失败: %s" % (name, e))
    # **合并写，不能整个覆盖**（2026-08-29）。
    # 以前 build_all(only=["cam06"]) 会把 _slots.json 写成只剩一间屋，而
    # post_cam.py 靠这个文件把角色槽位回写进 texture/manifest.json ——
    # 于是"重渲一间屋"这个再正常不过的操作，会静默地把另外 10 间的槽位删掉。
    # 实际发生过：本文件的历史版本里 _slots.json 一度只剩 cam07/cam09 两间。
    p = os.path.join(_lib.RENDER, "cam", "_slots.json")
    os.makedirs(os.path.dirname(p), exist_ok=True)
    merged = []
    if only and os.path.exists(p):
        try:
            merged = [r for r in json.load(open(p, encoding="utf-8"))
                      if r.get("id") not in {o.get("id") for o in out}]
        except Exception as e:                              # noqa: BLE001
            print("[cam] 旧槽位读不出来(%s)，这次只写本轮的" % e)
    merged += out
    order = {n: i for i, n in enumerate(ORDER)}
    merged.sort(key=lambda r: order.get(r.get("id"), 99))
    with open(p, "w", encoding="utf-8") as f:
        json.dump(merged, f, ensure_ascii=False, indent=1)
    print("[cam] 槽位 -> %s（本轮 %d 间，文件里共 %d 间）"
          % (p, len(out), len(merged)))
    return out


print("[build_cam] 已载入。build_one('cam06_west_hall') / build_all()")
