"""
b1_doors.py —— 给值班室那 15 个机位补上**真的门**（用户令 2026-09-05）

    「有些节点应该有门通向 基本上全部图片都没有」

`build_cam.py` 那 11 间屋是照**监控画面**建的：一台墙角探头看屋里的一角，
看不到的墙就没做门 —— 全楼 11 间只有走廊和储藏室有 `door_set`。
拿它们当可漫游的场景，就会出现"门牌飘在一堵实墙上"。

这个模块只做一件事：**按路网，在每间屋的墙上摆门**，并把每扇门的
三维位置交出去，让 `build_b1_pano.py` 渲染时顺手量出它在全景图上的像素。

## 一条把所有歧义一次消掉的约定：**局部 +Y = 地图的正北**

那 11 间屋是各自独立建的（各自以原点为中心），彼此之间没有共同坐标系，
平面图（`art/svg/gen_map.py`）也从来没跟它们对过 —— 图上 11 号机厅四面
都是屋，3D 里它却有一整面临街玻璃；图上 06 是横长条，3D 里是竖筒。

与其去猜每间屋"到底朝哪儿"，不如**直接规定**：每间屋的局部 +Y 就是地图的北。
于是：

    门在哪面墙   = 由地图上"邻居在我哪个方向"直接得出
    门的方位     = 门的三维坐标算出来的（不再有 MAP_ROT 那种要人标的数）

代价只有一个：几间屋的临街玻璃会落在跟平面图不一致的外墙上。
平面图上**根本没画窗户**，所以屏幕上不会出现任何自相矛盾的东西。

## 门 / 风口是两种东西

    room -> room   `door_set`：铝框 + 门芯 + 观察窗 + 门禁 + 门牌。**是一扇关着的门**
                   （memory/props-must-be-recognizable：空门框和黑洞算没做完）
    room -> vent   墙上高处一个**格栅**：she 从那儿钻进管子。
                   摆在 z=VENT_Z，正好是 2 米的她抬手够得着的高度
    vent -> *      风管那四段本来就是通的，管壁上开口由 `build_vent` 自己画，
                   这里只给一个**方位**让门按钮有地方摆

## 位置怎么定

墙由地图方位自动选（`wall_for`），**沿墙的偏移**在 `AT` 里一间一间点名 ——
那是唯一要人来调的东西，因为只有人知道那面墙上哪一段没堆家具。
没点名的用 0（墙正中）。调完必须重渲那间屋对着看，别信这段注释。
"""

import math

## 每间屋的 W(X) x D(Y) x H(Z)，米。**抄自 `build_cam.py` 各 builder 的
## `W, D, H = ...` 那一行**，别在这儿改 —— 改了门就会摆到墙外面去。
## 风管四段用 `build_vent` 的净空（DW/DH）+ 直管长度。
ROOM_SIZE = {
    "cam01_stage": (11.0, 13.0, 4.4),
    "cam02_dining": (14.0, 11.0, 3.6),
    "cam03_party": (10.0, 9.0, 3.3),
    "cam04_backstage": (7.0, 6.0, 3.4),
    "cam05_kitchen": (8.0, 6.5, 3.2),
    "cam06_west_hall": (3.6, 20.0, 3.2),
    "cam07_west_corner": (8.0, 8.0, 4.6),
    "cam08_east_hall": (3.6, 20.0, 3.2),
    "cam09_east_corner": (8.0, 8.0, 4.6),
    "cam10_storage": (7.5, 9.0, 3.4),
    "cam11_arcade": (10.5, 8.5, 3.2),
    "cam12_vent_nw": (1.05, 10.3, 0.92),
    "cam13_vent_ne": (1.05, 10.3, 0.92),
    "cam14_vent_sw": (1.05, 11.3, 0.92),
    "cam15_vent_se": (1.05, 8.2, 0.92),
    # 梦里多出来的顶部干管两段（用户令 2026-09-05），只在梦里有
    "cam16_vent_n_stage": (1.05, 9.8, 0.92),
    "cam17_vent_n_party": (1.05, 10.4, 0.92),
}

