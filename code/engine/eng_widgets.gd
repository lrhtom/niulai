extends RefCounted

## 制作引擎界面的**小控件** —— 数字步进 / 选项轮换 / 文本行 / 开关 / 图集框 / 音频槽 / 摆位器。
## （属性面板那一套 —— 能拖的数字框 / x y 两格 / 旋转 / 能折的节 —— 在 eng_insp.gd。）
##
## 样式全部从 `os_ui.gd` 取（用户令 2026-09-07：界面样式只有一个出处），
## 字体走 `UI.put()` / `UI.face()`（英文 term5x7 / 中文 cjk 配对档，见
## memory/ui-text-label-i18n）。**玩家自己敲的字**（房间名、台词、文件名）
## 一律 `pin_cjk`：term5x7 没有汉字，英文界面下会变豆腐块。
##
## 每个控件都是「值 + changed 信号」，页面只管把值写回项目字典再 mark_dirty()。

const UI := preload("res://code/os/os_ui.gd")
const MODEL := preload("res://code/engine/eng_model.gd")
const STORE := preload("res://code/engine/eng_store.gd")

## 字段名那一列的宽（像素）。中文按 60px 一字算，"到门后多久进攻" 7 字 = 420。
const LABEL_W := 420
const ROW_H := 72
const THUMB_W := 176
const THUMB_H := 120


# ============================================================================
#  收文档树拖过来的文件（用户令 2026-09-11「添加一个文档树可以显示图片和媒体文件」）
# ============================================================================
## 拖的数据长这样：`{"fe_file": 绝对路径, "kind": "image" / "audio" / "video"}`（eng_files.Row）。
##
## 三种槽收它：ImageSetBox（往图集后面加一张）、ImageSlot / AudioSlot（换成这一个）。
## 两件事：
##
##   1. **整棵子树都转给槽**：槽里的按钮、缩略图是 MOUSE_FILTER_STOP，拖到它们上面时
##      引擎只问它们、不往上问到槽本身 —— 所以每个子控件都挂 `set_drag_forwarding`。
##   2. **一开始拖，能放的槽全亮起来**（NOTIFICATION_DRAG_BEGIN / END，所有控件都收得到）：
##      小孩不知道「拖到哪儿」，亮着的就是能放的。
##
## 放下之后资源 id 找 engine.gd 的 `aid_for_file` 要：登记过的直接用，没登记的先导进来。
class Drop:
	static func kind(data: Variant) -> String:
		if data is Dictionary and (data as Dictionary).has("fe_file"):
			return String((data as Dictionary).get("kind", ""))
		return ""

	static func zone(root: Node, can: Callable, drop: Callable) -> void:
		var stack: Array = [root]
		while not stack.is_empty():
			var n: Node = stack.pop_back()
			if n is Control:
				(n as Control).set_drag_forwarding(Callable(), can, drop)
			stack.append_array(n.get_children())

	## 能放的槽亮着的样子：一层淡琥珀底 + 一圈琥珀边（画在槽自己的 _draw 里，垫在子控件下面）
	static func paint(ci: Control) -> void:
		var r := Rect2(Vector2(-6, -6), ci.size + Vector2(12, 12))
		ci.draw_rect(r, Color(UI.C_KEY, 0.10))
		ci.draw_rect(r, UI.C_KEY, false, 3.0)

	## 当前正在拖的东西是不是这种文件（槽在 DRAG_BEGIN 时问）
	static func dragging(ci: Control, want: String) -> bool:
		return kind(ci.get_viewport().gui_get_drag_data()) == want


