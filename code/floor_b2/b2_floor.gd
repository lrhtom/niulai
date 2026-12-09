extends Node2D

## B2 顶级研发部 —— `floor_scene/b2.tscn` 的根
##
## 用户令 2026-09-09：
##
##     「B2 是一个很大的场景 但是只有 1 个房间 并且角色在房间中间
##       然后旁边有一个录音机 点击后 跳转专门播放这个录音的地方」
##
## 这一层**没有玩法**：一张满屏底图 + 一个能点的录音机 + 一条回电梯的路。
## 所以不走 floor2..6 那套（走位、房间门、任务），一个脚本就够。
##
## ## 底图和热区的坐标是**同一份数据**
##
## `2d/b2/room.png` 是 2560x1600 渲出来的；录音机在那张图上的像素矩形
## 由 `art/script/build_b2.py` 用 `_lib.rect_px` **投影算出来**，
## 渲完直接打印。这里抄的就是那个数（`REC_RECT`）。
##
## **别用眼睛在截图上量**：相机一动就全错，而错的表现是"点不到"，
## 玩家只会觉得这东西没做完。改了 build_b2 的相机或桌子位置，
## 重跑一次把新的矩形抄过来即可。
##
## ## 热区要跟着底图一起缩
##
## 底图用 `STRETCH_KEEP_ASPECT_COVERED`（同牢房那一屏）：视口比例跟
## 2560x1600 对不上时**宁可裁边也不变形**。于是热区不能直接用图上的像素，
## 得过一遍同样的"覆盖式"变换（`_img_to_screen()`）——
## 少了这一步，玩家把窗口拉宽之后录音机就点不到了。

const ROOM_ANIM := preload("res://code/room_anim.gd")
const SCENE_FADE := preload("res://code/scene_fade.gd")
const END := preload("res://code/endings.gd")

const BG_PATH := "res://2d/b2/room.png"
## 底图的原始尺寸。**图换了这儿要跟着改**，热区全按它算。
const BG_SIZE := Vector2(2560.0, 1600.0)

## 录音机在底图上的像素矩形。`build_b2.py` 打印的原话：
##     [b2] 录音机屏幕矩形 x=1922 y=976 w=201 h=94  @2560x1600
## 四周各放宽一点，让"能点到"比"看起来的边"稍大 —— 小目标的通例。
const REC_RECT := Rect2(1902.0, 956.0, 241.0, 134.0)

## 中间那只成年牛来在底图上的像素矩形（2026-09-10 加，用户令「买了 agent 之后
## 点 B2 中间的牛来」）。`build_b2.py` 的 `b2 rects` 打印的原话：
##     [b2] 牛来屏幕矩形 x=1198 y=629 w=164 h=419  @2560x1600
## 按网格顶点投影的（不是包围盒），犄角尖到脚底。四周同样放宽一点。
const AGENT_RECT := Rect2(1186.0, 617.0, 188.0, 443.0)
## 点得到它的条件：存档里这个键为真。**是商店的「agent牛来」（`agent`）**，
## 不是「牛来升级系统」（`niulai`）—— 用户原话「买了牛来 agent 升级系统」两个词都沾，
## 按"agent"那个词和这一段的内容（AI 在说话）定的；要换就改这一个字。
const AGENT_KEY := "agent"
const VOID_SCENE := "res://floor_scene/b2_void.tscn"

const PLAY_SCENE := "res://ending/missing.tscn"
const BACK_SCENE := "res://start.tscn"
## 回到 start.tscn 时轿厢停哪一层（`elevator.CODES` 那套代号）。
const BACK_FLOOR := "B2"

const SZ_TITLE := 42
const SZ_HINT := 28
const SZ_TAG := 21
const SZ_BTN := 28

const C_KEY := Color(0.910, 0.659, 0.361)
const C_INK := Color(0.588, 0.804, 0.824)
const C_HOT := Color(1.0, 0.847, 0.588)

