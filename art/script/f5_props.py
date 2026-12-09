# -*- coding: utf-8 -*-
"""
f5_props.py —— 5F 员工宿舍**往屋里塞什么**

`build_f5.py` 管外壳、窗、灯、相机、渲染参数；这个文件管内容。
一个 `kind` 一个函数，`fill()` 分发。21 间屋归 12 类：

    lobby   宿管台        玩家的落点，全层唯一有人值守的地方
    wash    洗衣房        一排洗衣机 + 折衣台
    mess    公共茶水间    开水器 / 冰箱 / 一张桌子
    rec     活动室        乒乓球台 + 沙发 + 电视
    corr    北/中通道     六段，门牌 + 消防栓 + 一支坏掉的灯
    dorm    寝室 501-504  上下铺 + 书桌 + 柜子，四间**必须各不一样**
    stair   东/西楼梯厅   贯通两条通道的两根立柱
    bath    公共盥洗室    洗手台一排 + 淋浴隔间
    dry     晾晒间        绳子上挂满衣服，湿度大
    cine    员工影厅 506  **正式员工专属**（geom 的 PRIV）
    dream   梦境测试房 505 **牛牛妈在这儿**（geom 的 DREAM）
    ele     电梯          从 4F 上来的那台

## 两条硬规矩（跟 4F 一字不差）

### 1. 别挡住门

点击式移动下门就是按钮。任何家具挡在相机和门之间，`build_f5.shoot()`
的射线自检就会报「门 X 被 Y 挡住」。大件一律沿墙摆，
门前 1.2 m 留空 —— `free()` 把这条写成了函数，摆之前问一句。

### 2. 房间中心必须是空的

全景相机站在**房间正中**、眼高 1.62。摆在原点的东西会把镜头埋进去，
渲出来是一张糊脸的贴图。所以每一间的正中都是通道或者空地。

## 这一层的光是什么样的

三光对撞（memory/art-style-night-campus）：

    冷白 LED   顶灯 / 洗衣房 / 盥洗室，宿舍楼通宵不关的那种
    应急绿     出口牌 + 楼梯厅
    路灯橙     窗外那盏斜着打进来（build_f5.window）

**每间屋都至少留一支坏灯或者一支关着的灯**：一排整整齐齐全亮的灯管
读起来像展厅，读不出"半夜三点的宿舍楼"。
"""

import importlib
import math
import random
import sys

sys.path.insert(0, r"D:/godot/project/exp/art/script")

import _lib
importlib.reload(_lib)
from _lib import *          # noqa: F403
import _kit
importlib.reload(_kit)
from _kit import *          # noqa: F403


## 每一类的 (地面, 墙, 天花) 材质。
##
## 宿舍不是车间也不是办公楼：地面是塑胶地板（`floor_rubber`）或者水磨石，
## 墙是白涂料，天花是矿棉板吊顶（`perf` 那张穿孔最接近）。
## 湿区（盥洗 / 洗衣 / 晾晒）换成瓷砖 —— 那才是能冲洗的做法。
FINISH = {
    "lobby": ("floor_tile", "white", "perf"),
    "wash":  ("floor_tile", "tile_wall", "perf"),
    "mess":  ("floor_tile", "white", "perf"),
    "rec":   ("floor_wood", "white", "perf"),
    "corr":  ("floor_rubber", "white", "perf"),
    "dorm":  ("floor_rubber", "white", "perf"),
    "stair": ("floor", "concrete", "concrete2"),
    "bath":  ("floor_tile", "tile_wall", "perf"),
    "dry":   ("floor_tile", "tile_wall", "perf"),
    # 影厅：**吊顶拆了**，露到结构底；墙面包黑吸音棉，地面铺深色地毯
    "cine":  ("carpet", "acoustic", "concrete2"),
    # 梦境测试房：医疗级的白 —— 塑胶地板 + 洁净墙板，跟隔壁影厅的黑是**对撞**
    "dream": ("floor_rubber", "clean", "clean"),
    # 电梯轿厢：**拉丝不锈钢**。上一版用 alu_dark（底色 0.085）当墙和顶，
    # 渲出来整个轿厢是一片黑 —— 而电梯恰恰是这栋楼里最亮的地方。
    "ele":   ("floor_tile", "alu", "white"),
}

## 门前留空的半径（米）。大件不许摆进这个圈。
DOOR_KEEP = 1.20


def extra_mats(M):
    """宿舍专用、`_kit.mats_all()` 里没有的几种。**幂等** —— 每间屋都会调一次。"""
    if "carpet" not in M:
        # 影厅地毯：深酒红。整间屋只有银幕和它有颜色，
        # 而地毯是**被银幕照亮**的那一块 —— 反光偏红，人脸就有电影院的味道。
        M["carpet"] = mat("mat_f5_carpet", (0.085, 0.030, 0.034), rough=0.96,
                          spec=0.08)
    if "acoustic" not in M:
        # 吸音棉墙板：近黑的深灰，粗糙度拉满。**不能用 black** ——
        # 纯黑的墙在 AgX 下是一整片死区，银幕一亮就成了"漂浮的矩形"。
        M["acoustic"] = mat("mat_f5_acoustic", (0.048, 0.046, 0.050),
                            rough=0.98, spec=0.04)
    if "clean" not in M:
        # 洁净墙板：偏冷的白，光滑。梦境测试房整间是这个 ——
        # 隔壁影厅越黑，这间越白，两扇门挨着开在同一条走廊上。
        M["clean"] = mat("mat_f5_clean", (0.585, 0.600, 0.612), rough=0.28,
                         spec=0.55)
    if "screen_lit" not in M:
        # 银幕：**这是影厅的主光源**。冷白偏蓝，强度给到能照亮前三排。
        M["screen_lit"] = mat_emit("mat_f5_screen", (0.62, 0.72, 0.92), 2.6,
                                   base=(0.30, 0.32, 0.36))
    if "scope" not in M:
        # 仪器屏：青绿的示波器色。梦境测试房里那几块屏就是这个色。
        M["scope"] = mat_emit("mat_f5_scope", (0.18, 0.86, 0.62), 2.0,
                              base=(0.02, 0.06, 0.05))
    if "linen" not in M:
        M["linen"] = mat("mat_f5_linen", (0.400, 0.405, 0.392), rough=0.94,
                         spec=0.10)
    if "blanket" not in M:
        M["blanket"] = mat("mat_f5_blanket", (0.150, 0.175, 0.205), rough=0.95,
                           spec=0.08)
    if "wire" not in M:
        # 线束：哑光深灰。**不用 black** —— 全黑的线在白墙前是一道
        # 没有厚度的剪影，看不出是根管子。
        M["wire"] = mat("mat_f5_wire", (0.055, 0.058, 0.062), rough=0.72,
                        spec=0.25)
    if "amber" not in M:
        M["amber"] = mat_emit("mat_f5_amber", (1.00, 0.62, 0.18), 1.6,
                              base=(0.10, 0.05, 0.01))
    # ---- 2026-09-05 细节层新加的四种（用户令：加强细节和物品数量）
    if "enamel" not in M:
        # 家电白。**不能拿 M["white"] 顶** —— 那是墙的白涂料 PBR，
        # 粗糙度 0.9 带灰泥纹理，套在洗衣机上是一台"水泥做的洗衣机"。
        M["enamel"] = mat("mat_f5_enamel", (0.610, 0.618, 0.615), rough=0.20,
                          spec=0.68)
    if "carton" not in M:
        M["carton"] = mat("mat_f5_carton", (0.230, 0.148, 0.082), rough=0.94,
                          spec=0.08)
    if "wet" not in M:
        # 地上的水。**两头都试过了，都不对**（2026-09-05）：
        #   0.028 / 粗糙 0.05  -> 一面镜子，照着黑天花板 = 地上三个黑窟窿
        #   0.120 / 粗糙 0.14  -> 照着亮瓷砖和顶灯 = 地上三摊水银
        # 湿地面的正确读法是"这块比旁边深一点、而且反光是糊的"，
        # 所以底色要比干地板**暗**、粗糙度要够高才糊得开。
        M["wet"] = mat("mat_f5_wet", (0.072, 0.077, 0.081), rough=0.26,
                       spec=0.72)
    if "yellow" not in M:
        # 安全黄。**调色板里没有**（accent 是青蓝、accent2 是橙），
        # 而"小心地滑"那块牌子不黄就不是那块牌子。
        M["yellow"] = mat("mat_f5_yellow", (0.720, 0.530, 0.040), rough=0.42,
                          spec=0.45)
    if "net" not in M:
        # 蚊帐。**必须半透**：不透的话上铺就是个白盒子，而蚊帐的全部意思
        # 就是"看得见里面有东西，但看不清"。
        #
        # **高光必须压到接近 0**（第一版给了 0.10）：一片平的半透材质只要
        # 带一点镜面，在顶灯下就是一块亮边的板 —— 游戏里截出来是个玻璃箱子，
        # 不是纱帐（2026-09-05）。纱的读法靠的是"透 + 一点点脏 + 有褶"。
        M["net"] = mat("mat_f5_net", (0.520, 0.522, 0.505), rough=0.94,
                       spec=0.02, alpha=0.24)
    if "denim" not in M:
        M["denim"] = mat("mat_f5_denim", (0.085, 0.115, 0.180), rough=0.90,
                         spec=0.12)
    return M


# ================================================================ 通用
def door_pts(W, D, ds):
    """每扇门在房间局部坐标里的位置（只要 x/y）。"""
    out = []
    for d in ds:
        wall, at = d["wall"], d["at"]
        if wall == "N":
            out.append((at, D / 2.0))
        elif wall == "S":
            out.append((at, -D / 2.0))
        elif wall == "W":
            out.append((-W / 2.0, at))
        else:
            out.append((W / 2.0, at))
    return out


def aisle_clear(p, dps):
    """这点离最近的门有多远（米）。"""
    if not dps:
        return 99.0
    return min(math.hypot(p[0] - q[0], p[1] - q[1]) for q in dps)


def los_clear(p, dps, r=0.55):
    """这点是不是**不挡在"相机 -> 门"那条线上**。

    "离门远"和"不挡门"是两回事：走廊尽头的柱子离门六米，但正好蹲在
    连线中间，一样什么都看不见。这里查的是点到线段的垂距。
    """
    for q in dps:
        L2 = q[0] * q[0] + q[1] * q[1]
        if L2 < 1e-9:
            continue
        t = max(0.0, min(1.0, (p[0] * q[0] + p[1] * q[1]) / L2))
        dx, dy = p[0] - q[0] * t, p[1] - q[1] * t
        if math.hypot(dx, dy) < r:
            return False
    return True


def free(p, dps, keep=DOOR_KEEP, r=0.55):
    """摆大件之前一律问这一句：既不堵门口，也不挡视线。"""
    return aisle_clear(p, dps) >= keep and los_clear(p, dps, r)


def exit_lamp(g, gl, M, loc, rot=(0, 0, 0), energy=8.0):
    """出口牌。绿是这栋楼的三光之一，全楼层通用。"""
    exit_sign(g, M, loc, rot=rot, energy=energy, lights_collection=gl)


def cable(g, M, pts, r=0.028, key="wire", name="cab"):
    """一条走折线的线束。`pts` 是一串 3D 点，段与段之间补一颗小球当关节。

    **必须补关节**：两根圆柱直接对接，拐角处会露出两个空心的斜切面，
    在 2880 宽的全景上看得很清楚 —— 读作"线断了"。
    """
    for i in range(len(pts) - 1):
        rot, L = _kit._aim(pts[i], pts[i + 1])
        if L < 1e-4:
            continue
        mid = tuple((pts[i][j] + pts[i + 1][j]) / 2.0 for j in range(3))
        cyl("%s_s%d" % (name, i), r=r, h=L, loc=mid, rot=rot,
            material=M[key], collection=g, verts=10)
    for i, p in enumerate(pts[1:-1], start=1):
        sphere("%s_j%d" % (name, i), r=r * 1.05, loc=p, material=M[key],
               collection=g)


# ================================================================ 小物件库
## 用户令 2026-09-05：「全部图片加强细节和物品数量，比如洗衣房要有洗衣机」。
##
## 这一段是为那句话加的。原来每间屋的东西都是**现场用 box/cyl 拼**的，
## 于是「一台洗衣机」在洗衣房里就是一个白方块加一个小黑圆片 ——
## 尺寸对、位置对，但渲出来读不出是洗衣机（用户第一眼就说「要有洗衣机」，
## 而那间屋里明明摆着十一台）。
##
## 结论不是「多摆几个方块」，是**每个物件得有让人认出它的那两三个特征**：
## 洗衣机是大玻璃圆门 + 斜面控制板 + 洗涤剂抽屉；水桶是上大下小 + 提梁；
## 纸箱是压痕 + 胶带。这一段就是把那些特征一次做对，房间里直接调。


def _rot_z(deg):
    return (0.0, 0.0, deg)


def _off(loc, rot_deg, du=0.0, dv=0.0, dz=0.0):
    """绕 Z 转过 `rot_deg` 之后，沿物件自己的横 / 纵 / 竖方向偏移。"""
    a = math.radians(rot_deg)
    ca, sa = math.cos(a), math.sin(a)
    return (loc[0] + du * ca - dv * sa, loc[1] + du * sa + dv * ca,
            loc[2] + dz)


def washer(g, M, loc, rot=0.0, w=0.60, d=0.62, h=0.85, ajar=0.0, lit=None,
           key="enamel", name="wm"):
    """一台滚筒洗衣机。`loc` 是**机脚落地点**（x, y, 0），机器朝 +v 方向开门。

    认出它靠三样，一样都不能省：
      1. 那扇**大玻璃圆门**（直径 0.34）—— 只有洗衣机长这样
      2. 上面那块**斜的控制板** + 一个旋钮 + 一小条显示屏
      3. 左上角抽出来一截的**洗涤剂抽屉**

    `ajar > 0` 门开着（洗完没人收）；`lit` 给颜色就是那台还在转的。
    """
    x, y, _z = loc
    hw, hd = w / 2.0, d / 2.0
    R = _rot_z(rot)
    box(name, (hw, hd, h / 2.0 - 0.03), loc=(x, y, h / 2.0 + 0.03), rot=R,
        material=M[key], collection=g, bevel=0.012)
    # 机脚：底下那 3 厘米的暗缝，机器才没长在地里
    for du, dv in ((-hw + 0.06, -hd + 0.06), (hw - 0.06, -hd + 0.06),
                   (-hw + 0.06, hd - 0.06), (hw - 0.06, hd - 0.06)):
        p = _off((x, y, 0.0), rot, du, dv)
        cyl("%s_ft%d%d" % (name, int(du * 100), int(dv * 100)), r=0.022,
            h=0.06, loc=(p[0], p[1], 0.03), material=M["plastic_d"],
            collection=g, verts=6)
    # 面板：上面 0.16 那一条压成斜面
    box(name + "_pn", (hw - 0.02, 0.012, 0.075),
        loc=_off((x, y, h - 0.10), rot, 0.0, hd + 0.005), rot=(-14, 0, rot),
        material=M["alu_dark"], collection=g, bevel=0.004)
    cyl(name + "_kn", r=0.032, h=0.022, rot=(76, 0, rot),
        loc=_off((x, y, h - 0.10), rot, -hw + 0.11, hd + 0.022),
        material=M["plastic"], collection=g, verts=14)
    box(name + "_dsp", (0.055, 0.006, 0.016),
        loc=_off((x, y, h - 0.10), rot, hw - 0.16, hd + 0.020),
        rot=(-14, 0, rot),
        material=M["led_grn"] if lit else M["plastic_d"], collection=g)
    # 洗涤剂抽屉：**抽出来一截**，那道口子比什么都像洗衣机
    box(name + "_drw", (hw * 0.42, 0.055, 0.038),
        loc=_off((x, y, h - 0.245), rot, -hw * 0.45, hd + 0.045), rot=R,
        material=M[key], collection=g, bevel=0.006)
    box(name + "_drh", (hw * 0.30, 0.010, 0.012),
        loc=_off((x, y, h - 0.245), rot, -hw * 0.45, hd + 0.102), rot=R,
        material=M["alu_dark"], collection=g)
    # 圆门：外圈铬边 + 深玻璃 + 里面那个滚筒的暗。
    # **这是认出洗衣机的那一样东西**，别的都可以糊，这个不行。
    cz = h * 0.47
    arm = hw - 0.06                      # 铰链到门心的距离
    A = math.radians(ajar)
    du = -arm + arm * math.cos(A)        # 绕左侧铰链转出来
    dv = hd + arm * math.sin(A)
    base = _off((x, y, cz), rot, du, dv)
    cyl(name + "_ring", r=0.185, h=0.055, rot=(90, 0, rot + ajar),
        loc=base, material=M["alu"], collection=g, verts=26)
    cyl(name + "_gl", r=0.150, h=0.030, rot=(90, 0, rot + ajar),
        loc=_off(base, rot + ajar, 0.0, 0.018), material=M["glass_dark"],
        collection=g, verts=26)
    # 滚筒：门开着时露出来，关着时透过玻璃看见一点暗
    cyl(name + "_drum", r=0.150, h=0.18, rot=(90, 0, rot),
        loc=_off((x, y, cz), rot, 0.0, hd - 0.13), material=M["black"],
        collection=g, verts=22)
    return name


def dryer_stack(g, M, loc, rot=0.0, w=0.60, d=0.60, name="dy"):
    """叠起来的两台烘干机。上面那台的门是开的 —— 一排全关着太整齐。"""
    washer(g, M, loc, rot=rot, w=w, d=d, h=0.82, name=name + "_lo")
    washer(g, M, (loc[0], loc[1], 0.86), rot=rot, w=w, d=d, h=0.78,
           ajar=34.0, name=name + "_hi")
    # 叠装支架那条缝
    box(name + "_gap", (w / 2.0, d / 2.0, 0.02),
        loc=_off((loc[0], loc[1], 0.85), rot), rot=_rot_z(rot),
        material=M["alu_dark"], collection=g)
    return name


def basket(g, M, loc, rot=0.0, w=0.34, d=0.26, h=0.26, key="accent",
           full=True, seed=3, name="bskt"):
    """塑料洗衣篮：四面**带镂空条**的框 + 一堆衣服冒出来。

    镂空是关键 —— 实心的就是个盒子，有横条才是篮子。
    """
    x, y, _z = loc
    R = _rot_z(rot)
    hw, hd = w / 2.0, d / 2.0
    for i in range(4):                    # 四面各三条横板
        for k in range(3):
            zz = 0.045 + k * (h - 0.07) / 2.0
            if i < 2:
                box("%s_r%d%d" % (name, i, k), (hw, 0.010, 0.026),
                    loc=_off((x, y, zz), rot, 0.0, (hd if i else -hd)), rot=R,
                    material=M[key], collection=g)
            else:
                box("%s_r%d%d" % (name, i, k), (0.010, hd, 0.026),
                    loc=_off((x, y, zz), rot, (hw if i == 3 else -hw), 0.0),
                    rot=R, material=M[key], collection=g)
    box(name + "_b", (hw, hd, 0.008), loc=_off((x, y, 0.012), rot), rot=R,
        material=M[key], collection=g)
    for du, dv in ((-hw, -hd), (hw, -hd), (-hw, hd), (hw, hd)):
        p = _off((x, y, h / 2.0), rot, du, dv)
        box("%s_c%d%d" % (name, int(du * 100), int(dv * 100)),
            (0.014, 0.014, h / 2.0), loc=p, rot=R, material=M[key],
            collection=g)
    if full:
        rng = random.Random(seed)
        for i in range(4):
            box("%s_cl%d" % (name, i),
                (rng.uniform(0.08, 0.14), rng.uniform(0.07, 0.11),
                 rng.uniform(0.035, 0.06)),
                loc=_off((x, y, h - 0.02 + i * 0.035), rot,
                         rng.uniform(-0.07, 0.07), rng.uniform(-0.05, 0.05)),
                rot=_rot_z(rot + rng.uniform(-35, 35)),
                material=M[rng.choice(["linen", "blanket", "felt", "accent2"])],
                collection=g, bevel=0.02)
    return name


def bottle(g, M, loc, h=0.26, r=0.045, key="accent", cap="plastic_d",
           name="btl"):
    """一只塑料瓶（洗衣液 / 洗洁精 / 矿泉水）。瓶身 + 收口 + 盖。"""
    x, y, z = loc
    cyl(name, r=r, h=h * 0.72, loc=(x, y, z + h * 0.36), material=M[key],
        collection=g, verts=14)
    cone(name + "_n", r1=r, r2=r * 0.42, h=h * 0.20,
         loc=(x, y, z + h * 0.82), material=M[key], collection=g)
    cyl(name + "_c", r=r * 0.44, h=h * 0.10, loc=(x, y, z + h * 0.96),
        material=M[cap], collection=g, verts=12)
    return name


