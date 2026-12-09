"""
build_vent.py —— 通风管道里的 4 个机位（art/render/cam/cam12..15_vent_*.png，1280x720）

跟 11 间房的监控**是同一套摄像头系统**，所以镜头、槽位、净空自检全部复用
build_cam 里的公共件（cctv / slot_of / clearance）—— 这样过完 post_cam 的
cctv() 之后，风管这 4 张跟房间那 11 张是同一台机器拍的。

## 4 个机位跟地图上的哪一段对上

art/svg/gen_map.py 的 VENT_CAMS 定了四个位置，指北针朝上：
    V1  cam12_vent_nw   服务走廊那道干管，西段
    V2  cam13_vent_ne   服务走廊那道干管，东段
    V3  cam14_vent_sw   中央带那道干管，西段
    V4  cam15_vent_se   中央带那道干管，东段

**四张必须一眼能分开** —— 都是铁皮方管，不给记号的话玩家根本不知道在看哪一段。
所以每一段各给一个：
    nw  右壁一个 T 形分岔（通往厨房的支管）+ 顶上格栅漏下一道光
    ne  尽头 90° 弯头左转 + 一盏带护罩的检修灯
    sw  **脚下**两个格栅，光从下往上打（跟 nw 的顶光正好反过来）
    se  尽头是往下的竖井（值班室那两个出风口），井底透上来应急灯的绿

## 管子多大

净空 1.05 x 0.92 m。**这是为了镜头，不是为了写实** —— 真的风管爬都爬不进去，
但机位一旦贴到 0.6m 以内，画面就只剩两片糊掉的铁皮。1.05 宽时侧壁离镜头
0.53m，配 18mm 广角刚好能看出"这是个方管"。
clearance() 的阈值也因此从 0.60 放宽到 0.28：管子里本来就贴着墙，
拿房间那套阈值来量会一直报警。

## 开口是**留出来的**，不是拿别的东西盖住的

分岔 / 弯头 / 竖井都要在管壁上开洞。这里的做法是 duct() 接一个 gaps 参数，
那一段墙**根本不画**（跟 build_office 的门洞、gen_map 的走廊开口一个路子）。
先画满再拿一块东西糊上去是行不通的：管子内壁全是掠射角，糊上去的那块
边缘一定露馅。

在 Blender 里跑（或走 headless.py）：
    D:/blender.exe -b --python art/script/headless.py -- vent
    D:/blender.exe -b --python art/script/headless.py -- vent cam12_vent_nw
"""

import importlib
import json
import math
import os
import random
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


# ================================================================ 尺寸表
DW = 1.05           # 管道净宽（X）
DH = 0.92           # 管道净高（Z），管底在 z=0
DT = 0.03           # 铁皮厚
RIB = 1.30          # 法兰接缝间距 —— 纵深感全靠它，别调太大
FOCAL = 18.0        # 比走廊那两张（15mm）收一点，不然方管会拉成喇叭

CAM_Z = 0.46        # 机位高度：管子正中
CAM_Y = -0.30       # 机位在管口稍微往外一点

RNG = random.Random(11)     # 定死，重跑要出一模一样的图


# ================================================================ 材质
def materials():
    M = mats_all()
    # 镀锌铁皮。**别用 mats_all 里的 steel**：那个太亮太干净，管子内壁常年积灰，
    # 粗糙度得拉高、金属度压下去，不然满屏都是高光条。
    # **metal 给低。** 第一版给到 0.65，配上 0.118 的暗底色直接渲出一片纯黑：
    # 金属几乎不漫反射，全靠反射环境，而管子里环境光本来就压到近零，
    # 于是"没有东西可反"= 什么都看不见。积了灰的镀锌板本来也更接近粗糙的
    # 电介质，不是镜面金属。
    # 2026-08-28：**再粗一档、再暗一档**（用户令）。
    # rough 0.66 -> 0.88：几乎没有成形的高光，只剩一层哑光的漫反射，
    # 这才是常年不擦的镀锌板。contrast 0.26 -> 0.62、scale 34 -> 19：
    # 脏斑变大变狠，从"均匀的磨砂"变成"一块一块的锈和积垢"。
    M["duct"] = mat_noise("mat_duct", (0.150, 0.156, 0.163), rough=0.88,
                          scale=19.0, contrast=0.62, metal=0.14)
    M["duct_rib"] = mat("mat_duct_rib", (0.196, 0.204, 0.214), rough=0.74,
                        metal=0.22)
    M["dust"] = mat_noise("mat_duct_dust", (0.098, 0.094, 0.088), rough=0.97,
                          scale=26.0, contrast=0.66)
    M["cable"] = mat("mat_cable", (0.030, 0.032, 0.035), rough=0.55)
    M["bulb"] = mat_emit("mat_lampbulb", (1.0, 0.86, 0.66), 14.0)
    return M


