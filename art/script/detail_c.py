"""detail_c.py —— 细节层：cam06/cam08 东西走廊 + cam07/cam09 东西楼梯厅


## 这个文件是干什么的

2026-08-29 用户令：「给 11 个监控房间加细节、纹理优化，**但不要改变大致
布局**」。于是划了一条线：

    build_cam.py   = 布局。房间尺寸、相机位、角色槽位、灯带节奏、大件家具。
    detail_*.py    = 细节。插座、告示板、烟感、喷淋、踢脚线、地上的纸……

build_cam.py 每间屋在 three_light() 之前会调一次
`detail("<房间名>", g, gl, M, W=..., D=..., H=...)`，转发到本文件 HOOKS
里的同名函数。想回到没细节的版本，把 build_cam.DETAIL_MODULES 清空即可。

## 硬约束（会真的影响玩法，不是美术洁癖）

build_char.py 是拿 `build_cam.ROOMS[name]()` **重建同一个场景**、再把角色
摆进去渲的（build_char.SCENES）。所以往房间里加东西 = 真的可能把角色埋进
柜子里、或者挡在角色和摄像头之间。加完必须跑回归：

    D:/blender.exe -b --python art/script/_slotguard.py -- c \
        cam06_west_hall cam08_east_hall cam07_west_corner cam09_east_corner
    python art/script/_slotguard.py baseline c

判据是「没有哪个槽位比 baseline 更糟」。


## 这四间屋子的可用空间是算出来的，不是拍脑袋

### 走廊 (W=3.6 D=20 H=3.2，相机 (s*-0.75, -9.35, 2.82) f=15)

1) **天花板是白送的**。顶面 z=3.2 高过相机 2.82，相机往下看的射线永远
   碰不到；角色净空只到脚上 2.1 米。所以顶上挂多少东西都不可能挡角色，
   也不可能被 _slotguard 判成占位。20 米长廊里一串等间距的烟感/喷淋
   会沿纵深收敛成一条点线 —— 这是本文件性价比最高的一笔。

2) **木饰面墙的下半截大部分是看不见的**。build_cam 的 door_set() 是
   「宽度沿 X」建的，四扇门其实是**垂直于木墙、伸进走廊 0.6 米**的板子
   （这是 build_cam 的既有形态，本文件不许改）。从 (x=-0.75) 的相机看
   过去，每块门板都在它后面投下一条很长的遮挡锥。解一元一次不等式
   （射线在 y=门位 处的 x 是否落进门板的 [-2.135, -1.185]）得到：

       贴墙面 (x=s*-1.729) 只有 y ∈ [-9.4, -6.5] 和 (-2.9, -2.3) 看得见
       凸出 0.4 米处 (x=s*-1.3) 还能多看到 y ∈ (-5.4, -2.3)

   所以海报/告示板这种**贴平**的东西只值得放在近端那 3 米（Z1），
   凸出来的柜子、灭火器箱、扫把可以往里放到 6 米（Z2）。
   z>2.3 高过门头，那一条通长的带子全程可见 —— 应急照明、钟挂那儿。

3) 走廊净宽 3.6，角色走中轴线，所以**东西全部贴两侧墙**，
   |x| > 1.1 的地方才准放落地物件。

### 楼梯厅 (W=8 D=8 H=4.6，相机 (s*3.4, -3.5, 4.1) f=18)

1) **踏面防滑条不能做成贴上去的小方条**。角色槽位 1 就站在梯段正中
   (s*-1.9, -0.9)，任何压在踏面上的**新物体**都会被 _slotguard 判成
   新增占位。所以改成 `_paint_nosing()`：直接在已有的踏步网格上
   bisect 一刀、把前缘那条窄带**换材质**。不新增物体，包围盒一点没变。

2) 楼梯厅左侧那面木饰面墙 (x=s*-3.9) 完全自由 —— 相机到三个槽位的
   射线最远只走到 x=s*-1.9，够不着。

3) 平台底下那个黑洞其实只有 x ∈ (s*-0.75, s*-0.4) 那条缝看得进去
   （再往里就被末几级踏步挡了），所以那儿只丢两个箱子意思一下，
   不值得堆。

## 镜像

_corridor / _stair_lobby 各只有一份代码，build_cam 传进来的 `s` 是
+1（西）/ -1（东），**只有 x 镜像，y 不动**。所以：
  * 所有 x 坐标乘 s
  * 壁挂件的 rot 用 `s*90`（_kit._wall 的 out 方向跟着翻）
  * 楼梯永远是沿 +Y 爬升，踏面前缘永远在局部 -Y，不用管 s
"""

