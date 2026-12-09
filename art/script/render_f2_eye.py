"""
render_f2_eye.py —— 2F 每间屋一张**人眼高度的水平 360° 全景**

    D:/blender.exe -b --python art/script/headless.py -- f2eye
    D:/blender.exe -b --python art/script/headless.py -- f2eye mgr corw

出到 `art/render/f2_eye/<id>.png`（2880x960），外加一张 `<id>_doors.png`
把每扇门的位置标出来，方便一眼确认"全都拍进去了"。

## 为什么必须是全景

要求是「人的高度平视 + 拍摄角度包括**全部的门，包括人身后的**」。
普通透视相机做不到 —— 再广角也看不见身后。等距柱状全景横向 360°，
站在屋子中间转一圈的所有东西都在一张图里，身后的门自然也在。

    hfov = 360  ->  横向整整一圈
    vfov = 120  ->  上下各 60 度，1.62 m 眼高在 3.2 m 层高的屋里
                    够看到脚下地面和头顶天花
    2880x960 = 3:1，正好 360:120，**每度 8 像素**，不拉伸

**latitude 上下对称 = 地平线在画面正中**，这就是"平视"：相机一点俯仰都没有。

## 眼高为什么是 1.62

成年人平均眼高。**不是身高** —— 拿 1.75 当眼高的话镜头会架在头顶上方，
门框上沿、吊牌、天花的关系全都不对。B1 那批的 `PERSON_M = 1.78` 是身高，
别混用。

## 门可见性自检

全景保证每扇门都**在画面里**，但不保证**看得见** —— 中间可能杵着一排柜子。
所以每扇门都从相机往门心打一条射线，比一比：先撞到的东西比门远（或者压根
没撞到）才算真看得见。挡住的会打印出来，并在标注图上标红。
"""

import importlib
import math
import os
import sys

sys.path.insert(0, r"D:/godot/project/exp/art/script")
import _lib
importlib.reload(_lib)
from _lib import *          # noqa: F403

import build_f2
importlib.reload(build_f2)
import floor2f_geom as G    # noqa: E402
importlib.reload(G)

EYE = 1.62                  # 眼高（米）—— 是眼高不是身高
PANO_W, PANO_H = 2880, 960  # 3:1 = 360:120 度，每度 8 px
HFOV, VFOV = 360.0, 120.0
SAMPLES = 64
DOOR_Z = 1.05               # 门心高度，射线打这儿


def door_points(rid):
    """这间屋每扇门的**世界坐标**（房间以自身中心为原点建的）。"""
    W, D, _H = build_f2.room_box(rid)
    out = []
    for d in build_f2.doors_of(rid):
        wall, at = d["wall"], d["at"]
        if wall == "N":
            p = (at, D / 2.0, DOOR_Z)
        elif wall == "S":
            p = (at, -D / 2.0, DOOR_Z)
        elif wall == "W":
            p = (-W / 2.0, at, DOOR_Z)
        else:                       # E
            p = (W / 2.0, at, DOOR_Z)
        out.append(dict(other=d["other"], wall=wall, w=d["w"], p=p))
    return out


## 看图相机的参数，**必须跟 floor2_player.gd 对得上**。
## 它俩决定了"一扇门究竟能不能被完整取景"：
##     相机可转 ±(180 - FOV/2 - PAD)，视野半宽 FOV/2，
##     所以画面最外沿能够到 ±(180 - PAD)。
CAM_FOV = 78.0
CAM_PAD = 2.0
## 门必须整扇落在这个角度以内，否则怎么转都拼不全。
REACH = 180.0 - CAM_PAD
## 挑接缝位置时每扇门两侧额外让出的安全角。
DOOR_MARGIN = 6.0


def door_bearings(rid):
    """每扇门相对房间中心的方位角和角宽（度）。

    0 = 正前方（+Y，平面图的北），向右为正 —— 跟
    `project_px_pano` 里的 `lon = atan2(d.x, d.y)` 同一套。
    """
    out = []
    for d in door_points(rid):
        px, py, _pz = d["p"]
        yaw = math.degrees(math.atan2(px, py))
        dist = math.hypot(px, py)
        half = math.degrees(math.atan2(d["w"] / 2.0, max(dist, 0.3)))
        out.append(dict(other=d["other"], yaw=yaw, half=half, dist=dist))
    return out


