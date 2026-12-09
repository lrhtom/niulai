"""
detail_niulai.py —— 牛来主题装潢套件

这个场子是**以一只卡通牛为吉祥物的娱乐场所**（见项目根目录 NIULAI.md）。
但前面几轮把房间建成了一间普通的新式大学值班室 —— 墙上是疏散图和消防盘，
一点"这里是主题乐园"的痕迹都没有。这个模块补的就是那一层：海报、三角旗、
吉祥物浮雕、桌上的玩偶。

## 海报贴的是**电影原图**，其余是原创几何

**2026-08-30 规则变更**（用户令「海报直接贴牛来海报」「直接 png 贴」）：
墙上的海报不再是色块拼的平涂画，**直接贴 `art/lib/ref/niulai/png/` 里的
官方海报和剧照**。那批图**有版权**（大连境缘文化传媒 / 信雨萌），会被烤进
随游戏分发的贴图 —— 风险和授权见 `art/lib/LICENSES.md` 顶上那段。

除海报之外的东西（吉祥物浮雕、三角旗、立牌）仍然是拿 box/cyl/sphere 现搭的
原创几何：一个方脸 + 两只角 + 一个大鼻头 + 一对粗眉，配上平涂饱和色。
`nl_poster` 不给 `img` 时也会退回那套平涂画，当图缺失时的兜底。

这一层参考的是那部片子的**风格**而不是它的画面：
    · 极饱和的平涂色，几乎没有材质细节（那片子就是这么渲的）
    · 草地是一整块青绿，树是一坨坨的深绿球
    · 主角牛是橙色，成年牛偏土黄，角是灰的，眉毛又粗又黑
低模 + 塑料感是**故意**的 —— 这个场子里的装潢本来就该是廉价周边的样子，
跟屋里那些正经的消防设备形成反差，这正是 FNAF 那味儿的来源。

## 唯一用到真模型的是桌上那只玩偶

`art/lib/model/niulai/niulai-front-reference-v1-v7.glb` 是 Three3D Studio
生成的模型（不是从电影扒的，见 niulai_manifest.json），跟监控画面里那只是
同一个 —— 桌上摆的和摄像头里走的是同一只玩偶，这个呼应值得花这点面数。
调用时有**两个都必须给**的参数，少一个就废：`file=` 和 `drop=`，理由见
`nl_plush` 的注释。
"""

import io
import json
import math
import os

import _lib
import importlib
importlib.reload(_lib)
from _lib import *          # noqa: F403
import _kit
importlib.reload(_kit)
from _kit import *          # noqa: F403

# ============================================================================
#  电影海报 / 剧照（用户令 2026-08-30「海报直接贴牛来海报」「直接 png 贴」）
# ============================================================================
## 墙上那些海报原来是拿色块拼的平涂图，现在**直接贴电影的官方海报和剧照**。
##
## ⚠️ **这批图有版权**（大连境缘文化传媒 / 信雨萌），会被烤进随游戏分发的
## `2d/office/room.png` / `2d/cam/*.png`。跟 `art/lib/texture|model|audio`
## 那套 CC0 素材**不是一回事**，别复用到别的项目。
## 转档脚本 `make_niulai_posters.py`，尺寸/长宽比清单在 png/_posters.json。
POSTER_DIR = os.path.join(LIB, "ref", "niulai", "png")

try:
    _POSTERS = json.load(io.open(os.path.join(POSTER_DIR, "_posters.json"),
                                 encoding="utf-8"))
except Exception:                                  # noqa: BLE001
    _POSTERS = {}


def poster_path(stem):
    return os.path.join(POSTER_DIR, stem + ".png")


def poster_aspect(stem, fallback=0.71):
    """宽/高。**必须按这个等比内接**，不然竖的电影海报被拉成横的剧照框，
    一眼假。查不到就按官方海报那档 0.71 兜底。"""
    return float((_POSTERS.get(stem) or {}).get("aspect", fallback))


MODEL_FOLDER = "niulai"
MODEL_FILE = "niulai-front-reference-v1-v7.glb"

