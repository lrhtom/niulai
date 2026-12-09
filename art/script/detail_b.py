"""detail_b.py —— 细节层：cam03 学生活动室 / cam11 电竞休闲房 / cam04 后台器材间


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

    D:/blender.exe -b --python art/script/_slotguard.py -- b cam03_party cam11_arcade cam04_backstage
    python art/script/_slotguard.py baseline b

判据是「没有哪个槽位比 baseline 更糟」。

## 「不要全是方块」

2026-08-29 用户追加令。凡是库里有像样模型的，一律用模型
（art/render/_lib/_sheet_*.png 是联系表，_dims.json 是原始米数）：

    抱枕 throw_pillows_01 / 飞镖靶 dartboard / 挂钟 wall_clock /
    火警按钮 fire_alarm / 探头 security_camera_01 / 象棋 chess_set /
    手柄 gamepad / 主机 gaming_console / 伸缩梯 ladder_sectioned_01 /
    工具箱 metal_toolbox / 扫帚 plastic_broom / 簸箕 dustpan /
    手推车 hand_truck / 周转箱 plastic_crate_02,03 / 收纳箱 plastic_container /
    急救箱 medical_box / 写字板 clipboard / 清洁剂 multi_cleaner_bottle

`import_model(..., target_size=<米>)` 一律给 —— 库里有资产是按十几倍尺寸传的
（steel_frame_shelves_01 进场 21 米）。**库里混着不少 vintage 货**
（classic_laptop 是 90 年代笔电、boombox、metal_trash_can、sofa_02/03、
metal_stool_01/02、alarm_clock_01、television_02），跟「夜里的新式大学」
不搭，一件没用。

自己建的那几件也按「剪影不能是矩形」来做：键盘做成底盘 + 五排下沉键排、
鼠标是压扁的椭球不是圆角方块、耳机是环 + 两个耳罩。

## 这三间屋子的取景事实（量出来的，不是猜的）

用 _lib.project_px 把候选点投到 1280x720 上量过一遍，结论决定了下面所有
东西往哪摆 —— **画外圈 20% 会被 post_cam.py 的桶形畸变 + 暗角吃掉**，
所以只往 px 256..1024 / 144..576 这个中心框里塞东西：

  cam03  相机 (4.6,-4.2,3.0) → (-1.6,2.2,1.0)。后墙 y=4.5 从 x=-5 到 x≈4
         整条都在画面里，且**画面正中就是后墙左半边**（(-2.5,4.48,1.0)
         落在 px 696,332）。所以告示板/飞镖靶/海报全塞在那一段。~60 px/米。
  cam11  相机 (-4.9,-3.9,2.95) → (1.8,2.4,1.0)。机位那一排从 px 240 排到
         700，投影墙 (0,4.1,2.55) 在 px 463,254。左侧木墙 x=-5.17 整面
         **在画面外**（px<0），别往那儿放东西。机位处 ~63..116 px/米。
  cam04  相机 (-3.1,-2.7,3.05) → (2.0,2.0,0.9)，vignette 0.52 最重。
         后墙 y=3.0 只有 x>-1.3 那截在框里（x=-2.0 已经在 px 162）。
         天花板因为只比相机高 0.35 米，全部挤在 py 95..152 那条缝里 ——
         **cam04 的吸顶件基本白做**，只留红色待机点当针尖用。~109 px/米。

## 几何粗细的下限

1280x720 上比 3~4 像素还细的东西会被抗锯齿糊成脏痕。换算成米：
cam03 后墙 ≈ 0.06 米，cam11 近处机位 ≈ 0.03 米，cam04 后墙 ≈ 0.035 米。
所以这里**没有** 5 毫米的吊线、没有白板笔（16 毫米 = 1 像素）——
笔槽里只放看得见的板擦。缆线一律 r≥0.016。

## 随机性

一个 random() 都没有。所有摆歪的角度都是写死的元组（椅子朝向、
键盘/鼠标的偏转、抱枕角度），要「随机」的两处走 _kit 自带的固定种子
（notice_board(seed=)、paper_scatter(seed=)）。渲染必须可复现 ——
build_char.py 会拿同一份脚本重建这三个场景再把角色摆进去，两边的
杂物位置对不上就露馅。
"""

import math

import _kit
import _lib
from _kit import *          # noqa: F403


# ================================================================ 私有材质
def _mat_streak(name, base, streak, rough=0.34, sx=0.12, sz=3.0, scale=4.0):
    """横向拉长的噪声 —— 用来做「擦不干净的白板」。

    各向同性噪声只会让白板看起来均匀脏了一层灰；要的是**横条**，
    因为人擦白板是横着抹的。所以 Mapping 在 X 上压扁、Z 上拉长。
    条纹别做太细：3.0 的 Z 频率对应 ~8 厘米一条，在 cam03 那个距离
    上是 7 像素，再细就会被抗锯齿糊回均匀灰。

    第一版 sx=0.35 + 明暗差 0.24，渲出来是一片水波纹，整块板像在放录像 ——
    白板本来 rough=0.12/spec=0.8 已经很亮，再加高反差纹理就变屏幕了。
    现在把横向拉到 2 米一个起伏、明暗差压到 0.09、粗糙度调到比白板本体
    更哑，读起来才是「被抹过很多遍」而不是「正在显示雪花」。
    """
    if name in bpy.data.materials:
        return bpy.data.materials[name]
    m = mat(name, base=base, rough=rough, spec=0.7)
    nt, b = m.node_tree, bsdf_of(m)
    tc = nt.nodes.new("ShaderNodeTexCoord"); tc.location = (-900, 0)
    mp = nt.nodes.new("ShaderNodeMapping"); mp.location = (-720, 0)
    mp.inputs["Scale"].default_value = (sx, 1.0, sz)
    nt.links.new(tc.outputs["Object"], mp.inputs["Vector"])
    nz = nt.nodes.new("ShaderNodeTexNoise"); nz.location = (-540, 0)
    nz.inputs["Scale"].default_value = scale
    _kit._sockset(nz, "Detail", 4.0)
    nt.links.new(mp.outputs["Vector"], nz.inputs["Vector"])
    rr = nt.nodes.new("ShaderNodeMapRange"); rr.location = (-360, 0)
    rr.inputs["From Min"].default_value = 0.42
    rr.inputs["From Max"].default_value = 0.60
    rr.clamp = True
    nt.links.new(nz.outputs["Fac"], rr.inputs["Value"])
    mx = nt.nodes.new("ShaderNodeMix"); mx.data_type = "RGBA"
    mx.location = (-180, 0)
    mx.inputs[6].default_value = (base[0], base[1], base[2], 1.0)
    mx.inputs[7].default_value = (streak[0], streak[1], streak[2], 1.0)
    nt.links.new(rr.outputs["Result"], mx.inputs[0])
    nt.links.new(mx.outputs[2], b.inputs["Base Color"])
    return m


