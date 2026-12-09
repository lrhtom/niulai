"""
build_b1_pano.py —— 梦境「你是牛来妈」的 15 张可漫游全景（用户令 2026-09-05）

    D:/blender.exe -b --python art/script/headless.py -- b1pano
    D:/blender.exe -b --python art/script/headless.py -- b1pano preview
    D:/blender.exe -b --python art/script/headless.py -- b1pano cam02_dining

产出 `art/render/dream/<机位>.png`（2880x960 等距柱状）+ `_shots.json`。
后期（拷进 `2d/dream/room/`）交给 `python art/script/post_b1_pano.py`。

## 这 15 个不是新造的房间，是**值班室那 15 个机位本身**

用户令：「使用值班室地图 并且有通风管道」。所以这里**一间屋都不新建** ——
直接调 `build_cam.ROOMS[...]()` 和 `build_vent.VENTS[...]()` 把原来那 15 个
监控场景搭起来，只换一件事：**把墙角那台 CCTV 换成一台站在屋子正中的
全景相机**。同一栋楼、同一批家具、同一套灯，从"被监控"翻成"在里面走"。

11 间房 + 4 段风管 = 15，正好就是平板上翻得到的全部机位，也正好是用户说的
"15 张"。

## 三处跟 build_cam / build_f5 不一样

1. **相机在房间正中，不在墙角。** 那 11 个 builder 建的房子都是**以原点为中心**
   的（`room_shell(W, D, H)` 对称建墙），所以 (0, 0, EYE) 一定在屋里。
   CCTV 那台留在场景里没删 —— 删了反而不对，梦里那台摄像头当然还在墙上。

2. **眼高按牛来妈算，不按人算。** 2F/5F 那套是 1.62（人眼），她身高 2.00 m、
   头顶在 1.74 —— 玩家在梦里是**她**，所以视线要比平时高一档。
   高这 12 厘米在 3.2~4.6 米层高的屋子里读得出来："东西都矮了一点"。
   风管里换成爬行眼高（见 EYE_VENT）。

3. **朝向 = 那台 CCTV 看的方向。** 5F 是解"最大空白"再手动锁表，
   那套要有门表才算得出来；这 15 个机位的房间是手写的、**没有门表**。
   但每间屋都有一台已经调好构图的 CCTV —— 它看的就是这屋的主体
   （讲台 / 备餐台 / 沙发角）。把全景的正中对上它，
   玩家一进屋第一眼看到的就是"监控里那一幕"，接缝甩到它背后那面最空的墙。
   这不是省事，是这批场景里唯一有据可依的取向。

## 为什么必须 Cycles

EEVEE **不支持全景相机**，会当普通透视渲（`_lib.cam_pano` 的注释）。
所以这一趟 15 张比房间那批慢得多，`preview` 模式（1/4 尺寸 + 24 采样）
是用来看构图和眼高的，别拿它出片。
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
import build_cam
importlib.reload(build_cam)
import build_vent
importlib.reload(build_vent)
import b1_doors as BD
importlib.reload(BD)

## 门表。由 `python art/script/export_dream_meta.py` 先生成
## （那一步要 PIL，Blender 自带的 Python 没有，所以只能分两趟跑）。
EXITS_JSON = "dream/_exits.json"

# 15 个机位合成一张表，跟 build_char 里那张同一个路子。
SCENES = dict(build_cam.ROOMS)
SCENES.update(build_vent.VENTS)
# **梦里多出来的那两段管子**（用户令 2026-09-05：「通风管加两个点位在
# cam 1 和 3 的上面的位置」）。它们只在梦里存在 —— 监控系统那 15 路没变，
# 理由见 build_vent.DREAM_VENTS 上面那段。
SCENES.update(build_vent.DREAM_VENTS)
ORDER = (list(build_cam.ORDER) + list(build_vent.ORDER)
         + list(build_vent.DREAM_ORDER))
VENT_NAMES = set(build_vent.ORDER) | set(build_vent.DREAM_ORDER)

OUT_DIR = "dream"

## 门表，`build_all()` 开头灌进来。
EXITS = {}

PANO_W, PANO_H = 2880, 960      # 3:1 = 360:120 度，每度 8 px（跟 2F/4F/5F 同档）
HFOV, VFOV = 360.0, 120.0
SAMPLES = 96
PREVIEW_DIV = 4
PREVIEW_SAMPLES = 24

## 眼高（米）。**是眼高不是身高。**
##
## 牛来妈归一化身高 2.00 m，头骨在 1.74（build_char 里她就是按 2.00 摆进
## 房间的）。1.74 就是她平视时眼睛的高度。
## 对照：2F/5F 那批人眼全景是 1.62 —— 差 0.12 m，正好是"你现在是那只玩偶"。
EYE = 1.74

## 风管里的眼高。她在管子里是**爬着**的（build_char.crawl，管子净高 0.92 m，
## 站着脑袋在管子外面）。爬姿实测包围盒高 0.846 m，头抬起来看前方，
## 眼睛落在 0.62 上下 —— 比管子正中（CCTV 的 0.46）略高，因为她在抬头。
EYE_VENT = 0.62

## 风管里相机站在管内哪一段（沿 +Y）。
##
## CCTV 在 y = -0.30，也就是**管口外面**往里拍。玩家是在管子里爬，
## 不能站在管口外。**也不能站中间** —— 管子只有 1.05 m 宽，站中间的话
## 身后那几个口子全挤在 ±180 度那一小片（实测 4 个落在 60 px 之内）。
## 靠一头站，所有口子都在身前铺开。
## **必须跟 `b1_doors.DUCT_CAM_Y` 一致**（那边按这个数算口子的方位）。
VENT_Y = BD.DUCT_CAM_Y

## ---- 站在哪儿（房间局部坐标的**地面点**，相机 = 这个点 + 眼高）----
##
## 默认 (0, 0)，也就是屋子正中 —— 那 11 个 builder 建的房子都是以原点为中心的。
## 点名的才挪。
CAM_AT = {
    # **报告厅站在讲台上**（用户令 2026-09-05）。讲台是
    # `box("stage", (4.4, 1.5, 0.22), loc=(0, 5.0, 0.22))`，
    # 半展 z=0.22、中心 z=0.22 => **台面在 z=0.44**，不是 0.22。
    # （build_char 的 POINT_OVERRIDE 在同一间屋踩过这个坑：给 z=0.22
    #   会让角色半截陷在台子里。）
    # x 挪到 +0.6 避开 x=-2.3 那个讲台；y=4.8 站在台面靠前的一半，
    # 身后是投影幕、面前是五排阶梯座席。
    "cam01_stage": (0.6, 4.8, 0.44),
}

## ---- 全景正中朝哪儿（度，覆盖"跟着 CCTV 看"那条默认规则）----
##
## 默认取那台 CCTV 的朝向（见 cctv_heading）。只有站位被 CAM_AT 挪过的屋子
## 才需要覆盖 —— CCTV 是从墙角往主体看的，人站到主体上之后再照它的方向看，
## 就是一头怼在墙上。
HEADING_OVERRIDE = {
    # 站在讲台上就该**面朝观众席**，不是面朝身后 1.5 米远的投影幕。
    # 座席在 -Y，局部方位 180；heading = -局部方位（见 cctv_heading 的推导）
    # => 180（-180 和 +180 是同一个方向，取正的好读）。
    "cam01_stage": 180.0,
}

## 房间的曝光。builder 里是 -0.25 —— 那是**监控画面**本来就压一档；
## 梦里这是你自己的眼睛，不该带监控的压暗，所以覆盖成 0。
EXPOSURE_ROOM = 0.0
## **风管不覆盖，用 builder 自己设的那个。**
##
## 那四段各有各的曝光，是按各自的光源调过的：
##     12 顶光格栅 0.10 / 13 弯头检修灯 0.10 / 14 脚下两块亮斑 0.28 /
##     15 竖井底下的应急绿 0.22
## 统一按 0.10 渲的话，14 和 15 会暗掉一档 —— 而那两段的看点
## （脚下的光斑、井底的绿）正是靠那点曝光撑起来的。
## 房间那批可以统一覆盖，是因为它们要覆盖掉的是**同一个** -0.25。


def load_exits():
    """读 `_exits.json`。没有就返回空表 —— 那样只是不摆门，渲染照跑。"""
    p = os.path.join(_lib.RENDER, EXITS_JSON)
    if not os.path.exists(p):
        print("[b1pano] !! 没有 %s —— 先跑 python art/script/export_dream_meta.py。"
              "这一趟不摆门。" % p)
        return {}
    with open(p, encoding="utf-8") as f:
        return json.load(f)


def _mouth(g, M, p, w, h, rot_deg):
    """墙上一个**风口**：凹进去的黑洞 + 一圈铝框 + 几根横栅条。

    **不能只挖个洞**（memory/props-must-be-recognizable：空门框和黑洞一律
    算没做完）。栅条是这东西唯一的辨识特征 —— 有框有条才读得出"这是风口，
    能钻进去"，没条就只是墙上一块黑斑。

    `p` 是风口**底边中心**，`rot_deg` 跟 door_set 一个含义：0 = 贴南北墙、
    90 = 贴东西墙。

    **凹进去的方向必须跟着 rot 转**（2026-09-05 修）。第一版把凹槽写死成
    `y + 0.22`，贴东西墙（rot=90）的口子就变成沿着墙**往前挪 0.22**、
    同时因为半展被 rot 转过所以在 X 上胖了 0.44 —— 等于往屋里插了一块
    0.36 米厚的黑板。在 1.05 米宽的风管里这就是**堵路**（用户令
    「管道里面也不应该有挡路的东西」）。现在按墙的**外法线**推：
    东西墙沿 ±X、南北墙沿 ±Y，符号取"背离房间中心"那一侧。
    """
    x, y, z = p
    cz = z + h * 0.5
    rot = (0, 0, rot_deg)
    hw, hh = w * 0.5, h * 0.5

    # 墙的外法线。房间都是以原点为中心建的（room_shell 对称建墙），管子在 X 上
    # 也是以 0 为中心，所以"背离中心"= 取坐标的符号。
    if abs(math.sin(math.radians(rot_deg))) > 0.5:      # 贴东西墙，法线沿 X
        nx, ny = (1.0 if x >= 0.0 else -1.0), 0.0
    else:                                               # 贴南北墙，法线沿 Y
        nx, ny = 0.0, (1.0 if y >= 0.0 else -1.0)

    def at(d):
        """沿外法线走 d 米（正数 = 往墙里）。"""
        return (x + nx * d, y + ny * d, cz)

    # 洞：往墙里凹 0.22，用最暗的材质当"里面"
    box("vm_hole", (hw, 0.22, hh), loc=at(0.22), rot=rot,
        material=M["black"], collection=g)
    # 框
    for dz in (-1, 1):
        fx, fy, _ = at(0.0)
        box("vm_fr_h", (hw + 0.05, 0.035, 0.035),
            loc=(fx, fy, cz + dz * (hh + 0.035)), rot=rot,
            material=M["alu"], collection=g)
    for du in (-1, 1):
        # 竖框沿墙面挪，也就是沿法线的**垂线**（-ny, nx）
        fx, fy, _ = at(0.0)
        box("vm_fr_v", (0.035, 0.035, hh + 0.05),
            loc=(fx + du * (hw + 0.035) * (-ny), fy + du * (hw + 0.035) * nx,
                 cz), rot=rot, material=M["alu"], collection=g)
    # 栅条：5 根横的，斜着装（真风口的叶片是斜的，斜面才会被光挑出来）
    for i in range(5):
        bz = cz - hh + h * (i + 0.5) / 5.0
        bx, by, _ = at(-0.01)
        box("vm_bar%d" % i, (hw - 0.02, 0.016, 0.028), loc=(bx, by, bz),
            rot=(-24, 0, rot_deg), material=M["alu_dark"], collection=g)


def black_outside():
    """**窗外一律全黑**（2026-09-05 用户令「玻璃外面应该是全黑」）。

    那 11 间屋窗外的城市不是几何体，是 `_kit.world_hdri` 挂的
    `modern_evening_street` 天空球 —— 落地玻璃是 alpha 0.14 的透明材质，
    相机射线穿过去看到的就是它。直接把世界关掉的话**室内也会跟着掉一档**
    （hdri_str 0.12~0.5 那点环境光是墙面互相反弹的底），所以这里只切"看得见的"
    那一半：

        Light Path > Is Camera Ray == 1  ->  纯黑
        其余（漫反射 / 高光 / 透射弹射） ->  原来的 HDRI

    也就是**照进来的光一点没少，能看见的天空没了**。Cycles 里透明弹射
    （alpha 混出来的 Transparent BSDF）保留 camera 标志，所以隔着玻璃看出去
    仍然算 camera ray —— 这一条是这个做法成立的前提，改完必须渲一张确认。

    管子那 4 段用的是 `_kit.world`（近乎全黑的纯色），本来就没有天空，
    这一步对它们是空操作，但照跑不出错。
    """
    w = bpy.context.scene.world
    if w is None or not w.use_nodes:
        return False
    nt = w.node_tree
    out = next((n for n in nt.nodes if n.type == "OUTPUT_WORLD"), None)
    if out is None or not out.inputs["Surface"].is_linked:
        return False
    src = out.inputs["Surface"].links[0].from_node
    if src.type == "MIX_SHADER":
        return True                     # 已经切过了（world 是共用 datablock）
    blk = nt.nodes.new("ShaderNodeBackground")
    blk.location = (-220, -260)
    blk.inputs[0].default_value = (0.0, 0.0, 0.0, 1.0)
    blk.inputs[1].default_value = 0.0
    lp = nt.nodes.new("ShaderNodeLightPath")
    lp.location = (-460, -60)
    mx = nt.nodes.new("ShaderNodeMixShader")
    mx.location = (40, -120)
    nt.links.new(lp.outputs["Is Camera Ray"], mx.inputs[0])
    nt.links.new(out.inputs["Surface"].links[0].from_socket, mx.inputs[1])
    nt.links.new(blk.outputs["Background"], mx.inputs[2])
    nt.links.new(mx.outputs["Shader"], out.inputs["Surface"])
    return True


def place_exits(name, exits):
    """按门表在墙上摆门 / 风口。返回实际摆上去的那几条（给日志用）。

    **材质重新建一遍**（`mats_all()`）：builder 早就返回了，它那份 M 拿不到。
    `pbr()` 是按名字取材质的，同名不会重复建，所以这一步是幂等的。
    """
    if not exits:
        return []
    g = bpy.data.collections.get("room")
    if g is None:
        print("[b1pano] !! %s 没有 room 集合，门摆不上去" % name)
        return []
    M = mats_all()
    done = []
    for e in exits:
        p, rot, w, h = e["p"], e["rot"], e["w"], e["h"]
        if e["kind"] == "vent":
            _mouth(g, M, p, w, h, rot)
        else:
            # glazed=True：门芯上那条竖长观察窗。走廊那批就是这么建的，
            # 而且暗场里那条窗是唯一能让门"亮起来"的东西。
            door_set(g, M, tuple(p), w=w, h=h, glazed=True, rot=(0, 0, rot))
        done.append("%s(%s%s)" % (e["to"], e["wall"],
                                  "*" if e["kind"] == "vent" else ""))
    return done


def cctv_heading():
    """当前场景那台 CCTV 看的方向，换算成 `cam_pano` 的 heading（度）。

    `cam_pano(heading=θ)` 是把默认朝向 +Y 绕 Z 转 θ，+Y 转到 (-sinθ, cosθ)。
    要让它指向 (dx, dy)，就是 θ = atan2(-dx, dy)。
    （跟 build_char.place() 里那条是同一个式子，那儿踩过写成 atan2(dx,dy)
      会得到关于 Y 轴镜像朝向的坑。）

    方向取相机的**局部 -Z**（Blender 相机的视线轴），不取 look_at ——
    builder 早就返回了，look_at 拿不到，而 -Z 是等价且现成的。
    """
    cam = bpy.context.scene.camera
    if cam is None:
        return 0.0
    fwd = cam.matrix_world.to_3x3() @ Vector((0.0, 0.0, -1.0))
    if abs(fwd.x) < 1e-9 and abs(fwd.y) < 1e-9:
        return 0.0                      # 正俯视，水平方向没意义
    return round(math.degrees(math.atan2(-fwd.x, fwd.y)), 2)


def shoot(name, preview=False, do_render=True):
    """建这个机位的场景 -> 换成全景相机 -> 渲一张。

    `do_render=False` 只把场景和相机架起来**不渲** —— 给 `export_room_fx.py`
    用（扫一遍屋里会亮的东西投影到画面像素）。同 `build_f5.shoot`
    和 `render_f2_eye.shoot` 已有的那个开关。"""
    info = SCENES[name]()
    vent = name in VENT_NAMES
    black_outside()
    # **摆门要在读朝向之前**：door_set 会往场景里加物体，但不动相机；
    # 顺序其实无所谓，放这儿是为了让日志里"摆了哪几扇"紧跟着房间名。
    placed = place_exits(name, EXITS.get(name, []))
    # **朝向要在换相机之前读** —— cam_pano 会把 scene.camera 换成自己那台。
    head = HEADING_OVERRIDE.get(name, cctv_heading())
    cctv_loc = list(bpy.context.scene.camera.location) \
        if bpy.context.scene.camera else [0.0, 0.0, 0.0]

    w, h = ((PANO_W // PREVIEW_DIV, PANO_H // PREVIEW_DIV) if preview
            else (PANO_W, PANO_H))
    # **曝光要在 setup() 之前读回来** —— builder 已经设好了，setup 会覆盖它。
    exp = float(bpy.context.scene.view_settings.exposure)
    sc = setup((w, h), samples=(PREVIEW_SAMPLES if preview else SAMPLES),
               engine="CYCLES",
               exposure=(exp if vent else EXPOSURE_ROOM))
    # 房间靠墙面互相反弹才有柔和的填充光；管子里是铁皮，多弹几次也没东西可弹。
    sc.cycles.max_bounces = 3 if vent else 4
    sc.render.resolution_x, sc.render.resolution_y = w, h

    eye = EYE_VENT if vent else EYE
    if vent:
        loc = (0.0, VENT_Y, eye)
    else:
        ax, ay, az = CAM_AT.get(name, (0.0, 0.0, 0.0))
        loc = (ax, ay, az + eye)
    cam_pano(loc=loc, hfov=HFOV, vfov=VFOV, res=(w, h), heading=head)
    bpy.context.view_layer.update()

    rel = "%s/%s" % (OUT_DIR, name)
    print("[b1pano] %-18s %s  站位 (%.2f, %.2f, %.2f)  眼高 %.2f  朝向 %+.2f°"
          "  曝光 %+.2f  %dx%d"
          % (name, "风管" if vent else "房间", loc[0], loc[1], loc[2], eye,
             head, exp if vent else EXPOSURE_ROOM, w, h))
    if placed:
        print("[b1pano]    出口 %d 个：%s" % (len(placed), " ".join(placed)))
    if do_render:
        render(rel + ("_preview" if preview else ""))
    return dict(id=name, vent=vent, eye=eye, heading=head,
                exposure=round(exp if vent else EXPOSURE_ROOM, 3),
                loc=[round(v, 3) for v in loc], cctv=[round(v, 3) for v in cctv_loc],
                pano=[w, h])


def build_all(only=None, preview=False):
    globals()["EXITS"] = load_exits()
    out = []
    for name in (only or ORDER):
        if name not in SCENES:
            print("[b1pano] !! 没有 %s 这个机位（有：%s）" % (name, ORDER))
            continue
        try:
            out.append(shoot(name, preview=preview))
        except Exception:
            import traceback
            traceback.print_exc()
            print("[b1pano] !! %s 挂了" % name)
    if not preview:
        p = os.path.join(_lib.RENDER, OUT_DIR, "_shots.json")
        os.makedirs(os.path.dirname(p), exist_ok=True)
        # **点名重渲几张时要合并，不能整份覆盖。**
        # `export_dream_meta.py` 是拿这份表里的 heading 去算门按钮位置的；
        # 只渲了 cam14/15 就把整份写掉的话，另外 13 个机位的 heading 直接消失，
        # 导出时全部退回 0 度 —— 而且不报错，只是门全跑到别处去了。
        keep = {}
        if os.path.exists(p):
            try:
                with open(p, encoding="utf-8") as f:
                    keep = {r["id"]: r for r in json.load(f)}
            except (ValueError, KeyError):
                print("[b1pano] 旧的 _shots.json 读不动，整份重写")
        keep.update({r["id"]: r for r in out})
        merged = [keep[k] for k in ORDER if k in keep]
        with open(p, "w", encoding="utf-8") as f:
            json.dump(merged, f, ensure_ascii=False, indent=1)
        print("[b1pano] -> %s（%d 条，本轮更新 %d 条）"
              % (p, len(merged), len(out)))
    print("[b1pano] 出了 %d / %d 张" % (len(out), len(only or ORDER)))
    return out


print("[build_b1_pano] 已载入。build_all() / build_all(['cam02_dining'], preview=True)")