## 那个 glb 里除了牛本体还夹带一颗 2 米的"棱角球"。不扔的话
## import_model 的 target_size 会拿它当最大边归一化，牛被缩到看不见 ——
## 渲出来桌上就是一颗白球（2026-08-30 第一版就是这么翻的车）。
## 三个名字都列上：文件里叫中文名，导入器有时会按 Icosphere/Sphere 重命名。
## 跟 build_beginning_floor.NIULAI_DROP 是同一份，那边的雕像早就踩过。
MODEL_DROP = ("棱角球", "Icosphere", "Sphere")


def nl_mats(M):
    """往材质表里补主题色。**已经有了就不重建** —— 这个函数每间房都会被调，
    重复建同名材质会在 bpy.data 里堆出 mat_nl_hide.001/.002…"""
    if "nl_hide" in M:
        return M
    # 主角牛的橙。饱和度给足 —— 那片子的颜色就是这么冲。
    M["nl_hide"] = mat("mat_nl_hide", (0.620, 0.230, 0.075), rough=0.72)
    M["nl_hide2"] = mat("mat_nl_hide2", (0.360, 0.330, 0.090), rough=0.72)
    M["nl_muzzle"] = mat("mat_nl_muzzle", (0.780, 0.560, 0.520), rough=0.68)
    M["nl_horn"] = mat("mat_nl_horn", (0.300, 0.300, 0.310), rough=0.50)
    M["nl_eye"] = mat("mat_nl_eye", (0.030, 0.028, 0.026), rough=0.35)
    # 草地 / 树 / 天。海报和壁画的三层底色。
    M["nl_grass"] = mat("mat_nl_grass", (0.115, 0.330, 0.150), rough=0.88)
    M["nl_tree"] = mat("mat_nl_tree", (0.055, 0.180, 0.075), rough=0.90)
    M["nl_sky"] = mat("mat_nl_sky", (0.230, 0.420, 0.520), rough=0.92)
    # 远山**不能用树的绿**：第一版拿 nl_tree 画山，结果三坨深绿球顶在地平线上
    # 比前景的牛还抢眼，整张海报看着像一堆西兰花。远处该是发灰发蓝的。
    M["nl_hill"] = mat("mat_nl_hill", (0.175, 0.215, 0.255), rough=0.94)
    M["nl_bark"] = mat("mat_nl_bark", (0.105, 0.075, 0.045), rough=0.92)
    # 海报纸底：米黄，不是纯白 —— 这场子里的东西都该有点年头
    M["nl_paper"] = mat("mat_nl_paper", (0.560, 0.520, 0.440), rough=0.94)
    M["nl_red"] = mat("mat_nl_red", (0.520, 0.090, 0.070), rough=0.70)
    return M


def _rot_xy(rz, dx, dy):
    """把一个局部偏移绕 Z 转 rz 度。

    **这是这个模块最容易错的一步。** 第一版把 `rot` 原样传给每个零件、
    但偏移量还是按世界轴算的 —— 贴后墙（不转）时看不出来，一转 90 度贴侧墙，
    脸转过去了、鼻子和耳朵却还朝着世界 X/Y 偏，整张脸当场散架
    （2026-08-30 办公室左墙那版：两只角只剩一只、眼睛一只埋进墙里）。
    """
    a = math.radians(rz)
    c, s = math.cos(a), math.sin(a)
    return dx * c - dy * s, dx * s + dy * c