def _mats():
    """本文件额外要的小材质。mat() 按名字缓存，重复调用不重建。
    一律不发光 —— 这三间屋的亮度关系是 build_cam 定死的，细节层不许动。"""
    E = {}
    E["ceramic"] = mat("db_ceramic", (0.520, 0.530, 0.535), rough=0.16, spec=0.7)
    E["mug2"] = mat("db_mug2", (0.290, 0.115, 0.085), rough=0.20, spec=0.6)
    E["card"] = mat("db_card", (0.330, 0.242, 0.145), rough=0.93)
    E["denim"] = mat("db_denim", (0.080, 0.100, 0.145), rough=0.90)
    # 地毯用程序化噪声而不是纯色：纯色那版渲出来是地上贴了块灰蓝色板子，
    # 有 7 厘米左右的起伏才像织物（7 厘米在这个距离上正好 7 像素）
    E["rug"] = _lib.mat_noise("db_rug", base=(0.185, 0.165, 0.145), rough=0.96,
                              scale=14.0, detail=5.0, contrast=0.22)
    E["rug_edge"] = mat("db_rug_edge", (0.112, 0.100, 0.090), rough=0.96)
    E["cable"] = mat("db_cable", (0.028, 0.029, 0.031), rough=0.78)
    # 键帽/鼠标/鼠标垫必须比桌面亮**很多**：机位桌面是 M["black"] (0.02)，
    # 第一版键帽 0.098、垫子用 plastic_d (0.052)，渲出来整片糊成一块黑板。
    E["keycap"] = mat("db_keycap", (0.305, 0.312, 0.330), rough=0.58)
    E["mouse"] = mat("db_mouse", (0.245, 0.252, 0.268), rough=0.42, spec=0.5)
    E["pad"] = mat("db_pad", (0.108, 0.114, 0.126), rough=0.90)
    E["ghost"] = _mat_streak("db_wb_ghost", (0.690, 0.694, 0.702),
                             (0.598, 0.604, 0.616))
    return E


# ================================================================ 私有构件
def _cable(g, mt, pts, r=0.018, name="cab", verts=8):
    """按折线画一根缆。拐点补个小球当接头，不然两段圆柱之间会露出切口。
    r 别低于 0.016 —— 再细在 1280x720 上就只剩一条脏痕了。"""
    for i in range(len(pts) - 1):
        rot, L = _kit._aim(pts[i], pts[i + 1])
        if L < 1e-4:
            continue
        mid = tuple((pts[i][k] + pts[i + 1][k]) / 2.0 for k in range(3))
        cyl("%s%d" % (name, i), r=r, h=L, loc=mid, rot=rot, material=mt,
            collection=g, verts=verts)
        if i:
            sphere("%s%dj" % (name, i), r=r, loc=pts[i], material=mt,
                   collection=g, segments=8, rings=5)


def _coil(g, M, mt, loc, R=0.16, r=0.032, name="coil", hook=True):
    """挂在墙钩上缠好的线圈 —— 后台器材间最像「有人在这儿干活」的一件东西，
    而且 0.4 米直径在 cam04 那个距离上有 40 多像素，是少数看得清的细节。"""
    torus(name, R=R, r=r, loc=loc, rot=(90, 0, 0), material=mt, collection=g)
    if hook:
        box(name + "_hk", (0.012, 0.030, 0.012),
            loc=(loc[0], loc[1] + 0.03, loc[2] + R + r * 0.4),
            material=M["steel"], collection=g)


def _mug(g, mt, loc, r=0.040, h=0.095, name="mug"):
    cyl(name, r=r, h=h, loc=(loc[0], loc[1], loc[2] + h / 2), material=mt,
        collection=g, verts=14)


def _takeaway(g, E, loc, rot=0.0, w=0.085, d=0.065, h=0.032, ajar=0.0,
              name="tw"):
    """外卖盒。ajar>0 = 盖子歪着盖 —— 「吃了一半没收拾」比整整齐齐更像人。"""
    x, y, z = loc
    box(name, (w, d, h), loc=(x, y, z + h), rot=(0, 0, rot),
        material=E["card"], collection=g, bevel=0.006)
    box(name + "_ld", (w * 1.05, d * 1.05, 0.007),
        loc=(x + ajar * 0.5, y + ajar * 0.3, z + h * 2 + 0.008),
        rot=(0, ajar * 26, rot + ajar * 12), material=E["card"], collection=g)


