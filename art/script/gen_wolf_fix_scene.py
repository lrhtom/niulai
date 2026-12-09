# -*- coding: utf-8 -*-
"""gen_wolf_fix_scene.py —— 生成 floor_scene/f3/wolf_fix.tscn

    python art/script/gen_wolf_fix_scene.py

**这个场景是生成的**，别在编辑器里改结构 —— 改了会被下次重跑覆盖，改这个脚本。

## 为什么要生成而不是手摆

点狼的那个热区**必须跟渲出来的狼严丝合缝**。手摆的话每次重渲（改机位、
改站位）都要回去重调，而且调偏了不报错，只是「点了没反应」。
这里直接量 `wolf_fix_wolf.png` 的 **alpha 包围盒**，热区就是它 ——
重渲之后重跑一次，热区自动跟上。

机器人视角和监控那两层的 UI 加起来六十来个节点，手摆一次要很久，改一次全废。

## 三张图必须用同一套 transform

`wolf_fix.png`（房间）、`wolf_fix_wolf.png`（狼）、`wolf_twitch.png`（狼抽搐）
是**同一次渲染、同一个机位**出来的，所以在 Godot 里也必须同 position 同 scale，
差一像素就露馅。抽搐那张是运行时换上去的贴图（wolf_fix.gd 里 preload），
所以它不进 ExtResource，但**尺寸必须跟正常那张一样**，`verify()` 会核。

## 机器人视角那张是另一套画幅

用户令 2026-09-03「狼视觉可以上下左右移动，移动范围是视角大小的 1 倍」。
所以 `wolf_pov.png` 单独渲成 3840x2400，铺出来 5376x3360 —— 比视口的两倍
（5120x3200）还多出四边各 128 / 80 像素，那是留给抽搐抖动的余量。
这几个数跟 `render_wolf_fix.py` 的 POV_PX 绑死，对不上就报错。
"""

import os

from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
PROJ = os.path.dirname(os.path.dirname(HERE))
OUT = os.path.join(PROJ, "floor_scene", "f3", "wolf_fix.tscn")
SCENE_UID = "uid://ptxmaykfu8la"       # 保住原来的 uid，别让引用它的地方断链

IMG_W, IMG_H = 2048, 960
VW, VH = 2560, 1600
## 缩放：960 * 1.70 = 1632 >= 1600，正好铺满高度还留一点余量给呼吸晃动。
SCALE = 1.70
CX, CY = VW / 2.0, VH / 2.0

## 机器人视角：源图尺寸和铺放缩放。**跟 render_wolf_fix.POV_PX 是一对**。
POV_W, POV_H = 3840, 2400
POV_SCALE = 1.40
POV_DW, POV_DH = POV_W * POV_SCALE, POV_H * POV_SCALE     # 5376 x 3360

## 监控机身：跟值班室那台同一个模子、同一个缩放（1400x820 x 1.885），
## 只是**没有烤上去的丝印**。
MON_TEX = (1400, 820)
MON_SCALE = 1.885
MON_W, MON_H = MON_TEX[0] * MON_SCALE, MON_TEX[1] * MON_SCALE
## 玻璃开口在机身里的位置（机身局部像素）。数是从 main.tscn 的 display_screen
## 反推的：1280x720 的屏 x (0.935, 0.84)，中心比机身中心高 11.7 个原始像素。
GLASS_W = 1280 * 0.935 * MON_SCALE
GLASS_H = 720 * 0.84 * MON_SCALE
GLASS_CX = (MON_TEX[0] / 2.0 + 1.6) * MON_SCALE
GLASS_CY = (MON_TEX[1] / 2.0 - 11.7) * MON_SCALE
## 内容再往里收一圈，免得贴着玻璃边
INSET = 40.0
SCR_L = GLASS_CX - GLASS_W / 2.0 + INSET
SCR_T = GLASS_CY - GLASS_H / 2.0 + INSET
SCR_W = GLASS_W - INSET * 2.0
SCR_H = GLASS_H - INSET * 2.0

## 底边那条悬停条（升起 / 收起共用同一个位置，一次只露一条）
BAR_H = 96.0

BTN_W, BTN_H = 371, 130
SB_W, SB_H = BTN_W * 0.72, BTN_H * 0.72     # 屏上那种小一号的按钮
MON_ROWS = 4                                 # 任务描述页那四行读数

## 屏上三页的版面。**页从 PY 起算**，上面 TAB_H 那条是 tab 栏。
TAB_W, TAB_H, TAB_GAP = 420.0, 90.0, 16.0
PY = 110.0
PH = SCR_H - PY

## 四段训练小游戏。名字要跟 mon_pages.GAMES 一模一样（verify 会核）。
GAMES = ["game_data", "game_pre", "game_sft", "game_rlhf"]
## 数据准备那关：下面 5 个分类框（上面是一个大方框，牌随机撒在里头）
DATA_SLOTS = 5
## 预训练那关：**6 张手牌、一条 4 连**（用户令 2026-09-03 二次调整，
## 从 10 选 5 降到 6 选 4；再早一版是"5 条各自独立的对子"）。
## **要跟 game_pre.PICK / CHAIN 一模一样**，对不上就是有的格子连不上信号。
PRE_TILES = 6
PRE_CHAIN = 4
## 监督微调那关：画格子的正方形边长。**跟 game_sft.SIDE 是一对**，
## 两边对不上的话方块会铺出框外（或者缩在一角）。
SFT_SIDE = 740.0
## 人类偏好对齐那关：10 个空格
RLHF_SLOTS = 10

## 背景动图在不在。**没渲的时候退回静图**，而不是直接报错 ——
## 光有代码的一份 clone（没跑过 Blender）也该能生成出一个能跑的场景。
## 退回时会在末尾印一行很显眼的提醒，不会悄悄换掉。
ANIM_PNG = os.path.join(PROJ, "2d", "f3", "wolf_fix_anim.png")
ANIM_JSON = os.path.join(PROJ, "2d", "f3", "wolf_fix_anim.json")
HAS_ANIM = os.path.isfile(ANIM_PNG) and os.path.isfile(ANIM_JSON)

