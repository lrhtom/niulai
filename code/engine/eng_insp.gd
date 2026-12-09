extends RefCounted

## 制作引擎的**属性面板**零件 —— 排法照 Godot 的检查器（Inspector）。
##
## 用户令 2026-09-10：「会有地方显示这些 ui 的属性，并且布局参考 godot」。
## 「这些 ui」= 同一天做成能摆的那几样：标志页 / 主菜单上的字和按钮、夜班画面那几块、
## 跳杀图、保安室的门按钮和关门暗板、玩偶站位。（灯按钮 2026-09-11 删了。）
##
## 选中一件，右边「在这里改」就是它的属性，长这样（跟 Godot 选中一个节点一样）：
##
##     ■ 标题                         主菜单上的字      ← 抬头：名字 + 它是什么
##     ▾ 变换                                           ← 一节，点抬头能折起来
##         位置        x [   80   ]   y [  110  ]       ← x 红 / y 绿（Godot 4 的配色）
##         大小        [  100 %  ]
##         旋转        [   0°    ]   ↺   ↻
##     ▾ 外观
##         图标        -                 [选择] [x]
##
## 数字框照 Godot 的 EditorSpinSlider：**按住左右拖就改数字，点一下直接打字**，
## 光标放上去是左右箭头。旋转另外给两颗「转 15 度」的按钮（小孩不用打字也能转）。
##
## 字段名那一列比 W.row 的窄（NAME_W 320，W.row 是 420）—— 一行要放得下
## 「x [..] y [..]」两个框，还不能比检查器宽（engine_walk 的量宽体检会盯着）。

const UI := preload("res://code/os/os_ui.gd")
const W := preload("res://code/engine/eng_widgets.gd")

## 字段名那一列。中文「按下后的图标」6 字 x 48 = 288，英文 ICON WHEN ON 12 x 24 = 288。
const NAME_W := 320
const ROW_H := 64
## Godot 4 检查器里 x / y 的颜色（红 / 绿），宽高沿用同一对
const C_X := Color(0.96, 0.45, 0.45)
const C_Y := Color(0.50, 0.88, 0.50)


# ============================================================================
#  数字框：按住左右拖改数字，点一下打字（Godot 的 EditorSpinSlider）
# ============================================================================
class Spin extends LineEdit:
	signal changed(v: float)
	var value := 0.0
	var min_v := -1e9
	var max_v := 1e9
	var step := 1.0
	var decimals := 0
	var suffix := ""
	## 旋转用：折回 (-180, 180]，一直往一边拖也不会越转越大
	var wrap_deg := false
	## 拖多少屏幕像素算一步
	var px_per_step := 1.0

	var _press := false
	var _dragged := false
	var _press_x := 0.0
	var _start := 0.0
	var _editing := false

	func _init(v := 0.0, lo := -1e9, hi := 1e9, st := 1.0, dec := 0, suf := "", pps := 1.0) -> void:
		min_v = lo; max_v = hi; step = st; decimals = dec; suffix = suf; px_per_step = pps
		value = _fix(v)
		custom_minimum_size = Vector2(150, ROW_H - 6)
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		alignment = HORIZONTAL_ALIGNMENT_CENTER
		# **平时拿不到焦点**：拿到焦点就是在打字了。按下 / 拖动由 _gui_input 自己管，
		# 松手时没拖过才进打字（_begin_edit 里临时打开焦点）。
		focus_mode = Control.FOCUS_NONE
		context_menu_enabled = false
		mouse_default_cursor_shape = Control.CURSOR_HSIZE
		tooltip_text = TranslationServer.translate("FE_SPIN_TIP")
		add_theme_stylebox_override("normal", UI.box(UI.C_WELL, UI.C_LO, 3, 0, 8))
		add_theme_stylebox_override("focus", UI.box(UI.C_WELL, UI.C_KEY, 3, 0, 8))
		add_theme_stylebox_override("read_only", UI.box(UI.C_WELL, UI.C_LO, 3, 0, 8))
		UI.tint(self, UI.C_KEY)
		text_submitted.connect(func(_t: String): _end_edit(true))
		focus_exited.connect(func(): _end_edit(true))
		_show()

	func _fix(v: float) -> float:
		if wrap_deg:
			v = fposmod(v + 180.0, 360.0) - 180.0
			if is_equal_approx(v, -180.0):
				v = 180.0
		v = clampf(v, min_v, max_v)
		var m := pow(10.0, decimals)
		return roundf(v * m) / m

	## 从外面改（拖摆放台 / 点「放回原处」之后回填）：**不发 changed**
	func set_value(v: float) -> void:
		value = _fix(v)
		if not _editing:
			_show()

	func _num() -> String:
		return String.num(value, decimals) if decimals > 0 else str(roundi(value))

	func _show() -> void:
		var t := _num() + suffix
		text = t
		# 「°」term5x7 里没有：带着它就钉 cjk（数字在两套字里都有）
		UI.face(self, UI.S_TINY, not UI.drawable(suffix))

	func _commit_value(v: float) -> void:
		var nv := _fix(v)
		if is_equal_approx(nv, value):
			return
		value = nv
		changed.emit(value)

	func _gui_input(e: InputEvent) -> void:
		if _editing:
			var k := e as InputEventKey
			if k != null and k.pressed and (k.keycode == KEY_UP or k.keycode == KEY_DOWN):
				var cur := float(text) if text.is_valid_float() else value
				_commit_value(cur + (step if k.keycode == KEY_UP else -step))
				text = _num()
				accept_event()
			return            # 打字的时候交给 LineEdit 自己
		var mb := e as InputEventMouseButton
		if mb != null and mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				_press = true
				_dragged = false
				_press_x = mb.global_position.x
				_start = value
			else:
				if _press and not _dragged:
					_begin_edit()
				_press = false
			accept_event()
			return
		var mm := e as InputEventMouseMotion
		if mm != null and _press:
			var dx := mm.global_position.x - _press_x
			if not _dragged and absf(dx) > 3.0:
				_dragged = true
			if _dragged:
				_commit_value(_start + roundf(dx / maxf(0.1, px_per_step)) * step)
				_show()
			accept_event()

	func _begin_edit() -> void:
		_editing = true
		mouse_default_cursor_shape = Control.CURSOR_IBEAM
		focus_mode = Control.FOCUS_CLICK
		text = _num()
		grab_focus()
		select_all()

	func _end_edit(apply: bool) -> void:
		if not _editing:
			return
		_editing = false
		if apply and text.strip_edges().trim_suffix(suffix).is_valid_float():
			_commit_value(float(text.strip_edges().trim_suffix(suffix)))
		focus_mode = Control.FOCUS_NONE
		mouse_default_cursor_shape = Control.CURSOR_HSIZE
		if has_focus():
			release_focus()
		_show()

	func refresh_font() -> void:
		tooltip_text = TranslationServer.translate("FE_SPIN_TIP")
		_show()