def carton(g, M, loc, size=(0.26, 0.20, 0.18), rot=0.0, taped=True,
           name="ctn"):
    """纸箱。**压痕和胶带**才让它不是个棕色方块。"""
    x, y, z = loc
    R = _rot_z(rot)
    box(name, size, loc=(x, y, z + size[2]), rot=R, material=M["carton"],
        collection=g, bevel=0.006)
    if taped:
        box(name + "_t", (size[0] * 0.12, size[1] + 0.002, 0.002),
            loc=(x, y, z + size[2] * 2 + 0.001), rot=R,
            material=M["plastic"], collection=g)
        box(name + "_f", (size[0] + 0.002, size[1] * 0.10, 0.0015),
            loc=(x, y, z + size[2] * 2 + 0.001), rot=R,
            material=M["carton"], collection=g)
    return name


def stool(g, M, loc, rot=0.0, key="plastic", h=0.42, name="stl"):
    """塑料圆凳。宿舍楼里最多的一件家具。"""
    x, y, z = loc
    cyl(name, r=0.15, h=0.030, loc=(x, y, z + h), material=M[key],
        collection=g, verts=18)
    for i in range(3):
        a = math.radians(rot + i * 120)
        cyl("%s_l%d" % (name, i), r=0.014, h=h,
            loc=(x + math.cos(a) * 0.105, y + math.sin(a) * 0.105, z + h / 2),
            rot=(math.degrees(math.atan2(0.02, 1)) * math.sin(a) * 6,
                 -math.degrees(math.atan2(0.02, 1)) * math.cos(a) * 6, 0),
            material=M[key], collection=g, verts=8)
    return name


def bucket(g, M, loc, r=0.135, h=0.24, key="accent", name="bkt"):
    """水桶：**上大下小**（这是它跟圆筒的区别）+ 一根提梁。"""
    x, y, z = loc
    cone(name, r1=r * 0.78, r2=r, h=h, loc=(x, y, z + h / 2.0),
         material=M[key], collection=g)
    torus(name + "_rim", R=r - 0.008, r=0.008, loc=(x, y, z + h),
          material=M[key], collection=g)
    torus(name + "_hd", R=r * 0.92, r=0.005, rot=(90, 0, 0),
          loc=(x, y, z + h + 0.02), material=M["steel"], collection=g)
    return name


def mug(g, M, loc, key="white", name="mug"):
    """搪瓷缸子。杯身 + 一只把手。"""
    x, y, z = loc
    cyl(name, r=0.042, h=0.095, loc=(x, y, z + 0.048), material=M[key],
        collection=g, verts=14)
    torus(name + "_h", R=0.030, r=0.006, rot=(0, 90, 0),
          loc=(x + 0.050, y, z + 0.055), material=M[key], collection=g)
    return name


def wall_shelf(g, M, loc, rot=(0, 0, 0), w=0.90, d=0.24, tiers=2, gap=0.30,
               name="wsh"):
    """壁挂搁板（几层 + 两个三角托）。墙上有东西可摆，屋子立刻满。"""
    for k in range(tiers):
        z = loc[2] + k * gap
        box("%s_%d" % (name, k), (w / 2.0, d / 2.0, 0.010),
            loc=_kit._wall((loc[0], loc[1], z), rot, 0.0, out=d / 2.0),
            rot=rot, material=M["ply"], collection=g, bevel=0.004)
        for du in (-w / 2.0 + 0.09, w / 2.0 - 0.09):
            box("%s_b%d%d" % (name, k, int(du * 100)), (0.010, d / 2.0 - 0.02,
                                                        0.045),
                loc=_kit._wall((loc[0], loc[1], z - 0.048), rot, du,
                               out=d / 2.0 - 0.02),
                rot=(rot[0] + 20, rot[1], rot[2]), material=M["steel"],
                collection=g)
    return name


def towel(g, M, loc, rot=(0, 0, 0), w=0.22, h=0.42, key="linen", name="twl"):
    """挂着的毛巾（挂钩 + 一片略微弯的布）。"""
    cyl(name + "_hk", r=0.008, h=0.05, rot=(90 + rot[0], rot[1], rot[2]),
        loc=_kit._wall(loc, rot, 0.0, out=0.025), material=M["steel"],
        collection=g, verts=8)
    box(name, (w / 2.0, 0.014, h / 2.0),
        loc=_kit._wall((loc[0], loc[1], loc[2] - h / 2.0 - 0.03), rot, 0.0,
                       out=0.038),
        rot=(rot[0] + 2, rot[1], rot[2]), material=M[key], collection=g,
        bevel=0.008)
    return name


def curtain(g, M, p0, p1, z0, z1, folds=7, key="linen", amp=0.030,
            name="cur"):
    """一片有褶的布（床帘 / 淋浴帘 / 遮光帘）。

    **必须做褶**：一块平板在全景里就是一块色卡，做成一排交错的窄条
    才有布的样子，而且褶的阴影会把它跟背后的墙分开。
    """
    x0, y0 = p0
    x1, y1 = p1
    L = math.hypot(x1 - x0, y1 - y0)
    if L < 0.05:
        return name
    ang = math.degrees(math.atan2(y1 - y0, x1 - x0))
    nx, ny = -(y1 - y0) / L, (x1 - x0) / L
    for i in range(folds):
        f = (i + 0.5) / folds
        cx, cy = x0 + (x1 - x0) * f, y0 + (y1 - y0) * f
        o = amp * (1 if i % 2 else -1)
        box("%s_%d" % (name, i), (L / folds * 0.62, 0.012, (z1 - z0) / 2.0),
            loc=(cx + nx * o, cy + ny * o, (z0 + z1) / 2.0),
            rot=(0, 0, ang), material=M[key], collection=g, bevel=0.006)
    return name


def puddle(g, M, loc, r=0.35, name="pud"):
    """地上一摊水。**这是最便宜的"有人刚来过"** —— 它把顶灯反成一块亮斑，
    而干地面是哑的，一眼看出湿区跟别处不一样。"""
    cyl(name, r=r, h=0.002, loc=(loc[0], loc[1], 0.0035), material=M["wet"],
        collection=g, verts=20)
    return name


def wet_sign(g, M, loc, rot=0.0, name="wet"):
    """黄色人字形"小心地滑"牌。两片斜板 —— **不写字**（界面文字一律 Label）。"""
    x, y, z = loc
    for sb in (-1, 1):
        box("%s_%d" % (name, sb), (0.14, 0.012, 0.30),
            loc=_off((x, y, z + 0.30), rot, 0.0, sb * 0.075),
            rot=(sb * 14, 0, rot), material=M["yellow"], collection=g,
            bevel=0.008)
    return name


def hose_reel(g, M, loc, rot=(0, 0, 0), name="hrl"):
    """消防软管卷盘（红柜 + 里面那卷管）。走廊上的红色只该是它和灭火器。"""
    box(name, (0.19, 0.10, 0.24), loc=loc, rot=rot, material=M["red"],
        collection=g, bevel=0.012)
    torus(name + "_c", R=0.115, r=0.032,
          loc=_kit._wall(loc, rot, 0.0, out=0.06),
          rot=(90 + rot[0], rot[1], rot[2]), material=M["plastic_d"],
          collection=g)
    box(name + "_g", (0.012, 0.008, 0.055),
        loc=_kit._wall(loc, rot, 0.155, out=0.02), rot=rot,
        material=M["alu"], collection=g)
    return name


def pin_photos(g, M, loc, rot=(0, 0, 0), n=5, seed=4, spread=(0.34, 0.22),
               name="ph"):
    """墙上用胶带贴的一小片照片。歪一点，别对齐 —— 对齐了就是展板。"""
    rng = random.Random(seed)
    for i in range(n):
        w = rng.uniform(0.045, 0.075)
        h = w * rng.uniform(1.1, 1.5)
        box("%s%d" % (name, i), (w, 0.0015, h),
            loc=_kit._wall(loc, rot, rng.uniform(-spread[0], spread[0]),
                           out=0.004, v=rng.uniform(-spread[1], spread[1])),
            rot=(rot[0], rot[1], rot[2] + rng.uniform(-6, 6)),
            material=M[rng.choice(["paper", "accent2", "linen", "accent"])],
            collection=g)
    return name


def water_dispenser(g, M, loc, rot=0.0, name="wd"):
    """饮水机：机身 + 上面那只倒扣的大桶 + 两个龙头（红蓝）。"""
    x, y, z = loc
    R = _rot_z(rot)
    box(name, (0.16, 0.16, 0.48), loc=(x, y, z + 0.48), rot=R,
        material=M["enamel"], collection=g, bevel=0.014)
    cyl(name + "_b", r=0.135, h=0.42, loc=(x, y, z + 1.19),
        material=M["glass_dark"], collection=g, verts=20)
    cone(name + "_n", r1=0.135, r2=0.05, h=0.10, loc=(x, y, z + 0.98),
         rot=(180, 0, 0), material=M["glass_dark"], collection=g)
    for k, (du, key) in enumerate(((-0.05, "red"), (0.05, "accent2"))):
        box("%s_t%d" % (name, k), (0.018, 0.030, 0.022),
            loc=_off((x, y, z + 0.74), rot, du, 0.17), rot=R,
            material=M[key], collection=g)
    cyl(name + "_tray", r=0.09, h=0.012, loc=_off((x, y, z + 0.50), rot, 0.0,
                                                  0.15),
        material=M["alu"], collection=g, verts=14)
    return name


def microwave(g, M, loc, rot=0.0, name="mw"):
    """微波炉：黑玻璃门 + 一条把手 + 右边一块面板。"""
    x, y, z = loc
    R = _rot_z(rot)
    box(name, (0.25, 0.19, 0.14), loc=(x, y, z + 0.14), rot=R,
        material=M["alu_dark"], collection=g, bevel=0.008)
    box(name + "_gl", (0.155, 0.006, 0.095),
        loc=_off((x, y, z + 0.145), rot, -0.06, 0.19), rot=R,
        material=M["glass_dark"], collection=g)
    box(name + "_h", (0.012, 0.020, 0.105),
        loc=_off((x, y, z + 0.145), rot, 0.095, 0.202), rot=R,
        material=M["alu"], collection=g)
    box(name + "_p", (0.030, 0.005, 0.030),
        loc=_off((x, y, z + 0.175), rot, 0.165, 0.192), rot=R,
        material=M["led_red"], collection=g)
    return name


def fan_stand(g, M, loc, rot=0.0, key="enamel", name="fan"):
    """落地扇：底盘 + 立杆 + 网罩 + 三片扇叶。宿舍楼夏天的标配。"""
    x, y, z = loc
    cyl(name + "_b", r=0.17, h=0.03, loc=(x, y, z + 0.015), material=M[key],
        collection=g, verts=18)
    cyl(name + "_p", r=0.018, h=0.85, loc=(x, y, z + 0.44), material=M["alu"],
        collection=g, verts=10)
    hz = z + 0.95
    cyl(name + "_hb", r=0.055, h=0.10, rot=(90, 0, rot), loc=(x, y, hz),
        material=M[key], collection=g, verts=14)
    for i in range(3):
        box("%s_bl%d" % (name, i), (0.115, 0.006, 0.045),
            loc=_off((x, y, hz), rot, 0.0, 0.06),
            rot=(0, i * 60, rot), material=M["plastic"], collection=g)
    torus(name + "_cg", R=0.155, r=0.006, rot=(90, 0, rot),
          loc=_off((x, y, hz), rot, 0.0, 0.09), material=M["steel"],
          collection=g)
    for i in range(6):
        box("%s_wr%d" % (name, i), (0.152, 0.003, 0.003),
            loc=_off((x, y, hz), rot, 0.0, 0.09), rot=(0, i * 30, rot),
            material=M["steel"], collection=g)
    return name


def cabinet_run(g, M, loc, rot=(0, 0, 0), w=1.8, h=0.62, d=0.32, doors=3,
                key="enamel", name="cab"):
    """壁挂吊柜一排。柜门之间那道缝 + 一条把手 = 认得出是柜子。"""
    box(name, (w / 2.0, d / 2.0, h / 2.0),
        loc=_kit._wall(loc, rot, 0.0, out=d / 2.0), rot=rot, material=M[key],
        collection=g, bevel=0.006)
    step = w / doors
    for i in range(doors):
        du = -w / 2.0 + (i + 0.5) * step
        box("%s_d%d" % (name, i), (step / 2.0 - 0.006, 0.010, h / 2.0 - 0.008),
            loc=_kit._wall(loc, rot, du, out=d + 0.004), rot=rot,
            material=M[key], collection=g, bevel=0.004)
        box("%s_h%d" % (name, i), (0.008, 0.014, 0.055),
            loc=_kit._wall(loc, rot, du + step * 0.34, out=d + 0.018,
                           v=-h * 0.28),
            rot=rot, material=M["alu"], collection=g)
    return name


def utility_sink(g, M, loc, rot=0.0, w=0.56, d=0.44, name="usink"):
    """拖布池：一个深瓷盆 + 墙上下来的水管 + 一个长柄龙头。"""
    x, y, z = loc
    R = _rot_z(rot)
    box(name, (w / 2.0, d / 2.0, 0.13), loc=(x, y, z + 0.62), rot=R,
        material=M["enamel"], collection=g, bevel=0.014)
    box(name + "_in", (w / 2.0 - 0.05, d / 2.0 - 0.05, 0.10),
        loc=(x, y, z + 0.66), rot=R, material=M["plastic_d"], collection=g)
    for du in (-w / 2.0 + 0.07, w / 2.0 - 0.07):
        cyl("%s_l%d" % (name, int(du * 100)), r=0.018, h=0.49,
            loc=_off((x, y, z + 0.245), rot, du, 0.0), material=M["steel"],
            collection=g, verts=8)
    cyl(name + "_tp", r=0.014, h=0.30,
        loc=_off((x, y, z + 0.90), rot, 0.0, d / 2.0 - 0.02),
        material=M["steel"], collection=g, verts=10)
    cyl(name + "_sp", r=0.011, h=0.16, rot=(90, 0, rot),
        loc=_off((x, y, z + 1.03), rot, 0.0, d / 2.0 - 0.09),
        material=M["steel"], collection=g, verts=10)
    return name


def floor_grate(g, M, loc, w=0.22, bars=5, name="grt"):
    """地漏箅子。一块平的圆片读不出是地漏，**要有条缝**。"""
    x, y = loc[0], loc[1]
    box(name, (w / 2.0 + 0.02, w / 2.0 + 0.02, 0.006), loc=(x, y, 0.004),
        material=M["alu"], collection=g)
    box(name + "_p", (w / 2.0, w / 2.0, 0.004), loc=(x, y, 0.003),
        material=M["black"], collection=g)
    for i in range(bars):
        v = -w / 2.0 + (i + 0.5) * (w / bars)
        box("%s_b%d" % (name, i), (w / 2.0, w / bars * 0.30, 0.005),
            loc=(x, y + v, 0.006), material=M["alu"], collection=g)
    return name


def duct(g, M, p0, p1, w=0.30, h=0.22, key="alu", name="dct"):
    """一段方形风管（带法兰）。天花板上有它，屋子才像有设备在跑。"""
    rot, L = _kit._aim(p0, p1)
    if L < 0.05:
        return name
    mid = tuple((p0[i] + p1[i]) / 2.0 for i in range(3))
    box(name, (w / 2.0, h / 2.0, L / 2.0), loc=mid, rot=rot,
        material=M[key], collection=g)
    for f in (0.28, 0.72):
        p = tuple(p0[j] + (p1[j] - p0[j]) * f for j in range(3))
        box("%s_f%d" % (name, int(f * 100)),
            (w / 2.0 + 0.018, h / 2.0 + 0.018, 0.012), loc=p, rot=rot,
            material=M[key], collection=g)
    return name


def switches_by_doors(g, M, W, D, ds, z=1.28):
    """每扇门**里侧**贴一个灯开关。

    真实感这件事上性价比最高的一件：一面三米高的白墙上有没有那个四厘米的
    小方块，观感差得很远。而且它天然摆在门边 —— 不用挑位置。
    """
    from build_f5 import _wp
    rotm = {"N": 0.0, "S": 180.0, "E": -90.0, "W": 90.0}
    for i, d in enumerate(ds):
        u = d["w"] / 2.0 + 0.22
        p = _wp(d["wall"], W, D, d["at"], u=u, n=0.012, z=z)
        socket_plate(g, M, p, rot=(0, 0, rotm[d["wall"]]), kind="switch",
                     name="sw%d" % i)


def door_mats(g, M, W, D, ds, key="felt", inside=0.55):
    """每扇门口一块地垫。宿舍门口一定有，而且它把门的位置在地面上点出来。"""
    from build_f5 import _wp
    for i, d in enumerate(ds):
        if d["w"] > 2.0:                  # 走廊之间那种敞口不铺
            continue
        p = _wp(d["wall"], W, D, d["at"], n=inside, z=0.004)
        long_x = d["wall"] in ("N", "S")
        box("mat%d" % i, (min(d["w"] * 0.42, 0.42) if long_x else 0.26,
                          0.26 if long_x else min(d["w"] * 0.42, 0.42),
                          0.004),
            loc=p, material=M[key], collection=g, bevel=0.004)


def bunk(g, M, loc, rot=0.0, w=0.95, L=2.02, upper=True, name="bk",
         made=True):
    """上下铺。`made=False` = 上铺没铺床（只有床板和一卷被子）。

    宿舍最重要的一件家具。**四间寝室的 `made` 要各不相同** ——
    四张一模一样的铺看着像样板间，不像有人住。
    """
    x, y, z = loc
    for i, zz in enumerate((0.42, 1.42) if upper else (0.42,)):
        box("%s_slat%d" % (name, i), (w / 2, L / 2, 0.022),
            loc=(x, y, z + zz), rot=(0, 0, rot), material=M["ply"],
            collection=g)
        if made or i == 0:
            box("%s_mat%d" % (name, i), (w / 2 - 0.02, L / 2 - 0.03, 0.055),
                loc=(x, y, z + zz + 0.077), rot=(0, 0, rot),
                material=M["linen"], collection=g, bevel=0.03)
            box("%s_qlt%d" % (name, i), (w / 2 - 0.03, L / 2 * 0.62, 0.045),
                loc=(x, y - L * 0.14, z + zz + 0.145), rot=(0, 0, rot),
                material=M["blanket"], collection=g, bevel=0.035)
            box("%s_pil%d" % (name, i), (w / 2 * 0.62, 0.16, 0.055),
                loc=(x, y + L / 2 - 0.24, z + zz + 0.15), rot=(0, 0, rot),
                material=M["linen"], collection=g, bevel=0.04)
        else:
            # 没铺的那张：被褥卷成一卷堆在床尾
            cyl("%s_roll" % name, r=0.17, h=w * 0.8, rot=(0, 90, rot),
                loc=(x, y - L / 2 + 0.35, z + zz + 0.19),
                material=M["blanket"], collection=g, verts=12)
    # 四根立柱 + 上铺护栏
    for sx in (-1, 1):
        for sy in (-1, 1):
            cyl("%s_p%d%d" % (name, sx, sy), r=0.022, h=1.86,
                loc=(x + sx * (w / 2 - 0.03), y + sy * (L / 2 - 0.03),
                     z + 0.93),
                material=M["steel"], collection=g, verts=8)
    if upper:
        for sx in (-1, 1):
            cyl("%s_rail%d" % (name, sx), r=0.016, h=L - 0.5, rot=(90, 0, rot),
                loc=(x + sx * (w / 2 - 0.03), y, z + 1.78),
                material=M["steel"], collection=g, verts=8)
        # 爬梯
        for i in range(4):
            cyl("%s_step%d" % (name, i), r=0.014, h=0.34, rot=(0, 90, rot),
                loc=(x, y + L / 2 - 0.05, z + 0.55 + i * 0.30),
                material=M["steel"], collection=g, verts=8)


def small_desk(g, M, loc, rot=0.0, w=1.05, d=0.55, h=0.74, name="dsk",
               lamp=False, gl=None):
    """书桌 + 椅子。`lamp=True` 时桌上那盏台灯是**真的会亮**的暖光。"""
    x, y, z = loc
    box(name + "_top", (w / 2, d / 2, 0.016), loc=(x, y, z + h),
        rot=(0, 0, rot), material=M["ply"], collection=g, bevel=0.006)
    for sx in (-1, 1):
        box("%s_l%d" % (name, sx), (0.018, d / 2 - 0.03, h / 2),
            loc=(x + sx * (w / 2 - 0.04), y, z + h / 2), rot=(0, 0, rot),
            material=M["steel"], collection=g)
    box(name + "_ch", (0.20, 0.20, 0.014), loc=(x, y - 0.55, z + 0.44),
        rot=(0, 0, rot), material=M["ply"], collection=g, bevel=0.01)
    box(name + "_chb", (0.20, 0.014, 0.17), loc=(x, y - 0.73, z + 0.63),
        rot=(0, 0, rot), material=M["ply"], collection=g, bevel=0.01)
    for sx in (-1, 1):
        cyl("%s_chl%d" % (name, sx), r=0.014, h=0.44,
            loc=(x + sx * 0.16, y - 0.55, z + 0.22), material=M["steel"],
            collection=g, verts=8)
    if lamp:
        cyl(name + "_lb", r=0.075, h=0.014, loc=(x + w / 2 - 0.22, y + 0.10,
                                                 z + h + 0.02),
            material=M["alu_dark"], collection=g, verts=14)
        cyl(name + "_ls", r=0.014, h=0.34, rot=(18, 0, 0),
            loc=(x + w / 2 - 0.22, y + 0.14, z + h + 0.19),
            material=M["alu_dark"], collection=g, verts=8)
        cone(name + "_lh", r1=0.09, r2=0.045, h=0.10, rot=(52, 0, 0),
             loc=(x + w / 2 - 0.22, y + 0.01, z + h + 0.35),
             material=M["alu_dark"], collection=g)
        if gl is not None:
            point(name + "_lt", (x + w / 2 - 0.22, y - 0.06, z + h + 0.30),
                  energy=16.0, color=(1.00, 0.80, 0.55), radius=0.05,
                  collection=gl)


