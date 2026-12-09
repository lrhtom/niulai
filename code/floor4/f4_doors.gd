extends Control

## 挂在 floor4.tscn 的 `hud/doors` 上 —— **门按钮**（点击式移动的那个"点"）
##
## ## 按钮是运行时生成的，不烤进 tscn
##
## 2F 那 25 个箭头是 `gen_f2_arrows.py --write` 写进 floor2.tscn 的。
## 4F 有 56 条门记录（28 扇门，两边各记一次），而且这一夜的地图还在调 ——
## 每动一扇门就要重生成一次场景文件，太容易漏一步。
##
## 所以这里改成：**读 `2d/f4/rooms.json`，进哪间屋就长哪几颗按钮**。
## 代价是编辑器里看不见按钮；换来的是改地图只要重跑 `export_f4_meta.py`。
##
## ## 为什么挂在 CanvasLayer 上而不是 `bg` 底下
##
## 整层被 `dark`（CanvasModulate）压黑了。挂在主画布里的按钮会被一起压黑 ——
## 那就成了"看不见的出口"，而这一夜**门就是唯一的动作**，全看不见没法玩。
##
## CanvasLayer 是另一个画布，不吃那层黑。所以按钮的可见度由这个脚本
## **自己算**，而不是被环境决定 —— 见下面那条。
##
## ## 亮度跟着**闪光灯**走（这一层的核心设计）
##
##     闪光灯刚闪 -> 门牌全亮；灯淡下去 -> 门牌跟着淡回影子
##
## 第一版跟的是"离屏幕正中多远"，因为那时候这一层是常亮的手电筒。
## 用户否掉了手电筒（「不是手电筒」），改成按空格闪一下 ——
## 于是"哪儿被照到"这件事不再有方向性，只有**时间性**：
## 刚闪那一下全屋都看得见，然后一起暗回去。门牌必须跟着同一条曲线，
## 不然会出现"屋子黑了但门牌还亮着"，读作 UI 浮在画面上。
##
## 两头都不能取极端：
##   全亮   等于把地图印在屏幕上，摸黑就没有了
##   全灭   闪光灯在充电的那 0.7 秒里玩家什么都点不了，那是卡住不是紧张
##
## 所以留了 `A_DARK` 这一档**很淡的琥珀影子**：看得见"那边好像有个门"，
## 但读不出是哪一扇、通向哪儿。它保证门永远点得到。
##
## **一个例外：通往电梯的那一颗永远全亮**（`is_exit`）。用户令 2026-09-04：
## 「电梯房这个地方不再需要，点击直接回 start 4 楼」—— 于是它不是一扇门，
## 是**出口**。摸黑的楼层里必须有一个永远看得见的锚点（同 3F 的 `ele_home`），
## 而退路给出去不亏：知道电梯在哪儿，"要不要现在收工"才是个真的选择。
##
## ## 位置是每帧投影出来的
##
## 门在全景图上的像素在 `rooms.json` 里（渲染时实测的 `px`/`py`）。
## 换算成屏幕坐标要过两道：
##
##     bg 局部 = 全景像素 - 全景尺寸/2          （bg 是居中的 Sprite2D）
##     屏幕    = 画布变换 * (bg 变换 * bg 局部)
##
## **每帧算**，不缓存 —— 相机一直在转，缓存下来就慢一帧，读起来像按钮在抖。
## 同 `code/floor3/f3_room_btn.gd` 的做法。

const T_MARK := preload("res://2d/f4/door_mark.png")
const T_MARK_HOVER := preload("res://2d/f4/door_mark_hover.png")

## 按钮多大（屏幕像素）。**是屏幕像素不是全景像素** —— 挂在 CanvasLayer 上，
## 不受 bg 的 scale=2 影响。
const SIZE := 128.0

## 闪光灯灭着时的透明度 / 刚闪那一下的透明度。
const A_DARK := 0.16
const A_LIT := 1.0

## 门牌上的字号 + 颜色（跟 2F/3F 同一套琥珀）。
const CAP_SIZE := 22
const C_CAP := Color(0.910, 0.659, 0.361)

