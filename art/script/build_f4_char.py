# -*- coding: utf-8 -*-
"""
build_f4_char.py —— 4F 的豹拉：**每个场景都在动**的那只（用户令 2026-09-04）

    D:/blender.exe -b --python art/script/headless.py -- f4char
    D:/blender.exe -b --python art/script/headless.py -- f4char idle
    D:/blender.exe -b --python art/script/headless.py -- f4char preview     半尺寸低采样

出到 `art/render/f4_baozi/<动作>_y<朝向>_<帧>.png`（透明抠图），
再跑 `python art/script/post_f4_char.py` 拼成雪碧图进 `2d/f4/`。

## 为什么是抠图不是每间屋重渲一遍

用户要的是"豹子在**每个场景**的动画"。最直白的做法是 21 间屋 x 每间一段动画
各渲一遍 —— 那是 21 x 3 x 6 x 4 = 1512 张，一整夜。

不必要，而且**这一层正好不需要**：豹拉身上唯一的光是玩家手里那支手电筒
（整层是黑的），而手电筒**永远在相机上**。也就是说它的受光跟它站在哪间屋
一点关系都没有 —— 前打光就是前打光。所以只渲一套，21 间屋共用。

变的是**方位**：它可能背对你、侧对你。所以按朝向渲 4 档
（正面 / 侧后 45 / 正侧 90 / 背面 180），另外两档 -45 / -90 在 Godot 里
**水平翻转**同一张就有了 —— 豹拉左右基本对称，翻转看不出来，
而这一下省掉一半贴图内存。

## 三段动画都从 glb 自带的 action 里采

`leopard-v5.glb` 自带 4 段：Idle(0-60) / Interact(0-48) / Jog Forward(0-22) /
Walk(0-32)。**不手摆骨骼** —— 手摆的是静止姿势，串起来会一顿一顿。

    idle    Idle 采 6 帧      站着喘气：你照到它、它还没动的那一刻
    walk    Walk 采 6 帧      它在跑
    shock   Interact 采 4 帧  被电到那一下的抽搐

## 尺度是**记在 JSON 里**的，不是在 Godot 里试出来的

抠图按 40 度的竖直视角、3.0 m 距离渲。全景是 120 度铺 960 px = 每度 8 px，
抠图是 40 度铺 470 px = 每度 11.75 px。所以贴到全景上时：

    scale = 8 / 11.75 * (3.0 / 实际距离)

`anchor` 是**脚底中心**在抠图里的像素位置 —— 摆位时把它对准地面那一点，
而不是对准图片中心。图片中心会随着姿势（抬手 / 迈腿）飘，脚底不会。
两个数都由这个脚本实测后写进 `art/render/f4_baozi/_meta.json`。
"""

import importlib
import io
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

GLB = "leopard-v5.glb"
FOLDER = "niulai"
HEIGHT = 1.95              # 最大边归一化到这个米数（跟 build_char.CHARS["cats"] 一致）

CELL_W, CELL_H = 380, 470
VFOV = 40.0                # 竖直视角（度）
DIST = 3.0                 # 相机到角色的距离（米）
EYE = 1.62                 # 眼高，跟 build_f4.EYE 一致

## 朝向档位（度）。0 = 正对相机；90 = 正侧；180 = 背对。
## -45 / -90 在 Godot 里水平翻转同一张，所以这儿不渲。
YAWS = [0, 45, 90, 180]

## 动作 -> (glb 里的 action 名, 采几帧)
CLIPS = {
    "idle":  ("Idle", 6),
    "walk":  ("Walk", 6),
    "shock": ("Interact", 4),
}

SAMPLES = 64
OUT_DIR = "f4_baozi"


# ---------------------------------------------------------------- 夹带物
def _drop_names():
    """`leopard-v5.glb` 里要扔掉的东西。

    这几个 glb **都夹带一颗 2 米的多面球**，比角色本体还大 ——
    不扔的话 `target_size` 会拿它当基准做归一化，把球缩到 1.95 m、
    角色缩成一粒芝麻藏在球里。第一版就这么渲了 24 张纯球。

    名单在 `build_char.DROP`（那边三只角色早就踩过这个坑）。这里
    **从源码里正则抠出来**而不是 import：import 它会连锁触发
    build_cam / build_vent / build_jumpscare 的模块级建场景，
    把当前场景清空。抠不到就退回备份名单，并打印一行提醒。
    """
    import re
    here = os.path.dirname(os.path.abspath(__file__))
    try:
        src = io.open(os.path.join(here, "build_char.py"), encoding="utf-8").read()
        m = re.search(r"^DROP\s*=\s*\((.*?)\)", src, re.M | re.S)
        if m:
            out = tuple(x.strip().strip("\"'") for x in m.group(1).split(",")
                        if x.strip())
            if out:
                return out
    except Exception as e:                          # noqa: BLE001
        print("[f4char] 抠 build_char.DROP 失败，用备份名单:", e)
    return ("\u68f1\u89d2\u7403", "Icosphere", "Sphere")


