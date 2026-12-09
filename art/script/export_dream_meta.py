"""
export_dream_meta.py —— 梦境「你是牛来妈」的路网导出

    python art/script/export_dream_meta.py   ->  2d/dream/rooms.json

跟 `export_f5_meta.py` 是同一件事、同一份 JSON 结构（Godot 那边
`dream_floor.gd` 读它，跟 `f5_floor.gd` 读 `2d/f5/rooms.json` 一个路子）。
不同的是**几何从哪儿来**：

    5F   `floor5f_geom.py` 一份参数化平面 -> 房间/门/邻接全算得出来
    B1   **没有那样一份几何** —— 11 间屋是 `build_cam.py` 里一间一间手写的
         3D 场景，各自以原点为中心，彼此之间没有共同坐标系，也没有门表。

所以这里的路网**来自平面图**（`art/svg/gen_map.py` 的 ROOMS / DOORS /
LINKS / SPINE / VENTS）—— 那张图就是这层楼的建筑平面，是唯一一份说得清
"哪间挨着哪间"的资料，而且玩家在梦里看的地图也是它。

## 三份数据在这儿合流

    art/svg/gen_map.py            谁挨着谁（平面）+ 每间屋在图上的位置
    art/render/dream/_shots.json  每张全景的朝向（渲染时实测）
    code/mama_caw.gd 的 toy_data  风管接哪几间屋（那是这栋楼里唯一
                                  真的走过管道的角色，她的表就是管道路网）

## 门朝哪儿：**摆出来的，不是推出来的**（2026-09-05 改）

2026-09-05 之前这里有一张 `MAP_ROT`：每间屋一个"局部方位跟地图方位差多少"
的角度，要人对着渲染图一间间标。那条路走不通，原因是**平面图和 3D 房间
本来就对不上**：图上 11 号机厅四面都是屋，3D 里它有一整面临街玻璃；
图上 06 是横长条，3D 里是 3.6x20 的竖筒。拿图上的方位去指 3D 里的墙，
指到哪儿都是巧合。

现在改成：`art/script/b1_doors.py` **按路网在每间屋的墙上真的摆一扇门**，
门的三维坐标一清二楚，方位就是 `atan2(x, y)` 算出来的 —— 跟 5F 那边
（`build_f5.door_bearings`）是同一条式子。这个脚本把门表写成
`art/render/dream/_exits.json`，`build_b1_pano.py` 渲染时照着摆几何。

于是流程是**两趟**：

    1. python art/script/export_dream_meta.py        -> _exits.json + rooms.json
    2. blender ... headless.py -- b1pano             -> 照 _exits.json 摆门再渲
    （门的位置变了就重跑 1，再重渲受影响的那几间）
"""

import json
import math
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
PROJ = os.path.dirname(os.path.dirname(HERE))
sys.path.insert(0, HERE)
sys.path.insert(0, os.path.join(PROJ, "art", "svg"))

import gen_map as GM              # noqa: E402
import gen_map_b1 as MB1          # noqa: E402
import b1_doors as BD             # noqa: E402

SHOTS = os.path.join(PROJ, "art", "render", "dream", "_shots.json")
OUT = os.path.join(PROJ, "2d", "dream", "rooms.json")

PANO_W, PANO_H = 2880, 960
HFOV, VFOV = 360.0, 120.0

## 进梦时站哪间。**01 报告厅**（用户令 2026-09-05）。
##
## 它是 11 间里最大的一间（11 x 13 x 4.4 m），而且正对着讲台和投影幕 ——
## 睁眼第一屏是个空荡荡的大厅，比一睁眼就贴着后厨的不锈钢台更像"梦刚开始"。
## 出口也够：01 -> 02 / 03 走房间，01 -> 12 直接钻管子。
ENTRY = "cam01_stage"

## 目标：值班室。**它不是这 15 个机位之一**（那儿没有全景，
## 而且抓到保安是玩法层的事，还没定）—— 这里只把它作为一个"锚点"导出去，
## 让地图能把它画成红的、让 07/09 知道自己是它的门口。
TARGET = "office"