# ================================================================ 管子本体
def _spans(y0, y1, gaps):
    """把 [y0,y1] 按若干个 (a,b) 挖掉，返回还要画的几段。
    gaps 可以是单个 (a,b)，也可以是一串 —— cam14 的底板上有两个格栅。"""
    if not gaps:
        return [(y0, y1)]
    if isinstance(gaps[0], (int, float)):
        gaps = [gaps]
    out, cur = [], y0
    for a, b in sorted(gaps):
        if a > cur:
            out.append((cur, a))
        cur = max(cur, b)
    if cur < y1:
        out.append((cur, y1))
    return out


def gap_for(y, d, pad=0.035):
    """格栅要在管壁上开的洞。**不开洞的话光根本进不来** ——
    第一版就是栅条画在顶板里、面光源摆在顶板外面，整块板把光全挡了。"""
    return (y - d / 2 - pad, y + d / 2 + pad)


def duct(g, M, y0, y1, gaps=None, ribs=True, dust=True):
    """一段直管，沿 +Y 走，管底在 z=0。

    gaps: {"l"/"r"/"f"/"c": (ya, yb)} —— 那面墙在这一段**不画**，留给分岔 /
    竖井接上去。见文件头那段说明：开口要留出来，不能画完再盖。
    """
    gaps = gaps or {}
    cy = (y0 + y1) / 2.0

    for a, b in _spans(y0, y1, gaps.get("f")):
        box("d_f_%d" % int(a * 100), (DW / 2 + DT, (b - a) / 2, DT / 2),
            loc=(0, (a + b) / 2, -DT / 2), material=M["duct"], collection=g)
        if dust:
            box("d_dust_%d" % int(a * 100), (DW / 2 - 0.01, (b - a) / 2, 0.004),
                loc=(0, (a + b) / 2, 0.004), material=M["dust"], collection=g)
    for a, b in _spans(y0, y1, gaps.get("c")):
        box("d_c_%d" % int(a * 100), (DW / 2 + DT, (b - a) / 2, DT / 2),
            loc=(0, (a + b) / 2, DH + DT / 2), material=M["duct"], collection=g)
    for key, sx in (("l", -1), ("r", 1)):
        for a, b in _spans(y0, y1, gaps.get(key)):
            box("d_%s_%d" % (key, int(a * 100)),
                (DT / 2, (b - a) / 2, DH / 2 + DT),
                loc=(sx * (DW / 2 + DT / 2), (a + b) / 2, DH / 2),
                material=M["duct"], collection=g)

    if ribs:
        for i in range(1, int((y1 - y0) / RIB) + 1):
            _rib(g, M, y0 + i * RIB)
    return cy


def _rib(g, M, y):
    """法兰接缝：管子内壁凸出来一圈。四条边分开画，中间是空的。"""
    t, w = 0.035, 0.055
    tag = int(y * 100)
    box("rib_b_%d" % tag, (DW / 2, t / 2, w / 2), loc=(0, y, w / 2),
        material=M["duct_rib"], collection=g)
    box("rib_t_%d" % tag, (DW / 2, t / 2, w / 2), loc=(0, y, DH - w / 2),
        material=M["duct_rib"], collection=g)
    for sx in (-1, 1):
        box("rib_s_%d_%d" % (tag, sx + 2), (w / 2, t / 2, DH / 2),
            loc=(sx * (DW / 2 - w / 2), y, DH / 2),
            material=M["duct_rib"], collection=g)