# ============================================================================
#  数字步进  [-] 12.5 [+]
# ============================================================================
class Stepper extends HBoxContainer:
	signal changed(value: float)
	var value := 0.0
	var min_v := 0.0
	var max_v := 100.0
	var step := 1.0
	var decimals := 0
	var _edit: LineEdit
	var _minus: Button
	var _plus: Button

	func _init(v := 0.0, lo := 0.0, hi := 100.0, st := 1.0, dec := 0) -> void:
		value = v; min_v = lo; max_v = hi; step = st; decimals = dec
		add_theme_constant_override("separation", 6)
		_minus = Button.new()
		UI.put(_minus, "-", UI.S_TINY, true)
		UI.button(_minus, false, 14)
		_minus.custom_minimum_size = Vector2(64, ROW_H - 8)
		_minus.pressed.connect(func(): set_value(value - step, true))
		add_child(_minus)
		_edit = LineEdit.new()
		_edit.custom_minimum_size = Vector2(170, ROW_H - 8)
		_edit.alignment = HORIZONTAL_ALIGNMENT_CENTER
		_edit.focus_mode = Control.FOCUS_CLICK
		UI.face(_edit, UI.S_TINY)
		UI.tint(_edit, UI.C_KEY)
		_edit.add_theme_stylebox_override("normal", UI.box(UI.C_WELL, UI.C_LO, 3, 0, 8))
		_edit.add_theme_stylebox_override("focus", UI.box(UI.C_WELL, UI.C_KEY, 3, 0, 8))
		_edit.text_submitted.connect(func(t: String): _commit(t))
		_edit.focus_exited.connect(func(): _commit(_edit.text))
		add_child(_edit)
		_plus = Button.new()
		UI.put(_plus, "+", UI.S_TINY, true)
		UI.button(_plus, false, 14)
		_plus.custom_minimum_size = Vector2(64, ROW_H - 8)
		_plus.pressed.connect(func(): set_value(value + step, true))
		add_child(_plus)
		_show()

	func _commit(t: String) -> void:
		if t.is_valid_float():
			set_value(float(t), true)
		else:
			_show()

	func set_value(v: float, emit := false) -> void:
		v = clampf(v, min_v, max_v)
		if decimals == 0:
			v = roundf(v)
		else:
			var m := pow(10.0, decimals)
			v = roundf(v * m) / m
		var changed_ := not is_equal_approx(v, value)
		value = v
		_show()
		if emit and changed_:
			changed.emit(value)

	func _show() -> void:
		_edit.text = String.num(value, decimals) if decimals > 0 else str(int(value))

	func refresh_font() -> void:
		UI.put(_minus, "-", UI.S_TINY, true)
		UI.put(_plus, "+", UI.S_TINY, true)
		UI.face(_edit, UI.S_TINY)


# ============================================================================
#  选项轮换  [<]  故障  [>]
# ============================================================================
class Cycler extends HBoxContainer:
	signal changed(value: String)
	var options: Array = []
	var value := ""
	## 值 -> 显示文字。没有的话原样显示（钉 cjk，因为可能是房间名）
	var keys: Dictionary = {}
	var _lab: Label
	var _prev: Button
	var _next: Button

	func _init(opts: Array, v := "", key_map := {}) -> void:
		options = opts
		keys = key_map
		value = v if v in opts else (String(opts[0]) if not opts.is_empty() else "")
		add_theme_constant_override("separation", 6)
		_prev = Button.new()
		UI.put(_prev, "<", UI.S_TINY, true)
		UI.button(_prev, false, 14)
		_prev.custom_minimum_size = Vector2(64, ROW_H - 8)
		_prev.pressed.connect(func(): _shift(-1))
		add_child(_prev)
		_lab = Label.new()
		_lab.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_lab.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_lab.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		_lab.custom_minimum_size = Vector2(220, ROW_H - 8)
		_lab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_lab.clip_text = true
		add_child(_lab)
		_next = Button.new()
		UI.put(_next, ">", UI.S_TINY, true)
		UI.button(_next, false, 14)
		_next.custom_minimum_size = Vector2(64, ROW_H - 8)
		_next.pressed.connect(func(): _shift(1))
		add_child(_next)
		_show()

	func _shift(d: int) -> void:
		if options.is_empty():
			return
		var i := options.find(value)
		i = posmod(i + d, options.size())
		value = String(options[i])
		_show()
		changed.emit(value)

	func set_options(opts: Array, v := "") -> void:
		options = opts
		value = v if v in opts else (String(opts[0]) if not opts.is_empty() else "")
		_show()

	func set_value(v: String) -> void:
		value = v
		_show()

	func _show() -> void:
		if keys.has(value):
			UI.put_fit(_lab, tr(String(keys[value])), UI.S_TINY)
		else:
			UI.put_fit(_lab, value, UI.S_TINY)
		UI.tint(_lab, UI.C_KEY)

	func refresh_font() -> void:
		UI.put(_prev, "<", UI.S_TINY, true)
		UI.put(_next, ">", UI.S_TINY, true)
		_show()