## 门的尺寸（米）。跟 build_cam 里已有的那几扇对齐：走廊房门 0.95x2.10、
## 走廊尽头的双开 1.6x2.20、储藏室 1.1x2.15。这里房间之间统一用 1.10x2.15，
## 通向走廊/楼梯厅这种主通道用 1.60x2.20。
DOOR_W, DOOR_H = 1.10, 2.15
WIDE_W, WIDE_H = 1.60, 2.20

## ---- 管子里的坐标：**不是以原点为中心的** ----
##
## 那 11 间房 `room_shell` 是对称建的，所以 y 范围就是 ±D/2。
## 管子不是：`build_vent` 里四段全是 `duct(g, M, -0.8, 上限)`，
## 也就是**从 y=-0.8 往 +Y 铺**。拿 ±D/2 去摆口子，会有一半落在管子外面
## （2026-09-05 踩过：相机被摆到 y=-3.2，整个人在管子外头）。
DUCT_Y0 = -0.8

## 管子里相机站在哪一段（**世界 y，不是相对管心**）。
##
## 1.6：四段管子最短的一条也有 8.2 m（-0.8..7.4），1.6 稳稳在里头，
## 而且离管口有 2.4 m —— 不会一睁眼就贴着端墙。
## **这个数要跟 `build_b1_pano.VENT_Y` 一致**，那边才是真正摆相机的地方。
DUCT_CAM_Y = 1.6

## 口子沿管轴摊在相机前后多远（米）。
##
## **必须是"相机附近"这么一小段，不能摊满整条管子。** 管子净宽才 1.05 m，
## 口子离得越远、角度差越小：摊在 10 米上的 7 个口子实测全挤在
## 正前方 246 px 之内（等于一个洞里套七个门牌）。
## 摊在身边 ±2 米，最近的那两个能张到 ±160 度，整圈都铺得开。
## 讲得通：这一段管子本来就是**交汇处**——所有支管都在这儿分岔。
DUCT_BACK, DUCT_FRONT = 2.0, 2.6

## 门离墙内表面多远（米）。跟 build_cam 里那几扇一致（墙心 ± D/2，门在 ∓0.14）。
INSET = 0.14

## **管子里的口子几乎贴着壁**（2026-09-05 用户令「管道里面也不应该有挡路的东西」）。
## 房间那 0.14 挪到 1.05 米宽的管子里就是两边各吃掉 13% 的净宽，加上风口自己
## 那圈框，正前方直接被两块板夹住 —— 看着就是"路被堵了"。
## 0.012 只够让框不跟铁皮 z-fighting。
INSET_DUCT = 0.012

## 风口的尺寸和高度（米）。**高度是算出来的**：管子净高 0.92、净宽 1.05
## （build_vent 的 DW/DH），风口要能让 2 米高的她钻进去，又不能低到看着像地漏。
## 2.20 是她（眼高 1.74）平视略仰就看得到的位置，也够她手扒着翻上去。
VENT_W_M, VENT_H_M = 1.00, 0.90
VENT_Z = 2.20

## **管子里**那些口子的尺寸和高度。管子净空只有 1.05 x 0.92，
## 房间那套 1.00 x 0.90 塞进去等于整面壁都是口。
## 0.62 x 0.52 是"爬得过去的一个方洞"，两档高度（贴底 / 半腰）交替用 ——
## 见 exits_for 里那段：管子太窄，光靠左右交替分不开，还得靠上下。
DUCT_W_M, DUCT_H_M = 0.62, 0.52
DUCT_Z = (0.05, 0.34)

## 哪几个机位是管子里。**照 build_vent.ORDER**，别按名字前缀猜
## （cam10_storage 也以 "cam1" 开头，猜前缀会把储藏室当成管子）。
VENT_IDS = ("cam12_vent_nw", "cam13_vent_ne", "cam14_vent_sw",
            "cam15_vent_se", "cam16_vent_n_stage", "cam17_vent_n_party")

