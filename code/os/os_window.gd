extends Control

## 一扇窗 —— 标题栏 + 三颗键 + 内容区，能拖、能最小化、能最大化
##
## 「牛来 OS」里五个 app 各住一扇。窗本身**不认识任何一个 app**：
## `mount()` 把一块 Control 塞进内容区就完事，app 那边一行窗口代码都没有。
##
## ## 标题栏那三颗键为什么是自己画的
##
## 缩小 / 还原 / 关闭这三个符号 —— `-` `□` `✕` —— 在 term5x7 里只有 `-`
## 有字形（那套字一共 69 个：空格 ' - . / 0-9 : ? A-Z a-z）。
## 拿字体画的话英文档下另外两颗是豆腐块。所以三颗都走 `draw` 信号自己描线，
## 跟字体彻底脱钩，换语言也不用重画。
##
## （`CanvasItem.draw` 是**信号**，在 `_draw()` 之后发 —— 所以 Button 先画
## 自己的 StyleBox，我们的线画在上面。不用为三颗键各写一个子类。）
##
## ## 拖动的边界
##
## 只夹**标题栏**，不夹整扇窗：窗比桌面还高的时候（浏览器那扇 1180 高，
## 桌面 1504 高，暂时不会）夹整扇会把窗钉死在一个位置动不了。
## 夹标题栏保证"抓得回来"这件事，同时允许窗体探出屏幕右下 —— 那是所有
## 桌面系统的行为。

const UI := preload("res://code/os/os_ui.gd")

## 关掉了。桌面接这个信号去销毁窗口 + 收掉任务栏那颗按钮。
signal closed(win: Control)
## 想被提到最前（点了标题栏 / 从任务栏点回来）。
signal raised(win: Control)
## 最小化 / 还原了。任务栏按钮的按下态跟着它变。
signal shown_changed(win: Control)

const BTN_W := 62.0
const BTN_H := 50.0

## 这扇窗装的是哪个 app（`os_desktop.APPS` 里的 id）。桌面靠它去重。
var app_id := ""
## 标题的翻译 key。**存 key 不存字** —— 切语言要重刷（memory/ui-text-label-i18n）。
var title_key := ""
## 桌面可用区（扣掉任务栏）。拖动和最大化都夹在这里面。
var desk: Rect2 = Rect2(0, 0, 2560, 1504)
## 是不是当前激活的那扇。标题栏配色只看它。
var active := false

var _bar: Panel
var _title: Label
var _ico: TextureRect
var _keys: Array[Button] = []
var _hold: Control                  # 内容容器
var _drag := false
var _grab := Vector2.ZERO
var _maxed := false
var _saved := Rect2()


func _ready() -> void:
	# 窗体自己吃掉鼠标：不吃的话点在窗体空白处会穿过去点到桌面图标上。
	mouse_filter = Control.MOUSE_FILTER_STOP
	clip_contents = true


## 建一扇窗。`content` 会被撑满内容区。
func setup(id: String, tkey: String, icon_name: String, content: Control,
		sz: Vector2i) -> void:
	app_id = id
	title_key = tkey
	name = "win_" + id
	size = Vector2(sz)
	custom_minimum_size = Vector2(560, 360)

	# ---- 标题栏
	_bar = Panel.new()
	_bar.name = "bar"
	_bar.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_bar.offset_left = UI.EDGE
	_bar.offset_right = -UI.EDGE
	_bar.offset_top = UI.EDGE
	_bar.offset_bottom = UI.EDGE + UI.BAR_H
	_bar.mouse_filter = Control.MOUSE_FILTER_STOP
	_bar.gui_input.connect(_bar_input)
	add_child(_bar)

	_ico = TextureRect.new()
	_ico.texture = UI.icon(icon_name)
	_ico.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_ico.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_ico.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# 52 而不是 44：信封那张图在 44 px 下会糊成一个叉。
	_ico.position = Vector2(14, (UI.BAR_H - 52) * 0.5)
	_ico.size = Vector2(52, 52)
	_bar.add_child(_ico)

	_title = Label.new()
	_title.name = "title"
	_title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_title.set_anchors_preset(Control.PRESET_FULL_RECT)
	_title.offset_left = 78.0
	_title.offset_right = -(BTN_W * 3.0 + 24.0)
	_title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_bar.add_child(_title)

	# 三颗键，右起：关闭 / 还原 / 缩小。**顺序跟 Windows 一样**，
	# 手会自己往右上角去点关闭。
	for i in 3:
		var b := Button.new()
		# **不设 `flat`。** Button 的 flat 会把 StyleBox 整个跳过 ——
		# 那样"鼠标压在关闭上会变红底"这件事就不会发生了
		# （`home.gd` 的 `_make_btn` 踩过同一个坑）。平时不显眼靠的是
		# normal 那块 StyleBox 本身全透明。
		b.focus_mode = Control.FOCUS_NONE
		b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		b.set_anchors_preset(Control.PRESET_TOP_RIGHT)
		b.position = Vector2(-BTN_W * (i + 1) - 8.0, (UI.BAR_H - BTN_H) * 0.5)
		b.size = Vector2(BTN_W, BTN_H)
		b.add_theme_stylebox_override("normal", UI.box(
				Color(0, 0, 0, 0), Color(0, 0, 0, 0), 0))
		b.add_theme_stylebox_override("hover", UI.box(
				UI.C_RAISE if i > 0 else UI.C_BAD, UI.C_LO, 0))
		b.add_theme_stylebox_override("pressed", UI.box(
				UI.C_BAR, UI.C_LO, 0))
		b.draw.connect(_draw_key.bind(b, i))
		_bar.add_child(b)
		_keys.append(b)
	_keys[0].pressed.connect(func() -> void: closed.emit(self))
	_keys[1].pressed.connect(toggle_max)
	_keys[2].pressed.connect(minimize)

	# ---- 内容区
	_hold = MarginContainer.new()
	_hold.name = "hold"
	_hold.set_anchors_preset(Control.PRESET_FULL_RECT)
	_hold.offset_left = UI.EDGE + 3
	_hold.offset_right = -(UI.EDGE + 3)
	_hold.offset_top = UI.EDGE + UI.BAR_H + 3
	_hold.offset_bottom = -(UI.EDGE + 3)
	_hold.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_hold)
	content.set_anchors_preset(Control.PRESET_FULL_RECT)
	_hold.add_child(content)

	set_active(true)
	refresh_lang()