import math
import random

import bpy

import _kit
from _kit import *          # noqa: F403


# ================================================================ 私有材质
def _extra_mats(M):
    """本文件自己要用的几种小材质。mat() 同名复用，重复调用不花钱。"""
    # 踏面防滑条：碳化硅嵌条那种脏黄。**第一版太艳**（0.31,0.215,0.045）——
    # 楼梯占了大半个画面，一串亮黄条把整间屋子的冷色调整个拽偏了，
    # 压到这个亮度才是"混凝土上一道旧黄漆"而不是"警戒线"。
    M["c_nose"] = mat("mat_c_nose", (0.132, 0.092, 0.024), rough=0.68, spec=0.30)
    # 地垫芯：**spec 必须压到接近 0**。第一版用默认 spec=0.35，东侧那张图里
    # 路灯正好掠射过来，一块本该看不见的黑垫子反成了地上一张白纸。
    M["c_mat"] = mat("mat_c_mat", (0.021, 0.024, 0.027), rough=0.98, spec=0.02)
    M["c_ink"] = mat("mat_c_ink", (0.105, 0.110, 0.118), rough=0.86)
    return M


# ================================================================ 私有构件
def _framed_sheet(g, M, loc, rot=(0, 0, 0), w=0.62, h=0.46, seed=11,
                  name="c_plan"):
    """镜框里的楼层平面图 / 疏散示意图。

    只贴一块白板，八米外就是一坨死白。里面撒几条灰线加一个红点（你在这里），
    远处才有「这是张图」的密度。"""
    rng = random.Random(seed)
    box(name + "_fr", (w / 2 + 0.014, 0.011, h / 2 + 0.014), loc=loc, rot=rot,
        material=M["alu_dark"], collection=g, bevel=0.004)
    box(name, (w / 2, 0.004, h / 2), loc=_kit._wall(loc, rot, 0, out=0.010),
        rot=rot, material=M["white"], collection=g)
    # 图面：几条走廊/房间的墙线
    for i in range(7):
        lw = rng.uniform(0.06, 0.26)
        lh = rng.uniform(0.03, 0.13)
        u = rng.uniform(-w / 2 + 0.05, w / 2 - lw - 0.03)
        v = rng.uniform(-h / 2 + 0.05, h / 2 - lh - 0.05)
        box("%s_l%d" % (name, i), (lw / 2, 0.002, lh / 2),
            loc=_kit._wall(loc, rot, u + lw / 2, out=0.014, v=v + lh / 2),
            rot=rot, material=M["c_ink"], collection=g)
    box(name + "_you", (0.012, 0.002, 0.012),
        loc=_kit._wall(loc, rot, w * 0.12, out=0.015, v=-h * 0.10), rot=rot,
        material=M["accent2"], collection=g)
    box(name + "_hd", (w * 0.30, 0.002, 0.014),
        loc=_kit._wall(loc, rot, -w * 0.14, out=0.014, v=h / 2 - 0.045),
        rot=rot, material=M["accent"], collection=g)


