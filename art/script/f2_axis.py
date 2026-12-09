"""
f2_axis.py —— 2F **中轴**三间：前台/电梯厅、中央路口、休息室

    D:/blender.exe -b --python art/script/headless.py -- f2 lobby hub rest

规范在 art/plan/2F_BUILD_SPEC.md。这个模块只负责中轴，西翼/东翼在
f2_west.py / f2_east.py，三个模块由 build_f2.ROOMS 汇总。

## 中轴为什么是橙的

整层左右接近镜像（西翼 offw/mgr/corw/stw ↔ 东翼 offe/fix/core/ste），
玩家在点击式漫游里只能靠**光色**判断自己在哪一半：西翼冷白、东翼应急绿、
中轴路灯橙。所以这三间屋的主光一律是 `three_light(street=...)`：

  * lobby 北面是整面落地玻璃，路灯直接打进来 —— 全层唯一真外光源；
  * hub 没有外窗，暖光是**从北面 2.4 米的洞口由前台漏进来的**（灯就摆在
    前台那一侧、被墙挡着只从洞口过），所以是一道有边界的光楔而不是泛光；
  * rest 南面是外墙，开一条带窗，路灯从南边低角度扫进来。

## 路灯的朝向必须自己算

`area()` 的发光面朝 **-Z**，`rot` 是 XYZ 序的欧拉角。灯摆在房间北边
(+Y) 要照进屋里，法线得指 -Y 和 -Z，即 `rot=(-60, 0, 0)`；
摆在南边 (-Y) 则是 `rot=(+60, 0, 0)`。**不能照抄"灯在北边写 (66,0,0)"** ——
那组角度算出来的法线是 (0, +0.914, -0.407)，是朝北、背对房间的。
"""

import importlib
import math
import sys

sys.path.insert(0, r"D:/godot/project/exp/art/script")

import _lib
importlib.reload(_lib)
from _lib import *          # noqa: F403
import _kit
importlib.reload(_kit)
from _kit import *          # noqa: F403

from build_cam import cctv, three_light, finish   # noqa: E402


# ================================================================ 几何来源
def _geom(rid):
    """(W, D, H) + 门表，**唯一来源是 build_f2**。

    这里是**延迟 import**：build_f2 在模块级会反过来 import 本模块去收
    ROOMS，顶层写 `import build_f2` 就得看谁先被 import。房间函数是运行时
    才调用的，那时 build_f2 一定已经装载完了。
    """
    import build_f2
    return build_f2.room_box(rid), build_f2.doors_of(rid)


## 房间局部坐标里，平面图的北 = Blender +Y（build_f2.doors_of 已经换算好）。
## room_shell 的面名是 back/front/left/right，跟 N/S/W/E 的对应写死在这。
_SIDE = {"N": "back", "S": "front", "W": "left", "E": "right"}

## 壁挂件（告示板 / 插座 / 报警器 / 洗手液 / 应急灯 / 回风口 / 暖气片…）
## 挂在哪面墙上，就得用哪个 rz。**这张表不能凭感觉写**：
##
## `_kit._wall()` 把子件沿"父件正面"偏出去，而父件转 rz 之后的正面是
## (sinθ, -cosθ)。所以 rz 反了 180 度，构件本体照样在墙上、**细节全部
## 埋进墙里**：告示板上一张纸都看不见（只剩一块空板），报警器没有击碎片，
## 插座没有孔。第一版 lobby/hub 的告示板就是这么变成一块空白灰板的
## —— 渲出来不报错、不缺物件，只是"这块板怎么这么假"。
_RZ = {"N": 0.0, "S": 180.0, "W": 90.0, "E": -90.0}


def _wbox(g, name, side, fixed, along, half_along, half_z, cz, material,
          t=0.12):
    """墙面上的一块板。`along` 是沿墙方向的坐标，横墙(N/S)是 x、竖墙是 y。"""
    if side in ("N", "S"):
        return box(name, (half_along, t / 2, half_z), loc=(along, fixed, cz),
                   material=material, collection=g)
    return box(name, (t / 2, half_along, half_z), loc=(fixed, along, cz),
               material=material, collection=g)


def _pierced_wall(g, M, side, W, D, H, holes, key="concrete", t=0.12,
                  jamb=True):
    """一面带洞的墙：洞两侧的墙垛 + 洞上的过梁 + 洞下的窗台。

    `holes` = [(沿墙偏移, 净宽, 洞底高, 洞顶高)]，跟 `doors_of()` 的
    (at, w) 直接对得上；窗户就是把洞底抬起来的门。

    为什么不用 `room_shell(open_sides=...)` 了事：整面墙不建的话，
    hub 那种"四个方向都有洞"的屋子会变成一根四面透风的柱廊，
    而门洞旁边那半米宽的墙垛恰恰是走廊纵深最重要的遮挡。
    """
    horiz = side in ("N", "S")
    span = (W if horiz else D) + 2 * t          # 含拐角厚度，跟 room_shell 一致
    lo, hi = -span / 2.0, span / 2.0
    fixed = {"N": D / 2 + t / 2, "S": -D / 2 - t / 2,
             "W": -W / 2 - t / 2, "E": W / 2 + t / 2}[side]
    hs = sorted(holes)

    cur, segs = lo, []
    for at, w, _z0, _z1 in hs:
        a, b = at - w / 2.0, at + w / 2.0
        if a - cur > 1e-4:
            segs.append((cur, a))
        cur = max(cur, b)
    if hi - cur > 1e-4:
        segs.append((cur, hi))
    for i, (a, b) in enumerate(segs):
        _wbox(g, "w%s_pier%d" % (side, i), side, fixed, (a + b) / 2.0,
              (b - a) / 2.0, H / 2.0, H / 2.0, M[key], t)

    for i, (at, w, z0, z1) in enumerate(hs):
        if H - z1 > 1e-3:                        # 过梁
            _wbox(g, "w%s_head%d" % (side, i), side, fixed, at, w / 2.0,
                  (H - z1) / 2.0, (H + z1) / 2.0, M[key], t)
        if z0 > 1e-3:                            # 窗下墙
            _wbox(g, "w%s_sill%d" % (side, i), side, fixed, at, w / 2.0,
                  z0 / 2.0, z0 / 2.0, M[key], t)
        if not jamb:
            continue
        # 洞口一圈铝套（比墙厚一点点，往屋里凸 1.3 厘米）。没有它，混凝土
        # 洞口在 CCTV 分辨率下就是一块糊掉的暗斑；有一道亮边，人眼立刻读成
        # "这是能走过去的门"。竖套只跑洞口本身的高度 —— 窗户的窗下墙上
        # 不该长出两根铝条。
        hz, cz = (z1 - z0 + 0.06) / 2.0, (z0 + z1) / 2.0
        for s in (-1, 1):
            _wbox(g, "w%s_jamb%d%d" % (side, i, s), side, fixed,
                  at + s * (w / 2 + 0.03), 0.030, hz, cz, M["alu"], t + 0.026)
        _wbox(g, "w%s_lint%d" % (side, i), side, fixed, at, w / 2 + 0.06,
              0.030, z1 + 0.03, M["alu"], t + 0.026)
        if z0 > 1e-3:                            # 窗台压顶
            _wbox(g, "w%s_cill%d" % (side, i), side, fixed, at, w / 2 + 0.06,
                  0.030, z0 - 0.03, M["alu"], t + 0.046)