# ============================================================================
#  牛头（吉祥物图形）
# ============================================================================
def nl_bull(g, M, loc, rot=(0, 0, 0), s=0.30, name="nlbull", hide="nl_hide",
            depth=0.035):
    """一个卡通牛头，**贴着墙的浮雕**（厚度只有几厘米）。

    坐标系：在**局部**里搭好再整体绕 Z 转。局部朝向是 **-Y**（跟办公室相机
    的视线方向一致，也跟那批 glb 模型自身的朝向一致），右手边是 +X，上是 +Z。
    `rot` 只用绕 Z 那一项（贴哪面墙），另外两项忽略 —— 这套件不做斜贴。

    `s` 是脸的**半宽**（跟 `box()` 的 half-extent 一个约定），所以脸实际
    有 2s 宽。各部件比例按参考图里那只量的：
    脸半宽 1.0 -> 鼻头 0.60、角展 1.15、眼距 0.42、眉毛压在眼睛上方 0.30。
    """
    rz = rot[2]
    out = depth / 2.0          # "往外"一个单位 = 局部 -Y 半个厚度

    def put(kind, nm, dx, dy, dz, mkey, **kw):
        """按局部偏移下件。**旋转和偏移一起转** —— 见 _rot_xy 的说明。

        Blender 的 euler 是 XYZ 序（R = Rz@Ry@Rx），所以把 rz 直接写进
        第三项，等于"先摆好局部姿态、再整体绕 Z 转"，正是要的效果。
        """
        wx, wy = _rot_xy(rz, dx, dy)
        w = (loc[0] + wx, loc[1] + wy, loc[2] + dz)
        if kind == "box":
            return box(nm, kw.pop("size"), loc=w, rot=(0, 0, rz),
                       material=M[mkey], collection=g, **kw)
        if kind == "cyl":
            # 圆柱默认沿 Z；(90,0,rz) = 先扳成沿 -Y，再绕 Z 转
            return cyl(nm, loc=w, rot=(90, 0, rz), material=M[mkey],
                       collection=g, **kw)
        # cone：(0, ry, rz) = 先在局部里往外翘，再绕 Z 转
        return cone(nm, loc=w, rot=(0, kw.pop("ry"), rz), material=M[mkey],
                    collection=g, **kw)

    # 脸：圆角方块。用 box+bevel 而不是球 —— 那片子的头就是方的。
    put("box", name + "_face", 0, 0, 0, hide,
        size=(s, out, s * 0.92), bevel=min(s * 0.26, 0.09))
    # 鼻头：往外顶出小半个厚度，压在脸的下半部
    put("box", name + "_muz", 0, -out * 1.1, -s * 0.38, "nl_muzzle",
        size=(s * 0.52, out * 0.8, s * 0.30), bevel=min(s * 0.16, 0.05))
    for sx in (-1, 1):
        put("cyl", name + "_nos%d" % sx, sx * s * 0.17, -out * 2.2,
            -s * 0.37, "nl_eye", r=s * 0.062, h=depth * 0.5, verts=10)
        put("cyl", name + "_eye%d" % sx, sx * s * 0.42, -out * 1.9,
            s * 0.16, "nl_eye", r=s * 0.115, h=depth * 0.6, verts=14)
        # 粗眉。参考图里那只的眉毛又黑又重，是它最好认的一处 ——
        # 只有眼睛的话就是个通用卡通动物，加上眉毛才是**它**。
        put("box", name + "_brow%d" % sx, sx * s * 0.42, -out * 2.0,
            s * 0.42, "nl_eye",
            size=(s * 0.19, out * 0.5, s * 0.055), bevel=0.0)
        # 角：从头顶两侧往外上方翘。cone 比 cyl 像角。
        put("cone", name + "_horn%d" % sx, sx * s * 0.86, -out * 0.2,
            s * 0.86, "nl_horn",
            r1=s * 0.125, r2=s * 0.015, h=s * 0.52, ry=sx * 46)
        # 耳朵：贴在脸侧，比角低
        put("box", name + "_ear%d" % sx, sx * s * 1.10, 0, s * 0.16, hide,
            size=(s * 0.22, out * 0.9, s * 0.12), bevel=min(s * 0.08, 0.03))