# ============================================================================
#  文本输入
# ============================================================================
class TextBox extends LineEdit:
	signal changed(text: String)

	func _init(v := "", placeholder := "") -> void:
		text = v
		placeholder_text = placeholder
		custom_minimum_size = Vector2(300, ROW_H - 8)
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		focus_mode = Control.FOCUS_CLICK
		# 玩家敲进来的字：钉 cjk（英文界面下 term5x7 画不出汉字）
		UI.face(self, UI.S_TINY, true)
		UI.tint(self, UI.C_INK)
		add_theme_color_override("font_placeholder_color", UI.C_DIM)
		add_theme_stylebox_override("normal", UI.box(UI.C_WELL, UI.C_LO, 3, 0, 12))
		add_theme_stylebox_override("focus", UI.box(UI.C_WELL, UI.C_KEY, 3, 0, 12))
		text_changed.connect(func(t: String): changed.emit(t))

	func refresh_font() -> void:
		UI.face(self, UI.S_TINY, true)


class MultiText extends TextEdit:
	signal changed(text: String)

	func _init(v := "") -> void:
		text = v
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		size_flags_vertical = Control.SIZE_EXPAND_FILL
		wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
		focus_mode = Control.FOCUS_CLICK
		UI.face(self, UI.S_TINY, true)
		UI.tint(self, UI.C_INK)
		add_theme_color_override("font_readonly_color", UI.C_DIM)
		add_theme_color_override("caret_color", UI.C_KEY)
		add_theme_stylebox_override("normal", UI.box(UI.C_WELL, UI.C_LO, 3, 0, 12))
		add_theme_stylebox_override("focus", UI.box(UI.C_WELL, UI.C_KEY, 3, 0, 12))
		add_theme_stylebox_override("read_only", UI.box(UI.C_WELL, UI.C_LO, 3, 0, 12))
		text_changed.connect(func(): changed.emit(text))

	func refresh_font() -> void:
		UI.face(self, UI.S_TINY, true)


# ============================================================================
#  开关  [ 开 ] / [ 关 ]
# ============================================================================
class Toggle extends Button:
	signal changed(on: bool)
	var on := false

	func _init(v := false) -> void:
		on = v
		custom_minimum_size = Vector2(150, ROW_H - 8)
		_show()
		pressed.connect(func(): on = not on; _show(); changed.emit(on))

	func set_on(v: bool) -> void:
		on = v
		_show()

	func _show() -> void:
		UI.put(self, tr("FE_ON") if on else tr("FE_OFF"), UI.S_TINY)
		UI.button(self, on, 14)

	func refresh_font() -> void:
		_show()