def grille(g, M, gl, center, plane, w=0.62, d=0.46, bars=7, energy=90.0,
           color=None, spread=110.0, off=0.26):
    """格栅 + 从外面透进来的光。**光和栅条必须一起给** ——
    只有栅条没有光就是一块黑板；只有光没有栅条就没有那几道条形阴影，
    而"条形阴影落在对面管壁上"才是通风管道最好认的一件事。

    plane = "ceil"（在管顶，光从上往下）/ "floor"（在管底，光从下往上）。
    w 沿 X，d 沿 Y；栅条沿 Y 排。
    """
    x, y, z = center
    up = 1.0 if plane == "ceil" else -1.0
    tag = "%s%d" % (plane, int(y * 100))
    box("gr_fr_" + tag, (w / 2 + 0.03, d / 2 + 0.03, 0.008), loc=center,
        material=M["duct_rib"], collection=g)
    for i in range(bars):
        yy = y - d / 2 + (i + 0.5) * (d / float(bars))
        box("gr_bar_%s_%d" % (tag, i), (w / 2, d / (bars * 4.0), 0.012),
            loc=(x, yy, z), material=M["duct_rib"], collection=g)
    # 面光源默认朝 -Z；在下面就要翻过来朝上
    area("gr_lt_" + tag, (x, y, z + up * off),
         rot=(0.0 if up > 0 else 180.0, 0.0, 0.0), size=(w, d),
         energy=energy, color=color or P["led"], spread=spread,
         collection=gl)


def cables(g, M, y0, y1, sx=1, n=4):
    """一捆走线沿着管壁跑。管子里有线才像真的，也给侧壁加了纵向节奏。"""
    for i in range(n):
        cyl("cab%d" % i, r=0.016, h=(y1 - y0), rot=(90, 0, 0),
            loc=(sx * (DW / 2 - 0.05), (y0 + y1) / 2, DH - 0.09 - i * 0.036),
            material=M["cable"], collection=g, verts=8)
    for k in range(int((y1 - y0) / 2.2) + 1):
        box("cclip%d" % k, (0.02, 0.012, 0.09),
            loc=(sx * (DW / 2 - 0.035), y0 + k * 2.2, DH - 0.13),
            material=M["duct_rib"], collection=g)


def service_lamp(g, M, gl, loc, energy=26.0):
    """检修灯：小灯泡罩在铁丝笼里。管子里唯一的人造光源。"""
    x, y, z = loc
    box("lamp_base", (0.012, 0.030, 0.030), loc=(x, y, z),
        material=M["duct_rib"], collection=g)
    sphere("lamp_bulb", r=0.042, loc=(x + 0.07, y, z), material=M["bulb"],
           collection=g, segments=16, rings=8)
    for i in range(6):
        a = i * math.pi / 3.0
        cyl("lamp_cage%d" % i, r=0.004, h=0.11, rot=(0, 90, 0),
            loc=(x + 0.07, y + 0.052 * math.cos(a), z + 0.052 * math.sin(a)),
            material=M["duct_rib"], collection=g, verts=6)
    point("lamp_pt", (x + 0.11, y, z), energy=energy, color=(1.0, 0.84, 0.62),
          radius=0.05, collection=gl)


def cam_ir(gl, energy=26.0):
    """机位自带的红外补光。

    **去掉 HDRI 之后必须有这个。** 管子里唯一的自然采光渠道就是格栅，而一个
    格栅只照亮它正下方那一小块 —— 第一版把天光一撤，四张图直接掉到均值 1.5
    （近乎纯黑）。真的监控探头在这种地方本来也自带红外灯，所以这不是硬凑：
    近处提起来、远处自然掉进黑里，纵深反而比天光那版更好。

    颜色给几乎中性偏一点点冷 —— 红外补光出来的画面本来就接近单色，
    跟"傍晚天光的蓝"完全是两回事。
    """
    spot("cam_ir", loc=(0.0, CAM_Y - 0.06, CAM_Z), rot=(90, 0, 0),
         energy=energy, color=(0.88, 0.91, 0.96), angle=118.0, blend=0.92,
         radius=0.30, collection=gl)