@onready var floor4: Node = get_tree().get_first_node_in_group("f4_floor")

## 鼠标现在压在哪一扇门上（目标房间 id，没压着就是空串）。
## 平板上那张平面图靠它决定亮哪一格（用户令 2026-09-05：「鼠标碰到
## 前进什么地方的按钮后 地图会有方格亮起代表通向位置」「整个项目里面
## 涉及这种点击式移动并且有地图的 全部带上这个功能」）。
##
## **由这儿往外报**：按钮是这个脚本每帧投影出来的，屏幕位置只有它自己知道。
var _hover_to := ""

var _btns: Array[TextureButton] = []
var _bg: Sprite2D
var _pano := Vector2(2880, 960)


func _ready() -> void:
	# 这一层自己不接鼠标 —— 只有生成出来的按钮接。不设的话整块 Control
	# 会把点击吞掉，转头都转不了。
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	if floor4 == null:
		floor4 = _find_floor()
	if floor4 != null:
		_bg = floor4.get_node_or_null(^"bg") as Sprite2D
		var p: Variant = (floor4.get("meta") as Dictionary).get("pano")
		if p is Dictionary:
			_pano = Vector2(float(p.get("w", 2880)), float(p.get("h", 960)))


func _find_floor() -> Node:
	var n: Node = self
	while n != null:
		if n.has_method(&"go") and n.has_method(&"neighbours"):
			return n
		n = n.get_parent()
	return null


# ================================================================ 生成
func rebuild(rid: String) -> void:
	# **每次重读全景尺寸**：这个节点的 `_ready()` 比 Floor4 的先跑
	# （子节点先 ready），那时候 `meta` 还是空的 —— 只在 _ready 里读一次的话
	# 拿到的永远是默认值。默认值碰巧也是 2880x960，所以这个 bug 不会当场炸，
	# 只会在以后改了全景尺寸时让所有门按钮整体偏移。
	if floor4 != null:
		if _bg == null:
			_bg = floor4.get_node_or_null(^"bg") as Sprite2D
		var p: Variant = (floor4.get("meta") as Dictionary).get("pano")
		if p is Dictionary:
			_pano = Vector2(float(p.get("w", 2880)), float(p.get("h", 960)))
	for b in _btns:
		if is_instance_valid(b):
			b.queue_free()
	_btns.clear()
	_hover_to = ""
	if floor4 == null:
		return
	var r: Dictionary = floor4.call("info", rid)
	for d_any in (r.get("doors", []) as Array):
		var d: Dictionary = d_any
		_btns.append(_make(d))


func _make(d: Dictionary) -> TextureButton:
	var b := TextureButton.new()
	b.name = "to_" + String(d.get("to", "?"))
	# **门牌不许拿键盘焦点**（用户 2026-09-12 报的 bug：「4 楼有些按钮会被空格触发」）。
	#
	# `BaseButton` 默认 `FOCUS_ALL`，点一下就拿到焦点，之后按空格（这一层的闪光灯）
	# 会经 `ui_accept` 把它再按一遍 —— 也就是**照一下亮就又往那扇门走一次**。
	# 最贵的是电梯那一颗：它不是"走过去"，是「离开这一夜」（不结算、不给钱），
	# 站在有电梯的屋里点过一次门、再按空格照明，这一夜就没了。
	b.focus_mode = Control.FOCUS_NONE
	b.texture_normal = T_MARK
	b.texture_hover = T_MARK_HOVER
	b.texture_pressed = T_MARK_HOVER
	b.ignore_texture_size = true
	b.stretch_mode = TextureButton.STRETCH_SCALE
	b.custom_minimum_size = Vector2(SIZE, SIZE)
	b.size = Vector2(SIZE, SIZE)
	b.mouse_filter = Control.MOUSE_FILTER_STOP
	# 门在全景上的像素，先换成 bg 的局部坐标（bg 是居中的 Sprite2D）
	b.set_meta(&"local", Vector2(float(d.get("px", 0.0)) - _pano.x * 0.5,
			float(d.get("py", 0.0)) - _pano.y * 0.5))
	b.set_meta(&"to", String(d.get("to", "")))
	# **出口那一颗记个号**：它不是"走过去"，是"离开这一夜"（f4_floor.go）。
	b.set_meta(&"exit", floor4 != null
			and bool(floor4.call("is_exit", String(d.get("to", "")))))
	var cap := Label.new()
	cap.name = "cap"
	cap.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	# **摆在标记下面，不摆在标记里面**：第一版用 PRESET_FULL_RECT + offset_top
	# 把字压在方框内，中文字号一放大就盖住中间那个人字箭头
	# （实机截图里「北通道 中」跟箭头糊成一团）。
	# 框加宽 80 px 是给长房名留的（「烘道 前段」比方框还宽）。
	cap.position = Vector2(-40.0, SIZE + 4.0)
	cap.size = Vector2(SIZE + 80.0, 34.0)
	cap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(cap)
	b.pressed.connect(_on_pressed.bind(String(d.get("to", ""))))
	add_child(b)
	_skin(cap, String(d.get("to", "")))
	return b