# ---------------------------------------------------------------- 光
## 豹拉身上的光**必须跟房间那支手电筒是同一支**，否则贴上去一眼是贴纸。
## 所以这里照抄 build_f4 的三个数，别自己调。
def _torch_specs():
    # `import build_f4` 是安全的（它模块级只设 _kit.DIRTY，不建场景）——
    # 跟 `_drop_names()` 里说的 build_char 不是一回事。
    import build_f4
    importlib.reload(build_f4)
    return build_f4.TORCH_W, build_f4.TORCH_COL, build_f4.TORCH_OFF


def _exposure():
    """**跟房间用同一个曝光**。

    第一版给 -0.35，比房间的 -0.55 亮了两成 —— 同样的灯、同样的距离，
    抠图却比它站的那间屋亮，贴上去一眼是贴纸。曝光是"这张图怎么被冲洗的"，
    同一个场景里只能有一个值。
    """
    import build_f4
    return build_f4.EXPOSURE


def scene_light(gl, cam_loc):
    w, col, off = _torch_specs()
    point("torch", (cam_loc[0] + off[0], cam_loc[1] + off[1],
                    cam_loc[2] + off[2]), energy=w, color=col, radius=0.035,
          collection=gl)
    # 一点点顶部环境：纯前打光会把耳朵和肩线糊进背景。
    # **很弱**（4 W），只够勾一条边。
    point("rim", (cam_loc[0] - 1.1, cam_loc[1] + 1.4, cam_loc[2] + 1.5),
          energy=4.0, color=(0.55, 0.75, 0.90), radius=0.3, collection=gl)
    # ---- 地面反弹。**这一条是必须的，不是补光**。
    #
    # 房间那边渲的时候有地板和墙在反弹（max_bounces=2），站在屋里的东西
    # 底下总有一层从地上弹回来的光。抠图这边周围什么都没有，只有直射 ——
    # 同样的灯、同样的距离、同样的曝光，渲出来却比它要贴进去的那间屋暗一大截，
    # 一贴上去就像一块黑影。
    #
    # 所以补一盏朝上的面光模拟地面反弹：位置在角色脚前，色偏水泥地的中性灰，
    # 能量按"混凝土反照率 0.25 x 直射"估的。**不是为了好看，是为了对得上**。
    a = area("bounce", (cam_loc[0] * 0.4, -1.2, 0.06), rot=(0, 0, 0),
             size=(2.6, 2.6), energy=9.0, color=(0.72, 0.74, 0.78),
             collection=gl)
    a.data.use_custom_distance = True
    a.data.cutoff_distance = 4.0


# ---------------------------------------------------------------- 建
def build(yaw_deg):
    """导模型 + 摆到原点 + 转到指定朝向 + 布光 + 架相机。返回 (holder, arm, cam)。"""
    reset()
    g, gl = group("char"), group("lights")
    # **必须 drop 掉那颗球**。`leopard-v5.glb` 里夹带一颗 2 米的多面球，
    # 比豹拉本体还大 —— `target_size` 会拿它当基准做归一化，结果是
    # 把球缩到 1.95 m、豹拉缩成一粒芝麻藏在球里。第一版就这么渲了 24 张
    # 纯球（`art/render/f4_baozi/idle_y000_00.png` 那一版）。
    #
    # 名单**从 build_char.py 的源码里抠**（见 `_drop_names()`），不 import 它 ——
    # `import build_char` 会连锁 import build_cam / build_vent / build_jumpscare，
    # 那几个模块级就在**建场景**，会把这儿刚建好的 collection 整个清掉，
    # 下一行 `collection.objects.link` 当场炸
    # 「ReferenceError: StructRNA of type Collection has been removed」。
    holder = import_model(FOLDER, loc=(0, 0, 0), collection=g, name="baozi",
                          file=GLB, target_size=HEIGHT, drop=_drop_names())
    if holder is None:
        raise SystemExit("[f4char] 没找到 %s/%s" % (FOLDER, GLB))
    # 模型默认脸朝 -Y（导入器的 Y-up 转换之后）。相机架在 -Y 那边看向 +Y，
    # 所以 yaw=0 就是"脸对着相机"。加的这个角度是**绕 Z 转模型**，
    # 不是转相机 —— 转相机的话光也跟着转，四档的受光就不一样了。
    holder.rotation_euler[2] += math.radians(yaw_deg)

    arm = None
    for o in bpy.data.objects:
        if o.type == "ARMATURE":
            arm = o
            break

    cam_loc = (0.0, -DIST, EYE)
    scene_light(gl, cam_loc)
    # 透视相机：焦距由**竖直**视角反算。
    #
    # **必须把 sensor_fit 钉成 VERTICAL**：Blender 默认是 AUTO，
    # 而 AUTO 会把 sensor_width 套到画面**长边**上 —— 这张图是竖的
    # (380x470)，AUTO 下 36 mm 量的就成了竖直方向，跟"36 是水平尺寸"
    # 这个默认理解正好相反。钉死之后 VFOV 这个数才真的是竖直视角，
    # 也才对得上下面写进 JSON 的每度像素数。
    focal = (36.0 / 2.0) / math.tan(math.radians(VFOV / 2.0))
    cam = camera(loc=cam_loc, look_at=(0.0, 0.0, HEIGHT * 0.52), focal=focal)
    cam.data.sensor_fit = "VERTICAL"
    cam.data.sensor_height = 36.0
    bpy.context.view_layer.update()
    return holder, arm, cam