def branch(g, M, gl, y, sx=1, out=1.10, glow=95.0,
           color=(0.78, 0.86, 1.00)):
    """侧向支管：从主管的某一面接出去一小节，尽头给点光。

    只做到"看得出通向别处"为止，不建整条支管 —— 镜头里它只占十几个像素宽。
    """
    hw = 0.45                        # 支管沿 Y 的半宽（要跟 duct 的 gap 对上）
    x0 = DW / 2 + DT
    for sz, z in ((0, -DT / 2), (1, DH + DT / 2)):
        box("br_%d_%d" % (int(y * 100), sz), (out / 2, hw, DT / 2),
            loc=(sx * (x0 + out / 2), y, z), material=M["duct"], collection=g)
    for sy in (-1, 1):
        box("br_s_%d_%d" % (int(y * 100), sy + 2), (out / 2, DT / 2, DH / 2),
            loc=(sx * (x0 + out / 2), y + sy * hw, DH / 2),
            material=M["duct"], collection=g)
    box("br_end_%d" % int(y * 100), (DT / 2, hw, DH / 2),
        loc=(sx * (x0 + out), y, DH / 2), material=M["duct"], collection=g)
    for sy in (-1, 1):               # 洞口两侧的包边，开口才不像塌了
        box("br_jamb_%d_%d" % (int(y * 100), sy + 2), (0.05, 0.022, DH / 2),
            loc=(sx * (DW / 2 - 0.05), y + sy * hw, DH / 2),
            material=M["duct_rib"], collection=g)
    area("br_glow_%d" % int(y * 100), (sx * (x0 + out - 0.06), y, DH * 0.55),
         rot=(0, sx * 90, 0), size=(DH * 0.8, hw * 1.6), energy=glow,
         color=color, spread=120.0, collection=gl)
    return (y - hw, y + hw)


# ================================================================ 4 个机位
def _fin(name, slots3d, exposure=0.10, samples=96):
    """收尾。跟 build_cam.finish 同一件事，但有两处**故意不一样**：

      · clearance 阈值 0.28 —— 管子里本来就贴着墙，0.60 会一直报警。

      · **不挂 HDRI。** 房间那 11 张用的是 modern_evening_street（傍晚街景），
        那是天光；管子在吊顶里，**一丝自然光都不该有**（2026-08-28 用户令）。
        这里换成一个近乎全黑的中性环境光，只留 0.05 强度当兜底 ——
        全关成 0 的话格栅照不到的面会是纯黑的洞，纵深就没了。
        剩下的光全部来自场景自己：机位的红外补光（cam_ir）、格栅、检修灯、
        竖井底下那点应急绿。
    """
    setup("cam", samples=samples, engine="EEVEE", exposure=exposure)
    world((0.022, 0.023, 0.026), 0.55)
    bpy.context.view_layer.update()
    blocked = build_cam.clearance(0.28)
    return dict(id=name, slots=[build_cam.slot_of(p) for p in slots3d],
                slots3d=[list(p) for p in slots3d],
                cam=list(bpy.context.scene.camera.location),
                blocked=blocked)


def cam12_vent_nw():
    """服务走廊干管 西段 —— 右壁一个 T 形分岔 + 顶上格栅漏下一道光。"""
    reset()
    M = materials()
    g, gl = group("room"), group("lights")
    GY, GD = 6.9, 0.50
    # 顶板要**开洞**，不然格栅外面那盏灯整个被顶板挡住（第一版就是这么全黑的）
    duct(g, M, -0.8, 9.5, gaps={"r": (3.55, 4.45), "c": gap_for(GY, GD)})
    branch(g, M, gl, 4.0, sx=1)
    # 顶上的格栅：一道光斜着打在管底，条形阴影是这张图的主角
    grille(g, M, gl, (0.0, GY, DH + 0.012), "ceil", w=0.66, d=GD, bars=8,
           energy=290.0)
    cables(g, M, 0.2, 9.4, sx=-1, n=3)
    cam_ir(gl)
    build_cam.cctv((0.0, CAM_Y, CAM_Z), (0.02, 6.5, CAM_Z * 0.92), focal=FOCAL)
    return _fin("cam12_vent_nw", [(0.0, 2.6, 0.0), (0.0, 6.8, 0.0)])


