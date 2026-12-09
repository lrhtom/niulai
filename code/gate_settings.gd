extends CanvasLayer

## 主菜单上那层**设置**面板 —— 从屏幕左边滑进来（用户令 2026-09-08）
##
##   「设置页面也不再需要 改为点击设置后左滑进入」
##
## 由 `code/gate.gd` 在按下「设置」时 `new()` 出来，按返回 / ESC 就滑走 + `queue_free()`。
##
## ## 它取代了整个 `settings.tscn`
##
## 那一屏原来是**另开场景**：点一下要淡黑三秒、加载、再淡回来，改完音量
## 还得原路走一遍。而它一共只有两个可调项（语言、音量），两项都是
## **立刻生效、立刻存盘**（没有"应用"按钮）—— 为这么点东西换一次场景
## 是纯粹的等待。滑进来一层就够了，底下的主菜单还在原地飘。
##
## 那一屏的两条硬经验原样搬过来了，别丢：
##
## 1. **文字手动 `tr()` + 手动换字体**，不靠引擎的自动重翻。
##    引擎只管字符串不管字体，而切到中文必须同时换成 cjk.ttf
##    （term5x7 里一个汉字都没有）。既然字体这一步躲不掉，文案也一起手动刷。
## 2. **版面按中文那一档留高度**。term5x7@56 行高 64、cjk@96 行高 96；
##    留窄了切中文时 Control 会自己往下长（`grow_direction` 默认 END），
##    整块文字下沉去压下面那个元素。这里全部走 `reset_size()` 现量，
##    从根上避开这件事。
##
## ## 从左边滑，不是淡入
##
## 用户令写的是「左滑进入」。所以面板停在屏幕左侧、宽度约三分之一，
## 从 x = -宽 滑到 x = 0；底下那层压暗跟着淡。
## 主菜单的标题和菜单也在左边，会被它盖住 —— 这正是"滑进来一层"该有的样子。

signal closed

const W_RATIO := 0.34               ## 面板占视口宽的多少
const W_MIN := 760.0
const T_SLIDE := 0.34               ## 滑进 / 滑出用多久（秒）

const SZ_TITLE := 56
const SZ_HEAD := 35
const SZ_BODY := 35
const SZ_BTN := 35

const C_TEXT := Color(0.90, 0.93, 0.96)
const C_DIM := Color(0.60, 0.64, 0.68)
const C_HOT := Color(0.42, 0.86, 0.95)
## 面板底：**完全不透明**。
##
## 0.955 那版试过了：只漏 4.5% 看着不多，但它底下压着的正是主菜单的标题
## （近白，0.90）和三行菜单 —— 4.5% 的近白落在 0.03 的底上就是亮一倍，
## 截图里「牛来的五夜后宫」几个字清清楚楚地从面板里透出来，
## 读作"这一层没画好"。抽屉就该是实的。
const C_PANEL := Color(0.030, 0.036, 0.044, 1.0)
const C_LINE := Color(0.28, 0.32, 0.36)
const C_DIM_BG := Color(0, 0, 0, 0.55)

## 语言表：i18n 的 locale code -> 按钮文案的 key。
##
## `SET_LANG_EN` / `SET_LANG_ZH` 在 ui.csv 里**两列写的是同一个词**
## （English / 中文）—— 语言选择器上的名字本来就该是各自的母语，
## 给英文用户印「简体中文」是没有意义的。走 key 而不是写死字面量，
## 是为了跟全项目一个规矩：界面上的字只有 ui.csv 一个出处。
const LANGS: Array = [
	{"code": "en", "key": "SET_LANG_EN"},
	{"code": "zh_CN", "key": "SET_LANG_ZH"},
]

var _dim: ColorRect
var _panel: Control
var _title: Label
var _lang_head: Label
var _lang_btns: Array[Button] = []
## 每门语言前面那个"选中"小方块。跟按钮一一对应，下标对齐。
var _lang_dots: Array[ColorRect] = []
var _vol_head: Label
var _vol_val: Label
var _slider: HSlider
var _back: Button
var _closing := false


func _ready() -> void:
	layer = 22                      # 盖在主菜单(10) / 黑幕(5) 上；账号页是 20
	_build()
	get_viewport().size_changed.connect(_layout)
	I18n.locale_changed.connect(_on_locale)
	refresh()
	_slide(true)