## 15 个机位的显示名 key。**走 i18n**（memory/ui-text-label-i18n）。
##
## **不能复用平板上那 15 颗按钮的名字** —— 那些字是**烤进按钮贴图**的
## （`art/svg/gen_cam_tab.py` 画的 "CAM 01 / STAGE"），i18n/ui.csv 里
## 根本没有对应的 key，中文档也从来没翻过。梦里门牌要走 Label，
## 所以这次新开一组 `DRM_N01..DRM_N15`（2026-09-05 加进 ui.csv）。
## 顺序 = `MB1.CODE_TO_ID` 的 11 间房 + 4 段风管。
NAME_KEY = {rid: "DRM_N%02d" % (i + 1)
            for i, rid in enumerate(
                list(MB1.CODE_TO_ID.values()) + list(MB1.VENT_CAM_POS.keys()))}

C2I = MB1.CODE_TO_ID


# ---------------------------------------------------------------- 路网
def room_edges():
    """房间之间的通路。**全部从平面图推**，不手写。

    三个来源，合起来正好是图上画出来的那些开口：

      DOORS   直接共墙的门（01-02 / 01-03 / 03-02 / 02-04 / 03-04 /
              05-11 / 11-10）
      SPINE   中央服务走廊：上下墙在 SPINE_DOORS 那几个 x 上各开一个口，
              于是"上面那间"和"下面那间"通了
      LINKS   连接段：两端碰到哪两间就通哪两间
    """
    e = set()
    for a, b, _at, _w in GM.DOORS:
        e.add(frozenset((C2I[a], C2I[b])))

    # ---- 中央服务走廊：每个开口把它上下两间接起来
    sx0, sy0, sx1, sy1 = GM.SPINE
    for x in GM.SPINE_DOORS:
        up = _room_at(x, sy0 - 2)
        dn = _room_at(x, sy1 + 2)
        if up and dn:
            e.add(frozenset((C2I[up], C2I[dn])))

    # ---- 连接段：两端各探一格，看碰到哪间屋
    for kind, c, a0, a1, w in GM.LINKS:
        if kind == "v":
            ends = [(c, a0 - 2), (c, a1 + 2)]
        else:
            ends = [(a0 - 2, c), (a1 + 2, c)]
        hit = []
        for x, y in ends:
            r = _room_at(x, y)
            hit.append(C2I[r] if r else (TARGET if _in_office(x, y) else None))
        if hit[0] and hit[1] and hit[0] != hit[1]:
            e.add(frozenset(hit))
    return e


def _room_at(x, y):
    for r in GM.ROOMS:
        x0, y0, x1, y1 = r["rect"]
        if x0 <= x <= x1 and y0 <= y <= y1:
            return r["n"]
    return None


def _in_office(x, y):
    x0, y0, x1, y1 = GM.OFFICE
    return x0 - 4 <= x <= x1 + 4 and y0 - 4 <= y <= y1 + 4


