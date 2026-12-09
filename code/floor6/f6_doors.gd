extends Control

## 挂在 floor6.tscn 的 `hud/doors` 上 —— **门按钮**（点击式移动的那个"点"）
##
## ## 按钮是运行时生成的，不烤进 tscn
##
## 2F 那 25 个箭头是 `gen_f2_arrows.py --write` 写进 floor2.tscn 的。
## 5F 有 48 条门记录（24 扇门，两边各记一次），而且那个生成脚本自己还带着
## bug（2026-09-03 实测：会插重复的 `go_next` 节点、把每个 Label 的
## `layout_mode` 丢掉）。所以这里照 4F 的做法：
##
##     读 `2d/f6/rooms.json`，进哪间屋就长哪几颗按钮
##
## 代价是编辑器里看不见按钮；换来的是改地图只要重跑 `export_f6_meta.py`。
##
## ## 为什么挂在 CanvasLayer 上而不是 `bg` 底下
##
## 挂在主画布里的按钮会跟着相机一起平移、跟着 `bg` 的缩放一起放大 ——
## 缩放是 2，按钮就变成两倍大。挂在 CanvasLayer 上，按钮永远是屏幕像素，
## 位置由这个脚本每帧投影出来。
##
## ## 三种按钮
##
##     普通门   琥珀色标记 + 目标房间名
##     出口     电梯那一颗。**永远全亮** —— 它不是一扇门，是"下班"
##     锁着的   CEO 办公室那一颗（geom 的 `PRIV`，要 BOSS）。压暗 + 名字变红
##              + 一把小锁；点得动（要让玩家听见那声锁响、看见提示），
##              但人不会走过去
##
## 锁那一颗**不隐藏**（用户令的意思是"需要特权"，不是"看不见"）：
## 而且现在没有升到 BOSS 的路子，所以**每一次**上这一层它都是锁着的。
## 看得见、走得到、刷不开 —— 规划沙盒就在那扇门后面（`SANDBOX`），
## 这把锁是在给以后那台"制作引擎"占位，不是在卡路。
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
## 同 `code/floor4/f4_doors.gd` / `code/floor3/f3_room_btn.gd` 的做法。

## 标记贴图**直接借 4F 那两张**（`2d/f4/door_mark*.png`）。
##
## 借得有道理：两层的门在画面里长得一样 —— 一个竖着的黑洞 + 一圈门套，
## 而那张图画的就是"四个角的短括号 + 一个朝上的人字箭头"，
## 说的是"这个洞能进"。5F 的门洞更矮更窄，标记跟着小一档（见 SIZE）。
##
## 重画一套 5F 专用的没有意义，只会多两张要维护的图。
const T_MARK := preload("res://2d/f4/door_mark.png")
const T_MARK_HOVER := preload("res://2d/f4/door_mark_hover.png")

## 按钮多大（屏幕像素）。**是屏幕像素不是全景像素** —— 挂在 CanvasLayer 上，
## 不受 bg 的 scale=2 影响。比 4F 那 128 小一档：这一层的门只有 2.10 m 高
## （工厂门是 2.45），标记跟门洞差太多就飘在洞外面了。
const SIZE := 112.0

## 平时的透明度 / 鼠标悬上去的透明度。
##
## **这一层是亮的**，所以底不用像 4F 那样压到 0.16（那是给摸黑层用的）——
## 亮场里 0.16 的琥珀标记在白墙上根本看不见。0.72 是"看得出是个可点的东西，
## 又不至于盖住画面"。
const A_IDLE := 0.72
const A_HOVER := 1.0
## 锁着那颗再压一档 —— 灰掉的按钮就该比能用的暗。
const A_LOCKED := 0.42

## 门牌上的字号 + 颜色（跟 2F/3F/4F 同一套琥珀）。
const CAP_SIZE := 22
const C_CAP := Color(0.910, 0.659, 0.361)
## 锁着的那颗用锈红 —— 跟地图上电梯那圈红是同一个色，全作只在"别过去"
## 和"你从这儿来"两件事上用它。
const C_LOCK := Color(0.816, 0.376, 0.290)

@onready var floor6: Node = get_tree().get_first_node_in_group("f6_floor")