EXT = [
    ("Script", "res://code/floor3/wolf_fix.gd", "sroom"),
    ("Script", "res://code/floor3/wolf_pov.gd", "spov"),
    ("Script", "res://code/floor3/wolf_mon.gd", "smon"),
    # 背景优先用**动图**（16 帧雪碧图，后墙那排机器的灯在变色，
    # 用户令 2026-09-03）；没渲出来就退回同机位的静图。
    ("Texture2D", "res://2d/f3/wolf_fix_anim.png" if HAS_ANIM
     else "res://2d/f3/wolf_fix.png", "bg"),
    ("Texture2D", "res://2d/f3/wolf_fix_wolf.png", "wolf"),
    ("Texture2D", "res://2d/f3/wolf_pov.png", "pov"),
    # 机身用**不带丝印**的那张（art/script/post_wolf_mon_frame.py 出的）。
    # 值班室那张 2d/ui/monitor/frame.png 上烤着 CAM SYSTEM / REC /
    # B1 NIGHT WATCH —— B1 在 3F 是错的，而且烤字改不了也翻不了。
    # 那几行改由下面的 Label 写，走 tr()。
    ("Texture2D", "res://2d/f3/mon_frame.png", "mon"),
    ("Shader", "res://2d/f3/robot_view.gdshader", "shd"),
    ("Texture2D", "res://2d/ui/button/dlg_normal.png", "btn"),
    ("Texture2D", "res://2d/ui/button/dlg_hover.png", "btnhv"),
    # **不用 2d/ui/button/tab_*.png** —— 那两张上烤着 "CAMERAS"，
    # 是值班室监控专用的；压在我的 Label 底下两层字会糊成一团。
    ("Texture2D", "res://2d/f3/mon_tab_off.png", "taboff"),
    ("Texture2D", "res://2d/f3/mon_tab_on.png", "tabon"),
    ("Script", "res://code/floor3/mon_pages.gd", "spages"),
    ("Script", "res://code/floor3/game_data.gd", "sgd"),
    ("Script", "res://code/floor3/game_pre.gd", "sgp"),
    ("Script", "res://code/floor3/game_sft.gd", "sgs"),
    ("Script", "res://code/floor3/game_rlhf.gd", "sgr"),
    # 屏幕雪花。**用值班室那套现成的**（2d/fx/static/heavy_*），
    # 四张 1280x720，wolf_mon 里 preload 另外三张轮换。
    ("Texture2D", "res://2d/fx/static/heavy_00.png", "snow"),
]

## 这些不进场景（脚本里 preload 的），但缺了会在运行时炸，所以照样核一遍。
NEED = [
    "2d/f3/wolf_fix.png",              # 背景静图：动图的机位参考 / 兜底
    "2d/f3/wolf_twitch.png",
    "2d/f3/virus_a.png",
    "2d/f3/virus_b.png",
    "2d/f3/card_x.png",
    "2d/fx/jumpscare/wolf.png",
    "2d/fx/static/heavy_01.png",
    "2d/fx/static/heavy_02.png",
    "2d/fx/static/heavy_03.png",
    "audio/sfx/cam_up_down.ogg",
    # 数据准备那关的五张牌面 —— game_data.gd 按 key 现 load，
    # 所以不进 ExtResource，但缺一张就是一张空白牌。
    "2d/ui/portrait/niulai.png",
    "2d/ui/portrait/cats.png",
    "2d/ui/portrait/wolf.png",
    "2d/ui/portrait/cow.png",
    "2d/ui/portrait/snack.png",
    # 下班之后跳的那一页
    "shift_win.tscn",
    "code/floor3/mon_card.gd",
    "code/floor3/mon_bin.gd",
]


def res(tag):
    for i, (_t, _p, t) in enumerate(EXT):
        if t == tag:
            return 'ExtResource("%d_%s")' % (i + 1, t)
    raise KeyError(tag)


def anim_meta():
    """读背景动画的索引；没渲就返回 None。

    **hframes / vframes 只有这一个来源** —— 场景和 wolf_fix.gd 都照它写，
    三处才不会各说各话。"""
    if not HAS_ANIM:
        return None
    import json
    with open(ANIM_JSON, encoding="utf-8") as f:
        return json.load(f)


def png_size(rel):
    p = os.path.join(PROJ, rel.replace("/", os.sep))
    if not os.path.isfile(p):
        raise SystemExit("没有 %s —— 先跑 blender 的 wolffix 任务" % rel)
    return Image.open(p).size


def wolf_box():
    """量狼那张图的 alpha 包围盒（图片像素）。点击热区就是它。"""
    p = os.path.join(PROJ, "2d", "f3", "wolf_fix_wolf.png")
    im = Image.open(p).convert("RGBA")
    if im.size != (IMG_W, IMG_H):
        raise SystemExit("狼那张是 %s，跟约定的 %dx%d 对不上"
                         % (im.size, IMG_W, IMG_H))
    bb = im.split()[3].getbbox()
    if bb is None:
        raise SystemExit("狼那张全透明 —— 抠图那一遍出问题了")
    return bb