def cam13_vent_ne():
    """服务走廊干管 东段 —— 尽头 90° 弯头左转，弯里一盏检修灯。"""
    reset()
    M = materials()
    g, gl = group("room"), group("lights")
    ELB = 7.0                        # 弯头中心
    hw = DW / 2 + DT
    duct(g, M, -0.8, ELB + hw, gaps={"l": (ELB - hw, ELB + hw)})
    # 主管到此为止：尽头封板
    box("el_back", (DW / 2 + DT, DT / 2, DH / 2 + DT),
        loc=(0, ELB + hw + DT / 2, DH / 2), material=M["duct"], collection=g)
    # 弯头之后：一段横着往 -X 的管子
    out = 3.0
    for z in (-DT / 2, DH + DT / 2):
        box("el_h%d" % int(z * 100), (out / 2, hw, DT / 2),
            loc=(-(hw + out / 2), ELB, z), material=M["duct"], collection=g)
    for sy in (-1, 1):
        box("el_s%d" % (sy + 2), (out / 2, DT / 2, DH / 2 + DT),
            loc=(-(hw + out / 2), ELB + sy * hw, DH / 2), material=M["duct"],
            collection=g)
    box("el_end", (DT / 2, hw, DH / 2), loc=(-(hw + out), ELB, DH / 2),
        material=M["duct"], collection=g)

    service_lamp(g, M, gl, (-(DW / 2 - 0.02), 6.15, DH - 0.17), energy=70.0)
    # 弯道深处补一点冷光，让转角后面不是死黑
    area("el_glow", (-(hw + out - 0.08), ELB, DH * 0.6), rot=(0, -90, 0),
         size=(DH * 0.8, DW * 0.9), energy=64.0, color=(0.72, 0.82, 1.00),
         spread=140.0, collection=gl)
    cables(g, M, 0.2, 6.6, sx=1, n=4)

    cam_ir(gl)
    build_cam.cctv((0.0, CAM_Y, CAM_Z), (-0.12, 6.4, CAM_Z * 0.95),
                   focal=FOCAL)
    return _fin("cam13_vent_ne", [(0.0, 2.4, 0.0), (0.0, 5.6, 0.0)])


def cam14_vent_sw():
    """中央带干管 西段 —— **脚下**两个格栅，光从下往上打。
    跟 nw 的顶光正好反过来，这是两张一眼能分开的原因。"""
    reset()
    M = materials()
    g, gl = group("room"), group("lights")
    GD = 0.46
    # 底板开两个洞 —— _spans 支持一面墙上开多个
    duct(g, M, -0.8, 10.5,
         gaps={"f": [gap_for(3.4, GD), gap_for(8.2, GD)]})
    grille(g, M, gl, (0.0, 3.4, -0.012), "floor", w=0.60, d=GD, bars=7,
           energy=230.0, color=(1.00, 0.80, 0.52))
    grille(g, M, gl, (0.0, 8.2, -0.012), "floor", w=0.60, d=GD, bars=7,
           energy=125.0, color=(1.00, 0.78, 0.48))
    cables(g, M, 0.2, 10.4, sx=1, n=5)
    # 远端封死不给光：这一段的看点是脚下那两块亮斑
    box("far_cap", (DW / 2 + DT, DT / 2, DH / 2 + DT),
        loc=(0, 10.5, DH / 2), material=M["duct"], collection=g)
    cam_ir(gl)
    build_cam.cctv((0.0, CAM_Y, CAM_Z), (0.0, 6.4, CAM_Z * 0.72), focal=FOCAL)
    return _fin("cam14_vent_sw", [(0.0, 3.4, 0.0), (0.0, 8.2, 0.0)],
                exposure=0.28)