## ---------------------------------------------------------------- 风管路网
## **风管是这一梦的主路，不是抄近道**（用户令 2026-09-05：
## 「通风管通道可去位置大量添加 因为通风管可以躲避监控」）。
##
## 所以这四段管子几乎接遍全楼：能从管子里到的地方，比在屋里一间间走还多。
## 代价是玩家在管子里看不见屋子（爬行视角 + 铁皮），
## 收益是**不上镜** —— 这正是"躲避监控"这件事在玩法上的形状。
##
## 接哪几间不是拍脑袋：照 `art/svg/gen_map.py` 的 `VENTS` 干管走向 +
## `VENT_GRILLES` 那几个风口。图上一共四条主干：
##
##     顶墙腔     y=42    接 01 / 03（两间的上墙各一个风口）
##     服务走廊   y=268   横贯东西，02 / 04 / 05 / 11 / 10 的上方都从它过
##     中央带     y=363   05 / 11 / 10 的下墙 + 06 / 08 的上墙
##     两条支管   x=212/248  一路下到**值班室顶**（玩家真正要去的地方）
##
## 12/13 骑在服务走廊上（西/东段），14/15 骑在中央带上（西/东段），
## 顶墙腔上现在**自己有两个站**（用户令 2026-09-05：「通风管加两个点位在
## cam 1 和 3 的上面的位置」），所以 01/03 归 16/17，不再挂在 12/13 名下 ——
## 它们的支管本来就是从顶墙腔下去的（`gen_map.VENTS` 里那两条 (124/326, VY_TOP)
## -> (124/326, 46)），挂在服务走廊那条只是当时顶上没有站可挂。
##
## 段与段之间**两两相通**：同一条干管的东西两段自然连着；
## 服务走廊和中央带之间由 05|11 和 11|10 那两道墙腔的竖联接上（图上画着）；
## 顶墙腔和下面两条干管之间由左右两道墙腔（外环的两条竖边）接上 ——
## 那两条竖边从 VY_TOP 一路下到 VY_MID，**中途正好穿过 VY_SPINE**，
## 所以 16 既通 14 也通 12（17 同理通 15 和 13）。
## **管子不通值班室**（用户令 2026-09-06：「f5 梦境值班室只能左右门进入」）。
##
## 图上那两条支管确实通到值班室顶（`gen_map.VENTS` 的 (212/248, VY_MID)
## -> 450，末端就是玩家在 B1 要防的那两个出风口），所以 14/15 名下**曾经**
## 挂着 TARGET。现在撤掉：这一梦里进值班室**只有 07 西楼梯厅、09 东楼梯厅
## 那两扇门**。
##
## 讲得通，而且是玩法上的收紧：管子能到全楼任何地方，唯独最后那一步不行 ——
## 于是"抄管子"永远只能抄到门口，最后一段必须走 07 或 09 露出来。
## ## cam06 / 07 / 08 / 09 **一个风口都没有**（用户令 2026-09-06）
##
##     「cam6789 的位置 玩家选择不能通过通风管道爬到或者爬进通风管道」
##
## 那四间是**两条走廊 + 两个楼梯厅**，也就是通往值班室的那条路本身。
##
## 为什么这条规则要紧（跟同一天那几条门的用户令是一套）：
## 门改成"你站上去就关、离开才开"之后，**站门口 = 拆他的电**，可站满 5 秒
## 他就直接看过来（`dream_guard.STILL_SEC`）。要是楼梯厅里还有个风口，
## 那就是**贴着提款机的一扇安全门**：站着烧电、他一看过来就一钻了事，
## 暴露值一分不涨。整套"来回倒"的账立刻塌掉。
##
## 现在这四间只有普通房门进出 —— 想去门口拆电，就得**走着去、走着回**，
## 路上那几步是真的要挨看的。管子还是能钻，但它的口子全在别的屋里
## （食堂、后厨、电竞房、储藏室、后台器材间、报告厅、活动室），
## 离两扇门至少隔一间屋。
##
## **改这张表之后必须重渲**：墙上的风口是照这张表摆的（`b1_doors.exits_for`），
## 只改表不重渲，画面里会留下一个钻不进去的洞。要重渲的是这七张：
## cam06 / cam07 / cam08 / cam09 + cam12 / cam14 / cam15
## （管子那三段少了口子，剩下几个口子的左右交替和位置会全部重排）。
VENT_LINKS = [
    ("cam12_vent_nw", ["cam02_dining", "cam05_kitchen",
                       "cam11_arcade",
                       "cam13_vent_ne", "cam14_vent_sw",
                       "cam16_vent_n_stage"]),
    ("cam13_vent_ne", ["cam02_dining", "cam04_backstage",
                       "cam10_storage", "cam11_arcade",
                       "cam12_vent_nw", "cam15_vent_se",
                       "cam17_vent_n_party"]),
    ("cam14_vent_sw", ["cam05_kitchen",
                       "cam11_arcade",
                       "cam12_vent_nw", "cam15_vent_se"]),
    ("cam15_vent_se", ["cam10_storage", "cam11_arcade",
                       "cam13_vent_ne", "cam14_vent_sw",
                       "cam17_vent_n_party"]),
    # ---- 顶墙腔那两段（只在梦里有，见 build_vent.DREAM_VENTS）
    ("cam16_vent_n_stage", ["cam01_stage", "cam17_vent_n_party",
                            "cam12_vent_nw", "cam14_vent_sw"]),
    ("cam17_vent_n_party", ["cam03_party", "cam16_vent_n_stage",
                            "cam13_vent_ne", "cam15_vent_se"]),
]