# ============================================================================
#  图集框：缩略图一排 + 添加 / AI / 清空 + 间隔 + 动画预览
# ============================================================================
## `ctx` 是 engine.gd（要它选文件、导资源、拿贴图、喊 AI）。
class ImageSetBox extends VBoxContainer:
	signal changed
	var ctx: Node
	var set_ref: Dictionary            # 直接指向项目里那个 {images, interval}
	var with_interval := true
	var ai_hint := ""                  # AI 生成时给的默认提示词
	var _strip: HBoxContainer
	var _interval: Stepper
	var _preview: TextureRect
	var _count: Label
	var _t := 0.0
	var _btn_add: Button
	var _btn_ai: Button
	var _btn_clear: Button
	var _interval_lab: Label

	func _init(c: Node, s: Dictionary, interval := true, hint := "") -> void:
		ctx = c
		set_ref = s
		with_interval = interval
		ai_hint = hint
		add_theme_constant_override("separation", 8)
		var top := HBoxContainer.new()
		top.add_theme_constant_override("separation", 10)
		add_child(top)
		_preview = TextureRect.new()
		_preview.custom_minimum_size = Vector2(THUMB_W * 1.5, THUMB_H * 1.5)
		_preview.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		_preview.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		_preview.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var pp := PanelContainer.new()
		pp.add_theme_stylebox_override("panel", UI.box(UI.C_WELL, UI.C_LO, 3, 0, 4))
		pp.add_child(_preview)
		top.add_child(pp)
		var right := VBoxContainer.new()
		right.add_theme_constant_override("separation", 8)
		right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		top.add_child(right)
		var btns := HBoxContainer.new()
		btns.add_theme_constant_override("separation", 8)
		right.add_child(btns)
		_btn_add = Button.new()
		UI.button(_btn_add, true, 14)
		_btn_add.pressed.connect(_on_add)
		btns.add_child(_btn_add)
		_btn_ai = Button.new()
		UI.button(_btn_ai, false, 14)
		_btn_ai.pressed.connect(_on_ai)
		btns.add_child(_btn_ai)
		_btn_clear = Button.new()
		UI.button(_btn_clear, false, 14)
		_btn_clear.pressed.connect(_on_clear)
		btns.add_child(_btn_clear)
		_count = Label.new()
		_count.mouse_filter = Control.MOUSE_FILTER_IGNORE
		right.add_child(_count)
		# **「每张停留」自己占一行**，不塞在缩略图右边那一列里。
		# 塞在里头的话这一整块的最小宽 = 缩略图 + 三颗按钮 + 秒数那一排，
		# 1012 px，比检查器还宽 —— 右半截就被切在窗外了
		# （2026-09-08 英文档截图；engine_walk 的 _measure_insp 会盯着）。
		if with_interval:
			var row := HBoxContainer.new()
			row.add_theme_constant_override("separation", 12)
			add_child(row)
			_interval_lab = Label.new()
			_interval_lab.mouse_filter = Control.MOUSE_FILTER_IGNORE
			row.add_child(_interval_lab)
			_interval = Stepper.new(float(set_ref.get("interval", 0.2)), 0.02, 10.0, 0.05, 2)
			_interval.changed.connect(func(v: float): set_ref["interval"] = v; changed.emit())
			row.add_child(_interval)
		var sc := ScrollContainer.new()
		sc.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		sc.custom_minimum_size = Vector2(0, THUMB_H + 56)
		sc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		add_child(sc)
		_strip = HBoxContainer.new()
		_strip.add_theme_constant_override("separation", 10)
		sc.add_child(_strip)
		refresh_lang()
		rebuild()
		Drop.zone(self, _fe_can, _fe_drop)

	# ---- 收文档树拖过来的图：加到图集最后（见上面 Drop 那段）
	var _hot := false

	func _fe_can(_at: Vector2, data: Variant) -> bool:
		return Drop.kind(data) == "image"

	func _fe_drop(_at: Vector2, data: Variant) -> void:
		var aid: String = ctx.call("aid_for_file", String((data as Dictionary)["fe_file"]))
		if aid.is_empty():
			ctx.say(tr("FE_IMPORT_FAIL"))
			return
		_images().append(aid)
		rebuild()
		changed.emit()

	func _notification(what: int) -> void:
		if what == NOTIFICATION_DRAG_BEGIN:
			_hot = Drop.dragging(self, "image")
			queue_redraw()
		elif what == NOTIFICATION_DRAG_END and _hot:
			_hot = false
			queue_redraw()

	func _draw() -> void:
		if _hot:
			Drop.paint(self)

	func refresh_lang() -> void:
		UI.put(_btn_add, tr("FE_ADD_IMAGES"), UI.S_TINY)
		UI.put(_btn_ai, tr("FE_AI_GEN"), UI.S_TINY)
		UI.put(_btn_clear, tr("FE_CLEAR"), UI.S_TINY)
		if _interval_lab != null:
			UI.put(_interval_lab, tr("FE_INTERVAL"), UI.S_TINY)
			UI.tint(_interval_lab, UI.C_DIM)
		if _interval != null:
			_interval.refresh_font()
		_show_count()

	func _images() -> Array:
		return set_ref.get("images", []) as Array

	func _show_count() -> void:
		var n := _images().size()
		UI.put(_count, tr("FE_N_IMAGES") % n, UI.S_TINY)
		UI.tint(_count, UI.C_DIM if n > 0 else UI.C_BAD)

	func rebuild() -> void:
		for c in _strip.get_children():
			c.queue_free()
		var imgs := _images()
		for i in imgs.size():
			_strip.add_child(_thumb(String(imgs[i]), i, imgs.size()))
		_show_count()
		_tick_preview(true)
		# 新建的那排缩略图也要能收拖放（它们的按钮是 STOP，不转的话拖到上面没反应）
		Drop.zone(_strip, _fe_can, _fe_drop)

	func _thumb(aid: String, i: int, n: int) -> Control:
		var box := VBoxContainer.new()
		box.add_theme_constant_override("separation", 4)
		var tr_ := TextureRect.new()
		tr_.custom_minimum_size = Vector2(THUMB_W, THUMB_H)
		tr_.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr_.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		tr_.texture = STORE.thumb(ctx.project(), aid)
		tr_.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var pp := PanelContainer.new()
		pp.add_theme_stylebox_override("panel", UI.box(UI.C_WELL, UI.C_LO, 2, 0, 2))
		pp.add_child(tr_)
		box.add_child(pp)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 4)
		box.add_child(row)
		var left := Button.new()
		UI.put(left, "<", UI.S_TINY, true)
		UI.button(left, false, 8)
		left.disabled = i == 0
		left.pressed.connect(func(): _move(i, -1))
		row.add_child(left)
		var num := Label.new()
		num.mouse_filter = Control.MOUSE_FILTER_IGNORE
		num.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		num.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		UI.put(num, str(i + 1), UI.S_TINY)
		UI.tint(num, UI.C_DIM)
		row.add_child(num)
		var del := Button.new()
		UI.put(del, "x", UI.S_TINY, true)
		UI.button(del, false, 8)
		del.pressed.connect(func(): _remove(i))
		row.add_child(del)
		var right := Button.new()
		UI.put(right, ">", UI.S_TINY, true)
		UI.button(right, false, 8)
		right.disabled = i == n - 1
		right.pressed.connect(func(): _move(i, 1))
		row.add_child(right)
		return box

	func _move(i: int, d: int) -> void:
		var imgs := _images()
		var j := i + d
		if j < 0 or j >= imgs.size():
			return
		var tmp: Variant = imgs[i]
		imgs[i] = imgs[j]
		imgs[j] = tmp
		rebuild()
		changed.emit()

	func _remove(i: int) -> void:
		var imgs := _images()
		if i >= 0 and i < imgs.size():
			imgs.remove_at(i)
		rebuild()
		changed.emit()

	func _on_add() -> void:
		ctx.pick_files(true, "image", func(paths: PackedStringArray):
			var added := 0
			for path in paths:
				var aid: String = STORE.import_asset(ctx.project(), path)
				if aid.is_empty():
					continue
				_images().append(aid)
				added += 1
			if added == 0:
				ctx.say(tr("FE_IMPORT_FAIL"))
			rebuild()
			changed.emit())

	func _on_ai() -> void:
		ctx.ai_images(ai_hint, func(aids: Array):
			for aid in aids:
				_images().append(aid)
			rebuild()
			changed.emit())

	func _on_clear() -> void:
		if _images().is_empty():
			return
		_images().clear()
		rebuild()
		changed.emit()

	func _process(delta: float) -> void:
		_t += delta
		_tick_preview(false)

	func _tick_preview(force: bool) -> void:
		var imgs := _images()
		if imgs.is_empty():
			_preview.texture = null
			return
		var iv := maxf(0.02, float(set_ref.get("interval", 0.2)))
		var idx := int(_t / iv) % imgs.size() if imgs.size() > 1 else 0
		var tex := STORE.thumb(ctx.project(), String(imgs[idx]))
		if force or _preview.texture != tex:
			_preview.texture = tex