func _exit_tree() -> void:
	if I18n.locale_changed.is_connected(_on_locale):
		I18n.locale_changed.disconnect(_on_locale)


func _build() -> void:
	_dim = ColorRect.new()
	_dim.color = Color(C_DIM_BG.r, C_DIM_BG.g, C_DIM_BG.b, 0.0)
	# 模态：底下主菜单那三颗按钮这会儿不该能点
	_dim.mouse_filter = Control.MOUSE_FILTER_STOP
	_dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_dim)
	# 点面板外面 = 关掉。**只认在面板之外的点击**（见 `_on_dim_click`）。
	_dim.gui_input.connect(_on_dim_click)

	_panel = Control.new()
	_panel.mouse_filter = Control.MOUSE_FILTER_STOP     # 别让点击穿到 dim 上
	add_child(_panel)
	var bg := Panel.new()
	bg.name = "bg"
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := StyleBoxFlat.new()
	sb.bg_color = C_PANEL
	sb.border_color = C_LINE
	# 只有右边那条边框 —— 面板贴着屏幕左沿，另外三边在画面外
	sb.border_width_right = 2
	bg.add_theme_stylebox_override("panel", sb)
	_panel.add_child(bg)
	bg.show_behind_parent = true

	_title = _mk_label(_panel, "", SZ_TITLE, C_TEXT)
	_lang_head = _mk_label(_panel, "", SZ_HEAD, C_HOT)
	for l: Dictionary in LANGS:
		var b := _mk_button(_panel, "")
		b.set_meta(&"code", String(l["code"]))
		b.set_meta(&"key", String(l["key"]))
		b.pressed.connect(_on_lang.bind(String(l["code"])))
		_lang_btns.append(b)
		# 选中记号：一个小方块，**不是字**（见 `_mk_dot` 那段）
		var d := ColorRect.new()
		d.color = C_HOT
		d.mouse_filter = Control.MOUSE_FILTER_IGNORE
		d.visible = false
		_panel.add_child(d)
		_lang_dots.append(d)

	_vol_head = _mk_label(_panel, "", SZ_HEAD, C_HOT)
	_slider = HSlider.new()
	_slider.min_value = 0.0
	_slider.max_value = 1.0
	_slider.step = 0.01
	_slider.value = I18n.master_volume
	_slider.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	# **立刻生效、立刻存盘**（没有"应用"按钮，同原来那一屏的规矩）
	_slider.value_changed.connect(_on_vol)
	_panel.add_child(_slider)
	_vol_val = _mk_label(_panel, "", SZ_BODY, C_DIM)

	_back = _mk_button(_panel, "")
	_back.set_meta(&"key", "SET_BACK")
	_back.pressed.connect(close)


func _mk_label(parent: Node, txt: String, sz: int, col: Color) -> Label:
	var l := Label.new()
	l.text = txt
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.set_meta(&"sz", sz)
	l.add_theme_color_override("font_color", col)
	parent.add_child(l)
	return l


func _mk_button(parent: Node, txt: String) -> Button:
	var b := Button.new()
	b.text = txt
	b.flat = true
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	parent.add_child(b)
	return b


# ================================================================ 内容
func refresh() -> void:
	# 文案全部走 ui.csv 里**原来那一屏就在用的 key**（SET_*），
	# 别另起一套 —— 同一个词两份译文迟早走偏。
	_title.text = tr("SET_TITLE")
	_lang_head.text = tr("SET_LANGUAGE")
	_vol_head.text = tr("SET_VOLUME")
	_vol_val.text = _vol_text()
	_back.text = tr("SET_BACK")
	var cur := I18n.current_locale()
	for i in _lang_btns.size():
		var b := _lang_btns[i]
		# **选中那门语言要有个记号**，不能只靠颜色 —— 颜色在这张暗底上
		# 两档差别不明显，色弱玩家更分不出来。
		#
		# ## 记号是**一个小方块，不是一个字符**（2026-09-08 修）
		#
		# 第一版写的是 `"> " + 语言名`。`term5x7.fnt` 一共 69 个字形，
		# 里面**没有 `>`**（有的只有：空格 ' - . / 0-9 : ? A-Z a-z）——
		# 英文界面下那个箭头就是一块豆腐。而中文界面走 cjk.ttf 反而正常，
		# 所以这种错**只在英文下看得见**，最容易漏。
		#
		# `art/script/check_i18n_glyphs.py` 也查不出来：它只扫 ui.csv，
		# 而这个箭头是**代码里的字面量**。所以规矩是：
		# **界面上的装饰符号一律用画的，别用字体里的字符。**
		var on: bool = String(b.get_meta(&"code")) == cur
		b.text = tr(String(b.get_meta(&"key")))
		b.set_meta(&"on", on)
		if i < _lang_dots.size():
			_lang_dots[i].visible = on
	_style()
	_layout()