def _drape(g, mt, loc, rot=0.0, name="coat"):
    """搭在沙发背上的外套：一块跨过靠背顶、一块袖子垂在前面。
    两块错开 + 都带大倒角，剪影才不是一个方块。"""
    x, y, z = loc
    box(name, (0.155, 0.075, 0.175), loc=(x, y, z), rot=(0, 0, rot),
        material=mt, collection=g, bevel=0.055)
    box(name + "_sl", (0.052, 0.042, 0.135),
        loc=(x - 0.085, y - 0.085, z - 0.165), rot=(9, 0, rot - 12),
        material=mt, collection=g, bevel=0.034)


def _backpack(g, M, mt, loc, rot=0.0, name="bag"):
    """地上的书包：主袋 + 前袋 + 一条歪出去的肩带。
    上面那个提手环只有 2 厘米粗 = 2 像素，不做。"""
    x, y = loc[0], loc[1]
    box(name, (0.145, 0.105, 0.195), loc=(x, y, 0.195), rot=(4, 0, rot),
        material=mt, collection=g, bevel=0.062)
    box(name + "_pk", (0.098, 0.042, 0.088),
        loc=_kit._wall((x, y, 0.16), (0, 0, rot), 0.0, out=0.115),
        rot=(4, 0, rot), material=mt, collection=g, bevel=0.034)
    box(name + "_st", (0.032, 0.030, 0.115),
        loc=_kit._wall((x, y, 0.34), (0, 0, rot), -0.075, out=-0.095),
        rot=(-16, 0, rot), material=M["black"], collection=g, bevel=0.014)


def _rug(g, E, center, w, d, name="rug"):
    """地毯。**厚度 1 厘米、贴着地** —— 抬高一点点在 CCTV 图上就会飘起来。
    _slotguard 从脚面 8 厘米才开始算占位，所以地毯不会误伤角色槽位。"""
    x, y = center
    box(name + "_e", (w / 2, d / 2, 0.004), loc=(x, y, 0.004),
        material=E["rug_edge"], collection=g)
    box(name, (w / 2 - 0.075, d / 2 - 0.075, 0.005), loc=(x, y, 0.007),
        material=E["rug"], collection=g)


def _sheet(g, M, loc, tilt=0.0, w=0.105, h=0.148, key="paper", name="sht"):
    """磁铁吸在白板上的一张纸（w/h 是半尺寸，默认 A4）。"""
    box(name, (w, 0.0015, h), loc=loc, rot=(0, tilt, 0), material=M[key],
        collection=g)


def _keyboard(g, M, E, loc, rot=0.0, name="kb"):
    """键盘。整块黑板子在 CCTV 上就是个长方形，所以做成「底盘 + 五排下沉
    的键排」—— 排缝会吃到灯带的光，剪影才不是一个矩形。前低后高 3 度。"""
    x, y, z = loc
    box(name, (0.215, 0.070, 0.010), loc=(x, y, z + 0.010), rot=(-3, 0, rot),
        material=M["black"], collection=g, bevel=0.005)
    for i in range(5):
        dv = -0.046 + i * 0.023
        du, dvv = _kit._rot2(0.0, dv, rot)
        box("%s_r%d" % (name, i), (0.196 if i else 0.152, 0.0092, 0.005),
            loc=(x + du, y + dvv, z + 0.0235 + dv * 0.052),
            rot=(-3, 0, rot), material=E["keycap"], collection=g, bevel=0.002)


def _mouse(g, E, loc, rot=0.0, name="ms"):
    """鼠标 = 压扁的椭球。圆角方块在这个尺寸上还是方块。"""
    sphere(name, r=0.058, loc=(loc[0], loc[1], loc[2] + 0.021),
           rot=(0, 0, rot), scale=(0.58, 1.0, 0.36), material=E["mouse"],
           collection=g, segments=16, rings=8)


def _mousepad(g, E, loc, w=0.24, d=0.19, rot=0.0, name="mp"):
    box(name, (w, d, 0.0022), loc=(loc[0], loc[1], loc[2] + 0.0022),
        rot=(0, 0, rot), material=E["pad"], collection=g)


def _tower(g, M, E, loc, rot=0.0, name="pc"):
    """桌子底下的主机。gdesk 是块悬空的台面，底下那片黑洞什么都没有 ——
    一台 0.45 米高的主机既把台面「架」到了地上，也是电竞房该有的东西。
    前面板比箱体凸出 1 厘米、侧面开个深色窗，剪影才不是一个立方体。"""
    x, y, z = loc
    box(name, (0.105, 0.220, 0.225), loc=(x, y, z + 0.225), rot=(0, 0, rot),
        material=M["black"], collection=g, bevel=0.010)
    box(name + "_fp", (0.098, 0.012, 0.212),
        loc=_kit._wall((x, y, z + 0.225), (0, 0, rot), 0.0, out=0.226),
        rot=(0, 0, rot), material=M["alu_dark"], collection=g, bevel=0.008)
    box(name + "_win", (0.006, 0.150, 0.150),
        loc=_kit._wall((x, y, z + 0.235), (0, 0, rot), 0.108, out=0.02),
        rot=(0, 0, rot), material=M["glass_dark"], collection=g)
    box(name + "_led", (0.005, 0.005, 0.004),
        loc=_kit._wall((x, y, z + 0.395), (0, 0, rot), 0.0, out=0.236),
        rot=(0, 0, rot), material=M["led_grn"], collection=g)


def _headset(g, M, loc, rot=0.0, name="hs"):
    """立在桌上的耳机：头梁一个环 + 两个耳罩，0.17 米宽，够看。"""
    x, y, z = loc
    torus(name, R=0.082, r=0.019, loc=(x, y, z + 0.145), rot=(90, 0, rot),
          material=M["black"], collection=g)
    for s in (-1, 1):
        du, dv = _kit._rot2(s * 0.082, 0.0, rot)
        cyl(name + "_c%d" % s, r=0.046, h=0.036, loc=(x + du, y + dv, z + 0.046),
            rot=(0, 90, rot), material=M["plastic_d"], collection=g, verts=14)