def build():
    x0, y0, x1, y1 = wolf_box()
    L = []
    n_sub = 2                                   # ShaderMaterial + tab 的 ButtonGroup
    L.append('[gd_scene load_steps=%d format=3 uid="%s"]'
             % (1 + len(EXT) + n_sub, SCENE_UID))
    L.append("")
    for i, (typ, path, tag) in enumerate(EXT):
        L.append('[ext_resource type="%s" path="%s" id="%d_%s"]'
                 % (typ, path, i + 1, tag))
    L.append("")
    L.append('[sub_resource type="ShaderMaterial" id="FX"]')
    L.append("shader = " + res("shd"))
    L.append("")
    # 三个 tab 必须互斥。**没有 ButtonGroup 的 toggle 按钮会各按各的**，
    # 表现是两页同时亮着（f3 手机那两个 tab 翻过这个车）。
    L.append('[sub_resource type="ButtonGroup" id="TABS"]')
    L.append("")

    def node(name, typ, parent, extra=None):
        L.append('[node name="%s" type="%s" parent="%s"]' % (name, typ, parent))
        for e in extra or []:
            L.append(e)
        L.append("")

    def ctl(name, parent, l, t, r, b, filt=2, script=None):
        """一个 Control。`script` 给的是 EXT 里的 tag。

        脚本那一行**必须跟在属性里一起写**，不能等 node() 收尾之后再 append ——
        中间会多出一个空行。Godot 照样解析得了，但接下来任何一个
        "脚本定义的属性要排在 script 后面" 的检查都会被那个空行绊到。
        """
        ex = ["offset_left = %g" % l, "offset_top = %g" % t,
              "offset_right = %g" % r, "offset_bottom = %g" % b,
              "mouse_filter = %d" % filt]
        if script:
            ex.append("script = " + res(script))
        node(name, "Control", parent, ex)

    def label(name, parent, l, t, r, b, align=0, valign=None):
        """一行字。`valign` 给 1 = 在框里垂直居中。

        **默认是顶对齐**（Godot 的默认）—— 大多数地方要的就是顶对齐，
        因为一行字的框是按行高给的。但**框比字大很多**的时候必须显式居中，
        不然字贴着上沿、下面一大片空，读起来像"这个框是空的"
        （偏好对齐那十个格子就是这么被误读的）。
        """
        ex = ["offset_left = %g" % l, "offset_top = %g" % t,
              "offset_right = %g" % r, "offset_bottom = %g" % b,
              "horizontal_alignment = %d" % align,
              "autowrap_mode = 2", "mouse_filter = 2"]
        if valign is not None:
            ex.append("vertical_alignment = %d" % valign)
        node(name, "Label", parent, ex)

    def rect(name, parent, l, t, w, h, col):
        node(name, "ColorRect", parent, [
            "offset_left = %g" % l, "offset_top = %g" % t,
            "offset_right = %g" % (l + w), "offset_bottom = %g" % (t + h),
            "color = %s" % col, "mouse_filter = 2"])

    def texbtn(name, parent, l, t, w, h, cap=True, cap_base=None):
        node(name, "TextureButton", parent, [
            "offset_left = %g" % l, "offset_top = %g" % t,
            "offset_right = %g" % (l + w), "offset_bottom = %g" % (t + h),
            "focus_mode = 0",
            "texture_normal = " + res("btn"), "texture_hover = " + res("btnhv"),
            "ignore_texture_size = true", "stretch_mode = 0"])
        if cap:
            # 字**挂在按钮里面**（不是并排的兄弟）：按钮一挪字跟着走。
            # 竖直位置按中文那档（48px）居中：(h - 48) / 2。
            top = (h - 48.0) / 2.0 if cap_base is None else cap_base
            label("cap", parent + "/" + name, 0, top, w, top + 52, align=1)

    def tab(name, parent, l, t, w, h, on=False):
        node(name, "TextureButton", parent, [
            "offset_left = %g" % l, "offset_top = %g" % t,
            "offset_right = %g" % (l + w), "offset_bottom = %g" % (t + h),
            "focus_mode = 0", "toggle_mode = true"]
            + (["button_pressed = true"] if on else []) + [
            'button_group = SubResource("TABS")',
            "texture_normal = " + res("taboff"),
            "texture_pressed = " + res("tabon"),
            "texture_hover = " + res("tabon"),
            "ignore_texture_size = true", "stretch_mode = 0"])
        label("cap", parent + "/" + name, 0, (h - 48.0) / 2.0, w,
              (h - 48.0) / 2.0 + 52, align=1)

    def plate(name, parent, l, t, w, h, col):
        """一块底板 + 一个居中的 cap Label 的按钮（成语牌、格子那种）。"""
        node(name, "Button", parent, [
            "offset_left = %g" % l, "offset_top = %g" % t,
            "offset_right = %g" % (l + w), "offset_bottom = %g" % (t + h),
            "focus_mode = 0", "flat = true"])
        rect("bgc", parent + "/" + name, 0, 0, w, h, col)
        label("cap", parent + "/" + name, 0, (h - 48.0) / 2.0, w,
              (h - 48.0) / 2.0 + 52, align=1)

    # ---------------------------------------------------------------- 根
    L.append('[node name="WolfFix" type="Node2D"]')
    L.append("script = " + res("sroom"))
    L.append("")

    node("cam", "Camera2D", ".", ["position = Vector2(%g, %g)" % (CX, CY)])
    # 房间和狼**同 position 同 scale** —— 同一次渲染出来的，差一像素就露馅。
    # 背景多两行 hframes/vframes：它是雪碧图，一格才是一帧（2048x960）。
    am = anim_meta()
    for nm, tag in (("bg", "bg"), ("wolf", "wolf")):
        ex = ["position = Vector2(%g, %g)" % (CX, CY),
              "scale = Vector2(%g, %g)" % (SCALE, SCALE)]
        if nm == "bg" and am:
            ex += ["hframes = %d" % int(am["cols"]),
                   "vframes = %d" % int(am["rows"])]
        ex.append("texture = " + res(tag))
        node(nm, "Sprite2D", ".", ex)
    # 热区**挂在 wolf 底下**：跟着它的待机浮动和相机呼吸一起走。
    # 偏移是图片像素、相对贴图中心（Sprite2D 是居中的），父节点的 scale 会自动乘上。
    node("hit", "Button", "wolf", [
        "offset_left = %g" % (x0 - IMG_W / 2.0),
        "offset_top = %g" % (y0 - IMG_H / 2.0),
        "offset_right = %g" % (x1 - IMG_W / 2.0),
        "offset_bottom = %g" % (y1 - IMG_H / 2.0),
        "focus_mode = 0", "flat = true",
        "modulate = Color(1, 1, 1, 0)"])          # 透明但照样收鼠标

    # ---------------------------------------------------------------- 屋内 HUD
    node("hud", "CanvasLayer", ".", ["layer = 5"])
    # 行高按**中文那一档**给：I18n 把 base 换算成 96/56 倍再吸到 12 的整数倍，
    # base 52 -> 84px、30 -> 48px。按英文档的 base 值留高度就会串行（实测串过）。
    label("title", "hud", 110, 68, 1400, 172)
    label("hint", "hud", 110, 186, 1900, 244)
    # **没有「离开」按钮**（用户令 2026-09-03「取消离开按钮」）。
    # 回 3F 的出口挪进了监控那一页（下面的 mon/panel/body/screen/back）。

    # ---------------------------------------------------------------- 监控
    #
    # layer 8：压在屋子和 HUD（5）上面，但在机器人视角（10）下面 ——
    # 人钻进机体之后，监控该被整个盖住。
    node("mon", "CanvasLayer", ".", ["layer = 8", "script = " + res("smon")])
    # panel 的 y 就是「升到位」的位置（脚本读 position.y 当 _y_in），
    # 收起来的位置由脚本按视口高度现算。
    ctl("panel", "mon", 0, 0, VW, VH)
    node("body", "TextureRect", "mon/panel", [
        "offset_left = %g" % ((VW - MON_W) / 2.0),
        "offset_top = %g" % ((VH - MON_H) / 2.0),
        "offset_right = %g" % ((VW - MON_W) / 2.0 + MON_W),
        "offset_bottom = %g" % ((VH - MON_H) / 2.0 + MON_H),
        "expand_mode = 1", "stretch_mode = 0",
        # STOP：机身要**挡住**底下那只狼的热区。
        # 判定另外还在 wolf_fix._enter_wolf() 里写死了一份，两道都要有。
        "mouse_filter = 0",
        "texture = " + res("mon")])
    # ---------------------------------------------------------------- 屏上三页
    #
    # screen 挂 mon_pages.gd：tab 栏 + 任务描述 / 训练任务 / 下班 三页 +
    # 四段训练小游戏。**节点名跟 mon_pages / game_* 里写的路径一一对应**，
    # 改名字要两边一起改，下面 verify() 会核关键的那几个。
    # ---- 机身上的丝印。**是 Label 不是烤进贴图的**（memory/ui-text-label-i18n）。
    #
    # 位置从 post_monitor.py 里那几行的像素坐标换算：源图 1400x820，
    # 机身放大 MON_SCALE 倍，所以 body 局部坐标 = 源像素 x 1.885。
    #   CAM SYSTEM  (140, 54)  -> (264, 102)    绿灯右边
    #   REC         (1228, 56) -> (2315, 106)   红灯左边，右对齐
    #   铭牌        (750, 747) -> (1414, 1408)  居中
    #   通道号      (1296,712) -> (2443, 1342)  右对齐
    label("f_sys", "mon/panel/body", 250, 84, 1100, 152)
    label("f_rec", "mon/panel/body", 1700, 88, 2320, 156, align=2)
    label("f_plate", "mon/panel/body", 700, 1382, 2130, 1450, align=1)
    label("f_ch", "mon/panel/body", 1980, 1322, 2452, 1382, align=2)

    ctl("screen", "mon/panel/body", SCR_L, SCR_T, SCR_L + SCR_W, SCR_T + SCR_H,
        script="spages")
    S = "mon/panel/body/screen"

    # ---- tab 栏
    ctl("tabs", S, 0, 0, SCR_W, TAB_H)
    for i in range(3):
        # 第一个 tab 开局就按下去 —— mon_pages 的 _tab 默认也是 0，
        # 不按下的话画面上三个 tab 都是灭的，而内容却是第一页，读着像坏了。
        tab("t%d" % i, S + "/tabs", i * (TAB_W + TAB_GAP), 0, TAB_W, TAB_H,
            on=(i == 0))

    # ---- 任务描述
    #
    # 机体那四行读数放这一页（原来占着整个屏）：这一页本来就是
    # "现在什么情况、要你干什么"，读数搁这儿比单开一页合适。
    ctl("page_brief", S, 0, PY, SCR_W, SCR_H)
    label("title", S + "/page_brief", 0, 0, 1400, 88)
    for i in range(4):
        label("l%d" % i, S + "/page_brief", 0, 100 + i * 58, SCR_W - 40,
              100 + i * 58 + 54)
    label("pay", S + "/page_brief", 0, 348, 1600, 404)
    ctl("rows", S + "/page_brief", 0, 470, SCR_W, 470 + MON_ROWS * 72)
    for i in range(MON_ROWS):
        ctl("r%d" % i, S + "/page_brief/rows", 0, i * 72, 2000, i * 72 + 60)
        label("nm", S + "/page_brief/rows/r%d" % i, 0, 0, 700, 56)
        label("val", S + "/page_brief/rows/r%d" % i, 740, 0, 1400, 56)

    # ---- 训练任务（四段的菜单）
    ctl("page_train", S, 0, PY, SCR_W, SCR_H)
    label("title", S + "/page_train", 0, 0, 1400, 88)
    label("hint", S + "/page_train", 0, 96, SCR_W - 40, 150)
    ctl("rows", S + "/page_train", 0, 180, SCR_W, 180 + 4 * 120)
    for i in range(4):
        ctl("g%d" % i, S + "/page_train/rows", 0, i * 120, 2000, i * 120 + 96)
        label("nm", S + "/page_train/rows/g%d" % i, 0, 0, 820, 56)
        label("st", S + "/page_train/rows/g%d" % i, 860, 0, 1240, 56)
        texbtn("btn", S + "/page_train/rows/g%d" % i, 1320, -14, SB_W, SB_H)
    label("prog", S + "/page_train", 0, 664, 1400, 720)

    # ---- 下班
    ctl("page_off", S, 0, PY, SCR_W, SCR_H)
    label("title", S + "/page_off", 0, 0, 1400, 88)
    label("note", S + "/page_off", 0, 110, SCR_W - 40, 230)
    texbtn("btn", S + "/page_off", (SCR_W - BTN_W) / 2.0, 400, BTN_W, BTN_H)

    # ================================================================ 四段训练
    #
    # 每一关一个 Control，都挂在 screen 底下、默认藏着（mon_pages 开关）。
    # **三颗小按钮的横向排布是共用的**：返回 / 主操作 / 收尾，右上角一排。
    B1, B2, B3 = 1290.0, 1587.0, 1884.0

    def game(name, tag, back_x=None, back_w=None, hint_w=1240):
        """四关共用的抬头。**行高按中文那档给**（base 34 -> 60px、24 -> 36px），
        而且提示留够两行 —— 中文提示比英文长得多，一行框会把后半句切掉。

        `back_x/back_w/hint_w` 是给按钮特别宽的那一关留的口子
        （数据准备那关的「完成采集和分类」有 7 个汉字 = 336 像素）。
        """
        ctl(name, S, 0, PY, SCR_W, SCR_H, script=tag)
        label("title", S + "/" + name, 0, 0, 1000, 80)
        label("hint", S + "/" + name, 0, 92, hint_w, 192)
        label("msg", S + "/" + name, 0, 198, hint_w, 252)
        texbtn("back", S + "/" + name, back_x if back_x else B1, 0,
               back_w if back_w else SB_W, SB_H)

    # ---- 数据准备与处理
    #
    # 这一关的三颗按钮**比别处宽**：完成那颗写的是「完成采集和分类」
    # （用户令 2026-09-04），7 个汉字 x 48px = 336 像素，
    # 按通用的 267 宽会被切成「完成采集和分」。所以三颗一起往左挪、各自加宽，
    # 提示也跟着收窄到 1140 免得压到按钮下面。
    G = S + "/game_data"
    game("game_data", "sgd", back_x=1180, back_w=220, hint_w=1140)
    texbtn("collect", G, 1420, 0, 260, SB_H)
    texbtn("finish", G, 1700, 0, 420, SB_H)
    # 上格：5 个空位。牌是运行时建的（牌面上一个字都没有，见 game_data.gd）。
    # **一个大方框**，牌随机撒在里头（用户令 2026-09-03 改，原来是 5 个固定槽位）。
    # 底板是它的**兄弟**不是子节点：game_data 拿 `board.get_child_count() == 0`
    # 当"这一批处理完了"的判据（收集按钮就看这个），底板塞在里面的话
    # 那个框永远不空，收集按钮再也不会亮 —— 而且不报错。
    rect("boardbg", G, 0, 264, SCR_W, 400, "Color(0.06, 0.10, 0.12, 0.85)")
    ctl("board", G, 0, 264, SCR_W, 264 + 400, filt=2)
    # 下面：5 个分类框。**mouse_filter 必须是 STOP**，IGNORE 的 Control
    # 收不到拖放回调（表现是"拖过去松手，牌弹回原处"，还不报错）。
    ctl("bins", G, 0, 686, SCR_W, 950)
    for i in range(DATA_SLOTS):
        ctl("b%d" % i, G + "/bins", 40 + i * 432, 0, 40 + i * 432 + 380, 258,
            filt=0)
        rect("bgc", G + "/bins/b%d" % i, 0, 0, 380, 258,
             "Color(0.09, 0.16, 0.18, 0.9)")
        node("icon", "TextureRect", G + "/bins/b%d" % i, [
            "offset_left = 135", "offset_top = 8",
            "offset_right = 245", "offset_bottom = 118",
            "expand_mode = 1", "stretch_mode = 0", "mouse_filter = 2"])
        label("nm", G + "/bins/b%d" % i, 0, 124, 380, 176, align=1)
        label("cnt", G + "/bins/b%d" % i, 0, 182, 380, 240, align=1)

    # ---- 预训练阶段（成语接龙）
    G = S + "/game_pre"
    game("game_pre", "sgp")
    texbtn("probe", G, B3, 0, SB_W, SB_H)
    # 手牌**一行排开**：只有 6 张，摆成一行就是"你手上这些"，
    # 比分两行更好扫。6 x 340 + 5 x 18 的间距 = 2130，落在 2176 的内容区里。
    ctl("pool", G, 0, 300, SCR_W, 400)
    for i in range(PRE_TILES):
        plate("p%d" % i, G + "/pool", 24 + i * 358, 0, 340, 96,
              "Color(0.10, 0.18, 0.20, 0.92)")
    # 一条 4 连：四个格子横着排，中间三个箭头。**箭头接上就变绿**，
    # 所以不用再给每一节配一个对勾节点。
    #   4 x 380 + 3 x 60 = 1700，居中放，两边各留 238
    ctl("chain", G, 0, 520, SCR_W, 670)
    for i in range(PRE_CHAIN):
        plate("s%d" % i, G + "/chain", 238 + i * 440, 0, 380, 96,
              "Color(0.06, 0.11, 0.13, 0.92)")
        if i < PRE_CHAIN - 1:
            label("a%d" % i, G + "/chain", 624 + i * 440, 22,
                  624 + i * 440 + 48, 86, align=1)

    # ---- 监督微调阶段（找不同）
    G = S + "/game_sft"
    game("game_sft", "sgs")
    texbtn("finish", G, B3, 0, SB_W, SB_H)
    # 关卡数摆在格子右边。**不能放 1290** —— 格子是 740 宽、居中，
    # 右沿落在 1458，1290 正好压在格子上。
    label("lv", G, 1500, 198, 2140, 256)
    # 方块是运行时铺的（只有颜色，没有字）。这个框就是 game_sft.SIDE 那个正方。
    ctl("grid", G, (SCR_W - SFT_SIDE) / 2.0, 200,
        (SCR_W - SFT_SIDE) / 2.0 + SFT_SIDE, 200 + SFT_SIDE)

    # ---- 人类偏好对齐
    G = S + "/game_rlhf"
    game("game_rlhf", "sgr")
    texbtn("finish", G, B3, 0, SB_W, SB_H)
    label("tgt_lbl", G, 1290, 198, 1620, 256)
    label("tgt", G, 1650, 186, 1900, 282)
    # 十个空格：底板和数字**是平级的两个节点**，不套容器 ——
    # 套一层的话容器和 Label 都想叫 d0，重名会被 Godot 悄悄改名，
    # 脚本再按 `slots/d0` 去找就找不着了。
    ctl("slots", G, 0, 320, SCR_W, 520)
    for i in range(RLHF_SLOTS):
        rect("bg%d" % i, G + "/slots", 90 + i * 200, 0, 160, 200,
             "Color(0.07, 0.12, 0.14, 0.9)")
        # 数字**占满整个格子并且上下左右都居中** —— 原来是 52..168 顶对齐，
        # 字贴在上沿、底下空着一大截，玩家读成"停对了但格子里什么都没有"。
        label("d%d" % i, G + "/slots", 90 + i * 200, 0, 90 + i * 200 + 160, 200,
              align=1, valign=1)
    # 转轮：**不用 plate()** —— 那个会在正中放一个 cap，跟大数字叠在一起。
    # 这儿数字在上、「停」在下，各占各的。
    node("reel", "Button", G, [
        "offset_left = %g" % ((SCR_W - 420) / 2.0), "offset_top = 600",
        "offset_right = %g" % ((SCR_W - 420) / 2.0 + 420),
        "offset_bottom = 860",
        "focus_mode = 0", "flat = true"])
    rect("bgc", G + "/reel", 0, 0, 420, 260, "Color(0.10, 0.18, 0.20, 0.95)")
    label("num", G + "/reel", 0, 26, 420, 146, align=1)
    label("cap", G + "/reel", 0, 176, 420, 232, align=1)

    # ---- 底边那两条悬停条。**不在 panel 底下**，所以不跟着机身滑走；
    #      而且排在 panel 后面 = 画在机身上面 = 升起来了也还能悬停。
    #      两条**重叠在同一个位置**：一次只露一条，那个点当下是"升起"还是
    #      "收起"由状态决定（跟 cam_yunque 那台一样）。
    ctl("bars", "mon", 0, 0, VW, VH)
    for nm, col in (("bar_up", "Color(0.09, 0.16, 0.18, 0.86)"),
                    ("bar_dn", "Color(0.16, 0.1, 0.09, 0.86)")):
        # 父路径要写全 `mon/bars` —— .tscn 的 parent 是**从根算起**的路径，
        # 写成 "bars" 的话 Godot 找不到父节点，会静默把这几个子节点丢掉
        # （只在 stderr 留一句 "Parent path ... has vanished"）。
        node(nm, "Button", "mon/bars", [
            "offset_left = 0", "offset_top = %g" % (VH - BAR_H),
            "offset_right = %g" % VW, "offset_bottom = %g" % VH,
            "focus_mode = 0", "flat = true"])
        rect("bgc", "mon/bars/" + nm, 0, 0, VW, BAR_H, col)
        rect("edge", "mon/bars/" + nm, 0, 0, VW, 3,
             "Color(0.91, 0.66, 0.36, 0.75)")
        label("cap", "mon/bars/" + nm, 0, 24, VW, BAR_H - 12, align=1)

    # ---------------------------------------------------------------- 机器人视角
    node("pov", "CanvasLayer", ".", ["layer = 10", "script = " + res("spov")])
    # view 是**会滑的那一层**：大图 + 病毒都在里头，脚本每帧给它 -look。
    ctl("view", "pov", 0, 0, VW, VH)
    node("shot", "TextureRect", "pov/view", [
        "offset_left = %g" % ((VW - POV_DW) / 2.0),
        "offset_top = %g" % ((VH - POV_DH) / 2.0),
        "offset_right = %g" % ((VW - POV_DW) / 2.0 + POV_DW),
        "offset_bottom = %g" % ((VH - POV_DH) / 2.0 + POV_DH),
        # expand_mode 1 = IGNORE_SIZE（让矩形说了算），stretch_mode 0 = SCALE。
        # 矩形跟贴图**同比例**（1.6），所以 SCALE 不会变形，也不像
        # KEEP_ASPECT_COVERED 那样偷偷裁掉边。
        "expand_mode = 1", "stretch_mode = 0",
        # STOP：机器人视角要吃掉落空的点击，不然会穿到底下那只狼的热区上。
        "mouse_filter = 0",
        "texture = " + res("pov")])
    # 病毒按钮运行时建在这儿（wolf_pov.gd）。排在 shot 后面 = 画在上面 =
    # 也先于 shot 拿到点击。
    ctl("virus", "pov/view", 0, 0, VW, VH)

    # ---- 信号雪花（用户令 2026-09-03 更正：雪花是**狼的视角**上的，
    #      不是控制面板上的）。病毒 >=2 开始闪，越多越频越长。
    #
    # **夹在 view 和 fx 中间**：这样雪花也会吃到下面那层滤镜（色差 / 扫描线 /
    # 染色），读作"这台机器的光学信号在坏"；而 ui（准星、计数、按钮）在 fx
    # 上面，保持干净 —— HUD 是焊在机体上的，坏的是眼睛不是仪表。
    #
    # mouse_filter = 2：它只是一层皮，不能挡住底下的病毒按钮。
    node("snow", "TextureRect", "pov", [
        "offset_right = %g" % VW, "offset_bottom = %g" % VH,
        "expand_mode = 1", "stretch_mode = 0", "mouse_filter = 2",
        "modulate = Color(1, 1, 1, 0.55)",
        "visible = false",
        "texture = " + res("snow")])

    # 滤镜盖满整屏。它读 screen_texture，所以**必须排在 view 后面**（画在上面）；
    # 排在 ui 前面 = 只滤画面不滤字，字才清楚。
    node("fx", "ColorRect", "pov", [
        "offset_right = %g" % VW, "offset_bottom = %g" % VH,
        "material = SubResource(\"FX\")", "mouse_filter = 2"])
    ctl("ui", "pov", 0, 0, VW, VH)

    label("title", "pov/ui", 110, 68, 1300, 172)
    label("unit", "pov/ui", 110, 186, 1300, 240)
    label("status", "pov/ui", 110, 248, 1300, 304)
    label("optic", "pov/ui", VW - 700, 84, VW - 110, 132, align=2)
    label("hint", "pov/ui", 110, VH - 230, 1900, VH - 176)
    label("warn", "pov/ui", 110, VH - 166, 1900, VH - 112)

    # 准星：中间一个十字，读作「这是台机器在看」
    rect("cross_h", "pov/ui", CX - 46, CY - 2, 92, 4, "Color(0.55, 0.95, 0.9, 0.5)")
    rect("cross_v", "pov/ui", CX - 2, CY - 46, 4, 92, "Color(0.55, 0.95, 0.9, 0.5)")
    # 四角框
    M, LN, TH = 70, 190, 6
    C = "Color(0.55, 0.95, 0.9, 0.42)"
    for i, (bx, by, sx, sy) in enumerate((
            (M, M, 1, 1), (VW - M, M, -1, 1),
            (M, VH - M, 1, -1), (VW - M, VH - M, -1, -1))):
        rect("br%dh" % i, "pov/ui", bx if sx > 0 else bx - LN,
             by if sy > 0 else by - TH, LN, TH, C)
        rect("br%dv" % i, "pov/ui", bx if sx > 0 else bx - TH,
             by if sy > 0 else by - LN, TH, LN, C)

    texbtn("exit", "pov/ui", VW - BTN_W - 90, VH - BTN_H - 80, BTN_W, BTN_H)

    return "\n".join(L) + "\n", (x0, y0, x1, y1)


