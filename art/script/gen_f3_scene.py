# -*- coding: utf-8 -*-
"""gen_f3_scene.py —— 生成 floor_scene/f3/floor3.tscn

    python art/script/gen_f3_scene.py

## 这个场景是**生成的**，别在编辑器里改结构

改了会被下一次重跑覆盖。要改就改这个脚本，或者改 `floor3f_geom.py`
（几何）然后重跑 `export_f3_meta.py` + 这个。

之所以生成而不是手摆：**79 段墙的碰撞体和光遮挡要在编辑器里看得见**
（用户令 2026-09-03「碰撞要在引擎里面看得到」）。手摆 79 x 2 个节点一次要一天，
而且改一次几何就全废；更要命的是手摆没法保证跟地图那张图对齐，
而"某段墙能穿过去"是要一格一格试才发现的 bug。

现在三样东西同源：

    floor3f_geom.py ─┬─> gen_map_3f.py    ──> map_3f.png      （看得见的墙）
                     └─> export_f3_meta.py ─> floor3.json ──> 这个脚本
                                                              （撞得到的墙 +
                                                               挡得住光的墙）

## 节点树

    Floor3            f3_floor.gd    读 json、摆图、算房间
    ├ veil            黑幕（不透明黑底，垫在地图后面，light_mask=0 不吃光）
    ├ map             map_3f.png，左上角对齐世界原点
    ├ walls           79 x StaticBody2D（CollisionShape2D + LightOccluder2D）
    ├ echo            f3_echo.gd     E 键放音波：ring 波前 / glow 余晖 / idle 微光
    ├ player          f3_player.gd   人（不画东西，只管走和撞）
    │ ├ col           半径 5 的圆 —— 最窄的门 1.0 m = 23 px，减去拐角补偿还剩 21
    │ └ cam           相机，永远跟着人
    ├ dark            CanvasModulate 纯黑 —— **这个才是"看不见"的原因**
    ├ world_hud       CanvasLayer + follow_viewport：坐标是世界的，但不吃那层黑
    │ └ btn_*         f3_room_btn.gd  房间标记：btn_ele 回电梯 / btn_wfix 狼的维修室
    └ hud             CanvasLayer：屏幕坐标，也不吃黑
      ├ center/players_location   那颗蓝点，钉在视口正中
      └ phone         f3_phone.gd  空格开关，两页（帮助 / 房间清单）

## 为什么黑幕和 CanvasModulate 都要

`veil` 只是块不透明黑底，垫在地图后面 —— 地图是透明底线稿，没它会漏出清屏色。
`dark` 才是把整层压黑的那个。光是**加**上去的，所以 Light2D 能在这块黑上
割出看得见的区域；黑幕要是盖在上面就割不开了。
"""

import json
import os

HERE = os.path.dirname(os.path.abspath(__file__))
PROJ = os.path.dirname(os.path.dirname(HERE))

META = os.path.join(PROJ, "2d", "f3", "floor3.json")
OUT = os.path.join(PROJ, "floor_scene", "f3", "floor3.tscn")

SCENE_UID = "uid://btj2xc34pmpgo"          # 保住原来的 uid，别让引用它的地方断链

WALL_PX = 5.0
CORNER_PX = 2.0
PLAYER_R = 5.0
BAR_T = 12.0                      # 挡板厚度（像素）。比墙(5)厚一倍多 —— 一眼看出不是墙，
                                  # 也够宽让斜条纹显出角度

PHONE_W, PHONE_H = 820, 1480
TAB_W, TAB_H = 148, 185
TAB_GAP = 40
DOT = 64
## 相机缩放。改它要连着想两件事：音波的 max_r（f3_echo.gd）和
## world_hud 到底跟不跟着缩（见下面 ele_home 那段）。
ZOOM = 3.0                        # 用户 2026-09-03 在场景里改成 3，同步回来
## 回电梯按钮的边长。**缩了一半**（用户令 2026-09-03「回到电梯按钮和字幕缩小一倍」）：
## 原来 72 px 在 2560 宽的屏上像一块牌子，压住了它标记的那间屋。
## 贴图还是 72（ignore_texture_size + stretch 会缩下去），改这一个数就够。
ELE = 36
ELE_FS = 14                       # 字幕字号，也是原来 28 的一半