def bearing(a, b):
    """从 a 指向 b 的**地图方位角**（度）。0=北，顺时针为正。

    图上的 y 是**往下增大**的（图像坐标），北是 y 减小的方向，
    所以北向分量是 -(by - ay)。
    """
    import math
    pos = MB1.meta()["pos"]
    ox, oy = MB1.meta()["office"]
    pa = pos.get(a) or [ox, oy]
    pb = pos.get(b) or [ox, oy]
    dx = pb[0] - pa[0]
    dy = -(pb[1] - pa[1])
    return round(math.degrees(math.atan2(dx, dy)), 2)


def door_px(p, cam_loc, heading, z_mid, eye):
    """这扇门画在全景图的哪个像素。**按它的三维坐标算，不靠任何标定表。**

    横向：门相对相机的局部方位 L = atan2(dx, dy)；这张全景的正中对应局部方位
    `-heading`（`cam_pano(heading=θ)` 转的是相机，相机看的方位是 -θ）。
    所以门落在图上的角度 A = L + θ，再换算成列号。
    （5F 那边 `f5_map.gd` 写的「世界方位 = 图上角度 - heading」是同一条反过来。）

    竖向：门心比眼睛低多少，就往下多少度。**这个必须真算** ——
    这 15 个机位进深从 6 米到 20 米不等，固定一个俯角会让近处的门标飘到
    门框上方半米、远处的又压到地上。
    """
    dx = p[0] - cam_loc[0]
    dy = p[1] - cam_loc[1]
    dist = math.hypot(dx, dy)
    local = math.degrees(math.atan2(dx, dy))
    rel = ((local + heading) + 180.0) % 360.0 - 180.0
    pitch = math.degrees(math.atan2(z_mid - eye, max(dist, 0.3)))
    px = (rel / HFOV + 0.5) * PANO_W
    py = (0.5 - pitch / VFOV) * PANO_H       # 图上 y 往下增大，所以是减
    return round(px, 1), round(py, 1), round(rel, 2), round(dist, 2)


