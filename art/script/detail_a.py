"""detail_a.py —— 细节层：cam01 报告厅 / cam02 食堂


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

    D:/blender.exe -b --python art/script/_slotguard.py -- a cam01_stage cam02_dining
    python art/script/_slotguard.py baseline a

判据是「没有哪个槽位比 baseline 更糟」。

## 能用真模型的一律用真模型（2026-08-29 用户追加令）

CCTV 图上读到的是**剪影**，剪影是矩形就等于没做。所以凡是 art/lib/model/
里有现成 CC0 资产的（椅子、板车、周转箱、垃圾袋、推车、灭火器、挂钟、
手报、探头、三脚架幕布……）一律 `import_model`，自己搭盒子只留给
"本来就是个盒子"的东西（音箱、投影机、托盘、调料盒）。

`import_model` **一律给 target_size**：PolyHaven 有些资产是按十几倍尺寸传的
（`steel_frame_shelves_01` 原始 21.4 米），不给就会穿透天花板。
真实米数查 `art/render/_lib/_dims.json`，长相查 `_sheet_1..5.png`。
库里混着不少 vintage 货（classic_laptop / jug_01 / sofa_02 / dining_chair_02 /
bar_chair_round_01 / CashRegister_01 都是几十年前的东西），跟「夜里的新式
大学」不搭的一概没用。

## 这两间屋是怎么排细节的（**先想清楚哪里看得见**）

两个机位都是 17~18mm 广角、1280x720，成品还要过一道 CCTV 后处理
（桶形畸变 + 暗角 + 扫描线，见 post_cam.py），画面外圈 20% 会被压暗压变形。
所以先把候选位置投影到像素上，只往中间那 60% 放东西：

  cam01 相机 (-5,-6,3.9) -> (0.6,3,1)  f=17
      后墙 y=6.5    -> px 224..731   (投影幕 534 / 白板 681)
      **右墙 x=5.5  -> px 731..1090**  一整片空混凝土，本屋最大的空白
      阶梯座椅      -> 画面右下大半幅，也是这屋唯一又大又中的「台面」
      天花 z=4.4    -> py 130..180，压在上边缘，而且天花板自己没光
      左侧地面走道 x≈-5.05 -> px 277..305，py 385..560，窄，但**是通的**
      **左墙 px<240，前排地面 py>600 —— 在畸变圈里/画外，不要往那堆**

      ★ 这屋最要命的一条：**整块阶梯座椅把右半边的地面全挡死了**。
        相机在 x=-5，看向 x>4.8 的任何东西都得越过座椅，而最后一排椅背顶
        在 z=2.32、第 4 排在 2.02。实算出来的可见下限：
            讲台地面 y≈5.9  z>1.00      右墙 y=6.0  z>0.95
            右墙   y=3.2  z>1.68      右墙 y=1.6  z>2.05
            **右侧走道地面 (z≈0.3) 全程不可见**
        第一轮照「正常安装高度」把手报放在 1.4 米、把一排真模型摆在右走道，
        出图一件都没有。矮东西只能放**座面上**或**左走道**。

  cam02 相机 (-6.4,-4.9,3.25) -> (2.2,2.4,1)  f=18
      **左墙 x=-7 整面在画外**（px 全负），一个字都别写
      后墙 y=5.5 x∈[-3,6] -> px 250..650, py 260..400，本屋最大的空白
      餐桌阵列   -> px 400..900, py 340..500，正中央 —— 桌面上的东西最值钱
      天花 z=3.6 -> py 195..220，比 cam01 好，够得着中区
      地面走道 (y≈-1.65 / y≈1.45 两条) -> px 400..880, py 410..530

## 视线与占位（照着 _slotguard.py 的判据算过，不是拍脑袋）

  * 天花板上的东西一律安全：cam01 吊件最低 4.28 > 相机 3.9；
    cam02 最低 3.47 > 相机 3.25。射线只会往下走，够不着。
  * 贴地的东西（水渍、地上的纸、防滑条）也一律安全：
    SLOT_Z0=0.08 以下不算占位，射线也不可能从地板底下穿过去。
  * cam01 三个讲台槽位的 h=1.70 射线擦着**最后一排椅背顶 (z=2.32)**
    只高 0.28 米过去 —— 所以最后一排座位上什么都不许放，
    要放"落下的东西"就放前三排（那儿射线在 z>2.7）。
  * cam01 的左右两条走道都在四条相机射线的 x 区间之外（射线最远只走到
    x=2.9），挡不到人 —— 但右走道**看不见**（见上面那颗星），
    所以能用的只有左走道。
  * cam02 桌面 z=0.772 正好落在槽位圆柱 (0.08~2.10) 里，
    所以桌上摆东西前一律过 `_clear()` 查一遍离四个落位点够不够远。
"""

import math
import random

import _kit
from _kit import *          # noqa: F403


# ================================================================ 私有构件
# 下划线开头 = 只属于本文件。_kit.py 别人在同时用，一个字都不动。