EXT = [
    # **楼层用不透明那张**（暗地面 + 白墙线）。界面版 map_3f.png 是透明线稿，
    # 拿来当地面的话光只照得到 1 px 的墙线，等于全黑。
    ("Texture2D", "res://2d/f3/floor3_lit.png", "map3f"),
    ("Script", "res://code/floor3/f3_floor.gd", "sfloor"),
    ("Script", "res://code/floor3/f3_player.gd", "splayer"),
    ("Script", "res://code/floor3/f3_echo.gd", "secho"),
    ("Script", "res://code/floor3/f3_phone.gd", "sphone"),
    ("Script", "res://code/floor3/f3_room_btn.gd", "sbtn"),
    ("Texture2D", "res://2d/f3/dot_player.png", "dot"),
    ("Texture2D", "res://2d/f3/ele_home.png", "eleimg"),
    ("Texture2D", "res://2d/f3/ele_home_hover.png", "elehov"),
    ("Texture2D", "res://2d/f2/phone.png", "phone"),
    ("Texture2D", "res://2d/f2/tab_help.png", "thelp"),
    ("Texture2D", "res://2d/f2/tab_help_on.png", "thelpon"),
    ("Texture2D", "res://2d/f2/tab_help_hover.png", "thelphv"),
    ("Texture2D", "res://2d/f2/tab_sonar.png", "trooms"),
    ("Texture2D", "res://2d/f2/tab_sonar_on.png", "troomson"),
    ("Texture2D", "res://2d/f2/tab_sonar_hover.png", "troomshv"),
    # 手机的两条悬停条。工程里本来就有这四张、一直没人用（gen_phone_tabs.py 出的），
    # 名字就是为手机起的，正好接上。
    ("Texture2D", "res://2d/ui/button/ptab_out_normal.png", "pbaron"),
    ("Texture2D", "res://2d/ui/button/ptab_out_hover.png", "pbarohv"),
    ("Texture2D", "res://2d/ui/button/ptab_in_normal.png", "pbarin"),
    ("Texture2D", "res://2d/ui/button/ptab_in_hover.png", "pbarinhv"),
    ("Texture2D", "res://2d/f3/barrier.png", "bar"),
    ("Texture2D", "res://2d/f3/barrier_deny.png", "bardeny"),
    ("Script", "res://code/floor3/f3_wolf.gd", "swolf"),
    ("Texture2D", "res://2d/f3/wolf_dot.png", "wdot"),
    ("Texture2D", "res://2d/f3/wolf_ring.png", "wring"),
    ("Texture2D", "res://2d/f3/wfix_btn.png", "wfximg"),
    ("Texture2D", "res://2d/f3/wfix_btn_hover.png", "wfixhov"),
]

## 图标 -> (常态贴图 tag, 悬停贴图 tag)。加新的标记只用往这儿加一行。
ICONS = {"lift": ("eleimg", "elehov"), "wrench": ("wfximg", "wfixhov")}
## 标记底下那行字的颜色：琥珀 = 出口，红 = 禁行的屋子（跟挡板配色一致）。
CAP_COL = {False: "Color(0.91, 0.659, 0.361, 1)",
           True: "Color(0.847, 0.243, 0.227, 1)"}

## 狼那两张图的缩放。贴图是按**屏幕像素**画的（点 64、环 192 = 点的 3 倍），
## 放进世界要除掉 zoom，不然会跟着相机一起放大。
WOLF_SCALE = 1.0 / ZOOM

## 视口基准（project.godot 的 viewport_width/height）。悬停条按屏幕摆。
VW, VH = 2560, 1600
BAR_W = 98
BAR_OUT_H, BAR_IN_H = 1280, 640


def res(tag):
    """按 tag 拿 ExtResource 引用。

    **别再手写 "15_pbaron" 这种编号** —— 往 EXT 中间插一张图，后面全串位，
    而且 .tscn 里引用一个不存在的 id 时 Godot 只会静静地留空。
    （加两张页签 hover 图时就串过一次，是下面 verify() 抓住的。）
    """
    for i, (_typ, _path, t) in enumerate(EXT):
        if t == tag:
            return 'ExtResource("%d_%s")' % (i + 1, t)
    raise KeyError("EXT 里没有 tag %r" % tag)