func _style() -> void:
	# 面板内宽 —— 一切字号的上限（用户令：全项目 2D 字体自适应文本框大小）。
	var vp := Vector2(get_viewport().get_visible_rect().size)
	var inner: float = maxf(W_MIN, vp.x * W_RATIO) - 144.0
	var f := I18n.ui_font()
	for l: Label in [_title, _lang_head, _vol_head, _vol_val]:
		I18n.apply_font(l, int(l.get_meta(&"sz")), inner)
	# ---- 语言那两颗**钉死 CJK 字体**，不跟 locale 走
	#
	# 「中文」这两个字在英文界面下也必须显示成「中文」（让人在一屏看不懂的
	# 英文里认出自己的母语）—— 而 `term5x7.fnt` 里**一个汉字都没有**，
	# 跟着 locale 走就是两个豆腐块。`I18n.cjk_font()` 的注释里点名说的
	# 就是这颗按钮，我第一版漏了，英文界面下实测确实是两块豆腐。
	#
	# 两颗**都**用 cjk（不是只给中文那颗）：cjk.ttf 里有拉丁字母，
	# 而只钉一颗的话两行的字号会差 35 / 60，一行大一行小。
	for b: Button in _lang_btns:
		# `pin_cjk = true`：钉死 cjk 字体，字号也跟着钉（见 apply_font）。
		I18n.apply_font(b, SZ_BTN, inner - 40.0, true)
	I18n.apply_font(_back, SZ_BTN, inner)

	var all_btns: Array[Button] = _lang_btns.duplicate()
	all_btns.append(_back)
	for b: Button in all_btns:
		var on: bool = bool(b.get_meta(&"on", false))
		var col := C_HOT if on else C_TEXT
		b.add_theme_color_override("font_color", col)
		b.add_theme_color_override("font_focus_color", col)
		b.add_theme_color_override("font_hover_color", C_HOT)
		b.add_theme_color_override("font_pressed_color", C_HOT)
		var sb := StyleBoxEmpty.new()
		sb.content_margin_top = 8.0
		sb.content_margin_bottom = 8.0
		for st: String in ["normal", "hover", "pressed", "focus", "disabled"]:
			b.add_theme_stylebox_override(st, sb)