def _clear(pt, slots, r=0.80):
    """离所有角色落位点都够远？桌面/座位上放东西前必须过这一关。

    默认 0.80 = _slotguard.SLOT_R(0.55) + 物件自身半径(≈0.12) + 余量。
    **别照 0.55 卡**：_slotguard 判的是**包围盒**离圆柱轴的距离，
    不是你给的那个中心点。第一版用 0.62，调料盒中心离槽位 0.628 米
    "通过"了，结果它的纸巾盒伸出去 7 厘米，包围盒最近点只剩 0.548 米，
    cad10 直接插进 cam02 第 0 个落位点里（2026-08-29 回归抓到）。"""
    return all(math.hypot(pt[0] - s[0], pt[1] - s[1]) > r for s in slots)


def _pa_speaker(g, M, loc, rot=(0, 0, 0), name="pa"):
    """壁挂扩声音箱。报告厅投影幕两侧各一只 ——
    只有一块白幕的那面墙看着像效果图，挂上音箱才像开过会。
    箱体上宽下窄 + 一圈倒角，剪影不是个正矩形。"""
    box(name, (0.150, 0.105, 0.235), loc=loc, rot=rot,
        material=M["alu_dark"], collection=g, bevel=0.022)
    box(name + "_gr", (0.122, 0.014, 0.196),
        loc=_kit._wall(loc, rot, 0.0, out=0.100), rot=rot,
        material=M["perf"], collection=g, bevel=0.010)
    # 上下两个挂耳：让它看着是"吊在墙上"而不是"陷进墙里"
    for v in (0.185, -0.185):
        box("%s_br%d" % (name, int(v * 100)), (0.042, 0.058, 0.026),
            loc=_kit._wall(loc, rot, 0.0, out=-0.052, v=v), rot=rot,
            material=M["alu_dark"], collection=g, bevel=0.006)


def _projector(g, M, loc, name="proj", drop=0.34):
    """吊装投影机 + 两根吊杆。报告厅里少了它，那块幕布就没有来路。
    吊杆 r=0.02（直径 4 厘米），比 _kit.cable_drop 的线粗一倍 ——
    这个距离上再细就会被抗锯齿糊成脏痕。"""
    x, y, z = loc
    for du in (-0.085, 0.085):
        cyl("%s_rod%d" % (name, int(du * 1000)), r=0.020, h=drop,
            loc=(x + du, y, z + drop / 2), material=M["alu"],
            collection=g, verts=10)
    box(name + "_pl", (0.135, 0.115, 0.010), loc=(x, y, z + drop - 0.008),
        material=M["alu"], collection=g)
    box(name, (0.175, 0.145, 0.070), loc=(x, y, z - 0.045),
        material=M["plastic"], collection=g, bevel=0.022)
    # 镜头筒朝 +Y（幕布那头），两截收分，剪影上有个"鼻子"
    cyl(name + "_ln", r=0.052, h=0.070, loc=(x, y + 0.170, z - 0.052),
        rot=(90, 0, 0), material=M["alu_dark"], collection=g, verts=16)
    cyl(name + "_ln2", r=0.036, h=0.036, loc=(x, y + 0.212, z - 0.052),
        rot=(90, 0, 0), material=M["black"], collection=g, verts=16)
    box(name + "_led", (0.005, 0.004, 0.004),
        loc=(x - 0.10, y + 0.144, z - 0.015),
        material=M["led_red"], collection=g)


def _step_nosing(g, M, y0, rows, rise, depth, half_w, name="nose"):
    """阶梯踏面前沿的防滑条。参数照抄 build_cam 那句 tiered_seating ——
    它改了这里就得跟着改，所以别在这儿自己发明尺寸。

    _kit.tiered_seating 的踏步盒：loc z=(z+rise)/2，半高 (z+rise)/2+0.01，
    所以踏面顶 = (r+1)*rise + 0.01；前沿在 y0+r*depth-depth/2。"""
    for r in range(rows):
        y_front = y0 + r * depth - depth / 2.0
        z_top = (r + 1) * rise + 0.01
        box("%s%d" % (name, r), (half_w, 0.045, 0.006),
            loc=(0.0, y_front + 0.052, z_top + 0.004),
            material=M["alu"], collection=g)


def _bag(g, M, loc, rot=0.0, name="bag", key="felt"):
    """落在座位上的包。圆角很重（bevel 0.05）—— 这尺寸只有 20 像素，
    要让它一眼不是个方块，只能靠轮廓的圆和那条歪着的提手。"""
    x, y, z = loc
    box(name, (0.170, 0.110, 0.100), loc=(x, y, z + 0.100), rot=(0, 0, rot),
        material=M[key], collection=g, bevel=0.050)
    box(name + "_fl", (0.150, 0.028, 0.078), loc=(x, y - 0.092, z + 0.128),
        rot=(6, 0, rot), material=M[key], collection=g, bevel=0.024)
    torus(name + "_hd", R=0.072, r=0.011, loc=(x, y + 0.01, z + 0.205),
          rot=(90, 12, rot), material=M["plastic_d"], collection=g)