# ============================================================================
#  音频槽：  名字   文件名   [选择] [x]
# ============================================================================
class AudioSlot extends HBoxContainer:
	signal changed
	var ctx: Node
	var holder: Dictionary
	var key: String
	var _name: Label
	var _file: Label
	var _pick: Button
	var _clear: Button
	var label_key := ""
	## 标签带 `%d` 时填的那个数（「%d 点的图」）。-1 = 标签里没有占位符。
	## **不在外面改完 _name 就算了**：换语言时 refresh_lang 会把标签刷回去，那时候还得知道填几
	var label_arg := -1

	func _init(c: Node, h: Dictionary, k: String, lk: String) -> void:
		ctx = c; holder = h; key = k; label_key = lk
		add_theme_constant_override("separation", 10)
		_name = Label.new()
		_name.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_name.custom_minimum_size = Vector2(LABEL_W, ROW_H - 8)
		_name.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		add_child(_name)
		_file = Label.new()
		_file.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_file.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_file.clip_text = true
		_file.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		add_child(_file)
		_pick = Button.new()
		UI.button(_pick, false, 14)
		_pick.pressed.connect(_on_pick)
		add_child(_pick)
		_clear = Button.new()
		UI.button(_clear, false, 14)
		_clear.pressed.connect(func(): holder[key] = null; refresh_lang(); changed.emit())
		add_child(_clear)
		refresh_lang()
		Drop.zone(self, _fe_can, _fe_drop)

	# ---- 收文档树拖过来的文件：换成这一个（见上面 Drop 那段）
	var _hot := false

	## 收哪种文件。ImageSlot 覆盖成 "image"
	func accepts() -> String:
		return "audio"

	func _fe_can(_at: Vector2, data: Variant) -> bool:
		return Drop.kind(data) == accepts()

	func _fe_drop(_at: Vector2, data: Variant) -> void:
		var aid: String = ctx.call("aid_for_file", String((data as Dictionary)["fe_file"]))
		if aid.is_empty():
			ctx.say(tr("FE_IMPORT_FAIL"))
			return
		holder[key] = aid
		refresh_lang()
		changed.emit()

	func _notification(what: int) -> void:
		if what == NOTIFICATION_DRAG_BEGIN:
			_hot = Drop.dragging(self, accepts())
			queue_redraw()
		elif what == NOTIFICATION_DRAG_END and _hot:
			_hot = false
			queue_redraw()

	func _draw() -> void:
		if _hot:
			Drop.paint(self)

	func refresh_lang() -> void:
		var lab := tr(label_key)
		if label_arg >= 0 and lab.contains("%"):
			lab = lab % label_arg
		UI.put(_name, lab, UI.S_TINY)
		UI.tint(_name, UI.C_DIM)
		var aid: Variant = holder.get(key)
		var nm: String = STORE.asset_name(ctx.project(), String(aid)) if aid is String and not String(aid).is_empty() else "-"
		UI.put_fit(_file, nm, UI.S_TINY)
		UI.tint(_file, UI.C_INK if nm != "-" else UI.C_DIM)
		UI.put(_pick, tr("FE_PICK"), UI.S_TINY)
		UI.put(_clear, "x", UI.S_TINY, true)

	func _on_pick() -> void:
		ctx.pick_files(false, "audio", func(paths: PackedStringArray):
			if paths.is_empty():
				return
			var aid: String = STORE.import_asset(ctx.project(), paths[0])
			if aid.is_empty():
				ctx.say(tr("FE_IMPORT_FAIL"))
				return
			holder[key] = aid
			refresh_lang()
			changed.emit())