def _trench(g, M, p, a0, a1, axis="y", pitch=0.13, bars_to=None, name="c_tr"):
    """落地玻璃根部的地送风沟槽格栅。

    幕墙直接落到地面那条交线太干净、太"贴图"了。一条 18 厘米宽的格栅
    既是真实做法（全玻幕墙底下必有地送风），又给这条线压出厚度和阴影。
    bars_to：横条只排到这个坐标为止 —— 再远就是亚像素噪点，白花时间。"""
    c = (a0 + a1) / 2.0
    L = (a1 - a0) / 2.0
    if axis == "y":
        box(name, (0.090, L, 0.0225), loc=(p, c, 0.0225), material=M["alu"],
            collection=g, bevel=0.004)
        box(name + "_r", (0.070, L, 0.014), loc=(p, c, 0.031),
            material=M["plastic_d"], collection=g)
    else:
        box(name, (L, 0.090, 0.0225), loc=(c, p, 0.0225), material=M["alu"],
            collection=g, bevel=0.004)
        box(name + "_r", (L, 0.070, 0.014), loc=(c, p, 0.031),
            material=M["plastic_d"], collection=g)
    end = a1 if bars_to is None else bars_to
    n = max(0, int((end - a0) / pitch))
    for i in range(n):
        t = a0 + (i + 0.5) * pitch
        if axis == "y":
            box("%s_b%d" % (name, i), (0.068, 0.016, 0.005), loc=(p, t, 0.043),
                material=M["alu"], collection=g)
        else:
            box("%s_b%d" % (name, i), (0.016, 0.068, 0.005), loc=(t, p, 0.043),
                material=M["alu"], collection=g)


def _paint_nosing(M, obj_name, band=0.052, key="c_nose"):
    """把混凝土踏步前缘的一条窄带**改材质**（不新建物体）。

    为什么不贴一条小方条上去：_slotguard 按**物体包围盒**判「谁插进了
    角色站的那根圆柱」，而角色槽位 1 就站在梯段正中。任何压在踏面上的
    新物体都会被判成新增占位，回归直接红。改材质走 bmesh 在原网格上
    切一刀，物体数、包围盒都没动，防滑条却照样看得见 —— 而且现实里
    碳化硅嵌条本来就是"一条不同颜色的带子"，不是贴上去的坎。

    踏步永远沿 +Y 爬升（build_cam 里 x 才镜像），所以前缘恒在局部 -Y。"""
    import bmesh
    o = bpy.data.objects.get(obj_name)
    if o is None or o.type != "MESH":
        return
    me = o.data
    m = M[key]
    if me.materials.find(m.name) < 0:
        me.materials.append(m)
    idx = me.materials.find(m.name)
    if idx < 0:
        return
    bm = bmesh.new()
    bm.from_mesh(me)
    try:
        ymin = min(v.co.y for v in bm.verts)
        zmax = max(v.co.z for v in bm.verts)
        cut = ymin + band
        bmesh.ops.bisect_plane(
            bm, geom=bm.verts[:] + bm.edges[:] + bm.faces[:],
            plane_co=(0.0, cut, 0.0), plane_no=(0.0, 1.0, 0.0),
            clear_inner=False, clear_outer=False)
        bm.faces.ensure_lookup_table()
        for f in bm.faces:
            c = f.calc_center_median()
            if c.y > cut + 1e-4:
                continue
            # 踏面上那条带 + 踢面（踢面只露出一级高，其余被下一级挡着）
            if (f.normal.z > 0.5 and c.z > zmax - 1e-3) or f.normal.y < -0.5:
                f.material_index = idx
        bm.to_mesh(me)
    except Exception as e:                                  # noqa: BLE001
        print("[detail_c] 踏面防滑条 %s 切失败: %s" % (obj_name, e))
    finally:
        bm.free()
    me.update()


def _wall_text(g, M, txt, loc, rot=(0, 0, 0), size=0.62, key="white",
               name="c_txt", extrude=0.007):
    """墙上的楼层大字。

    楼梯厅是四米六的通高空间，墙上半米高的 "B1" 是最省力的尺度参照 ——
    没有它，混凝土墙有多高全靠猜。用 Blender 自带字体做实体字；
    字体拿不到就退回一块牌子，不能让整间屋子建不出来。"""
    try:
        bpy.ops.object.select_all(action="DESELECT")
        bpy.ops.object.text_add(location=(0, 0, 0))
        o = bpy.context.active_object
        o.data.body = txt
        o.data.size = size
        o.data.extrude = extrude
        o.data.align_x = "CENTER"
        o.data.align_y = "CENTER"
        bpy.ops.object.convert(target="MESH")
        o = bpy.context.active_object
        o.name = name
        o.location = loc
        o.rotation_euler = Euler([math.radians(a) for a in rot], "XYZ")
        assign(o, M[key])
        for c in list(o.users_collection):
            c.objects.unlink(o)
        g.objects.link(o)
        return o
    except Exception as e:                                  # noqa: BLE001
        print("[detail_c] 楼层大字建不出来 (%s)，退回牌子" % e)
        box(name, (size * 0.55, 0.006, size * 0.45), loc=loc, rot=rot,
            material=M[key], collection=g)
        return None