## 主通道（走廊 / 楼梯厅）用宽门的那几条边。
WIDE_PAIRS = {
    frozenset(("cam05_kitchen", "cam06_west_hall")),
    frozenset(("cam11_arcade", "cam06_west_hall")),
    frozenset(("cam11_arcade", "cam08_east_hall")),
    frozenset(("cam10_storage", "cam08_east_hall")),
    frozenset(("cam06_west_hall", "cam07_west_corner")),
    frozenset(("cam08_east_hall", "cam09_east_corner")),
}

## ---------------------------------------------------------------- 沿墙偏移
## `AT[房间][邻居] = 沿那面墙的偏移（米）`。正方向：
##   北/南墙（±Y）-> 沿 +X    东/西墙（±X）-> 沿 +Y
##
## **这是这个模块里唯一靠人的一张表。** 定的依据是各间屋的家具占位
## （见 build_cam.py 各 builder）：
AT = {
    # 报告厅 11x13：+Y 整面是木饰面 + 投影幕 + 白板，一扇门都插不进去；
    # 座席从 y=-3.4 一路铺到 -6.5，南墙也占满。所以两扇门都甩到侧墙，
    # 而侧墙上 x=±4.9 / y=1.0 有两根柱子 —— 门排到 y=-1.0 避开。
    "cam01_stage": {"cam02_dining": -1.0, "cam03_party": -1.0,
                    "cam12_vent_nw": 3.2},
    # 食堂 14x11：+X 是整面落地玻璃（不能开门），-X 是木饰面 + 备餐台
    # （备餐台在 (-5.4, 4.4)）。桌阵占 x -4.6..4.4 / y -3.2..3.0。
    "cam02_dining": {"cam01_stage": 3.4, "cam03_party": -3.6,
                     "cam04_backstage": -3.0, "cam05_kitchen": -4.4,
                     "cam11_arcade": 1.2, "cam13_vent_ne": 4.2},
    # 活动室 10x9：-X 是落地玻璃。软座和矮桌在屋子中间。
    "cam03_party": {"cam01_stage": -2.2, "cam02_dining": 2.4,
                    "cam04_backstage": 1.6, "cam13_vent_ne": -2.6},
    # 后台/器材间 7x6：小屋，四面都是货架和工具墙，门只能挤在墙的一端。
    "cam04_backstage": {"cam02_dining": 1.4, "cam03_party": -1.2,
                        "cam10_storage": 1.0},
    # 后厨 8x6.5：备餐台沿 +Y，冷柜在 +X 角。
    "cam05_kitchen": {"cam02_dining": 2.4, "cam11_arcade": -1.4,
                      "cam06_west_hall": -2.0, "cam12_vent_nw": 2.6},
    # 西走廊 3.6x20（竖筒！）：一侧整面玻璃、另一侧一排四扇门。
    # 走廊的两端才是通往别处的路，所以这里的偏移大多沿 ±Y 走到尽头。
    "cam06_west_hall": {"cam05_kitchen": 0.0, "cam11_arcade": 0.0,
                        "cam07_west_corner": 0.0, "cam14_vent_sw": -6.0},
    # 西楼梯厅 8x8：楼梯占了大半，-Y 那面是外窗。
    "cam07_west_corner": {"cam06_west_hall": -2.4, "office": 2.0},
    "cam08_east_hall": {"cam11_arcade": 0.0, "cam10_storage": 0.0,
                        "cam09_east_corner": 0.0, "cam15_vent_se": -6.0},
    "cam09_east_corner": {"cam08_east_hall": 2.4, "office": -2.0},
    # 储藏室 7.5x9：三排货架在 y=±1.6，中间过道；南墙本来就有一扇门。
    "cam10_storage": {"cam04_backstage": 0.0, "cam02_dining": 2.0,
                      "cam11_arcade": 0.0, "cam08_east_hall": 0.0,
                      "cam13_vent_ne": -2.8, "cam15_vent_se": 2.8},
    # 机厅 10.5x8.5：+X 临街玻璃，机位沿 +Y 一排，沙发在 -Y。
    "cam11_arcade": {"cam02_dining": -2.6, "cam05_kitchen": 1.8,
                     "cam10_storage": -1.8, "cam06_west_hall": 2.6,
                     "cam08_east_hall": -2.6, "cam12_vent_nw": 3.0,
                     "cam13_vent_ne": -3.0, "cam14_vent_sw": 1.0,
                     "cam15_vent_se": -1.0},
}