def verify(txt):
    """段序、引用、脚本属性顺序、画幅 —— 跟 gen_f3_scene 同一套。"""
    import re
    bad = []
    order = {"[gd_scene": 0, "[ext_resource": 1, "[sub_resource": 2, "[node": 3}
    cur = -1
    for ln in txt.split("\n"):
        for pre, rank in order.items():
            if ln.startswith(pre):
                if rank < cur:
                    bad.append("段序错了：%s" % ln[:40])
                cur = max(cur, rank)
    defined = set(re.findall(r'\[sub_resource type="[^"]+" id="([^"]+)"\]', txt))
    for m in re.finditer(r'SubResource\("([^"]+)"\)', txt):
        if m.group(1) not in defined:
            bad.append("引用了不存在的 SubResource %s" % m.group(1))
    for m in re.finditer(r'ExtResource\("([^"]+)"\)', txt):
        if 'id="%s"]' % m.group(1) not in txt:
            bad.append("引用了不存在的 ExtResource %s" % m.group(1))
    for _t, path, _tag in EXT:
        if not os.path.isfile(os.path.join(PROJ, path.replace("res://", ""))):
            bad.append("缺资源 %s" % path)
    for rel in NEED:
        if not os.path.isfile(os.path.join(PROJ, rel.replace("/", os.sep))):
            bad.append("缺资源 %s（脚本里 preload 的）" % rel)

    # 画幅：同机位那两张狼必须一样大，机器人视角那张必须是约定的大画幅
    tw = png_size("2d/f3/wolf_twitch.png")
    if tw != (IMG_W, IMG_H):
        bad.append("wolf_twitch.png 是 %s，跟正常那张 %dx%d 对不上 —— "
                   "换贴图时会跳一下" % (tw, IMG_W, IMG_H))
    # 背景动图：一格必须正好是静图那么大，不然狼跟背景对不上
    am = anim_meta()
    if am:
        sheet = png_size("2d/f3/wolf_fix_anim.png")
        want = (IMG_W * int(am["cols"]), IMG_H * int(am["rows"]))
        if sheet != want:
            bad.append("wolf_fix_anim.png 是 %s，按 %d 列 x %d 行该是 %s"
                       % (sheet, am["cols"], am["rows"], want))
        if tuple(am.get("frame", [0, 0])) != (IMG_W, IMG_H):
            bad.append("动图单帧是 %s，跟静图 %dx%d 对不上 —— 狼会跟背景错位"
                       % (am.get("frame"), IMG_W, IMG_H))
        if int(am["cols"]) * int(am["rows"]) < int(am["n"]):
            bad.append("%d 列 x %d 行装不下 %d 帧"
                       % (am["cols"], am["rows"], am["n"]))

    pv = png_size("2d/f3/wolf_pov.png")
    if pv != (POV_W, POV_H):
        bad.append("wolf_pov.png 是 %s，要 %dx%d —— 重跑 "
                   "`headless.py -- wolffix pov`" % (pv, POV_W, POV_H))
    # 「移动范围 = 视角大小的 1 倍」：铺出来必须至少是视口的两倍，还要留抖动余量
    if POV_DW < VW * 2 or POV_DH < VH * 2:
        bad.append("机器人视角铺出来才 %gx%g，不到视口的两倍 —— 滑不满一个视角"
                   % (POV_DW, POV_DH))

    # 按钮清点。**一颗一颗数出来的**，改版面时对不上就会报，
    # 比"看起来还行"靠谱：
    #   1  机器人视角的「断开连接」
    #   3  屏上三个 tab
    #   4  训练页四段的「进入」
    #   1  下班
    #   3  数据准备：返回 / 数据收集 / 完成分词
    #   2  预训练：返回 / 探测
    #   2  监督微调：返回 / 微调完毕
    #   2  人类偏好对齐：返回 / 已对齐
    want_btn = 1 + 3 + 4 + 1 + 3 + 2 + 2 + 2
    got_btn = txt.count('type="TextureButton"')
    if got_btn != want_btn:
        bad.append("TextureButton 数量不对（%d 个，该是 %d）" % (got_btn, want_btn))
    # 父路径必须是已经声明过的节点。**写错只会在 stderr 留一句警告**，
    # 子节点被悄悄丢掉，场景照样加载 —— 上面 bars 那几条就这么漏过一次。
    seen = {"."}
    for m in re.finditer(r'\[node name="([^"]+)"(?: type="[^"]+")?'
                         r'(?: parent="([^"]+)")?\]', txt):
        nm, par = m.group(1), m.group(2)
        if par is None:
            continue                       # 根节点
        if par not in seen:
            bad.append("节点 %s 的 parent=%s 还没声明过（子节点会被丢掉）"
                       % (nm, par))
        full = nm if par == "." else par + "/" + nm
        # **同一个父节点下重名**：Godot 会自作主张改成 d02 之类，不报错，
        # 而脚本按原名去 get_node 就找不着（rlhf 那十个格子踩过一次）。
        if full in seen:
            bad.append("重名节点 %s —— Godot 会偷偷改名，脚本按原名找不到" % full)
        seen.add(full)

    # 脚本按字符串路径去 get_node 的那些点，一个都不能少。
    # 缺了只会 push_warning（或者更糟：静默不生效），所以在这儿硬核一遍。
    SS = "mon/panel/body/screen"
    need_nodes = [
        SS, SS + "/tabs/t0/cap", SS + "/tabs/t2/cap", "pov/snow",
        "mon/panel/body/f_sys", "mon/panel/body/f_rec",
        "mon/panel/body/f_plate", "mon/panel/body/f_ch",
        SS + "/page_brief/title", SS + "/page_brief/l3", SS + "/page_brief/pay",
        SS + "/page_brief/rows/r3/val",
        SS + "/page_train/title", SS + "/page_train/hint",
        SS + "/page_train/prog", SS + "/page_train/rows/g3/btn/cap",
        SS + "/page_train/rows/g0/st",
        SS + "/page_off/title", SS + "/page_off/note", SS + "/page_off/btn/cap",
        SS + "/game_data/back/cap", SS + "/game_data/collect/cap",
        SS + "/game_data/finish/cap", SS + "/game_data/msg",
        SS + "/game_data/board", SS + "/game_data/boardbg",
        SS + "/game_data/bins/b4/cnt",
        SS + "/game_data/bins/b0/icon",
        SS + "/game_pre/pool/p5/cap", SS + "/game_pre/chain/s0/cap",
        SS + "/game_pre/chain/s3/cap", SS + "/game_pre/chain/a0",
        SS + "/game_pre/chain/a2", SS + "/game_pre/probe/cap",
        SS + "/game_pre/msg",
        SS + "/game_sft/grid", SS + "/game_sft/lv", SS + "/game_sft/msg",
        SS + "/game_sft/finish/cap",
        SS + "/game_rlhf/slots/d9", SS + "/game_rlhf/reel/num",
        SS + "/game_rlhf/reel/cap", SS + "/game_rlhf/tgt",
        SS + "/game_rlhf/tgt_lbl", SS + "/game_rlhf/finish/cap",
        "pov/view/shot", "pov/view/virus", "pov/ui/exit/cap",
        "mon/bars/bar_up/cap", "mon/bars/bar_dn/cap", "wolf/hit",
    ]
    for np in need_nodes:
        if np not in seen:
            bad.append("缺节点 %s（脚本按这个路径去找）" % np)

    # 四段小游戏的节点名必须跟 mon_pages.GAMES 一字不差
    for g in GAMES:
        if SS + "/" + g not in seen:
            bad.append("缺 %s —— 要跟 mon_pages.GAMES 对上" % g)

    # 每个节点块里，脚本定义的属性必须排在 script = 后面，否则 Godot 静默丢弃
    for blk in txt.split("[node ")[1:]:
        lines = blk.split("\n")
        si = next((i for i, s in enumerate(lines) if s.startswith("script = ")), -1)
        if si < 0:
            continue
        for s in lines[:si]:
            if s.startswith(("world_pos", "target_scene", "board_floor")):
                bad.append("%s 排在 script 前面，会被丢掉" % s[:30])
    return bad