# ============================================================================
#  两个数：x [..]  y [..]（Godot 的 Vector2 编辑器）
# ============================================================================
class Vec2 extends HBoxContainer:
	signal changed(x: float, y: float)
	var sx: Spin
	var sy: Spin

	func _init(x: float, y: float, lo := Vector2(-1e9, -1e9), hi := Vector2(1e9, 1e9),
			st := 1.0, dec := 0, labels := PackedStringArray(["x", "y"])) -> void:
		add_theme_constant_override("separation", 6)
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sx = _axis(labels[0], C_X, x, lo.x, hi.x, st, dec)
		sy = _axis(labels[1], C_Y, y, lo.y, hi.y, st, dec)

	func _axis(tag: String, col: Color, v: float, lo: float, hi: float, st: float, dec: int) -> Spin:
		var l := Label.new()
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		l.custom_minimum_size = Vector2(34, 0)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		UI.put(l, tag, UI.S_TINY)
		UI.tint(l, col)
		add_child(l)
		var s := Spin.new(v, lo, hi, st, dec)
		s.custom_minimum_size.x = 120
		s.changed.connect(func(_v: float): changed.emit(sx.value, sy.value))
		add_child(s)
		return s

	func set_values(x: float, y: float) -> void:
		sx.set_value(x)
		sy.set_value(y)


# ============================================================================
#  旋转：[  30°  ]  ↺  ↻
# ============================================================================
## 数字框能拖能打（一度一度调），两颗按钮一次 15 度（用户令那张单子里的「每次转 15°」）。
## 箭头钉 cjk：term5x7 没有 ↺ ↻（cjk.ttf 有，2026-09-10 查过）。
class Rot extends HBoxContainer:
	signal changed(deg: float)
	const STEP := 15.0
	var spin: Spin
	var _l: Button
	var _r: Button

	func _init(v := 0.0) -> void:
		add_theme_constant_override("separation", 6)
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		spin = Spin.new(v, -1e9, 1e9, 1.0, 0, "°", 2.0)
		spin.wrap_deg = true
		spin.set_value(v)
		spin.changed.connect(func(d: float): changed.emit(d))
		add_child(spin)
		_l = _btn("↺", -STEP)
		_r = _btn("↻", STEP)
		refresh_lang()

	func _btn(glyph: String, d: float) -> Button:
		var b := Button.new()
		UI.button(b, false, 12)
		UI.put(b, glyph, UI.S_TINY, true)
		b.custom_minimum_size = Vector2(76, ROW_H - 6)
		b.focus_mode = Control.FOCUS_NONE
		b.pressed.connect(func():
			spin._commit_value(spin.value + d)
			spin._show())
		add_child(b)
		return b

	func set_value(v: float) -> void:
		spin.set_value(v)

	func refresh_lang() -> void:
		UI.put(_l, "↺", UI.S_TINY, true)
		UI.put(_r, "↻", UI.S_TINY, true)
		_l.tooltip_text = TranslationServer.translate("FE_ROT_LEFT")
		_r.tooltip_text = TranslationServer.translate("FE_ROT_RIGHT")


