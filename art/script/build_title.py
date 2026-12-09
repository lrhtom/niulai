"""build_title.py —— 标题屏的 3D 背景（**分层多帧**）

复用 build_jumpscare 的整套机器：办公室场景 + 牛来 + 脸心标定 + 头部俯仰解算。

## 2026-08-29：从"一张静态图"改成"两层动画"

用户令：「主页图片改为动态，动态办公室 + 一个动态牛来，并且不用这么模糊」。

**不能整幅逐帧渲**：2560x1600 一帧 PNG 就 4~5 MB，做十几帧的全屏动画等于往
仓库里塞 70 MB，而且 Cycles 一帧要 100 秒。所以拆成两层，各自只渲"真的会变"
的那部分，动效由 code/title_bg.gd 在引擎里合成：

    room_0..3   办公室，**不含牛**，4 档灯光亮度（正常 / 半暗 / 近黑 / 过曝）
                —— 灯闪就是在这 4 张之间跳，跟游戏里 room_anim 一个路子
    char_0..3   牛来，透明底抠像，4 个姿势（站着 / 微转头 / 前压 / 抽一下）
                —— 呼吸、微晃、偶发位移这些**连续**的动作在 GDScript 里做，
                   那是免费的；只有换姿势这种"像素真的不一样"的才占一帧

4 + 4 = 8 帧，约 13 分钟，成品约 20 MB。整幅逐帧要 70 MB 起、两小时。

## 试过并撤掉的：照牛妈妈那样做成逐帧循环（2026-08-29 晚）

一度按 build_look_back_char.CHARS["cow"].anim 那套改成 12 帧待机循环
（她那段是 20 帧 / 10 fps / 5x4 图集，骨骼 Idle + 一层刚体摇摆）。
用户看完撤回，恢复现在这套"4 个姿势 + 引擎里补连续动作"。

留个记录免得下次又想改：**牛来的 glb 里一段动画都没有**
（22 块骨头，0 个 action；牛妈妈那个有 Idle/Interact/Jog/Walk 四段），
所以只能纯程序化摇摆。而且她在窗口里每格才 214x406，20 帧整张图集
1070x1624；这里每帧 950x1180，20 帧是她那张的 13 倍。

## 两遍渲染的区别

  A 房间遍  CUTOUT=False，牛对**相机**隐身但**保留投影** ——
            这样桌面上还有他的接触阴影，合成之后是"站在场景里"而不是
            "贴在背景上"。姿势用 POSES[0]（换姿势时影子不跟着变，但四个
            姿势差得很小，看不出来）。
  B 角色遍  **渲两遍**：v_ 正片 + m_ 遮罩，跟 build_char.shoot() 同一套。

            为什么非得两遍（这一屏栽过两次，都记在这儿）：

            第一次 —— 照抄 build_jumpscare.hide_room()（房间对**相机**隐身）。
            那是给跳杀用的：抠出来永远是**完整**的一只牛，贴到哪个背景上都
            成立。但标题屏的牛是**站在值班台后面**的，腰以下本来就该被桌子
            挡住；而且 hide_room 连 visible_shadow 一起关，桌面不给他投影。
            合出来整只浮在桌子前面、被打得发白，一眼是贴上去的。

            第二次 —— 改成房间 is_holdout（挖成透明洞）。遮挡对了，
            **但光照错了**：实测牛比原来的单帧亮 11%、暖度 R-B 从 +0.242
            掉到 +0.158（蓝通道 +35%）。holdout 换掉的不只是相机可见性 ——
            房间不再挡住那盏冷调轮廓光、也不再往他身上弹暖色，
            于是又冷又亮。

            现在的做法：
              v_%d  房间**照常**（不隐身不挖洞），整幅不透明 ——
                    这一遍的像素就是改分层之前那张单帧，光照分毫不差
              m_%d  房间设 holdout + 透明底 —— **只取它的 alpha**。
                    alpha 只由相机射线决定（打到房间 = 0，打到牛 = 1，
                    牛被挡住 = 射线先撞房间 = 0），跟光照怎么算无关，
                    所以 holdout 那套毛病影响不到它。
            合成在 gen_title.chars()：RGB 取 v_、alpha 取 m_。

**key / rim / fill 三盏在两遍里完全一致**，而且**不跟着 ROOM_K 变** ——
它们是"打在角色身上的那束光"，房间灯闪的时候它不该跟着灭。副作用是暗帧里
桌面仍有一点光，正好让构图在最黑那一档也读得出来。

    D:/blender.exe -b --python art/script/headless.py -- title
    python art/svg/gen_title.py            # 调色 + 裁切 + 出 2d/screen/title/
"""

import importlib
import os
import sys

sys.path.insert(0, r"D:/godot/project/exp/art/script")
import build_jumpscare as J
importlib.reload(J)
import _lib
from _lib import render, save_blend                # noqa: F403

SIZE = (2560, 1600)
OUT_DIR = "screen/title"

# 构图。含义跟 build_jumpscare.KEYS 一样。
#   hx 头往右偏多少米 / d 头心在相机前方多少米 / hz 头心相对眼高
#   pit 身体前倾 / yaw 偏航
FLASH = 0.42                   # 主光压到四成，脸只留一点亮，其余靠轮廓光