# ============================================================================
#  海报
# ============================================================================
def nl_poster(g, M, loc, w=0.44, h=0.62, rot=(0, 0, 0), name="nlpost",
              kind="bull", frame=True, img=None, value=0.85):
    """墙上一张海报。

    给了 `img` 就**直接贴那张图**（电影的官方海报 / 剧照，见 POSTER_DIR）；
    没给才退回下面那套分层平涂的色块画 —— 那是没有图时的兜底，
    少一张图不该让整间房建不出来。

    `w`/`h` 是**画框的宽高**（不是半尺寸），贴图会按原图长宽比**等比内接**
    到这个框里，所以结果只会比 (w,h) 小、不会更大 ——
    摆位检查是按 (w,h) 过的，内接就不会把已经验过的落位撑破。

    kind（只在没有 img 时有意义）:
      "bull"  上天下地，中间一只牛（主视觉）
      "field" 纯风景：天 + 远山 + 草地 + 一排树
    """
    rz = rot[2]
    t = 0.012
    hw, hh = w / 2.0, h / 2.0

    def layer(nm, dx, dz, sx, sz, mkey, dy):
        wx, wy = _rot_xy(rz, dx, dy)
        box(nm, (sx, t / 2, sz), loc=(loc[0] + wx, loc[1] + wy, loc[2] + dz),
            rot=(0, 0, rz), material=M[mkey], collection=g)

    if img:
        a = poster_aspect(img)
        pw, ph = (w, w / a) if (w / a) <= h else (h * a, h)
        # 背板比画面大一圈，就是画框那道边
        layer(name + "_fr", 0, 0, pw / 2 + 0.016, ph / 2 + 0.016,
              "alu_dark", 0.0)
        # 画面本体：一块 plane，用它自带的 0..1 UV 铺满整张图。
        #
        # **rot 必须是 (90, 0, rz)**：plane 建出来法线朝 +Z，绕 X 转 90 度
        # 把法线扳到 -Y（= 后墙朝屋里），再绕 Z 转 rz 贴到别的墙上。
        # 四面墙都对得上，图也不会镜像 —— euler 是 XYZ 序（R = Rz@Ry@Rx），
        # 先扳后转正是要的顺序。
        wx, wy = _rot_xy(rz, 0.0, -t)
        plane(name + "_img", (pw / 2, ph / 2),
              loc=(loc[0] + wx, loc[1] + wy, loc[2]), rot=(90, 0, rz),
              material=mat_picture("mat_nlp_" + img, poster_path(img),
                                   value=value),
              collection=g)
        return name

    y0 = 0.0
    if frame:
        layer(name + "_fr", 0, 0, hw + 0.018, hh + 0.018, "alu_dark", 0.0)
        y0 = -t
    # 天（上 55%）和地（下 45%）
    hs, hg = h * 0.55, h * 0.45
    layer(name + "_sky", 0, hh - hs / 2, hw, hs / 2, "nl_sky", y0)
    layer(name + "_grd", 0, -hh + hg / 2, hw, hg / 2, "nl_grass", y0)
    # 地平线：天地交界那条线的高度，远山就坐在这儿（只露上半截）
    zh = hh - hs
    y1 = y0 - t * 0.6

    # 远山：**发灰发蓝、压得很扁**。理由见 nl_mats 里 nl_hill 那条注释。
    #
    # `fx` 是**半幅宽的比例**，所以必须乘 `w * 0.5`。只乘 w 的话 fx=0.66
    # 会把山心摆到 0.66w 处 —— 而画面只到 0.5w，三座山直接冲出画框挂在
    # 墙上（2026-08-30 第二版就是这么翻的，下面那排树一直是对的，因为它
    # 从头到尾都带着这个 0.5）。半径同理，得留够余量别顶到边。
    for i, (fx, fr, fz) in enumerate([(-0.58, 0.24, 0.00),
                                      (0.00, 0.26, 0.02),
                                      (0.58, 0.21, -0.01)]):
        wx, wy = _rot_xy(rz, w * fx * 0.5, y1)
        sphere(name + "_hill%d" % i, r=w * fr * 0.5,
               loc=(loc[0] + wx, loc[1] + wy, loc[2] + zh + h * fz),
               material=M["nl_hill"], collection=g,
               segments=16, rings=9, scale=(1.0, 1.0, 0.55))

    if kind == "bull":
        # 主视觉：牛压在草地上、盖住远山。第一版把牛画得小又摆在山后面，
        # 结果整张海报只看得见三坨绿球（见 nl_hill 注释）。
        #
        # **必须把它往画面外挪一个 y1**：nl_bull 收的是世界坐标，直接传 loc
        # 的话牛心正好落在底板上，脸的前半截（只有 depth/2 = 10mm）比
        # 已经往外挪了 18mm 的天地色块还靠后 —— 整只牛被自己的海报盖住。
        # 牛心压在**地平线**上（zh），头露在天上、身子落在草里 —— 这是
        # 那种主视觉海报的常规构图。第三版摆在 -0.13h、只有 0.21w 大，
        # 上面 55% 全是空天，整张海报看着没主角。
        bx, by = _rot_xy(rz, 0.0, y1)
        nl_bull(g, M, (loc[0] + bx, loc[1] + by, loc[2] + zh), rot=rot,
                s=w * 0.28, name=name + "_b", depth=0.020)
    else:
        # 一排树：**有树干**。光是球会读成灌木/西兰花，加一截深色的干才是树。
        for i in range(5):
            fx = -0.74 + i * 0.37
            fh = 0.11 + (i % 3) * 0.022
            wx, wy = _rot_xy(rz, w * fx * 0.5, y1)
            bx, bz = loc[0] + wx, loc[2] + zh - h * 0.06
            box(name + "_trk%d" % i, (w * 0.014, t / 2, h * fh * 0.30),
                loc=(bx, loc[1] + wy, bz), rot=(0, 0, rz),
                material=M["nl_bark"], collection=g)
            sphere(name + "_tr%d" % i, r=w * fh * 0.80,
                   loc=(bx, loc[1] + wy - t * 0.4, bz + h * fh * 0.34),
                   material=M["nl_tree"], collection=g,
                   segments=13, rings=8, scale=(1.0, 1.0, 0.85))
    return name


