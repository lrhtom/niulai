"""
build_icon.py —— 牛来的大头照，给软件图标用

产出：art/render/icon/niulai_head.png    1024x1024 RGBA，透明底

复用 build_jumpscare 那整套机器（办公室场景 + 脸心标定 + 头部俯仰解算），
只改三处：

1. **换长焦。** 跳杀用 25mm 广角，那是"怼到脸上"的镜头，鼻子会被拉得很夸张；
   图标要的是证件照，用 50mm、退到 0.87 米，五官比例才正常。
2. **方画幅 1024x1024。** 图标是正方形的，用 16:10 渲完再裁会浪费一半分辨率。
3. **不是扑击姿势。** 手垂着、身子微侧、头基本平视 —— 跟标题屏那张
   （build_title.py）一个路子，是"看着你"不是"扑向你"。

灯也不用跳杀那套过曝闪光：主光压到九成、轮廓光加强，让轮廓在小尺寸下
（16x16 的任务栏图标）还能看出是个牛头，而不是一团橙色。

    D:/blender.exe -b --python art/script/headless.py -- icon
"""

import importlib
import sys

sys.path.insert(0, r"D:/godot/project/exp/art/script")
import build_jumpscare as J
importlib.reload(J)
from _lib import render, save_blend       # noqa: F403

SIZE = (1024, 1024)
OUT = "icon/niulai_head"

## 2026-08-28：同一套机器也用来出**自定义夜晚那一屏的五张头像**
## （main(who, size) 传角色 key）。软件图标那张仍然是 niulai、1024x1024，
## 头像只要 512 就够（界面里显示 200 px）。
PORTRAIT_SIZE = (512, 512)

## 每只的取景微调。**不是随便填的**：
##   d_k   直接乘在距离 D 上。头大的角色不退远一点，长焦下就只剩一张口鼻
##         —— 跟 build_jumpscare 里那个 d_k 是同一件事、同一个理由，
##         这里直接沿用登记表里的值（见 build_jumpscare.CHARS）。
##   pit   身体前倾。四足的狼和贴地的蛇要少倾甚至反倾，不然只拍到背。
##   hz    头比镜头高多少米。
PORTRAIT = {
    "niulai": dict(hz=0.05, pit=4, yaw=-10),
    "cats":   dict(hz=0.05, pit=4, yaw=-10),
    "cow":    dict(hz=0.05, pit=4, yaw=-10),
    # 四足，头本来就低；yaw 给大一点，侧四分之三比正面更认得出是狼
    "wolf":   dict(hz=0.02, pit=0, yaw=-24),
    # 立起来的蛇。**d_mul 是渲对照表挑的**（1.8 / 2.6 / 3.6 / 4.6）：
    # 1.0 时画幅里只剩一截脖子 —— calibrate_face 对无骨架角色是按几何取
    # "最靠前 + 上半身"那坨顶点，对一条竖起来的蛇那就是整条身子的前缘，
    # 于是"脸心"落在身子中段、长焦一怼就只剩一条肉柱。
    # 2.6 退到能看见完整的 S 形和张开的嘴 —— 这个模型的辨识点是姿态不是五官。
    # 不侧（yaw=0）：转 90/-90/180 都试过，剪影一样是条竖带，正面才有那张嘴。
    "snack":  dict(hz=0.02, pit=0, yaw=0, d_mul=2.6),
}

# 构图。含义跟 build_jumpscare.KEYS 一样，只有一帧所以摊开写。
FOCAL = 50.0        # 长焦，人像镜头。25mm 那种广角会把口鼻拉变形
HX, D, HZ = 0.0, 0.87, 0.05    # 正中、0.87 米、基本平视
PIT, YAW = 4, -10              # 身子微微侧一点，正对着拍太"证件照"
# ax    ay   hd   hz   cz   cx    hs —— 手垂着、轻微扭头
POSE = (-12, 8, 0, 7, -5, 2, 1.00)
KEY_K, RIM_K, ROOM_K = 0.90, 1.35, 0.55


def main(who="niulai", size=None, out=None):
    """who 给别的角色就出那只的头像；size/out 不给就按软件图标那套。"""
    J.CUTOUT = True             # 透明底：图标要抠像
    J.SIZE = size or SIZE
    J.FOCAL = FOCAL
    c = J.use(who)
    p = PORTRAIT.get(who, PORTRAIT["niulai"])
    # 头大的角色要退远，否则长焦下只剩一张口鼻 —— 沿用登记表里的 d_k
    d = D * float(c.get("d_k", 1.0)) * float(p.get("d_mul", 1.0))
    out = out or ("icon/%s_head" % who)
    C = J.build()

    J.place_char(C["holder"], C["arm"], HX, d, p["hz"], p["pit"], p["yaw"],
                 0, POSE)
    J.place_cam(C["cam"], 0.0, 0.0, 0.0)
    C["key"].data.energy = C["key"]["js_e"] * KEY_K
    C["rim"].data.energy = C["rim"]["js_e"] * RIM_K
    C["fill"].data.energy = C["fill"]["js_e"] * d ** 2
    J.dim(C["S"]["lights"], ROOM_K)
    J.dim(C["S"]["emergency"], ROOM_K)
    J.dim_emissive(ROOM_K)

    lo, hi = J.mesh_bounds(C["holder"])
    print("[icon] %-7s 脸心距镜头 %.3fm | 最近 %.3fm | 焦距 %.0fmm"
          % (who, J.head_world(C["holder"], C["arm"]).y - J.CAM[1],
             lo.y - J.CAM[1], FOCAL))
    render(out)
    save_blend("icon_" + who)
    print("[icon] -> art/render/%s.png  %dx%d" % (out, J.SIZE[0], J.SIZE[1]))


def portraits(only=None):
    """出自定义夜晚那一屏要的五张头像。"""
    for who in (only or list(PORTRAIT)):
        main(who, size=PORTRAIT_SIZE, out="icon/portrait_" + who)