def wall_boxes(meta):
    """每段墙的 (中心, 尺寸)。跟 f3_floor.gd 的算法**必须一致** ——
    不一致的话编辑器里看到的和跑起来的不是一回事。"""
    out = []
    for x0, y0, x1, y1 in meta["walls"]:
        w, h = abs(x1 - x0), abs(y1 - y0)
        if w >= h:
            size = (w + CORNER_PX, WALL_PX)
        else:
            size = (WALL_PX, h + CORNER_PX)
        out.append((((x0 + x1) / 2.0, (y0 + y1) / 2.0), size))
    return out


def build():
    meta = json.load(open(META, encoding="utf-8"))
    iw, ih = meta["image"]
    spawn = meta["spawn"]
    boxes = wall_boxes(meta)

    # ---- 形状去重。58 种不同的墙长 -> 58 个 sub_resource 而不是 79 个。
    #      同尺寸共用一个 RectangleShape2D 是安全的（Godot 的形状是只读共享的）
    shapes = {}
    for _mid, size in boxes:
        key = (round(size[0], 2), round(size[1], 2))
        if key not in shapes:
            shapes[key] = "R%d" % len(shapes)

    L = []
    n_sub = len(shapes) + 1 + len(boxes)          # 形状 + 玩家的圆 + 每段墙的遮挡多边形
    L.append('[gd_scene load_steps=%d format=3 uid="%s"]'
             % (1 + len(EXT) + n_sub, SCENE_UID))
    L.append("")
    for i, (typ, path, tag) in enumerate(EXT):
        L.append('[ext_resource type="%s" path="%s" id="%d_%s"]' % (typ, path, i + 1, tag))
    L.append("")

    for (w, h), sid in shapes.items():
        L.append('[sub_resource type="RectangleShape2D" id="%s"]' % sid)
        L.append("size = Vector2(%g, %g)" % (w, h))
        L.append("")
    L.append('[sub_resource type="CircleShape2D" id="PR"]')
    L.append("radius = %g" % PLAYER_R)
    L.append("")
    # 页签必须进同一个 ButtonGroup。**第一版漏了这个** —— 没有组的话两颗
    # toggle 按钮各管各的，点第二颗时第一颗不会弹起来，两页会同时显示。
    # 组还保证"永远有且只有一颗按下"，不会出现一页都没有的空屏。
    L.append('[sub_resource type="ButtonGroup" id="TABS"]')
    L.append("")
    # 挡板的碰撞体形状（每道一个，门宽各不相同）
    for i, b in enumerate(meta.get("barriers", [])):
        w, h = (BAR_T, b["w"]) if b["kind"] == "v" else (b["w"], BAR_T)
        L.append('[sub_resource type="RectangleShape2D" id="B%d"]' % i)
        L.append("size = Vector2(%g, %g)" % (w, h))
        L.append("")
    # 遮挡多边形每段一个 —— OccluderPolygon2D 存的是顶点，不像形状那样能共享尺寸
    for i, (_mid, size) in enumerate(boxes):
        hw, hh = size[0] / 2.0, size[1] / 2.0
        L.append('[sub_resource type="OccluderPolygon2D" id="O%d"]' % i)
        L.append("polygon = PackedVector2Array(%g, %g, %g, %g, %g, %g, %g, %g)"
                 % (-hw, -hh, hw, -hh, hw, hh, -hw, hh))
        L.append("")

    def node(name, typ, parent, extra=None, groups=None):
        g = ' groups=["%s"]' % '", "'.join(groups) if groups else ""
        L.append('[node name="%s" type="%s" parent="%s"%s]' % (name, typ, parent, g))
        for e in extra or []:
            L.append(e)
        L.append("")

    # ---------------------------------------------------------------- 根
    L.append('[node name="Floor3" type="Node2D"]')
    L.append('script = ' + res('sfloor'))
    L.append("")

    node("veil", "ColorRect", ".", [
        "offset_right = %g" % iw, "offset_bottom = %g" % ih,
        "color = Color(0.016, 0.024, 0.035, 1)",
        "light_mask = 0", "mouse_filter = 2"])

    node("map", "Sprite2D", ".", [
        "centered = false", 'texture = ' + res('map3f')])

    node("walls", "Node2D", ".")
    for i, (mid, size) in enumerate(boxes):
        key = (round(size[0], 2), round(size[1], 2))
        node("w%02d" % i, "StaticBody2D", "walls",
             ["position = Vector2(%g, %g)" % mid])
        node("s", "CollisionShape2D", "walls/w%02d" % i,
             ['shape = SubResource("%s")' % shapes[key]])
        node("o", "LightOccluder2D", "walls/w%02d" % i,
             ['occluder = SubResource("O%d")' % i])

    # ---------------------------------------------------------------- 门口挡板
    # 可进入的房间（floor3.json 的 view 非空）门口拉一道斜条纹：
    # 走不进去，只能点那间屋的按钮。条纹是琥珀的 —— 墙被照亮时是白的，
    # 一眼分得出这不是墙。
    node("barriers", "Node2D", ".")
    for i, b in enumerate(meta.get("barriers", [])):
        w, h = (BAR_T, b["w"]) if b["kind"] == "v" else (b["w"], BAR_T)
        node("b%d" % i, "StaticBody2D", "barriers",
             ["position = Vector2(%g, %g)" % (b["x"], b["y"])])
        node("s", "CollisionShape2D", "barriers/b%d" % i,
             ['shape = SubResource("B%d")' % i])
        # TextureRect + STRETCH_TILE：门宽 1.0~2.4 m 都能铺，条纹不会被拉斜
        node("img", "TextureRect", "barriers/b%d" % i, [
            "offset_left = %g" % (-w / 2), "offset_top = %g" % (-h / 2),
            "offset_right = %g" % (w / 2), "offset_bottom = %g" % (h / 2),
            # **expand_mode = 1（IGNORE_SIZE）必须写**：TextureRect 默认
            # 最小尺寸就是贴图尺寸，不写的话这个 9x37 的条被撑成整张贴图那么大，
            # 挡板会变成一个大方块糊在门口（第一版就是这样）。
            "expand_mode = 1", "stretch_mode = 1", "mouse_filter = 2",
            'texture = ' + res('bardeny' if b.get("type") == "deny" else 'bar')])

    # ---------------------------------------------------------------- 狼
    # 挂在主画布里（不是 CanvasLayer）—— 所以被 dark 压黑，**只有音波扫到
    # 才看得见**（用户令 2026-09-03）。玩家那颗点正相反，永远亮着。
    node("wolf", "Node2D", ".", [
        "scale = Vector2(%g, %g)" % (WOLF_SCALE, WOLF_SCALE),
        'script = ' + res('swolf')])
    # 环画在点下面：点要压在环上，不然中心那颗被环的描边糊住
    node("ring", "Sprite2D", "wolf", ['texture = ' + res('wring')])
    node("dot", "Sprite2D", "wolf", ['texture = ' + res('wdot')])

    # ---------------------------------------------------------------- 回声
    node("echo", "Node2D", ".", ['script = ' + res('secho')])
    # 波前和余晖挂在 echo 底下 = **世界坐标，不跟人走**：
    # 按下空格那一刻 echo 挪到人身上，之后声音离开了就不再跟着人。
    # 贴图 / 颜色 / 阴影全在 f3_echo.gd 的 _setup() 里设 —— 摆在这儿
    # 就成了两处真相。阴影默认关（用户令「不要有影子」）。
    for nm in ("ring", "glow"):
        node(nm, "PointLight2D", "echo")

    # ---------------------------------------------------------------- 人
    node("player", "CharacterBody2D", ".", [
        "position = Vector2(%g, %g)" % (spawn[0], spawn[1]),
        'script = ' + res('splayer')])
    node("col", "CollisionShape2D", "player", ['shape = SubResource("PR")'])
    # 常驻微光**挂在 player 底下，所以永远跟着人**（用户令 2026-09-03
    # 「微光是一直跟着脚色的 回声不是」）。第一版跟波前一起挂在 echo 上，
    # 结果微光留在上一次探测的位置，人走开就把自己丢在黑里了。
    node("idle", "PointLight2D", "player")
    # **zoom 3**（用户令 2026-09-03）：可视范围从 2560x1600 收成 853x533 世界像素。
    # 这层的尺度是"1 米 = 23 px"，zoom 1 的时候一屏能看 111 x 70 米 ——
    # 整层都在画面里，摸黑就没意义了。zoom 3 一屏 37 x 23 米，
    # 差不多三四间屋，回声才有得探。
    #
    # **这个数是场景里唯一真相，但真相在这个脚本里** —— 场景是生成的，
    # 在编辑器里改 zoom 会被下次重跑覆盖。改这儿。
    node("cam", "Camera2D", "player", ["zoom = Vector2(%g, %g)" % (ZOOM, ZOOM)])

    node("dark", "CanvasModulate", ".", ["color = Color(0, 0, 0, 1)"])

    # ---------------------------------------------------------------- 世界 HUD
    # 回电梯那颗标记所在的层。**不开 follow_viewport**（原来开着）——
    # 开着的话它会跟相机一起被 zoom 放大 4 倍，那"把按钮缩小一半"就白缩了，
    # 而且 Label 的字号也得跟着除以 4，小到渲不出形。
    #
    # 现在改成**纯屏幕空间**：f3_ele.gd 每帧把电梯的世界坐标投到屏幕上。
    # 这样按钮和字幕的像素尺寸跟 zoom 完全无关，改 zoom 不用回来调它们。
    node("world_hud", "CanvasLayer", ".", ["layer = 2"])
    # **`script = ` 必须排在脚本定义的属性（world_pos / cap_font_size）前面。**
    # .tscn 是按行顺序赋值的：脚本还没挂上时那两个属性根本不存在，
    # Godot 会**静静丢掉**它们 —— 表现是电梯标记跑到世界原点、投影到屏幕外，
    # 画面上什么都没有，也不报错。下面 verify() 有一条专门盯这个。
    # 每个可进入的房间一颗标记（floor3.json 的 markers，跟挡板同源，
    # 所以"门口有挡板"和"有按钮能进"永远成对，不会只剩一半）。
    for m in meta.get("markers", []):
        nm = "btn_" + m["room"]
        on, hv = ICONS.get(m.get("icon", "lift"), ICONS["lift"])
        node(nm, "TextureButton", "world_hud", [
            'script = ' + res('sbtn'),
            "world_pos = Vector2(%g, %g)" % (m["x"], m["y"]),
            'target_scene = "%s"' % m["scene"],
            'board_floor = "%s"' % m.get("board", ""),
            'cap_key = "%s"' % m["cap"],
            "cap_font_size = %d" % ELE_FS,
            "cap_color = " + CAP_COL[bool(m.get("deny"))],
            # 位置每帧由脚本算（世界 -> 屏幕），这里只定大小
            "offset_left = 0.0", "offset_top = 0.0",
            "offset_right = %g" % ELE, "offset_bottom = %g" % ELE,
            "focus_mode = 0",
            'texture_normal = ' + res(on),
            'texture_hover = ' + res(hv),
            "ignore_texture_size = true", "stretch_mode = 0"])
        node("cap", "Label", "world_hud/" + nm, [
            "offset_left = -60.0", "offset_top = %g" % (ELE + 2),
            "offset_right = %g" % (ELE + 60), "offset_bottom = %g" % (ELE + 24),
            "horizontal_alignment = 1", "mouse_filter = 2"])

    # ---------------------------------------------------------------- 屏幕 HUD
    node("hud", "CanvasLayer", ".", ["layer = 3"])
    node("center", "Control", "hud", [
        "anchor_left = 0.5", "anchor_top = 0.5",
        "anchor_right = 0.5", "anchor_bottom = 0.5", "mouse_filter = 2"])
    node("players_location", "Sprite2D", "hud/center",
         ['texture = ' + res('dot')])

    # 左下角的操作提示。**避开左边那条悬停条**（x 0..98），所以从 140 起。
    # 文字由 f3_floor.gd 填（tr + I18n 字体），这里只摆位置。
    node("hint", "Label", "hud", [
        "offset_left = 140.0", "offset_top = %g" % (VH - 200),
        "offset_right = 1400.0", "offset_bottom = %g" % (VH - 40),
        "vertical_alignment = 2", "mouse_filter = 2"])

    # 两条悬停条。**是 phone 的兄弟**，不是子节点 —— 子节点会跟着手机滑出屏幕，
    # 那"举起"那条就再也够不着了。一次只露一条（f3_phone.gd 的 _show_bar）。
    node("ph_open", "TextureButton", "hud", [
        "offset_left = 0.0", "offset_top = %g" % ((VH - BAR_OUT_H) / 2),
        "offset_right = %g" % BAR_W, "offset_bottom = %g" % ((VH + BAR_OUT_H) / 2),
        "focus_mode = 0",
        'texture_normal = ' + res('pbaron'),
        'texture_hover = ' + res('pbarohv'),
        "ignore_texture_size = true", "stretch_mode = 0"])
    # 关条**跟开条压在同一个位置**（用户令 2026-09-03「收起按钮也放到最左边」）：
    # 一个热点管开也管关，一次只露一条（f3_phone.gd 的 _show_bar），
    # 所以那个点当下是"举起"还是"收起"由状态决定。同 cam_yunque 那台平板。
    #
    # 举着手机时机身盖住屏幕左边，但**照样点得到**：机身是 Sprite2D（不吃鼠标），
    # 页签在 x 302..598 不重叠，屏上的 Label 全是 mouse_filter = IGNORE。
    node("ph_close", "TextureButton", "hud", [
        "offset_left = 0.0", "offset_top = %g" % ((VH - BAR_IN_H) / 2),
        "offset_right = %g" % BAR_W,
        "offset_bottom = %g" % ((VH + BAR_IN_H) / 2),
        "focus_mode = 0", "visible = false",
        'texture_normal = ' + res('pbarin'),
        'texture_hover = ' + res('pbarinhv'),
        "ignore_texture_size = true", "stretch_mode = 0"])

    # 手机：收起时在屏幕左外侧，f3_phone.gd 开局会把它挪过去。
    # 这里摆的是**举起来的位置**（脚本读 position.x 当"到位"）。
    px = PHONE_W / 2.0 + 40
    node("phone", "Sprite2D", "hud", [
        "position = Vector2(%g, %g)" % (px, 800),
        'texture = ' + res('phone'),
        'script = ' + res('sphone')], groups=["f3_block"])
    node("tabs", "Node2D", "hud/phone", ["position = Vector2(0, -600)"])
    TABS = (("tab_help", "thelpon", "thelp", "thelphv"),
            ("tab_rooms", "troomson", "trooms", "troomshv"))
    for j, (nm, on, off, hv) in enumerate(TABS):
        # 两颗并排、居中：总宽 = 2*TAB_W + 间距，所以从 -(总宽/2) 起排
        span = len(TABS) * TAB_W + (len(TABS) - 1) * TAB_GAP
        x0 = -span / 2.0 + j * (TAB_W + TAB_GAP)
        node(nm, "TextureButton", "hud/phone/tabs", [
            "offset_left = %g" % x0,
            "offset_top = %g" % (-TAB_H / 2.0),
            "offset_right = %g" % (x0 + TAB_W),
            "offset_bottom = %g" % (TAB_H / 2.0),
            "toggle_mode = true", "focus_mode = 0",
            'button_group = SubResource("TABS")',
            "button_pressed = true" if j == 0 else "",
            'texture_normal = ' + res(off),
            'texture_pressed = ' + res(on),
            'texture_hover = ' + res(hv),
            "ignore_texture_size = true", "stretch_mode = 0"])
        # 页签底下的名字。图标是画的（没烤字），名字走 Label + tr()，
        # f3_phone.gd 的 _fill() 每次切语言都会重填。
        # **Control 的子节点是相对父节点左上角的，不是中心。**
        # 第一版按"中心 + TAB_H/2"算，结果名字压在图标中间那块上。
        # 要落在按钮下面就是 offset_top = TAB_H + 间距。
        node("cap", "Label", "hud/phone/tabs/" + nm, [
            "offset_left = -24.0", "offset_top = %g" % (TAB_H + 6),
            "offset_right = %g" % (TAB_W + 24),
            "offset_bottom = %g" % (TAB_H + 48),
            "horizontal_alignment = 1", "mouse_filter = 2"])

    for nm in ("page_help", "page_rooms"):
        node(nm, "Node2D", "hud/phone", ["position = Vector2(0, -330)"])
        node("title", "Label", "hud/phone/" + nm, [
            "offset_left = -320.0", "offset_top = 0.0",
            "offset_right = 320.0", "offset_bottom = 60.0",
            "horizontal_alignment = 1", "mouse_filter = 2"])
    node("body", "Label", "hud/phone/page_help", [
        "offset_left = -330.0", "offset_top = 90.0",
        "offset_right = 330.0", "offset_bottom = 900.0",
        "autowrap_mode = 2", "mouse_filter = 2"])
    node("list", "Label", "hud/phone/page_rooms", [
        "offset_left = -330.0", "offset_top = 90.0",
        "offset_right = 330.0", "offset_bottom = 900.0",
        "autowrap_mode = 2", "mouse_filter = 2"])

    return "\n".join(x for x in L if x is not None) + "\n"