def room_plate(g, M, W, D, d, key="alu"):
    """门边那块房号牌。**牌上不刻字** —— 界面上的字一律走 Label + tr()
    （memory/ui-text-label-i18n），烤进贴图的话切语言就换不掉了。
    这里只要墙上有那么一块小铝板，读得出"这门有编号"就够。"""
    wall, at, w = d["wall"], d["at"], d["w"]
    from build_f5 import _wp
    p = _wp(wall, W, D, at, u=w / 2.0 + 0.20, n=0.02, z=1.72)
    rot = {"N": 0.0, "S": 180.0, "E": -90.0, "W": 90.0}[wall]
    box("plate_" + d["other"], (0.085, 0.006, 0.055), loc=p, rot=(0, 0, rot),
        material=M[key], collection=g, bevel=0.004)


# ================================================================ 分发
def fill(rid, kind, g, gl, M, W, D, H, ds):
    """往这间屋里塞东西。"""
    dps = door_pts(W, D, ds)
    fn = globals().get("f5_" + kind)
    if fn is None:
        print("[f5_props] !! 没有 %s 这一类的填充函数" % kind)
        return
    _CUR[0] = rid
    fn(g, gl, M, W, D, H, ds, dps)
    # 天花板上那几样，**每间屋都有**：没有它们，天花是一整片空白的板
    _ceiling_bits(g, M, W, D, H, ds)


_CUR = [""]


def _ceiling_bits(g, M, W, D, H, ds):
    """烟感 / 喷淋 / 风口。摆在四分点上，跟灯错开。"""
    nx = max(1, int(W / 4.2))
    ny = max(1, int(D / 4.2))
    for i in range(nx):
        for j in range(ny):
            x = -W / 2 + (i + 0.5) * (W / nx)
            y = -D / 2 + (j + 0.5) * (D / ny)
            smoke_detector(g, M, (x + 0.6, y - 0.5, H), name="sm%d%d" % (i, j))
            sprinkler(g, M, (x - 0.7, y + 0.4, H), name="sp%d%d" % (i, j))
    ac_diffuser(g, M, (W / 2 - 0.9, -D / 2 + 0.9, H - 0.01), name="dif")