# ============================================================================
#  三角旗
# ============================================================================
def nl_bunting(g, M, x0, x1, y, z, n=9, rot=(0, 0, 0), name="nlflag",
               sag=0.10, axis="x", size=0.055):
    """一串三角小旗。挂在墙上或者横跨天花板下面。

    **旗子是 cone 压扁做的**，不是三棱柱 —— cone 的 r2=0 天然就是个尖，
    比自己拼三角形省事，压扁之后正面看就是三角旗。

    `size` 是旗子的半宽。**大房间要调大**：办公室那种 6 米的屋子 0.055 正好，
    照搬到 13 米的报告厅就只剩几个像素的小点了。

    绳子是**必须有的**。第一版只摆旗不连绳，渲出来一排三角形悬在半空，
    一眼看出是假的 —— 相邻两面之间拉一根细杆，整串才成立。
    """
    keys = ["nl_hide", "nl_grass", "nl_paper", "nl_red", "nl_sky"]
    h = size * 1.8
    pts = []
    for i in range(n):
        f = i / float(max(1, n - 1))
        u = x0 + (x1 - x0) * f
        # 抛物线下垂：两端高、中间低
        dz = -sag * 4.0 * f * (1.0 - f)
        loc = (u, y, z + dz) if axis == "x" else (y, u, z + dz)
        cone(name + "%d" % i, r1=size, r2=0.0, h=h,
             loc=loc, rot=(180 + rot[0], rot[1], rot[2]),
             material=M[keys[i % len(keys)]], collection=g)
        pts.append((loc[0], loc[1], loc[2] + h / 2))     # 挂点 = 旗子顶边
    # 绳：相邻挂点之间一根细杆，绕着跨度那一轴转到位
    t = max(0.004, size * 0.08)
    for i in range(n - 1):
        a, b = pts[i], pts[i + 1]
        mid = tuple((a[k] + b[k]) / 2.0 for k in range(3))
        dz = b[2] - a[2]
        if axis == "x":
            du = b[0] - a[0]
            L = math.hypot(du, dz)
            # 绕 Y 转 θ 把 +X 转到 (cosθ, 0, -sinθ)，要对上 (du, 0, dz)/L
            box(name + "_c%d" % i, (L / 2, t, t), loc=mid,
                rot=(0, -math.degrees(math.atan2(dz, du)), 0),
                material=M["nl_horn"], collection=g)
        else:
            du = b[1] - a[1]
            L = math.hypot(du, dz)
            # 绕 X 转 θ 把 +Y 转到 (0, cosθ, sinθ)
            box(name + "_c%d" % i, (t, L / 2, t), loc=mid,
                rot=(math.degrees(math.atan2(dz, du)), 0, 0),
                material=M["nl_horn"], collection=g)