## 每间屋全景的**朝向锁**（2026-09-03）。key = 房间 id，值 = 传给 cam_pano 的 heading。
##
## ## 为什么要锁，不让 best_heading 自己算
##
## 下面那套「找最大空白、把接缝放正中」的算法**不稳定**：房间基本是方的，
## 门开在墙中间，于是最大空白经常有两段一样大、互为镜像的（hub 实测
## 111.80° vs 111.70°，只差 0.1°）。而且有几扇门的世界方位正好落在 0° / 180°
## 上，浮点上是 -0.03 还是 +0.03 全看当轮几何怎么算 —— 这一点点噪声就足以
## 让 `gap > best_gap` 选中另一段，heading 当场变成**相反数**。
##
## 2026-09-02 给 2F 全部门加门扇之后就中招了：lobby / hub / corw / fix /
## offe / core 六间屋的 heading 全部取反，全景图整体转了个向。门宽、门的世界
## 方位、渲染脚本本身**一个都没变**，纯粹是并列被噪声打破 —— 表现是玩家看到
## 「图像偏了」，而 floor2.tscn 里 25 个走位箭头还钉在老位置上，全部对不上门。
##
## 镜像的那两段空白**一样好**（接缝都落在没有门的墙上），所以锁哪一个都不影响
## 「门不会被接缝切开」这个目标 —— 锁的意义只是**别再自己变**。这里锁的是
## 2026-08-31 那一版的值，也就是 floor2.tscn 里箭头坐标对应的那一版。
##
## 什么时候该改这张表：只有**真的移动了门或墙**、导致某扇门离接缝太近
## （export_f2_meta.py 会报「不在 ±178° 内」）时，才把对应那间的值删掉，
## 让 best_heading 重算一个，然后**必须**重跑：
##
##     python art/script/export_f2_meta.py       # 更新 2d/f2/doors.json
##     python art/script/gen_f2_arrows.py --write  # 箭头跟着挪
##
## 少跑后面两步，箭头就会飘在墙上 —— 画面不报错，只是点不到门。
HEADING_LOCK = {
    "lobby": -136.61, "hub": -103.97, "rest": 0.0,
    "offw": 123.12, "mgr": -132.60, "corw": 1.39,
    "stw": 58.57, "fix": 133.08, "offe": -135.80,
    "core": -1.35, "ste": -58.57,
}