def _shell(g, M, rid, W, D, H, floor="floor", wall="concrete", ceil_perf=True,
           heads=None, glazed=(), extra=None):
    """外壳 + 门洞。`glazed` 里的面自己另外做（落地玻璃/带窗），不建实墙。

    返回 {"N": [(at, w, z0, z1)]}，房间函数拿它去摆出口灯、门套、导视。
    """
    heads = heads or {}
    holes = {}
    for d in _geom(rid)[1]:
        holes.setdefault(d["wall"], []).append(
            (d["at"], d["w"], 0.0, heads.get(d["wall"], 2.20)))
    for k, v in (extra or {}).items():
        holes.setdefault(k, []).extend(v)
    room_shell(g, M, W, D, H, floor=floor, wall=wall, ceil_perf=ceil_perf,
               open_sides=tuple(_SIDE[k] for k in set(list(holes) + list(glazed))))
    for k, hs in holes.items():
        if k in glazed:
            continue
        _pierced_wall(g, M, k, W, D, H, hs, key=wall)
    return holes


def _leaf_all(g, M, rid, W, D, holes, skip=(), ajar=None, keys=None):
    """**给这间屋每个门洞装上真的门扇**（用户令 2026-09-02）。

    ## 为什么必须有

    每间屋各建各的，门洞后面只有 `_stub()` 补的一截闷盒子。没有门扇时，
    玩家在漫游全景里看到的是"一个铝门套的洞，洞里一面墙"——
    而地图上这两间是通的，读起来就是"路被墙堵死了"。装上门扇之后
    同一个画面读作"这扇门关着"，跟地图对得上。

    ## 只做门扇，不做门框

    洞口那一圈铝套 `_pierced_wall(jamb=True)` 已经出了。再叫一次
    `f2_west.door_on()` 会在铝套外面再套一层框，洞口凭空厚一圈。
    所以这里走 `f2_east.door_fill()` —— 它只放门扇。

    门扇高度取**这个洞自己的过梁高减 10 厘米**：`door_leaf` 不画门头，
    留出的这 10 厘米正好是门顶和过梁之间该有的那条缝；写死 2.10 的话，
    hub 那几个 2.34/2.38 的洞上面会空出一大条，从缝里看见闷盒子。
    """
    from f2_east import door_fill      # 函数里导，绕开 build_f2 那圈循环引用
    ajar = ajar or {}
    keys = keys or {}
    n = 0
    for d in _geom(rid)[1]:
        other = d["other"]
        if other in skip:
            continue
        z1 = 2.20
        for at, w, _z0, hz1 in holes.get(d["wall"], []):
            if abs(at - d["at"]) < 1e-3:
                z1 = hz1
                break
        door_fill(g, M, d["wall"], W, D, d["at"], d["w"], h=z1 - 0.10,
                  key=keys.get(other, "white"), ajar=float(ajar.get(other, 0.0)),
                  name="dr_" + other)
        n += 1
    print("       装了 %d 扇门扇" % n)
    return n


def _stub(g, M, side, W, D, H, at, w, depth=1.75, key="concrete", t=0.12,
          flare=0.55):
    """门洞外面补一小段"邻室"（地、顶、后墙、两侧共 5 块板）。

    每间屋都是单独建的，门洞后面什么都没有 —— 渲出来洞里是 HDRI 的夜空
    和草坪，读起来像"走廊直接通向户外"。补个 1.75 米深的闷盒子，洞口就变回
    "通往一间黑屋子"，纵深也回来了。

    顺带一个好处：中轴那几盏交代邻室色调的灯（前台的橙、西翼的冷白、
    东翼的应急绿）就摆在这些盒子**里面**，被墙挡着只能从洞口过，
    出来的是有边界的光楔而不是一片泛光。
    """
    horiz = side in ("N", "S")
    sgn = 1.0 if side in ("N", "E") else -1.0
    base = (D if horiz else W) / 2.0 + t
    half = w / 2.0 + flare
    far = base + depth

    if horiz:
        y0, y1 = sgn * base, sgn * far
        box("stub_%s_fl" % side, (half + t, depth / 2, t / 2),
            loc=(at, (y0 + y1) / 2, -t / 2), material=M[key], collection=g)
        box("stub_%s_cl" % side, (half + t, depth / 2, t / 2),
            loc=(at, (y0 + y1) / 2, H + t / 2), material=M[key], collection=g)
        box("stub_%s_bk" % side, (half + t, t / 2, H / 2),
            loc=(at, y1 + sgn * t / 2, H / 2), material=M[key], collection=g)
        for s in (-1, 1):
            box("stub_%s_sd%d" % (side, s), (t / 2, depth / 2, H / 2),
                loc=(at + s * half, (y0 + y1) / 2, H / 2), material=M[key],
                collection=g)
    else:
        x0, x1 = sgn * base, sgn * far
        box("stub_%s_fl" % side, (depth / 2, half + t, t / 2),
            loc=((x0 + x1) / 2, at, -t / 2), material=M[key], collection=g)
        box("stub_%s_cl" % side, (depth / 2, half + t, t / 2),
            loc=((x0 + x1) / 2, at, H + t / 2), material=M[key], collection=g)
        box("stub_%s_bk" % side, (t / 2, half + t, H / 2),
            loc=(x1 + sgn * t / 2, at, H / 2), material=M[key], collection=g)
        for s in (-1, 1):
            box("stub_%s_sd%d" % (side, s), (depth / 2, t / 2, H / 2),
                loc=((x0 + x1) / 2, at + s * half, H / 2), material=M[key],
                collection=g)


