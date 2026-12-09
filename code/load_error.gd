extends Control

## 加载出问题时的报错面板（用户令 2026-09-13「如果无法进入那么弹出报错信息」）
##
## 两种：
##   · `FAILED` 文件没加载出来。按钮：重试 / 兼容模式重启 / 打开日志文件夹 / 退出
##   · `SLOW`   一分钟没进展。按钮：继续等待 / 兼容模式重启 / 打开日志文件夹 / 退出 ——
##              这时候后台**还在接着加载**，加载完了面板自己收掉直接进游戏
##
## 面板底下一块「现在是什么情况」：场景、错误、渲染驱动、显卡、日志文件在哪 ——
## 玩家截个图发过来就够查了。那一块**钉死 cjk 字体**：日志路径里有反斜杠，
## term5x7 里没有这个字形（memory/ui-text-label-i18n）。
##
## 这是**画面好好的**时候用的。画面本身就是黑的那种，走 boot_guard 的原生弹框。
##
## 版式抄 gate.gd 的退出确认框：Panel + VBox 摞字 + HBox 摆按钮，**不自己算坐标**
## （`add_theme_font_override()` 不会当场更新度量，量出来的尺寸是错的）。

const GUARD := preload("res://code/boot_guard.gd")

enum Kind { FAILED, SLOW }

## 按下哪颗：retry / wait（面板自己关）。compat / logs / quit 在这儿当场处理
signal chosen(action: String)

const C_TEXT := Color(0.90, 0.93, 0.96)
const C_DIM := Color(0.62, 0.66, 0.70)
const C_HOT := Color(0.42, 0.86, 0.95)
## 导视橙：出错的标题和「退出」。夜景冷调里纯红太扎眼（同 gate.gd 的辞职键）
const C_WARN := Color(0.95, 0.55, 0.28)

const SZ_TITLE := 84
const SZ_BODY := 35
const SZ_DETAIL := 28
const SZ_BTN := 35

var kind: int = Kind.FAILED
var scene_path := ""
var error_text := ""
## 退出之前要不要先存档。**启动页不存**：那时候存档刚从盘上读进来，要是读坏了（「存档损坏」），
## 这一存就是拿坏的盖掉好的 .bak；游戏里切场景时出的错，跟主菜单「退出」一样先存
var save_on_quit := false

## 按过的那颗（retry / wait）。scene_loader 轮询它
var result := ""
## 探针读
var buttons: Dictionary = {}

var _title: Label
var _body: Label
var _detail: Label


func _ready() -> void:
	name = "load_error"
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_build()
	I18n.locale_changed.connect(_on_locale)


func _exit_tree() -> void:
	if I18n.locale_changed.is_connected(_on_locale):
		I18n.locale_changed.disconnect(_on_locale)


func _on_locale(_code: String) -> void:
	for c in get_children():
		c.queue_free()
	buttons.clear()
	_build.call_deferred()


func _build() -> void:
	var back := ColorRect.new()
	back.color = Color(0, 0, 0, 0.82)
	back.mouse_filter = Control.MOUSE_FILTER_STOP
	back.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(back)

	var vp := get_viewport_rect().size
	var w: float = minf(1760.0, vp.x - 240.0)
	var box := PanelContainer.new()
	box.name = "box"
	box.mouse_filter = Control.MOUSE_FILTER_STOP
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.035, 0.042, 0.050, 0.97)
	sb.border_color = C_WARN
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(10)
	sb.set_content_margin_all(56.0)
	box.add_theme_stylebox_override("panel", sb)
	box.custom_minimum_size = Vector2(w, 0.0)
	add_child(box)

	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 28)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(col)
	var inner := w - 112.0
	var failed := kind == Kind.FAILED
	_title = _label(tr("LOAD_ERR_TITLE") if failed else tr("LOAD_SLOW_TITLE"), SZ_TITLE, C_WARN, inner)
	col.add_child(_title)
	# 说明**不按宽度缩字号**（max_w = 0），靠自动换行：英文那句比中文长一倍，
	# 按一行塞得下去缩，会缩到最小档（第一版英文截图里就是一行芝麻字）
	_body = _label(tr("LOAD_ERR_BODY") if failed else tr("LOAD_SLOW_BODY"), SZ_BODY, C_TEXT, 0.0)
	col.add_child(_body)
	# 「自动换行 Label 先定宽再定高」（memory/opinion-ending）：容器里给最小宽度
	_body.custom_minimum_size = Vector2(inner, 0.0)

	_detail = Label.new()
	_detail.name = "detail"
	_detail.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_detail.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_detail.autowrap_mode = TextServer.AUTOWRAP_ARBITRARY
	_detail.custom_minimum_size = Vector2(inner, 0.0)
	_detail.text = detail_text()
	_detail.add_theme_color_override("font_color", C_DIM)
	I18n.apply_font(_detail, SZ_DETAIL, 0.0, true)
	col.add_child(_detail)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 24)
	row.alignment = BoxContainer.ALIGNMENT_END
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(row)
	var specs: Array = [
		["retry" if failed else "wait", "LOAD_BTN_RETRY" if failed else "LOAD_BTN_WAIT", C_HOT],
		["compat", "LOAD_BTN_COMPAT", C_TEXT],
		["logs", "LOAD_BTN_LOGS", C_DIM],
		["quit", "LOAD_BTN_QUIT", C_WARN],
	]
	# 已经是兼容模式了就不给「兼容模式重启」—— 重启出来还是一样
	if GUARD.is_compat(GUARD.driver()):
		specs.remove_at(1)
	# 几颗按钮**用同一个字号**：各缩各的话，长的那颗字小一号，一排看着参差不齐
	var each := (inner - 24.0 * (specs.size() - 1)) / specs.size() - 52.0
	var base := SZ_BTN
	for spec0: Array in specs:
		base = mini(base, I18n.fit_size(tr(String(spec0[1])), SZ_BTN, each))
	for spec: Array in specs:
		row.add_child(_button(String(spec[0]), tr(String(spec[1])), spec[2], base))

	# 居中。PanelContainer 的高度要等容器排完才知道 —— 下一帧再摆
	_center.call_deferred(box)