## 鼠标现在压在哪一扇门上（目标房间 id，没压着就是空串）。
## 手机上那张平面图靠它决定亮哪一格（用户令 2026-09-05：「鼠标碰到
## 前进什么地方的按钮后 地图会有方格亮起代表通向位置」，并且
## 「整个项目里面涉及这种点击式移动并且有地图的 全部带上这个功能」）。
##
## **由这儿往外报，不让地图自己去猜**：按钮是这个脚本每帧投影出来的，
## 屏幕位置只有它自己知道；地图那边去做命中判定等于把投影那套抄第二份。
var _hover_to := ""

var _btns: Array[TextureButton] = []
var _bg: Sprite2D
var _pano := Vector2(2880, 960)


func _ready() -> void:
	# 这一层自己不接鼠标 —— 只有生成出来的按钮接。不设的话整块 Control
	# 会把点击吞掉，转头都转不了。
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	if floor6 == null:
		floor6 = _find_floor()
	if floor6 != null:
		_bg = floor6.get_node_or_null(^"bg") as Sprite2D
	I18n.locale_changed.connect(_on_locale)


func _exit_tree() -> void:
	if I18n.locale_changed.is_connected(_on_locale):
		I18n.locale_changed.disconnect(_on_locale)


func _on_locale(_code: String) -> void:
	if floor6 != null:
		rebuild(String(floor6.get("room")))


func _find_floor() -> Node:
	var n: Node = self
	while n != null:
		if n.has_method(&"go") and n.has_method(&"neighbours"):
			return n
		n = n.get_parent()
	return null


# ================================================================ 生成
func rebuild(rid: String) -> void:
	# **每次重读全景尺寸**：这个节点的 `_ready()` 比 Floor6 的先跑
	# （子节点先 ready），那时候 `meta` 还是空的 —— 只在 _ready 里读一次的话
	# 拿到的永远是默认值。默认值碰巧也是 2880x960，所以这个 bug 不会当场炸，
	# 只会在以后改了全景尺寸时让所有门按钮整体偏移。
	if floor6 != null:
		if _bg == null:
			_bg = floor6.get_node_or_null(^"bg") as Sprite2D
		var p: Variant = (floor6.get("meta") as Dictionary).get("pano")
		if p is Dictionary:
			_pano = Vector2(float(p.get("w", 2880)), float(p.get("h", 960)))
	for b in _btns:
		if is_instance_valid(b):
			b.queue_free()
	_btns.clear()
	_hover_to = ""
	if floor6 == null or rid.is_empty():
		return
	var r: Dictionary = floor6.call("info", rid)
	for d_any in (r.get("doors", []) as Array):
		_btns.append(_make(d_any as Dictionary))


func _make(d: Dictionary) -> TextureButton:
	var to := String(d.get("to", ""))
	var b := TextureButton.new()
	b.name = "to_" + (to if not to.is_empty() else "?")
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
	b.set_meta(&"to", to)
	# **出口那一颗记个号**：它不是"走过去"，是"离开这一夜"（f6_floor.go）。
	b.set_meta(&"exit", floor6 != null and bool(floor6.call("is_exit", to)))
	var locked: bool = floor6 != null and bool(floor6.call("is_locked_room", to)) \
			and not bool(floor6.call("can_enter", to))
	b.set_meta(&"locked", locked)
	var cap := Label.new()
	cap.name = "cap"
	cap.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	# **摆在标记下面，不摆在标记里面**：压在方框里的话中文字号一放大
	# 就盖住中间那个人字箭头（4F 第一版实测过）。
	# 框加宽 80 px 是给长房名留的（「梦境测试房」比方框还宽）。
	cap.position = Vector2(-40.0, SIZE + 4.0)
	cap.size = Vector2(SIZE + 80.0, 34.0)
	cap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(cap)
	b.pressed.connect(_on_pressed.bind(to))
	add_child(b)
	_skin(cap, to, locked)
	if locked:
		_add_lock(b)
	return b