const FADE_IN := 1.2
const FADE_OUT := 1.0

var _bg: TextureRect
var _anim: Node2D
var _hot: Button
var _tag: Label
var _agent: Button              ## 中间那只牛来（没买 agent 就是 null）
var _atag: Label
var _title: Label
var _hint: Label
var _back: Button
var _leaving := false


func _ready() -> void:
	var lay := CanvasLayer.new()
	lay.name = "ui"
	add_child(lay)

	_bg = TextureRect.new()
	_bg.name = "room"
	_bg.texture = load(BG_PATH) as Texture2D
	# COVER 不是 SCALE：视口比例跟 2560x1600 不一致时（玩家拉窗口），
	# SCALE 会把整间屋子拉扁。宁可裁掉一点边，也不能变形。同牢房那一屏。
	_bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lay.add_child(_bg)

	# 机柜指示灯 / 录音机那颗红灯 / 顶上那几盏动起来（用户令 2026-09-12「全加」）。
	# **走 COVER 模式**：这一层的底图不是全景 Sprite2D，是一个铺满视口的
	# TextureRect（`STRETCH_KEEP_ASPECT_COVERED`），没有"图上像素"那个坐标系，
	# 所以让 room_anim 自己把那套缩放算一遍（同 prison_anim 的 fit）。
	_anim = ROOM_ANIM.new()
	if _anim.call(&"load_fx", "b2"):
		# 那只牛来轻轻转一下的逐帧（`post_b2_turn.py` 出的）。**可有可无** ——
		# 没渲就不装，这一层其余照常
		_anim.call(&"load_seq", "b2")
		_anim.set(&"cover", true)
		_anim.set(&"centered", false)
		lay.add_child(_anim)
		_anim.call(&"show_room", "room")
		_anim.call(&"fit")
		get_viewport().size_changed.connect(func() -> void: _anim.call(&"fit"))
	else:
		_anim = null

	_title = _mk_label("title", SZ_TITLE, C_KEY)
	_hint = _mk_label("hint", SZ_HINT, C_INK)
	_tag = _mk_label("tag", SZ_TAG, C_HOT)
	_tag.visible = false

	# 录音机的热区。**用 Button 不用自己判鼠标**：hover / 焦点 / 点击
	# 三件事引擎已经做好了，自己写一份只会漏掉键盘焦点那一路。
	#
	# **达成过舆论结局就没有这个热区**（用户令 2026-09-11「如果达成舆论结局 那么无法达成失踪结局」，
	# 表在 `endings.LOCKED_BY`）：打赢 agent、事情捅出去之后，这台机器再也放不出那段录音。
	# 照中间那只牛来的做法 —— 不给热区、不给悬停描边、连那行「点那台录音机」也收起来，
	# 不留一个点了没反应的东西。`add_ending()` 那边还有一道保险。
	if not PlayersData.has_ending(END.OPINION):
		_hot = Button.new()
		_hot.name = "recorder"
		_hot.flat = true
		_hot.focus_mode = Control.FOCUS_NONE
		_hot.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		_hot.pressed.connect(_on_play)
		_hot.mouse_entered.connect(_on_hover.bind(true))
		_hot.mouse_exited.connect(_on_hover.bind(false))
		lay.add_child(_hot)
		# 描边画在热区里 —— 一个 flat Button 自己不显形，悬停时得有反馈。
		_hot.draw.connect(_draw_hot.bind(_hot))

	# 中间那只牛来：**只有买过 agent 才有这个热区**。没买的时候它就是一尊摆设 ——
	# 连悬停描边都不给，不然等于提前告诉玩家"这儿有东西"。
	if bool(PlayersData.get_v(AGENT_KEY, false)):
		_atag = _mk_label("agent_tag", SZ_TAG, C_HOT)
		_atag.visible = false
		_agent = Button.new()
		_agent.name = "agent"
		_agent.flat = true
		_agent.focus_mode = Control.FOCUS_NONE
		_agent.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		_agent.pressed.connect(_on_agent)
		_agent.mouse_entered.connect(_on_agent_hover.bind(true))
		_agent.mouse_exited.connect(_on_agent_hover.bind(false))
		lay.add_child(_agent)
		_agent.draw.connect(_draw_hot.bind(_agent))

	_back = Button.new()
	_back.name = "back"
	for st in ["normal", "hover", "pressed", "focus"]:
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0.086, 0.106, 0.118, 0.88 if st == "normal" else 1.0)
		sb.border_color = C_KEY
		sb.set_border_width_all(2)
		sb.set_corner_radius_all(8)
		_back.add_theme_stylebox_override(st, sb)
	_back.add_theme_color_override("font_color", C_KEY)
	_back.add_theme_color_override("font_hover_color", Color(1, 0.86, 0.62))
	_back.pressed.connect(_on_back)
	lay.add_child(_back)

	I18n.locale_changed.connect(_on_locale)
	get_viewport().size_changed.connect(_layout)
	_on_locale("")
	_layout()
	SCENE_FADE.play(self, FADE_IN)