## 单张图片槽（图标 / 地图底图）：跟 AudioSlot 一样的行，但选的是图。
class ImageSlot extends AudioSlot:
	## 名字前面一格小缩略图（2026-09-11）：图片的名字一长就被切（「标题牌 · 五夜…」），
	## 只看名字认不出是哪张 —— 图就该让人看见图（memory/props-must-be-recognizable）。
	var _pic: TextureRect = null

	func _init(c: Node, h: Dictionary, k: String, lk: String) -> void:
		super(c, h, k, lk)
		_pic = TextureRect.new()
		_pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_pic.custom_minimum_size = Vector2(64, ROW_H - 16)
		_pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		_pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		add_child(_pic)
		move_child(_pic, 1)
		_show_pic()

	func accepts() -> String:
		return "image"

	func refresh_lang() -> void:
		super.refresh_lang()
		_show_pic()

	func _show_pic() -> void:
		if _pic == null:
			return
		var aid: Variant = holder.get(key)
		_pic.texture = STORE.thumb(ctx.project(), String(aid)) if aid is String and not String(aid).is_empty() else null

	func _on_pick() -> void:
		ctx.pick_files(false, "image", func(paths: PackedStringArray):
			if paths.is_empty():
				return
			var aid: String = STORE.import_asset(ctx.project(), paths[0])
			if aid.is_empty():
				ctx.say(tr("FE_IMPORT_FAIL"))
				return
			holder[key] = aid
			refresh_lang()
			changed.emit())