## 门牌上写的是**目标房间的名字**，走 Label + tr()（memory/ui-text-label-i18n）——
## 绝不烤进贴图。key 是 `F4_R_<房间 id 大写>`，i18n/ui.csv 里一间一行。
func _skin(l: Label, to: String) -> void:
	var key := "F4_R_" + to.to_upper()
	var txt := tr(key)
	if txt == key:                       # 还没翻译 -> 退回中文名，别显示 key
		txt = String(floor4.call("info", to).get("name_cn", to)) if floor4 else to
	l.text = txt
	I18n.apply_font(l, CAP_SIZE)
	l.add_theme_color_override("font_color", C_CAP)


## 鼠标压着的那扇门通向哪儿。空串 = 没压着（走路过场里也算没压着）。
func hovered_to() -> String:
	return _hover_to


func _on_pressed(to: String) -> void:
	if floor4 != null:
		floor4.call("go", to)


# ================================================================ 每帧
func _process(_delta: float) -> void:
	if _bg == null or _btns.is_empty():
		return
	var vp := get_viewport()
	if vp == null:
		return
	var xf := vp.get_canvas_transform()
	var walking: bool = floor4 != null and bool(floor4.call("is_walking"))
	# 闪光灯现在还剩多亮（0..1）。找不到那盏灯就当一直亮着 ——
	# 宁可门牌太显眼，也不能让整层点不动。
	var fl: Node = floor4.get_node_or_null(^"flash_light") if floor4 else null
	var lit: float = float(fl.get("level")) if fl != null else 1.0
	var hov := ""
	for b in _btns:
		if not is_instance_valid(b):
			continue
		var world: Vector2 = _bg.get_global_transform() * (b.get_meta(&"local") as Vector2)
		var scr: Vector2 = xf * world
		b.position = scr - b.size * 0.5
		# 亮度 = 闪光灯还剩多亮。灯灭着就是那一档淡影子。
		var a: float = lerpf(A_DARK, A_LIT, clampf(lit, 0.0, 1.0))
		# **出口那一颗永远全亮**（同 3F 的 `ele_home`）。
		#
		# 摸黑关卡里必须有一个永远看得见的锚点，否则 887 m² 全靠记路 ——
		# 那不是紧张是烦躁。而且这一颗给出去也不亏：电梯是**你自己的退路**，
		# 不是秘密；知道它在哪儿反而让"要不要现在收工"变成一个真的选择。
		if b.is_hovered():
			hov = String(b.get_meta(&"to", ""))
		if bool(b.get_meta(&"exit", false)):
			a = A_LIT
		# 走路那 0.84 秒把按钮全收起来：过场里点第二扇门会让人**穿墙**
		# （目标房间还没换、按钮还是上一间的）。`go()` 里也有 `_busy` 挡着，
		# 这儿收起来是为了让"现在点不了"这件事看得见。
		b.modulate.a = 0.0 if walking else a
		b.mouse_filter = (Control.MOUSE_FILTER_IGNORE if walking
				else Control.MOUSE_FILTER_STOP)
	_hover_to = "" if walking else hov