def _cup(g, M, loc, name="cup", lid=True):
    """一次性纸杯：上口大下底小的锥台，不是圆柱 —— 侧影有收分才像纸杯。
    r≈0.04 → 8 厘米，在这两间屋的取景距离上是 4~6 像素，别再做小。"""
    x, y, z = loc
    cone(name, r1=0.031, r2=0.042, h=0.105, loc=(x, y, z + 0.052),
         material=M["paper"], collection=g)
    if lid:
        cyl(name + "_l", r=0.045, h=0.013, loc=(x, y, z + 0.110),
            material=M["plastic_d"], collection=g, verts=16)


def _tray(g, M, loc, rot=0.0, key="accent2", name="tray"):
    """食堂餐盘：盘沿一圈 + 中间凹下去一层。托盘本来就是个扁矩形，
    这个不用硬凹造型，倒角把边缘的高光吃出来就够了。"""
    x, y, z = loc
    box(name, (0.225, 0.160, 0.011), loc=(x, y, z + 0.011), rot=(0, 0, rot),
        material=M[key], collection=g, bevel=0.016)
    box(name + "_in", (0.194, 0.130, 0.010), loc=(x, y, z + 0.016),
        rot=(0, 0, rot), material=M["plastic_d"], collection=g, bevel=0.010)


def _plate(g, M, loc, name="plate"):
    """浅盘：底盘 + 一圈翻边，侧影有个坎。"""
    cyl(name, r=0.075, h=0.012, loc=(loc[0], loc[1], loc[2] + 0.006),
        material=M["white"], collection=g, verts=20)
    cone(name + "_r", r1=0.078, r2=0.100, h=0.020,
         loc=(loc[0], loc[1], loc[2] + 0.018), material=M["white"],
         collection=g)


def _caddy(g, M, loc, rot=0.0, name="caddy"):
    """桌上的调料/纸巾盒。一张餐桌上有没有这个 15 厘米的小东西，
    决定了这排桌子是"食堂"还是"家具展厅"。
    两个瓶子探出盒沿，剪影上是"盒子 + 两个头"，不是一块砖。"""
    x, y, z = loc
    box(name, (0.078, 0.055, 0.030), loc=(x, y, z + 0.030), rot=(0, 0, rot),
        material=M["plastic_d"], collection=g, bevel=0.010)
    box(name + "_np", (0.046, 0.034, 0.052), loc=(x + 0.028, y, z + 0.108),
        rot=(0, 0, rot), material=M["alu"], collection=g, bevel=0.008)
    for i, k in enumerate(("red", "accent2")):
        cone("%s_b%d" % (name, i), r1=0.024, r2=0.017, h=0.105,
             loc=(x - 0.042, y - 0.026 + i * 0.052, z + 0.082),
             material=M[k], collection=g)
        cyl("%s_c%d" % (name, i), r=0.010, h=0.024,
            loc=(x - 0.042, y - 0.026 + i * 0.052, z + 0.144),
            material=M["plastic_d"], collection=g, verts=8)


def _tray_stack(g, M, loc, n=6, rot=0.0, key="accent2", name="tstk"):
    """一摞托盘（取餐台上）。每层错开一点，别叠成一块砖。"""
    rng = random.Random(11)
    x, y, z = loc
    for i in range(n):
        box("%s%d" % (name, i), (0.225, 0.160, 0.010),
            loc=(x + rng.uniform(-0.014, 0.014),
                 y + rng.uniform(-0.012, 0.012), z + 0.010 + i * 0.021),
            rot=(0, 0, rot + rng.uniform(-4.0, 4.0)),
            material=M[key if i % 2 == 0 else "plastic"], collection=g,
            bevel=0.012)


def _bucket(g, M, loc, rot=0.0, name="bkt"):
    """拖把桶。做成上大下小的锥台 + 顶上的绞干器 ——
    _kit.mop_set 的杆 r=0.016，在这两间屋的取景距离上只有 1.5 像素，
    会被抗锯齿抹成一道脏痕，所以这里不带杆。"""
    x, y, z = loc
    cone(name, r1=0.155, r2=0.195, h=0.320, loc=(x, y, z + 0.160),
         rot=(0, 0, rot), material=M["accent"], collection=g)
    cyl(name + "_rim", r=0.200, h=0.024, loc=(x, y, z + 0.320),
        material=M["plastic_d"], collection=g, verts=20)
    box(name + "_wr", (0.130, 0.105, 0.090), loc=(x, y, z + 0.412),
        rot=(0, 0, rot), material=M["plastic_d"], collection=g, bevel=0.024)
    for du in (-0.14, 0.14):
        cyl("%s_w%d" % (name, int(du * 100)), r=0.036, h=0.024,
            loc=(x + du, y, z + 0.036), rot=(90, 0, rot),
            material=M["plastic_d"], collection=g, verts=10)


def _papers_on(g, M, center, z, n=4, r=0.55, seed=5, name="pap"):
    """散在**台阶/桌面**上的纸。_kit.paper_scatter 把 z 写死在地面高度了，
    阶梯教室的踏面上用不了，所以另起一个。"""
    rng = random.Random(seed)
    for i in range(n):
        a = rng.uniform(0, 6.283)
        d = r * math.sqrt(rng.random())
        box("%s%d" % (name, i), (0.105, 0.148, 0.0009),
            loc=(center[0] + math.cos(a) * d, center[1] + math.sin(a) * d,
                 z + 0.002 + i * 0.0008),
            rot=(0, 0, rng.uniform(0, 180)),
            material=M["paper" if i % 3 else "white"], collection=g)


