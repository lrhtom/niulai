# -*- coding: utf-8 -*-
"""
build_f6.py —— 6F 高层工作室的 13 个点位，3D 建模 + 全景渲染

    D:/blender.exe -b --python art/script/headless.py -- f6
    D:/blender.exe -b --python art/script/headless.py -- f6 ceo founder
    D:/blender.exe -b --python art/script/headless.py -- f6 preview     低采样小图，只看结构

几何唯一来源是 `floor6f_geom.py`。**一个尺寸都不许自己拍** —— 平面图、
手机地图、这批渲染三处必须是同一份数据，对不上就是三处打架。

## 这个文件几乎没有代码，是**故意的**

`build_f5.py` 那台机器（墙体分段 / 门框 / 闷盒 / 开关门 / 窗 / 顶灯 /
朝向解算 / 门可见性射线 / 全景渲染）**本来就是楼层无关的** ——
2026-09-07 把里面仅有的两处硬写的 `"f5"` 抽成了 `TAG`，
剩下的它只认 `G`（几何）和 `PROPS`（家具）两个入口。

所以这里只换四样：

    B.G             -> floor6f_geom
    B.PROPS         -> "f6_props"
    B.TAG           -> "f6"
    kind_of/HEIGHTS -> 这一层自己的房间分类和层高

**别把 build_f5 抄一份过来。** 那 1200 行里每一条都是被自检和渲染图逼出来的
（门被家具挡住、接缝切开门、贴地护栏、闷盒深度…），抄第二份意味着以后
每修一个坑要修两遍，而且一定会有一遍忘了修。

## 这一层跟 5F 的三点不同

### 1. 更高、更空

高层办公楼面：吊顶抬到 3.0（走廊 2.8），大办公室 3.2。5F 是宿舍，
标准间才 2.8、走廊 2.6。层高这一档差不多是"这层住人"和"这层办公"的分界。

### 2. 每间大办公室都有窗

南排四间全在南外墙上，`GLAZED_KINDS` 把它们和北带的茶水 / 会议室都放进去。
5F 那条"通道和楼梯厅一律挡黑"照旧 —— 长廊尽头透出街景一样出戏。

### 3. 首席研究员那间是**另一套配色**（用户令 2026-09-07）

「首席研究员办公室贴一个 logo_new.png，风格也往这方向靠」——
`logo/logo_new.png` 是 TG STUDIO 的标：**黑底 + 青色霓虹线条 + 同心几何**。
所以那一间的地墙顶、灯、家具全部走这一套（见 `f6_props.f6_chief`），
跟隔壁 CEO 那间的木饰面暖光是对撞的 —— 一条走廊上两种世界。
"""

import importlib
import os
import sys

sys.path.insert(0, r"D:/godot/project/exp/art/script")

import build_f5 as B                 # noqa: E402  —— 整台机器
importlib.reload(B)
import floor6f_geom as G             # noqa: E402
importlib.reload(G)


# ---------------------------------------------------------------- 层高（米）
## 比 5F 整体高一档：那是宿舍，这是高层办公楼面。
H_COR = 2.80        # 走廊：仍然比房间低，长廊才有纵深
H_HEAD = 3.00       # 北带（前台 / 茶水 / 会议室）
H_OFF = 3.20        # 南排四间大办公室
H_STAIR = 3.60      # 楼梯厅：本来就通到结构层高（跟 5F 同）
H_ELE = 2.80        # 电梯轿厢（跟 5F 同 —— 同一台电梯）

HEIGHTS = {"corr": H_COR, "stair": H_STAIR, "ele": H_ELE,
           "lobby": H_HEAD, "tea": H_HEAD, "board": H_HEAD,
           "ceo": H_OFF, "chief": H_OFF, "founder": H_OFF, "arch": H_OFF}

## 开窗的那几类。**通道和楼梯厅不开** —— 沿用 5F 那条：
## 长廊尽头透出街景，读起来像站在一楼。
## 档案室也不开：档案不见光，这是真实做法，也省得那面墙没处放柜子。
GLAZED_KINDS = {"ceo", "chief", "founder", "tea", "board"}


def kind_of(rid):
    """这间屋归哪一类 —— 决定层高、地面、灯、往里塞什么。"""
    if rid.startswith("cor"):
        return "corr"
    if rid in ("stw", "ste"):
        return "stair"
    return {"ele": "ele", "lobby": "lobby", "tea": "tea", "board": "board",
            "ceo": "ceo", "chief": "chief", "founder": "founder",
            "arch": "arch"}[rid]