def _ceiling_kit(g, M, H, pts, hatch=None):
    """天花标配：送风口 / 喷淋 / 烟感 / 广播 / 半球监控。

    夜里天花板是一整片黑，几颗红针尖 + 一个亮边送风口是最便宜的"这是真楼"。
    """
    for i, (x, y, kind) in enumerate(pts):
        if kind == "diff":
            ac_diffuser(g, M, (x, y, H), size=(0.34, 0.34), name="dif%d" % i)
        elif kind == "smoke":
            smoke_detector(g, M, (x, y, H), name="smk%d" % i)
        elif kind == "sprk":
            sprinkler(g, M, (x, y, H), name="spk%d" % i)
        elif kind == "spkr":
            ceiling_speaker(g, M, (x, y, H), name="snd%d" % i)
        elif kind == "dome":
            dome_cam(g, M, (x, y, H), name="dom%d" % i)


def _skirt_box(g, M, W, D, gaps=(), key="alu_dark"):
    """沿四面墙脚跑一圈踢脚线。gaps 传 ("N","S"...) 跳过有大洞口的那面。"""
    hw, hd = W / 2.0, D / 2.0
    runs = {"N": ((-hw, hd), (hw, hd)), "S": ((-hw, -hd), (hw, -hd)),
            "W": ((-hw, -hd), (-hw, hd)), "E": ((hw, -hd), (hw, hd))}
    for k, (p0, p1) in runs.items():
        if k in gaps:
            continue
        skirting(g, M, p0, p1, mat_key=key, name="skirt_" + k)