## 一个字体槽（用户令 2026-09-12「并且可以设置字体」）。跟声音槽一个样子，
## 只是收的是 ttf / otf / woff / woff2 —— 文档树里拖一个过来也行。
class FontSlot extends AudioSlot:
	func accepts() -> String:
		return "font"

	func _on_pick() -> void:
		ctx.pick_files(false, "font", func(paths: PackedStringArray):
			if paths.is_empty():
				return
			var aid: String = STORE.import_asset(ctx.project(), paths[0])
			if aid.is_empty():
				ctx.say(tr("FE_IMPORT_FAIL"))
				return
			holder[key] = aid
			refresh_lang()
			changed.emit())


# ============================================================================
#  摆位器：一张底图 + 可拖的标记（玩偶站位 / 门按钮位置）
# ============================================================================
## 坐标全部是**底图像素**。底图没图时按 `fallback_size` 画一块灰底。
class Placer extends Control:
	signal moved(x: float, y: float)
	## 拖的时候每挪一下发一次（属性面板里的 x / y 跟着跳）；松手才发 moved
	signal moving(x: float, y: float)
	var bg: Texture2D = null
	var fallback_size := Vector2(1280, 720)
	var marker: Texture2D = null        # 玩偶贴图；null 就画一个方框
	var marker_scale := 1.0
	var marker_size := Vector2(110, 90)  # 没贴图时方框的大小（底图像素）
	## 旋转（度，顺时针）/ 左右翻转 —— 绕标记中心，跟 engine.js 的 drawTurned 一样
	## （用户令 2026-09-10「显示位置 旋转 大小自定义」）
	var rot := 0.0
	var flip := false
	## true：贴图**拉满** marker_size（按钮图标 —— 按钮多大图就多大）；
	## false：贴图按原尺寸 x marker_scale（玩偶）
	var stretch := false
	## 没贴图时方框里填什么色。透明 = 用 color 的 25%（老样子）
	var fill := Color(0, 0, 0, 0)
	var px := 640.0
	var py := 360.0
	var color := Color(0.91, 0.66, 0.36)
	var _drag := false
	var _t := 0.0
	var frames: Array = []              # 多帧时轮播
	var interval := 0.3

	func _init() -> void:
		custom_minimum_size = Vector2(640, 360)
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		mouse_filter = Control.MOUSE_FILTER_STOP
		mouse_default_cursor_shape = Control.CURSOR_MOVE

	func _img_size() -> Vector2:
		if bg != null:
			return bg.get_size()
		return fallback_size

	## 底图在控件里的矩形（contain）
	func _rect() -> Rect2:
		var isz := _img_size()
		var s := minf(size.x / isz.x, size.y / isz.y)
		var d := isz * s
		return Rect2((size - d) * 0.5, d)

	func _scale() -> float:
		return _rect().size.x / _img_size().x

	func _process(delta: float) -> void:
		_t += delta
		if frames.size() > 1:
			queue_redraw()

	func _draw() -> void:
		var r := _rect()
		draw_rect(Rect2(Vector2.ZERO, size), UI.C_WELL)
		if bg != null:
			draw_texture_rect(bg, r, false)
		else:
			draw_rect(r, Color(0.12, 0.14, 0.15))
		var s := _scale()
		var c := r.position + Vector2(px, py) * s
		var m := marker
		if frames.size() > 1:
			m = frames[int(_t / maxf(0.02, interval)) % frames.size()]
		# 转 / 翻都绕标记中心：先把画笔原点挪到中心，再按中心对称地画
		draw_set_transform(c, deg_to_rad(rot), Vector2(-1.0 if flip else 1.0, 1.0))
		if m != null:
			var msz := (marker_size if stretch else m.get_size() * marker_scale) * s
			draw_texture_rect(m, Rect2(-msz * 0.5, msz), false)
			draw_rect(Rect2(-msz * 0.5, msz), color, false, 2.0)
		else:
			var msz := marker_size * s
			draw_rect(Rect2(-msz * 0.5, msz), fill if fill.a > 0.0 else Color(color, 0.25))
			draw_rect(Rect2(-msz * 0.5, msz), color, false, 3.0)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		# 十字准星
		draw_line(c - Vector2(18, 0), c + Vector2(18, 0), color, 2.0)
		draw_line(c - Vector2(0, 18), c + Vector2(0, 18), color, 2.0)

	func _gui_input(e: InputEvent) -> void:
		var mb := e as InputEventMouseButton
		if mb != null and mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				_drag = true
				_set_from(mb.position)
			else:
				if _drag:
					_drag = false
					moved.emit(px, py)
			accept_event()
			return
		var mm := e as InputEventMouseMotion
		if mm != null and _drag:
			_set_from(mm.position)
			moving.emit(px, py)
			accept_event()

	func _set_from(p: Vector2) -> void:
		var r := _rect()
		var s := _scale()
		var isz := _img_size()
		px = clampf((p.x - r.position.x) / s, 0.0, isz.x)
		py = clampf((p.y - r.position.y) / s, 0.0, isz.y)
		queue_redraw()

	func set_marker_pos(x: float, y: float) -> void:
		px = x; py = y
		queue_redraw()