# ================================================================ 走廊
def _hall(g, gl, M, W, D, H, s, gx):
    """cam06 西走廊 / cam08 东走廊。s=+1/-1，gx=玻璃那侧的 x。"""
    _extra_mats(M)

    wf = -gx + s * 0.071        # 木饰面朝屋里那一面（板心 s*-1.74 + 半厚 0.011）
    rz = s * 90.0               # 壁挂件朝向：out 为正 = 往走廊里凸
    DOORS = (-6.5, -2.3, 1.9, 6.1)

    def wp(y, z, d=0.0):
        """木饰面墙上的挂点。d 给构件自身的半厚，背面正好贴住墙。"""
        return (wf + s * d, y, z)

    # ---------------------------------------------------------- 天花板
    # 顶面高过相机、也高过角色净空，挂什么都不可能挡人（见文件头）。
    # 烟感和喷淋各排一列、间距不同，两列点在 20 米里各自收敛到消失点，
    # 比任何贴图都能说清纵深。
    # 第一版间距 3.6/3.0 太稀，只有最近的一两颗看得见。缩到 2.4-2.8 米：
    # 夜里灯带隔一段才亮，这排点会变成"亮一截、断一截"的虚线 ——
    # 反而比连续排更像监控画面。
    for i in range(6):
        smoke_detector(g, M, (s * -0.55, -7.4 + i * 2.8, H),
                       name="c_sd%d" % i)
    # 喷淋挂在一条明装干管上 —— 单独浮着的喷头看着像贴纸
    # 干管用 alu 不用 steel、也粗一点：天花板本来就是一片黑，
    # r=0.017 的深色钢管在图上完全消失，那条最想要的收敛线就白做了。
    wall_pipe(g, M, (s * 0.80, -8.6, H - 0.07), (s * 0.80, 9.3, H - 0.07),
              r=0.024, mat_key="alu", clips=8, name="c_sprkmain")
    for i in range(7):
        sprinkler(g, M, (s * 0.80, -7.6 + i * 2.4, H - 0.07), drop=0.075,
                  name="c_sp%d" % i)
    for i, y in enumerate((-6.4, 0.6, 7.0)):
        ceiling_speaker(g, M, (s * 0.32, y, H), name="c_spk%d" % i)
    for i, y in enumerate((-5.4, 1.2, 7.6)):
        ac_diffuser(g, M, (s * 1.28, y, H), size=(0.32, 0.32),
                    name="c_dif%d" % i)
    dome_cam(g, M, (s * 0.98, 3.2, H), name="c_dome")
    # 熄着的吊装荧光灯管，靠窗那侧再排一列。**不发光** ——
    # 走廊灯带的明暗节奏是设计好的，这一列只当"没开的灯"。
    #
    # 这个资产其实是**一整套 7 根灯管并排**（_a.._g，整体 1.15x0.81），
    # 整套导进来在天花板上就是一块灰板子。drop 掉 b..g 只留 _a，
    # 才是一根干净的 1.15 米灯管 —— 三根排开又是一条收敛线。
    _FLUO_DROP = tuple("mounted_fluorescent_lights_" + c for c in "bcdefg")
    for i, y in enumerate((-6.6, -0.9, 4.8)):
        import_model("mounted_fluorescent_lights", loc=(s * 1.18, y, H - 0.06),
                     rot=(0, 0, 90), target_size=1.15, collection=g,
                     name="c_fluo%d" % i, drop=_FLUO_DROP, verbose=False)
    # 桥架旁边垂两束线，别吊在画面正中（细线在 720p 上会糊成脏痕）
    cable_drop(g, M, (s * -1.02, -3.0, H - 0.14), h=0.34, n=2, name="c_cd0")
    cable_drop(g, M, (s * -1.02, 4.6, H - 0.14), h=0.28, n=2, name="c_cd1")

    # 走廊里的另一台监控。这是个监控游戏 —— 玩家正盯着的画面里挂着
    # 另一台摄像机，最便宜也最对味的一笔。吊装（rot X 180 把托架翻上去）。
    import_model("security_camera_01", loc=(s * -0.70, -4.6, H - 0.02),
                 rot=(180, 0, s * -28), target_size=0.40, collection=g,
                 name="c_cctv")

    # ---------------------------------------------------------- 木饰面墙
    # 板顶收口压条：一条通长的水平线，透视上直接指向消失点
    box("c_plytrim", (0.014, 9.4, 0.010), loc=(wf + s * 0.008, 0.0, 2.712),
        material=M["alu"], collection=g)

    # 踢脚线。墙和地之间那条线是「这是个真房间」最便宜的信号。
    # 注意：这条在**这个机位**其实基本看不见 —— 近端墙脚 (y<-6.66) 掉在
    # 画幅下沿之外，再往里又整段藏在门板的遮挡锥里。留着是因为它几乎不要钱，
    # 而且 build_char 换角度重建时它就有用了；别以为渲不出来就是摆错了。
    # 门板是垂直于墙插进走廊的，所以每扇门处断开，别从门里穿过去。
    edges = [-9.4]
    for dy in DOORS:
        edges += [dy - 0.14, dy + 0.14]
    edges += [9.4]
    for i in range(0, len(edges), 2):
        skirting(g, M, (wf + s * 0.010, edges[i]),
                 (wf + s * 0.010, edges[i + 1]), h=0.095, t=0.012,
                 name="c_sk%d" % i)

    # --- Z1：y ∈ [-9.3, -6.5]，唯一一段贴平也看得见的墙，而且灯最亮。
    # 但这段墙**下缘会掉出画幅** —— 相机在 z=2.82 往下看，y=-8.2 处
    # 连 z=1.6 的挂件都已经跌到 py≈758（画幅只有 720）。第一版告示板
    # 放在 y=-8.3，结果半块牌子在画外、A5 纸糊成了 A0。
    # 算下来 y≈-7.0 才是「整块都在画里、又不至于小得看不清」的位置。
    notice_board(g, M, wp(-6.95, 1.66, 0.016), rot=(0, 0, rz), w=0.92, h=0.68,
                 n=8, seed=41, name="c_board")
    socket_plate(g, M, wp(-8.55, 0.33, 0.006), rot=(0, 0, rz), kind="power",
                 name="c_sock0")
    socket_plate(g, M, wp(-6.72, 1.20, 0.006), rot=(0, 0, rz), kind="switch",
                 name="c_sw0")
    # 手动火警按钮用真模型（红盒 + PULL DOWN 拉杆），比方块认得出来
    import_model("fire_alarm", loc=wp(-6.72, 1.36, 0.014), rot=(0, 0, rz),
                 target_size=0.15, collection=g, name="c_fa0")
    # 挂钟用真模型。挂在门头之上那条通长的带子里（z>2.3 全程不被门板挡）
    import_model("wall_clock", loc=wp(-6.90, 2.22, 0.024), rot=(0, 0, rz),
                 target_size=0.30, collection=g, name="c_clock")

    # --- Z2：y ∈ [-5.4, -2.3]。贴平的东西只有 (-2.94, -2.3) 那 0.6 米缝
    # 看得见，凸出来的能一直放到 -5.4。所以平面图挤在那条缝里，
    # 柜子、扫把这些凸出来的往里放。
    _framed_sheet(g, M, wp(-2.60, 1.58, 0.011), rot=(0, 0, rz), w=0.56, h=0.41,
                  seed=17, name="c_plan")
    sanitiser(g, M, wp(-2.98, 1.16, 0.038), rot=(0, 0, rz), name="c_san")
    # 弱电竖井小柜：真模型，落地、贴墙，轮廓不是方块
    import_model("utility_box_01", loc=(wf + s * 0.216, -3.55, 0.0),
                 rot=(0, 0, rz), target_size=1.10, collection=g,
                 name="c_riser")
    # 夜班清洁工刚走：扫把靠墙 + 一只垃圾袋。软轮廓，一眼不是方块。
    # y 要卡在门板遮挡锥之外：凸出 0.34 米处能看见的是 y > -5.16。
    import_model("plastic_broom", loc=(wf + s * 0.34, -4.75, 0.0),
                 rot=(-s * 13, 0, 90), target_size=1.24, collection=g,
                 name="c_broom")
    import_model("trashbag", loc=(wf + s * 0.42, -4.35, 0.0), rot=(0, 0, 34),
                 target_size=0.62, collection=g, name="c_bag")

    # --- 高处那条带（z > 2.3 高过门头，全程可见）
    for i, y in enumerate((-5.0, 2.4)):
        emergency_light(g, M, wp(y, 2.50, 0.045), rot=(0, 0, rz),
                        name="c_em%d" % i)
    # 回风格栅摆在**最近端**：那面墙 z<2.0 的部分整个掉在画幅之外、
    # z>2.4 却还留在画里（算过 y=-8.05 处 px≈193）——
    # 这是近端木墙上唯一还能用、又不至于挤在画幅角上的一块地方。
    wall_vent(g, M, wp(-8.05, 2.48, 0.014), rot=(0, 0, rz), w=0.40, h=0.24,
              name="c_wv")

    # ---------------------------------------------------------- 尽头
    # 端墙踢脚（门两侧各一段）+ 门边应急照明 + 一块地垫
    for i, (x0, x1) in enumerate(((-1.79, -0.92), (0.92, 1.79))):
        skirting(g, M, (x0, 9.885), (x1, 9.885), h=0.095, t=0.012,
                 name="c_eskirt%d" % i)
    emergency_light(g, M, (s * 1.05, 9.815, 2.52), name="c_em_end")
    box("c_mat_end", (0.46, 0.30, 0.004), loc=(0.0, 9.28, 0.004),
        material=M["c_mat"], collection=g)

    # ---------------------------------------------------------- 玻璃一侧
    _trench(g, M, gx - s * 0.10, -9.4, 9.4, axis="y", pitch=0.13,
            bars_to=0.4, name="c_tr")
    # 窗边被丢下的东西。第一版在这儿放了两个纸杯 —— 删了：
    # 一个 10 厘米的杯子在 3.4 米外只有 17 个像素，剪影就是两颗白蛋，
    # 加了等于没加。留下能读出轮廓的：一摞散落的纸 + 一只倒着的塑料筐。
    import_model("office_notepads", loc=(s * 1.33, -4.9, 0.0), rot=(0, 0, 62),
                 target_size=0.52, collection=g, name="c_paper")

    # ---------------------------------------------------------- 地面
    # 横跨走廊的分幅压条（地胶分幅焊缝上的铝条）。**厚 3 毫米**，够不到
    # 角色净空的起算高度，却给这条 20 米的地面加了两道横线 ——
    # 中轴线上不能放任何立着的东西，横线是唯一能占住地面中间的办法。
    for i, y in enumerate((-5.90, 1.20)):
        box("c_joint%d" % i, (W / 2, 0.017, 0.0015), loc=(0.0, y, 0.0025),
            material=M["alu_dark"], collection=g)
    paper_scatter(g, M, (s * -1.24, -6.9), n=3, r=0.30, seed=9, name="c_lit")
    # 第一版这里还有两块"拖过的水渍"（低粗糙度圆片）—— 删掉了。
    # 硬边圆盘在 EEVEE 里会把灯带镜面反成一个亮点，看着像地上破了个洞，
    # 比没有还糟。地面的湿感留给后期的扫描线和噪点去做。