# ============================================================================
#  立牌 / 玩偶
# ============================================================================
def nl_standee(g, M, loc, rot=(0, 0, 0), h=1.30, name="nlstand",
               hide="nl_hide"):
    """落地纸板立牌：一块板 + 板上一个牛头 + 后面一根斜撑。

    `loc` 是**脚底**（板子从地上往上长），跟 import_model 一个约定。
    """
    rz = rot[2]
    w = h * 0.42
    box(name + "_bd", (w / 2, 0.008, h / 2),
        loc=(loc[0], loc[1], loc[2] + h / 2),
        rot=(0, 0, rz), material=M["nl_paper"], collection=g)
    # 同样要往板子正面挪，否则牛头跟板面齐平、等于没有（见 nl_poster）
    fx, fy = _rot_xy(rz, 0.0, -0.010)
    nl_bull(g, M, (loc[0] + fx, loc[1] + fy, loc[2] + h * 0.66), rot=rot,
            s=w * 0.30, name=name + "_b", depth=0.016)
    # 斜撑在板子**背面**（局部 +Y），所以偏移也得跟着转。
    #
    # 高度 0.313 不是随手写的：撑杆半长 0.34h 斜了 24 度，竖直方向的半高是
    # 0.34h·cos24 + 0.006·sin24 = 0.313h，中心就得抬到这个数，脚才正好落地。
    # 写 0.30h 的话下端扎进地板约 2 厘米（h=1.5 时 19mm）。
    lx, ly = _rot_xy(rz, 0.0, 0.10)
    box(name + "_leg", (w * 0.10, 0.006, h * 0.34),
        loc=(loc[0] + lx, loc[1] + ly, loc[2] + h * 0.313),
        rot=(24, 0, rz), material=M["nl_paper"], collection=g)


def nl_plush(g, loc, rot=(0, 0, 0), size=0.26, name="nl_plush"):
    """桌上那只牛来玩偶 —— **导真模型**，跟监控画面里走动的是同一只。

    三个参数一个都不能省：

    · `file=` —— niulai/ 目录里放了 5 个 glb，不点名会按字母序抓到 cow-mother。
    · `drop=` —— 那个 glb 夹带一颗 2 米的棱角球，不扔的话 `target_size`
      会拿它当最大边归一化，牛被缩到看不见，桌上只剩一颗白球。
    · `target_size` —— 模型是按真牛的尺度做的（一米多），直接摆上桌会顶穿
      天花板。0.26 米差不多是一个抱枕大小的桌面摆件。

    朝向：这批模型自身朝 **-Y**，而办公室相机在 y=-1.2 往 +Y 看，
    所以 rz≈0 就是正对玩家，只要微调一点别像证件照那样正对
    （build_beginning_floor.statue 那边验过同一件事）。
    """
    return import_model(MODEL_FOLDER, loc=loc, rot=rot, collection=g,
                        name=name, target_size=size, file=MODEL_FILE,
                        drop=MODEL_DROP, verbose=False)


# ============================================================================
#  各监控房间的摆位表
# ============================================================================
## 贴墙的东西朝哪边，只有四个答案（浮雕/海报自身朝局部 -Y）：
##     后墙 (+Y, 面朝 -Y) -> 0      前墙 (-Y, 面朝 +Y) -> 180
##     左墙 (-X, 面朝 +X) -> 90     右墙 (+X, 面朝 -X) -> -90
## 写死成常量，省得每次现推 —— 办公室那面左墙第一版就是把 90 写成了 -90，
## 整张脸冲着墙外，屋里只看得到后脑勺。
BACK, FRONT, LEFT, RIGHT = 0, 180, 90, -90