# ================================================================ 前台 / 电梯厅
def f2_lobby():
    """前台/电梯厅：整面落地玻璃 + 空前台 + 摊开的访客登记本。

    玩家从电梯出来第一眼看到的就是这间 —— 所以它必须**最亮、最橙、最空**：
    亮是为了跟后面越走越黑形成落差，橙是中轴的身份色，空是为了让"该有人
    却没人"这件事立刻成立（登记本摊在台上、台灯亮着、椅子推出来了）。
    """
    reset()
    M = mats_all()
    g, gl = group("room"), group("lights")
    (W, D, H), doors = _geom("lobby")
    print("[f2_axis] lobby %.2f x %.2f x %.2f m" % (W, D, H))

    # 地砖单独调一版**偏暖的灰**。库里现成的 floor_tile 是冷灰，铺满一间
    # 8x6 的屋子会把路灯橙全中和掉 —— 这屋的身份就是"中轴 = 暖"，地面占
    # 画面近一半，它冷则全屋冷。
    M["lobby_floor"] = pbr("mat_lobby_floor", "large_floor_tiles_02",
                           scale=0.58, rough_mul=0.50,
                           fallback=(0.32, 0.30, 0.28),
                           tint=(0.44, 0.39, 0.34), value=0.66)

    # 北面（+Y）是外墙 —— 整面落地玻璃，路灯从这儿进来，所以 N 面不建实墙。
    holes = _shell(g, M, "lobby", W, D, H, floor="lobby_floor", wall="white",
                   ceil_perf=True, heads={"W": 2.34, "S": 2.40},
                   glazed=("N",))
    hw, hd = W / 2.0, D / 2.0
    glazing(g, M, hd - 0.02, -hw - 0.10, hw + 0.10, 0.06, H - 0.32,
            axis="y", mull=1.58)
    box("spandrel", (hw + 0.12, 0.06, 0.16), loc=(0, hd - 0.02, H - 0.16),
        material=M["alu_dark"], collection=g)
    # 通往中央路口的洞口后面补一段黑走廊，否则那个洞里是 HDRI 的夜空
    _stub(g, M, "S", W, D, H, holes["S"][0][0], holes["S"][0][1], depth=1.9,
          key="white")
    # **电梯那个洞跳过** —— 轿厢门是下面这屋自己做的，再装一扇就是门里套门。
    _leaf_all(g, M, "lobby", W, D, holes, skip=("ele",))

    # ---- 电梯（W 墙那个 1.6 米的洞就是轿厢门）。
    # 洞口一圈铝套由 _pierced_wall 统一出，这里只做**洞里面**的东西：
    # 两扇对开门 + 门上的黑色过梁板 + 楼层显示 + 呼梯面板。
    ex = -hw - 0.055                             # 门扇缩在墙厚里，形成门斗
    ey, ew = holes["W"][0][0], holes["W"][0][1]
    m_el = pbr("mat_elev_door", "elevator_door", scale=0.46, rough_mul=0.55,
               metal=0.75, fallback=(0.26, 0.27, 0.28), value=0.72)
    for s in (-1, 1):
        box("elev_leaf%d" % s, (0.030, ew / 4 - 0.012, 1.10),
            loc=(ex, ey + s * ew / 4, 1.10), material=m_el, collection=g)
    box("elev_head", (0.030, ew / 2, 0.070), loc=(ex, ey, 2.265),
        material=M["alu_dark"], collection=g)
    box("elev_ind", (0.020, 0.30, 0.075), loc=(-hw + 0.03, ey, 2.60),
        material=M["alu_dark"], collection=g)
    box("elev_ind_f", (0.010, 0.115, 0.042), loc=(-hw + 0.05, ey - 0.05, 2.60),
        material=M["screen"], collection=g)      # 楼层数字，唯一的冷色小光斑
    box("elev_call", (0.016, 0.055, 0.090),
        loc=(-hw + 0.028, ey - ew / 2 - 0.20, 1.08),
        material=M["alu"], collection=g)
    for dz in (-0.030, 0.030):
        cyl("elev_btn%d" % int(dz * 100), r=0.014, h=0.014, rot=(0, 90, 0),
            loc=(-hw + 0.048, ey - ew / 2 - 0.20, 1.08 + dz),
            material=M["led_grn"] if dz > 0 else M["plastic_d"],
            collection=g, verts=10)

    # ---- 前台。背对落地窗，夜里人站在这儿会是个纯剪影 —— 正是要的。
    counter(g, M, (0.55, 1.35, 0), w=3.5, d=0.82, h=1.02, steel_top=False)
    box("desk_ledge", (1.80, 0.10, 0.055), loc=(0.55, 0.90, 1.13),
        material=M["alu"], collection=g, bevel=0.008)
    # 侧翼矮台（无障碍登记窗口）。**压到 0.74 米**：站着的柜台高 1.02，
    # 一米高的实心块摆在画面正中会变成一堵墙，把等候区和前台切成两半。
    box("desk_side", (0.40, 0.54, 0.36), loc=(-1.68, 0.66, 0.36),
        material=M["ply"], collection=g)
    box("desk_side_top", (0.43, 0.57, 0.020), loc=(-1.68, 0.66, 0.74),
        material=M["oak"], collection=g, bevel=0.006)
    ply_panels(g, M, hw - 0.02, -2.30, 2.30, 0.0, 2.45, axis="x", n=9)
    # 东墙上的前台标识。**不能用 signage()** —— 它固定薄在 Y 上，挂到东墙
    # 会变成一块从墙上伸出来的挑牌
    box("lb_sign", (0.008, 0.45, 0.11), loc=(hw - 0.03, 1.10, 2.28),
        material=M["accent"], collection=g)

    # 台面上的"人刚走"：登记本摊开、笔筒、台灯亮着、笔记本电脑合着
    import_model("binder_notebook", loc=(0.20, 1.18, 1.062), rot=(0, 0, -12),
                 target_size=0.30, collection=g, name="log_book")
    import_model("clipboard", loc=(1.35, 1.42, 1.062), rot=(0, 0, 24),
                 scale=1.0, collection=g)
    import_model("stationery_supplies", loc=(1.72, 1.20, 1.062), rot=(0, 0, -30),
                 scale=1.0, collection=g)
    import_model("classic_laptop", loc=(-0.55, 1.45, 1.062), rot=(0, 0, 168),
                 target_size=0.36, collection=g)
    import_model("desk_lamp_arm_01", loc=(1.95, 1.62, 1.062), rot=(0, 0, -128),
                 scale=1.0, collection=g)
    import_model("office_notepads", loc=(-1.68, 0.66, 0.762), rot=(0, 0, 8),
                 target_size=0.40, collection=g)
    # 台灯自带的一小团暖光（道具自带光源，规范允许）
    point("desk_lamp_glow", (1.78, 1.42, 1.42), energy=44,
          color=(1.00, 0.74, 0.42), radius=0.12, collection=gl)
    # 别往 x=-2.6 挪：那儿正好是靠窗那根柱子（-2.35, 2.38, r=0.19），
    # 柜子会整个穿进柱身里 —— 渲出来像一台悬在半空的架子
    import_model("drawer_cabinet", loc=(-3.35, 2.42, 0), rot=(0, 0, 12),
                 scale=1.0, collection=g)
    # 椅子被推出来、还转了个角度，没推回去。**必须整个拖到柜台外面的空地上**：
    # 台面 1.02 米高，椅背才 1.06 米，摆在台子后面从相机只露出四厘米；
    # 而且椅子是深绿的，背景又是夜里的落地窗，不站到浅色地砖上就整个消失。
    import_model("GreenChair_01", loc=(-2.70, 0.25, 0), rot=(0, 0, -56),
                 scale=1.0, collection=g)

    # ---- 等候区（西南角，正对电梯）
    import_model("sofa_02", loc=(-2.35, -1.72, 0), rot=(0, 0, 8), scale=1.0,
                 collection=g)
    import_model("throw_pillows_01", loc=(-2.75, -1.60, 0.42), rot=(0, 0, 22),
                 target_size=0.80, collection=g)
    import_model("side_table_01", loc=(-1.05, -1.85, 0), rot=(0, 0, -14),
                 scale=1.0, collection=g)
    import_model("potted_plant_01", loc=(-3.66, 1.72, 0), scale=1.0,
                 collection=g)
    import_model("potted_plant_02", loc=(2.95, -2.15, 0), scale=1.0,
                 collection=g)
    bins(g, M, (-3.30, -2.62, 0), n=3)           # 彩色分类桶：大厅里少数有颜色的东西
    import_model("wall_clock", loc=(-hw + 0.09, -1.55, 2.45), rot=(0, 0, _RZ["W"]),
                 scale=1.0, collection=g)
    # 摄像头模型默认脸朝 -Y；装西墙、要它斜看向东南，就是 +56 度
    import_model("security_camera_02", loc=(-hw + 0.12, -2.55, 2.72),
                 rot=(0, 0, 56), scale=1.0, collection=g)

    # ---- 结构与收口
    for x in (-2.35, 2.35):                      # 靠窗两根柱，接橙光的窄亮边
        column(g, M, (x, hd - 0.62, 0), r=0.19, h=H)
    _skirt_box(g, M, W, D, gaps=("N",))
    notice_board(g, M, (-hw + 0.09, -0.55, 1.55), w=1.05, h=0.78,
                 rot=(0, 0, _RZ["W"]), n=10, seed=11)
    extinguisher(g, M, (-hw + 0.30, 2.55, 0))
    fire_alarm(g, M, (hw - 0.08, 2.05, 1.42), rot=(0, 0, _RZ["E"]))
    sanitiser(g, M, (-hw + 0.10, 1.15, 1.28), rot=(0, 0, _RZ["W"]))
    for u, k in ((-2.9, "power"), (2.9, "data")):
        socket_plate(g, M, (u, -hd + 0.08, 0.32), rot=(0, 0, _RZ["S"]), kind=k,
                     name="lb_sock_%s" % k)
    _ceiling_kit(g, M, H, [(-2.4, -1.4, "diff"), (2.4, -1.4, "diff"),
                           (0.0, 0.4, "sprk"), (-1.6, 1.9, "smoke"),
                           (2.0, 1.9, "spkr"), (2.9, -2.4, "dome")])
    ceiling_services(g, M, -2.6, 2.6, x=-3.35, z=H - 0.24, n_pipe=2, side=1)

    # ---- 光：路灯橙是主角，冷白只留一条（而且压得很低）。
    # 出口灯**必须挂在镜头看得见的地方** —— 摆在南墙上的话它正好在相机背后，
    # 这张图就只剩橙和白两种光，中轴/两翼的三光对撞规则就断在这儿了。
    exit_sign(g, M, (-0.95, -1.30, 2.70), energy=26, lights_collection=gl)
    for s in (-1, 1):
        cyl("exit_rod%d" % s, r=0.009, h=H - 2.79,
            loc=(-0.95 + s * 0.16, -1.30, (H + 2.79) / 2),
            material=M["steel"], collection=g, verts=8)

    three_light(g, M, gl,
                leds=[dict(loc=(-1.9, 0.2, H - 0.20), len=4.4, axis="y",
                           e=76),
                      dict(loc=(1.9, 0.2, H - 0.20), len=4.4, axis="y", e=0,
                           on=False)],
                street=dict(loc=(-0.6, hd + 3.4, 3.5), rot=(-58, 0, 0),
                            size=(9.0, 4.0), e=1850))
    # 第二盏路灯：低角度、偏西，专门在地砖上拉出一条长长的窗棂影。
    street_light(g, (-2.8, hd + 2.4, 1.55), energy=620, size=(2.4, 1.6),
                 rot=(-84, 0, 16), collection=gl)

    cctv((3.30, -2.38, 2.88), (-1.70, 1.45, 1.02), focal=18.0)
    return finish("lobby",
                  [(-1.15, -0.60, 0), (0.30, -0.35, 0), (1.95, -1.95, 0),
                   (-0.20, 2.05, 0)],
                  hdri_str=0.26, exposure=-0.20)