def _can(g, mt, loc, r=0.033, h=0.135, lying=False, rot=0.0, name="can"):
    if lying:
        cyl(name, r=r, h=h, loc=(loc[0], loc[1], loc[2] + r),
            rot=(0, 90, rot), material=mt, collection=g, verts=14)
    else:
        cyl(name, r=r, h=h, loc=(loc[0], loc[1], loc[2] + h / 2),
            material=mt, collection=g, verts=14)


def _speaker(g, M, loc, rot=(0, 0, 0), w=0.13, d=0.11, h=0.30, name="spk"):
    """投影墙两侧的壁挂音箱：箱体 + 穿孔网罩，网罩比箱体小一圈留出边。"""
    box(name, (w, d, h), loc=loc, rot=rot, material=M["black"], collection=g,
        bevel=0.014)
    box(name + "_f", (w - 0.022, 0.008, h - 0.030),
        loc=_kit._wall(loc, rot, 0.0, out=d), rot=rot, material=M["perf"],
        collection=g)


def _tripod(g, M, x, y_foot, y_wall, h=1.60, name="trip"):
    """折起来靠墙的灯架/三脚架。腿 4 厘米粗，在 cam04 的距离上 ≈ 4 像素，
    刚够；再细就糊了。"""
    for k, du in enumerate((-0.036, 0.0, 0.036)):
        p0 = (x + du, y_foot, 0.02)
        p1 = (x + du * 0.45, y_wall, h)
        rot, L = _kit._aim(p0, p1)
        mid = tuple((p0[i] + p1[i]) / 2.0 for i in range(3))
        cyl("%s_l%d" % (name, k), r=0.020, h=L, loc=mid, rot=rot,
            material=M["alu_dark"], collection=g, verts=8)
    box(name + "_hd", (0.058, 0.050, 0.072),
        loc=(x, y_wall - 0.03, h + 0.06), rot=(14, 0, 0), material=M["black"],
        collection=g, bevel=0.014)


def _tape_roll(g, mt, loc, R=0.048, r=0.023, name="tape"):
    torus(name, R=R, r=r, loc=(loc[0], loc[1], loc[2] + r), material=mt,
          collection=g)


def _case(g, M, loc, s=(0.30, 0.20, 0.14), rot=0.0, name="case"):
    """小航空箱 / 话筒箱：黑箱体 + 铝包边，跟 build_cam 里那堆大箱同款。"""
    x, y, z = loc
    box(name, s, loc=(x, y, z + s[2]), rot=(0, 0, rot), material=M["black"],
        collection=g, bevel=0.016)
    box(name + "_bd", (s[0] * 1.03, s[1] * 1.03, 0.016),
        loc=(x, y, z + s[2] * 2), rot=(0, 0, rot), material=M["alu"],
        collection=g)


def _spin_chairs(prefix_seat, prefix_back, angles, pivot_y, back_dy):
    """把 build_cam 已经建好的一排转椅各转各的角度。

    这不算改布局 —— 椅子还在原来那个柱脚上，只是不再全部朝同一个方向。
    「五张转椅严丝合缝地正对屏幕」是那张图最假的地方。
    座面本来就以柱脚为中心，直接转；靠背偏心 back_dy，得绕柱脚转过去。
    """
    for i, deg in enumerate(angles):
        seat = bpy.data.objects.get("%s%d" % (prefix_seat, i))
        back = bpy.data.objects.get("%s%d" % (prefix_back, i))
        if seat is None or back is None:
            continue
        a = math.radians(deg)
        seat.rotation_euler.z = a
        back.location.x = seat.location.x - back_dy * math.sin(a)
        back.location.y = pivot_y + back_dy * math.cos(a)
        back.rotation_euler.z = a