if __name__ == "__main__":
    txt, bb = build()
    bad = verify(txt)
    if bad:
        print("!! 生成复核不通过：")
        for b in bad:
            print("   -", b)
        raise SystemExit(1)
    os.makedirs(os.path.dirname(OUT), exist_ok=True)
    with open(OUT, "w", encoding="utf-8", newline="\n") as f:
        f.write(txt)
    print("->", OUT)
    print("   狼的 alpha 盒 %s（%dx%d 像素）—— 点击热区就是它"
          % (str(bb), bb[2] - bb[0], bb[3] - bb[1]))
    _am = anim_meta()
    if _am:
        print("   背景动图 %d 帧 @ %d fps（%d 列 x %d 行）"
              % (_am["n"], _am["fps"], _am["cols"], _am["rows"]))
    else:
        print("   !! 背景动图还没渲，这一版用的是静图 wolf_fix.png")
        print("      渲：D:/blender.exe -b --python art/script/headless.py"
              " -- wfixanim")
        print("      再：python art/script/post_wolf_fix_anim.py")
        print("      然后重跑这个脚本")
    print("   机器人视角 %dx%d x%.2f = %gx%g（视口宽的 %.2f 倍）"
          % (POV_W, POV_H, POV_SCALE, POV_DW, POV_DH, POV_DW / VW))
    print("   监控玻璃开口 %.0fx%.0f，内容区 %.0fx%.0f"
          % (GLASS_W, GLASS_H, SCR_W, SCR_H))
    print("   复核通过：段序对、引用都在、资源文件都存在、画幅对得上")