# ================================================================ 中央路口
def f2_hub():
    """中央路口：3.5 米宽、9.4 米深的竖廊，南端是四叉口。

    全层最关键的导航节点 —— 北去前台、南进休息室、东西两侧各一个 2.2 米
    的敞口通向两翼走廊。所以这张图的构图任务只有一个：**让四个方向同时
    在画面里读得出来**，而且各自的光色不一样（北橙、西冷白、东应急绿），
    玩家一眼就知道往哪走会到哪。

    两侧的洞都开在**靠南端**（偏移 -3.50），北边那一大段是纯粹的走廊纵深，
    别把它当方屋子摆家具。
    """
    reset()
    M = mats_all()
    g, gl = group("room"), group("lights")
    (W, D, H), doors = _geom("hub")
    print("[f2_axis] hub %.2f x %.2f x %.2f m" % (W, D, H))

    holes = _shell(g, M, "hub", W, D, H, floor="floor_rubber", wall="concrete",
                   ceil_perf=True,
                   heads={"N": 2.38, "S": 2.26, "W": 2.34, "E": 2.34})
    hw, hd = W / 2.0, D / 2.0
    # 四个洞口后面各补一段"邻室"，不然四个洞里全是 HDRI 的夜空 + 草坪，
    # 这条走廊会读成一座四面透风的凉亭。交代邻室色调的灯就摆在这些盒子里。
    for k in ("N", "S", "W", "E"):
        _stub(g, M, k, W, D, H, holes[k][0][0], holes[k][0][1],
              depth=2.0 if k in ("W", "E") else 1.8)
    # 四个洞全装门扇。这屋是"门洞里嵌着一面墙"最刺眼的地方 ——
    # 玩家一进 2F 就站在这儿，三个方向的牌子都写着通往哪儿。
    # 通休息室那扇留 15 度缝：它是这一层唯一"有人味"的屋，
    # 漏一条暖光出来比四扇全关死好看。
    _leaf_all(g, M, "hub", W, D, holes, ajar={"rest": 15.0})

    # 北段两侧木饰面。**只做北半段** —— 南端全是洞口，贴上去也看不见，
    # 而且木色在纵深尽头才有用：它是"暖的那一头"的视觉锚点。
    for s in (-1, 1):
        ply_panels(g, M, s * (hw - 0.03), 0.10, hd - 0.15, 0.0, 2.05,
                   axis="x", n=8)

    # ---- 悬挂导视牌，正对北边来的人（这是四叉口唯一的"读图"元素）。
    # 尺寸卡得很死：**1.05 米宽、0.24 米高**。第一版做成 2.1 x 0.44，
    # 从北端看过去正好糊在南边那个门洞上，整条走廊的尽头被一块牌子堵死了。
    sy, sz = -2.42, 2.36
    box("wsign", (0.525, 0.055, 0.12), loc=(0, sy, sz), material=M["accent"],
        collection=g, bevel=0.010)
    for sx, ax in ((-1, -0.36), (1, 0.36)):      # 左右箭头（三角 + 杆）
        cone("warrow%d" % sx, r1=0.036, r2=0.0, h=0.070, rot=(0, sx * 90, 0),
             loc=(ax + sx * 0.070, sy - 0.058, sz + 0.008),
             material=M["white"], collection=g)
        box("wbar%d" % sx, (0.055, 0.006, 0.014),
            loc=(ax - sx * 0.048, sy - 0.058, sz + 0.008),
            material=M["white"], collection=g)
    box("wsign_t", (0.20, 0.006, 0.026), loc=(0, sy - 0.058, sz - 0.055),
        material=M["white"], collection=g)
    for sx in (-1, 1):                           # 吊杆
        cyl("wsign_rod%d" % sx, r=0.009, h=H - sz - 0.12,
            loc=(sx * 0.42, sy, (H + sz + 0.12) / 2),
            material=M["steel"], collection=g, verts=8)

    # ---- 天花检修口。盖板不见了、洞开着、线垂下来 —— 这屋唯一"有人动过"的
    # 痕迹，也是给玩家看的第一个"这栋楼可以被从上面穿过去"的暗示。
    #
    # 天花是一整块实心板（room_shell），真掏洞得改公共件；按 CCTV 的分辨率
    # 做等效就够：贴平的黑面 + 一圈亮铝边 = 洞。盖板不挂在天花上（那样只会
    # 变成一块糊在头顶的板），而是靠在墙根 —— 更像"被人拿下来放那儿了"。
    # 洞和梯子都靠**东墙**（画面左侧），不许摆在走廊正中 —— 一把 2.13 米的
    # 梯子立在 3.5 米宽的通道中央，从北端看过去正好把四叉口整个盖住。
    hx, hy, hs = 1.25, 0.10, 0.48
    # 洞里那点**很弱的冷白**是关键：纯黑的洞贴在纯黑的天花上根本读不出来
    # （第一版就是这样，画面里只剩一块看不懂的暗斑）。给它一点吊顶夹层里
    # 留着的检修灯，洞就成了天花上唯一一块发凉的方块 —— 而且刚好跟中轴
    # 一屋子的暖橙冲突，看着就不对劲。
    box("hatch_void", (hs, hs, 0.004), loc=(hx, hy, H - 0.008),
        material=mat_emit("mat_hatch_void", (0.62, 0.72, 0.86), 0.55,
                          base=(0.010, 0.012, 0.016)), collection=g)
    # 洞口漏下来的冷光在暗地板上留一小摊 —— 一屋子暖橙里唯一一块冷色，
    # 眼睛会先看到地上那摊，再顺着找上去
    area("hatch_lamp", (hx, hy, H - 0.05), size=(0.74, 0.74), energy=42,
         color=P["led"], collection=gl)
    for du, dv in ((hs + 0.024, 0), (-hs - 0.024, 0), (0, hs + 0.024),
                   (0, -hs - 0.024)):
        box("hatch_fr%d%d" % (int(du * 100), int(dv * 100)),
            (0.024 if dv == 0 else hs + 0.048,
             hs + 0.048 if dv == 0 else 0.024, 0.016),
            loc=(hx + du, hy + dv, H - 0.016), material=M["alu"], collection=g)
    # 盖板**吊着**，不平躺也不靠墙。原因是几何硬事实：相机 2.44 米高、天花
    # 2.79 米，4 米外的天花只比视线高 35 厘米 —— 贴在天花上的任何东西都被
    # 压成一条 20 像素的细缝，画面里根本不存在。一块从洞口垂下来、悬到
    # 1.97 米的板子有 80 多像素的剪影，才是"这上面开着"唯一读得出来的形。
    box("hatch_lid", (hs, hs, 0.011),
        loc=(hx, hy + hs * 0.5, H - 0.866 * hs - 0.02), rot=(60, 0, 0),
        material=M["white"], collection=g)
    cable_drop(g, M, (hx - 0.26, hy - 0.16, H - 0.02), h=0.52, n=3,
               name="hatch_wire")
    # 梯子顶就搭在洞口上 —— 「梯子指着天花上的一个洞」这条线，比洞本身
    # 更容易被一眼读懂，所以两者必须对齐，不能各摆各的
    import_model("ladder_sectioned_01", loc=(hx - 0.33, hy - 0.30, 0),
                 rot=(0, 14, 7), scale=1.0, collection=g)

    # ---- 走廊里该有的东西（都贴着墙，别挡纵深）
    # 桥架和管线全排到**西**侧：东侧那半边天花要空出来给检修口，
    # 一根 2.66 米高的桥架横在洞前面，从北端看过去就把洞削掉一半
    ceiling_services(g, M, -hd + 0.4, hd - 0.4, x=-hw + 0.62, z=H - 0.14,
                     n_pipe=3, side=-1)
    _skirt_box(g, M, W, D, gaps=("N", "S"))
    # 告示板和海报都往南推。贴在相机脚底下（y > 2）的话，一块 0.4 米的
    # A2 海报会占掉四分之一个画幅，走廊的纵深全被它吃掉。
    notice_board(g, M, (-hw + 0.09, -0.85, 1.52), w=1.15, h=0.85,
                 rot=(0, 0, _RZ["W"]), n=8, seed=23)
    poster(g, M, (-hw + 0.09, 0.95, 1.55), w=0.42, h=0.59, rot=(0, 0, _RZ["W"]),
           key="accent2", tilt=1.5, name="hub_poster")
    extinguisher(g, M, (hw - 0.28, 2.20, 0))
    fire_alarm(g, M, (hw - 0.08, 0.55, 1.42), rot=(0, 0, _RZ["E"]))
    emergency_light(g, M, (-hw + 0.10, -0.55, 2.52), rot=(0, 0, _RZ["W"]))
    for u in (2.95, -0.85):
        socket_plate(g, M, (hw - 0.08, u, 0.30), rot=(0, 0, _RZ["E"]), kind="power",
                     name="hub_sock%d" % int(u * 10))
    signage(g, M, (0, hd - 0.05, 2.60), w=0.56, h=0.16)
    _ceiling_kit(g, M, H, [(-0.85, 1.30, "diff"), (0.0, -3.30, "diff"),
                           (-0.75, -0.60, "sprk"), (-0.60, 2.55, "smoke"),
                           (-0.55, -2.30, "spkr"), (-1.10, -1.55, "dome")])

    import_model("potted_plant_02", loc=(-1.28, 0.45, 0), scale=1.0,
                 collection=g)
    import_model("metal_trash_can", loc=(1.22, -2.05, 0), rot=(0, 0, 90),
                 scale=1.0, collection=g)
    import_model("WetFloorSign_01", loc=(-0.62, -3.30, 0), rot=(0, 0, 34),
                 scale=1.0, collection=g)
    # 摄像头装在东墙、朝西南斜看 —— 模型默认脸朝 -Y，转 -25 度正好
    import_model("security_camera_02", loc=(hw - 0.12, 2.55, 2.58),
                 rot=(0, 0, -25), scale=1.0, collection=g)
    import_model("korean_fire_extinguisher_01", loc=(-hw + 0.26, -1.30, 0),
                 rot=(0, 0, 66), scale=1.0, collection=g)

    # ---- 光。冷白灯带隔一盏亮一盏（走廊的恐怖感全在这个节奏上），
    #      暖光从北边洞口漏进来，绿光在南边和东边的洞口 —— 三种光各占一头。
    leds = []
    for i, y in enumerate((3.30, 1.10, -1.10, -3.30)):
        leds.append(dict(loc=(0, y, H - 0.18), len=1.9, axis="y",
                         e=(150, 0, 0, 62)[i], on=(i in (0, 3))))
    three_light(g, M, gl, leds=leds,
                exits=[dict(loc=(1.20, -hd + 0.10, 2.46), rot=(0, 0, 180),
                            e=30),
                       dict(loc=(hw - 0.10, -3.50, 2.46), rot=(0, 0, 90),
                            e=22)],
                # 灯摆在北墙外面（前台那一侧），被墙挡住只能从 2.4 米的
                # 洞口过 —— 出来的是一道有边的光楔，不是一片泛光。
                street=dict(loc=(0.0, hd + 1.15, 2.05), rot=(-72, 0, 0),
                            size=(2.3, 1.4), e=520))
    # 南边休息室那条带窗的余光，从 2.0 米的洞口漏回来一点，弱得多。
    street_light(g, (0.0, -hd - 1.10, 1.85), energy=190, size=(1.9, 1.2),
                 rot=(66, 0, 0), collection=gl)
    # 西侧敞口后面是西翼走廊（冷白），东侧是东翼（应急绿）——
    # 两个洞口各透一点对应颜色，玩家不用走过去就知道左右是什么调。
    area("spill_west", (-hw - 1.05, -3.50, 1.95), rot=(0, 78, 0),
         size=(1.6, 2.1), energy=140, color=P["led"], collection=gl)
    area("spill_east", (hw + 1.05, -3.50, 1.95), rot=(0, -78, 0),
         size=(1.6, 2.1), energy=95, color=P["exit"], collection=gl)

    cctv((-1.02, 3.92, 2.44), (0.22, -3.60, 1.05), focal=16.0)
    return finish("hub",
                  [(0.15, 2.10, 0), (-0.55, -0.30, 0), (0.35, -3.35, 0),
                   (-1.00, -4.05, 0)],
                  hdri_str=0.12, exposure=-0.22)