# ================================================================ cam03
def cam03_party(g, gl, M, W, D, H, **kw):
    """学生活动室 B1.140。W=10 D=9 H=3.3

    取景：相机 (4.6,-4.2,3.0) 看 (-1.6,2.2,1.0)。画面正中是**后墙左半边**，
    所以飞镖靶 / 告示板 / 海报全部往 x∈[-4.6,0.6] 那一段塞；右半边已经有
    白板了，再堆就满。地面只在中景（茶几周围）做文章 —— 前景那台自动售货机
    贴着镜头，往那儿加东西等于往镜头上糊东西。

    后墙的空当是量出来的：吸音毡带占 z=1.43..2.67 / x=-3.22..3.27，
    白板占 x=0.90..3.90 / z=0.91..2.30，绿植叶子最高 1.76 且占 x≤-3.92。
    """
    E = _mats()

    # ---- 建筑收口：墙脚那条线是「这是个真房间」最便宜的信号
    # 后墙内表面 y=4.50，右墙木饰面内表面 x=4.91，踢脚贴着它们外侧站
    skirting(g, M, (-4.98, 4.486), (4.86, 4.486), h=0.095, name="c03_sk_b")
    skirting(g, M, (4.884, 4.36), (4.884, -4.36), h=0.095, name="c03_sk_r")

    # ---- 后墙左半边（画面正中）
    notice_board(g, M, (-2.55, 4.484, 0.95), w=1.35, h=0.90, n=9, seed=7,
                 name="c03_nb")
    sanitiser(g, M, (-1.52, 4.462, 1.12), name="c03_san")
    # 飞镖靶：夹在绿植（x≤-3.92）和吸音毡带（x≥-3.22）之间那 0.7 米空当里
    import_model("dartboard", loc=(-3.62, 4.478, 1.51), rot=(0, 0, 0),
                 target_size=0.45, collection=g, name="c03_dart")
    poster(g, M, (-4.42, 4.497, 2.20), w=0.42, h=0.59, key="accent",
           tilt=-1.5, name="c03_po1")
    poster(g, M, (-4.44, 4.497, 1.52), w=0.36, h=0.50, key="accent2",
           tilt=2.0, name="c03_po2")
    # 挂钟挂在毡带上沿之上那条空墙里（z=2.67..3.30）
    import_model("wall_clock", loc=(-1.92, 4.462, 2.72), rot=(0, 0, 0),
                 target_size=0.32, collection=g, name="c03_clock")
    import_model("fire_alarm", loc=(0.38, 4.482, 1.25), rot=(0, 0, 0),
                 target_size=0.144, collection=g, name="c03_fa")
    # （毡带上沿到天花那条 0.6 米高的墙只有挂钟和回风口两件 —— 试过在那儿
    #  加双头应急灯，那一段完全在灯带的背光面，渲出来是纯黑，白加几何。）
    wall_vent(g, M, (-0.95, 4.487, 2.86), w=0.40, h=0.24, name="c03_wv")
    # 这是个监控游戏 —— 屋角看得见探头本身才对味
    import_model("security_camera_01", loc=(-4.42, 4.30, 2.62), rot=(0, 0, -34),
                 target_size=0.42, collection=g, name="c03_cctv")
    # 插座/网口/开关：一个只有 4 厘米，但一面三米高的白墙上有没有它们差很远
    socket_plate(g, M, (-4.62, 4.494, 0.34), kind="power", name="c03_s1")
    socket_plate(g, M, (-4.46, 4.494, 0.34), kind="data", name="c03_s2")
    socket_plate(g, M, (0.62, 4.494, 0.34), kind="power", name="c03_s3")
    socket_plate(g, M, (-4.85, 4.494, 1.24), kind="switch", name="c03_s4")

    # ---- 白板：擦不干净的横条 + 磁铁贴的几张纸 + 笔槽里的板擦。
    # 白板笔直径 16 毫米 = 1 像素，画上去只会多一条脏痕，所以不做笔。
    box("c03_wb_gh", (1.45, 0.0018, 0.625), loc=(2.40, 4.337, 1.605),
        material=E["ghost"], collection=g)
    for i, (u, v, t) in enumerate([(1.35, 1.92, -3.5), (1.72, 1.86, 4.0),
                                   (3.35, 1.68, -2.0)]):
        _sheet(g, M, (u, 4.334, v), tilt=t, name="c03_wbp%d" % i)
    box("c03_wb_er", (0.062, 0.028, 0.024), loc=(2.86, 4.325, 0.915),
        rot=(0, 0, 6), material=M["plastic"], collection=g, bevel=0.006)

    # ---- 天花板 3.30。灯带在 x=-2.2 / 1.4，桥架+管线在 x=-3.36..-2.60，
    # 下面这些点全部避开那三条线，免得穿模。吸顶件都在 2.1 米以上，
    # 所以对角色槽位（净空柱高 2.10）天然安全。
    smoke_detector(g, M, (-1.10, 2.30, 3.30), name="c03_sd1")
    smoke_detector(g, M, (0.60, -1.40, 3.30), name="c03_sd2")
    sprinkler(g, M, (-0.60, 3.30, 3.30), name="c03_sp1")
    sprinkler(g, M, (0.30, 0.90, 3.30), name="c03_sp2")
    sprinkler(g, M, (2.40, 2.20, 3.30), name="c03_sp3")
    ac_diffuser(g, M, (-1.70, 3.70, 3.30), size=(0.42, 0.42), name="c03_df1")
    ac_diffuser(g, M, (2.60, 0.20, 3.30), size=(0.42, 0.42), name="c03_df2")
    ceiling_speaker(g, M, (0.90, 2.90, 3.30), name="c03_cs")

    # ---- 地面中景：地毯把大片空木地板收住，别的小东西才有地方落。
    # 2.7x2.1 那版太大，快铺到沙发底下了，收到 2.3x1.8。
    _rug(g, E, (0.20, 0.05), 2.30, 1.80, name="c03_rug")
    paper_scatter(g, M, (-2.15, -1.15), n=4, r=0.55, seed=11, name="c03_lit")
    # 白板前拉出来一把没推回去的椅子。放在白板前面而不是屋子左后角 ——
    # 深蓝椅子贴着背光的混凝土墙等于隐形，衬在亮白板上才有剪影。
    import_model("SchoolChair_01", loc=(1.15, 3.35, 0), rot=(0, 0, 152),
                 target_size=1.01, collection=g, name="c03_chair")
    import_model("office_notepads", loc=(0.55, -2.15, 0.40), rot=(0, 0, -18),
                 target_size=0.46, collection=g, name="c03_pads")

    # ---- 茶几 (x -0.10..0.50, y -0.60..0.60, 台面 z=0.39)：
    # 没收拾的杯子、外卖盒、下到一半的棋。全部压在 x<0.45 以内 ——
    # 角色槽位 (1.2,0.2) 的净空半径是 0.55 米。
    # 棋盘第一版给了 0.40 米，比 0.6 米宽的茶几还占，半个挂到桌沿外面。
    import_model("chess_set", loc=(0.16, 0.22, 0.39), rot=(0, 0, 14),
                 target_size=0.34, collection=g, name="c03_chess")
    _mug(g, E["ceramic"], (0.02, -0.34, 0.39), name="c03_mug1")
    _mug(g, E["mug2"], (0.07, -0.07, 0.39), r=0.037, h=0.088, name="c03_mug2")
    _takeaway(g, E, (0.30, -0.30, 0.39), rot=20, ajar=0.35, name="c03_tw1")

    # ---- 沙发：抱枕不摆正、外套搭在靠背上。软座台面 z=0.40，靠背顶 0.88。
    import_model("throw_pillows_01", loc=(-2.15, 1.24, 0.40), rot=(0, 0, 15),
                 target_size=0.62, collection=g, name="c03_pil1")
    import_model("throw_pillows_01", loc=(2.55, 1.22, 0.40), rot=(0, 0, -28),
                 target_size=0.55, collection=g, name="c03_pil2")
    _drape(g, E["denim"], (-0.72, 1.53, 0.82), rot=6, name="c03_coat")
    _backpack(g, M, M["felt"], (-2.98, 0.62), rot=-24, name="c03_bag")