## 强制某扇门走某面墙。**只在自动选墙会把两扇门叠在一起时用。**
## 键是 (房间, 邻居)，值是 "N"/"S"/"E"/"W"。
WALL_OVERRIDE = {
    # 报告厅：02 在正南、12 号风管也在几乎正南（图上两者方位差不到 15 度）。
    # 南墙整面是阶梯座席，门插不进去 —— 02 甩到西墙，风口留在南墙高处。
    ("cam01_stage", "cam02_dining"): "W",
    ("cam01_stage", "cam03_party"): "E",
    # 活动室同理：01 在正西、02 在西南偏南，挤在一面墙上。
    ("cam03_party", "cam02_dining"): "S",
    # 两条走廊是 3.6 x 20 的竖筒：北墙只有 3.6 米宽，还被尽头那扇双开门占着。
    # 风口只能上侧墙，而且要上**没有玻璃的那一侧**（另一侧是整面临街玻璃）。
    # 06 不镜像：玻璃在 +X，木饰面在 -X -> 风口走西墙。08 镜像，反过来。
    ("cam06_west_hall", "cam14_vent_sw"): "W",
    ("cam08_east_hall", "cam15_vent_se"): "E",
}


def wall_for(bearing_deg):
    """地图方位角 -> 哪面墙。0=北，顺时针为正。

    **按 45 度分区**：|方位| < 45 = 北墙，> 135 = 南墙，正数 = 东墙，负数 = 西墙。
    分区边界落在 45 度上是有意的 —— 邻居在斜 45 度时选哪面墙都对，
    与其纠结不如给一个稳定的规则，需要挪的那几扇进 `WALL_OVERRIDE`。
    """
    b = ((bearing_deg + 180.0) % 360.0) - 180.0
    if abs(b) <= 45.0:
        return "N"
    if abs(b) >= 135.0:
        return "S"
    return "E" if b > 0 else "W"


def door_point(wall, at, W, D, z=0.0, inset=None):
    """门（或风口）在房间局部坐标里的位置 + 它该绕 Z 转多少度。

    `door_set` 建出来的门是**薄在 Y 上**的（见 _kit.door_set 的 box 尺寸），
    所以贴在南北墙（±Y）上 rot=0，贴在东西墙（±X）上要转 90 度。
    不转的话门会**横在屋里**而不是嵌在墙上 —— 走廊那四扇就是这么建的
    （在 3.6 米宽的筒里正面朝相机，看不出来），别照抄。
    """
    hw, hd = W / 2.0, D / 2.0
    ins = INSET if inset is None else inset
    if wall == "N":
        return (at, hd - ins, z), 0.0
    if wall == "S":
        return (at, -hd + ins, z), 0.0
    if wall == "E":
        return (hw - ins, at, z), 90.0
    return (-hw + ins, at, z), 90.0


## 同一面墙上两扇门至少隔多远（米）。1.9 = 一扇 1.1 米宽的门 + 两边各 0.4 的余量。
MIN_GAP = 1.9
## 门离墙角至少留多远（米）—— 贴着角的门会跟侧墙穿模。
CORNER_PAD = 1.3


def _spread(items, span, lo=None, hi=None):
    """把落在同一面墙上的几个出口沿墙**均匀摊开**。

    只有一个时用它自己点名的偏移（`AT` 里那张表，是按家具位置定的）；
    **两个以上就一律重排** —— 手工调 N 个数不出三轮就会漏掉一对，
    而"两扇门叠在一起"在全景里看起来就是一扇门，玩家会以为少了一条路。
    重排时点名的偏移只用来**定顺序**（谁在左谁在右），不再定位置。
    """
    if len(items) <= 1:
        return
    if lo is None:
        lo, hi = -span / 2.0 + CORNER_PAD, span / 2.0 - CORNER_PAD
    usable = max(hi - lo, 0.0)
    n = len(items)
    if usable < MIN_GAP * (n - 1):
        # 墙太短，摊不开。照实摊满，间距会小于 MIN_GAP —— 打印出来让人知道。
        print("[b1_doors] !! 墙只有 %.1f m，要塞 %d 个出口，间距会小于 %.1f m"
              % (span, n, MIN_GAP))
    items.sort(key=lambda e: e["at"])
    for i, e in enumerate(items):
        e["at"] = round(lo + usable * i / float(n - 1), 2)