def _mat_wet():
    """刚拖过的地。粗糙度压到 0.11 —— EEVEE Next 的屏幕空间光追（_lib.setup
    里开着）会让它把灯带和窗外的路灯照下来，那道倒影才是"湿"的信号。"""
    return mat("mat_wet_floor", (0.044, 0.047, 0.052), rough=0.110,
               spec=0.86)


def _mop_streaks(g, mw, center, n=9, seed=7, spread=1.5, name="wet"):
    """刚拖过的地：几道扇形散开的**拖痕**。

    第一版做的是 0.6x0.5 米的大扁盒堆在一起，渲出来是一片硬边的灰多边形 ——
    像地上铺了几张纸板，不像水（见 2026-08-29 第一轮 cam02 出图）。
    水痕的读感全在"细长 + 角度散开 + 边界不规则"上，宽度超过 20 厘米就散了。
    贴地 (z≈0.004)，在 _slotguard 里既不占位也挡不住射线。"""
    rng = random.Random(seed)
    for i in range(n):
        a = rng.uniform(0, 6.283)
        d = spread * math.sqrt(rng.random())
        box("%s%d" % (name, i),
            (rng.uniform(0.40, 0.78), rng.uniform(0.050, 0.095), 0.002),
            loc=(center[0] + math.cos(a) * d, center[1] + math.sin(a) * d * 0.7,
                 0.004 + i * 0.0004),
            rot=(0, 0, rng.uniform(0, 180)), material=mw, collection=g)


def _menu_board(g, M, loc, rot=(0, 0, 0), w=1.6, h=0.66, name="menu"):
    """食堂后墙的菜单/导视板：深底 + 三条浅色横排。
    做成三条而不是一整块，远看才有"上面写着字"的密度。"""
    box(name, (w / 2, 0.020, h / 2), loc=loc, rot=rot, material=M["accent"],
        collection=g)
    box(name + "_fr", (w / 2 + 0.022, 0.014, h / 2 + 0.022),
        loc=_kit._wall(loc, rot, 0.0, out=-0.006), rot=rot,
        material=M["alu_dark"], collection=g)
    for i in range(3):
        v = h / 2 - 0.115 - i * 0.185
        box("%s_r%d" % (name, i), (w / 2 - 0.10, 0.004, 0.038),
            loc=_kit._wall(loc, rot, -0.04, out=0.022, v=v), rot=rot,
            material=M["white"], collection=g)


def _trench_grille(g, M, x, y0, y1, name="trench"):
    """落地玻璃根部的地沟风口格栅。幕墙脚下光秃秃一条最假 ——
    真的幕墙那儿一定有一条送风沟。压得很扁，不会挡任何视线。"""
    box(name, (0.075, (y1 - y0) / 2, 0.010), loc=(x, (y0 + y1) / 2, 0.010),
        material=M["alu_dark"], collection=g)
    n = int((y1 - y0) / 0.09)
    for i in range(n):
        box("%s_b%d" % (name, i), (0.062, 0.020, 0.006),
            loc=(x, y0 + (i + 0.5) * (y1 - y0) / n, 0.016),
            material=M["alu"], collection=g)