## 四个姿势。**必须小幅** —— 这是"一只站在那儿的玩偶偶尔动一下"，
## 不是跳杀那种一路扑到镜头前。d 从 1.55 收到 1.44 已经是明显的"逼近"了
## （画面上头大 8%）。POSE 那七个数的含义见 build_jumpscare.POSE 的注释。
POSES = [
    # hx    d     hz   pit  yaw   (ax   ay  hd  hz  cz  cx   hs)
    (0.62, 1.550, 0.34, 12, -22, (-34,  20,  4, 14, -12,  7, 1.00)),   # 站着看你
    (0.62, 1.545, 0.35, 11, -17, (-31,  18,  1,  3,  -8,  6, 1.00)),   # 头转回来一点
    (0.61, 1.490, 0.32, 15, -25, (-39,  23,  6, 18, -15,  9, 1.01)),   # 略微前压
    (0.63, 1.440, 0.30, 19, -28, (-46,  27, -3, 23, -18, 11, 1.03)),   # 抽一下
]

## 房间灯的四档。**0 档是常态**，其余三档只在闪的时候短暂出现。
##
## **0 档必须是 0.85，不是 1.00。** 这个数是改成分层之前那版单帧调出来的
## （"房间灯基本不动，办公室要看得见"）。第一版分层图省事写了 1.00，
## 结果房间亮了 9%、**牛整个泛白**：实测他的蓝通道从 0.237 冲到 0.339
## （+43%），红几乎没动（+4%）—— 多出来的是中性的房间光，AgX 把已经接近
## 饱和的红压住、把还有余量的蓝拉上来，暖色就这么被冲没了。
## 那只牛是暖橙色的毛绒玩偶，颜色本身就是人设的一半。
##
## 1.10 那档是"过曝"：镇流器要灭之前那一下回光，比常态还亮，
## 有它整段闪才不是单调地"由亮到暗"。
ROOM_K = (0.85, 0.42, 0.14, 1.10)


def _char_meshes(holder):
    """牛身上所有网格 —— 骨架挂在 Empty 上，网格挂在骨架上，得递归。"""
    return [o for o in J._all_under(holder) if o.type == "MESH"]


def _light(C, room_k):
    """一次性把两组光设好。key/rim/fill 只跟 POSES[0] 的距离有关，
    所以摆完姿势之后不用再动它们。"""
    C["key"].data.energy = C["key"]["js_e"] * FLASH
    C["rim"].data.energy = C["rim"]["js_e"] * 1.25      # 轮廓光反而加强
    C["fill"].data.energy = C["fill"]["js_e"] * POSES[0][1] ** 2
    J.dim(C["S"]["lights"], room_k)
    J.dim(C["S"]["emergency"], 1.0)                     # 应急绿从不闪
    J.dim_emissive(room_k)


def rooms():
    """A 遍：4 档亮度的办公室，牛对相机隐身但留影子。"""
    J.CUTOUT = False
    J.SIZE = SIZE
    C = J.build()
    p = POSES[0]
    J.place_char(C["holder"], C["arm"], p[0], p[1], p[2], p[3], p[4], 1, p[5])
    J.place_cam(C["cam"], 0.0, 0.0, 0.0)

    n = 0
    for o in _char_meshes(C["holder"]):
        if hasattr(o, "visible_camera"):
            o.visible_camera = False        # 影子还在，人不在
            n += 1
    print("[title] 房间遍：牛的 %d 个网格对相机隐身（投影保留）" % n)

    for i, k in enumerate(ROOM_K):
        _light(C, k)
        render("%s/room_%d" % (OUT_DIR, i))
        print("[title] room_%d  房间灯 x%.2f" % (i, k))
    save_blend("title")


def chars():
    """B 遍：4 个姿势的牛来，透明底 + **被房间正确遮挡**。

    房间灯固定在常态那一档 —— 角色贴图上的房间反弹光不该跟着闪，
    闪的部分由引擎里的 modulate 兜（见 code/title_bg.gd._apply）。
    """
    import bpy
    J.CUTOUT = False            # 不要 hide_room()，见文件头
    J.SIZE = SIZE
    C = J.build()
    J.place_cam(C["cam"], 0.0, 0.0, 0.0)
    _light(C, ROOM_K[0])

    sc = bpy.context.scene
    room = [o for o in bpy.data.objects
            if o.type == "MESH"
            and o.name not in {m.name for m in _char_meshes(C["holder"])}]
    print("[title] 角色遍：房间 %d 个物体，每个姿势渲 v_(正片) + m_(遮罩) 两遍"
          % len(room))

    for i, (hx, d, hz, pit, yaw, pose) in enumerate(POSES):
        J.place_char(C["holder"], C["arm"], hx, d, hz, pit, yaw, 1, pose)
        lo, hi = J.mesh_bounds(C["holder"])
        print("[title] char_%d  y %.2f..%.2f  z %.2f..%.2f（相机 y=%.2f）"
              % (i, lo.y, hi.y, lo.z, hi.z, J.CAM[1]))

        # v_：房间照常，不透明。这一遍的光照 = 改分层之前那张单帧
        sc.render.film_transparent = False
        sc.render.image_settings.color_mode = "RGB"
        render("%s/v_%d" % (OUT_DIR, i))

        # m_：房间 holdout + 透明底，**只要 alpha**。
        # **两个开关都要翻**：_lib.setup 里 color_mode 跟着 transparent 走，
        # 房间是按 RGB 建的，只翻 film_transparent 存出来还是没有 alpha
        # 通道（build_char.shoot 踩过同一个坑）。
        for o in room:
            o.is_holdout = True
        sc.render.film_transparent = True
        sc.render.image_settings.color_mode = "RGBA"
        render("%s/m_%d" % (OUT_DIR, i))
        for o in room:
            o.is_holdout = False


def main():
    d = os.path.join(_lib.RENDER, "screen", "title")
    os.makedirs(d, exist_ok=True)
    rooms()
    chars()
    print("[title] -> art/render/%s/  room x%d + char x%d  %dx%d"
          % (OUT_DIR, len(ROOM_K), len(POSES), SIZE[0], SIZE[1]))
    print("[title] 接着跑：python art/svg/gen_title.py")