def cam15_vent_se():
    """中央带干管 东段 —— 尽头是往下的竖井（值班室那两个出风口），
    井底透上来应急灯的绿。四张里唯一带绿的，也是玩家最该盯的一张。"""
    reset()
    M = materials()
    g, gl = group("room"), group("lights")
    SH0, SH1 = 6.30, 7.40            # 竖井在主管上的开口范围
    DROP = 2.2
    duct(g, M, -0.8, SH1, gaps={"f": (SH0, SH1)})
    box("sh_back", (DW / 2 + DT, DT / 2, DH / 2 + DT),
        loc=(0, SH1 + DT / 2, DH / 2), material=M["duct"], collection=g)
    # 竖井四壁
    for sx in (-1, 1):
        box("sh_w%d" % (sx + 2), (DT / 2, (SH1 - SH0) / 2, DROP / 2),
            loc=(sx * (DW / 2 + DT / 2), (SH0 + SH1) / 2, -DROP / 2),
            material=M["duct"], collection=g)
    for sy in (SH0, SH1):
        box("sh_e%d" % int(sy * 100), (DW / 2 + DT, DT / 2, DROP / 2),
            loc=(0, sy, -DROP / 2), material=M["duct"], collection=g)
    box("sh_lip", (DW / 2, 0.028, 0.028), loc=(0, SH0, 0.028),
        material=M["duct_rib"], collection=g)
    box("sh_floor", (DW / 2 + DT, (SH1 - SH0) / 2, DT / 2),
        loc=(0, (SH0 + SH1) / 2, -DROP - DT / 2), material=M["duct"],
        collection=g)
    area("sh_glow", (0.0, (SH0 + SH1) / 2, -DROP + 0.25), rot=(180, 0, 0),
         size=(DW * 0.9, (SH1 - SH0) * 0.9), energy=115.0, color=P["exit"],
         spread=150.0, collection=gl)

    service_lamp(g, M, gl, (-(DW / 2 - 0.02), 2.9, DH - 0.17), energy=46.0)
    cables(g, M, 0.2, 6.1, sx=-1, n=3)
    cam_ir(gl)
    build_cam.cctv((0.0, CAM_Y, CAM_Z), (0.0, 5.4, CAM_Z * 0.42), focal=FOCAL)
    return _fin("cam15_vent_se", [(0.0, 2.2, 0.0), (0.0, 5.2, 0.0)],
                exposure=0.22)


# ================================================================ 驱动
# ================================================================ 梦里多出来的两段
# 用户令 2026-09-05：「通风管加两个点位在 cam 1 和 3 的上面的位置」。
#
# **只进梦，不进监控。** 这两段挂在 `DREAM_VENTS` 里，不进 `VENTS`/`ORDER` ——
# 后两者是**监控系统**的机位表，`build_char`、`build_monitor`、平板上的
# 机位格子、`global.gd` 的夜间难度全照它走。往里塞两条会平白多出两路
# CCTV，那不是用户要的（他要的是"梦里能爬到的地方多两个"）。
#
# 讲得通：管子是这栋楼本来就有的，摄像头只装了四段。梦里你是在管子里爬，
# 爬到哪儿跟哪儿装没装摄像头没关系。
#
# 位置：图上顶部干管（`gen_map.VY_TOP`，01/03 两间屋的上方吊顶）。那条管子
# 在平面图上**早就画着**（`gen_map.VENTS` 的第一条外环），这次只是给它
# 配上两个能站人的点。

def cam16_vent_n_stage():
    """顶部干管 报告厅上方 —— 脚下一块格栅正对讲台，冷白的光从下面漏上来；
    右壁一个支管接去外环的西转角。

    跟另外五段的一眼之别：**光从脚下来，而且是冷白的**。
    14 段也是脚下来光，但那两块是暖橙（走廊的应急灯）；这一块底下是讲台
    上方那条冷白 LED —— 同一类机位，靠色温分开。
    """
    reset()
    M = materials()
    g, gl = group("room"), group("lights")
    GD = 0.50
    duct(g, M, -0.8, 9.0, gaps={"f": gap_for(4.6, GD), "r": (6.55, 7.45)})
    grille(g, M, gl, (0.0, 4.6, -0.012), "floor", w=0.62, d=GD, bars=8,
           energy=310.0, color=(0.88, 0.94, 1.00))
    branch(g, M, gl, 7.0, sx=1, out=1.10, glow=70.0)
    cables(g, M, 0.2, 8.9, sx=-1, n=4)
    # 尽头封死：这一段的看点是脚下那块冷白，远处不该再有第二个光源抢戏
    box("n_cap", (DW / 2 + DT, DT / 2, DH / 2 + DT),
        loc=(0, 9.0, DH / 2), material=M["duct"], collection=g)
    cam_ir(gl)
    build_cam.cctv((0.0, CAM_Y, CAM_Z), (0.0, 6.4, CAM_Z * 0.80), focal=FOCAL)
    return _fin("cam16_vent_n_stage", [(0.0, 2.8, 0.0), (0.0, 6.4, 0.0)],
                exposure=0.24)