# ================================================================ cam01
def cam01_stage(g, gl, M, W, D, H, **kw):
    """报告厅 B1.101。W=11 D=13 H=4.4

    角色落位 (-2.4,4.3,0.22) (0.4,4.3,0.22) (2.9,4.4,0.22) (0,-1.6,1.55)。
    前三个在讲台上、第四个在阶梯当中。讲台那三个的 h=1.70 射线擦着最后一排
    椅背顶只高 0.28 米过去，所以**最后一排座位上什么都不许放**。
    """
    rng = random.Random(101)
    SLOTS = [(-2.4, 4.3), (0.4, 4.3), (2.9, 4.4), (0.0, -1.6)]
    hw, hd = W / 2.0, D / 2.0            # 墙内表面 x=±5.5 / y=±6.5

    # ---------------------------------------------------------- 建筑收口
    # 踢脚线：墙和地之间那条线是"这是个真房间"最便宜的信号。
    # 只做看得见的三段 —— 后墙中间那截被讲台 (x∈[-4.4,4.4], z=0.22) 埋着，
    # 做了也是白做。
    skirting(g, M, (hw - 0.014, -hd + 0.1), (hw - 0.014, hd - 0.1),
             name="skirt_r")
    skirting(g, M, (-hw + 0.014, -hd + 0.1), (-hw + 0.014, hd - 0.1),
             name="skirt_l")
    for sx in (-1, 1):
        skirting(g, M, (sx * 4.42, hd - 0.014), (sx * 5.42, hd - 0.014),
                 name="skirt_b%d" % sx)

    # 阶梯踏面前沿的防滑条。参数必须跟 build_cam 那句
    # tiered_seating(g, M, 9.6, -3.4, rows=5, rise=0.30, depth=0.92) 对齐。
    _step_nosing(g, M, -3.4, 5, 0.30, 0.92, 4.78)

    # ---------------------------------------------------------- 后墙 y=6.5
    # 幕布 (x∈[-3.36,3.36]) 两侧各一只音箱；再往左是海报，往右是挂钟。
    for sx in (-1, 1):
        _pa_speaker(g, M, (sx * 3.72, 6.395, 3.25), name="pa%d" % sx)
    poster(g, M, (-3.95, 6.498, 2.62), w=0.62, h=0.86, key="accent2",
           tilt=-1.4, name="post_stage")
    # 挂钟用真模型：原始 [0.32,0.047,0.32]，本来就是竖着、薄在 Y，
    # 正好贴 -Y 朝向的后墙，比自己拿四个盒子拼一个表盘强得多
    import_model("wall_clock", loc=(4.25, 6.472, 2.86), target_size=0.38,
                 collection=g, name="clk_stage")
    # 白板下面的 AV 面板（电源 + 网口）
    socket_plate(g, M, (3.34, 6.494, 1.02), kind="power", name="sock_av_p")
    socket_plate(g, M, (3.60, 6.494, 1.02), kind="data", name="sock_av_d")

    # ---------------------------------------------------------- 右墙 x=5.5
    # px 731..1090，本屋最大的一片空混凝土，细节主要往这儿堆。
    # 壁挂件朝向：墙面朝 -X，按 _kit 的约定 rot=(0,0,-90)，u 沿 -Y 增长。
    RW = (0, 0, -90)
    # 消防立管。r=0.055（外径 11 厘米）是"看得清"的下限，
    # 真实的 DN100 立管也就这么粗，再细就变成一根脏线了。
    wall_pipe(g, M, (5.375, 4.70, 0.05), (5.375, 4.70, H - 0.10),
              r=0.055, mat_key="red", clips=4, name="riser")
    poster(g, M, (5.498, 5.85, 2.05), w=0.60, h=0.84, key="accent",
           rot=RW, tilt=2.0, name="post_r")
    socket_plate(g, M, (5.494, 5.55, 1.32), rot=RW, kind="switch",
                 name="sw_stage")
    notice_board(g, M, (5.482, 3.20, 2.15), w=1.50, h=1.00, rot=RW, n=9,
                 seed=17, name="nb_stage")
    wall_vent(g, M, (5.486, 2.05, 3.45), rot=RW, w=0.62, h=0.36,
              name="wv_stage")
    # 手报也用真模型（原始 [0.099,0.026,0.144]，薄在 Y = 天生贴墙）。
    # z 从 1.36 抬到 2.15：右墙 1.7 米以下全被最后一排椅背挡住（见首段注释），
    # 第一轮就是照"正常安装高度 1.4 米"放的，渲出来一个像素都没有。
    import_model("fire_alarm", loc=(5.470, 1.55, 2.46), rot=(0, 0, -90),
                 target_size=0.27, collection=g, name="fa_stage")
    emergency_light(g, M, (5.455, 0.70, 2.85), rot=RW, name="em_stage")
    # 屋角高处一只真枪式探头。这是个监控游戏 —— 屋里看得见探头本身才对味。
    import_model("security_camera_01", loc=(5.28, 5.55, 3.52), rot=(0, 0, -90),
                 target_size=0.58, collection=g, name="cctv_stage")

    # ---------------------------------------------------------- 天花 z=4.4
    # 第一轮在这儿摆了 15 件（3 送风口 + 3 烟感 + 5 喷淋 + 2 喇叭 + 半球），
    # 出图一看**整片纯黑，一件都读不出来**：灯带在 z=4.18 朝下打，
    # 天花板本身完全没光，而烟感那颗待机灯只有 1 厘米、连一个像素都不到。
    # 所以只留讲台上方那条 e=520 的亮灯带附近几件（那儿有点漫反射能吃到），
    # 其余全删 —— 看不见的几何不是细节，是渲染时间。
    ac_diffuser(g, M, (-1.9, 4.2, H), size=(0.46, 0.46), name="diff0")
    for i, (x, y) in enumerate([(1.3, 4.6), (-2.6, 3.0)]):
        smoke_detector(g, M, (x, y, H), name="smoke%d" % i)
    for i, (x, y) in enumerate([(-2.2, 5.2), (1.8, 3.4), (2.9, 5.0)]):
        sprinkler(g, M, (x, y, H), name="sprk%d" % i, drop=0.085)
    ceiling_speaker(g, M, (0.4, 4.9, H), name="spk0")
    # 投影机往下吊 0.5 米（到 z=3.90）、并且挪到讲台那条 e=520 亮灯带
    # (y=5.2, z=4.18) 旁边 —— 吊得跟天花板齐平就跟天花板一起黑掉了。
    _projector(g, M, (0.0, 4.40, H - 0.50), drop=0.50)

    # ---------------------------------------------------------- 人味
    # **左**侧走道（x≈-5.05，px 277..305，py 385..560）。
    # 第一轮把这些真模型全摆在右侧走道 (x≈5.1) 上，结果一件都看不见 ——
    # 相机在 x=-5，看向右侧地面的视线必须越过整块阶梯座椅，
    # 而最后一排椅背顶在 z=2.32，把右墙 1.7 米以下、右走道地面**全挡死**。
    # 左走道反过来：视线根本不进座椅的 x 区间，从头到尾是通的。
    import_model("korean_fire_extinguisher_01", loc=(-5.02, 5.30, 0),
                 rot=(0, 0, 22), target_size=0.70, collection=g,
                 name="ext_stage")
    import_model("plastic_crate_03", loc=(-5.02, 4.15, 0), rot=(0, 0, 14),
                 target_size=0.50, collection=g, name="crate_a")
    import_model("plastic_crate_01", loc=(-4.98, 4.09, 0.27), rot=(0, 0, -21),
                 target_size=0.43, collection=g, name="crate_b")
    import_model("plastic_monobloc_chair_01", loc=(-5.00, 2.85, 0),
                 rot=(0, 0, 118), target_size=0.90, collection=g,
                 name="chair_a")
    paper_scatter(g, M, (-5.05, 1.85), n=3, r=0.30, seed=29, name="lit_l")

    # 讲台地面几乎全被最后一排椅背挡着（可见分界线约 z=1.0），
    # 所以讲台上只放够高、而且**剪影是实的**东西：
    # 一架收起来的三脚架幕布（1.8 米），和一摞叠起来的塑料椅。
    # 第一轮这儿放的是 hand_truck（板车），出图是两根细红杆压在白板上，
    # 读不出是什么 —— 骨架类的模型在这个距离上会散成线。
    import_model("projector_screen", loc=(-2.85, 5.85, 0.22), rot=(0, 0, 9),
                 target_size=1.80, collection=g, name="tripod_scr")
    # 用真椅子一把把摞上去（每层升 0.085、错开一点），比 _kit.chair_stack
    # 那堆盒子有轮廓；顶到 z≈1.65，正好露出可见线以上大半截。
    for i in range(6):
        import_model("plastic_monobloc_chair_01",
                     loc=(4.16 + i * 0.014, 5.96 - i * 0.010,
                          0.22 + i * 0.085),
                     rot=(0, 0, -168 + i * 1.6), target_size=0.90,
                     collection=g, name="cstk%d" % i)

    # 座位上落下的东西。只放前三排 —— 最后一排是讲台槽位射线擦过去的地方。
    # 座位坐标照 _kit.tiered_seating：x = -4.8 + (s+0.5)*(9.6/9)，
    # 座面顶 z = (r+1)*0.30 + 0.44 + 0.025，y = (-3.4+0.92r) - 0.10。
    def _seat(r, s):
        return (-4.8 + (s + 0.5) * (9.6 / 9.0), -3.4 + 0.92 * r - 0.10,
                (r + 1) * 0.30 + 0.465)

    for i, (r, s) in enumerate(((1, 2), (3, 2))):
        p = _seat(r, s)
        if _clear(p, SLOTS):
            _bag(g, M, p, rot=rng.uniform(-25, 25), name="bag%d" % i,
                 key="felt" if i == 0 else "fabric")
    p = _seat(2, 6)
    if _clear(p, SLOTS):                       # 忘在椅子上的一块写字板
        import_model("clipboard", loc=(p[0], p[1], p[2]), rot=(0, 0, 22),
                     target_size=0.34, collection=g, name="clip_row2")
    p = _seat(2, 3)
    if _clear(p, SLOTS):
        _cup(g, M, p, name="cup_seat")
    # 撒的讲义放**座面**上，不放踏面上。
    # 踏面在这个俯角下几乎全被自己这一排的座面盖住（座面前沿只离踏步鼻子
    # 0.16 米），试过两轮：贴鼻子放、放踏面中间，出图都只剩两三个像素的白边。
    # 座面 1.0x0.4 米、朝上正对相机，同样一张 A4 在那儿是二十来个像素。
    _cup(g, M, _seat(3, 7), name="cup_step")
    _papers_on(g, M, (-3.20, -1.70), 1.375, n=3, r=0.17, seed=31, name="pap_a")
    _papers_on(g, M, (0.55, -2.62), 1.075, n=2, r=0.14, seed=37, name="pap_b")