func _layout() -> void:
	if _panel == null:
		return
	var vp := Vector2(get_viewport().get_visible_rect().size)
	var w: float = maxf(W_MIN, vp.x * W_RATIO)
	_panel.size = Vector2(w, vp.y)
	_panel.set_meta(&"in_x", 0.0)
	_panel.set_meta(&"out_x", -w - 8.0)
	if not _closing and not _panel.has_meta(&"placed"):
		_panel.position = Vector2(_panel.get_meta(&"out_x"), 0.0)
	_panel.position.y = 0.0
	var bg := _panel.get_node_or_null(^"bg") as Control
	if bg != null:
		bg.position = Vector2.ZERO
		bg.size = Vector2(w, vp.y)

	# 竖着一条排下来：标题 / 语言 / 音量 / 返回。**按实测行高堆**，
	# 别手算中文那一档（账号页那边为这个改过两版，见 gate_accounts.CARD_H）。
	var pad := 72.0
	var y := 120.0
	for c: Control in [_title, _lang_head]:
		c.size = Vector2.ZERO
		c.reset_size()
	_title.position = Vector2(pad, y)
	y += _title.size.y + 64.0
	_lang_head.position = Vector2(pad, y)
	y += _lang_head.size.y + 18.0
	# 语言那两行：按钮往右让出一个记号的位置，方块竖直居中摆在左边。
	const DOT := 14.0
	const DOT_GAP := 18.0
	for i in _lang_btns.size():
		var b := _lang_btns[i]
		b.size = Vector2.ZERO
		b.reset_size()
		b.position = Vector2(pad + DOT + DOT_GAP, y)
		if i < _lang_dots.size():
			var d := _lang_dots[i]
			d.size = Vector2(DOT, DOT)
			d.position = Vector2(pad, y + (b.size.y - DOT) * 0.5)
		y += b.size.y + 8.0
	y += 46.0
	_vol_head.size = Vector2.ZERO
	_vol_head.reset_size()
	_vol_head.position = Vector2(pad, y)
	y += _vol_head.size.y + 20.0
	_slider.position = Vector2(pad, y)
	_slider.size = Vector2(w - pad * 2.0 - 140.0, 40.0)
	_vol_val.size = Vector2.ZERO
	_vol_val.reset_size()
	_vol_val.position = Vector2(pad + _slider.size.x + 24.0,
			y + (40.0 - _vol_val.size.y) * 0.5)
	_back.size = Vector2.ZERO
	_back.reset_size()
	_back.position = Vector2(pad, vp.y - 120.0 - _back.size.y)


# ================================================================ 动作
func _on_lang(code: String) -> void:
	# `I18n.set_locale` 会存盘并发 `locale_changed`，`_on_locale` 再刷这一层。
	I18n.set_locale(code)


func _on_locale(_c: String) -> void:
	refresh()


func _on_vol(v: float) -> void:
	I18n.set_master_volume(v)
	_vol_val.text = _vol_text()


## 滑条右边那个数。
##
## ## 这里曾经**不能**写百分号
##
## `term5x7.fnt` 原来只有 69 个字形（空格 ' - . / 0-9 : ? A-Z a-z），
## 里面没有 `%` —— 英文界面下 "100%" 最后那个字符是一块豆腐，
## 而中文界面走 cjk.ttf 反而正常，所以这种错**只在英文下看得见**。
## 那一版只好写成光秃秃的 "100"。
##
## **2026-09-08 那套点阵字扩到了 83 个字形**，`% , ! ( ) [ ] & < >` 都补齐了，
## `check_i18n_glyphs.py` 也从"8 处要改"变成全过。所以百分号还回来了。
##
## 教训是**别把字形表的内容写死在判断里**：它会变。要加特殊字符之前
## 跑一次 `python art/script/check_i18n_glyphs.py`，那才是现场的事实。
func _vol_text() -> String:
	return "%d%%" % roundi(I18n.master_volume * 100.0)


## 点面板外面关掉。**只认落在面板右边的点击** —— `_dim` 铺满全屏，
## 面板压在它上面；面板自己是 STOP，本来就不会把点击漏下来，
## 这里再按坐标判一次是为了防以后有人把面板改成 IGNORE。
func _on_dim_click(e: InputEvent) -> void:
	var mb := e as InputEventMouseButton
	if mb == null or not mb.pressed or mb.button_index != MOUSE_BUTTON_LEFT:
		return
	if mb.position.x > _panel.size.x:
		close()


func _slide(show_it: bool) -> void:
	_panel.set_meta(&"placed", true)
	var to: float = _panel.get_meta(&"in_x" if show_it else &"out_x")
	var tw := create_tween().set_parallel()
	tw.tween_property(_panel, "position:x", to, T_SLIDE) \
			.set_trans(Tween.TRANS_CUBIC) \
			.set_ease(Tween.EASE_OUT if show_it else Tween.EASE_IN)
	tw.tween_property(_dim, "color:a", C_DIM_BG.a if show_it else 0.0, T_SLIDE)
	return


func close() -> void:
	if _closing:
		return
	_closing = true
	_slide(false)
	await get_tree().create_timer(T_SLIDE).timeout
	if is_inside_tree():
		closed.emit()


func _unhandled_input(e: InputEvent) -> void:
	if e.is_action_pressed(&"ui_cancel"):
		get_viewport().set_input_as_handled()
		close()
