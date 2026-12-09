"""
build_office_char.py —— 把角色摆到**值班室门口**，用办公室自己的全景相机渲

    art/render/char/<who>/v_office_left.png    办公室 + 角色（家具对相机隐身）
    art/render/char/<who>/m_office_left.png    holdout 掉背景，alpha = 角色剪影
    art/render/char/<who>/v_office_right.png
    art/render/char/<who>/m_office_right.png
    art/render/char/<who>/_office.json         每张该贴在全景图的哪个像素

抠图和裁切交给 `art/script/post_office_char.py`（项目 Python + PIL）。

## 为什么要单开一个脚本，不并进 build_char.py

那边整套机器是围着 **15 个监控机位**转的（`SCENES` = build_cam.ROOMS +
build_vent.VENTS，画幅 1280x720，成品还要过 `cctv()` 那道监控味的后期）。
门口这两张完全是另一回事：

    画幅    2048x960 的等距柱状全景（`build_office.cam_pano`，HFOV 150）
    后期    `grade()` 而不是 `cctv()` —— 这是**玩家自己的眼睛**，
            不是监控画面，不该有桶形畸变、扫描线和雪花
    用途    贴在 `background_front` 底下当一层，跟 `left_door` / `right_door`
            那两张卷帘门叠加层是同一类东西

## 用户令：这是"字面意思出现在门口"（2026-09-07）

原话：「直接顺移到办公室的左门或者右门（**不是监控里面**，是字面意思，
直接出现在值班室左或者右门）」。所以这两张图不是给平板用的 ——
玩家把视角转到门那边，就直接看见门外站着一只。

## 摆位是**渲对照表挑的**，不是算出来的

门洞在侧墙上：x = ±`build_office.HX`(3.00)，y ∈ [`DOOR_Y0`, `DOOR_Y1`]
= [-0.23, 1.70]，高 `DOOR_H` 2.15。墙厚 `WALL_T` 0.16。相机在 (0, -1.20, 1.15)。

角色站在**门外走廊里**：

    x = ±(HX + STAND_OUT)
    y = 解出来的 —— 见 _stand_point()，让它落在门洞的**中轴方位**上
    z = 0（地面）

**y 不能直接取门洞的几何中点 0.735。** 那个点只在贴着墙站的时候正好在
画面中央；往走廊里退，方位角会一路往门框近侧那条边上滑
（0.35 m 时全景 x 119..290、门洞正中；0.95 m 时 76..226，
已经贴到左沿 40 上了）。所以按"从相机看过去的方位角"反解 y。

### STAND_OUT 扫过三档（左门，2.20 m 高的成年牛来）

对照图 `art/render/_preview/_stand_out.png`，红框是门洞（357 x 514 px）：

    0.35 m   alpha 盒 x 119..290  y 275..708   顶满门洞、脚踩在门槛上
             **看着像在屋里**（用户 2026-09-07 指出来的就是这一版）
    0.95 m   alpha 盒 x  76..226  y 299..681   在门外了，但**脚落在台面上**
    1.65 m   alpha 盒 x 156..279  y 332..644   脚脱开台面 12 px
    2.75 m   alpha 盒 见下       走廊尽头，最远的全身位置   <- 现在这一档

（0.35/0.95/1.60 那三档是**没有** y 反解时量的，盒子位置跟现在对不上；
 留着只是记录"往外退会往门框边上滑"这件事）

**这条 x=40 的线在加了下面那个 y 反解之后就不卡了**（角色永远在门洞正中），
但换更高 / 更胖的角色时仍然要重看一次盒子：这批图是"完整的一只牛、
贴哪儿都成立"（memory/char-cutout-full-body），门框不会替你裁掉多出来的部分。

### 最远能站到哪：三样东西同时卡着（用户令「最远的全身位置」）

    走廊尽头     那面落地玻璃在 |x| = HALL_X 6.20，留 0.45 -> x <= 5.75
    走廊北墙     y <= HALL_Y1(2.10) - Y_PAD(0.45) = 1.65
    整只在门洞里  门洞方位 46.0 .. 72.1 度，角色半角约 3.9 度
                 -> 中心方位必须落在 50 .. 68 度之间

前两条在 **(5.75, 1.65)** 那个角上同时顶满，方位 63.6 度（还在 50..68 里），
**离相机 6.42 m** —— 这就是最远点，换算 `STAND_OUT = 2.75`。
再往哪个方向挪都要么穿墙、要么半个身子糊到门框外面的墙上。

    全景盒 x 102..208  y 353..619   高 266 px（门洞 514，占 52%）
    脚 y=619，台面顶沿 655 —— 脱开 36 px，比 1.65 那档还宽裕

**代价：它不再在门洞正中**（`_stand_point()` 的 y 反解被 Y_PAD 夹掉了）。
想回正中就得往回退到 1.74 以内 —— 到了尽头这两件事只能选一个。

### 另一条硬约束：「不许站到台面上」

用户 2026-09-07 追加：「**再站门外面一点，并且不要站到桌子上面**」。

值班台是烤在 `2d/office/room.png` 里的，**运行时没法让它挡住角色**
（角色那张图是贴在底图上面的一层）。所以只能靠站得够远，让脚在画面上
**抬到台面顶沿以上**。

台面顶沿是量出来的：沿门洞中轴那一列（全景 x≈218）从下往上扫亮度，
y=650 还是 0.023（走廊地面的暗），y=660 跳到 0.347（台面的亮灰）——
**顶沿 y ≈ 655**。脚在画面上的高度 = `480 + atan(1.15 / d) * 13.66`，
反解出 d ≥ 5.06 m，也就是 STAND_OUT ≥ 1.34。

    0.95   离相机 4.61 m   脚 y=671   **在台面上**（用户看到的就是这一版）
    1.35   离相机 5.07 m   脚 y=654   刚好压线
    1.65   离相机 5.42 m   脚 y=643   脱开 12 px    <- 取这一档
    1.95   走廊北墙挡住了（y=1.77，墙在 2.10，角色半身宽 0.44）

代价是它从 367 px 缩到 313 px（门洞 514 px）—— 认了，"站在门外"和
"没踩在桌上"都是硬要求，尺寸不是。

## 遮挡：不管（用户令，见 memory/char-cutout-full-body）

家具/墙/门框一律 `visible_camera = False`，两遍都隐 —— 只隐遮罩那一遍的话，
v 在多露出来的像素上画的是墙，合成出来是一头身上长着门框的牛。
实际上也挡不着：角色 0.84 m 宽站在 1.93 m 宽的门洞正中，本来就全在洞里。

跑：
    D:/blender.exe -b --python art/script/headless.py -- officechar niulai_adult
    D:/blender.exe -b --python art/script/headless.py -- officechar niulai_adult left
之后：
    python art/script/post_office_char.py niulai_adult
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
import build_office
importlib.reload(build_office)
## 角色登记表、材质处理、专属灯、平滑着色全从这里借 ——
## 同一只角色在监控房间和门口必须是同一身皮，两边各写一套迟早走偏。
import build_char
importlib.reload(build_char)

## 站到门外多少米（从侧墙内表面算起）。见文件头那张对照表 ——
## **这个数决定"看着在门外还是在屋里"**，用户 2026-09-07 令：
## 「成年牛来在办公室这个场景呈现应该是在**门口外面**，不是里面」，
## 之后又追加「**再站门外面一点，并且不要站到桌子上面**」。
##
## 2.75 = **走廊里"整只还在门洞里"的最远点**（用户令 2026-09-07
## 「离门再远一点，最远的全身位置」）。三样东西同时卡着它，解见文件头。
## 注意这一档 y 会被 `Y_PAD` 夹住（解出来 2.26，夹到 1.65），
## 所以它**不再落在门洞中轴上**（方位 63.6 度，中轴是 59）—— 到了尽头
## 就只能这样，往中轴挪就得往回退。
STAND_OUT = 2.92

## ## 角色专属灯在这一屏要**整体压下来**（用户令 2026-09-07「打光不要突兀」）
##
## `build_char.char_lights()` 那两盏（轮廓光 70 W + 补光 14 W）是给**监控房间**
## 调的：那边是 EEVEE、曝光 -0.35，而且目的就是"把玩偶从暗背景里挑出来"。
## 办公室是 Cycles、曝光 **-1.05**，同样的瓦数打上去，角色比整条走廊亮一大截
## —— 一眼是贴上去的。
##
## 这一项直接乘在 `build_char.RIM_E / FILL_E` 上（渲完还原）。
##
## ⚠ **站到走廊尽头之后这一项基本是空转的**：那两盏灯设了
## `cutoff_distance`（轮廓光 3.0 m / 补光 5.0 m），角色在 6.5 m 外就够不着了。
## 实测 1.00 / 0.35 / 0.12 / 0.00 四档，角色亮度只从 1.84 倍走到 1.70 倍
## （对比它周围那一圈走廊），四张图肉眼看不出差别。留 0.35 是为了角色万一
## 挪回近处时不会又炸亮；**真正管"突兀不突兀"的是下面那个 VAL_K**。
LIGHT_K = 0.35

## ## 角色的明度在这一屏要再压一道（用户令 2026-09-07「打光不要突兀」）
##
## `build_char.CHARS[...]["val"]` 是照**监控房间**标的，靶子是"角色亮度 =
## 房间平均的 1.50 倍"。办公室走廊比那些房间暗得多（角色周围那圈实测 0.174），
## 同一个 val 落下来是 **1.84 倍** —— 一块橙色贴在一条几乎全黑的走廊上，
## 就是那个"突兀"。
##
## 这一项乘在 `build_char.VAL` 上（渲完还原）。**0.55 是渲对照表挑的**
## （对照图 `art/render/_preview/_lit.png`，站在走廊尽头那一档量的）：
##
##     val 0.40（x1.00）  角色 0.278 / 周围 0.182 = **1.53 倍**  橙得跳出来
##     val 0.22（x0.55）  0.212 = **1.17 倍**  属于那条走廊，还看得清是牛  <- 取这档
##     val 0.12（x0.30）  0.164 = **0.91 倍**  比背景还暗，成了一团影子
##
## 靶子不是监控房间那个 1.50 倍 —— 那边角色是**要被挑出来**的（玩家在
## 一堆家具里找它），门口这张正相反：它已经堵在你脸上了，要的是
## "它本来就在那儿"。
VAL_K = 0.55

SIDES = ("left", "right")


## 站位往走廊里退的时候，y 要跟着往里补，见 _stand_point()。
## 解出来的 y 夹在走廊的这个范围里，免得极端参数把角色摆进墙里。
Y_PAD = 0.45


def _stand_point(side):
    """这一侧门外角色该站的世界坐标。

    **y 是解出来的，不是门洞的几何中点。** 目标：无论 STAND_OUT 给多少，
    角色都落在"从相机看过去、门洞的中轴方位"上，也就是永远被门框框在正中。

    门洞的两条竖边在 (±HX, DOOR_Y0) 和 (±HX, DOOR_Y1)，各自的方位角
    （相机朝 +Y，θ = atan2(x, y - cam_y)）取中点得到中轴 θc；
    再按 `y = cam_y + x / tan(θc)` 把那条射线延到角色所在的 x 上。

    贴着墙站时这个解正好等于 0.735（几何中点），所以老参数的表现不变；
    往外退才看得出差别 —— 0.95 m 时几何中点会把它推到门框近侧的边上，
    实测全景 x 盒 76..226 而门洞左沿是 40。
    """
    sx = -1.0 if side == "left" else 1.0
    cy = build_office.CAM_LOC[1]
    x = sx * (build_office.HX + STAND_OUT)
    xw = sx * build_office.HX
    th = [math.atan2(xw, yy - cy)
          for yy in (build_office.DOOR_Y0, build_office.DOOR_Y1)]
    tc = (th[0] + th[1]) / 2.0
    y = cy + x / math.tan(tc)
    lo = build_office.HALL_Y0 + Y_PAD
    hi = build_office.HALL_Y1 - Y_PAD
    y = min(max(y, lo), hi)
    return (x, y, 0.0)


def _hide_from_camera(keep):
    """除了 `keep` 里那些，全部对**相机光线**隐身；返回改过的物体，好还原。

    用 `visible_camera` 而不是 `is_holdout`：holdout 是挖洞，角色被门框挡住
    的部分会连着从 alpha 里被咬掉，抠出来是半只牛。
    `visible_shadow` **保留** —— 走廊地面上那道影子让它真的站在那儿。
    """
    out = []
    for o in bpy.data.objects:
        if o.name in keep or o.type != "MESH":
            continue
        if not hasattr(o, "visible_camera") or not o.visible_camera:
            continue
        o.visible_camera = False
        out.append(o)
    return out


def shoot(side):
    """建办公室 -> 把角色放到这一侧门外 -> 渲 v 和 m 两张。"""
    S = build_office.build()
    cam = S["cam"]
    # 门开着渲 —— 关上的样子是运行时那层卷帘叠加层的事（cam_doors_and_light
    # _contorl.gd 每帧推一格），烤进这张图的话门一关就是两层门板。
    for g in list(S["doors"].values()):
        show(g, False)

    pt = _stand_point(side)
    # 专属灯按 LIGHT_K 压一道再摆人，摆完还原 —— build_char 那两个是模块级
    # 全局量，别的脚本还在用同一份。
    rim0, fill0, val0 = build_char.RIM_E, build_char.FILL_E, build_char.VAL
    build_char.RIM_E = rim0 * LIGHT_K
    build_char.FILL_E = fill0 * LIGHT_K
    build_char.VAL = val0 * VAL_K
    try:
        g, holder = build_char.place(pt, build_office.CAM_LOC)
    finally:
        build_char.RIM_E, build_char.FILL_E = rim0, fill0
        build_char.VAL = val0
    bpy.context.view_layer.update()

    chars = set(o.name for o in build_char._char_objects(g))
    sc = bpy.context.scene
    old_t = sc.render.film_transparent
    old_c = sc.render.image_settings.color_mode

    touched = _hide_from_camera(chars)
    print("   全身模式：%d 个物体对相机隐身" % len(touched))
    out = "char/%s/v_office_%s" % (build_char.CHAR, side)
    render(out)
    sc.render.film_transparent = True
    sc.render.image_settings.color_mode = "RGBA"
    render("char/%s/m_office_%s" % (build_char.CHAR, side))
    sc.render.film_transparent = old_t
    sc.render.image_settings.color_mode = old_c
    for o in touched:
        o.visible_camera = True

    box = _alpha_box("char/%s/m_office_%s" % (build_char.CHAR, side))
    door = build_office.door_rects()[side]
    print("[officechar] %-5s 站位 %s  alpha 盒 %s  门洞 %s"
          % (side, tuple(round(v, 2) for v in pt), box, door))
    return dict(id="office_" + side, side=side, stand=list(pt),
                alpha_box=box, door=door, cam=list(build_office.CAM_LOC))


def _alpha_box(rel):
    """读回刚渲的 m_，量真实的 alpha 包围盒（渲完才知道胳膊摊到哪）。

    用 bpy.data.images 而不是 PIL —— Blender 自带的 Python 没有 PIL。
    它的 pixels 是**从下往上**排的，行号要翻过来才是屏幕坐标。
    """
    import numpy as np
    path = os.path.join(_lib.RENDER, rel + ".png")
    img = bpy.data.images.load(path, check_existing=False)
    W, H = img.size
    buf = np.empty(W * H * 4, dtype=np.float32)
    img.pixels.foreach_get(buf)
    al = buf.reshape(H, W, 4)[..., 3][::-1]
    bpy.data.images.remove(img)
    ys, xs = np.where(al > 0.03)
    if not len(xs):
        print("[officechar] !! %s 渲出来是空的" % rel)
        return None
    return [int(xs.min()), int(ys.min()), int(xs.max()), int(ys.max())]


def build_all(who=None, only=None):
    if who:
        build_char.use(who)
    out = []
    for side in (only or SIDES):
        try:
            out.append(shoot(side))
        except Exception as e:
            import traceback
            traceback.print_exc()
            print("[officechar] !! %s 失败: %s" % (side, e))
    p = os.path.join(_lib.RENDER, "char", build_char.CHAR, "_office.json")
    os.makedirs(os.path.dirname(p), exist_ok=True)
    # 只渲一侧时**别把另一侧从表里抹掉** —— 先读回旧的再覆盖这一趟渲的那几条。
    old = {}
    if os.path.exists(p):
        try:
            with open(p, encoding="utf-8") as f:
                old = {r["id"]: r for r in json.load(f)}
        except Exception:
            old = {}
    for r in out:
        old[r["id"]] = r
    with open(p, "w", encoding="utf-8") as f:
        json.dump([old[k] for k in sorted(old)], f, ensure_ascii=False, indent=1)
    print("[officechar] ->", p)
    return out


print("[build_office_char] 已载入。build_all('niulai_adult')")