func _exit_tree() -> void:
	if I18n.locale_changed.is_connected(_on_locale):
		I18n.locale_changed.disconnect(_on_locale)


func _mk_label(nm: String, sz: int, col: Color) -> Label:
	var l := Label.new()
	l.name = nm
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	l.set_meta(&"sz", sz)
	l.add_theme_color_override("font_color", col)
	(get_node(^"ui") as CanvasLayer).add_child(l)
	return l


func _skin(l: Label) -> void:
	var f := I18n.ui_font()
	if f:
		l.add_theme_font_override("font", f)
	else:
		l.remove_theme_font_override("font")
	l.add_theme_font_size_override("font_size",
			I18n.ui_font_size(int(l.get_meta(&"sz", 21))))


func _on_locale(_c: String) -> void:
	_title.text = tr("B2_TITLE")
	_hint.text = tr("B2_HINT")
	# 那行字是「点那台录音机」：录音机已经没了（达成过舆论结局）就别再指了
	_hint.visible = _hot != null
	_tag.text = tr("B2_REC_LABEL")
	for l in [_title, _hint, _tag]:
		_skin(l)
	if _atag != null:
		_atag.text = tr("CN_AGENT")
		_skin(_atag)
	_back.text = tr("B2_BACK")
	I18n.apply_font(_back, SZ_BTN)
	_layout()


## 底图上的一点/一块，在**当前视口**里落在哪儿。
##
## `STRETCH_KEEP_ASPECT_COVERED` 的规则：按长边那个方向铺满，
## 短边溢出的部分居中裁掉。所以缩放系数取两个方向的**大**者。
func _img_to_screen(r: Rect2) -> Rect2:
	var vp := get_viewport().get_visible_rect().size
	if vp.x < 8.0 or vp.y < 8.0:
		vp = BG_SIZE
	var k: float = maxf(vp.x / BG_SIZE.x, vp.y / BG_SIZE.y)
	var off := (vp - BG_SIZE * k) * 0.5
	return Rect2(r.position * k + off, r.size * k)