# ================================================================ cam02
def cam02_dining(g, gl, M, W, D, H, **kw):
    """食堂 B1.120。W=14 D=11 H=3.6

    角色落位 (-4.6,-0.2) (-1.0,1.1) (2.2,-1.4) (5.2,2.2)，全在地面。
    桌面 z=0.772 正好落在槽位圆柱 (0.08~2.10) 里 —— 桌上摆任何东西
    都得先过 `_clear()`。

    **左墙 (x=-7) 整面在画外**，一个字都不要往那儿写；
    后墙 y=5.5 在 x∈[-3,6] 那段是 px 250..650，本屋最大的一片空白。
    """
    rng = random.Random(202)
    SLOTS = [(-4.6, -0.2), (-1.0, 1.1), (2.2, -1.4), (5.2, 2.2)]
    hd = D / 2.0                              # 后墙内表面 y=5.5

    # ---------------------------------------------------------- 后墙 y=5.5
    BW = (0, 0, 0)                            # 墙面朝 -Y，就是 _kit 的默认朝向
    skirting(g, M, (-6.9, hd - 0.014), (6.9, hd - 0.014), name="skirt_dine")
    notice_board(g, M, (-0.20, 5.482, 1.95), w=1.50, h=1.00, n=10, seed=41,
                 name="nb_dine")
    _menu_board(g, M, (4.35, 5.478, 2.42), rot=BW, w=1.55, h=0.64)
    sanitiser(g, M, (-1.90, 5.462, 1.38), rot=BW, name="san_dine")
    wall_vent(g, M, (5.55, 5.486, 2.70), rot=BW, w=0.58, h=0.34,
              name="wv_dine")
    emergency_light(g, M, (0.30, 5.455, 2.85), rot=BW, name="em_dine")
    socket_plate(g, M, (0.75, 5.494, 0.40), rot=BW, kind="power",
                 name="sock_d_p")
    socket_plate(g, M, (1.02, 5.494, 0.40), rot=BW, kind="data",
                 name="sock_d_d")
    # 暖气片：后墙下半截全空，加一条横的把墙和地缝上
    radiator(g, M, (3.00, 5.465, 0.44), w=1.40, h=0.56, rot=BW,
             name="rad_dine")
    # 挂钟 / 手报 / 急救箱 / 探头都用真模型。
    # 急救箱原始是"平放的盒子"([0.525,0.35,0.098]，薄在 Z)，
    # 绕 X 转 90 度才立起来贴墙 —— 转完盒子沿 -Y 凸出 0.098，正好是挂墙厚度。
    import_model("wall_clock", loc=(2.40, 5.472, 2.26), target_size=0.38,
                 collection=g, name="clk_dine")
    import_model("fire_alarm", loc=(1.20, 5.482, 1.34), target_size=0.21,
                 collection=g, name="fa_dine")
    import_model("medical_box", loc=(-2.70, 5.500, 1.62), rot=(90, 0, 0),
                 target_size=0.56, collection=g, name="aid_dine")
    import_model("security_camera_01", loc=(6.05, 5.32, 2.92),
                 rot=(0, 0, -148), target_size=0.58, collection=g,
                 name="cctv_dine")

    # ---------------------------------------------------------- 幕墙脚 x=7
    _trench_grille(g, M, 6.86, -4.6, 4.6)

    # ---------------------------------------------------------- 天花 z=3.6
    # 这屋的天花落在 py≈200，比 cam01 好，够得着中区，所以值得多摆两件。
    # 最低的吊件 3.47 > 相机 3.25 —— 射线只会往下走，碰不到。
    for i, (x, y) in enumerate([(-1.2, 2.2), (2.6, 1.0), (-0.4, -1.6),
                                (4.2, 3.4)]):
        ac_diffuser(g, M, (x, y, H), size=(0.46, 0.46), name="ddiff%d" % i)
    for i, (x, y) in enumerate([(0.8, 3.4), (-2.4, 0.6), (2.0, -2.4),
                                (5.0, 1.0)]):
        smoke_detector(g, M, (x, y, H), name="dsmoke%d" % i)
    for i, (x, y) in enumerate([(-1.8, 3.8), (1.4, 2.4), (-0.9, 0.4),
                                (3.2, -0.4), (0.4, -2.8), (5.2, 3.6)]):
        sprinkler(g, M, (x, y, H), name="dsprk%d" % i, drop=0.085)
    for i, (x, y) in enumerate([(0.2, 1.0), (3.6, 4.0)]):
        ceiling_speaker(g, M, (x, y, H), name="dspk%d" % i)
    dome_cam(g, M, (3.90, -1.10, H), name="dome_dine")

    # ---------------------------------------------------------- 桌面
    # 12 张桌子（build_cam：x=-4.6+3c, y=-3.2+3.1r，桌面顶 z=0.772）。
    # 每张放一个调料盒 = 一排桌子的节奏；再挑三张放没收走的餐盘。
    TOP = 0.772
    for r in range(3):
        for c in range(4):
            x, y = -4.6 + c * 3.0, -3.2 + r * 3.1
            # 调料盒往桌子的一端放，左右交替 —— 摆正中间会像摆盘。
            # 撞上角色落位就依次往另一端、再往更外侧退（桌面 x 半宽 1.05）
            s = 1.0 if (r + c) % 2 == 0 else -1.0
            for du in (s * 0.62, -s * 0.62, s * 0.95, -s * 0.95):
                if _clear((x + du, y), SLOTS):
                    _caddy(g, M, (x + du, y, TOP),
                           rot=rng.uniform(-18, 18), name="cad%d%d" % (r, c))
                    break

    # 没收走的餐盘 + 杯子。挑的三张桌子都在 px 430..740 的中区。
    for i, (tx, ty, ang) in enumerate([(1.72, 0.05, -14.0),
                                       (-1.92, 3.06, 11.0),
                                       (4.02, 2.92, -6.0)]):
        if not _clear((tx, ty), SLOTS):
            continue
        _tray(g, M, (tx, ty, TOP), rot=ang, name="tray%d" % i)
        _plate(g, M, (tx - 0.03, ty + 0.01, TOP + 0.022), name="plt%d" % i)
        _cup(g, M, (tx + 0.36, ty - 0.10, TOP), name="dcup%d" % i)
    import_model("wooden_bowl_01", loc=(-1.35, 2.96, TOP), rot=(0, 0, 26),
                 target_size=0.30, collection=g, name="bowl_dine")
    # 只剩一只杯子的桌子（不是每张桌都得有一整套）
    for i, (tx, ty) in enumerate([(-0.85, -0.32), (4.85, -0.28),
                                  (1.05, 3.32)]):
        if _clear((tx, ty), SLOTS):
            _cup(g, M, (tx, ty, TOP), name="scup%d" % i, lid=(i != 1))

    # ---------------------------------------------------------- 取餐台
    # 台面顶 z=0.972（counter h=0.95 + 台面 0.022）。这一头在 px≈170，
    # 已经压在畸变圈边上了，所以只放两件，不堆。
    _tray_stack(g, M, (-3.45, 4.40, 0.972), n=7, rot=6.0, name="ctray")
    import_model("plastic_crate_02", loc=(-4.20, 4.42, 0.972), rot=(0, 0, -11),
                 target_size=0.52, collection=g, name="crate_srv")

    # ---------------------------------------------------------- 地面
    # 幕墙那条通道（px 820..900）背后是玻璃和窗外的树，深色物件能**逆光成
    # 剪影**，是这屋除了后墙以外第二好的位置。但只有**实心**的东西吃得住：
    # 第一轮把 industrial_storage_cart 停在这儿，它是开放层板的骨架车，
    # 出图散成了几根线；换成实心的周转箱 + 垃圾袋就立住了。
    # 方位角查过：箱 23.8°、袋 19.2°，第 4 个槽位 31.5°，横向拉开近 2 米。
    # y 挑在两排餐桌**之间**那条缝上（r=1 的凳子到 y=0.78、r=2 的到 2.12）：
    # 第一次放在 y=0.1/0.75，正好被 c=3 那张桌子从前面盖掉了大半。
    import_model("industrial_pastic_container", loc=(6.32, 1.62, 0),
                 rot=(0, 0, -104), target_size=0.72, collection=g,
                 name="tote_a")
    import_model("industrial_pastic_container", loc=(6.26, 1.02, 0),
                 rot=(0, 0, -96), target_size=0.68, collection=g,
                 name="tote_b")
    import_model("trashbag", loc=(6.20, -0.55, 0), rot=(0, 0, 37),
                 target_size=0.62, collection=g, name="tbag_dine")
    # 收餐车挪到后墙前 —— 中灰的墙比黑玻璃更能衬出它那身骨架
    import_model("industrial_storage_cart", loc=(-1.75, 4.85, 0),
                 rot=(0, 0, 12), target_size=1.15, collection=g,
                 name="cart_dine")
    import_model("metal_trash_can", loc=(0.90, 4.85, 0), rot=(0, 0, -14),
                 target_size=1.55, collection=g, name="cans_dine")
    # 周转箱原本堆在取餐台右端，被 0.95 米高的台面整个挡住了，挪出来
    import_model("plastic_crate_01", loc=(2.15, 4.95, 0), rot=(0, 0, 8),
                 target_size=0.46, collection=g, name="crate_c")
    import_model("plastic_crate_03", loc=(2.18, 4.89, 0.27), rot=(0, 0, -17),
                 target_size=0.50, collection=g, name="crate_d")
    # 拉出来没推回去的一把椅子。放在两排桌之间的走道上，
    # 跟第 2 个槽位的方位角差 4.5 度、而且在它**后面** —— 挡不到。
    import_model("SchoolChair_01", loc=(0.60, 1.75, 0), rot=(0, 0, 47),
                 target_size=1.00, collection=g, name="chair_dine")
    import_model("dustpan", loc=(3.18, 4.30, 0), rot=(0, 0, -58),
                 target_size=0.36, collection=g, name="dpan_dine")
    _bucket(g, M, (3.55, 4.62, 0.0), rot=22.0, name="bkt_dine")

    # 刚拖过的地。走道 y≈-2.2 那条正好在画面中区（px 800..950），
    # 湿痕会把灯带和窗外的路灯照下来 —— 这屋唯一"动"起来的东西。
    mw = _mat_wet()
    _mop_streaks(g, mw, (1.45, -2.15), n=9, seed=7, spread=1.45)
    _mop_streaks(g, mw, (-0.25, 0.75), n=5, seed=13, spread=0.95,
                 name="wetb")
    paper_scatter(g, M, (2.55, 0.95), n=4, r=0.55, seed=53, name="dlit0")
    paper_scatter(g, M, (-0.70, -2.35), n=3, r=0.45, seed=59, name="dlit1")


HOOKS = {
    "cam01_stage": cam01_stage,
    "cam02_dining": cam02_dining,
}