## 一间房的装潢清单。每条是 (做什么, 参数)，`s` 那两组镜像房间用 lambda
## 现算 —— 西/东走廊、西/东楼梯厅是同一个 builder 传 s=±1 建出来的，
## 坐标必须跟着镜像，写死会把东边那两间的东西摆到墙里去。
##
## 摆位的两条硬规矩（**违反了会真的影响玩法，不是美术洁癖**）：
##   1) 躲开角色槽位。build_char.py 拿同一个场景把玩偶摆进去渲，
##      装潢挡在槽位前面 = 玩具在监控里被一张海报盖住。
##      加完必须跑 _slotguard.py 对一遍，见 build_cam.py 里那段说明。
##   2) 躲开镜头近场。clearance() 会在 0.60 米内报警，但 1 米出头的东西
##      虽然不报警也会糊在画面角上 —— 尽量放到 2 米开外。
##
## 每间房**最多三件**。这是值班室不是庙会，密了就假。
DRESS = {
    # 报告厅：舞台上方一串旗 + 幕布左边一张海报 + 台上一个立牌
    "cam01_stage": [
        ("bunting", dict(x0=-4.4, x1=4.4, y=4.60, z=3.70, n=15, sag=0.16,
                         size=0.105)),
        ("poster", dict(loc=(-4.30, 6.36, 2.20), w=0.72, h=1.00, rot=BACK,
                        img="still_maoyan_01")),
        ("standee", dict(loc=(-3.90, 5.40, 0.44), h=1.45, rot=-24)),
    ],
    # 食堂：后墙两张海报 + 一串旗；立牌摆在落地窗那侧的空地上
    "cam02_dining": [
        ("bunting", dict(x0=-1.6, x1=4.8, y=5.35, z=3.00, n=13, sag=0.13,
                         size=0.085)),
        ("poster", dict(loc=(0.40, 5.42, 2.20), w=0.62, h=0.86, rot=BACK,
                        img="still_maoyan_02")),
        ("poster", dict(loc=(3.20, 5.42, 2.20), w=0.80, h=0.44, rot=BACK,
                        img="still_douban_01")),
        ("standee", dict(loc=(6.00, 4.20, 0.0), h=1.50, rot=-38)),
    ],
    # 活动室：白板右边被吸音毡占满了，海报只能挂后墙最左那段
    "cam03_party": [
        ("bunting", dict(x0=-4.2, x1=3.6, y=4.30, z=2.90, n=14, sag=0.12,
                         size=0.080)),
        ("poster", dict(loc=(-3.90, 4.36, 2.00), w=0.60, h=0.84, rot=BACK,
                        img="still_maoyan_03")),
        ("standee", dict(loc=(-3.60, 2.20, 0.0), h=1.35, rot=36)),
    ],
    # 后台：这儿是**存玩偶的地方**，所以给一张海报 + 侧墙一个浮雕，不挂旗
    "cam04_backstage": [
        ("poster", dict(loc=(-0.80, 2.92, 2.30), w=0.62, h=0.50, rot=BACK,
                        img="still_douban_06")),
        ("bull", dict(loc=(3.48, -0.80, 2.30), s=0.24, rot=RIGHT)),
    ],
    # 后厨：只给一个小浮雕。厨房挂旗子和海报不合适（也不卫生）
    "cam05_kitchen": [
        ("bull", dict(loc=(1.40, 3.22, 2.20), s=0.19, rot=BACK, depth=0.026)),
    ],
    # 走廊（东/西镜像）：三道横跨过道的三角旗，纵深全靠它撑；
    # 木饰面那侧两张海报。玻璃那侧不挂 —— 挂上去会挡住路灯的进光。
    "_corridor": [
        ("bunting", dict(x0=-1.55, x1=1.55, y=1.00, z=2.84, n=7, sag=0.11, size=0.070,
                         name="nlfa")),
        ("bunting", dict(x0=-1.55, x1=1.55, y=4.50, z=2.84, n=7, sag=0.11, size=0.070,
                         name="nlfb")),
        ("bunting", dict(x0=-1.55, x1=1.55, y=8.00, z=2.84, n=7, sag=0.11, size=0.070,
                         name="nlfc")),
        ("poster_s", dict(x=-1.72, y=-4.40, z=1.85, w=0.66, h=0.56)),
        ("poster_s", dict(x=-1.72, y=3.90, z=1.85, w=0.66, h=0.56)),
    ],
    # 楼梯厅（东/西镜像）：层高 4.6，横跨一串旗最见效；
    # 木饰面墙一张海报，靠窗那侧一个立牌
    "_stair_lobby": [
        ("bunting_s", dict(x0=-3.60, x1=3.60, y=-1.40, z=3.60, n=11,
                           sag=0.18, size=0.095)),
        ("poster_s", dict(x=-3.88, y=-1.00, z=1.90, w=0.68, h=0.60)),
        ("standee_s", dict(x=2.60, y=-0.40, z=0.0, h=1.40, rot=28)),
    ],
    # 储藏室：货架挤满了，只有后墙和右墙上半截是空的
    "cam10_storage": [
        ("poster", dict(loc=(0.80, 4.42, 2.45), w=0.72, h=0.50, rot=BACK,
                        img="still_douban_17")),
        ("bull", dict(loc=(3.72, 3.40, 2.60), s=0.22, rot=RIGHT)),
    ],
    # 电竞房：大屏和吸音毡占了后墙中段，海报只能分到两头
    "cam11_arcade": [
        ("bunting", dict(x0=-4.6, x1=4.6, y=0.00, z=2.90, n=15, sag=0.14,
                         size=0.085)),
        ("poster", dict(loc=(3.40, 4.16, 2.10), w=0.66, h=0.58, rot=BACK,
                        img="still_douban_13")),
        ("poster", dict(loc=(-4.10, 4.16, 2.10), w=0.66, h=0.58, rot=BACK,
                        img="still_douban_12")),
        ("standee", dict(loc=(4.20, 0.60, 0.0), h=1.40, rot=-46)),
    ],
}