func _layout() -> void:
	if _title == null:
		return
	var vp := get_viewport().get_visible_rect().size
	if vp.x < 8.0 or vp.y < 8.0:
		vp = BG_SIZE
	# 录音机那一块：达成过舆论结局的号没有它（见 `_build`），剩下的照旧排
	if _hot != null:
		var r := _img_to_screen(REC_RECT)
		_hot.position = r.position
		_hot.size = r.size
		_hot.queue_redraw()
		# 标签贴在热区**上方**，不压着录音机本身
		_tag.position = Vector2(r.position.x, r.position.y - 46.0)
		_tag.size = Vector2(r.size.x, 0.0)
	if _agent != null:
		var ra := _img_to_screen(AGENT_RECT)
		_agent.position = ra.position
		_agent.size = ra.size
		_agent.queue_redraw()
		# 标签贴在头顶上方，**水平居中**对着它（它比标签窄）
		_atag.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_atag.size = Vector2(ra.size.x + 240.0, 0.0)
		_atag.position = Vector2(ra.position.x - 120.0, ra.position.y - 46.0)

	# 两行之间**按标题的实际行高**留空，别写死一个数：中文 42 号那一档
	# 换算成 72px，写死 62 的话第二行会压在第一行的下半截上（第一版就是）。
	var top: float = vp.y * 0.070
	var gap: float = _line_h(_title) + 10.0
	_title.position = Vector2(vp.x * 0.055, top)
	_title.size = Vector2(vp.x * 0.5, 0.0)
	_hint.position = Vector2(vp.x * 0.055, top + gap)
	_hint.size = Vector2(vp.x * 0.5, 0.0)

	_back.size = Vector2(300.0, 84.0)
	_back.position = Vector2(vp.x * 0.055, vp.y - 84.0 - vp.y * 0.070)


## 一个 Label 一行有多高。**现问字体**，不按字号推算 ——
## 两套字的行高差一倍（term5x7@28 是 32，cjk@48 是 48）。
func _line_h(l: Label) -> float:
	var f := l.get_theme_font(&"font")
	if f == null:
		return 48.0
	return f.get_height(l.get_theme_font_size(&"font_size"))


func _on_hover(on: bool) -> void:
	_tag.visible = on
	_hot.queue_redraw()


func _on_agent_hover(on: bool) -> void:
	_atag.visible = on
	_agent.queue_redraw()


## 悬停时给热区描一圈琥珀。**只描不填** —— 填色会把录音机 / 牛来盖住，
## 而玩家正要看清那是个什么东西。录音机和牛来两个热区共用这一个画法。
func _draw_hot(b: Button) -> void:
	if b == null or not b.is_hovered():
		return
	var r := Rect2(Vector2.ZERO, b.size)
	b.draw_rect(r, Color(C_HOT.r, C_HOT.g, C_HOT.b, 0.85), false, 3.0)
	# 四角加短角标：纯矩形读起来像调试框，加了角标才像"取景"。
	var a: float = minf(r.size.x, r.size.y) * 0.28
	for c in [[Vector2(0, 0), Vector2(1, 1)], [Vector2(r.size.x, 0), Vector2(-1, 1)],
			[Vector2(0, r.size.y), Vector2(1, -1)],
			[Vector2(r.size.x, r.size.y), Vector2(-1, -1)]]:
		var p: Vector2 = c[0]
		var d: Vector2 = c[1]
		b.draw_line(p, p + Vector2(d.x * a, 0.0), C_HOT, 5.0)
		b.draw_line(p, p + Vector2(0.0, d.y * a), C_HOT, 5.0)


func _on_play() -> void:
	if _leaving:
		return
	_leaving = true
	SCENE_FADE.play_out(self, FADE_OUT)
	await get_tree().create_timer(FADE_OUT).timeout
	if not is_inside_tree():
		return
	get_tree().change_scene_to_file(PLAY_SCENE)


## 点中间那只牛来：淡黑，进那片全黑的空间（`agent_void.gd`）。
func _on_agent() -> void:
	if _leaving:
		return
	_leaving = true
	SCENE_FADE.play_out(self, FADE_OUT)
	await get_tree().create_timer(FADE_OUT).timeout
	if not is_inside_tree():
		return
	get_tree().change_scene_to_file(VOID_SCENE)


func _on_back() -> void:
	if _leaving:
		return
	_leaving = true
	# 到了 start.tscn 直接站进轿厢、停这一层（同 f6_floor 的做法）。
	Global.board_from = BACK_FLOOR
	SCENE_FADE.play_out(self, FADE_OUT)
	await get_tree().create_timer(FADE_OUT).timeout
	if not is_inside_tree():
		return
	get_tree().change_scene_to_file(BACK_SCENE)