# ============================================================================
#  一节：▾ 变换（点抬头折起来 / 打开）
# ============================================================================
## 折没折记在一张静态表里（按抬头的 key），检查器重建之后还是原来那样 ——
## Godot 也是这样：折起来的节换个节点再回来还是折着的。
class Section extends VBoxContainer:
	static var folded := {}
	var key := ""
	var extra := ""
	var body: VBoxContainer
	var _head: Button
	var _arrow: Label
	var _title: Label

	## `key` 是 i18n key；`extra` 是跟在后面的一截（比如「左门」），不翻译
	func _init(k: String, ext := "") -> void:
		key = k
		extra = ext
		set_meta(&"sec_key", k)
		add_theme_constant_override("separation", 8)
		_head = Button.new()
		_head.focus_mode = Control.FOCUS_NONE
		_head.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		_head.custom_minimum_size = Vector2(0, ROW_H - 10)
		_head.add_theme_stylebox_override("normal", UI.box(UI.C_RAISE, UI.C_LO, 2, 0, 10))
		_head.add_theme_stylebox_override("hover", UI.box(UI.C_BAR, UI.C_HI, 2, 0, 10))
		_head.add_theme_stylebox_override("pressed", UI.box(UI.C_BAR, UI.C_HI, 2, 0, 10))
		_head.pressed.connect(func():
			folded[_fold_id()] = not bool(folded.get(_fold_id(), false))
			_apply())
		add_child(_head)
		var hb := HBoxContainer.new()
		hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hb.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		hb.offset_left = 10
		hb.add_theme_constant_override("separation", 10)
		_head.add_child(hb)
		_arrow = Label.new()
		_arrow.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_arrow.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		_arrow.size_flags_vertical = Control.SIZE_FILL
		hb.add_child(_arrow)
		_title = Label.new()
		_title.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		_title.size_flags_vertical = Control.SIZE_FILL
		hb.add_child(_title)
		body = VBoxContainer.new()
		body.add_theme_constant_override("separation", 8)
		# 内容往里缩一截，跟 Godot 一样看得出「这几行属于这一节」
		var mg := MarginContainer.new()
		mg.add_theme_constant_override("margin_left", 18)
		mg.add_child(body)
		add_child(mg)
		refresh_lang()
		_apply()

	func _fold_id() -> String:
		return key + "|" + extra

	func _apply() -> void:
		var shut := bool(folded.get(_fold_id(), false))
		(body.get_parent() as Control).visible = not shut
		UI.put(_arrow, "▸" if shut else "▾", UI.S_TINY, true)
		UI.tint(_arrow, UI.C_KEY)

	func refresh_lang() -> void:
		var t := TranslationServer.translate(key)
		if not extra.is_empty():
			t = extra + "  ·  " + t
		UI.put_fit(_title, t, UI.S_TINY)
		UI.tint(_title, UI.C_INK)
		_apply()


# ============================================================================
#  抬头 + 一行
# ============================================================================
## 最上面那一行：■ 名字（琥珀、大一号）+ 右边一行小字说它是什么
## （Godot 检查器顶上是节点的图标 + 名字 + 类型）。
static func header(parent: Control, name: String, kind_key: String) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 12)
	var ic := Label.new()
	ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ic.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	UI.put(ic, "■", UI.S_TINY, true)
	UI.tint(ic, UI.C_KEY)
	h.add_child(ic)
	var n := Label.new()
	n.mouse_filter = Control.MOUSE_FILTER_IGNORE
	n.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	n.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	n.clip_text = true
	UI.put_fit(n, name, UI.S_BODY, 480.0)
	UI.tint(n, UI.C_KEY)
	h.add_child(n)
	if not kind_key.is_empty():
		var k := Label.new()
		k.mouse_filter = Control.MOUSE_FILTER_IGNORE
		k.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		k.set_meta(&"i18n_key", kind_key)
		UI.put(k, TranslationServer.translate(kind_key), UI.S_TINY)
		UI.tint(k, UI.C_DIM)
		h.add_child(k)
	parent.add_child(h)
	return h


## 一行属性：字段名（窄一列）+ 编辑器。结构跟 W.row 一样（HBox 带 i18n_key、
## 字段名的 Label 叫 "lab"），所以切语言时 W.refresh_tree 会把字段名一起刷掉，
## engine_walk 的「字段名切了」体检也照样量得到它。
static func row(parent: Control, key: String, editor: Control, help := "") -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 10)
	h.set_meta(&"i18n_key", key)
	var l := Label.new()
	l.name = "lab"
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.custom_minimum_size = Vector2(NAME_W, ROW_H - 6)
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.autowrap_mode = TextServer.AUTOWRAP_OFF
	l.clip_text = true
	UI.put(l, TranslationServer.translate(key), UI.S_TINY)
	UI.tint(l, UI.C_DIM)
	if not help.is_empty():
		l.tooltip_text = TranslationServer.translate(help)
	h.add_child(l)
	editor.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(editor)
	parent.add_child(h)
	return h


## 图片槽（W.ImageSlot）塞进属性表：字段名那列收窄到跟别的行对齐
static func image_row(parent: Control, slot: Control) -> void:
	var nm: Label = slot.get("_name")
	if nm != null:
		nm.custom_minimum_size.x = NAME_W
	parent.add_child(slot)