def exits_for(rid, neighbours, bearings, W, D):
    """这间屋要摆哪些门 / 风口。

    `bearings[邻居] = 地图方位角`，由 `export_dream_meta.bearing()` 算。
    返回 [{to, wall, at, w, h, z, rot, kind, p}]，p 是局部坐标。

    两步：先按地图方位挑墙（`wall_for` / `WALL_OVERRIDE`），
    再把挤在同一面墙上的摊开（`_spread`）。
    """
    in_vent = rid in VENT_IDS
    out = []
    side = 0
    for to in neighbours:
        wall = WALL_OVERRIDE.get((rid, to)) or wall_for(bearings[to])
        if in_vent:
            # ---- 管子里：**每一个**出口都是侧壁上的方洞，左右交替
            #
            # 管子净宽才 1.05 m，两头的端墙上排不下第二个口；而按地图方位挑墙
            # 的话，这一段接的那几处方位差不多，会全挤到同一头 ——
            # 在全景里就是"一个洞里套着三个门牌"。
            # 侧壁沿管长有十来米可摊（_spread 摊开），左右交替还能让相邻两个
            # 口子分到画面两侧，一眼数得清有几条路。
            #
            # 连去下一段管子、连去值班室竖井的那几个口子**也走侧壁** ——
            # 真实的管网本来就是一路上不停分岔，而不是只有两头有口。
            wall = "E" if side % 2 == 0 else "W"
            side += 1
        at = float(AT.get(rid, {}).get(to, 0.0))
        vent = to in VENT_IDS
        if in_vent:
            # ---- 站在管子里：**所有**出口都是管壁上的方洞，大小一样。
            # 高度按顺序在"贴底 / 半腰"两档之间交替（见 side 那段的理由）。
            w, h, kind = DUCT_W_M, DUCT_H_M, ("vent" if vent else "vent")
            z = DUCT_Z[(side - 1) % 2] if wall in ("E", "W") else DUCT_Z[0]
        elif vent:
            w, h, z, kind = VENT_W_M, VENT_H_M, VENT_Z, "vent"
        elif frozenset((rid, to)) in WIDE_PAIRS:
            w, h, z, kind = WIDE_W, WIDE_H, 0.0, "door"
        else:
            w, h, z, kind = DOOR_W, DOOR_H, 0.0, "door"
        out.append(dict(to=to, wall=wall, at=at, w=w, h=h, z=z, kind=kind))

    for wall in ("N", "S", "E", "W"):
        same = [e for e in out if e["wall"] == wall]
        if in_vent:
            # 管子里：摊在**相机身边**那一小段（前后各两米），
            # 而不是摊满整条管子 —— 理由见 DUCT_BACK/DUCT_FRONT。
            # 身后的口子落在 ±150~180 度，身前的落在 ±20~60 度，整圈都用上。
            _spread(same, D, lo=DUCT_CAM_Y - DUCT_BACK,
                    hi=DUCT_CAM_Y + DUCT_FRONT)
        else:
            _spread(same, W if wall in ("N", "S") else D)

    ins = INSET_DUCT if in_vent else INSET
    for e in out:
        e["p"], e["rot"] = door_point(e["wall"], e["at"], W, D, e["z"],
                                      inset=ins)
    return out


def bearing_of(p):
    """局部坐标 -> 局部方位角（0 = +Y，顺时针为正）。跟 build_f5.door_bearings 同式。"""
    return math.degrees(math.atan2(p[0], p[1]))