# ---------------------------------------------------------------- 宿管台
def f5_lobby(g, gl, M, W, D, H, ds, dps):
    """玩家的落点。**全层唯一有人值守的地方** —— 值班台、钥匙板、登记本。

    它是这一层的"正常"基准：先看见一个普通的宿管台，
    再走进走廊，后面那两扇门（影厅 / 梦境室）才有落差。
    """
    # 值班台：沿南墙偏东，正对电梯门（人一出电梯就被看见）
    counter(g, M, (W / 2 - 2.0, -D / 2 + 1.0, 0.0), w=2.6, d=0.72, h=1.05,
            steel_top=False)
    box("ct_screen", (0.20, 0.02, 0.14),
        loc=(W / 2 - 2.6, -D / 2 + 0.75, 1.30), rot=(0, 0, 8),
        material=M["screen"], collection=g)
    # 台面上：登记本 + 笔 + 一只搪瓷缸 + 一台小风扇 + 老式话机
    box("logbook", (0.14, 0.20, 0.012), loc=(W / 2 - 1.6, -D / 2 + 0.95, 1.06),
        rot=(0, 0, -12), material=M["paper"], collection=g)
    cyl("pen", r=0.006, h=0.14, rot=(0, 84, 20),
        loc=(W / 2 - 1.35, -D / 2 + 0.88, 1.06), material=M["accent2"],
        collection=g, verts=6)
    mug(g, M, (W / 2 - 1.15, -D / 2 + 1.10, 1.06), key="enamel", name="ct_mug")
    box("phone", (0.09, 0.13, 0.035), loc=(W / 2 - 3.0, -D / 2 + 1.05, 1.08),
        rot=(0, 0, 16), material=M["plastic_d"], collection=g, bevel=0.008)
    box("phone_h", (0.035, 0.13, 0.030),
        loc=(W / 2 - 3.0, -D / 2 + 1.05, 1.13), rot=(0, 0, 16),
        material=M["plastic_d"], collection=g, bevel=0.012)
    # 钥匙板：一排小钩子，挂着房间钥匙。**有几把是空的**（人还没回来）
    box("keybd", (0.55, 0.014, 0.36), loc=(W / 2 - 0.11, -D / 2 + 1.6, 1.55),
        rot=(0, 0, -90), material=M["ply"], collection=g)
    for i in range(12):
        u = -0.46 + (i % 6) * 0.185
        v = 0.10 - (i // 6) * 0.20
        cyl("kh%d" % i, r=0.005, h=0.035, rot=(0, 90, 0),
            loc=(W / 2 - 0.14, -D / 2 + 1.6 + u, 1.55 + v),
            material=M["brass"], collection=g, verts=6)
        if i in (2, 5, 9):                      # 三把没挂回来
            continue
        box("key%d" % i, (0.010, 0.030, 0.045),
            loc=(W / 2 - 0.17, -D / 2 + 1.6 + u, 1.51 + v),
            material=M["brass"], collection=g)
    # 信报格：钥匙板上面那一片小方格。宿管台的"墙"不该是一整片空白
    for r_i in range(3):
        for c_i in range(6):
            box("pg%d%d" % (r_i, c_i), (0.012, 0.075, 0.062),
                loc=(W / 2 - 0.13, -D / 2 + 3.4 + (c_i - 2.5) * 0.158,
                     1.30 + r_i * 0.132),
                material=M["ply"], collection=g)
            if (r_i * 6 + c_i) % 4 == 1:        # 有几格里塞着信
                box("pgm%d%d" % (r_i, c_i), (0.004, 0.055, 0.038),
                    loc=(W / 2 - 0.15, -D / 2 + 3.4 + (c_i - 2.5) * 0.158,
                         1.28 + r_i * 0.132),
                    material=M["paper"], collection=g)
    notice_board(g, M, (-W / 2 + 2.2, D / 2 - 0.15, 1.58), w=1.3, h=0.9, n=9)
    pin_photos(g, M, (-W / 2 + 3.6, D / 2 - 0.14, 1.55), rot=(0, 0, 0), n=6,
               seed=12)
    wall_clock(g, M, (-W / 2 + 0.6, D / 2 - 0.16, 2.25), r=0.16)
    # 等候区：椅子 + 一盆没人浇的植物 + 一台落地扇
    chair_stack(g, M, (-W / 2 + 1.0, -D / 2 + 0.9, 0.0), n=3)
    fan_stand(g, M, (-W / 2 + 1.85, -D / 2 + 0.75, 0.0), rot=-28.0)
    cyl("pot", r=0.16, h=0.30, loc=(-W / 2 + 0.55, -D / 2 + 1.9, 0.15),
        material=M["plastic_d"], collection=g, verts=14)
    for i in range(6):
        box("leaf%d" % i, (0.035, 0.16, 0.008),
            loc=(-W / 2 + 0.55, -D / 2 + 1.9 + 0.04 * i, 0.42 + 0.05 * i),
            rot=(28 + i * 9, 0, i * 57), material=M["accent"], collection=g)
    # 待取的快递：**堆在电梯口旁边**，宿管台的日常
    for i, (dx, dy, sz, rr) in enumerate((
            (-0.10, 0.0, (0.24, 0.19, 0.16), 8.0),
            (0.02, 0.06, (0.19, 0.16, 0.13), -22.0),
            (0.44, -0.18, (0.16, 0.14, 0.11), 34.0))):
        carton(g, M, (-W / 2 + 1.15 + dx, 2.05 + dy,
                      0.0 if i < 2 else 0.0),
               size=sz, rot=rr, name="pkg%d" % i)
    carton(g, M, (-W / 2 + 1.05, 2.05, 0.32), size=(0.19, 0.15, 0.12),
           rot=-6.0, name="pkg_top")
    # 饮水机挪到西南角的等候区。**别放在 y=0.35** —— 电梯门就开在西墙
    # y=+0.5 上，那只 0.27 米粗的水桶正好骑在相机到电梯门的连线上，
    # 射线自检当场报「门 ele 被 wd_b 挡住」（2026-09-05）。
    water_dispenser(g, M, (-W / 2 + 0.50, -2.05, 0.0), rot=90.0)
    bins(g, M, (-W / 2 + 2.6, -D / 2 + 0.55, 0.0), n=2)
    sanitiser(g, M, (-W / 2 + 0.12, 1.2, 1.35), rot=(0, 0, 90))
    hose_reel(g, M, (W / 2 - 0.13, D / 2 - 1.1, 1.15), rot=(0, 0, -90))
    extinguisher(g, M, (W / 2 - 0.30, D / 2 - 1.7, 0.0))
    fire_alarm(g, M, (W / 2 - 0.12, D / 2 - 2.2, 1.40), rot=(0, 0, -90))
    socket_plate(g, M, (-W / 2 + 0.12, -0.4, 0.32), rot=(0, 0, 90))
    dome_cam(g, M, (-W / 2 + 1.4, 1.2, H - 0.02), name="lb_cam")
    _skirt_ring(g, M, W, D)
    switches_by_doors(g, M, W, D, ds)
    door_mats(g, M, W, D, ds, key="rubber")
    exit_lamp(g, gl, M, (-W / 2 + 0.26, D / 2 - 0.22, 2.35), rot=(0, 0, 90))
    # 灯：三支，**中间那支坏了**
    from build_f5 import ceiling_lights
    ceiling_lights(g, gl, M, W, D, H, rows=[-1.7, 0.2, 2.1], axis="x",
                   energy=175.0, on_pattern=[True, False, True])
    # 台面那盏暖灯 —— 冷白顶灯里唯一一点暖，人就在那儿
    point("desk_lamp", (W / 2 - 2.0, -D / 2 + 1.35, 1.62), energy=26.0,
          color=(1.00, 0.78, 0.50), radius=0.06, collection=gl)


def _skirt_ring(g, M, W, D, h=0.09):
    """沿四面墙脚跑一圈踢脚线。墙和地之间那条线是"这是个真房间"最便宜的信号。"""
    a, b = W / 2 - 0.01, D / 2 - 0.01
    for i, (p0, p1) in enumerate(((( -a, -b), (a, -b)), ((a, -b), (a, b)),
                                  ((a, b), (-a, b)), ((-a, b), (-a, -b)))):
        skirting(g, M, p0, p1, h=h, name="sk%d" % i)


# ---------------------------------------------------------------- 洗衣房
def f5_wash(g, gl, M, W, D, H, ds, dps):
    """洗衣房（10.5 x 6.0）。**用户 2026-09-05 点名的那间**。

    ## 为什么要重做

    上一版这儿也有十一台"洗衣机"—— 0.66 宽的白方块加一个 0.31 的小黑圆片。
    尺寸没错、位置没错，但用户看完图第一句话是"洗衣房要有洗衣机"。
    也就是说：**它们没被认出来**。

    认出一台洗衣机靠的不是体积，是那扇大玻璃圆门 + 斜面控制板 + 洗涤剂抽屉
    （见 `washer()`）。这一版把北墙那一排换成真的滚筒机，东墙加两摞烘干机，
    再补上洗衣房该有的其余东西：拖布池、洗涤剂架、洗衣篮、晾衣架、
    地漏箅子、水渍、小心地滑牌、墙上的水阀和软管。

    两扇门都在**南墙**（朝向锁在 -9 度，接缝塞在两门之间那道窄缝里），
    所以北 / 东 / 西三面墙都能放东西。
    """
    rng = random.Random(11)
    NY = D / 2 - 0.38                    # 北墙那排机器的中心线
    # ---- 北墙：一排滚筒洗衣机，正好蹲在窗台下面（窗台 0.90，机器高 0.85）
    n = 7
    pitch = 0.70
    for i in range(n):
        x = (i - (n - 1) / 2.0) * pitch
        if not free((x, NY), dps, keep=0.9, r=0.42):
            continue
        washer(g, M, (x, NY, 0.0), rot=180.0, w=0.62, d=0.64, h=0.85,
               ajar=(38.0 if i == 4 else 0.0),
               lit=(i in (1, 5)), name="wm%d" % i)
        # 每台头上两只水阀 + 一根拧着的进水软管：洗衣房的墙就是靠这个说话的
        for k, du in enumerate((-0.10, 0.10)):
            cyl("wv%d_%d" % (i, k), r=0.016, h=0.05, rot=(90, 0, 0),
                loc=(x + du, D / 2 - 0.09, 1.16), material=M["brass"],
                collection=g, verts=8)
        cable(g, M, [(x - 0.10, D / 2 - 0.12, 1.14),
                     (x - 0.13, D / 2 - 0.20, 0.98),
                     (x - 0.06, D / 2 - 0.30, 0.86)],
              r=0.012, key="wire", name="whose%d" % i)
    # 排水明沟：一排机器脚下那条沟，湿区的地面才说得通
    floor_tape(g, M, (-2.9, D / 2 - 0.74), (2.9, D / 2 - 0.74), w=0.10,
               key="alu", name="wchan")
    # ---- 东墙：两摞烘干机 + 一个洗涤剂架
    for i, y in enumerate((1.35, 0.60)):
        if free((W / 2 - 0.36, y), dps, keep=0.9, r=0.42):
            dryer_stack(g, M, (W / 2 - 0.36, y, 0.0), rot=90.0, w=0.62,
                        d=0.60, name="dy%d" % i)
    wall_shelf(g, M, (W / 2 - 0.10, -1.35, 1.30), rot=(0, 0, -90), w=1.00,
               d=0.26, tiers=2, gap=0.34, name="wsh")
    for i, (dy, hh, key) in enumerate(((-0.34, 0.26, "accent2"),
                                       (-0.10, 0.22, "accent"),
                                       (0.16, 0.29, "plastic"),
                                       (0.38, 0.20, "accent2"))):
        bottle(g, M, (W / 2 - 0.22, -1.35 + dy, 1.31), h=hh,
               r=0.043, key=key, name="det%d" % i)
    carton(g, M, (W / 2 - 0.24, -1.20, 1.65), size=(0.15, 0.12, 0.10),
           rot=9.0, name="pwd")
    # ---- 西墙：拖布池 + 水桶 + 拖把
    utility_sink(g, M, (-W / 2 + 0.42, -0.9, 0.0), rot=-90.0)
    wall_pipe(g, M, (-W / 2 + 0.14, -0.9, 1.02), (-W / 2 + 0.14, -0.9, H - 0.2),
              r=0.020, clips=3, name="sinkp")
    bucket(g, M, (-W / 2 + 0.45, -1.75, 0.0), r=0.14, h=0.25, key="accent")
    bucket(g, M, (-W / 2 + 0.42, 0.15, 0.0), r=0.13, h=0.23, key="accent2",
           name="bkt2")
    mop_set(g, M, (-W / 2 + 0.50, 1.30, 0.0), rot=(0, 0, 90))
    # ---- 折衣台：**沿南北方向摆在西边**，不横在相机和洗衣机中间。
    #
    # 上一版横在 y=1.35、长 4.6 米、台面 0.90 —— 相机眼高 1.62、洗衣机门心
    # 在 2.30 米外 0.40 高，那条视线在 y=1.35 处只剩 0.79 米高，**整排洗衣机
    # 的圆门全被台面切掉了**，图上只剩一排控制板。用户看完图说"要有洗衣机"，
    # 说的就是这个（2026-09-05 从全尺寸图上量出来的）。
    FX, FY = -3.35, 0.75
    box("fold", (0.21, 1.20, 0.028), loc=(FX, FY, 0.90), material=M["ply"],
        collection=g, bevel=0.008)
    for sy in (-1, 1):
        box("foldl%d" % sy, (0.19, 0.03, 0.45), loc=(FX, FY + sy * 1.10, 0.45),
            material=M["steel"], collection=g)
    box("foldsh", (0.18, 1.16, 0.020), loc=(FX, FY, 0.30), material=M["ply"],
        collection=g)
    for i in range(6):                    # 台上乱堆的衣服
        box("cloth%d" % i, (rng.uniform(0.07, 0.13), rng.uniform(0.10, 0.18),
                            rng.uniform(0.03, 0.07)),
            loc=(FX + rng.uniform(-0.10, 0.10), FY + rng.uniform(-0.95, 0.95),
                 0.95 + rng.uniform(0.0, 0.10)),
            rot=(0, 0, rng.uniform(-40, 40)),
            material=M[rng.choice(["linen", "felt", "accent", "blanket",
                                   "denim"])],
            collection=g, bevel=0.02)
    basket(g, M, (FX, FY + 0.55, 0.32), rot=-14.0, key="accent2", seed=30,
           name="fbsk0")
    # 两辆布袋推车：低（0.82），而且都在 y<0.5 —— 视线在那儿还有 1.3 米高，
    # 不会碰到洗衣机
    for i, (cx, cy) in enumerate(((1.75, 0.15), (-1.35, -0.95))):
        for sx in (-1, 1):
            box("cart%d_%d" % (i, sx), (0.02, 0.32, 0.30),
                loc=(cx + sx * 0.36, cy, 0.62), material=M["steel"],
                collection=g)
        for sy in (-1, 1):
            box("cart%d_e%d" % (i, sy), (0.36, 0.02, 0.30),
                loc=(cx, cy + sy * 0.32, 0.62), material=M["steel"],
                collection=g)
        box("cart%d_b" % i, (0.36, 0.32, 0.02), loc=(cx, cy, 0.34),
            material=M["steel"], collection=g)
        box("cart%d_l" % i, (0.32, 0.28, 0.18), loc=(cx, cy, 0.54),
            material=M["linen"], collection=g, bevel=0.05)
        for du, dv in ((-0.30, -0.26), (0.30, -0.26), (-0.30, 0.26),
                       (0.30, 0.26)):
            cyl("cart%d_w%d%d" % (i, int(du * 10), int(dv * 10)), r=0.045,
                h=0.026, rot=(90, 0, 0), loc=(cx + du, cy + dv, 0.045),
                material=M["plastic_d"], collection=g, verts=10)
    # ---- 地上：洗衣篮 / 晾衣架 / 水渍 / 地漏 / 小心地滑
    for i, (bx, by, key) in enumerate(((2.55, 0.55, "accent2"),
                                       (2.95, -0.15, "accent"),
                                       (-3.30, -1.30, "plastic"))):
        if free((bx, by), dps, keep=0.9, r=0.28):
            basket(g, M, (bx, by, 0.0), rot=rng.uniform(-30, 30), key=key,
                   seed=7 + i, name="bsk%d" % i)
    # 折叠晾衣架：两片斜梯 + 一排横杆，上面搭了三条毛巾
    ax, ay = -2.9, -1.9
    for sb in (-1, 1):
        for k in range(2):
            box("rk%d_%d" % (sb, k), (0.020, 0.020, 0.55),
                loc=(ax + sb * 0.28, ay + k * 0.46 - 0.23, 0.55),
                rot=(0, sb * 7, 0), material=M["alu"], collection=g)
    for k in range(5):
        cyl("rkb%d" % k, r=0.008, h=0.60, rot=(0, 90, 0),
            loc=(ax, ay - 0.23 + k * 0.115, 1.03), material=M["alu"],
            collection=g, verts=6)
    for k, kk in enumerate(("linen", "accent2", "blanket")):
        box("rkt%d" % k, (0.13, 0.014, 0.19),
            loc=(ax + (k - 1) * 0.19, ay - 0.10 + k * 0.16, 0.86),
            rot=(0, 0, 90), material=M[kk], collection=g, bevel=0.01)
    puddle(g, M, (1.45, -0.60), r=0.28)
    puddle(g, M, (0.70, -1.10), r=0.18, name="pud2")
    wet_sign(g, M, (1.95, -1.25, 0.0), rot=24.0)
    floor_grate(g, M, (0.0, -1.9), w=0.24)
    # ---- 头顶：给水横管 + 一段排风管
    wall_pipe(g, M, (-W / 2 + 0.22, D / 2 - 0.14, 0.15),
              (-W / 2 + 0.22, D / 2 - 0.14, H - 0.15), r=0.026, clips=4)
    wall_pipe(g, M, (-W / 2 + 0.22, D / 2 - 0.14, H - 0.35),
              (W / 2 - 1.0, D / 2 - 0.14, H - 0.35), r=0.022, clips=6,
              name="wfeed")
    duct(g, M, (-W / 2 + 0.6, -D / 2 + 0.9, H - 0.28),
         (W / 2 - 0.6, -D / 2 + 0.9, H - 0.28), w=0.30, h=0.22, name="wdct")
    wall_vent(g, M, (W / 2 - 0.13, -2.0, 2.42), rot=(0, 0, -90))
    # ---- 南墙（两扇门中间那截）：告示 + 一堆没人收的纸
    notice_board(g, M, (0.35, -D / 2 + 0.14, 1.55), w=1.0, h=0.72, n=8,
                 seed=21)
    paper_scatter(g, M, (-1.7, -2.2), n=4, r=0.6, seed=44)
    for i in range(3):                    # 掉在地上的袜子
        box("sock%d" % i, (0.055, 0.032, 0.022),
            loc=(rng.uniform(-2.0, 2.4), rng.uniform(0.1, 0.9), 0.022),
            rot=(0, 0, rng.uniform(0, 180)),
            material=M[rng.choice(["linen", "denim", "felt"])], collection=g,
            bevel=0.012)
    _skirt_ring(g, M, W, D, h=0.07)
    switches_by_doors(g, M, W, D, ds)
    door_mats(g, M, W, D, ds, key="rubber")
    exit_lamp(g, gl, M, (W / 2 - 0.26, -D / 2 + 0.4, 2.30), rot=(0, 0, -90))
    from build_f5 import ceiling_lights
    ceiling_lights(g, gl, M, W, D, H, rows=[-1.4, 1.4], axis="x",
                   energy=195.0, on_pattern=[True, True])


# ---------------------------------------------------------------- 茶水间
def f5_mess(g, gl, M, W, D, H, ds, dps):
    """开水器 / 冰箱 / 一张桌子。**这一层唯一有食物味道的地方。**"""
    rng = random.Random(53)
    counter(g, M, (-W / 2 + 1.7, D / 2 - 0.42, 0.0), w=2.4, d=0.66, h=0.90)
    # 水槽 + 沥水架 + 几只没洗的碗
    box("sink", (0.28, 0.22, 0.06), loc=(-W / 2 + 1.0, D / 2 - 0.42, 0.87),
        material=M["steel"], collection=g)
    cyl("tap", r=0.014, h=0.28, loc=(-W / 2 + 1.0, D / 2 - 0.62, 1.04),
        material=M["steel"], collection=g, verts=10)
    box("rack", (0.20, 0.16, 0.012), loc=(-W / 2 + 1.62, D / 2 - 0.44, 0.925),
        material=M["steel"], collection=g)
    for i in range(4):
        cyl("dish%d" % i, r=0.085, h=0.014, rot=(0, 74, 12 * i),
            loc=(-W / 2 + 1.45 + i * 0.075, D / 2 - 0.44, 0.99),
            material=M["enamel"], collection=g, verts=18)
    # 吊柜：灶台上面那一排。厨房的墙不能是空的
    cabinet_run(g, M, (-W / 2 + 1.7, D / 2 - 0.02, 1.72), rot=(0, 0, 0),
                w=2.3, h=0.62, d=0.32, doors=4)
    # 开水器：墙上那台，底下一排杯子
    box("boiler", (0.22, 0.14, 0.30), loc=(-W / 2 + 3.35, D / 2 - 0.20, 1.42),
        material=M["enamel"], collection=g, bevel=0.02)
    box("boiler_l", (0.010, 0.006, 0.010),
        loc=(-W / 2 + 3.47, D / 2 - 0.34, 1.58), material=M["led_red"],
        collection=g)
    cyl("boiler_t", r=0.010, h=0.09, loc=(-W / 2 + 3.35, D / 2 - 0.36, 1.20),
        material=M["steel"], collection=g, verts=8)
    for i in range(5):
        mug(g, M, (-W / 2 + 3.10 + i * 0.115, D / 2 - 0.55, 0.90),
            key=rng.choice(["enamel", "accent", "accent2", "white"]),
            name="mug%d" % i)
    microwave(g, M, (-W / 2 + 2.75, D / 2 - 0.46, 0.90), rot=180.0)
    # 电饭锅 + 一摞泡面
    cyl("cooker", r=0.13, h=0.20, loc=(-W / 2 + 0.42, D / 2 - 0.44, 1.00),
        material=M["enamel"], collection=g, verts=18)
    cyl("cooker_l", r=0.125, h=0.02, loc=(-W / 2 + 0.42, D / 2 - 0.44, 1.11),
        material=M["alu"], collection=g, verts=18)
    for i in range(4):
        cyl("cup_n%d" % i, r=0.056, h=0.10,
            loc=(-W / 2 + 4.10, D / 2 - 0.42, 0.95 + i * 0.10),
            rot=(0, 0, rng.uniform(0, 60)), material=M["paper"], collection=g,
            verts=14)
    # 冰箱 + 上面那只水壶 + 门上贴的便条
    box("fridge", (0.31, 0.32, 0.83), loc=(W / 2 - 0.55, D / 2 - 0.55, 0.83),
        material=M["enamel"], collection=g, bevel=0.02)
    box("fridge_d", (0.30, 0.010, 0.36), loc=(W / 2 - 0.55, D / 2 - 0.88, 1.30),
        material=M["enamel"], collection=g, bevel=0.008)
    box("fridge_h", (0.02, 0.03, 0.24), loc=(W / 2 - 0.86, D / 2 - 0.86, 1.20),
        material=M["alu"], collection=g)
    for i in range(4):
        box("magn%d" % i, (0.030, 0.004, 0.040),
            loc=(W / 2 - 0.72 + i * 0.10, D / 2 - 0.885, 1.42),
            rot=(0, 0, rng.uniform(-7, 7)),
            material=M[rng.choice(["paper", "accent", "accent2"])],
            collection=g)
    cyl("kettle", r=0.085, h=0.18, loc=(W / 2 - 0.55, D / 2 - 0.55, 1.75),
        material=M["steel"], collection=g, verts=16)
    water_dispenser(g, M, (W / 2 - 0.45, D / 2 - 1.75, 0.0), rot=-90.0)
    # 桌子：**偏南摆**，原点留空
    tx, ty = 0.2, -D / 2 + 1.5
    box("tbl", (0.72, 0.46, 0.022), loc=(tx, ty, 0.74), material=M["oak"],
        collection=g, bevel=0.01)
    cyl("tbl_p", r=0.05, h=0.72, loc=(tx, ty, 0.36), material=M["steel"],
        collection=g, verts=10)
    cyl("tbl_b", r=0.34, h=0.02, loc=(tx, ty, 0.01), material=M["steel"],
        collection=g, verts=16)
    for i, (dx, dy) in enumerate(((-1.0, 0.0), (1.0, 0.0), (0.0, -0.85),
                                  (0.0, 0.85))):
        stool(g, M, (tx + dx, ty + dy, 0.0), rot=rng.uniform(0, 90),
              key=("plastic" if i % 2 else "accent2"), h=0.44,
              name="stl%d" % i)
    # 桌上：一只泡了一半的杯面 + 一副没收的筷子 + 一台小风扇
    cyl("noodle", r=0.055, h=0.10, loc=(tx + 0.15, ty + 0.10, 0.80),
        material=M["paper"], collection=g, verts=14)
    for i in range(2):
        cyl("chop%d" % i, r=0.005, h=0.22, rot=(0, 82, 28 + i * 6),
            loc=(tx - 0.20, ty - 0.06 + i * 0.02, 0.77), material=M["ply"],
            collection=g, verts=6)
    mug(g, M, (tx + 0.42, ty - 0.20, 0.762), key="accent", name="tmug")
    fan_stand(g, M, (W / 2 - 0.9, -D / 2 + 0.8, 0.0), rot=140.0,
              name="mfan")
    bins(g, M, (-W / 2 + 0.55, -D / 2 + 0.5, 0.0), n=2)
    notice_board(g, M, (-1.1, -D / 2 + 0.14, 1.55), w=1.0, h=0.7, n=6, seed=9)
    poster(g, M, (1.55, -D / 2 + 0.13, 1.60), w=0.42, h=0.59, key="accent2",
           tilt=1.8)
    wall_shelf(g, M, (W / 2 - 0.10, 1.15, 1.45), rot=(0, 0, -90), w=0.80,
               d=0.24, tiers=2, gap=0.32, name="msh")
    for i, key in enumerate(("accent", "plastic", "accent2")):
        bottle(g, M, (W / 2 - 0.22, 0.95 + i * 0.20, 1.46), h=0.20, r=0.036,
               key=key, name="cond%d" % i)
    socket_plate(g, M, (-W / 2 + 0.12, 0.7, 1.15), rot=(0, 0, 90))
    _skirt_ring(g, M, W, D)
    switches_by_doors(g, M, W, D, ds)
    door_mats(g, M, W, D, ds)
    from build_f5 import ceiling_lights
    ceiling_lights(g, gl, M, W, D, H, rows=[-1.2, 1.2], axis="x",
                   energy=155.0, on_pattern=[True, True])


# ---------------------------------------------------------------- 活动室
def f5_rec(g, gl, M, W, D, H, ds, dps):
    """乒乓球台 + 沙发 + 一台还开着的电视。木地板，是这一层最"软"的一间。"""
    rng = random.Random(29)
    # 乒乓球台：2.74 x 1.525，**摆在西半边**，原点留给过道
    tx = -W / 2 + 2.1
    box("pp_top", (1.37, 0.762, 0.019), loc=(tx, 0.6, 0.76),
        material=M["accent"], collection=g, bevel=0.004)
    box("pp_net", (0.012, 0.79, 0.077), loc=(tx, 0.6, 0.84),
        material=M["white"], collection=g)
    for sx in (-1, 1):
        for sy in (-1, 1):
            box("pp_l%d%d" % (sx, sy), (0.03, 0.03, 0.38),
                loc=(tx + sx * 1.22, 0.6 + sy * 0.64, 0.38),
                material=M["steel"], collection=g)
    box("paddle", (0.075, 0.10, 0.008), loc=(tx + 0.9, 0.15, 0.78),
        rot=(0, 0, 24), material=M["red"], collection=g, bevel=0.006)
    box("paddle2", (0.075, 0.10, 0.008), loc=(tx - 0.75, 1.05, 0.78),
        rot=(0, 0, -52), material=M["black"], collection=g, bevel=0.006)
    sphere("pball", r=0.02, loc=(tx - 0.5, 1.15, 0.80), material=M["white"],
           collection=g)
    sphere("pball2", r=0.02, loc=(tx + 1.75, -0.35, 0.02),
           material=M["white"], collection=g)
    # 电视 + 沙发：东半边
    box("tv", (0.58, 0.03, 0.34), loc=(W / 2 - 0.22, -0.6, 1.35),
        rot=(0, 0, -90), material=M["black"], collection=g, bevel=0.008)
    box("tv_scr", (0.545, 0.006, 0.305), loc=(W / 2 - 0.26, -0.6, 1.35),
        rot=(0, 0, -90), material=M["screen"], collection=g)
    box("tv_br", (0.10, 0.10, 0.16), loc=(W / 2 - 0.13, -0.6, 1.35),
        material=M["alu_dark"], collection=g)
    area("tv_glow", (W / 2 - 0.55, -0.6, 1.35), rot=(0, -90, 0),
         size=(1.1, 0.6), energy=9.0, color=(0.55, 0.70, 1.00), collection=gl)
    soft_seating(g, M, (W / 2 - 1.9, -0.6, 0.0), w=0.85, d=1.7, h=0.40,
                 back=False)
    box("sofa_bk", (0.10, 0.85, 0.24), loc=(W / 2 - 1.35, -0.6, 0.64),
        material=M["fabric"], collection=g, bevel=0.03)
    for i, dy in enumerate((-0.95, -0.25, 0.35)):     # 沙发上的靠垫
        box("cush%d" % i, (0.16, 0.16, 0.07),
            loc=(W / 2 - 1.60, -0.6 + dy, 0.50),
            rot=(0, rng.uniform(-14, 14), rng.uniform(-25, 25)),
            material=M[rng.choice(["felt", "accent2", "linen"])],
            collection=g, bevel=0.03)
    # 茶几 + 遥控器 + 两只杯子 + 一叠杂志
    cx, cy = W / 2 - 2.95, -0.6
    box("cof", (0.42, 0.30, 0.020), loc=(cx, cy, 0.40), material=M["oak"],
        collection=g, bevel=0.008)
    for du, dv in ((-0.36, -0.24), (0.36, -0.24), (-0.36, 0.24), (0.36, 0.24)):
        cyl("cof_l%d%d" % (int(du * 10), int(dv * 10)), r=0.016, h=0.39,
            loc=(cx + du, cy + dv, 0.195), material=M["steel"], collection=g,
            verts=8)
    box("remote", (0.025, 0.075, 0.010), loc=(cx + 0.12, cy - 0.06, 0.43),
        rot=(0, 0, 18), material=M["plastic_d"], collection=g, bevel=0.004)
    mug(g, M, (cx - 0.16, cy + 0.10, 0.42), key="accent2", name="rmug")
    mug(g, M, (cx + 0.02, cy + 0.18, 0.42), key="white", name="rmug2")
    for i in range(3):
        box("mag%d" % i, (0.11, 0.15, 0.010),
            loc=(cx - 0.20, cy - 0.14, 0.43 + i * 0.011),
            rot=(0, 0, rng.uniform(-16, 16)),
            material=M[rng.choice(["paper", "accent", "accent2"])],
            collection=g)
    # 地毯：沙发和茶几底下那块。木地板上有它才像客厅
    box("rug", (1.30, 0.95, 0.004), loc=(W / 2 - 2.5, -0.6, 0.004),
        rot=(0, 0, 3), material=M["felt"], collection=g)
    # 麻将桌 + 四张凳：北边靠窗那角。**这一层最像"人待过"的一处**
    mx, my = 1.0, D / 2 - 1.65
    if free((mx, my), dps, keep=1.0, r=0.65):
        box("mj", (0.44, 0.44, 0.022), loc=(mx, my, 0.75),
            material=M["accent2"], collection=g, bevel=0.008)
        for du, dv in ((-0.38, -0.38), (0.38, -0.38), (-0.38, 0.38),
                       (0.38, 0.38)):
            cyl("mj_l%d%d" % (int(du * 10), int(dv * 10)), r=0.020, h=0.73,
                loc=(mx + du, my + dv, 0.365), material=M["oak"],
                collection=g, verts=8)
        for i in range(14):               # 桌上摊着的牌
            box("tile%d" % i, (0.011, 0.016, 0.010),
                loc=(mx + rng.uniform(-0.34, 0.34),
                     my + rng.uniform(-0.34, 0.34), 0.782),
                rot=(0, 0, rng.uniform(0, 180)), material=M["enamel"],
                collection=g)
        for i, (du, dv) in enumerate(((-0.78, 0.0), (0.78, 0.0), (0.0, -0.78),
                                      (0.0, 0.78))):
            stool(g, M, (mx + du, my + dv, 0.0), rot=i * 37.0,
                  key=("plastic" if i % 2 else "accent"), name="mstl%d" % i)
    # 书架 + 桌游 + 一把没人弹的吉他
    shelving(g, M, (-W / 2 + 0.8, -D / 2 + 1.6, 0.0), w=1.4, d=0.32, h=1.7,
             tiers=4, filled=True, seed=23)
    for i in range(3):
        carton(g, M, (-W / 2 + 0.55, -D / 2 + 2.75 + i * 0.02, i * 0.20),
               size=(0.17, 0.13, 0.055), rot=rng.uniform(-8, 8),
               name="game%d" % i)
    gx, gy = -W / 2 + 0.55, -D / 2 + 3.6
    box("gt_body", (0.155, 0.055, 0.19), loc=(gx, gy, 0.30),
        rot=(0, 8, -74), material=M["oak"], collection=g, bevel=0.04)
    box("gt_neck", (0.032, 0.020, 0.34), loc=(gx + 0.14, gy + 0.06, 0.74),
        rot=(0, 8, -74), material=M["ply"], collection=g)
    # 落地灯：暖，跟顶灯的冷白对撞
    cyl("fl_p", r=0.018, h=1.55, loc=(W / 2 - 2.6, -D / 2 + 1.0, 0.78),
        material=M["alu_dark"], collection=g, verts=8)
    cyl("fl_b", r=0.16, h=0.02, loc=(W / 2 - 2.6, -D / 2 + 1.0, 0.01),
        material=M["alu_dark"], collection=g, verts=16)
    cone("fl_h", r1=0.17, r2=0.10, h=0.20, loc=(W / 2 - 2.6, -D / 2 + 1.0,
                                                1.62),
         material=M["linen"], collection=g)
    point("fl_l", (W / 2 - 2.6, -D / 2 + 1.0, 1.56), energy=30.0,
          color=(1.00, 0.79, 0.52), radius=0.10, collection=gl)
    fan_stand(g, M, (-W / 2 + 3.45, -D / 2 + 0.7, 0.0), rot=52.0, name="rfan")
    # 飞镖盘：软木圆 + 一圈铁环 + 三支扎着的镖
    dbx = -1.35
    cyl("dart", r=0.21, h=0.035, rot=(90, 0, 0), loc=(dbx, -D / 2 + 0.14, 1.68),
        material=M["cork"], collection=g, verts=24)
    torus("dart_r", R=0.205, r=0.010, rot=(90, 0, 0),
          loc=(dbx, -D / 2 + 0.15, 1.68), material=M["steel"], collection=g)
    for i, (du, dv) in enumerate(((0.05, 0.07), (-0.09, -0.02), (0.11, -0.08))):
        cyl("dart%d" % i, r=0.006, h=0.13, rot=(74, 0, 0),
            loc=(dbx + du, -D / 2 + 0.24, 1.68 + dv), material=M["accent"],
            collection=g, verts=6)
    pin_photos(g, M, (-0.15, -D / 2 + 0.13, 1.62), rot=(0, 0, 0), n=7, seed=61,
               spread=(0.42, 0.26))
    poster(g, M, (-2.55, -D / 2 + 0.13, 1.65), w=0.5, h=0.7, key="accent2",
           tilt=1.5)
    poster(g, M, (0.75, -D / 2 + 0.13, 1.60), w=0.42, h=0.59, key="paper",
           tilt=-2.0, name="poster2")
    bins(g, M, (2.6, D / 2 - 0.6, 0.0), n=2)
    paper_scatter(g, M, (-2.0, 2.0), n=3, r=0.6, seed=88)
    socket_plate(g, M, (W / 2 - 0.12, 0.9, 0.32), rot=(0, 0, -90))
    _skirt_ring(g, M, W, D)
    switches_by_doors(g, M, W, D, ds)
    door_mats(g, M, W, D, ds)
    exit_lamp(g, gl, M, (W / 2 - 0.26, D / 2 - 0.25, 2.35), rot=(0, 0, -90))
    from build_f5 import ceiling_lights
    ceiling_lights(g, gl, M, W, D, H, rows=[-1.5, 1.5], axis="x",
                   energy=165.0, on_pattern=[False, True])


# ---------------------------------------------------------------- 通道
def f5_corr(g, gl, M, W, D, H, ds, dps):
    """六段走廊。**这一层最重要的一类** —— 玩家大部分时间站在这儿。

    走廊本身必须是空的（不空就走不动人），所以东西全部**贴着两侧墙根**摆，
    中间那条 1.4 米宽的通道一件不放。密度靠三层叠出来：

        墙上   门牌 / 告示 / 消火栓 / 急救箱 / 开关 / 插座 / 报警器
        墙根   纸箱 / 洗衣篮 / 拖把桶 / 地垫
        头顶   桥架 / 风管 / 摄像头 / 应急灯 / 一支坏掉的灯管
    """
    rng = random.Random(abs(hash(_CUR[0])) % 9973)
    for d in ds:
        room_plate(g, M, W, D, d)
    long_axis = "x" if W >= D else "y"
    L = W if long_axis == "x" else D
    side = D / 2 - 0.14 if long_axis == "x" else W / 2 - 0.14
    if long_axis == "x":
        if free((-L / 2 + 1.1, -D / 2 + 0.35), dps, keep=0.9, r=0.35):
            extinguisher(g, M, (-L / 2 + 1.1, -D / 2 + 0.26, 0.0))
        spot_x = _clear_u(W, dps, D / 2, half=0.75)
        if spot_x is not None:
            notice_board(g, M, (spot_x, side, 1.55), w=1.1, h=0.8, n=7,
                         seed=abs(hash(_CUR[0])) % 97)
        sanitiser(g, M, (min(L / 2 - 0.5, 2.2), -D / 2 + 0.12, 1.35))
        fire_alarm(g, M, (-min(L / 2 - 0.5, 2.6), -D / 2 + 0.12, 1.40))
        socket_plate(g, M, (0.9, -D / 2 + 0.12, 0.32), kind="power")
        socket_plate(g, M, (-1.6, D / 2 - 0.12, 0.32), kind="data",
                     rot=(0, 0, 180))
        # 消火栓箱 + 急救箱：走廊上的红色只该是这两样
        hx = _clear_u(W, dps, -D / 2, half=0.55)
        if hx is not None:
            hose_reel(g, M, (hx, -D / 2 + 0.13, 1.18), rot=(0, 0, 0))
        bx2 = _clear_u(W, dps, D / 2, half=0.55)
        if bx2 is not None and spot_x is not None and abs(bx2 - spot_x) > 1.2:
            box("fak", (0.13, 0.055, 0.16), loc=(bx2, D / 2 - 0.13, 1.45),
                material=M["enamel"], collection=g, bevel=0.010)
            box("fak_c", (0.045, 0.006, 0.014), loc=(bx2, D / 2 - 0.19, 1.45),
                material=M["red"], collection=g)
            box("fak_c2", (0.014, 0.006, 0.045), loc=(bx2, D / 2 - 0.19, 1.45),
                material=M["red"], collection=g)
        # 洗衣篮 + 纸箱 + 拖把桶：贴着墙根，**必须避开门**
        bx = _clear_u(W, dps, -D / 2, half=0.6)
        if bx is not None:
            basket(g, M, (bx, -D / 2 + 0.30, 0.0), rot=rng.uniform(-24, 24),
                   key=rng.choice(["accent", "accent2", "plastic"]),
                   seed=abs(hash(_CUR[0])) % 500, name="cbsk")
        cx = _clear_u(W, dps, D / 2, half=0.7)
        if cx is not None:
            for i in range(2):
                carton(g, M, (cx + i * 0.05, D / 2 - 0.32, i * 0.30),
                       size=(0.25, 0.19, 0.15), rot=rng.uniform(-12, 12),
                       name="cctn%d" % i)
        if rng.random() < 0.55:
            mx = _clear_u(W, dps, -D / 2, half=0.8)
            if mx is not None:
                mop_set(g, M, (mx, -D / 2 + 0.40, 0.0), rot=(0, 0, 0))
    else:
        extinguisher(g, M, (-W / 2 + 0.26, -L / 2 + 1.1, 0.0))
        sanitiser(g, M, (-W / 2 + 0.12, 0.8, 1.35), rot=(0, 0, 90))
        hose_reel(g, M, (-W / 2 + 0.13, -0.9, 1.18), rot=(0, 0, 90))
    # 头顶：一条明装桥架 + 一段风管 + 一个摄像头 —— 走廊才像走廊
    if long_axis == "x":
        wall_pipe(g, M, (-W / 2 + 0.2, D / 2 - 0.35, H - 0.20),
                  (W / 2 - 0.2, D / 2 - 0.35, H - 0.20), r=0.030, clips=5,
                  name="tray")
        wall_pipe(g, M, (-W / 2 + 0.2, D / 2 - 0.50, H - 0.16),
                  (W / 2 - 0.2, D / 2 - 0.50, H - 0.16), r=0.016, clips=5,
                  name="tray2")
        duct(g, M, (-W / 2 + 0.4, -D / 2 + 0.62, H - 0.26),
             (W / 2 - 0.4, -D / 2 + 0.62, H - 0.26), w=0.26, h=0.18,
             name="cdct")
        dome_cam(g, M, (L / 2 - 1.3, D / 2 - 0.55, H - 0.02), name="c_cam")
        emergency_light(g, M, (-L / 2 + 0.9, D / 2 - 0.13, H - 0.42),
                        rot=(0, 0, 180))
    else:
        wall_pipe(g, M, (W / 2 - 0.35, -D / 2 + 0.2, H - 0.20),
                  (W / 2 - 0.35, D / 2 - 0.2, H - 0.20), r=0.030, clips=5,
                  name="tray")
        duct(g, M, (-W / 2 + 0.62, -D / 2 + 0.4, H - 0.26),
             (-W / 2 + 0.62, D / 2 - 0.4, H - 0.26), w=0.26, h=0.18,
             name="cdct")
        dome_cam(g, M, (W / 2 - 0.55, L / 2 - 1.3, H - 0.02), name="c_cam")
    paper_scatter(g, M, (rng.uniform(-L / 2 + 1.5, L / 2 - 1.5)
                         if long_axis == "x" else 0.0,
                         rng.uniform(-0.9, 0.9)), n=3, r=0.55,
                  seed=abs(hash(_CUR[0])) % 300)
    _skirt_ring(g, M, W, D)
    switches_by_doors(g, M, W, D, ds)
    # 每扇房门口一块地垫 —— 宿舍走廊一定有，而且它把门的位置在地上点了出来
    door_mats(g, M, W, D, ds, key="rubber", inside=0.42)
    exit_lamp(g, gl, M, (W / 2 - 0.26, -D / 2 + 0.5, H - 0.35),
              rot=(0, 0, -90))
    # 灯：沿长轴排，**至少一支是灭的**（种子按房间 id 定，六段各不相同）
    from build_f5 import ceiling_lights
    # 灯的密度和功率**照 2F 的走廊来**（f2_west.f2_corw：2.2 m 一支、
    # 160~180 W、四支一支不灭）。第一版给的是 3.4 m 一支、70 W、
    # 还随机灭掉三成 —— 渲出来整条走廊只剩两团光晕，墙是黑的、门洞也是黑的，
    # 玩家根本认不出哪儿是门。**这一层是亮的**（用户令：参考 2 楼），
    # 暗的是影厅和梦境室，不是通道。
    n = max(2, int(round(L / 2.8)))
    rows = [-L / 2 + (i + 0.5) * (L / n) for i in range(n)]
    # **只灭一支，而且只在有三支以上时才灭**。灭灯是节奏，不是照度预算：
    # 六段走廊各灭在不同位置（种子按房间 id），走过去才有明暗起伏。
    pat = [True] * n
    if n >= 3:
        pat[random.Random(abs(hash(_CUR[0])) % 1000).randrange(n)] = False
    ceiling_lights(g, gl, M, W, D, H, rows=rows,
                   axis=("y" if long_axis == "x" else "x"),
                   energy=172.0, on_pattern=pat)


def _clear_u(W, dps, wall_y, half=0.9, margin=0.5):
    """在这面墙上找一个**没有门**的横向位置钉东西。全都太挤就返回 None ——
    **宁可不钉**：钉在门上的板会被射线自检当成"门被挡住"。"""
    best, bx = -1.0, None
    for k in range(11):
        x = -W / 2 + 0.9 + k * (W - 1.8) / 10.0
        dd = min([abs(x - q[0]) for q in dps
                  if abs(q[1] - wall_y) < 0.05] or [99.0])
        if dd > best:
            best, bx = dd, x
    return bx if best >= half + margin else None


# ---------------------------------------------------------------- 寝室
## 四间寝室**必须各不一样**。点击式移动下玩家一眼看到的就是这张图，
## 四张一模一样的话人会以为自己没动（同 4F 的总装线）。
##
## 每间给一套"住的人是谁"：铺位数、有没有铺床、桌上摆什么、灯开着没有、
## 哪一铺挂了床帘（`curtain` 那一铺是这间屋最像"有人"的地方 ——
## 帘子后面看不见）。
DORM_SET = {
    "d01": dict(beds=2, made=(True, False), lamp=True, light=[True, False],
                seed=101, curtain=1, net=False),
    "d02": dict(beds=3, made=(True, True, False), lamp=False,
                light=[True, False, True], seed=202, curtain=0, net=True),
    "d03": dict(beds=2, made=(False, False), lamp=False, light=[False, True],
                seed=303, curtain=None, net=False),
    "d04": dict(beds=1, made=(True,), lamp=True, light=[True], seed=404,
                curtain=0, net=False),
}


def f5_dorm(g, gl, M, W, D, H, ds, dps):
    """上下铺 + 书桌 + 柜子 + 一屋子私人物件。

    寝室没有外墙（夹在两条走廊之间，见 `floor5f_geom` 的说明），所以
    **没有窗**。屋里唯一的"外面"就是那扇门 —— 于是这间屋的密度全靠杂物：
    床帘、蚊帐、行李箱、脸盆、暖水瓶、拖鞋、晾着的毛巾、贴的照片。
    这些东西也正好是"这儿住着人，人现在不在"的全部证据。
    """
    cfg = DORM_SET.get(_CUR[0], DORM_SET["d01"])
    rng = random.Random(cfg["seed"])
    # 铺位沿南墙一字排开
    n = cfg["beds"]
    step = min(1.55, (W - 1.6) / max(1, n))
    x0 = -(n - 1) * step / 2.0
    placed = []
    for i in range(n):
        x = x0 + i * step
        if not free((x, -D / 2 + 1.15), dps, keep=1.0, r=0.62):
            continue
        bunk(g, M, (x, -D / 2 + 1.20, 0.0), rot=0.0, w=0.92, L=2.0,
             upper=True, name="bk%d" % i, made=cfg["made"][i % len(cfg["made"])])
        placed.append((i, x))
        # 床栏上搭的毛巾 + 床下塞的行李箱和鞋
        box("btw%d" % i, (0.11, 0.014, 0.20),
            loc=(x + rng.uniform(-0.25, 0.25), -D / 2 + 0.24, 0.72),
            rot=(0, 0, 90), material=M[rng.choice(["linen", "accent2"])],
            collection=g, bevel=0.01)
        if rng.random() < 0.7:
            box("case%d" % i, (0.28, 0.19, 0.11),
                loc=(x + rng.uniform(-0.15, 0.15), -D / 2 + 1.25, 0.11),
                rot=(0, 0, rng.uniform(-8, 8)),
                material=M[rng.choice(["denim", "plastic_d", "felt"])],
                collection=g, bevel=0.02)
        for k in range(2):
            box("shoe%d_%d" % (i, k), (0.055, 0.125, 0.035),
                loc=(x - 0.30 + k * 0.14, -D / 2 + 2.30, 0.035),
                rot=(0, 0, rng.uniform(-16, 16)),
                material=M[rng.choice(["plastic_d", "denim", "felt"])],
                collection=g, bevel=0.014)
    # **床帘**：挑一铺挂上。宿舍楼里最有存在感的一件布，
    # 而且它是这间屋唯一"看不见后面"的地方 —— 恐怖片就靠这种地方。
    if cfg.get("curtain") is not None and placed:
        ci = min(cfg["curtain"], len(placed) - 1)
        cxx = placed[ci][1]
        curtain(g, M, (cxx - 0.46, -D / 2 + 0.26), (cxx + 0.46, -D / 2 + 0.26),
                0.92, 1.96, folds=9, key="blanket", name="bcur")
        cyl("bcur_r", r=0.008, h=1.00, rot=(0, 90, 0),
            loc=(cxx, -D / 2 + 0.26, 1.97), material=M["alu"], collection=g,
            verts=6)
    if cfg.get("net") and placed:
        # 蚊帐：上铺罩一顶。**三片半透的帐面 + 一块顶**，不用 `curtain` 的
        # 褶 —— 褶做出来是一排竖条，读作铁笼子不是纱（2026-09-05 实测）。
        nx = placed[-1][1]
        # 三面帐子做成**有褶**的（褶幅只有 1 厘米，比床帘细得多）——
        # 一整片平板在顶灯下就是块板，交错的窄条才有布的起伏和自阴影
        for sb in (-1, 1):
            curtain(g, M, (nx + sb * 0.47, -D / 2 + 0.24),
                    (nx + sb * 0.47, -D / 2 + 2.16), 1.42, 2.10, folds=11,
                    key="net", amp=0.010, name="net%d" % sb)
        curtain(g, M, (nx - 0.47, -D / 2 + 2.16), (nx + 0.47, -D / 2 + 2.16),
                1.42, 2.10, folds=7, key="net", amp=0.010, name="net_f")
        box("net_t", (0.47, 0.96, 0.006), loc=(nx, -D / 2 + 1.20, 2.10),
            material=M["net"], collection=g)
        # 下摆：底边那道压边比帐面实一点，帐子才有"下面是敞开的"那个交代
        for sb in (-1, 1):
            box("net_h%d" % sb, (0.010, 0.96, 0.020),
                loc=(nx + sb * 0.47, -D / 2 + 1.20, 1.43),
                material=M["linen"], collection=g)
        box("net_hf", (0.47, 0.010, 0.020), loc=(nx, -D / 2 + 2.16, 1.43),
            material=M["linen"], collection=g)
        for sb in (-1, 1):                # 四角吊纱的细绳
            cyl("net_s%d" % sb, r=0.004, h=0.16,
                loc=(nx + sb * 0.44, -D / 2 + 1.20, 2.18), material=M["alu"],
                collection=g, verts=6)
    # 书桌沿北墙，**避开门**
    dx = _clear_u(W, dps, D / 2, half=0.75)
    if dx is not None:
        small_desk(g, M, (dx, D / 2 - 0.42, 0.0), w=1.1, d=0.55,
                   lamp=cfg["lamp"], gl=gl)
        for i in range(rng.randrange(3, 6)):
            box("bk_book%d" % i, (0.028, 0.12, 0.085),
                loc=(dx - 0.38 + i * 0.07, D / 2 - 0.30, 0.83),
                rot=(0, rng.uniform(-4, 4), 0),
                material=M[rng.choice(["paper", "accent", "accent2", "ply"])],
                collection=g)
        mug(g, M, (dx + 0.34, D / 2 - 0.55, 0.762), key="enamel",
            name="dmug")
        # 暖水瓶：宿舍桌下永远有一只
        cyl("thermos", r=0.075, h=0.32, loc=(dx + 0.62, D / 2 - 0.36, 0.16),
            material=M["accent"], collection=g, verts=16)
        cyl("thermos_c", r=0.048, h=0.055, loc=(dx + 0.62, D / 2 - 0.36, 0.35),
            material=M["plastic_d"], collection=g, verts=12)
        # 台上一台合着的笔记本
        box("lap", (0.16, 0.115, 0.010), loc=(dx - 0.05, D / 2 - 0.60, 0.755),
            rot=(0, 0, rng.uniform(-12, 12)), material=M["alu_dark"],
            collection=g, bevel=0.006)
        wall_shelf(g, M, (dx, D / 2 - 0.02, 1.36), rot=(0, 0, 0), w=1.00,
                   d=0.22, tiers=2, gap=0.30, name="dsh")
        for i in range(4):
            box("sh_it%d" % i, (0.035, 0.08, 0.075),
                loc=(dx - 0.34 + i * 0.16, D / 2 - 0.14, 1.44),
                rot=(0, 0, rng.uniform(-6, 6)),
                material=M[rng.choice(["paper", "accent", "carton", "ply"])],
                collection=g)
        pin_photos(g, M, (dx, D / 2 - 0.02, 1.86), rot=(0, 0, 0), n=6,
                   seed=cfg["seed"], spread=(0.36, 0.14))
        # 镜子 + 脸盆：北墙的另一半
        box("mirror", (0.16, 0.010, 0.22), loc=(dx - 0.95, D / 2 - 0.10, 1.55),
            material=M["alu"], collection=g, bevel=0.006)
        box("mirror_g", (0.145, 0.004, 0.20),
            loc=(dx - 0.95, D / 2 - 0.115, 1.55), material=M["glass_dark"],
            collection=g)
    # 柜子：贴东墙或者西墙，挑没门的那面
    walls = {d["wall"] for d in ds}
    lock_x = None
    if "E" not in walls:
        lock_x = W / 2 - 0.20
        lockers(g, M, lock_x, -D / 2 + 2.6, D / 2 - 1.0, axis="x",
                h=1.82, mat_key="alu_dark")
    elif "W" not in walls:
        lock_x = -W / 2 + 0.20
        lockers(g, M, lock_x, -D / 2 + 2.6, D / 2 - 1.0, axis="x",
                h=1.82, mat_key="alu_dark")
    if lock_x is not None:
        sgn = 1.0 if lock_x > 0 else -1.0
        for i in range(3):                # 柜顶上堆的箱子和盆
            carton(g, M, (lock_x - sgn * 0.02, -D / 2 + 2.9 + i * 0.42, 1.82),
                   size=(0.20, 0.16, 0.12), rot=rng.uniform(-14, 14),
                   name="lctn%d" % i)
        cyl("basin", r=0.19, h=0.10,
            loc=(lock_x - sgn * 0.30, D / 2 - 1.35, 0.05), material=M["accent2"],
            collection=g, verts=20)
        bucket(g, M, (lock_x - sgn * 0.30, D / 2 - 1.85, 0.0), r=0.13, h=0.22,
               key="accent", name="dbkt")
    # 挂在床架上的一条晾衣绳 + 几件衣服
    if n >= 2:
        cyl("line", r=0.005, h=step * (n - 1), rot=(0, 90, 0),
            loc=(0.0, -D / 2 + 0.35, 1.92), material=M["alu"], collection=g,
            verts=6)
        for i in range(4):
            box("hang%d" % i, (0.13, 0.02, rng.uniform(0.28, 0.42)),
                loc=(x0 + rng.uniform(0.2, max(0.3, step * (n - 1) - 0.2)),
                     -D / 2 + 0.35, 1.92 - 0.22),
                rot=(0, 0, rng.uniform(-8, 8)),
                material=M[rng.choice(["linen", "accent", "felt", "denim"])],
                collection=g)
    # 拖鞋 + 塑料凳 + 垃圾桶 + 插排：**地面上的小东西才让屋子像有人住**
    for i in range(2):
        box("slip%d" % i, (0.055, 0.13, 0.025),
            loc=(x0 + rng.uniform(-0.3, 0.9), -D / 2 + 2.35 + i * 0.14, 0.025),
            rot=(0, 0, rng.uniform(-30, 30)), material=M["plastic_d"],
            collection=g, bevel=0.012)
    stool(g, M, (x0 + step * 0.5, D / 2 - 1.45, 0.0), rot=rng.uniform(0, 90),
          key="plastic", name="dstl")
    cyl("dbin", r=0.11, h=0.28, loc=(W / 2 - 0.55, -D / 2 + 2.5, 0.14),
        material=M["plastic_d"], collection=g, verts=12)
    box("strip", (0.10, 0.032, 0.018), loc=(-W / 2 + 0.55, D / 2 - 0.30, 0.018),
        rot=(0, 0, 14), material=M["enamel"], collection=g, bevel=0.006)
    cable(g, M, [(-W / 2 + 0.45, D / 2 - 0.30, 0.02),
                 (-W / 2 + 0.16, D / 2 - 0.22, 0.05),
                 (-W / 2 + 0.13, D / 2 - 0.22, 0.30)],
          r=0.007, key="wire", name="dcab")
    poster(g, M, (rng.uniform(-1.0, 1.0), D / 2 - 0.13, 1.62), w=0.42,
           h=0.59, key=rng.choice(["accent", "accent2", "paper"]),
           tilt=rng.uniform(-3, 3))
    # 挂钟：宿舍墙上那只永远慢五分钟的
    wall_clock(g, M, (rng.uniform(-1.4, 1.4), D / 2 - 0.15, 2.32), r=0.13)
    socket_plate(g, M, (-W / 2 + 0.12, -0.6, 0.32), rot=(0, 0, 90))
    _skirt_ring(g, M, W, D)
    switches_by_doors(g, M, W, D, ds)
    door_mats(g, M, W, D, ds, key="rubber")
    from build_f5 import ceiling_lights
    # 灯的支数**跟房间宽度走**：502 有 10.9 m，两支撑不满；504 只有 4.2 m，
    # 三支就成了办公室。灭掉哪一支写在 DORM_SET 里 —— 那是"这屋住着谁"的一部分。
    n_lamp = min(3, max(1, int(round(W / 3.6))))
    rows = [(-(n_lamp - 1) / 2.0 + i) * (W / (n_lamp + 0.6)) for i in range(n_lamp)]
    ceiling_lights(g, gl, M, W, D, H, rows=rows, axis="y", energy=168.0,
                   on_pattern=cfg["light"])


# ---------------------------------------------------------------- 楼梯厅
def f5_stair(g, gl, M, W, D, H, ds, dps):
    """环的两根立柱：**上下贯通**，同时接北通道和中通道。

    一跑梯段往下 + 一段平台。梯段尽头**砌死**（防火门锁着）——
    这一夜不许跑楼梯逃跑，那会把整层的压力泄掉。栏杆留着，
    读得出"这儿本来是楼梯"就够。
    """
    rng = random.Random(abs(hash(_CUR[0])) % 6151)
    # 梯段：从北往南下行，摆在西半边，东半边留出通道
    steps = 11
    rise, tread = 0.17, 0.28
    sx = -W / 2 + 0.95
    for i in range(steps):
        y = D / 2 - 1.6 - i * tread
        box("st%d" % i, (0.62, tread / 2, (0.10 + i * rise) / 2 + 0.02),
            loc=(sx, y, -(0.10 + i * rise) / 2 + 0.02),
            material=M["concrete"], collection=g)
    # 梯段是往下的 -> 上面那个洞用栏杆围起来
    for i in range(9):
        cyl("bal%d" % i, r=0.016, h=1.05,
            loc=(sx + 0.68, D / 2 - 1.5 - i * 0.34, 0.52),
            material=M["steel"], collection=g, verts=8)
    cyl("hrail", r=0.024, h=steps * tread + 0.4, rot=(90, 0, 0),
        loc=(sx + 0.68, D / 2 - 1.5 - 4 * 0.34, 1.05), material=M["steel"],
        collection=g, verts=10)
    # 靠墙那道扶手 + 托架
    cyl("wrail", r=0.022, h=D - 1.4, rot=(90, 0, 0),
        loc=(-W / 2 + 0.16, 0.0, 1.02), material=M["steel"], collection=g,
        verts=10)
    for i in range(5):
        box("wrb%d" % i, (0.045, 0.014, 0.014),
            loc=(-W / 2 + 0.10, -D / 2 + 1.4 + i * (D - 2.8) / 4.0, 1.02),
            material=M["steel"], collection=g)
    # 楼层牌 + 消防栓 + 一桶沙
    box("flr_plate", (0.20, 0.008, 0.26), loc=(-W / 2 + 0.14, -D / 2 + 1.3,
                                               1.70),
        rot=(0, 0, 90), material=M["accent"], collection=g)
    # **这两样都挪到东墙中段**（踩过 2026-09-04）：第一版摆在 y=-D/2+1.0
    # 和 -D/2+2.2，正好压在通往中通道那扇门的视线上，射线自检当场报
    # 「门 corm_w 被 hose 挡住」。东墙上两扇门在 y=±4.8，中段 y=-1.5..0.6
    # 是整面墙唯一没有门的一段。
    extinguisher(g, M, (W / 2 - 0.30, -1.5, 0.0))
    hose_reel(g, M, (W / 2 - 0.13, 0.6, 1.18), rot=(0, 0, -90))
    fire_alarm(g, M, (W / 2 - 0.12, -0.5, 1.42), rot=(0, 0, -90))
    # 消防砂桶 + 一把扔在这儿的椅子 + 几只堆着的纸箱：楼梯厅永远在堆东西
    bucket(g, M, (W / 2 - 0.45, 1.55, 0.0), r=0.15, h=0.26, key="red",
           name="sand")
    for i in range(3):
        carton(g, M, (W / 2 - 0.55 + rng.uniform(-0.06, 0.06),
                      2.55 + rng.uniform(-0.05, 0.05), i * 0.32),
               size=(0.26, 0.20, 0.16), rot=rng.uniform(-16, 16),
               name="sctn%d" % i)
    stool(g, M, (W / 2 - 0.70, -2.6, 0.0), rot=24.0, key="plastic",
          name="sstl")
    box("oldchair", (0.20, 0.20, 0.014), loc=(-W / 2 + 0.85, -3.3, 0.44),
        rot=(0, 0, 28), material=M["ply"], collection=g, bevel=0.01)
    for du, dv in ((-0.16, -0.16), (0.16, -0.16), (-0.16, 0.16), (0.16, 0.16)):
        cyl("ocl%d%d" % (int(du * 10), int(dv * 10)), r=0.012, h=0.44,
            loc=(-W / 2 + 0.85 + du, -3.3 + dv, 0.22), material=M["steel"],
            collection=g, verts=6)
    # 明装电缆立管：楼梯厅的墙上一定有一竖排管
    wall_pipe(g, M, (W / 2 - 0.18, -3.6, 0.20), (W / 2 - 0.18, -3.6, H - 0.15),
              r=0.024, clips=4, name="riser")
    wall_pipe(g, M, (W / 2 - 0.26, -3.6, 0.20), (W / 2 - 0.26, -3.6, H - 0.15),
              r=0.016, clips=4, mat_key="alu_dark", name="riser2")
    # 一颗裸灯泡：楼梯厅的光比走廊差一档，这颗是它的来源之一
    cyl("bulb_c", r=0.006, h=0.30, loc=(sx + 0.9, -1.0, H - 0.15),
        material=M["wire"], collection=g, verts=6)
    sphere("bulb", r=0.045, loc=(sx + 0.9, -1.0, H - 0.34), material=M["led"],
           collection=g)
    point("bulb_l", (sx + 0.9, -1.0, H - 0.36), energy=42.0,
          color=(1.00, 0.86, 0.66), radius=0.05, collection=gl)
    # ---- 上跑那段梯板的**底面**（头顶那块斜板）
    #
    # 往下走的那跑梯段**在画面里根本看不见**：全景垂直只有 ±60 度，
    # 眼高 1.62 时能看到的地面只有半径 0.94 m 以内，梯段在 1.7 m 开外、
    # 而且在地平面以下 —— 整跑都在视锥外面（第一版就是，图上只有一片空地）。
    #
    # 所以"这儿是楼梯"这件事得靠**头顶**说：上一层那跑梯段的底面斜压下来，
    # 一眼就知道楼还有上面，也把楼梯厅那种被夹住的感觉给足了。
    box("up_soffit", (0.68, 2.05, 0.09), loc=(sx, 2.9, 2.62), rot=(-31, 0, 0),
        material=M["concrete"], collection=g)
    box("up_beam", (0.72, 0.10, 0.16), loc=(sx, 1.15, 2.02),
        material=M["concrete"], collection=g)
    paper_scatter(g, M, (0.4, -D / 2 + 3.4), n=5, r=0.7, seed=17)
    paper_scatter(g, M, (-0.3, 2.2), n=3, r=0.5, seed=71, name="lit2")
    _skirt_ring(g, M, W, D)
    switches_by_doors(g, M, W, D, ds)
    # 楼梯厅的光是**应急绿为主**：两块出口牌 + 一支很暗的顶灯
    exit_lamp(g, gl, M, (W / 2 - 0.26, D / 2 - 2.2, 2.35), rot=(0, 0, -90),
              energy=14.0)
    exit_lamp(g, gl, M, (W / 2 - 0.26, -D / 2 + 3.0, 2.35), rot=(0, 0, -90),
              energy=14.0)
    emergency_light(g, M, (-W / 2 + 0.13, 2.4, 2.45), rot=(0, 0, 90))
    from build_f5 import ceiling_lights
    ceiling_lights(g, gl, M, W, D, H, rows=[-3.2, 3.2], axis="x",
                   energy=230.0, on_pattern=[True, False])


# ---------------------------------------------------------------- 盥洗室
def f5_bath(g, gl, M, W, D, H, ds, dps):
    """一排洗手台 + 镜子 + 三个淋浴隔间。地砖、地漏、常年不干的地面。

    **湿**是这间屋唯一要说清楚的事：水渍（`puddle` 那种低粗糙度的反光片）、
    挂着的帘子、堆着的塑料盆、墙上的水管、下水沟。干干净净的瓷砖间
    读起来是样板房，不是住了两百人的宿舍楼。
    """
    rng = random.Random(91)
    # 洗手台：沿南墙
    for i in range(4):
        x = -W / 2 + 1.0 + i * 0.85
        box("bsn%d" % i, (0.30, 0.24, 0.075), loc=(x, -D / 2 + 0.42, 0.83),
            material=M["enamel"], collection=g, bevel=0.02)
        cyl("bsnb%d" % i, r=0.115, h=0.05, loc=(x, -D / 2 + 0.42, 0.79),
            material=M["plastic_d"], collection=g, verts=18)
        cyl("tap%d" % i, r=0.013, h=0.24, loc=(x, -D / 2 + 0.20, 0.98),
            material=M["steel"], collection=g, verts=10)
        cyl("tapsp%d" % i, r=0.010, h=0.12, rot=(66, 0, 0),
            loc=(x, -D / 2 + 0.26, 1.09), material=M["steel"], collection=g,
            verts=8)
        box("mir%d" % i, (0.32, 0.008, 0.42), loc=(x, -D / 2 + 0.13, 1.55),
            material=M["alu"], collection=g)
        box("mirg%d" % i, (0.30, 0.004, 0.40), loc=(x, -D / 2 + 0.145, 1.55),
            material=M["glass_dark"], collection=g)
        # 台上：牙缸 / 肥皂盒 / 一瓶洗发水，四个位各不一样
        if i != 2:
            cyl("tcup%d" % i, r=0.035, h=0.10,
                loc=(x + 0.22, -D / 2 + 0.36, 0.955),
                material=M[rng.choice(["accent", "accent2", "enamel"])],
                collection=g, verts=12)
            for k in range(2):
                cyl("tbr%d_%d" % (i, k), r=0.004, h=0.15, rot=(6, 4 * k, 0),
                    loc=(x + 0.22 + k * 0.012, -D / 2 + 0.36, 1.05),
                    material=M["plastic"], collection=g, verts=6)
        if i % 2 == 0:
            box("soap%d" % i, (0.045, 0.032, 0.014),
                loc=(x - 0.20, -D / 2 + 0.34, 0.92), rot=(0, 0, 12),
                material=M["enamel"], collection=g, bevel=0.008)
        if i == 1:
            bottle(g, M, (x - 0.26, -D / 2 + 0.52, 0.905), h=0.19, r=0.032,
                   key="accent2", name="shmp")
    box("cnt", (W / 2 - 1.2, 0.30, 0.03), loc=(0.0, -D / 2 + 0.42, 0.79),
        material=M["steel"], collection=g, bevel=0.006)
    # 淋浴隔间：沿北墙，**门在北墙正中，所以隔间只能分到门的两边**。
    #
    # 上一版是"从西往东排三间、`free()` 挡不住就跳过"—— 门在 at=0，
    # 后两间离门只有 0.86 / 0.95 米，被 `free()` 静默跳掉，
    # 渲出来整间盥洗室**一个淋浴间都没有**（2026-09-05 从图上抓出来的）。
    #
    # 现在明确分两组：西边两间淋浴、东边两间厕位。也更像真的宿舍盥洗室
    # —— 淋浴和厕位本来就是分开的两排。
    walls = {d["wall"] for d in ds}
    for i, x in enumerate((-W / 2 + 0.55, -W / 2 + 1.60)):
        if not free((x, D / 2 - 0.7), dps, keep=1.0, r=0.6):
            continue
        for sx in (-1, 1):
            box("cub%d_%d" % (i, sx), (0.02, 0.55, 0.95),
                loc=(x + sx * 0.48, D / 2 - 0.65, 0.95),
                material=M["plastic"], collection=g)
        box("cub%d_t" % i, (0.48, 0.02, 0.95), loc=(x, D / 2 - 1.20, 0.95),
            material=M["plastic"], collection=g)
        cyl("shr%d" % i, r=0.035, h=0.05, loc=(x, D / 2 - 0.5, 1.98),
            material=M["steel"], collection=g, verts=12)
        cyl("shrh%d" % i, r=0.022, h=0.14, rot=(56, 0, 0),
            loc=(x, D / 2 - 0.58, 1.92), material=M["steel"], collection=g,
            verts=10)
        wall_pipe(g, M, (x, D / 2 - 0.16, 0.9), (x, D / 2 - 0.16, 2.0),
                  r=0.014, clips=2, name="shp%d" % i)
        cyl("shrail%d" % i, r=0.010, h=0.92, rot=(0, 90, 0),
            loc=(x, D / 2 - 1.16, 1.92), material=M["alu"], collection=g,
            verts=8)
        if i == 0:                        # 一间拉着、一间敞着
            curtain(g, M, (x - 0.44, D / 2 - 1.16), (x + 0.44, D / 2 - 1.16),
                    0.34, 1.90, folds=9, key="linen", name="shc%d" % i)
        else:
            curtain(g, M, (x + 0.16, D / 2 - 1.16), (x + 0.44, D / 2 - 1.16),
                    0.34, 1.90, folds=4, key="plastic", name="shc%d" % i)
        # 隔间底下那双拖鞋
        for k in range(2):
            box("bslip%d_%d" % (i, k), (0.055, 0.125, 0.026),
                loc=(x - 0.16 + k * 0.15, D / 2 - 1.42, 0.026),
                rot=(0, 0, rng.uniform(-24, 24)), material=M["plastic_d"],
                collection=g, bevel=0.012)
    # ---- 东边两间厕位：隔板 + 一扇半开的隔间门 + 蹲位
    for i, x in enumerate((W / 2 - 1.62, W / 2 - 0.57)):
        if not free((x, D / 2 - 0.7), dps, keep=1.0, r=0.6):
            continue
        for sx in (-1, 1):
            box("wc%d_%d" % (i, sx), (0.02, 0.62, 0.88),
                loc=(x + sx * 0.48, D / 2 - 0.72, 1.02),
                material=M["plastic"], collection=g)
        box("wc%d_b" % i, (0.48, 0.02, 0.88), loc=(x, D / 2 - 0.10, 1.02),
            material=M["plastic"], collection=g)
        # 隔间门：一扇往外半开，一扇关着
        ang = 42.0 if i == 0 else 4.0
        a = math.radians(ang)
        box("wcd%d" % i, (0.44, 0.016, 0.72),
            loc=(x - 0.48 + 0.44 * math.cos(a), D / 2 - 1.34 - 0.44
                 * math.sin(a), 1.10),
            rot=(0, 0, -ang), material=M["plastic"], collection=g, bevel=0.006)
        # 蹲位 + 冲水管
        box("wcp%d" % i, (0.20, 0.30, 0.020), loc=(x, D / 2 - 0.72, 0.022),
            material=M["enamel"], collection=g, bevel=0.02)
        box("wcp%d_i" % i, (0.11, 0.20, 0.014), loc=(x, D / 2 - 0.72, 0.026),
            material=M["black"], collection=g)
        wall_pipe(g, M, (x, D / 2 - 0.16, 0.30), (x, D / 2 - 0.16, 1.30),
                  r=0.014, clips=2, name="wcpp%d" % i)
    # 热水器 + 立管：北墙东段那块空墙
    box("heater", (0.19, 0.16, 0.30), loc=(W / 2 - 0.95, D / 2 - 0.24, 1.85),
        material=M["enamel"], collection=g, bevel=0.02)
    wall_pipe(g, M, (W / 2 - 0.95, D / 2 - 0.14, 0.30),
              (W / 2 - 0.95, D / 2 - 0.14, 1.55), r=0.018, clips=3,
              name="hp1")
    wall_pipe(g, M, (W / 2 - 1.12, D / 2 - 0.14, 0.30),
              (W / 2 - 1.12, D / 2 - 0.14, 1.55), r=0.018, clips=3,
              mat_key="brass", name="hp2")
    # 一摞塑料盆 + 水桶 + 挂着的毛巾
    for i in range(4):
        cyl("stack%d" % i, r=0.20 - i * 0.004, h=0.075,
            loc=(W / 2 - 0.45, -0.15 + 0.0, 0.05 + i * 0.055),
            rot=(0, 0, i * 22), material=M[rng.choice(["accent", "accent2",
                                                       "plastic"])],
            collection=g, verts=20)
    bucket(g, M, (W / 2 - 0.48, 0.65, 0.0), r=0.14, h=0.24, key="accent2",
           name="bbkt")
    bucket(g, M, (W / 2 - 0.44, -0.95, 0.0), r=0.13, h=0.22, key="plastic",
           name="bbkt2")
    for i, dy in enumerate((1.45, 1.05)):
        towel(g, M, (W / 2 - 0.12, dy, 1.72), rot=(0, 0, -90), w=0.20,
              h=0.42, key=("linen" if i else "accent2"), name="btw%d" % i)
    # 湿：水渍 + 下水沟 + 地漏箅子
    for i, (px, py, r) in enumerate(((1.05, 0.62, 0.30), (-1.6, 0.30, 0.22))):
        puddle(g, M, (px, py), r=r, name="bpud%d" % i)
    floor_tape(g, M, (-W / 2 + 0.4, 0.4), (W / 2 - 0.4, 0.4), w=0.06,
               key="alu", name="chan")
    floor_grate(g, M, (0.0, 0.4), w=0.20, name="bgrt")
    floor_grate(g, M, (-1.9, 0.4), w=0.18, name="bgrt2")
    mop_set(g, M, (W / 2 - 0.55, -D / 2 + 1.5, 0.0), rot=(0, 0, -90))
    wet_sign(g, M, (-2.2, -1.0, 0.0), rot=-16.0, name="bwet")
    wall_vent(g, M, (W / 2 - 0.13, 1.6, 2.35), rot=(0, 0, -90))
    cyl("bbin", r=0.13, h=0.32, loc=(-W / 2 + 0.42, -1.4, 0.16),
        material=M["plastic_d"], collection=g, verts=14)
    _skirt_ring(g, M, W, D, h=0.06)
    switches_by_doors(g, M, W, D, ds)
    from build_f5 import ceiling_lights
    ceiling_lights(g, gl, M, W, D, H, rows=[-1.3, 1.3], axis="x",
                   energy=185.0, on_pattern=[True, True])
    # 镜前那排灯 —— 冷白，把脸打得很难看，这正是宿舍盥洗室的样子
    area("mirror_lt", (0.0, -D / 2 + 0.45, 2.05), rot=(35, 0, 0),
         size=(3.4, 0.30), energy=70.0, color=(0.92, 0.96, 1.00),
         collection=gl)


# ---------------------------------------------------------------- 晾晒间
def f5_dry(g, gl, M, W, D, H, ds, dps):
    """绳子上挂满衣服。**这一层视野最差的一间** —— 一排排布把屋子切碎了。"""
    rng = random.Random(77)
    for r_i, y in enumerate((-1.9, -0.7, 0.6, 1.9)):
        cyl("ln%d" % r_i, r=0.005, h=W - 0.6, rot=(0, 90, 0),
            loc=(0.0, y, 1.95), material=M["alu"], collection=g, verts=6)
        n = rng.randrange(5, 8)
        for i in range(n):
            x = -W / 2 + 0.7 + i * (W - 1.4) / max(1, n - 1)
            if not free((x, y), dps, keep=1.0, r=0.30):
                continue
            hh = rng.uniform(0.30, 0.68)
            box("cl%d_%d" % (r_i, i), (rng.uniform(0.11, 0.19), 0.015, hh),
                loc=(x, y, 1.95 - hh - 0.03),
                rot=(0, 0, rng.uniform(-7, 7)),
                material=M[rng.choice(["linen", "blanket", "felt", "accent",
                                       "accent2", "denim"])],
                collection=g, bevel=0.01)
            cyl("pg%d_%d" % (r_i, i), r=0.006, h=0.07, rot=(90, 0, 0),
                loc=(x, y, 1.96), material=M["plastic"], collection=g, verts=6)
    # 一条挂到底的大床单：**把屋子从中间切开**，这间屋的压迫感全在它
    if free((-1.15, 1.25), dps, keep=0.9, r=0.5):
        curtain(g, M, (-1.72, 1.25), (-0.58, 1.25), 0.28, 1.92, folds=9,
                key="linen", name="sheet")
    # 折叠晾衣架：两片斜梯 + 一排横杆
    ax, ay = W / 2 - 0.95, -D / 2 + 1.35
    for sb in (-1, 1):
        for k in range(2):
            box("drk%d_%d" % (sb, k), (0.020, 0.020, 0.58),
                loc=(ax + sb * 0.30, ay + k * 0.48 - 0.24, 0.58),
                rot=(0, sb * 7, 0), material=M["alu"], collection=g)
    for k in range(6):
        cyl("drkb%d" % k, r=0.008, h=0.62, rot=(0, 90, 0),
            loc=(ax, ay - 0.24 + k * 0.096, 1.09), material=M["alu"],
            collection=g, verts=6)
    for k, kk in enumerate(("accent2", "linen", "denim")):
        box("drkt%d" % k, (0.12, 0.014, 0.21),
            loc=(ax + (k - 1) * 0.20, ay - 0.14 + k * 0.14, 0.90),
            rot=(0, 0, 90), material=M[kk], collection=g, bevel=0.01)
    # 衣架挂杆 + 一排空衣架
    cyl("hrail_d", r=0.010, h=1.30, rot=(0, 90, 0),
        loc=(-W / 2 + 1.05, D / 2 - 0.45, 1.86), material=M["alu"],
        collection=g, verts=8)
    for i in range(6):
        hx = -W / 2 + 0.50 + i * 0.16
        cyl("hgr%d" % i, r=0.004, h=0.11, rot=(90, 0, 0),
            loc=(hx, D / 2 - 0.45, 1.81), material=M["alu"], collection=g,
            verts=6)
        box("hgb%d" % i, (0.085, 0.006, 0.006), loc=(hx, D / 2 - 0.45, 1.76),
            rot=(0, 0, rng.uniform(-8, 8)), material=M["alu"], collection=g)
    radiator(g, M, (0.0, -D / 2 + 0.10, 0.42), w=1.6, h=0.52)
    # 除湿机：一台还在转的 + 底下接的一桶水
    box("dehum", (0.20, 0.16, 0.34), loc=(W / 2 - 0.60, -D / 2 + 0.65, 0.34),
        material=M["enamel"], collection=g, bevel=0.02)
    box("dehum_l", (0.010, 0.008, 0.008),
        loc=(W / 2 - 0.60, -D / 2 + 0.48, 0.60), material=M["led_grn"],
        collection=g)
    wall_vent(g, M, (-W / 2 + 0.13, 1.4, 2.30), rot=(0, 0, 90))
    bucket(g, M, (W / 2 - 0.55, -D / 2 + 1.25, 0.0), r=0.13, h=0.22,
           key="accent2", name="dybkt")
    basket(g, M, (-W / 2 + 0.55, -D / 2 + 0.95, 0.0), rot=18.0, key="accent",
           seed=9, name="dybsk")
    carton(g, M, (-W / 2 + 0.52, D / 2 - 1.15, 0.0), size=(0.13, 0.11, 0.08),
           rot=-10.0, name="pegbox")
    for i in range(9):                    # 盒里冒出来的夹子
        cyl("peg%d" % i, r=0.008, h=0.035, rot=(rng.uniform(0, 60), 0,
                                                rng.uniform(0, 180)),
            loc=(-W / 2 + 0.52 + rng.uniform(-0.08, 0.08),
                 D / 2 - 1.15 + rng.uniform(-0.06, 0.06), 0.17),
            material=M[rng.choice(["accent", "accent2", "plastic"])],
            collection=g, verts=6)
    puddle(g, M, (0.75, -1.75), r=0.28, name="dypud")
    floor_grate(g, M, (0.6, 2.2), w=0.18, name="dygrt")
    _skirt_ring(g, M, W, D, h=0.06)
    switches_by_doors(g, M, W, D, ds)
    from build_f5 import ceiling_lights
    ceiling_lights(g, gl, M, W, D, H, rows=[0.6], axis="x", energy=140.0,
                   on_pattern=[True])


# ---------------------------------------------------------------- 电梯
def f5_ele(g, gl, M, W, D, H, ds, dps):
    """从 4F 上来的那台。**很小**（3.0 x 3.2），四面墙离相机不到 1.6 m。

    ## 2026-09-05 重做

    上一版的轿厢是**纯黑的**：墙和天花都用 alu_dark（底色 0.085），
    只有一块 70 W 的顶灯 —— 渲出来除了门就是一片黑，看不出这是电梯。
    电梯轿厢在现实里恰恰是这栋楼**最亮**的地方（不锈钢 + 一整面灯罩），
    所以这一版把墙换成拉丝不锈钢、顶灯翻倍，再补上轿厢该有的东西：
    背墙那面镜子、扶手、广告框、检修口、层站显示、地垫、踢脚的划痕。
    """
    walls = {d["wall"] for d in ds}
    from build_f5 import _wbox
    # 壁板材质：**不能用 M["alu"]**（金属度 0.9）。金属靠反射环境成像，
    # 而轿厢是个封闭的暗盒子 —— 没东西可反射，渲出来就是一片近黑的板。
    # 换成浅灰层压板（金属度 0.15），它靠漫反射亮起来，才是电梯该有的样子。
    if "car_wall" not in M:
        M["car_wall"] = mat("mat_f5_carwall", (0.430, 0.440, 0.450),
                            rough=0.34, metal=0.15, spec=0.55)
    # 三面壁板（有门那面不做）：大板 + 中间一条腰线
    for wall in ("N", "S", "W", "E"):
        if wall in walls:
            continue
        _wbox("panel_" + wall, g, M, wall, W, D, (W / 2 - 0.18, 0.012, 0.62),
              n=0.02, z=1.12, key="car_wall", bevel=0.01)
        _wbox("band_" + wall, g, M, wall, W, D, (W / 2 - 0.18, 0.016, 0.020),
              n=0.026, z=1.74, key="alu_dark")
        _wbox("kick_" + wall, g, M, wall, W, D, (W / 2 - 0.14, 0.010, 0.09),
              n=0.018, z=0.09, key="alu_dark")
    # 背墙那面镜子（**用深玻璃不用真镜面**：真镜子在 96 采样下噪点很重，
    # 而且轿厢里没人，反射出来只是一间空轿厢，不值那个采样）
    back = "N" if "N" not in walls else ("W" if "W" not in walls else "S")
    _wbox("mir_f", g, M, back, W, D, (W / 2 - 0.42, 0.008, 0.52), n=0.032,
          z=1.30, key="alu", bevel=0.006)
    _wbox("mir_g", g, M, back, W, D, (W / 2 - 0.45, 0.006, 0.49), n=0.040,
          z=1.30, key="glass_dark")
    # 操作面板 + 楼层显示
    box("btn_panel", (0.10, 0.012, 0.46), loc=(W / 2 - 0.18, -D / 2 + 0.55,
                                               1.25),
        rot=(0, 0, -90), material=M["alu_dark"], collection=g)
    for i in range(6):
        cyl("btn%d" % i, r=0.017, h=0.008, rot=(0, 90, 0),
            loc=(W / 2 - 0.21, -D / 2 + 0.55 + (0.04 if i % 2 else -0.04),
                 1.05 + (i // 2) * 0.11),
            material=M["amber"] if i == 4 else M["plastic"], collection=g,
            verts=12)
    box("floor_disp", (0.14, 0.010, 0.08), loc=(W / 2 - 0.19, -D / 2 + 0.55,
                                                1.62),
        rot=(0, 0, -90), material=M["led_red"], collection=g)
    # 三面扶手（有门那面没有）
    cyl("handrail", r=0.019, h=W - 0.5, rot=(0, 90, 0),
        loc=(0.0, D / 2 - 0.14, 0.88), material=M["steel"], collection=g,
        verts=10)
    for sx in (-1, 1):
        if ("E" if sx > 0 else "W") in walls:
            continue
        cyl("handrail%d" % sx, r=0.019, h=D - 0.5, rot=(90, 0, 0),
            loc=(sx * (W / 2 - 0.14), 0.0, 0.88), material=M["steel"],
            collection=g, verts=10)
    # 广告框：轿厢侧壁那块永远贴着通知的板
    side = "S" if "S" not in walls else ("N" if "N" not in walls else "W")
    _wbox("adf", g, M, side, W, D, (0.24, 0.010, 0.32), n=0.030, z=1.44,
          key="alu_dark", bevel=0.006)
    _wbox("adp", g, M, side, W, D, (0.215, 0.006, 0.295), n=0.038, z=1.44,
          key="paper")
    # 检修口 + 排风口 + 摄像头
    box("hatch", (0.28, 0.22, 0.008), loc=(-0.55, 0.35, H - 0.015),
        material=M["alu_dark"], collection=g)
    dome_cam(g, M, (0.0, D / 2 - 0.5, H - 0.02))
    # 地垫：轿厢地上那块脏垫子
    box("carmat", (W / 2 - 0.40, D / 2 - 0.42, 0.005), loc=(0.0, 0.0, 0.005),
        rot=(0, 0, 1.5), material=M["rubber"], collection=g)
    _skirt_ring(g, M, W, D, h=0.07)
    # 轿厢灯：一整块顶棚灯，**很亮** —— 电梯是这一层唯一没有阴影的地方
    # 灯罩用**很弱的自发光**（0.55），不是 M["led"] 那种 2.2 ——
    # 2.2 铺满 2.4x2.6 的顶棚，整个轿厢在 AgX 下直接过曝成一片白纸，
    # 不锈钢的拉丝、镜子、扶手全没了（2026-09-05 实测）。
    if "car_panel" not in M:
        M["car_panel"] = mat_emit("mat_f5_carpanel", (0.94, 0.96, 1.00), 0.55,
                                  base=(0.50, 0.51, 0.52))
    box("car_ceil", (W / 2 - 0.30, D / 2 - 0.32, 0.012), loc=(0.0, 0.0,
                                                              H - 0.02),
        material=M["car_panel"], collection=g)
    # **rot 必须是 0** —— 面光沿自己的 -Z 发射，(180,0,0) 是把它翻过来朝上打。
    # 上一版就是 180：70 W 全打在天花板上，轿厢里一片漆黑；我把功率加到 210
    # 之后变成天花板过曝、轿厢照样黑（2026-09-05 两次都栽在这一个数上）。
    area("car_lt", (0.0, 0.0, H - 0.09), size=(2.2, 2.3), energy=86.0,
         color=(0.95, 0.97, 1.00), collection=gl)


# ================================================================ 员工影厅 506
def _tiers_x(g, M, x0, rows, y0, y1, rise=0.22, depth=1.5, seats=3,
             seat_key="felt"):
    """沿 **x** 升起的阶梯座席（`_kit.tiered_seating` 只会沿 y 排）。

    银幕在西墙，所以人是朝 -X 看的：越往东的排越高、也越远。
    座椅沿 y 排开，`y0..y1` 是这一排占的范围。
    """
    for r in range(rows):
        x = x0 + r * depth
        z = r * rise
        box("tstep%d" % r, (depth / 2, (y1 - y0) / 2, (z + rise) / 2 + 0.01),
            loc=(x, (y0 + y1) / 2, (z + rise) / 2), material=M["concrete"],
            collection=g)
        for s in range(seats):
            y = y0 + (s + 0.5) * ((y1 - y0) / float(seats))
            box("tseat%d_%d" % (r, s), (0.22, (y1 - y0) / seats / 2 - 0.05,
                                        0.030),
                loc=(x - 0.10, y, z + rise + 0.44), material=M[seat_key],
                collection=g, bevel=0.02)
            box("tback%d_%d" % (r, s), (0.030, (y1 - y0) / seats / 2 - 0.05,
                                        0.22),
                loc=(x + 0.16, y, z + rise + 0.63), material=M[seat_key],
                collection=g, bevel=0.02)
            for sy in (-1, 1):
                box("tarm%d_%d_%d" % (r, s, sy), (0.19, 0.028, 0.022),
                    loc=(x - 0.06, y + sy * ((y1 - y0) / seats / 2 - 0.03),
                         z + rise + 0.52), material=M["alu_dark"],
                    collection=g, bevel=0.008)


def f5_cine(g, gl, M, W, D, H, ds, dps):
    """**506 员工影厅** —— 正式员工专属（geom 的 `PRIV`）。

    ## 为什么是这个构图

    银幕挂在**西边那面短墙**上，座席朝西一级一级往东升。
    相机站在房间正中，于是一转身就能同时看到三样东西：
    西边亮着的银幕、南边升上去的座席、北边那扇进来的门。
    银幕在长墙上的话，10.9 m 宽的幕布配 5 m 的视距，怎么看都不像影厅。

    ## 光全部来自银幕

    整间屋不开顶灯（`ceiling_lights` 一支都不点）：光源是**银幕本身**
    （`screen_lit` 自发光 + 幕前一盏面光）加上台阶灯和放映机那道锥。
    这是这一层唯一一间"亮着但看不清"的屋子 ——
    亮度全压在一个方向上，人影拖得很长。

    ## 门口那台读卡器

    权限不是抽象规则，它得有个实物。门内侧钉着一台读卡器，
    红灯常亮 = 没刷开。玩家第一次来（还是实习生）看到的就是这盏红灯。
    """
    # ---- 银幕（西墙）
    sx = -W / 2 + 0.14
    box("scr_frame", (0.05, 2.65, 1.28), loc=(sx - 0.03, 0.0, 1.95),
        material=M["black"], collection=g)
    box("screen", (0.02, 2.45, 1.12), loc=(sx, 0.0, 1.95),
        material=M["screen_lit"], collection=g)
    # 遮幅帘：银幕两侧的黑绒，画幅比例是靠它们改的
    for sy in (-1, 1):
        box("mask%d" % sy, (0.06, 0.45, 1.30),
            loc=(sx + 0.02, sy * 3.05, 1.95), material=M["acoustic"],
            collection=g)
    # 银幕的光。**这是全屋的主光** —— 一盏贴着幕面的大面光往东打
    area("scr_lt", (sx + 0.30, 0.0, 1.95), rot=(0, 90, 0), size=(2.2, 4.6),
         energy=190.0, color=(0.66, 0.76, 0.96), collection=gl)
    # ---- 座席：南半边，四排，越往东越高
    _tiers_x(g, M, x0=-2.9, rows=4, y0=-D / 2 + 0.35, y1=-0.95,
             rise=0.24, depth=1.45, seats=3)
    # 台阶灯：一排贴地的小灯，是黑地毯上唯一的指路
    for i in range(5):
        x = -3.6 + i * 1.5
        box("stepl%d" % i, (0.05, 0.012, 0.022), loc=(x, -0.92, 0.10 +
                                                      max(0, i - 1) * 0.24),
            material=M["amber"], collection=g)
    # ---- 放映机：东头吊在顶上，一道锥打到幕上
    box("proj", (0.30, 0.19, 0.13), loc=(W / 2 - 1.6, -1.4, H - 0.42),
        material=M["alu_dark"], collection=g, bevel=0.015)
    cyl("proj_lens", r=0.055, h=0.10, rot=(0, 90, 0),
        loc=(W / 2 - 1.96, -1.4, H - 0.42), material=M["glass_dark"],
        collection=g, verts=16)
    for sy in (-1, 1):
        cyl("proj_rod%d" % sy, r=0.012, h=0.30,
            loc=(W / 2 - 1.6 + sy * 0.2, -1.4, H - 0.15), material=M["steel"],
            collection=g, verts=8)
    # 锥：**能量给得不高** —— 它是"看得见的一道光"，不是照明
    spot("proj_beam", (W / 2 - 2.0, -1.4, H - 0.42), rot=(0, -90, 0),
         energy=95.0, color=(0.80, 0.86, 1.00), angle=26.0, blend=0.22,
         collection=gl)
    # ---- 门口：读卡器 + 一条围栏，把"专属"这件事摆成实物
    dr = [d for d in ds if d["other"] == "corm_c"]
    if dr:
        at, w = dr[0]["at"], dr[0]["w"]
        box("reader", (0.055, 0.028, 0.075),
            loc=(at + w / 2 + 0.28, D / 2 - 0.16, 1.15), material=M["plastic_d"],
            collection=g, bevel=0.008)
        box("reader_led", (0.012, 0.006, 0.006),
            loc=(at + w / 2 + 0.28, D / 2 - 0.19, 1.24), material=M["led_red"],
            collection=g)
        # 围栏柱：两根，中间一条绒绳
        for i, dxx in enumerate((-0.9, 0.9)):
            cyl("post%d" % i, r=0.045, h=0.95,
                loc=(at + dxx, D / 2 - 1.25, 0.48), material=M["brass"],
                collection=g, verts=14)
            cyl("postb%d" % i, r=0.16, h=0.03,
                loc=(at + dxx, D / 2 - 1.25, 0.015), material=M["brass"],
                collection=g, verts=18)
        cyl("rope", r=0.018, h=1.7, rot=(0, 90, 0),
            loc=(at, D / 2 - 1.25, 0.86), material=M["red"], collection=g,
            verts=10)
    # ---- 吸音棉 + 两个空海报框（框里不烤字，见 room_plate 的说明）
    #
    # **北墙只包到门西边为止**：第一版从 -W/2+1.0 一路包到 W/2-1.0，
    # 正好糊在门洞上，射线自检当场报「门 corm_c 被 ply5 挡住」。
    # 门在 at=+1.5、净宽 1.6，也就是占了 x 0.7..2.3 —— 包到 0.3 打住。
    ply_panels(g, M, D / 2 - 0.10, -W / 2 + 1.0, 0.30, 1.0, H - 0.25,
               axis="y", n=6)
    # 东墙那面整片包（没有门）
    ply_panels(g, M, W / 2 - 0.10, -D / 2 + 0.6, D / 2 - 1.4, 1.0, H - 0.25,
               axis="x", n=5)
    for i, x in enumerate((-3.4, -2.0)):
        box("frame%d" % i, (0.36, 0.03, 0.50), loc=(x, D / 2 - 0.14, 1.75),
            material=M["alu_dark"], collection=g)
        box("frame%d_p" % i, (0.32, 0.01, 0.46), loc=(x, D / 2 - 0.17, 1.75),
            material=M["paper"], collection=g)
    # ---- 一台小冰柜 + 几只纸桶：员工影厅的"卖品部"
    box("chill", (0.30, 0.30, 0.45), loc=(W / 2 - 0.75, D / 2 - 0.75, 0.45),
        material=M["white"], collection=g, bevel=0.02)
    box("chill_g", (0.26, 0.008, 0.30), loc=(W / 2 - 0.75, D / 2 - 1.05, 0.55),
        material=M["glass_dark"], collection=g)
    for i in range(3):
        cyl("tub%d" % i, r=0.075, h=0.20,
            loc=(W / 2 - 1.55 + i * 0.18, D / 2 - 0.55, 1.00),
            material=M["accent2"], collection=g, verts=14)
    box("tubshelf", (0.34, 0.22, 0.02), loc=(W / 2 - 1.37, D / 2 - 0.55, 0.89),
        material=M["ply"], collection=g)
    exit_lamp(g, gl, M, (W / 2 - 0.26, D / 2 - 2.2, 2.35), rot=(0, 0, -90),
              energy=10.0)
    # ---- 后半场那两盏壁灯
    #
    # 第一版整间屋只有银幕一个光源，结果**门口是纯黑的** —— 银幕在西头，
    # 门在东北角，光根本够不着。摸黑不等于看不见门：这一夜门就是按钮，
    # 一扇看不出在哪儿的门等于没有。
    #
    # 所以补两盏很暗的琥珀壁灯（真影院走道就是这种）。它们**照不亮房间**，
    # 只把门洞的边缘和地毯勾出来 —— 银幕仍然是全屋最亮的东西。
    for i, (sx_, sy_) in enumerate(((W / 2 - 0.16, 0.6), (1.2, D / 2 - 0.14))):
        if i == 0:
            box("sconce%d" % i, (0.05, 0.16, 0.10), loc=(sx_, sy_, 1.85),
                material=M["alu_dark"], collection=g, bevel=0.01)
            box("sconce%d_f" % i, (0.012, 0.12, 0.075),
                loc=(sx_ - 0.055, sy_, 1.85), material=M["amber"],
                collection=g)
            point("sconce%d_l" % i, (sx_ - 0.30, sy_, 1.80), energy=9.0,
                  color=(1.00, 0.66, 0.32), radius=0.09, collection=gl)
        else:
            box("sconce%d" % i, (0.16, 0.05, 0.10), loc=(sx_, sy_, 1.85),
                material=M["alu_dark"], collection=g, bevel=0.01)
            box("sconce%d_f" % i, (0.12, 0.012, 0.075),
                loc=(sx_, sy_ - 0.055, 1.85), material=M["amber"],
                collection=g)
            point("sconce%d_l" % i, (sx_, sy_ - 0.30, 1.80), energy=9.0,
                  color=(1.00, 0.66, 0.32), radius=0.09, collection=gl)
    # ---- 散场之后：**没人收的那一摊**。影厅最像"刚才有人"的证据
    rng = random.Random(506)
    for i in range(6):
        tipped = (i % 3 == 2)             # 有两只是倒的
        cyl("cup%d" % i, r=0.042, h=0.13,
            loc=(rng.uniform(-3.6, 0.6), rng.uniform(-D / 2 + 0.7, -1.1),
                 0.042 if tipped else 0.066),
            rot=(0, 84 if tipped else 0, rng.uniform(0, 90)),
            material=M["paper"], collection=g, verts=12)
    paper_scatter(g, M, (-1.6, -1.6), n=5, r=0.9, seed=506, name="cinlit")
    for i in range(14):                   # 地毯上的爆米花
        sphere("pop%d" % i, r=0.016,
               loc=(rng.uniform(-3.8, 0.8), rng.uniform(-D / 2 + 0.6, -1.0),
                    0.016),
               material=M["linen"], collection=g, segments=8, rings=5)
    # 后墙上一对音箱 + 走道地毯压条
    for sy in (-1, 1):
        box("spk%d" % sy, (0.16, 0.11, 0.26),
            loc=(W / 2 - 0.34, sy * 1.9, 2.15), rot=(0, 14, 0),
            material=M["acoustic"], collection=g, bevel=0.012)
        torus("spkc%d" % sy, R=0.075, r=0.010, rot=(0, 76, 0),
              loc=(W / 2 - 0.50, sy * 1.9, 2.11), material=M["alu_dark"],
              collection=g)
    floor_tape(g, M, (-4.6, -0.72), (W / 2 - 0.8, -0.72), w=0.05, key="alu",
               name="aisle")
    # 叠着的备用椅 + 一只垃圾桶：东北角那块空地
    chair_stack(g, M, (W / 2 - 1.9, D / 2 - 1.9, 0.0), n=4, key="acoustic",
                name="cstk")
    cyl("cbin", r=0.14, h=0.44, loc=(W / 2 - 2.6, D / 2 - 0.6, 0.22),
        material=M["alu_dark"], collection=g, verts=14)
    switches_by_doors(g, M, W, D, ds)
    door_mats(g, M, W, D, ds, key="carpet")
    _skirt_ring(g, M, W, D, h=0.10)


# ================================================================ 梦境测试房 505
## 牛牛妈站在哪儿（房间局部坐标）。**西半边**，正对着东边那张床 ——
## 相机站在正中，一左一右各是"造梦的"和"做梦的"，中间是自己。
COW_AT = (-2.15, 0.30)
## 床摆在哪儿（床心）。东半边，沿南北方向躺。
BED_AT = (1.95, -0.10)
## 吊架的高度。线束从头盔上去、横穿房间、再落到牛牛妈头上，
## **正好从相机头顶过去** —— 玩家站在那条线下面。
GANTRY_Z = 2.62


def f5_dream(g, gl, M, W, D, H, ds, dps):
    """**505 梦境测试房** —— 牛牛妈在这儿（用户令 2026-09-04）。

    ## 屋里有什么（用户令逐条）

        一台仪器连着牛牛妈      西墙那组机柜 -> 一根波纹管接进她背后的接口
        一张床                  东半边，医用护理床
        床上一个头盔            枕头上那顶，**电线连着牛牛妈**
        牛牛妈能造梦            她被架在支架里，头上一圈电极
        测完可以拿钱            门边那台出钞口（geom 的 `DREAM["pay"]`）

    ## 为什么这么摆

    电影里牛妈妈是**把牛来从梦里叫醒**的那个人（见项目根 NIULAI.md）。
    这一层把她反过来用：她成了造梦的**设备**。
    所以这间屋的构图必须让人一眼看懂那条链路 ——

        牛牛妈（西）-> 吊架（头顶）-> 头盔（东，床上）

    线从她头顶出来、横穿整个房间、落在枕头上。相机站在正中，
    那条线就从玩家头顶正上方过去。你不是在旁观，你站在链路中间。

    ## 光

    整间是洁净白（`clean`），但**顶灯只开一支**。剩下的光来自：
    机柜上那几块青绿的示波屏、床头那盏冷白的检查灯、
    她支架上一颗琥珀色的待机灯。三个光源三个方向，白墙上全是交叉的影子。
    """
    cx, cy = COW_AT
    bx, by = BED_AT

    # ---------------------------------------------------------- 牛牛妈
    # **drop 那三个名字是必须的**：cow-mother-v4.glb 里除了牛本体还夹带一颗
    # 2.0 m 的「棱角球」，而且它比牛还大 —— 不扔的话 target_size 会拿它当最大边
    # 归一化，渲出来是一颗一人高的白球杵在屋里（第一版就是，实测过）。
    # 这一串跟 build_char.DROP / build_jumpscare.DROP 是同一份。
    #
    # rot z=90：三个 niulai 模型自身都朝 **-Y**（build_char.YAW_OFFSET 那条注释
    # 验过四视图）。绕 Z 转 90 度把 (0,-1) 转成 (+1,0) —— 她就面朝东边那张床。
    cow = import_model("niulai", file="cow-mother-v4.glb",
                       loc=(cx, cy, 0.16), rot=(0, 0, 90),
                       target_size=2.00, collection=g, name="cow_mother",
                       verbose=False, drop=("棱角球", "Icosphere", "Sphere"))
    if cow is None:
        # 模型不在（别人 clone 了仓库但没拉 art/lib）—— 用一个占位体积顶上，
        # **不能什么都不放**：这间屋的整个构图都挂在她身上，
        # 少了她，线束就是从空气里长出来的。
        box("cow_placeholder", (0.42, 0.30, 1.00), loc=(cx, cy, 1.00),
            material=M["felt"], collection=g, bevel=0.06)
    # 支架：把她架住的那个钢框（底盘 + 四根立柱 + 胸前一道横杠）
    cyl("cradle_base", r=0.62, h=0.10, loc=(cx, cy, 0.05), material=M["steel"],
        collection=g, verts=24)
    for i in range(4):
        a = math.radians(45 + i * 90)
        cyl("cradle_p%d" % i, r=0.028, h=2.30,
            loc=(cx + math.cos(a) * 0.52, cy + math.sin(a) * 0.52, 1.20),
            material=M["steel"], collection=g, verts=8)
    cyl("cradle_bar", r=0.024, h=1.04, rot=(90, 0, 0),
        loc=(cx + 0.34, cy, 1.28), material=M["steel"], collection=g, verts=10)
    cyl("cradle_top", r=0.55, h=0.05, loc=(cx, cy, 2.34), material=M["steel"],
        collection=g, verts=24)
    # 她头上那一圈电极
    for i in range(8):
        a = math.radians(i * 45)
        box("elec%d" % i, (0.022, 0.022, 0.014),
            loc=(cx + math.cos(a) * 0.20, cy + math.sin(a) * 0.20, 1.93),
            rot=(0, 0, i * 45), material=M["alu"], collection=g)
    cyl("crown", r=0.215, h=0.022, loc=(cx, cy, 1.90), material=M["alu_dark"],
        collection=g, verts=24)
    # 支架上那颗琥珀待机灯 —— 屋里唯一的暖色，正好在她胸口高度
    box("cow_pilot", (0.016, 0.016, 0.010), loc=(cx + 0.36, cy - 0.10, 1.30),
        material=M["amber"], collection=g)
    point("cow_pilot_l", (cx + 0.42, cy - 0.10, 1.30), energy=2.4,
          color=(1.00, 0.62, 0.20), radius=0.03, collection=gl)

    # ---------------------------------------------------------- 仪器（西墙）
    # 三个机柜并排。**接口朝她** —— 一根波纹管从柜顶拐出去接进她背后。
    for i in range(3):
        y = cy - 1.55 + i * 0.78
        box("rack%d" % i, (0.32, 0.36, 0.98), loc=(-W / 2 + 0.44, y, 0.98),
            material=M["alu_dark"], collection=g, bevel=0.012)
        # 面板：一块示波屏 + 一排旋钮
        box("rack%d_scr" % i, (0.008, 0.24, 0.16),
            loc=(-W / 2 + 0.78, y, 1.52), material=M["scope"], collection=g)
        for k in range(4):
            cyl("rack%d_kn%d" % (i, k), r=0.020, h=0.022, rot=(0, 90, 0),
                loc=(-W / 2 + 0.77, y - 0.15 + k * 0.10, 1.20),
                material=M["plastic_d"], collection=g, verts=10)
        box("rack%d_led" % i, (0.008, 0.008, 0.006),
            loc=(-W / 2 + 0.77, y + 0.22, 1.72),
            material=M["led_grn"] if i != 1 else M["led_red"], collection=g)
    # 屏幕自己的光：一盏很暗的青绿面光，把西墙染成一片
    area("scope_glow", (-W / 2 + 0.95, cy - 0.8, 1.50), rot=(0, 90, 0),
         size=(0.9, 2.2), energy=13.0, color=(0.28, 0.92, 0.66),
         collection=gl)
    # 波纹管：柜顶 -> 她背后的接口
    cable(g, M, [(-W / 2 + 0.44, cy - 0.4, 1.96),
                 (-W / 2 + 0.75, cy - 0.1, 2.05),
                 (cx - 0.46, cy - 0.02, 1.62),
                 (cx - 0.22, cy, 1.44)], r=0.052, name="umbil")

    # ---------------------------------------------------------- 床 + 头盔
    # 医用护理床：床架、床垫、被子、可升降护栏
    box("bed_base", (0.46, 1.00, 0.10), loc=(bx, by, 0.30), material=M["steel"],
        collection=g)
    for sx in (-1, 1):
        for sy in (-1, 1):
            cyl("bed_l%d%d" % (sx, sy), r=0.022, h=0.30,
                loc=(bx + sx * 0.38, by + sy * 0.90, 0.15),
                material=M["steel"], collection=g, verts=8)
            cyl("bed_w%d%d" % (sx, sy), r=0.045, h=0.03, rot=(90, 0, 0),
                loc=(bx + sx * 0.38, by + sy * 0.90, 0.045),
                material=M["plastic_d"], collection=g, verts=10)
    box("bed_mat", (0.44, 0.98, 0.075), loc=(bx, by, 0.475),
        material=M["linen"], collection=g, bevel=0.03)
    box("bed_qlt", (0.44, 0.60, 0.055), loc=(bx, by - 0.34, 0.60),
        material=M["blanket"], collection=g, bevel=0.035)
    box("bed_pil", (0.30, 0.16, 0.055), loc=(bx, by + 0.74, 0.60),
        material=M["linen"], collection=g, bevel=0.04)
    # 床头板 + 护栏
    box("bed_head", (0.44, 0.03, 0.26), loc=(bx, by + 1.02, 0.62),
        material=M["white"], collection=g, bevel=0.02)
    for sx in (-1, 1):
        cyl("rail_t%d" % sx, r=0.016, h=0.90, rot=(90, 0, 0),
            loc=(bx + sx * 0.44, by + 0.10, 0.78), material=M["alu"],
            collection=g, verts=8)
        for k in range(4):
            cyl("rail_v%d_%d" % (sx, k), r=0.010, h=0.24,
                loc=(bx + sx * 0.44, by - 0.32 + k * 0.28, 0.66),
                material=M["alu"], collection=g, verts=6)
    # **头盔** —— 枕头上那顶。半球壳 + 面罩 + 一圈电极座
    hx, hy, hz = bx, by + 0.72, 0.74
    sphere("helm", r=0.155, loc=(hx, hy, hz), material=M["alu_dark"],
           collection=g)
    cyl("helm_band", r=0.168, h=0.045, loc=(hx, hy, hz - 0.07),
        material=M["alu"], collection=g, verts=24)
    for i in range(6):
        a = math.radians(i * 60)
        cyl("helm_e%d" % i, r=0.016, h=0.030, rot=(90, 0, i * 60),
            loc=(hx + math.cos(a) * 0.155, hy + math.sin(a) * 0.155, hz),
            material=M["plastic_d"], collection=g, verts=8)
    box("helm_led", (0.010, 0.010, 0.006), loc=(hx, hy - 0.16, hz + 0.03),
        material=M["amber"], collection=g)
    # 头盔自己那一点点光。**这是玩家该看的地方** —— 屋里最重要的一件东西
    # 要是跟床单一个亮度，玩家扫一眼只会看见"一张床"，看不见"床上那顶头盔"。
    # 2.6 W 只够把盔壳的圆和枕头勾出来，照不亮别的。
    point("helm_l", (hx, hy - 0.22, hz + 0.02), energy=2.6,
          color=(1.00, 0.66, 0.26), radius=0.04, collection=gl)
    # 面罩：一片深色亚克力扣在前面
    box("helm_visor", (0.115, 0.020, 0.070), loc=(hx, hy - 0.15, hz - 0.02),
        rot=(14, 0, 0), material=M["glass_dark"], collection=g, bevel=0.01)

    # ---------------------------------------------------------- 吊架 + 那条线
    # 横穿房间的钢轨，两头钉在东西墙上
    cyl("gantry", r=0.030, h=W - 0.3, rot=(0, 90, 0),
        loc=(0.0, cy, GANTRY_Z), material=M["steel"], collection=g, verts=12)
    for xx in (-W / 2 + 0.2, W / 2 - 0.2):
        box("gantry_br%s" % ("w" if xx < 0 else "e"), (0.06, 0.06, 0.14),
            loc=(xx, cy, GANTRY_Z - 0.12), material=M["steel"], collection=g)
    # 三个吊钩
    for i, xx in enumerate((-1.2, 0.0, 1.2)):
        cyl("hook%d" % i, r=0.012, h=0.14, loc=(xx, cy, GANTRY_Z - 0.09),
            material=M["steel"], collection=g, verts=8)
    # **主线束**：头盔 -> 上到吊架 -> 横过去 -> 落到她头顶
    # 中间那两段故意做出下垂（松弛的线才像线，绷直的像钢筋）
    cable(g, M, [(hx, hy - 0.02, hz + 0.15),
                 (hx - 0.10, hy - 0.35, 1.60),
                 (bx - 0.15, cy, GANTRY_Z - 0.10),
                 (0.55, cy, GANTRY_Z - 0.22),
                 (-0.75, cy, GANTRY_Z - 0.20),
                 (cx + 0.30, cy, GANTRY_Z - 0.12),
                 (cx + 0.06, cy + 0.02, 2.06),
                 (cx, cy, 1.94)], r=0.032, name="link")
    # 沿线卡扣：几个小环，读作"这条线是被人理过的"
    for i, xx in enumerate((1.15, 0.10, -1.05, -1.85)):
        torus("clip%d" % i, R=0.055, r=0.010, rot=(0, 90, 0),
              loc=(xx, cy, GANTRY_Z - 0.20), material=M["alu"], collection=g)

    # ---------------------------------------------------------- 检查灯 + 推车
    # 床头那盏冷白检查灯：**唯一一束有方向的光**，打在枕头和头盔上
    # ## 立杆 / 悬臂 / 灯罩三件必须真的接上（踩过两次 2026-09-04）
    #
    # 全景图里"差 20 厘米"看得非常清楚 —— 一个灰锥飘在半空，读作模型没做完。
    # 三件的接点是算出来的，别手调：
    #
    #     立杆   高 1.90，中心 z=0.95   -> 顶端 z = 1.90
    #     悬臂   长 0.70 绕 Y 转 72 度  -> 沿轴 (sin72, 0, cos72)，两端各 ±0.35
    #            中心放在 (bx+0.40, 1.792)，近端就落在 (bx+0.73, 1.90) = 杆顶
    #     灯罩   放悬臂的**远端** (bx+0.07, 1.684)
    cyl("exam_p", r=0.020, h=1.90, loc=(bx + 0.72, by + 0.95, 0.95),
        material=M["alu_dark"], collection=g, verts=8)
    cyl("exam_b", r=0.17, h=0.02, loc=(bx + 0.72, by + 0.95, 0.01),
        material=M["alu_dark"], collection=g, verts=18)
    cyl("exam_a", r=0.016, h=0.70, rot=(0, 72, 0),
        loc=(bx + 0.40, by + 0.95, 1.792), material=M["alu_dark"], collection=g,
        verts=8)
    cone("exam_h", r1=0.13, r2=0.07, h=0.13, rot=(150, 0, 0),
         loc=(bx + 0.07, by + 0.95, 1.684), material=M["white"], collection=g)
    # **灯要放在灯罩下面**（踩过）：第一版给 z=1.72，而灯罩这个圆锥
    # 罩在 1.715..1.845 —— 光源正好卡在锥壳里面，等于自己把自己罩住了，
    # 床那一半怎么调功率都是暗的。挪到 1.64 就在罩口外面了。
    spot("exam_lt", (bx + 0.07, by + 0.92, 1.575), rot=(-24, 0, 0),
         energy=88.0, color=(0.90, 0.95, 1.00), angle=62.0, blend=0.45,
         collection=gl)
    # 器械推车：托盘上一堆电极片和一卷胶带
    box("trolley_t", (0.28, 0.20, 0.018), loc=(bx - 1.05, by - 1.05, 0.82),
        material=M["steel"], collection=g, bevel=0.006)
    box("trolley_s", (0.26, 0.18, 0.014), loc=(bx - 1.05, by - 1.05, 0.48),
        material=M["steel"], collection=g)
    for sx in (-1, 1):
        for sy in (-1, 1):
            cyl("trl%d%d" % (sx, sy), r=0.010, h=0.80,
                loc=(bx - 1.05 + sx * 0.24, by - 1.05 + sy * 0.16, 0.42),
                material=M["steel"], collection=g, verts=6)
    rng = random.Random(505)
    for i in range(7):
        box("pad%d" % i, (0.026, 0.026, 0.004),
            loc=(bx - 1.05 + rng.uniform(-0.2, 0.2),
                 by - 1.05 + rng.uniform(-0.13, 0.13), 0.842),
            rot=(0, 0, rng.uniform(0, 90)), material=M["white"], collection=g)

    # ---------------------------------------------------------- 出钞口 + 遮光帘
    # **"测完可以拿钱"要有个实物**（用户令 2026-09-04）：门边墙上那台。
    dr = [d for d in ds if d["other"] == "corm_w"]
    if dr:
        at, w = dr[0]["at"], dr[0]["w"]
        px = at - w / 2.0 - 0.42
        box("payout", (0.16, 0.055, 0.24), loc=(px, D / 2 - 0.16, 1.28),
            material=M["alu_dark"], collection=g, bevel=0.012)
        box("payout_slot", (0.115, 0.012, 0.012), loc=(px, D / 2 - 0.21, 1.16),
            material=M["black"], collection=g)
        box("payout_scr", (0.09, 0.008, 0.055), loc=(px, D / 2 - 0.21, 1.38),
            material=M["scope"], collection=g)
        box("payout_led", (0.010, 0.006, 0.006), loc=(px + 0.11, D / 2 - 0.21,
                                                      1.46),
            material=M["led_grn"], collection=g)
    # 遮光帘：南墙那扇窗被拉下来的卷帘挡住了 —— **要睡觉的屋子不能有光**。
    # 帘子只拉到 1.35，底下留一条缝，路灯正好从缝里横着扫进来。
    box("blind_box", (W / 2 - 0.9, 0.07, 0.07), loc=(0.0, -D / 2 + 0.16, 2.32),
        material=M["alu"], collection=g)
    box("blind", (W / 2 - 0.92, 0.010, 0.485), loc=(0.0, -D / 2 + 0.14, 1.835),
        material=M["linen"], collection=g)
    # 墙上一块观察窗（对着走廊）—— 里面在做什么，外面看得见一点点
    box("obs_frame", (0.34, 0.04, 0.24), loc=(-1.9, D / 2 - 0.13, 1.62),
        material=M["alu"], collection=g)
    box("obs_glass", (0.30, 0.012, 0.20), loc=(-1.9, D / 2 - 0.16, 1.62),
        material=M["glass_dark"], collection=g)
    socket_plate(g, M, (W / 2 - 0.12, -1.4, 0.34), rot=(0, 0, -90))
    socket_plate(g, M, (W / 2 - 0.12, -1.1, 0.34), rot=(0, 0, -90),
                 kind="data", name="sock_data")
    # ---- 病房该有的其余东西：输液架 / 医废桶 / 洗手液 / 挂钟 / 一张登记板
    ivx, ivy = bx - 0.95, by + 1.35
    cyl("iv_p", r=0.014, h=1.72, loc=(ivx, ivy, 0.86), material=M["steel"],
        collection=g, verts=8)
    cyl("iv_b", r=0.16, h=0.018, loc=(ivx, ivy, 0.01), material=M["steel"],
        collection=g, verts=18)
    for i in range(4):
        a = math.radians(i * 90 + 20)
        cyl("iv_w%d" % i, r=0.026, h=0.020, rot=(90, 0, i * 90 + 20),
            loc=(ivx + math.cos(a) * 0.15, ivy + math.sin(a) * 0.15, 0.026),
            material=M["plastic_d"], collection=g, verts=8)
    cyl("iv_hk", r=0.008, h=0.10, rot=(0, 90, 0), loc=(ivx + 0.05, ivy, 1.70),
        material=M["steel"], collection=g, verts=6)
    box("iv_bag", (0.055, 0.020, 0.10), loc=(ivx + 0.09, ivy, 1.55),
        material=M["glass_dark"], collection=g, bevel=0.02)
    cable(g, M, [(ivx + 0.09, ivy, 1.45), (ivx + 0.20, ivy - 0.25, 1.05),
                 (bx + 0.05, by + 0.55, 0.72)], r=0.005, key="wire",
          name="ivline")
    # 医废桶：黄盖，**这一层唯一的黄** —— 医疗那套色在这间屋才成立
    cyl("med_bin", r=0.15, h=0.46, loc=(bx - 1.55, by - 1.55, 0.23),
        material=M["enamel"], collection=g, verts=16)
    cyl("med_lid", r=0.155, h=0.035, loc=(bx - 1.55, by - 1.55, 0.47),
        material=M["yellow"], collection=g, verts=16)
    sanitiser(g, M, (W / 2 - 0.12, 0.9, 1.38), rot=(0, 0, -90))
    wall_clock(g, M, (W / 2 - 0.14, -0.2, 2.30), rot=(0, 0, -90), r=0.14)
    # 登记板：挂在东墙，一叠夹着的表格
    box("chart", (0.012, 0.16, 0.22), loc=(W / 2 - 0.13, 1.75, 1.45),
        material=M["alu_dark"], collection=g, bevel=0.006)
    box("chart_p", (0.006, 0.145, 0.20), loc=(W / 2 - 0.15, 1.75, 1.43),
        material=M["paper"], collection=g)
    # 地面：床和仪器周围一圈定位线（医疗设备的摆位线）
    for (p0, p1) in (((bx - 1.2, by - 1.25), (bx + 1.2, by - 1.25)),
                     ((bx - 1.2, by + 1.25), (bx + 1.2, by + 1.25))):
        floor_tape(g, M, p0, p1, w=0.035, key="alu", name="bay")
    stool(g, M, (bx - 1.35, by + 0.15, 0.0), rot=20.0, key="plastic",
          h=0.46, name="dstool")
    switches_by_doors(g, M, W, D, ds)
    door_mats(g, M, W, D, ds, key="rubber")
    _skirt_ring(g, M, W, D, h=0.07)
    exit_lamp(g, gl, M, (W / 2 - 0.26, D / 2 - 0.4, 2.35), rot=(0, 0, -90),
              energy=9.0)
    # 顶灯：两支，**只开一支** —— 剩下的光交给屏幕和检查灯
    from build_f5 import ceiling_lights
    ceiling_lights(g, gl, M, W, D, H, rows=[-1.5, 1.5], axis="x",
                   energy=150.0, on_pattern=[False, True])


print("[f5_props] 已载入。%d 类房间" % len(FINISH))