# ================================================================ 休息室
def f2_rest():
    """休息室：沙发、微波炉、自动售货机、桌上没收走的杯子。

    全层唯一有"人味"的地方。前台是给外人看的、办公区是工位阵列，只有这间
    是**员工自己留下的痕迹**：杯子还在桌上、抱枕塌了一个角、微波炉门开着。
    恐怖感靠对比 —— 越像刚刚还有人，越显得现在没人。
    """
    reset()
    M = mats_all()
    g, gl = group("room"), group("lights")
    (W, D, H), doors = _geom("rest")
    print("[f2_axis] rest  %.2f x %.2f x %.2f m" % (W, D, H))
    hw, hd = W / 2.0, D / 2.0

    # 南面是外墙 —— 开一条 0.85~2.40 的带窗（不是落地：这屋要有实墙靠背，
    # 沙发和料理台都得贴墙）。带窗当成"抬高了洞底的门"交给 _pierced_wall。
    holes = _shell(g, M, "rest", W, D, H, floor="floor_wood", wall="white",
                   ceil_perf=False, heads={"N": 2.26},
                   extra={"S": [(0.0, 7.2, 0.85, 2.42)]})
    glazing(g, M, -hd + 0.02, -3.6, 3.6, 0.87, 2.40, axis="y", mull=1.45,
            dark=False)
    box("sill_shelf", (3.65, 0.13, 0.026), loc=(0, -hd + 0.13, 0.87),
        material=M["oak"], collection=g, bevel=0.008)
    _stub(g, M, "N", W, D, H, holes["N"][0][0], holes["N"][0][1], depth=1.8,
          key="white")
    # 通中央路口那扇。**跟 hub 那边同一个角度**（15 度）—— 两间屋是各渲各的，
    # 角度对不上的话玩家来回走会看到同一扇门一会儿开一会儿关。
    _leaf_all(g, M, "rest", W, D, holes, ajar={"hub": 15.0})

    ## 摆位的第一原则：相机在**东墙中间、顺着 9 米长向往西看**，
    ## 所以 x > 2.8 的这一头必须空着 —— 任何东西摆进去都会怼在镜头上。
    ## 大件按"越往西越亮"排：茶水间(北墙西段) -> 圆桌(中) -> 沙发(南窗下)
    ## -> 售货机(西墙尽头)，画面尽头有一团暖光把纵深钉住。

    # ---- 北墙西段：小茶水间
    counter(g, M, (-2.75, 1.78, 0), w=2.9, d=0.68, h=0.92, steel_top=True)
    box("sink", (0.34, 0.24, 0.055), loc=(-3.55, 1.78, 0.90),
        material=M["steel"], collection=g)       # 水槽（凹下去一块）
    cyl("tap", r=0.016, h=0.30, loc=(-3.55, 2.02, 1.09), material=M["steel"],
        collection=g, verts=10)
    cyl("tap_arm", r=0.014, h=0.20, rot=(90, 0, 0), loc=(-3.55, 1.93, 1.23),
        material=M["steel"], collection=g, verts=10)
    for i in range(3):                           # 吊柜
        box("upcab%d" % i, (0.46, 0.17, 0.32),
            loc=(-3.72 + i * 0.95, 2.00, 1.86), material=M["ply"],
            collection=g, bevel=0.010)
        box("upcab_h%d" % i, (0.20, 0.012, 0.014),
            loc=(-3.72 + i * 0.95, 1.82, 1.60), material=M["alu"],
            collection=g)
    import_model("vintage_microwave", loc=(-1.98, 1.84, 0.942), rot=(0, 0, -22),
                 target_size=0.54, collection=g)
    import_model("pot_enamel_01", loc=(-2.90, 1.68, 0.942), rot=(0, 0, 40),
                 scale=1.0, collection=g)
    import_model("jug_01", loc=(-2.56, 1.61, 0.942), rot=(0, 0, -55),
                 scale=1.0, collection=g)
    import_model("Shelf_01", loc=(-hw + 0.20, 0.85, 0), rot=(0, 0, 90),
                 scale=1.0, collection=g)
    import_model("long_life_food", loc=(-hw + 0.26, 0.85, 1.28), rot=(0, 0, 90),
                 target_size=0.34, collection=g)
    import_model("book_encyclopedia_set_01", loc=(-hw + 0.26, 0.58, 0.86),
                 rot=(0, 0, 96), target_size=0.34, collection=g)

    # ---- 西墙尽头：自动售货机，脸朝东（+X）。
    # 屋里唯一一直亮着的东西，做成**暖琥珀**而不是常见的冷蓝 —— 中轴的调性
    # 靠它在画面最深处钉一颗暖点，玩家一眼知道自己还在中轴上。
    vx, vy = -hw + 0.44, -1.45
    box("vend", (0.38, 0.50, 0.95), loc=(vx, vy, 0.95), material=M["alu_dark"],
        collection=g, bevel=0.020)
    box("vend_glass", (0.020, 0.40, 0.70), loc=(vx + 0.39, vy, 1.20),
        material=M["glass_dark"], collection=g)
    box("vend_head", (0.014, 0.42, 0.14), loc=(vx + 0.40, vy, 1.78),
        material=M["accent2"], collection=g)
    for r in range(4):                           # 货道里的东西（几排小方块）
        for c in range(5):
            box("vend_it%d%d" % (r, c), (0.030, 0.030, 0.052),
                loc=(vx + 0.24, vy - 0.30 + c * 0.15, 0.72 + r * 0.29),
                material=M["accent" if (r + c) % 3 else "paper"],
                collection=g)
    box("vend_tray", (0.020, 0.34, 0.10), loc=(vx + 0.39, vy, 0.44),
        material=M["black"], collection=g)
    # 售货机自带的灯（道具自带光源，规范允许）。
    #
    # **不能用点光源**：EEVEE 把光源本体照实反射进玻璃，一颗点光会在售货机
    # 玻璃和南面那排窗玻璃上各印一个碗口大的白圆盘 —— 两个一模一样的圆点
    # 浮在画面里，一眼就是渲染瑕疵。改成"货柜背板发光 + 一片朝外的窄面光"：
    # 背板给机器内部的亮，窄面光在地板上铺一小摊暖色，反射里只是一条细线。
    box("vend_lamp", (0.012, 0.36, 0.62), loc=(vx + 0.28, vy, 1.22),
        material=mat_emit("mat_vend_glow", (1.00, 0.72, 0.38), 2.6),
        collection=g)
    area("vend_glow", (vx + 0.44, vy, 1.24), rot=(0, -90, 0),
         size=(0.66, 0.06), energy=26, color=(1.00, 0.70, 0.36),
         collection=gl)

    # ---- 南窗下：沙发。模型默认椅背在 +Y、脸朝 -Y，要它朝屋里就转 180。
    import_model("sofa_03", loc=(0.20, -1.92, 0), rot=(0, 0, 180), scale=1.0,
                 collection=g)
    import_model("throw_pillows_01", loc=(-0.50, -1.78, 0.36), rot=(0, 0, -18),
                 target_size=0.82, collection=g)
    import_model("modern_coffee_table_01", loc=(0.35, -0.72, 0), rot=(0, 0, 90),
                 scale=1.0, collection=g)
    import_model("side_table_01", loc=(1.72, -1.72, 0), rot=(0, 0, 18),
                 scale=1.0, collection=g)

    # ---- 中间：圆桌 + 三把不成套的椅子（谁搬来的就是谁的）
    import_model("round_wooden_table_01", loc=(-1.55, 0.20, 0),
                 target_size=1.06, collection=g)
    import_model("dining_chair_02", loc=(-2.48, 0.32, 0), rot=(0, 0, -84),
                 scale=1.0, collection=g)
    import_model("SchoolChair_01", loc=(-1.42, 1.18, 0), rot=(0, 0, 172),
                 scale=1.0, collection=g)
    import_model("metal_stool_01", loc=(-0.72, -0.35, 0), rot=(0, 0, 0),
                 scale=1.0, collection=g)

    # 桌上没收走的杯子 —— 库里没有杯子模型，就用最省的两个圆柱 + 一个把手。
    # 这三个杯子是整间屋"人味"的支点，不能省。
    TOP = 0.755                                  # 圆桌台面高（按 target_size 折算）
    for i, (cx, cy, cr, tone) in enumerate(
            ((-1.22, 0.52, 12, "white"), (-1.88, 0.08, -40, "accent"),
             (-1.42, -0.18, 68, "paper"))):
        cyl("cup%d" % i, r=0.042, h=0.105, loc=(cx, cy, TOP + 0.053),
            material=M[tone], collection=g, verts=16)
        cyl("cup_in%d" % i, r=0.035, h=0.010, loc=(cx, cy, TOP + 0.102),
            material=M["black"], collection=g, verts=16)
        torus("cup_h%d" % i, R=0.032, r=0.007,
              loc=(cx + 0.046 * math.cos(math.radians(cr)),
                   cy + 0.046 * math.sin(math.radians(cr)), TOP + 0.058),
              rot=(90, 0, cr), material=M[tone], collection=g)
    import_model("wooden_bowl_01", loc=(-1.72, 0.60, TOP), rot=(0, 0, 20),
                 target_size=0.24, collection=g)
    import_model("office_notepads", loc=(-1.58, -0.15, TOP), rot=(0, 0, -34),
                 target_size=0.40, collection=g)
    paper_scatter(g, M, (-2.55, -0.95), n=3, r=0.45, seed=7, name="rest_paper")

    # ---- 收口与细节
    _skirt_box(g, M, W, D, gaps=("N", "S"))
    # 告示板挂西墙，不挂北墙 —— 相机贴着东墙，北墙靠东那一段全在画幅右缘
    # 之外，挂在那儿的东西一律看不见。
    notice_board(g, M, (-hw + 0.09, -0.28, 1.58), w=1.00, h=0.76,
                 rot=(0, 0, _RZ["W"]), n=9, seed=41)
    bins(g, M, (-3.62, -2.12, 0), n=3)
    radiator(g, M, (2.45, hd - 0.10, 0.44), w=1.25, h=0.55, rot=(0, 0, _RZ["N"]))
    import_model("wall_clock", loc=(-2.45, hd - 0.09, 2.70), rot=(0, 0, _RZ["N"]),
                 scale=1.0, collection=g)
    import_model("potted_plant_01", loc=(-4.10, -2.10, 0), scale=1.0,
                 collection=g)
    import_model("potted_plant_04", loc=(0.35, -0.68, 0.40), scale=1.0,
                 collection=g)
    import_model("security_camera_02", loc=(-hw + 0.12, hd - 0.30, 2.72),
                 rot=(0, 0, 45), scale=1.0, collection=g)
    sanitiser(g, M, (-1.55, hd - 0.09, 1.30), rot=(0, 0, _RZ["N"]))
    fire_alarm(g, M, (3.15, hd - 0.08, 1.42), rot=(0, 0, _RZ["N"]))
    for u, k in ((-3.05, "switch"), (2.55, "power"), (-0.05, "power")):
        socket_plate(g, M, (u, hd - 0.08, 0.34 if k != "switch" else 1.15),
                     rot=(0, 0, _RZ["N"]), kind=k, name="rs_sock%d" % int(u * 10))
    wall_vent(g, M, (-1.05, hd - 0.08, 2.62), rot=(0, 0, _RZ["N"]), w=0.42, h=0.26)
    _ceiling_kit(g, M, H, [(-2.6, 0.0, "diff"), (2.2, 0.0, "diff"),
                           (-0.4, -1.30, "sprk"), (-1.1, 1.35, "smoke"),
                           (1.6, -1.55, "spkr"), (3.15, 1.85, "dome")])
    ceiling_services(g, M, -1.9, 1.9, x=-4.05, z=H - 0.26, n_pipe=2, side=1)

    # ---- 光：南窗的路灯橙压过头顶那条冷白；出口绿只在北门洞上方一小块。
    three_light(g, M, gl,
                # 灯带顺着 9 米长向排，跟镜头同轴 —— 一条亮、一条灭，
                # 灭的那条在近处只剩个黑壳，正好压住画面上沿
                leds=[dict(loc=(-2.30, 0.10, H - 0.20), len=4.2, axis="x",
                           e=138),
                      # 别再往东挪：灯壳伸到 x=3.7 时离镜头只剩 0.55 米，
                      # clearance() 会报"镜头被挡住"
                      dict(loc=(1.45, 0.10, H - 0.20), len=3.0, axis="x", e=0,
                           on=False)],
                # 出口灯压到 e=18 并挪到门洞正上方：摆在茶水间那一段的话，
                # 一整片绿会糊在料理台和吊柜上，中轴的暖调当场破功。
                exits=[dict(loc=(0.30, hd - 0.10, 2.55), e=18)],
                street=dict(loc=(0.4, -hd - 2.6, 2.85), rot=(62, 0, 0),
                            size=(8.0, 3.2), e=980))
    # 低角度的第二盏，专门把窗棂影拉长到木地板上
    street_light(g, (-2.2, -hd - 1.9, 1.35), energy=380, size=(2.2, 1.4),
                 rot=(80, 0, -14), collection=gl)
    # 吊柜下的灯管（属于料理台这件家具，不是房间的顶灯）
    area("cab_under", (-2.75, 1.86, 1.53), rot=(0, 0, 0), size=(2.4, 0.34),
         energy=46, color=(1.00, 0.82, 0.60), collection=gl)
    # 北门洞后面那截"走廊"里点一盏暖的。不点的话洞口是一块 2 米高的纯黑，
    # 在画面右侧读成一个洞而不是一条路。
    area("hub_beyond", (0.0, hd + 0.95, 2.30), size=(1.6, 1.2), energy=70,
         color=P["street"], collection=gl)

    cctv((4.22, -0.25, 2.88), (-3.20, 0.25, 1.02), focal=20.0)
    return finish("rest",
                  [(-1.05, -0.95, 0), (0.95, 0.95, 0), (-3.35, 0.35, 0),
                   (2.35, -0.85, 0)],
                  hdri_str=0.16, exposure=-0.22)


# ================================================================ 注册表
ROOMS = {"lobby": f2_lobby, "hub": f2_hub, "rest": f2_rest}

print("[f2_axis] 中轴三间已载入：lobby / hub / rest")
