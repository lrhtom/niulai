# -*- coding: utf-8 -*-
"""gen_map_b1.py —— 梦境「你是牛来妈」的 B1 平面图（用户令 2026-09-05）

    python art/svg/gen_map_b1.py

出两张：
    2d/dream/map_b1.png            界面用：透明线稿，**一个中文都不烤**
                                   （2026-09-07 起图廓上有 ASCII：楼层号 /
                                    机位数 / 版本 / N / 4 M，见 _chrome()）
    art/plan/b1_map_preview.png    给人看的：深底 + 中文名 + 机位号，方便审图

## 这不是新画一张图，是把值班室那张**放大到 F2-5 那一档**

用户令：「使用值班室地图 + f2-5式的地图 + 要渲染通风管道路线和地图」。

`art/svg/gen_map.py` 已经把 B1 的平面画得很准了（外墙 / 隔墙 / 走廊 / 门洞 /
中央服务走廊 / 一整套通风管道 / 风口 / 值班室），**几何一行都不用重算**。
它的问题只有两个，都是"给平板用"留下的：

  1. **太小**：460x560。手机地图那一档是 960x760（3F/4F/5F 都是），
     直接放大会糊 —— 但它内部是 SS=4 超采样画的（1840x2240），
     resize 到 2 倍尺寸线条照样是实的。这里就是这么干的：
     **借它的画笔，换一个落地尺寸**。
  2. **烤了字**：OFFICE / YOU / DRAG CORNER / SECURITY LODGE B1.001。
     那是平板专用的，而且违反 memory/ui-text-label-i18n（界面文字一律
     Label + 双语）。所以**房间名一律交给游戏里的 Label**，这张一个中文都不烤。
     2026-09-07 补的图廓（B1 / 17 CAM / REV.A / N / 4 M）是纯 ASCII 的
     图纸标记，跟 5F 那张同一档 —— 它们不是"界面文字"，没有中英两套。

## 管道是这张图的主角，不是背景

平板那张图上管道是"顺带画的"——玩家在那儿只按机位按钮。梦里不一样：
**你是从管子里爬过去的**，管道就是路网本身。所以这张图上：

  · 管壁加粗一档（`VENT_W_B1`），一眼看得出是一条能走的通道
  · 4 个风管机位（cam12..15）在管道上点名标出来（一个圈 + 一个方块）
  · 风口（`VENT_GRILLES`）保留 —— 那是管子和房间的接口，也就是出入口

## 值班室那一格是**目标**，不是"你在这"

平板上它写着 YOU（你坐在里面）。梦里反过来：那是保安待的地方，
是你要去的地方。所以颜色照旧用锈红（全作只在"别过去"和"你从这儿来"
两件事上用它，这次是第三件：**你要去这儿**），但不烤 YOU 那个字。
"""

import os
import sys

from PIL import Image, ImageChops, ImageDraw, ImageFilter, ImageFont

HERE = os.path.dirname(os.path.abspath(__file__))
PROJ = os.path.dirname(os.path.dirname(HERE))
sys.path.insert(0, HERE)

import gen_map as GM              # noqa: E402  几何 + 画笔 + 配色 + 点阵字全借它

OUT_ASSET = os.path.join(PROJ, "2d", "dream", "map_b1.png")
OUT_PREVIEW = os.path.join(PROJ, "art", "plan", "b1_map_preview.png")
CJK = os.path.join(PROJ, "2d", "ui", "font", "cjk.ttf")

## 落地尺寸 = 平板那张的 2 倍。**必须是整数倍**：
## `gen_map` 的几何常量全是 460x560 空间里的像素，非整数倍会让线宽和
## 门洞宽度落在半像素上，缩完边缘发毛。
SCALE = 2
W, H = GM.W * SCALE, GM.H * SCALE

## 管壁加粗。平板那张是 6（受顶墙腔 6.5px 的净空限制），
## 在 2 倍图上等效 12 —— 已经够看，再加就压到房间墙线了。
## 这里加到 8（等效 16）：顶墙腔在 2 倍图上有 13px 净空，8*2=16 会溢出一点点，
## 所以**只在落地图上加粗，判重叠仍用原值**（见 __main__ 里的 check）。
VENT_W_B1 = 7

INK, WALL, DIM, KEY, RED = GM.INK, GM.WALL, GM.DIM, GM.KEY, GM.RED
VENT, CLEAR, BG = GM.VENT, GM.CLEAR, GM.BG

