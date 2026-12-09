extends Control

## **双击监控里的牛来** -> 拿到那张异常权重表（用户令 2026-09-09）
##
##     「监控的 cam1 如果双击牛来(短时间双击) 会获取人工智能异常权重表格数据
##       这些都是存档里面只能获取一次」
##
## 挂在 `player/cam/display_screen` 底下，跟 `toy1` 和那十五颗机位键是**兄弟**。
##
## ## 它就是一块盖在牛来身上的透明命中区
##
## `toy1` 是 Sprite2D，Sprite2D 收不到鼠标（这个项目里已经踩过三回，
## 见 code/black_in_out.gd 的 `_block`）。所以这儿放一个 Control，
## **每帧照着 toy1 的矩形贴过去**：它显示在哪儿、多大，这块就在哪儿、多大。
##
## 照着贴而不是写死坐标，是因为牛来在 cam01 的站位有两套贴图
## （童体 / 成年体，`toy1.toy_data` 和 `adult_data` 的 px 不一样），
## 而且那两张表是渲染管线生成的、以后还会重渲（memory/char-cutout-full-body）。
## 写死一份坐标，换一次贴图就对不上，而且**不会报错** —— 表现是
## "双击没反应"，跟"已经拿过了"分不出来。
##
## ## **一个存档只能双击一次**（用户令 2026-09-09 又强调了一遍）
##
## 拿到之后 `_live()` 立刻返回 false：命中层让开鼠标、`_take()` 自己也再查
## 一道。判据是存档里那个 `evid_weight`，所以**换一夜、重进游戏、
## 重开这一局都不会再给第二份** —— 要再拿只能开新号或者用记忆消除器。
##
## ## 只在 cam01 有效
##
## 牛来会走到别的机位去，那些机位上双击**什么都不该发生**：用户点名的是
## cam1。判据是 `Global.player_view_cam == ROOM` 而不是 `toy1.visible` ——
## 后者在别的机位上也可能为真。两条都查。
##
## ## 「短时间双击」= 两下之间不超过 `DOUBLE` 秒
##
## 不用 `InputEventMouseButton.double_click`：那是操作系统的双击判定，
## 间隔跟着系统设置走，而且在 Godot 里对 Control 的 `gui_input`
## **有时不发**（取决于按钮是否吃掉了第一下）。自己数两下最稳，
## 而且门槛看得见、改得动。

## 哪个机位。1 = 表演舞台（`toy1.toy_data` 的房间号）。
const ROOM := 1
## 拿到之后往存档里写哪个键。**跟 `os_docs.EVID` 那张表的 flag 一致**。
const FLAG := "evid_weight"
## 两下之间最多隔多久算一次双击（秒）。
const DOUBLE := 0.40

const DOCS := preload("res://code/os/os_docs.gd")

const SZ := 28
const C_INK := Color(0.910, 0.659, 0.361)
const TOAST_SECS := 2.4
const TOAST_RISE := 56.0

var _toy: Sprite2D
var _last := -99.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	# **兄弟节点里找 toy1**，不写绝对路径 —— 这一层的节点名和层级在
	# main.tscn 里是用户手摆的，绝对路径改一次就断
	# （memory/dont-fix-user-placed-transforms：场景是作品内容）。
	_toy = get_parent().get_node_or_null(^"toy1") as Sprite2D
	if _toy == null:
		push_error("cam_niulai: 找不到兄弟节点 toy1")
	gui_input.connect(_on_input)


## 现在该不该收点击。三条都要真。
func _live() -> bool:
	if _toy == null or not _toy.visible:
		return false
	if int(Global.player_view_cam) != ROOM:
		return false
	return not bool(PlayersData.get_v(FLAG, false))


func _process(_delta: float) -> void:
	var on := _live()
	# 不该收的时候**让开鼠标**（IGNORE），别只是把 size 归零 ——
	# 归零的 Control 仍然会参与命中测试的遍历，而且以后有人给它加个
	# 最小尺寸就会莫名其妙挡住底下的机位键。
	mouse_filter = (Control.MOUSE_FILTER_STOP if on
			else Control.MOUSE_FILTER_IGNORE)
	if not on:
		return
	var tex := _toy.texture
	if tex == null:
		return
	var sz: Vector2 = tex.get_size() * _toy.scale
	# Sprite2D 默认 `centered = true`，所以它的 position 是**中心**。
	# 不判这一条的话，用户哪天在编辑器里关掉 centered，这块就整体偏半张图。
	var tl: Vector2 = (_toy.position - sz * 0.5 if _toy.centered
			else _toy.position)
	position = tl
	size = sz


func _on_input(e: InputEvent) -> void:
	var mb := e as InputEventMouseButton
	if mb == null or not mb.pressed or mb.button_index != MOUSE_BUTTON_LEFT:
		return
	if not _live():
		return
	accept_event()
	var now := float(Time.get_ticks_msec()) / 1000.0
	if now - _last <= DOUBLE:
		_last = -99.0                # 拿到了就复位，别让第三下再算一次双击
		_take()
		return
	_last = now


func _take() -> void:
	if bool(PlayersData.get_v(FLAG, false)):
		return
	PlayersData.set_v(FLAG, true)
	var nm := ""
	for d: Dictionary in DOCS.EVID:
		if String(d.get("flag", "")) == FLAG:
			nm = DOCS.txt_name(String(d["id"]))
	_toast("%s   %s" % [tr("EV_GOT"), nm])


## 飘一句话。**挂在 `player`（Camera2D）底下**，不挂自己底下 ——
## 自己是贴着牛来的一小块，而且随时会被 `_process` 改位置和尺寸，
## 字挂进来会跟着一起动。挂相机底下 = 屏幕正中偏下，位置是稳的。
func _toast(msg: String) -> void:
	# 往上找那台 Camera2D（`player`）。它的局部原点就是屏幕正中，
	# 而且不随监控画面开合而动。找不到就退回父节点，至少看得见。
	var host: Node = self
	while host != null and not (host is Camera2D):
		host = host.get_parent()
	if host == null:
		host = get_parent()
	var l := Label.new()
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.text = msg
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_color_override("font_color", C_INK)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	l.add_theme_constant_override("outline_size", 8)
	I18n.apply_font(l, SZ)
	host.add_child(l)
	l.reset_size()
	l.position = Vector2(-l.size.x * 0.5, 300.0)
	var tw := create_tween().set_parallel()
	tw.tween_property(l, "position:y", l.position.y - TOAST_RISE, TOAST_SECS)
	tw.tween_property(l, "modulate:a", 0.0, TOAST_SECS).set_ease(Tween.EASE_IN)
	await tw.finished
	if is_instance_valid(l):
		l.queue_free()