def cam17_vent_n_party():
    """顶部干管 活动室上方 —— 脚下两块格栅，前一块底下是那串彩灯（粉紫），
    后一块是走廊的冷蓝；左壁一个支管接去外环的东转角。

    这是六段里**唯一有颜色**的一段（15 段有绿，但那是井底一团、不是脚下）。
    活动室天花板上挂着一串彩灯（`build_cam.cam03_party`），从格栅漏上来
    正好把管底染成粉紫 —— 一眼就知道"我在活动室头顶上"。
    """
    reset()
    M = materials()
    g, gl = group("room"), group("lights")
    GD = 0.46
    duct(g, M, -0.8, 9.6,
         gaps={"f": [gap_for(3.2, GD), gap_for(7.4, GD)], "l": (5.05, 5.95)})
    grille(g, M, gl, (0.0, 3.2, -0.012), "floor", w=0.60, d=GD, bars=7,
           energy=240.0, color=(1.00, 0.56, 0.82))
    grille(g, M, gl, (0.0, 7.4, -0.012), "floor", w=0.60, d=GD, bars=7,
           energy=140.0, color=(0.62, 0.72, 1.00))
    branch(g, M, gl, 5.5, sx=-1, out=1.10, glow=64.0,
           color=(1.00, 0.78, 0.90))
    cables(g, M, 0.2, 9.5, sx=1, n=3)
    box("n_cap", (DW / 2 + DT, DT / 2, DH / 2 + DT),
        loc=(0, 9.6, DH / 2), material=M["duct"], collection=g)
    cam_ir(gl)
    build_cam.cctv((0.0, CAM_Y, CAM_Z), (0.0, 6.4, CAM_Z * 0.85), focal=FOCAL)
    return _fin("cam17_vent_n_party", [(0.0, 3.2, 0.0), (0.0, 7.4, 0.0)],
                exposure=0.20)


## **梦专用**的那两段（见上面那段说明）。跟 VENTS 分开放。
DREAM_VENTS = {
    "cam16_vent_n_stage": cam16_vent_n_stage,
    "cam17_vent_n_party": cam17_vent_n_party,
}
DREAM_ORDER = ["cam16_vent_n_stage", "cam17_vent_n_party"]


VENTS = {
    "cam12_vent_nw": cam12_vent_nw,
    "cam13_vent_ne": cam13_vent_ne,
    "cam14_vent_sw": cam14_vent_sw,
    "cam15_vent_se": cam15_vent_se,
}
ORDER = ["cam12_vent_nw", "cam13_vent_ne", "cam14_vent_sw", "cam15_vent_se"]


def build_one(name, do_render=True, do_save=True):
    info = VENTS[name]()
    if do_render:
        render("cam/" + name)
    if do_save:
        save_blend("cam/" + name)
    print("[vent] %s blocked=%s" % (name, info["blocked"]))
    return info


def build_all(do_render=True, do_save=True, only=None):
    out = []
    for name in (only or ORDER):
        try:
            out.append(build_one(name, do_render, do_save))
        except Exception:
            import traceback
            traceback.print_exc()
            print("[vent] !! %s 失败" % name)
    p = os.path.join(_lib.RENDER, "cam", "_slots_vent.json")
    os.makedirs(os.path.dirname(p), exist_ok=True)
    with open(p, "w", encoding="utf-8") as f:
        json.dump(out, f, ensure_ascii=False, indent=1)
    print("[vent] 槽位 ->", p)
    return out


print("[build_vent] 已载入。build_one('cam12_vent_nw') / build_all()")