# ================================================================ 楼梯厅
def _lobby(g, gl, M, W, D, H, s, TOP):
    """cam07 西楼梯厅 / cam09 东楼梯厅。s=+1/-1，TOP=1.925 平台面高。"""
    _extra_mats(M)

    pf = s * -3.909             # 木饰面朝屋里那一面
    cf = s * -4.0               # 木饰面上方的清水混凝土面
    rz = s * 90.0
    uy = 3.427                  # 楼梯尽头那堵墙朝屋里那一面 (up_wall y=3.44)

    def pp(y, z, d=0.0):
        return (pf + s * d, y, z)

    # ---------------------------------------------------------- 踏面防滑条
    # 这间屋最值的一笔：11 条平行线跟着梯段一起走透视。
    # 必须改材质而不是贴方条，理由见 _paint_nosing 的注释。
    for i in range(11):
        _paint_nosing(M, "st%d" % i, band=0.052)

    # ---------------------------------------------------------- 左侧木饰面墙
    skirting(g, M, (pf + s * 0.012, -3.55), (pf + s * 0.012, 3.55),
             h=0.095, t=0.012, name="c_lsk")
    # 楼层大字。四米六通高的房间，墙上大半米高的 B1 是唯一的尺度参照。
    _wall_text(g, M, "B1", (cf, -0.70, 3.52), rot=(90, 0, rz), size=0.80,
               key="white", name="c_b1")
    notice_board(g, M, pp(-2.05, 1.60, 0.016), rot=(0, 0, rz), w=0.95, h=0.72,
                 n=8, seed=23, name="c_lboard")
    # 暖气片：靠墙低处从此不是一堵空墙，而且会横着投一道影
    radiator(g, M, pp(-1.15, 0.46, 0.035), rot=(0, 0, rz), w=1.10, h=0.55,
             name="c_rad")
    _framed_sheet(g, M, pp(-1.15, 1.62, 0.011), rot=(0, 0, rz), w=0.60, h=0.44,
                  seed=5, name="c_lplan")
    socket_plate(g, M, pp(-3.12, 0.34, 0.006), rot=(0, 0, rz), kind="power",
                 name="c_lsock")
    import_model("fire_alarm", loc=pp(-3.12, 1.38, 0.014), rot=(0, 0, rz),
                 target_size=0.15, collection=g, name="c_lfa")
    emergency_light(g, M, pp(0.60, 3.22, 0.045), rot=(0, 0, rz), name="c_lem")
    # 一根明装立管从地跑到顶：给这面 4.6 米高的墙一条竖线。
    # 第一版放在 y=-1.90，下半截被梯段挡住、看着像半根断管；
    # 挪到 -2.80（梯段起步 y=-1.745 之前）才落得到地。
    wall_pipe(g, M, (pf + s * 0.055, -2.80, 0.06), (pf + s * 0.055, -2.80, 4.52),
              r=0.030, mat_key="steel", clips=5, name="c_lpipe")

    # ---------------------------------------------------------- 楼梯尽头那堵墙
    # （相机看得到的只有平台右边那一小条，东西别往门上摆）
    import_model("wall_clock", loc=(s * -0.80, uy - 0.024, 2.92),
                 target_size=0.30, collection=g, name="c_uclock")
    import_model("fire_alarm", loc=(s * -1.24, uy - 0.013, 3.22),
                 target_size=0.15, collection=g, name="c_ufa")
    poster(g, M, (s * -0.80, uy - 0.004, 2.42), w=0.30, h=0.42, key="accent",
           name="c_upost")

    # ---------------------------------------------------------- 天花板
    for i, (x, y) in enumerate(((s * -0.80, 1.20), (s * 0.90, 2.60))):
        smoke_detector(g, M, (x, y, H), name="c_lsd%d" % i)
    for i, (x, y) in enumerate(((s * 0.10, 1.90), (s * -1.60, 2.80))):
        sprinkler(g, M, (x, y, H), drop=0.10, name="c_lsp%d" % i)
    ceiling_speaker(g, M, (s * 1.10, 0.90, H), name="c_lspk")
    # 平台底下也有一颗，黑洞里那点红针尖
    smoke_detector(g, M, (s * -0.62, 2.10, TOP - 0.24), name="c_lsd_u")

    # ---------------------------------------------------------- 幕墙根部
    _trench(g, M, 3.90, -3.70, 3.70, axis="x", pitch=0.14, bars_to=3.70,
            name="c_ltr")
    # 第一版在垃圾桶上方的玻璃上贴了张回收标识 —— 删掉了。
    # 玻璃后面是黑压压的草坡，一张 A4 悬在那儿完全读不出"贴在玻璃上"，
    # 只像一张飘在半空的橙卡片。

    # ---------------------------------------------------------- 地面 / 杂物
    # 无障碍轮椅停在楼梯边上 —— 楼梯厅本来就是疏散避难点，很当代校园。
    # 摆在**左墙那侧**：右前方那片地板整个掉在画幅下沿之外（算过投影，
    # (3.15,-1.15) 落在 py≈780），而右后方又正好压着角色槽位 2。
    import_model("wheelchair_01", loc=(s * -3.05, -2.60, 0.0),
                 rot=(0, 0, s * 62), target_size=1.10, collection=g,
                 name="c_wchair")
    # 平台底下那个黑洞：只有 x∈(s*-0.75, s*-0.4) 一条缝看得进去
    # （再往里就被末几级踏步挡了），丢两个箱子意思到就行
    import_model("plastic_container", loc=(s * -0.62, 2.15, 0.0), rot=(0, 0, 14),
                 target_size=0.62, collection=g, name="c_crate0")
    import_model("cardboard_box_01", loc=(s * -0.62, 2.15, 0.300),
                 rot=(0, 0, -22), target_size=0.46, collection=g,
                 name="c_crate1")
    paper_scatter(g, M, (s * -0.90, -0.60), n=3, r=0.42, seed=31,
                  name="c_llit")
    # 梯段脚下一块防滑地垫。**厚度只有 8 毫米**，压根够不到角色净空的
    # 起算高度 (SLOT_Z0=0.08)，所以哪怕正对着楼梯口也不占位；
    # 而它填掉的正是这间屋子最空的那片地板。
    # 做成**有铝边框的地垫槽**：第一版只有一块深色薄板，渲出来是地上一个
    # 灰矩形，跟"地板破了个洞"没区别。加一圈亮边、垫芯再压暗，
    # 剪影里那圈亮边才说明这是一块垫子。
    box("c_lmat_fr", (0.76, 0.48, 0.006), loc=(s * -2.00, -2.30, 0.006),
        rot=(0, 0, s * 4), material=M["alu_dark"], collection=g)
    box("c_lmat", (0.71, 0.43, 0.005), loc=(s * -2.00, -2.30, 0.009),
        rot=(0, 0, s * 4), material=M["c_mat"], collection=g)


# ================================================================ HOOKS
def cam06_west_hall(g, gl, M, W, D, H, s, gx, **kw):
    """西走廊。W=3.6 D=20 H=3.2，s=+1，gx=+1.8（玻璃那一侧的 x）。"""
    _hall(g, gl, M, W, D, H, s, gx)


def cam08_east_hall(g, gl, M, W, D, H, s, gx, **kw):
    """东走廊，s=-1，其余同上。"""
    _hall(g, gl, M, W, D, H, s, gx)


def cam07_west_corner(g, gl, M, W, D, H, s, TOP, **kw):
    """西楼梯厅。W=8 D=8 H=4.6，s=+1，TOP=1.925（楼梯平台面高）。"""
    _lobby(g, gl, M, W, D, H, s, TOP)


def cam09_east_corner(g, gl, M, W, D, H, s, TOP, **kw):
    """东楼梯厅，s=-1，其余同上。"""
    _lobby(g, gl, M, W, D, H, s, TOP)


HOOKS = {
    "cam06_west_hall": cam06_west_hall,
    "cam08_east_hall": cam08_east_hall,
    "cam07_west_corner": cam07_west_corner,
    "cam09_east_corner": cam09_east_corner,
}
