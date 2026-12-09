extends Control

## 挂在 floor5.tscn 的 `hud_top/panel` 上 —— 这一层的两件屏幕空间的东西
##
##   1. **「开始测试」那颗按钮** —— 只在梦境测试房里出现（用户令 2026-09-04：
##      「测试完可以拿钱」）。按下去黑屏几秒，醒来钱进邮箱。
##   2. **一行提示（toast）** —— 刷不开影厅那扇门时说一句、测试完了说一句。
##
## ## 为什么按钮在屏幕上，不在画面里
##
## 想过把它做成"床上那顶头盔的热点"（像门按钮那样投影到全景上）。
## 没做，因为那要在 `build_f5` 里把头盔的全景像素也导出来 —— 多一条
## 只服务一颗按钮的管线，而且头盔在图上只有几十像素，点不准。
##
## 屏幕底部一颗大按钮反而更诚实：它是**这间屋唯一能做的事**，
## 不需要玩家先找到它。4F 那颗「交付」也是这么处理的。
##
## ## 字一律 Label + tr()
##
## memory/ui-text-label-i18n：界面文字绝不烤进贴图，而且中英要成对
## （英文 term5x7 / 中文 cjk.ttf，字体和字号必须一起换 —— 走 `I18n.ui_font()`
## 和 `I18n.ui_font_size()` 这一对就自动对上）。

## 提示那行停留多久（秒）+ 淡出用多久。
const TOAST_HOLD := 2.4
const TOAST_FADE := 0.6
const TOAST_SIZE := 34
const C_TOAST := Color(0.910, 0.659, 0.361)
const C_DENY := Color(0.816, 0.376, 0.290)

## 按钮的字号和尺寸（屏幕像素，基准视口 2560x1600）。
## 字号从 40 降到 34、框从 620 加宽到 940：按钮上现在写的是
## 「梦境测试 · 薪资 100-200 元」（用户令 2026-09-05），比原来那句长一半。
## 中文一个字 = `I18n.ui_font_size(34)` 折出来的 60 px，13 个字就是 780 px。
const BTN_SIZE := 34
const BTN_W := 940.0
const BTN_H := 116.0
## 按钮离屏幕底边多远。**要躲开手机的提示行**（phone.gd 的 `phone_hint`
## 钉在基准视口 1600 高的 1420..1500，也就是离底边 100..180 px）。
## 260 让按钮的底边比那行字还高 80 px —— 实测 210 时两行字挨得太紧，
## 中文那一档（cjk@96）几乎要碰上。
const BTN_BOTTOM := 260.0

## 按钮的配色。**跟门牌、地图上的高亮同一套琥珀** —— 这一层所有"能点的东西"
## 都是这个色，玩家不用重新学。
const C_BTN_BG := Color(0.055, 0.062, 0.072, 0.88)
const C_BTN_BG_HOVER := Color(0.115, 0.100, 0.075, 0.94)
const C_BTN_LINE := Color(0.910, 0.659, 0.361)
const C_BTN_OFF := Color(0.42, 0.44, 0.46)

@onready var floor5: Node = get_tree().get_first_node_in_group("f5_floor")

var _btn: Button
var _toast: Label
var _tw: Tween


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	if floor5 == null:
		floor5 = _find_floor()
	_build()
	if floor5 != null:
		floor5.connect(&"room_changed", _on_room)
		floor5.connect(&"denied", _on_denied)
		floor5.connect(&"tested", _on_tested)
		_on_room(String(floor5.get("room")))
	I18n.locale_changed.connect(_on_locale)


func _exit_tree() -> void:
	if I18n.locale_changed.is_connected(_on_locale):
		I18n.locale_changed.disconnect(_on_locale)


func _find_floor() -> Node:
	var n: Node = self
	while n != null:
		if n.has_method(&"can_test") and n.has_method(&"go"):
			return n
		n = n.get_parent()
	return null


func _build() -> void:
	_btn = Button.new()
	_btn.name = "test_btn"
	_btn.visible = false
	_btn.mouse_filter = Control.MOUSE_FILTER_STOP
	# 锚在底边正中：视口变了按钮跟着走，不用重算坐标
	_btn.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_btn.offset_left = -BTN_W * 0.5
	_btn.offset_right = BTN_W * 0.5
	_btn.offset_top = -BTN_BOTTOM - BTN_H
	_btn.offset_bottom = -BTN_BOTTOM
	_btn.pressed.connect(_on_test)
	_style_btn()
	add_child(_btn)

	_toast = Label.new()
	_toast.name = "toast"
	_toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toast.modulate.a = 0.0
	_toast.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_toast.offset_left = -700.0
	_toast.offset_right = 700.0
	_toast.offset_top = -BTN_BOTTOM - BTN_H - 90.0
	_toast.offset_bottom = -BTN_BOTTOM - BTN_H - 20.0
	add_child(_toast)
	_skin()