func _center(box: Control) -> void:
	if not is_instance_valid(box):
		return
	box.reset_size()
	var vp := get_viewport_rect().size
	box.position = ((vp - box.size) * 0.5).floor()


func _label(txt: String, base: int, color: Color, max_w: float) -> Label:
	var l := Label.new()
	l.text = txt
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_color_override("font_color", color)
	I18n.apply_font(l, base, max_w)
	return l


func _button(action: String, txt: String, color: Color, base: int) -> Button:
	var b := Button.new()
	b.name = "btn_" + action
	b.text = txt
	b.flat = true
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	I18n.apply_font(b, base)
	for cn: String in ["font_color", "font_focus_color"]:
		b.add_theme_color_override(cn, color)
	for cn2: String in ["font_hover_color", "font_pressed_color"]:
		b.add_theme_color_override(cn2, Color(1, 1, 1))
	var bs := StyleBoxFlat.new()
	bs.bg_color = Color(color.r, color.g, color.b, 0.14)
	bs.border_color = color
	bs.set_border_width_all(2)
	bs.set_corner_radius_all(6)
	bs.content_margin_left = 26.0
	bs.content_margin_right = 26.0
	bs.content_margin_top = 10.0
	bs.content_margin_bottom = 10.0
	var bh := bs.duplicate() as StyleBoxFlat
	bh.bg_color = Color(color.r, color.g, color.b, 0.34)
	for st: String in ["normal", "focus", "disabled"]:
		b.add_theme_stylebox_override(st, bs)
	for st2: String in ["hover", "pressed"]:
		b.add_theme_stylebox_override(st2, bh)
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	# 悬停音一处一处接（memory/ui-hover-sound）
	b.mouse_entered.connect(Global.ui_hover)
	b.pressed.connect(press.bind(action))
	buttons[action] = b
	return b


## 「现在是什么情况」那一块。探针也读
func detail_text() -> String:
	var lines := PackedStringArray()
	lines.append("%s: %s" % [tr("LOAD_D_SCENE"), scene_path])
	if not error_text.is_empty():
		lines.append("%s: %s" % [tr("LOAD_D_ERROR"), error_text])
	lines.append("%s: %s" % [tr("LOAD_D_RENDERER"), GUARD.renderer_line()])
	lines.append("%s: %s" % [tr("LOAD_D_GPU"), GUARD.gpu_line()])
	lines.append("%s: %s" % [tr("LOAD_D_LOG"), GUARD.log_path()])
	return "\n".join(lines)


## 按下某颗。探针直接调它（不喂鼠标事件，memory/probe-viewport-eats-clicks）
func press(action: String) -> void:
	match action:
		"logs":
			OS.shell_open(GUARD.log_path().get_base_dir())
		"compat":
			if save_on_quit:
				PlayersData.save_data()
			GUARD.restart_compat(get_tree())
		"quit":
			if save_on_quit:
				PlayersData.save_data()
			get_tree().quit()
		_:
			result = action
			chosen.emit(action)