## 内容那块。app 之间要互相找（现在没人用）时走这个，别去猜节点路径。
func content() -> Control:
	return _hold.get_child(0) as Control if _hold.get_child_count() > 0 else null


func refresh_lang() -> void:
	UI.put(_title, tr(title_key), UI.S_BODY)
	_paint()


func set_active(on: bool) -> void:
	active = on
	_paint()


## 标题栏配色。**激活 = 黑底 + 蓝边 + 蓝字**（用户令 2026-09-08），
## 未激活 = 暗青底、青字、没有边。
##
## 蓝那一版的第一次做成了"蓝底黑字"，用户要的是**只有边框和字是蓝的、
## 中间还是黑的**：蓝底是一整条色块，黑底蓝边只是一道轮廓 —— 后者跟这套
## 界面别处（面板一律近黑 + 一圈线）是同一个说法。
##
## **激活和不激活必须不一样**：中间有一版把两者统一成同一个样子，
## 用户当天就说那条忽略。光靠窗框那圈琥珀去说"哪扇在最前面"太弱了 ——
## 标题栏是最先被看到的地方。
func _paint() -> void:
	if _bar == null:
		return
	_bar.add_theme_stylebox_override("panel",
			UI.box(UI.C_WELL if active else UI.C_BAR,
					UI.C_TITLE if active else UI.C_LO, 2 if active else 0))
	UI.tint(_title, UI.C_TITLE if active else UI.C_INK)
	_ico.modulate = Color(1, 1, 1, 1.0 if active else 0.55)
	for b in _keys:
		b.queue_redraw()
	queue_redraw()


# ============================================================================
#  画
# ============================================================================
## 窗框：一块面 + 一圈凸起的斜角 + 内容区那圈凹陷。
## 斜角要两个颜色，`StyleBoxFlat.border_color` 只有一个 —— 见 os_ui.bevel()。
func _draw() -> void:
	var r := Rect2(Vector2.ZERO, size)
	draw_rect(r, UI.C_FACE)
	UI.bevel(self, r, 1, float(UI.EDGE))
	# 激活的那扇再描一圈琥珀，隔着半个屏幕也看得出焦点在哪儿
	if active:
		draw_rect(r.grow(-float(UI.EDGE)), UI.C_KEY, false, 2.0)
	UI.bevel(self, Rect2(Vector2(UI.EDGE, UI.EDGE + UI.BAR_H),
			Vector2(size.x - UI.EDGE * 2, size.y - UI.EDGE * 2 - UI.BAR_H)),
			-1, 3.0)