def verify(txt, meta):
    """写盘前核一遍 .tscn 的形状：段序、引用、数量。

    .tscn 的段序是死的（gd_scene -> ext_resource -> sub_resource -> node），
    错了 Godot 打不开而且报错很含糊。数量对不上说明生成漏了。
    """
    bad = []
    lines = txt.split("\n")
    order = {"[gd_scene": 0, "[ext_resource": 1, "[sub_resource": 2, "[node": 3}
    cur = -1
    for ln in lines:
        for pre, rank in order.items():
            if ln.startswith(pre):
                if rank < cur:
                    bad.append("段序错了：%s 出现在更晚的段之后" % ln[:40])
                cur = max(cur, rank)
    # 脚本自定义属性必须排在 `script =` 后面，否则被静默丢弃
    SCRIPT_PROPS = ("world_pos", "cap_font_size", "target_scene",
                    "board_floor", "cap_key", "cap_color")
    for blk in txt.split("[node ")[1:]:
        body = blk.splitlines()
        seen_script = False
        for ln in body:
            if ln.startswith("script = "):
                seen_script = True
            for pr in SCRIPT_PROPS:
                if ln.startswith(pr + " = ") and not seen_script:
                    bad.append("%s 写在 script= 前面，会被 Godot 静默丢掉"
                               % pr)
    # **按父节点数，别数全场**：挡板也是 StaticBody2D，数全场会把墙的数量算多。
    n_wall = txt.count('type="StaticBody2D" parent="walls"')
    n_bar = txt.count('type="StaticBody2D" parent="barriers"')
    n_barrier_want = len(meta.get("barriers", []))
    if n_wall != len(meta["walls"]):
        bad.append("墙 %d 段，生成了 %d 个 StaticBody2D" % (len(meta["walls"]), n_wall))
    if n_bar != n_barrier_want:
        bad.append("挡板 %d 道，生成了 %d 个" % (n_barrier_want, n_bar))
    want_shapes = len(meta["walls"]) + 1 + n_barrier_want      # 墙 + 玩家 + 挡板
    got_shapes = txt.count('type="CollisionShape2D"')
    if got_shapes != want_shapes:
        bad.append("碰撞形状 %d 个，该有 %d 个（墙+玩家+挡板）"
                   % (got_shapes, want_shapes))
    if txt.count('type="LightOccluder2D"') != len(meta["walls"]):
        bad.append("光遮挡数量跟墙对不上 —— 看得见和挡得住会不一致")
    # 每个 SubResource 引用都得有对应的定义
    import re
    # **别按类型写白名单** —— 加一种新的 sub_resource（比如页签的 ButtonGroup）
    # 就会误报。只认 id 存不存在。
    defined = set(re.findall(r'\[sub_resource type="[^"]+" id="([^"]+)"\]', txt))
    for m in re.finditer(r'SubResource\("([^"]+)"\)', txt):
        if m.group(1) not in defined:
            bad.append("引用了不存在的 SubResource %s" % m.group(1))
    for m in re.finditer(r'ExtResource\("([^"]+)"\)', txt):
        if 'id="%s"]' % m.group(1) not in txt:
            bad.append("引用了不存在的 ExtResource %s" % m.group(1))
    return bad


if __name__ == "__main__":
    meta = json.load(open(META, encoding="utf-8"))
    txt = build()
    bad = verify(txt, meta)
    if bad:
        print("!! 生成复核不通过：")
        for b in bad:
            print("   -", b)
        raise SystemExit(1)
    os.makedirs(os.path.dirname(OUT), exist_ok=True)
    with open(OUT, "w", encoding="utf-8", newline="\n") as f:
        f.write(txt)
    print("->", OUT)
    print("   %d 段墙的碰撞体 + 光遮挡都在场景里（编辑器可见可选）"
          % len(meta["walls"]))
    print("   复核通过：段序对、引用都存在、数量对得上")