def _action(arm, name):
    """把指定 action 挂到骨架上。挂不上就返回 None（调用方会退回静止姿势）。"""
    if arm is None:
        return None
    act = bpy.data.actions.get(name)
    if act is None:
        print("[f4char] !! glb 里没有 action「%s」，只能出静止帧" % name)
        return None
    if arm.animation_data is None:
        arm.animation_data_create()
    arm.animation_data.action = act
    # Blender 4.4 起 action 要挂 slot 才会生效（旧版没有这一层）
    try:
        slots = getattr(act, "slots", None)
        if slots:
            arm.animation_data.action_slot = slots[0]
    except Exception as e:                        # noqa: BLE001
        print("[f4char] action slot 挂不上（老版本 Blender？）:", e)
    return act


def foot_px(cam):
    """脚底中心 (0,0,0) 落在抠图里的像素。摆位就对这个点，不对图片中心。"""
    x, y, _z = project_px(( 0.0, 0.0, 0.0), scene=bpy.context.scene)
    return [round(x, 1), round(y, 1)]


# ---------------------------------------------------------------- 出图
def shoot(clip, preview=False):
    act_name, nfr = CLIPS[clip]
    w, h = ((CELL_W // 2, CELL_H // 2) if preview else (CELL_W, CELL_H))
    out = dict(clip=clip, action=act_name, frames=nfr, yaws=list(YAWS),
               cell=[w, h], vfov=VFOV, dist=DIST, anchor=None)
    for yaw in YAWS:
        _holder, arm, cam = build(yaw)
        sc = setup((w, h), samples=(16 if preview else SAMPLES),
                   engine="CYCLES", transparent=True, exposure=_exposure())
        sc.cycles.max_bounces = 2
        # 角色单独渲，没有房间挡光 —— 环境给 0，抠图边缘才干净
        world(color=(0.0, 0.0, 0.0), strength=0.0)
        act = _action(arm, act_name)
        f0, f1 = (act.frame_range if act else (0.0, 0.0))
        for i in range(nfr):
            # 循环动画**采样不取末帧**：Walk 的第 0 帧和第 32 帧是同一个姿势，
            # 两头都收进来的话循环时会卡一拍。所以按 i/nfr 而不是 i/(nfr-1)。
            fr = f0 + (f1 - f0) * (i / float(nfr))
            sc.frame_set(int(round(fr)))
            bpy.context.view_layer.update()
            if out["anchor"] is None:
                out["anchor"] = foot_px(cam)
            render("%s/%s_y%03d_%02d" % (OUT_DIR, clip, yaw, i))
    print("[f4char] %s 完成：%d 朝向 x %d 帧，锚点(脚底) %s"
          % (clip, len(YAWS), nfr, out["anchor"]))
    return out


def build_all(only=None, preview=False):
    clips = [c for c in (only or list(CLIPS)) if c in CLIPS]
    metas = {}
    for c in clips:
        metas[c] = shoot(c, preview=preview)
    p = os.path.join(_lib.RENDER, OUT_DIR, "_meta.json")
    os.makedirs(os.path.dirname(p), exist_ok=True)
    old = {}
    if os.path.exists(p):
        try:
            old = json.load(open(p, encoding="utf-8")).get("clips", {})
        except Exception:                          # noqa: BLE001
            old = {}
    old.update(metas)
    # 全景那边每度多少像素 —— 贴图缩放要用（见文件头）
    with open(p, "w", encoding="utf-8") as f:
        json.dump(dict(pano_ppd=960.0 / 120.0, clips=old), f,
                  ensure_ascii=False, indent=1)
    print("[f4char] -> %s（本轮 %s）" % (p, ", ".join(clips)))
    return metas


print("[build_f4_char] 已载入。build_all() / shoot('idle')")