## 三颗键的符号。i: 0=关闭 1=还原 2=缩小（跟 _keys 的下标一致）。
##
## **每一句都要写成 `b.draw_xxx()`，不能光写 `draw_xxx()`。**
## 这个函数虽然是接在 `b.draw` 上的，但它的 `self` 是**窗口**不是那颗按钮 ——
## 不写前缀就是让窗口去画，而窗口这一刻并没有在画，引擎当场报
## "Drawing is only allowed inside this node's `_draw()`"，三颗键一个都不出来。
## 三颗键上那几笔线的颜色。
##
## **原来激活时画的是 `C_WELL`（近黑）** —— 那是给琥珀底的标题栏配的。
## 标题栏改成黑底之后（2026-09-08），黑线画在黑底上等于三颗键消失，
## 只剩鼠标划过去才冒出来。用户当场点出来了（「注意窗口上面 3 个操作按钮
## 的可见性」）。现在跟标题的字同色：激活是蓝、不激活是青，
## **两种底上都看得见**；悬停一律提到白 —— 关闭那颗悬停时底是红的，
## 白线在红底和黑底上都成立，不用再分一次情况。
func _draw_key(b: Button, i: int) -> void:
	var c := UI.C_TITLE if active else UI.C_INK
	if b.is_hovered():
		c = Color(1, 1, 1, 1)
	var m := b.size * 0.5
	var h := 12.0
	match i:
		0:
			b.draw_line(m - Vector2(h, h), m + Vector2(h, h), c, 3.0, true)
			b.draw_line(m + Vector2(h, -h), m + Vector2(-h, h), c, 3.0, true)
		1:
			if _maxed:
				# 还原：两个错开的小方框，跟"最大化"一眼分得开
				b.draw_rect(Rect2(m - Vector2(h, h - 4),
						Vector2(h * 1.7, h * 1.7)), c, false, 3.0)
				b.draw_rect(Rect2(m - Vector2(h - 5, h),
						Vector2(h * 1.7, h * 1.7)), c, false, 3.0)
			else:
				b.draw_rect(Rect2(m - Vector2(h, h), Vector2(h * 2, h * 2)), c,
						false, 3.0)
		2:
			b.draw_line(m + Vector2(-h, h * 0.6), m + Vector2(h, h * 0.6), c, 3.0)


# ============================================================================
#  拖 / 缩 / 关
# ============================================================================
func _bar_input(e: InputEvent) -> void:
	var mb := e as InputEventMouseButton
	if mb != null and mb.button_index == MOUSE_BUTTON_LEFT:
		if mb.pressed:
			raised.emit(self)
			# 双击标题栏 = 最大化 / 还原。所有桌面系统都是这个手势。
			if mb.double_click:
				toggle_max()
				return
			# **拖最大化的窗 = 先还原成小窗再跟着走**（用户令 2026-09-08）。
			# 所有桌面系统都是这个手势，而且它替代了原来那条"最大化就不许拖"
			# —— 那条规矩解决的是"拖出一扇贴着边却不算最大化的窗"，
			# 现在拖之前就已经不是最大化了，同样不会出现那种状态。
			#
			# 抓手要**按比例换算**：最大化的窗可能有 2000 多宽，还原之后只有
			# 800，照搬原来的偏移会让窗口整个跳到光标左边老远。记下光标在
			# 标题栏上的横向比例，还原后放回同一个比例的位置，手感上窗口
			# 就是"在光标底下缩了一下"。
			_drag = true
			if _maxed:
				var f: float = (get_global_mouse_position().x
						- global_position.x) / maxf(1.0, size.x)
				var dy: float = get_global_mouse_position().y - global_position.y
				toggle_max()
				_grab = Vector2(f * size.x, minf(dy, float(UI.EDGE + UI.BAR_H)))
				position = get_global_mouse_position() - _grab
				_clamp()
			else:
				_grab = get_global_mouse_position() - global_position
		else:
			_drag = false
		accept_event()
		return
	var mm := e as InputEventMouseMotion
	if mm != null and _drag:
		position = get_global_mouse_position() - _grab
		_clamp()


## 把**标题栏**夹回桌面里（不是整扇窗，理由见文件头）。
func _clamp() -> void:
	var keep := 220.0        # 至少留这么宽的标题栏在屏幕里，抓得回来
	position.x = clampf(position.x, desk.position.x - size.x + keep,
			desk.end.x - keep)
	position.y = clampf(position.y, desk.position.y,
			desk.end.y - UI.BAR_H - UI.EDGE)


func toggle_max() -> void:
	if _maxed:
		_maxed = false
		position = _saved.position
		size = _saved.size
	else:
		_saved = Rect2(position, size)
		_maxed = true
		position = desk.position
		size = desk.size
	_clamp()
	_paint()


func minimize() -> void:
	visible = false
	shown_changed.emit(self)


func restore() -> void:
	visible = true
	shown_changed.emit(self)
	raised.emit(self)


## 桌面尺寸变了（现在只在建窗时调一次；留着给以后的分辨率切换）。
func set_desk(r: Rect2) -> void:
	desk = r
	if _maxed:
		position = r.position
		size = r.size
	_clamp()