## 按钮的底板。
##
## **不用引擎默认主题**：默认那块灰方块跟这一层（琥珀 + 混凝土 + 应急绿）
## 完全不是一套，截图里像是从别的游戏贴过来的。用 StyleBoxFlat 代码建
## 而不是做贴图 —— 它只是一个描边圆角矩形，做成 png 反而多两张要维护的图，
## 而且换分辨率还会糊。
func _style_btn() -> void:
	for st: String in ["normal", "hover", "pressed", "disabled", "focus"]:
		var sb := StyleBoxFlat.new()
		sb.bg_color = C_BTN_BG_HOVER if st in ["hover", "pressed"] else C_BTN_BG
		sb.border_color = C_BTN_OFF if st == "disabled" else C_BTN_LINE
		sb.set_border_width_all(2 if st != "hover" else 3)
		sb.set_corner_radius_all(8)
		sb.set_content_margin_all(14)
		_btn.add_theme_stylebox_override(st, sb)
	_btn.add_theme_color_override("font_color", C_BTN_LINE)
	_btn.add_theme_color_override("font_hover_color", Color(1, 0.86, 0.60))
	_btn.add_theme_color_override("font_pressed_color", Color(1, 0.86, 0.60))
	_btn.add_theme_color_override("font_disabled_color", C_BTN_OFF)


func _skin() -> void:
	var f := I18n.ui_font()
	for c: Control in [_btn, _toast]:
		if c == null:
			continue
		if f == null:
			c.remove_theme_font_override("font")
		else:
			c.add_theme_font_override("font", f)
	if _btn != null:
		_btn.add_theme_font_size_override("font_size", I18n.ui_font_size(BTN_SIZE))
	if _toast != null:
		_toast.add_theme_font_size_override("font_size",
				I18n.ui_font_size(TOAST_SIZE))


func _on_locale(_code: String) -> void:
	_skin()
	if floor5 != null:
		_on_room(String(floor5.get("room")))


# ================================================================ 按钮
func _on_room(_rid: String) -> void:
	_sync_btn()


## 按钮**每帧对一次**，不只在换房间时对。
##
## 理由：做完一轮之后 `can_test()` 就变 false 了，但那一刻并没有换房间 ——
## 只在 `room_changed` 里同步的话，按钮会一直亮着，按下去没反应。
func _process(_delta: float) -> void:
	_sync_btn()


func _sync_btn() -> void:
	if _btn == null or floor5 == null:
		return
	var in_room: bool = String(floor5.get("room")) == String(floor5.call("dream_room"))
	_btn.visible = in_room and not bool(floor5.call("is_walking"))
	if not _btn.visible:
		return
	var can: bool = bool(floor5.call("can_test"))
	_btn.disabled = not can
	# **格式化之后才上屏**：key 里那个 %d 在 term5x7 里没有字形，
	# 原样显示就是个豆腐块（同 elevator.gd 的 EL_NIGHT / mail.gd 踩过的那处）。
	# 而且要**先 tr 再取模**，顺序反了就是拿已经翻好的中文再查一次表。
	if can:
		# 按钮上写的是**区间**，不是具体数字 —— 具体给多少按下去才摇
		# （f5_floor._roll_pay），摇出来的数写在邮箱那封信里。
		_btn.text = tr("F5_TEST_GO") % [int(floor5.call("dream_pay_min")),
				int(floor5.call("dream_pay_max"))]
	else:
		# 现在按不了**只剩一个原因**：正在躺下 / 正在走路（见 `can_test`）。
		# 「今晚已经做过一轮了」那句作废了 —— 用户令 2026-09-05：
		# 「梦境测试是无数次的 不需要限制次数」。
		_btn.text = tr("F5_TEST_BUSY")


func _on_test() -> void:
	if floor5 != null:
		floor5.call("run_test")


# ================================================================ 提示
func _on_denied(rid: String, _need: int) -> void:
	var nm := rid
	if floor5 != null:
		var key := "F5_R_" + rid.to_upper()
		nm = tr(key)
		if nm == key:
			nm = String(floor5.call("info", rid).get("name_cn", rid))
	var fmt := tr("F5_LOCKED")
	_say(fmt % nm if fmt.contains("%s") else fmt, C_DENY)


func _on_tested(pay: int) -> void:
	var fmt := tr("F5_TEST_PAID")
	_say(fmt % pay if fmt.contains("%d") else fmt, C_TOAST)


## 一行提示：立刻显示，停一会儿，淡掉。
func _say(txt: String, col: Color) -> void:
	if _toast == null:
		return
	if _tw and _tw.is_valid():
		_tw.kill()
	_toast.text = txt
	_toast.add_theme_color_override("font_color", col)
	_toast.modulate.a = 1.0
	_tw = create_tween()
	_tw.tween_interval(TOAST_HOLD)
	_tw.tween_property(_toast, "modulate:a", 0.0, TOAST_FADE)