## 东/西那四间共用一份摆位表，但**海报不能共用同一张图** ——
## 用户令：尽可能不重样。这里按房间名把图按顺序发下去，
## dress() 用它覆盖表里 poster/poster_s 条目的 img。
IMG_BY_ROOM = {
    "cam06_west_hall":   ["still_douban_11", "still_douban_02"],
    "cam08_east_hall":   ["still_douban_03", "still_douban_14"],
    "cam07_west_corner": ["still_douban_04"],
    "cam09_east_corner": ["still_douban_09"],
}

## 两组镜像房间用的是同一个 builder，装潢表也共用一份。
ALIAS = {
    "cam06_west_hall": "_corridor",
    "cam08_east_hall": "_corridor",
    "cam07_west_corner": "_stair_lobby",
    "cam09_east_corner": "_stair_lobby",
}


def dress(name, g, M, s=1.0, **_kw):
    """给一间监控房间挂上牛来主题装潢。表里没有这间房就什么都不做。

    带 `_s` 后缀的条目会跟着 `s` 镜像（东西两侧那四间房）。**镜像不只是
    翻 x**：贴墙的东西还得把朝向一起翻过来，否则东边那两间的海报会
    脸冲着墙里。所以 rot 也乘 s。
    """
    key = ALIAS.get(name, name)
    items = DRESS.get(key)
    if not items:
        return
    nl_mats(M)
    imgs = list(IMG_BY_ROOM.get(name, []))
    n_post = 0
    for i, (kind, a) in enumerate(items):
        a = dict(a)
        nm = a.pop("name", None) or "nl_%s%d" % (kind.replace("_s", ""), i)
        if kind in ("poster", "poster_s"):
            # 镜像房间的图不写在表里（表是两间共用的），按房间现发
            if n_post < len(imgs):
                a["img"] = imgs[n_post]
            n_post += 1
        if kind == "poster":
            nl_poster(g, M, a.pop("loc"), rot=(0, 0, a.pop("rot", BACK)),
                      name=nm, **a)
        elif kind == "poster_s":
            # 镜像：x 翻边，朝向从"左墙"翻成"右墙"
            nl_poster(g, M, (s * a.pop("x"), a.pop("y"), a.pop("z")),
                      rot=(0, 0, s * LEFT), name=nm, **a)
        elif kind == "bull":
            nl_bull(g, M, a.pop("loc"), rot=(0, 0, a.pop("rot", BACK)),
                    name=nm, **a)
        elif kind == "bunting":
            nl_bunting(g, M, name=nm, **a)
        elif kind == "bunting_s":
            nl_bunting(g, M, x0=s * a.pop("x0"), x1=s * a.pop("x1"),
                       name=nm, **a)
        elif kind == "standee":
            nl_standee(g, M, a.pop("loc"), rot=(0, 0, a.pop("rot", 0)),
                       name=nm, **a)
        elif kind == "standee_s":
            nl_standee(g, M, (s * a.pop("x"), a.pop("y"), a.pop("z")),
                       rot=(0, 0, s * a.pop("rot", 0)), name=nm, **a)