def best_heading(rid):
    """挑一个相机朝向，**让接缝落在没有门的那段墙上**。

    ## 为什么要这么干

    等距柱状全景的左右两条边是同一个地方（正后方）。看图的相机
    **不循环**（用户令），转到两头就停，所以正后方那一小条永远拼不起来。
    门要是正好在那儿，就被切成两半、怎么转都看不全。

    实测有 5 间屋中招（lobby / hub / mgr / fix / offe）—— 因为房间是方的、
    门开在墙中间，正对面那扇就恰好是 180 度。不是巧合，是必然。

    ## 怎么挑

    把每扇门占的角度区间（方位角 ± 角宽 ± 安全角）在圆上合并，
    找**最大的一段空白**，把接缝放在它正中间。只有一扇门的屋子
    （rest / stw / ste）空白最大，怎么放都行；四扇门的 hub 只剩四个
    90 度的缝，就卡在其中一个的中间。

    返回的 heading 直接传给 `cam_pano(heading=...)`。
    """
    # 锁住的就直接用，别再算（理由见 HEADING_LOCK 上面那段）
    if rid in HEADING_LOCK:
        return HEADING_LOCK[rid]
    ds = door_bearings(rid)
    if not ds:
        return 0.0
    arcs = []
    for d in ds:
        w = d["half"] + DOOR_MARGIN
        arcs.append((d["yaw"] - w, d["yaw"] + w))
    # 在圆上合并：把每段归一到 [0,360)，跨 0 的拆成两段
    seg = []
    for a, b in arcs:
        a, b = a % 360.0, b % 360.0
        if a <= b:
            seg.append((a, b))
        else:
            seg.append((a, 360.0))
            seg.append((0.0, b))
    seg.sort()
    merged = []
    for a, b in seg:
        if merged and a <= merged[-1][1] + 1e-9:
            merged[-1] = (merged[-1][0], max(merged[-1][1], b))
        else:
            merged.append((a, b))
    # 相邻两段之间的空白（环形）
    best_gap, best_mid = -1.0, 0.0
    for i in range(len(merged)):
        end = merged[i][1]
        start = merged[(i + 1) % len(merged)][0]
        gap = (start - end) % 360.0
        if len(merged) == 1:
            gap = 360.0 - (merged[0][1] - merged[0][0])
        if gap > best_gap:
            best_gap, best_mid = gap, (end + gap / 2.0) % 360.0
    # ## 符号是实测出来的，不是推出来的
    #
    # 实测：**图上角度 = 世界方位 + heading**（都归一到 ±180）。
    # 接缝在图上的 ±180，所以它对应的世界方位是 180 - heading。
    # 想把接缝放到世界方位 best_mid，就是 **heading = 180 - best_mid**。
    #
    # 第一版写反了（写成 best_mid - 180）。没出事是运气：算出来的角度
    # 虽然不是最优，11 间屋的 25 扇门**碰巧都还在相机够得到的范围内**
    # （最紧那扇占 153.5°，够得到 178°）。换一批房间就不一定了。
    h = (180.0 - best_mid + 180.0) % 360.0 - 180.0
    return round(h, 2)


## 撞到这些前缀 = **门组件本身**（门扇 / 门框 / 玻璃隔断 / 门槛），
## 不算"被挡住"。第一版没分这一层，六扇关着的门全被判成被家具遮了 ——
## 其实射线只是打在门板上，那扇门在画面里好端端地看得见，只是关着。
## 三个建模模块给门组件的命名都是 `dr_<邻居id>...`，所以认这个前缀就够。
DOOR_PREFIX = "dr_"


def visible(cam_loc, target):
    """门在画面里**看得见**吗。返回 (看得见, 到门心距离, 挡住它的物体, 命中距离)。

    判据分三档：
      · 射线什么都没撞到，或者撞到的东西比门远  -> 看得见（门洞是通的）
      · 撞到的是门组件本身（DOOR_PREFIX）      -> 看得见，**门关着**
      · 撞到别的东西                            -> 真被挡住了

    容差 0.12 m —— 门洞里往往补了一段"邻室"闷盒（三个建模模块都补了，
    不补的话洞里透出 HDRI 夜空），射线正好会打在那段盒子的墙面上，
    距离跟门心差几厘米。不给容差的话每扇门都会被误判成"被挡住"。
    """
    import mathutils
    d = mathutils.Vector(target) - mathutils.Vector(cam_loc)
    dist = d.length
    d.normalize()
    deps = bpy.context.evaluated_depsgraph_get()
    hit, loc, _n, _i, obj, _m = bpy.context.scene.ray_cast(
        deps, mathutils.Vector(cam_loc), d)
    if not hit:
        return True, dist, None, dist
    hd = (loc - mathutils.Vector(cam_loc)).length
    if hd >= dist - 0.12:
        return True, dist, None, hd
    if obj.name.startswith(DOOR_PREFIX):
        return True, dist, "closed:" + obj.name, hd
    return False, dist, obj.name, hd