# ================================================================ cam11
def cam11_arcade(g, gl, M, W, D, H, **kw):
    """电竞/休闲房 B1.145。W=10.5 D=8.5 H=3.2

    这屋已经有第四种光（屏幕蓝），所以细节层一个发光件都不加，全靠形状。
    最假的地方是「五张转椅严丝合缝地正对屏幕」和「桌面干干净净」——
    先把椅子各转各的，再往桌上铺键鼠垫、耳机、罐子和缆线。
    左侧木墙 x=-5.17 整面在画面外，不往那儿放东西。
    """
    E = _mats()

    # ---- 转椅：柱脚不动，只转朝向。角度写死，渲染必须可复现。
    _spin_chairs("gseat", "gback", (-24, 13, -7, 33, -41),
                 pivot_y=1.75, back_dy=-0.22)

    # ---- 建筑收口。后墙内表面 y=4.25
    skirting(g, M, (-5.14, 4.236), (5.14, 4.236), h=0.090, name="c11_sk_b")

    # ---- 机位。桌面 z=0.76，y 2.14..2.86；显示器支架占 y 2.66..2.90，
    # 所以键鼠只能落在 y 2.20..2.62 那条 0.42 米宽的带子里。
    seats = (-3.4, -1.7, 0.0, 1.7, 3.4)
    for i, x in enumerate(seats):
        _mousepad(g, E, (x + 0.30, 2.40, 0.760), w=0.235, d=0.185,
                  rot=(-4, 3, -6, 2, 5)[i], name="c11_mp%d" % i)
        _keyboard(g, M, E, (x - 0.08, 2.37, 0.760), rot=(6, -3, 2, -7, 4)[i],
                  name="c11_kb%d" % i)
        _mouse(g, E, (x + 0.30, 2.44, 0.760), rot=(-8, 12, -4, 9, -14)[i],
               name="c11_ms%d" % i)
        # 桌子背面垂到地上的那根线 + 地上盘成一圈的余量 = 「缠成一团」
        _cable(g, E["cable"],
               [(x + 0.42, 2.83, 0.715), (x + 0.46, 2.94, 0.42),
                (x + 0.40, 3.02, 0.05), (x + 0.14, 3.10, 0.022)],
               r=0.017, name="c11_cb%d_" % i)
        torus("c11_loop%d" % i, R=0.115, r=0.017,
              loc=(x + 0.02, 3.14, 0.020), rot=(0, 0, (12, -20, 8, -6, 24)[i]),
              material=E["cable"], collection=g)
        # 主机塞在台面下（台面底 z=0.72，主机高 0.45，放得下）。
        # 角色槽位最北也才到 y=0.6，这排 y=2.6 的主机碰不到。
        _tower(g, M, E, (x - 0.44, 2.60, 0), rot=(-9, 6, 14, -4, 11)[i],
               name="c11_pc%d" % i)
    # 耳机只给近处两个机位 —— 远端那几个 0.17 米的环只剩十来个像素，糊成一坨
    _headset(g, M, (-3.82, 2.52, 0.760), rot=14, name="c11_hs0")
    _headset(g, M, (-2.12, 2.55, 0.760), rot=-22, name="c11_hs1")
    _can(g, M["accent2"], (-2.98, 2.66, 0.760), name="c11_can0")
    _can(g, M["accent"], (-0.52, 2.63, 0.760), name="c11_can1")
    _can(g, M["plastic"], (1.24, 2.70, 0.760), name="c11_can2")
    _can(g, M["accent2"], (0.86, 2.24, 0.760), lying=True, rot=28,
         name="c11_can3")
    import_model("gaming_console", loc=(2.05, 2.70, 0.760), rot=(0, 0, -18),
                 target_size=0.33, collection=g, name="c11_con")

    # ---- 投影墙。大屏 x=-2..2 z=0.7..3.0，吸音板 y=4.14..4.18 分五块。
    # 音箱塞在大屏和吸音板之间那条缝里（x=±2.45），既不压屏也不穿板。
    _speaker(g, M, (-2.45, 4.020, 1.95), name="c11_spL")
    _speaker(g, M, (2.45, 4.020, 1.95), name="c11_spR")
    # 赛事横幅挂在吸音板右边那截空墙上（x 3.3..4.1），竖着挂省地方
    box("c11_ban", (0.40, 0.006, 0.95), loc=(3.70, 4.243, 1.85),
        material=M["accent"], collection=g)
    for i, (v, hh) in enumerate([(2.52, 0.075), (2.24, 0.045), (1.98, 0.045)]):
        box("c11_ban_t%d" % i, (0.28 - i * 0.05, 0.004, hh),
            loc=(3.70, 4.236, v), material=M["white"], collection=g)

    # ---- 墙上的电气 / 消防 / 探头
    import_model("fire_alarm", loc=(4.62, 4.232, 1.28), rot=(0, 0, 0),
                 target_size=0.144, collection=g, name="c11_fa")
    import_model("security_camera_01", loc=(4.30, 4.20, 2.48), rot=(0, 0, 38),
                 target_size=0.40, collection=g, name="c11_cctv")
    socket_plate(g, M, (-4.10, 4.244, 0.34), kind="power", name="c11_s1")
    socket_plate(g, M, (-3.94, 4.244, 0.34), kind="data", name="c11_s2")
    socket_plate(g, M, (2.90, 4.244, 0.34), kind="power", name="c11_s3")

    # ---- 天花板 3.20（穿孔板）。灯带在 x=-2.6 / 1.2，桥架管线在 x=3.24..4.01
    smoke_detector(g, M, (-1.60, 1.20, 3.20), name="c11_sd1")
    smoke_detector(g, M, (0.40, -2.20, 3.20), name="c11_sd2")
    sprinkler(g, M, (-0.50, 2.60, 3.20), name="c11_sp1")
    sprinkler(g, M, (0.20, 0.20, 3.20), name="c11_sp2")
    sprinkler(g, M, (2.20, -1.00, 3.20), name="c11_sp3")
    ac_diffuser(g, M, (-0.90, -0.80, 3.20), size=(0.44, 0.44), name="c11_df1")
    ac_diffuser(g, M, (2.40, 1.80, 3.20), size=(0.44, 0.44), name="c11_df2")
    ceiling_speaker(g, M, (0.60, 1.40, 3.20), name="c11_cs")
    dome_cam(g, M, (-0.20, -0.60, 3.20), name="c11_dome")

    # ---- 地面：从投影墙拉到机位的那根线用黑胶带压住，是电竞房的标配
    floor_tape(g, M, (2.62, 4.10), (2.62, 3.20), w=0.085, key="black",
               name="c11_tp1")
    floor_tape(g, M, (2.62, 3.20), (-3.30, 3.20), w=0.085, key="black",
               name="c11_tp2")
    _cable(g, E["cable"], [(2.60, 4.05, 0.02), (2.60, 3.22, 0.02),
                           (-1.20, 3.20, 0.02)], r=0.016, name="c11_run")

    # ---- 沙发区：抱枕、茶几上的手柄和罐子
    import_model("throw_pillows_01", loc=(-2.95, -2.06, 0.40), rot=(0, 0, -12),
                 target_size=0.60, collection=g, name="c11_pil1")
    import_model("throw_pillows_01", loc=(2.05, -2.28, 0.40), rot=(0, 0, 18),
                 target_size=0.52, collection=g, name="c11_pil2")
    _drape(g, E["denim"], (-1.35, -1.84, 0.82), rot=-8, name="c11_coat")
    # 茶几 x -0.70..-0.10, y -3.00..-1.80, 台面 0.39
    import_model("gamepad", loc=(-0.36, -2.32, 0.39), rot=(0, 0, 26),
                 target_size=0.30, collection=g, name="c11_pad")
    _can(g, M["accent"], (-0.56, -2.62, 0.39), name="c11_can4")
    _can(g, M["plastic"], (-2.55, -1.30, 0.0), lying=True, rot=-40,
         name="c11_can5")