## 锁着那颗右上角贴一把小锁。
##
## **画成图形不是写字**：跟手机地图上那把锁是同一个符号（gen_map_6f.draw_lock），
## 地图上认得的东西，走到门口还认得。字要走 Label + tr()，见 `_skin`。
func _add_lock(b: TextureButton) -> void:
	var k := Control.new()
	k.name = "lock"
	k.mouse_filter = Control.MOUSE_FILTER_IGNORE
	k.position = Vector2(SIZE * 0.62, -SIZE * 0.06)
	k.size = Vector2(34, 34)
	# 锁体（实心方块）+ 锁梁（上面一道横杠 + 两个立柱）。ColorRect 拼出来的
	# 三块小方块 —— 34 px 见方的图标，画曲线没意义，剪影才是全部。
	var body := ColorRect.new()
	body.color = C_LOCK
	body.position = Vector2(4, 15)
	body.size = Vector2(24, 17)
	k.add_child(body)
	var top := ColorRect.new()
	top.color = C_LOCK
	top.position = Vector2(9, 4)
	top.size = Vector2(14, 4)
	k.add_child(top)
	for x in [9.0, 19.0]:
		var leg := ColorRect.new()
		leg.color = C_LOCK
		leg.position = Vector2(x, 4)
		leg.size = Vector2(4, 12)
		k.add_child(leg)
	b.add_child(k)


## 门牌上写的是**目标房间的名字**，走 Label + tr()（memory/ui-text-label-i18n）——
## 绝不烤进贴图。key 是 `F6_R_<房间 id 大写>`，i18n/ui.csv 里一间一行。
func _skin(l: Label, to: String, locked: bool) -> void:
	var key := "F6_R_" + to.to_upper()
	var txt := tr(key)
	if txt == key:                       # 还没翻译 -> 退回中文名，别显示 key
		txt = String(floor6.call("info", to).get("name_cn", to)) if floor6 else to
	l.text = txt
	I18n.apply_font(l, CAP_SIZE)
	l.add_theme_color_override("font_color", C_LOCK if locked else C_CAP)


## 鼠标压着的那扇门通向哪儿。空串 = 没压着（走路过场里也算没压着）。
func hovered_to() -> String:
	return _hover_to


func _on_pressed(to: String) -> void:
	if floor6 != null:
		floor6.call("go", to)


# ================================================================ 每帧
func _process(_delta: float) -> void:
	if _bg == null or _btns.is_empty():
		return
	var vp := get_viewport()
	if vp == null:
		return
	var xf := vp.get_canvas_transform()
	var walking: bool = floor6 != null and bool(floor6.call("is_walking"))
	var hov := ""
	for b in _btns:
		if not is_instance_valid(b):
			continue
		var world: Vector2 = _bg.get_global_transform() * (b.get_meta(&"local") as Vector2)
		b.position = (xf * world) - b.size * 0.5
		var a := A_IDLE
		if b.is_hovered():
			hov = String(b.get_meta(&"to", ""))
		if bool(b.get_meta(&"locked", false)):
			a = A_LOCKED
		elif b.is_hovered() or bool(b.get_meta(&"exit", false)):
			# **出口那一颗永远全亮**（同 3F 的 ele_home / 4F 的 is_exit）：
			# 电梯是你自己的退路，不是秘密。知道它在哪儿，
			# "要不要现在收工"才是个真的选择。
			a = A_HOVER
		# **走 self_modulate 不走 modulate**（memory/ui-text-label-i18n 那条踩过）：
		# modulate 会传给子节点，门牌那行字会跟着一起淡掉，读起来像字要消失了。
		# 名字必须一直是实的 —— 它是"那扇门通去哪儿"的唯一说明。
		b.self_modulate.a = 0.0 if walking else a
		var cap := b.get_node_or_null(^"cap") as Control
		if cap != null:
			cap.modulate.a = 0.0 if walking else 1.0
		var lk := b.get_node_or_null(^"lock") as Control
		if lk != null:
			lk.modulate.a = 0.0 if walking else 1.0
		# 走路那 0.84 秒把按钮全收起来：过场里点第二扇门会让人**穿墙**
		# （目标房间还没换、按钮还是上一间的）。`go()` 里也有 `_busy` 挡着，
		# 这儿收起来是为了让"现在点不了"这件事看得见。
		b.mouse_filter = (Control.MOUSE_FILTER_IGNORE if walking
				else Control.MOUSE_FILTER_STOP)
	_hover_to = "" if walking else hov