def shoot(rid, do_render=True):
    """`do_render=False` 只重算门的可见性和画面坐标，**不重渲**。

    判据改了之后要复核 11 间，重渲一遍 Cycles 全景得 25 分钟；
    建屋 + 打射线只要几秒，图本身又没变，没必要重渲。
    """
    if rid not in build_f2.ROOMS:
        print("[f2eye] !! 没有 %s 这间屋" % rid)
        return None
    build_f2.ROOMS[rid]()                    # 照常把屋子建出来

    sc = bpy.context.scene
    sc.render.resolution_x, sc.render.resolution_y = PANO_W, PANO_H
    sc.cycles.samples = SAMPLES
    # **全景只有 Cycles 支持**（EEVEE 没有 equirectangular），
    # cam_pano 里已经把 engine 切过去了。
    head = best_heading(rid)
    cam = cam_pano(loc=(0.0, 0.0, EYE), hfov=HFOV, vfov=VFOV,
                   res=(PANO_W, PANO_H), heading=head)
    bpy.context.view_layer.update()

    W, D, H = build_f2.room_box(rid)
    print("[f2eye] %-6s %-14s %.2f x %.2f x %.2f m   眼高 %.2f   朝向 %+.1f°" %
          (rid, G.ROOMS[rid][4], W, D, H, EYE, head))

    marks = []
    for d in door_points(rid):
        ok, dist, blocker, hd = visible((0.0, 0.0, EYE), d["p"])
        px, py, _ = project_px_pano(d["p"], cam=cam)
        shut = bool(blocker and blocker.startswith("closed:"))
        # 这扇门在**渲染后的图里**占哪一段角度，离接缝多远。
        # 离得太近 = 相机转到头也拼不起来，必须报出来。
        ryaw = (px / PANO_W - 0.5) * HFOV
        rhalf = math.degrees(math.atan2(d["w"] / 2.0, max(dist, 0.3)))
        # 这扇门占到多少度，距离相机能够到的最外沿还差多少。
        # **这才是真判据** —— 不是"离接缝多远"，而是"转到头能不能整扇取到"。
        clear = REACH - (abs(ryaw) + rhalf)
        marks.append(dict(x=px, y=py, ok=ok, shut=shut, other=d["other"],
                          wall=d["wall"], w=d["w"], dist=dist,
                          yaw=round(ryaw, 1), half=round(rhalf, 1),
                          seam_clear=round(clear, 1)))
        note = ("看得见（门关着）" if shut else "看得见") if ok else \
            "!! 被 %s 挡住(%.2f m)" % (blocker, hd)
        if clear < 0.0:
            note += "  !! 超出相机能够到的范围 %.1f°，拼不全" % (-clear)
        elif 2.0 * rhalf > CAM_FOV:
            note += "  !! 门宽 %.0f° 超过视野 %.0f°，一眼装不下" % (2 * rhalf, CAM_FOV)
        print("        门 -> %-6s %s墙 方位%+7.1f°±%.0f°  余量%6.1f°  "
              "x=%5.0f  %s"
              % (d["other"], d["wall"], ryaw, rhalf, clear, px, note))

    if do_render:
        render("f2_eye/" + rid)
    # heading 要存下来：Godot 那边要拿它把"世界方位"换算成"图上角度"
    # （floor2_player.look_at_yaw）。不存的话每间屋的零度在哪就成了谜。
    return dict(id=rid, heading=head, marks=marks, size=(PANO_W, PANO_H))


def build_all(only=None, do_render=True):
    out = []
    for rid in (only or build_f2.ORDER):
        if rid not in build_f2.ROOMS:
            continue
        try:
            r = shoot(rid, do_render=do_render)
            if r:
                out.append(r)
        except Exception as e:                       # noqa: BLE001
            import traceback
            traceback.print_exc()
            print("[f2eye] !! %s 失败: %s" % (rid, e))
    # 门的画面坐标存下来，给后面画标注图用（Blender 里没有 PIL）
    import json
    p = os.path.join(_lib.RENDER, "f2_eye", "_doors.json")
    os.makedirs(os.path.dirname(p), exist_ok=True)
    old = []
    if os.path.exists(p):
        try:
            old = [r for r in json.load(open(p, encoding="utf-8"))
                   if r["id"] not in {o["id"] for o in out}]
        except Exception:                            # noqa: BLE001
            old = []
    with open(p, "w", encoding="utf-8") as f:
        json.dump(old + out, f, ensure_ascii=False, indent=1)
    print("[f2eye] 门坐标 -> %s（本轮 %d 间）" % (p, len(out)))
    return out


print("[render_f2_eye] 已载入。build_all() / shoot('mgr')")