## ## 每间屋的相机朝向（度），**渲完必须锁死在这儿**
##
## 跟 5F 那张表同一个规矩（见 `build_f5.HEADING_LOCK` 的说明）：
## `best_heading()` 是按"门都看得见、接缝不切门"解出来的，
## 但它依赖家具的摆位；家具一改，解出来的角度就会漂几度，
## 于是**已经渲好的那批图和门按钮的像素坐标全部对不上**。
##
## 所以流程是：第一次渲的时候留空 -> 跑完把打印出来的那一行抄进来 ->
## 以后一直用锁住的值。改了家具想重解，先清空这张表、重渲、再抄一次，
## 然后**必须**重跑 `export_f6_meta.py`。
## **2026-09-07 重建后清空了 9 间**：家具全换了位置，
## `best_heading()` 解出来的角度必然跟着变；留着旧值就是拿新家具配旧朝向，
## 门按钮的像素坐标也会跟着错。渲完把打印出来的那一行抄回来。
## 楼梯厅 / 电梯 / 档案室没动，值照旧。
HEADING_LOCK = {
    "stw": -133.25, "tea": -72.0, "ele": 138.07, "lobby": -24.0,
    "board": -21.0, "ste": 133.25,
    "corw": 26.82, "corc": 47.71, "core": 17.01,
    "ceo": -150.07, "chief": -171.25, "founder": 45.0,
    "arch": -151.47,
}
## ## 有四间是**手写的**，不是 `best_heading()` 解出来的（2026-09-07）
##
## `best_heading()` 只管一件事：**接缝别切开门**。它不知道屋里什么好看。
## 于是重建之后量了一遍"游戏里默认看到的那 160 度"（= 全景正中 1280 px）：
##
##     lobby    默认视野亮度 20.3   全图 26.9   最亮的一段在视野外
##     tea      默认视野亮度 19.5   全图 24.3   同上
##     board    默认视野亮度 21.9   全图 29.1   同上
##     founder  默认视野亮度 13.8   全图 18.3   同上
##
## 也就是说：一进屋正对着一面空墙 —— 接待台、吧台、长桌、那只玻璃展柜
## 全在视野外，要玩家自己转过去才看得见。前台还是**玩家落点**，
## 这一层的第一眼就是一面暗墙。
##
## 所以这四间改成**先把主角转到画面正中**（heading = 原值 - (主角所在列 - 1440)/8），
## 再往回退几度让开接缝，退到 `shoot()` 不再报「门被接缝切开」为止：
##
##     lobby   136.61 -> -24.00   接待台     （-17.89 时 corc 被切 3.6°，退 6°）
##     tea     136.63 -> -72.00   吧台
##     board  -139.99 -> -21.00   长桌 + 屏  （-15.37 时 core 被切 1.1°，退 6°）
##     founder -150.07 -> +45.00  玻璃展柜里那只牛来（连门一起收进视野）
##
## **"最亮的一列"只能当粗筛，定角度要按位置算。** tea 和 founder 头一次
## 就是照最亮列转的，结果两间转过去的都是**窗户**（夜里窗外路灯是全屋最亮的
## 一块），吧台和展柜还在视野外。按位置算的公式是：
##
##     图上偏角 yaw = degrees(atan2(x, y)) + heading      # x/y 是房间局部坐标
##     全景列    px  = (yaw / 360 + 0.5) * 2880
##
## 想让某个东西落到画面正中，就取 `heading = -degrees(atan2(x, y))`，
## 再检查每扇门的 |yaw| + 角半宽 < 180（不然接缝把门劈了，按钮就摆不成）。
## 相机在游戏里看 160 度、可转 ±99 度，所以**门不在默认视野里没关系**，
## 转得到就行；接缝那一条才是硬的。
##
## **改家具之后别直接重解这四个** —— 重解只会把它们退回"正对空墙"。
## 要重解就连"主角在哪一列"一起重量一遍（`art/script/qa_plan.py` 旁边那段
## 亮度统计，或者直接对全景取每列均值找最亮段）。
##
## 顺带一条实测：2026-09-07 那次重建把 9 间屋的家具全换了位置，
## 清空这张表重解之后，**13 个角度一个都没变**。
## 说明 `best_heading()` 实际是被"门在哪、接缝别切门"主导的，家具只是次要项
## —— 以后只挪家具、不动门的话，可以不必重解朝向。


def _install():
    """把 6F 那几样装进 build_f5 那台机器里。

    **每次调用都装一遍**：`headless.py` 里 `importlib.reload(B)` 会把
    build_f5 恢复成 5F 的默认值，装一次就走的话，第二次跑就渲成 5F 了。
    """
    B.G = G
    B.PROPS = "f6_props"
    B.TAG = "f6"
    B.kind_of = kind_of
    B.HEIGHTS = HEIGHTS
    B.GLAZED_KINDS = GLAZED_KINDS
    B.HEADING_LOCK = HEADING_LOCK
    # **ORDER 也得换。** 它是 build_f5 在模块级算好的 `list(G.ROOMS)`，
    # 只换 `G` 的话 `build_all()` 仍然照 5F 那 21 个 id 遍历 ——
    # 屏幕上刷一串「没有 wash 这间屋」，而 6F 自己的房间一间都没渲到。
    B.ORDER = list(G.ROOMS)


def build_one(rid, samples=None, res=None):
    _install()
    return B.build_one(rid, samples=samples, res=res)


def shoot(rid, do_render=True, preview=False):
    _install()
    return B.shoot(rid, do_render=do_render, preview=preview)


def build_all(only=None, do_render=True, preview=False):
    _install()
    return B.build_all(only=only, do_render=do_render, preview=preview)


print("[build_f6] 已载入。build_all() / shoot('ceo') / build_one('chief')")