def main():
    if not os.path.exists(SHOTS):
        print("[dream] 没有 %s —— 先跑" % SHOTS)
        print("   D:/blender.exe -b --python art/script/headless.py -- b1pano")
        return 2
    with open(SHOTS, encoding="utf-8") as f:
        shots = {s["id"]: s for s in json.load(f)}

    # ---- 邻接表
    adj = {}
    for e in room_edges():
        a, b = tuple(e)
        adj.setdefault(a, set()).add(b)
        adj.setdefault(b, set()).add(a)
    for v, others in VENT_LINKS:
        for o in others:
            adj.setdefault(v, set()).add(o)
            adj.setdefault(o, set()).add(v)

    order = list(MB1.CODE_TO_ID.values()) + list(MB1.VENT_CAM_POS.keys())
    mpos = MB1.meta()["pos"]

    rooms = {}
    exits_out = {}
    missing_shot = []
    for rid in order:
        sh = shots.get(rid)
        if sh is None:
            missing_shot.append(rid)
        head = float(sh["heading"]) if sh else 0.0
        eye = float(sh["eye"]) if sh else 1.74
        cam_loc = list(sh["loc"]) if sh else [0.0, 0.0, eye]
        W, D, _H = BD.ROOM_SIZE[rid]
        nb = sorted(adj.get(rid, set()))
        bearings = {to: bearing(rid, to) for to in nb}
        ex = BD.exits_for(rid, nb, bearings, W, D)
        exits_out[rid] = ex

        doors = []
        for e in ex:
            z_mid = e["z"] + e["h"] * 0.5
            px, py, rel, dist = door_px(e["p"], cam_loc, head, z_mid, eye)
            doors.append(dict(to=e["to"], px=px, py=py, rel=rel, dist=dist,
                              wall=e["wall"], kind=e["kind"],
                              vent=(e["kind"] == "vent"),
                              target=(e["to"] == TARGET)))
        doors.sort(key=lambda d: d["px"])
        rooms[rid] = dict(
            id=rid, name="", name_key=NAME_KEY.get(rid, ""),
            kind="vent" if rid in MB1.VENT_CAM_POS else "room",
            heading=head, eye=eye, size=[W, D],
            map=mpos.get(rid, [0, 0]),
            neighbours=nb, doors=doors)

    # 给 Blender 那一趟用的门表。**必须先出这个再渲** ——
    # build_b1_pano 是照着它在墙上摆 door_set / 风口的。
    ep = os.path.join(os.path.dirname(SHOTS), "_exits.json")
    os.makedirs(os.path.dirname(ep), exist_ok=True)
    with open(ep, "w", encoding="utf-8") as f:
        json.dump(exits_out, f, ensure_ascii=False, indent=1)
    print("[dream] ->", ep)

    data = dict(
        floor="B1", entry=ENTRY, target=TARGET,
        pano=dict(w=PANO_W, h=PANO_H, hfov=HFOV, vfov=VFOV),
        room_dir="res://2d/dream/room/",
        map=MB1.meta(),
        order=order, rooms=rooms)

    os.makedirs(os.path.dirname(OUT), exist_ok=True)
    with open(OUT, "w", encoding="utf-8") as f:
        json.dump(data, f, ensure_ascii=False, indent=1)
    print("[dream] ->", OUT)
    print("[dream] %d 个机位，%d 条通路"
          % (len(rooms), sum(len(v) for v in adj.values()) // 2))

    # ---- 自检 1：对称
    bad = [(a, b) for a, v in adj.items() for b in v if a not in adj.get(b, ())]
    print("[dream] 邻接对称：%s" % ("是" if not bad else "!! %s" % bad))
    # ---- 自检 2：连通（从入口出发能走遍全部）
    seen, stack = set(), [ENTRY]
    while stack:
        n = stack.pop()
        if n in seen:
            continue
        seen.add(n)
        stack += [x for x in adj.get(n, ()) if x not in seen]
    lost = [r for r in order if r not in seen]
    print("[dream] 从 %s 走得到全部：%s"
          % (ENTRY, "是" if not lost else "!! 走不到 %s" % lost))
    if TARGET in seen:
        print("[dream] 值班室（目标）走得到 —— 经 %s"
              % sorted(a for a in adj[TARGET]))
    # ---- 自检 3：门角度有没有挤在一起（同一扇门看不出是两扇）
    for rid, r in rooms.items():
        ps = sorted(d["px"] for d in r["doors"])
        tight = [(round(a), round(b)) for a, b in zip(ps, ps[1:]) if b - a < 120]
        if tight:
            print("[dream] !! %s 有两扇门挤在一起（相距 <120px）：%s" % (rid, tight))
    if missing_shot:
        print("[dream] !! 还没渲全景：%s" % missing_shot)
    # ---- 自检 4：门有没有摆到墙外面去
    #
    # **管子跟房间的 y 范围不一样**：房间是对称的 ±D/2，管子是从
    # `BD.DUCT_Y0` 往 +Y 铺（build_vent 里全是 `duct(g, M, -0.8, ...)`）。
    # 拿 ±D/2 去查管子，会把本来正确的口子全报成"摆到墙外面"，
    # 反过来也漏掉真的越界。
    for rid, ex in exits_out.items():
        W, D, _H = BD.ROOM_SIZE[rid]
        vent = rid in BD.VENT_IDS
        y_lo = BD.DUCT_Y0 if vent else -D / 2.0
        y_hi = BD.DUCT_Y0 + D if vent else D / 2.0
        for e in ex:
            x, y, _z = e["p"]
            if abs(x) > W / 2.0 + 0.01 or y < y_lo - 0.01 or y > y_hi + 0.01:
                print("[dream] !! %s -> %s 的门摆到墙外面了 %s"
                      "（x 限 ±%.2f，y 限 %.2f..%.2f）"
                      % (rid, e["to"], tuple(round(v, 2) for v in e["p"]),
                         W / 2.0, y_lo, y_hi))
    return 0


if __name__ == "__main__":
    sys.exit(main())