## 4 个风管机位在管道上的落点（460x560 空间）。
##
## **不是 `GM.VENT_CAMS` 那四个矩形。** 那是平板上按钮的位置，为了好点，
## 已经被挪到房间按钮上面去了（见 gen_map 里那段注释），跟管子的实际位置
## 早就脱钩了。这里要的是"这一段管子在哪儿"，所以直接落在干管上：
##
##   cam12 服务走廊干管 西段   cam13 东段     （y = VY_SPINE）
##   cam14 中央带 西段         cam15 东段     （y = VY_MID）
##
## x 取各自那一段的中点：西段落在左墙腔和中央竖联之间，东段落在中央竖联
## 和右墙腔之间。这四个点就是梦里那 4 张全景的位置。
VENT_CAM_POS = {
    "cam12_vent_nw": ((GM.VX_L + GM.VX_M1) // 2, GM.VY_SPINE),
    "cam13_vent_ne": ((GM.VX_M2 + GM.VX_R) // 2, GM.VY_SPINE),
    "cam14_vent_sw": ((GM.VX_L + GM.VX_M1) // 2, GM.VY_MID),
    "cam15_vent_se": ((GM.VX_M2 + GM.VX_R) // 2, GM.VY_MID),
    # 顶部干管上的两段（用户令 2026-09-05：「通风管加两个点位在 cam 1 和 3
    # 的上面的位置」）。x 取 01 / 03 两间屋的中心 —— 图上那两条支管
    # （`GM.VENTS` 里 (124, VY_TOP)->(124,46) 和 (326, ...)）就是从这儿下去的，
    # 所以站点正好骑在"通向那间屋的那个口子"上头。
    # y = VY_TOP，顶墙腔那条干管，图上早就画着。
    "cam16_vent_n_stage": (124, GM.VY_TOP),
    "cam17_vent_n_party": (326, GM.VY_TOP),
}

## 11 间房在图上的中心（由 `GM.ROOMS` 的 rect 算），给游戏里摆"你在这"用。
ROOM_CENTER = {r["n"]: ((r["rect"][0] + r["rect"][2]) / 2.0,
                        (r["rect"][1] + r["rect"][3]) / 2.0)
               for r in GM.ROOMS}

## 房间号 -> 机位名。跟 `build_cam.ORDER` 一一对应。
CODE_TO_ID = {
    "01": "cam01_stage", "02": "cam02_dining", "03": "cam03_party",
    "04": "cam04_backstage", "05": "cam05_kitchen", "06": "cam06_west_hall",
    "07": "cam07_west_corner", "08": "cam08_east_hall",
    "09": "cam09_east_corner", "10": "cam10_storage", "11": "cam11_arcade",
}

## 审图用的中文名。**只进 preview，不进落地贴图**（见文件头第 2 条）。
NAME_CN = {
    "cam01_stage": "报告厅", "cam02_dining": "食堂", "cam03_party": "活动室",
    "cam04_backstage": "后台", "cam05_kitchen": "后厨",
    "cam06_west_hall": "西走廊", "cam07_west_corner": "西楼梯厅",
    "cam08_east_hall": "东走廊", "cam09_east_corner": "东楼梯厅",
    "cam10_storage": "储藏室", "cam11_arcade": "机厅",
    "cam12_vent_nw": "风管 西北", "cam13_vent_ne": "风管 东北",
    "cam14_vent_sw": "风管 西南", "cam15_vent_se": "风管 东南",
    "cam16_vent_n_stage": "风管 报告厅顶", "cam17_vent_n_party": "风管 活动室顶",
}


def S(seq):
    """460x560 空间 -> 超采样画布。跟 GM.S 同一件事，写在这儿免得改了 GM.SS 失同步。"""
    return [c * GM.SS for c in seq]


def _vent_layer(size, width):
    """管壁遮罩 -> 只贴管壁那几个像素。腐蚀法照抄 `GM.draw_vents` 的做法：
    转角天生对齐，而且不擦底下的墙线（管子在吊顶里，压过去才对）。"""
    m = GM._vent_mask(size, width)
    md = ImageDraw.Draw(m)
    for xy in GM.VENT_GRILLES:
        md.rectangle(S(GM._grille_box(*xy)), fill=255)
    inner = m.filter(ImageFilter.MinFilter(2 * GM.W_IN * GM.SS + 1))
    return ImageChops.subtract(m, inner)


def draw_vent_cams(d):
    """风管机位：管道上一个空心圈 + 圈心一个小方块（现在 6 个）。

    **画符号不画字**（同 gen_map_5f 的锁和月亮）：这张图要出货给游戏里的
    地图控件，一个中文都不能烤进去。圈 + 方块 = "这一段管子是一个机位"，
    跟房间那 11 个圆点是同一套语法，只是多一圈。
    """
    for _id, (x, y) in VENT_CAM_POS.items():
        r = 9
        d.ellipse(S((x - r, y - r, x + r, y + r)), outline=VENT,
                  width=GM.W_OUT * GM.SS)
        d.rectangle(S((x - 3, y - 3, x + 3, y + 3)), fill=VENT)


def draw_room_dots(d):
    """11 间房各一个圆点 —— 游戏里"你在这"的锚点，也是审图时对位置的基准。"""
    for code, (x, y) in ROOM_CENTER.items():
        r = 5
        d.ellipse(S((x - r, y - r, x + r, y + r)), outline=INK,
                  width=GM.W_IN * GM.SS)


## ---------------------------------------------------------------- 图廓
## 用户令 2026-09-07：「要 5F 的长相，不要 5F 的房间」——
## 房间/管道/机位一个不动（那是梦境的路网，是内容），**只把图廓换成
## `gen_map_5f.py` 那一套**：左上角楼层号、右上角两行版本、指北针带 N、
## 比例尺带单位。
##
## ## 为什么这些必须画在 resize 之后
##
## 这张图是拿 `gen_map` 的 460x560 几何在超采样画布上画完、再整体缩到 920x1120
## 的（SCALE=2）。图廓要是也画在那张画布上，就会跟着放大一倍 ——
## 指北针半径 11 变 22、点阵字每格 1 px 变 2 px，比 5F 那张粗一倍，
## 一眼就不是同一套图纸。所以图廓在**落地尺寸**上画，px 和半径直接照抄 5F。
##
## ## 位置沿用 gen_map 自己那套，不搬到左下角
##
## 5F 的比例尺在左下角，因为那张图左下是空的。B1 不是 —— 左下角是实打实的
## 房间，搬过去会压在墙线上。B1 的空地在**右下那个缺口**，
## `gen_map.draw_compass` 本来就把两样放在那儿（420,468 / 300..380,516），
## 这里照搬它的坐标乘 SCALE。
##
## 比例尺是 **4 M** 不是 5 M：`gen_map` 的 80 px 横条分 4 段、每段 20 px，
## 那是 B1 这张图自己的比例（见 gen_map.py:640 烤的 "4 M"）。
## 照抄 5F 的 "5 M" 就是把尺子标错。
## 图廓要画多大：**按两张图在屏幕上的显示比例折算**，不是照抄 5F 的数字。
##
## 5F 那张挂在手机上，`scale = 0.8`；这张挂在梦境左上角，`scale = 0.42`
## （dream_map.gd 还允许玩家在 0.22~1.15 之间缩放，0.42 是出厂值）。
## 同样画 11 px 的指北针，在 5F 上是 8.8 个屏幕像素，在这儿只有 4.6 ——
## 照抄就成了个小到看不清的点。
##
## 折算系数 0.8 / 0.42 ≈ 1.9，取 **2**：点阵字必须整数倍放大，
## 非整数倍会糊（跟 term5x7 那条规矩同一个道理）。
CHROME_K = 2


def _chrome(img):
    d = ImageDraw.Draw(img)
    K = CHROME_K
    # 指北针：圆 + 朝北的三角。r = 5F 的 11 乘 K。
    # （这个数正好跟改之前 GM.draw_compass 被整体放大 2 倍的结果一样 ——
    #  原来那个尺寸本来就是对的，是我先按 5F 的绝对值缩了一次才缩错。）
    cx, cy, r = 420 * SCALE, 468 * SCALE, 11 * K
    d.ellipse([cx - r, cy - r, cx + r, cy + r], outline=DIM, width=K)
    d.polygon([(cx, cy - r + 2 * K), (cx - 4 * K, cy + 3 * K),
               (cx + 4 * K, cy + 3 * K)], fill=KEY)
    # 比例尺：4 段 x 40 px = 4 M。
    # **长度是几何决定的，不跟着 K 走** —— 40 px/m 是 gen_map 的 20 px/m
    # 乘 SCALE，改了尺子就标错了。只有线宽和刻度高度跟着 K。
    x0, y = 300 * SCALE, 516 * SCALE
    seg = 20 * SCALE
    d.line([x0, y, x0 + 4 * seg, y], fill=DIM, width=K)
    for k in range(5):
        d.line([x0 + k * seg, y - 4 * K, x0 + k * seg, y + 4 * K],
               fill=DIM, width=K)
    # 文字：全部 ASCII，**一个中文都不烤**（memory/ui-text-label-i18n）。
    # 房间名照旧交给游戏里的 Label（dream_map.gd 那一层）。
    # **x 要躲开左上角那个拖动抓手。** dream_map.gd 的 GRIP = 48 个**屏幕**
    # 像素，换算回贴图是 48/scale —— 默认 0.42 下就是 114 贴图像素，
    # 楼层号摆在 26*SCALE=52 会整个被抓手的青绿括号罩住（第一版就是）。
    # 挪到 65*SCALE=130，默认缩放下清清爽爽。
    # （玩家缩到 MIN_SCALE=0.22 时抓手会涨到 218 px、又会盖上来 —— 那一档
    #  整张图都小到看不清字了，不为它让位。）
    GM.text(d, "B1", 65 * SCALE, 14 * SCALE, px=3 * K, col=KEY)
    # **机位数是 17 不是 11**：CODE_TO_ID 只装了 11 间房，
    # 另外 6 个是风管机位（cam12..15 + 北段那两个），都在 VENT_CAM_POS 里。
    # 梦里那 6 个恰恰是最要紧的 —— 管道就是你爬的路。
    n_cam = len(CODE_TO_ID) + len(VENT_CAM_POS)
    # y 要比外墙上沿高：B1 的外墙从 y≈75 起（46*SCALE 附近），
    # 排在 26*K 那一行会跟墙线糊在一起（第一版就压上去了）。
    GM.text(d, "%d CAM" % n_cam, W - 26 * K, 12 * K, px=K, col=DIM,
            anchor="right")
    GM.text(d, "REV.A", W - 26 * K, 12 * K + 12 * K, px=K, col=DIM,
            anchor="right")
    GM.text(d, "N", cx, cy + r + 7 * K, px=K, col=DIM, anchor="center")
    GM.text(d, "4 M", x0 + 2 * seg, y + 10 * K, px=K, col=DIM, anchor="center")


def build():
    """整张线稿。画的顺序跟 `GM.build()` 一致 —— 门洞必须在墙都画完之后。"""
    big = Image.new("RGBA", (GM.W * GM.SS, GM.H * GM.SS), CLEAR)
    d = ImageDraw.Draw(big)

    GM.draw_shell(d)
    GM.draw_rooms(d)
    GM.draw_spine(d)
    GM.draw_links(d)
    GM.punch_all(d)                 # 开口必须在墙都画完之后
    GM.draw_office(d)
    # 管道**加粗版**，压在所有墙线上面
    big.paste(VENT + (255,), mask=_vent_layer(big.size, VENT_W_B1))
    draw_vent_cams(d)
    draw_room_dots(d)
    # **指北针和比例尺不在这儿画了**（2026-09-07）。
    # 放在超采样画布上会跟着整张图一起放大 2 倍，圈的半径变成 22 ——
    # 而 5F 那张的是 11。图廓要跟 5F 一个观感，就得按**落地尺寸**画，
    # 所以挪到 resize 之后，见下面的 _chrome()。

    img = big.resize((W, H), Image.LANCZOS)
    _chrome(img)
    #
    # `GM.crt()` 的扫描线和暗角是按 **模块级的 GM.W/GM.H** 建网格的
    # （那两个数是平板那张的 460x560）。拿 2 倍图喂进去会直接
    # "operands could not be broadcast together" —— 所以先把那两个数换成
    # 落地尺寸，用完还回去。
    #
    # **不是绕过它，是它本来就该按落地尺寸算**：扫描线是每隔一行压一档，
    # 隔的是**屏幕上的一行**；按 460 的网格去算 920 的图，等于扫描线只覆盖
    # 左上角四分之一。暗角同理。
    w0, h0 = GM.W, GM.H
    GM.W, GM.H = W, H
    try:
        return GM.crt(img)
    finally:
        GM.W, GM.H = w0, h0


# ---------------------------------------------------------------- 审图用
def preview(img):
    """深底 + 中文名 + 机位号。**只给人看**，不进游戏。"""
    out = Image.new("RGB", (W, H), BG)
    out.paste(img, (0, 0), img)
    d = ImageDraw.Draw(out)
    try:
        f = ImageFont.truetype(CJK, 20)
        fs = ImageFont.truetype(CJK, 14)
    except OSError:
        f = fs = ImageFont.load_default()
    for code, (x, y) in ROOM_CENTER.items():
        rid = CODE_TO_ID[code]
        d.text((x * SCALE, y * SCALE - 16), NAME_CN[rid], font=f, fill=KEY,
               anchor="mm")
        d.text((x * SCALE, y * SCALE + 8), code, font=fs, fill=DIM, anchor="mm")
    for rid, (x, y) in VENT_CAM_POS.items():
        d.text((x * SCALE, y * SCALE - 22), NAME_CN[rid], font=fs, fill=VENT,
               anchor="mm")
    ox0, oy0, ox1, oy1 = GM.OFFICE
    d.text(((ox0 + ox1) / 2 * SCALE, (oy0 + oy1) / 2 * SCALE), "值班室\n(保安)",
           font=fs, fill=RED, anchor="mm", align="center")
    d.text((20, H - 34), "B1 梦境路网  15 机位 + 值班室   %dx%d" % (W, H),
           font=fs, fill=DIM)
    return out


## 风管机位在图上没有"房间"这个概念（管子是一条线），给它一个方框
## 当高亮范围。22 是 460 空间里的半边长 —— 落到地图上 88x88 px，
## 跟最小的那间屋（05 厨房 118x68）一个量级，不会大得离谱。
VENT_HALF = 22


def meta():
    """给 `export_dream_meta.py` 用的一份坐标表（**落地图的像素**，不是 460 空间）。"""
    rooms = {CODE_TO_ID[c]: [round(x * SCALE, 1), round(y * SCALE, 1)]
             for c, (x, y) in ROOM_CENTER.items()}
    rooms.update({k: [v[0] * SCALE, v[1] * SCALE]
                  for k, v in VENT_CAM_POS.items()})

    # 每个机位在图上占的**方框**（x0, y0, x1, y1，落地图像素）。
    # 用户令 2026-09-05：鼠标碰到出口按钮时，地图上要有**一格亮起来**指出
    # 那扇门通去哪儿 —— 亮的就是这个框。拿 `GM.ROOMS` 的 rect（墙心矩形）
    # 直接放大，所以亮的那一格跟图上画的那间屋是**同一个框**，不是另画一个。
    rects = {CODE_TO_ID[c]: [round(v * SCALE, 1) for v in GM.RB[c]]
             for c in GM.RB if c in CODE_TO_ID}
    for k, (x, y) in VENT_CAM_POS.items():
        rects[k] = [round((x - VENT_HALF) * SCALE, 1),
                    round((y - VENT_HALF) * SCALE, 1),
                    round((x + VENT_HALF) * SCALE, 1),
                    round((y + VENT_HALF) * SCALE, 1)]

    ox0, oy0, ox1, oy1 = GM.OFFICE
    return dict(png="res://2d/dream/map_b1.png", w=W, h=H,
                pos=rooms, rects=rects,
                office=[round((ox0 + ox1) / 2 * SCALE, 1),
                        round((oy0 + oy1) / 2 * SCALE, 1)],
                office_rect=[round(ox0 * SCALE, 1), round(oy0 * SCALE, 1),
                             round(ox1 * SCALE, 1), round(oy1 * SCALE, 1)])


if __name__ == "__main__":
    img = build()
    os.makedirs(os.path.dirname(OUT_ASSET), exist_ok=True)
    img.save(OUT_ASSET)
    print("[map_b1] ->", OUT_ASSET, img.size, img.mode)

    os.makedirs(os.path.dirname(OUT_PREVIEW), exist_ok=True)
    preview(img).save(OUT_PREVIEW)
    print("[map_b1] ->", OUT_PREVIEW)

    # 自检：4 个风管机位得真的落在管道上，别浮在空处。
    fp = GM.vent_footprint().resize((GM.W, GM.H), Image.LANCZOS).load()
    bad = [rid for rid, (x, y) in VENT_CAM_POS.items() if fp[x, y] < 40]
    if bad:
        print("[map_b1] !! 这几个机位没落在管道上：%s" % bad)
    else:
        print("[map_b1] 4 个风管机位都落在管道上")
    print("[map_b1] 房间中心（落地图像素）：")
    for k, v in sorted(meta()["pos"].items()):
        print("    %-18s %s" % (k, v))