# ================================================================ cam04
def cam04_backstage(g, gl, M, W, D, H, **kw):
    """后台/器材间 B1.105。W=7 D=6 H=3.4

    这间的 vignette 最重（post_cam TUNE vig=0.52），而且天花板只比相机高
    0.35 米，全挤在画面顶端那条缝里 —— 所以吸顶件只放两颗当红针尖用，
    真正的活儿全在后墙 x∈[-1.3,1.1] 那一段、右墙 x=3.5 上，加地面。
    这屋的叙事是「有人在这儿收工，收到一半走了」。
    """
    E = _mats()

    # ---- 建筑收口
    skirting(g, M, (-3.44, 2.986), (3.44, 2.986), h=0.085, name="c04_sk_b")
    skirting(g, M, (3.486, 2.94), (3.486, -2.94), h=0.085, name="c04_sk_r")

    # ---- 后墙：墙钩上缠好的线圈（0.4 米直径 ≈ 40 像素，是这屋看得最清的细节）
    for i, (x, R, r, z) in enumerate([(-1.32, 0.185, 0.034, 1.92),
                                      (-0.88, 0.150, 0.030, 1.86),
                                      (-0.44, 0.205, 0.036, 1.95),
                                      (0.04, 0.135, 0.028, 1.83)]):
        _coil(g, M, E["cable"], (x, 2.930, z), R=R, r=r, name="c04_coil%d" % i)
    # 明装线管：一根横着走的 + 一根引下来接墙面插座
    wall_pipe(g, M, (-1.55, 2.930, 2.36), (1.62, 2.930, 2.36), r=0.028,
              clips=4, name="c04_cd1")
    wall_pipe(g, M, (0.86, 2.930, 2.36), (0.86, 2.930, 1.24), r=0.024,
              clips=2, name="c04_cd2")
    socket_plate(g, M, (0.86, 2.982, 1.12), kind="power", name="c04_s1")
    socket_plate(g, M, (-1.28, 2.982, 0.42), kind="power", name="c04_s2")

    # ---- 折起来靠后墙的灯架（build_cam 那两根立着的在 x=-1.4/-0.5，别撞上）
    _tripod(g, M, 0.52, 2.42, 2.86, h=1.58, name="c04_tp1")
    _tripod(g, M, 0.86, 2.46, 2.88, h=1.68, name="c04_tp2")
    # 两轮手推车靠后墙。它 1.4 米高，正好压在线圈下面那截空墙上
    import_model("hand_truck", loc=(-0.72, 2.56, 0), rot=(0, 0, 168),
                 target_size=1.40, collection=g, name="c04_truck")

    # ---- 右墙：设备清单板 + 火警按钮 + 引到配电箱的线管 + 靠墙的伸缩梯
    notice_board(g, M, (3.484, -0.35, 1.55), w=0.78, h=0.60, rot=(0, 0, -90),
                 n=6, seed=4, key="cork", name="c04_nb")
    import_model("fire_alarm", loc=(3.482, 0.22, 1.26), rot=(0, 0, -90),
                 target_size=0.144, collection=g, name="c04_fa")
    wall_pipe(g, M, (3.44, 0.74, 2.02), (3.44, 0.74, 3.18), r=0.030, clips=2,
              name="c04_cd3")
    # 伸缩梯：先绕 X 倾 12 度（顶往 +Y 倒），再绕 Z 转 90 度把倒的方向
    # 转成 +X = 贴到右墙上。梯脚 x=3.06，顶大约 x=3.50。
    # 角色槽位 (2.2,-1.0) 净空 0.55 米，梯脚最近点也有 0.75 米，而且梯子在
    # 槽位**背后**，挡不到相机那条视线。
    import_model("ladder_sectioned_01", loc=(3.06, -0.24, 0.02),
                 rot=(12, 0, 90), target_size=2.14, collection=g,
                 name="c04_ladder")

    # ---- 地面：作业区的胶带线 + 清洁工具 + 周转箱。
    # floor_tape 贴着地（z<8 厘米），_slotguard 不当它是占位物。
    for i, (a, b) in enumerate([((-0.55, 1.62), (2.35, 1.62)),
                                ((2.35, 1.62), (2.35, 0.30)),
                                ((-0.55, 1.62), (-0.55, 0.86))]):
        floor_tape(g, M, a, b, w=0.045, key="accent2", name="c04_tp%d" % i)
    # 清洁那一摊第一版摆在 (-1.5,-0.1)/( -1.9,0.3)，那儿离镜头只有三米多，
    # 拖把桶和扫帚杆直接被画幅下边缘切断、糊在前景上。挪到屋子中段：
    # 桶落在两个角色槽位之间的空地，扫帚靠着货架立柱，簸箕摊在旁边。
    # mop_set 的杆是插在绞干器里的（_kit 里那根 _aim 出来的杆穿过 z=0.36
    # 那个绞干盒），所以它不需要靠墙，摆在空地上也立得住。
    mop_set(g, M, (1.15, -0.15, 0), rot=(0, 0, -28), name="c04_mop")
    import_model("plastic_broom", loc=(-0.15, 2.42, 0), rot=(0, 0, 0),
                 target_size=1.20, collection=g, name="c04_broom")
    import_model("dustpan", loc=(0.15, 2.28, 0), rot=(0, 0, -66),
                 target_size=0.37, collection=g, name="c04_pan")
    import_model("plastic_container", loc=(2.05, 0.55, 0), rot=(0, 0, 8),
                 target_size=0.90, collection=g, name="c04_tub")
    import_model("plastic_crate_03", loc=(2.02, 0.55, 0.43), rot=(0, 0, -13),
                 target_size=0.48, collection=g, name="c04_crate3")
    # 黄筐第一版摆 (0.60,1.05)，_slotguard 报它插进 0 号槽位（角色站
    # (0,0.4)，净空半径 0.55）0.098 米。往货架那边挪 0.5 米就干净了。
    import_model("plastic_crate_02", loc=(1.05, 1.28, 0), rot=(0, 0, 26),
                 target_size=0.51, collection=g, name="c04_crate2")

    # ---- 航空箱堆顶上。**顶面高度要数清楚**：(0.2,-1.8) 那一摞是两层，
    # 上面那口箱子占 z=0.62..1.16、铝包边到 1.19，所以摞顶是 1.19 不是 0.63；
    # 第一版把工具箱按 0.63 摆，整个埋进上层箱子里，渲出来什么都没有。
    # (1.5,-2.0) 那口是单层，顶面才是 0.63。
    # 工具箱往箱堆的 -Y 半边靠：相机到 2 号槽位那条 h=0.20 的射线在
    # x≈0.02 处正好从 y=-1.70 穿过箱堆上方，箱子摆在 y=-1.96 才不会
    # 顶替 flight1_bd 成为新的遮挡物（baseline 那条射线本来就被挡）。
    import_model("metal_toolbox", loc=(0.02, -1.96, 1.19), rot=(0, 0, -9),
                 target_size=0.40, collection=g, name="c04_tools")
    _tape_roll(g, E["cable"], (1.70, -2.16, 0.632), name="c04_tr1")
    _tape_roll(g, M["plastic"], (1.58, -1.80, 0.632), R=0.042, r=0.020,
               name="c04_tr2")
    import_model("clipboard", loc=(1.36, -1.94, 0.632), rot=(0, 0, 62),
                 target_size=0.34, collection=g, name="c04_clip")

    # ---- 货架顶层（z=2.03）本来是空的，放点东西天际线才不是一条平线
    _case(g, M, (1.58, 2.20, 2.03), s=(0.22, 0.15, 0.10), rot=11,
          name="c04_case2")
    torus("c04_coil4", R=0.155, r=0.030, loc=(2.62, 2.20, 2.06),
          material=E["cable"], collection=g)
    import_model("medical_box", loc=(3.20, 2.20, 2.03), rot=(0, 0, -6),
                 target_size=0.52, collection=g, name="c04_med")
    import_model("multi_cleaner_bottle", loc=(1.25, 2.12, 1.40),
                 rot=(0, 0, 22), target_size=0.23, collection=g,
                 name="c04_clean")

    # ---- 吸顶：只留两颗红针尖 + 一个半球监控，别的在这个画幅里白做
    smoke_detector(g, M, (0.55, 2.35, 3.40), name="c04_sd1")
    smoke_detector(g, M, (2.10, 0.30, 3.40), name="c04_sd2")
    sprinkler(g, M, (0.30, 1.10, 3.40), name="c04_sp1")
    dome_cam(g, M, (2.35, 2.15, 3.40), name="c04_dome")


HOOKS = {
    "cam03_party": cam03_party,
    "cam11_arcade": cam11_arcade,
    "cam04_backstage": cam04_backstage,
}