# ============================================================================
#  行：字段名 + 控件
# ============================================================================
static func row(parent: Control, key: String, ctrl: Control, help := "") -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 12)
	h.set_meta(&"i18n_key", key)
	var l := Label.new()
	l.name = "lab"
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.custom_minimum_size = Vector2(LABEL_W, ROW_H - 8)
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.autowrap_mode = TextServer.AUTOWRAP_OFF
	l.clip_text = true
	UI.put(l, tr_static(key), UI.S_TINY)
	UI.tint(l, UI.C_DIM)
	if not help.is_empty():
		l.tooltip_text = tr_static(help)
	h.add_child(l)
	ctrl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(ctrl)
	parent.add_child(h)
	return h


static func tr_static(key: String) -> String:
	return String(TranslationServer.translate(key))


## 小标题（分组名）
static func head(parent: Control, key: String) -> Label:
	var l := Label.new()
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.set_meta(&"i18n_key", key)
	# **这个记号有两个用处**：refresh_tree 靠它把小标题刷回 S_BODY
	# （不盖的话切一次语言就掉成正文那么大 —— 一直是个 bug，2026-09-08 补的），
	# 第 6 步的折叠也靠它找"一组从哪儿到哪儿"。
	l.set_meta(&"head", true)
	UI.put(l, tr_static(key), UI.S_BODY)
	UI.tint(l, UI.C_KEY)
	parent.add_child(l)
	return l


## 一段说明（可换行、次要色）。
static func note(parent: Control, key: String) -> Label:
	var l := Label.new()
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.set_meta(&"i18n_key", key)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UI.put(l, tr_static(key), UI.S_TINY)
	UI.tint(l, UI.C_DIM)
	parent.add_child(l)
	return l


## 一颗按钮（文字走 key）。
static func button(parent: Control, key: String, key_style := false, pad := 16) -> Button:
	var b := Button.new()
	b.set_meta(&"i18n_key", key)
	UI.put(b, tr_static(key), UI.S_TINY)
	UI.button(b, key_style, pad)
	b.custom_minimum_size = Vector2(0, ROW_H - 8)
	parent.add_child(b)
	return b


## 切语言时：把这棵子树里所有带 i18n_key 的 Label / Button 重刷一遍，
## 并把自带 refresh_font / refresh_lang 的控件也叫一遍。
static func refresh_tree(root: Node) -> void:
	for n in _walk(root):
		if n.has_meta(&"i18n_key"):
			var key := String(n.get_meta(&"i18n_key"))
			if n is HBoxContainer:
				var lab := n.get_node_or_null(^"lab") as Control
				if lab != null:
					UI.put(lab, tr_static(key), UI.S_TINY)
					UI.tint(lab, UI.C_DIM)
			elif n is Button:
				UI.put(n, tr_static(key), UI.S_TINY)
			elif n is Label:
				var base := UI.S_BODY if n.has_meta(&"head") else UI.S_TINY
				UI.put(n, tr_static(key), base)
		# **根节点自己跳过**：页面的 refresh_lang() 就是从这儿调进来的，
		# 再调回去就是无限递归（2026-09-07 冒烟跑第一回就栽在这）。
		if n == root:
			continue
		if n.has_method("refresh_lang"):
			n.call("refresh_lang")
		elif n.has_method("refresh_font"):
			n.call("refresh_font")


static func _walk(root: Node) -> Array:
	var out: Array = [root]
	var i := 0
	while i < out.size():
		for c in (out[i] as Node).get_children():
			out.append(c)
		i += 1
	return out
