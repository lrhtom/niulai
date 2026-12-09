extends Control

## 挂在 floor6.tscn 的 `hud/sandbox` 上 —— CEO 办公室那张**规划沙盒**上的按钮
## （用户令 2026-09-07：「沙盒上面会有一个按钮点击后进入引擎」）。
##
## 只在 `ceo` 这间屋里长出来；位置是全景图上的像素（沙盒台的玻璃罩正上方），
## 每帧按跟 `f6_doors.gd` 一样的两道变换投影到屏幕：
##
##     bg 局部 = 全景像素 - 全景尺寸/2
##     屏幕    = 画布变换 * (bg 变换 * bg 局部)
##
## 牌子就是一颗 Button：字写它的 text、底板用 StyleBox —— **画出来的框就是命中框**
## （memory/ui-text-label-i18n 里 home 那两颗热点栽过的坑）。
## 点了：黑 0.35 秒 -> `fnaf_engine.tscn`；引擎「返回办公室」时把 `Global.f6_entry`
## 设成 ceo，f6_floor 进场直接落回这间屋。

const ENGINE_SCENE := "res://fnaf_engine.tscn"
const ROOM := "ceo"
## 沙盒台在 ceo.png（2880x960）上的像素：玻璃罩正中偏上
const PX := Vector2(1200.0, 560.0)
const FADE := 0.35
const C_INK := Color(0.910, 0.659, 0.361)

@onready var floor6: Node = get_tree().get_first_node_in_group("f6_floor")

var _btn: Button
var _bg: Sprite2D
var _pano := Vector2(2880, 960)
var _leaving := false


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	if floor6 == null:
		floor6 = _find_floor()
	_btn = Button.new()
	_btn.name = "sandbox_btn"
	_btn.visible = false
	_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_btn.focus_mode = Control.FOCUS_NONE
	_btn.pressed.connect(_on_pressed)
	add_child(_btn)
	_skin()
	if floor6 != null:
		_bg = floor6.get_node_or_null(^"bg") as Sprite2D
		if floor6.has_signal("room_changed"):
			floor6.connect("room_changed", _on_room)
		_on_room(String(floor6.get("room")))
	I18n.locale_changed.connect(_on_locale)


func _exit_tree() -> void:
	if I18n.locale_changed.is_connected(_on_locale):
		I18n.locale_changed.disconnect(_on_locale)


func _on_locale(_code: String) -> void:
	_skin()


func _find_floor() -> Node:
	var n: Node = self
	while n != null:
		if n.has_method(&"go") and n.has_method(&"neighbours"):
			return n
		n = n.get_parent()
	return null


func _skin() -> void:
	_btn.text = tr("F6_SANDBOX_BTN")
	var f := I18n.ui_font()
	if f != null:
		_btn.add_theme_font_override("font", f)
	else:
		_btn.remove_theme_font_override("font")
	_btn.add_theme_font_size_override("font_size", I18n.ui_font_size(28))
	for n: String in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		_btn.add_theme_color_override(n, C_INK)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.02, 0.03, 0.035, 0.86)
	sb.border_color = C_INK
	sb.set_border_width_all(3)
	sb.content_margin_left = 28
	sb.content_margin_right = 28
	sb.content_margin_top = 14
	sb.content_margin_bottom = 14
	_btn.add_theme_stylebox_override("normal", sb)
	var hv := sb.duplicate() as StyleBoxFlat
	hv.bg_color = Color(0.09, 0.13, 0.14, 0.95)
	_btn.add_theme_stylebox_override("hover", hv)
	_btn.add_theme_stylebox_override("pressed", hv)
	_btn.add_theme_stylebox_override("focus", sb)
	_btn.reset_size()


func _on_room(rid: String) -> void:
	_btn.visible = rid == ROOM
	if floor6 != null:
		var p: Variant = (floor6.get("meta") as Dictionary).get("pano")
		if p is Dictionary:
			_pano = Vector2(float(p.get("w", 2880)), float(p.get("h", 960)))
		if _bg == null:
			_bg = floor6.get_node_or_null(^"bg") as Sprite2D


func _process(_delta: float) -> void:
	if not _btn.visible or _bg == null:
		return
	var walking: bool = floor6 != null and bool(floor6.call("is_walking"))
	var local := PX - _pano * 0.5
	var world: Vector2 = _bg.get_global_transform() * local
	var sp: Vector2 = get_viewport().get_canvas_transform() * world
	_btn.position = sp - Vector2(_btn.size.x * 0.5, _btn.size.y)
	_btn.modulate.a = 0.0 if walking else 1.0
	_btn.mouse_filter = Control.MOUSE_FILTER_IGNORE if walking else Control.MOUSE_FILTER_STOP


func _on_pressed() -> void:
	if _leaving:
		return
	_leaving = true
	var lay := CanvasLayer.new()
	lay.layer = 121
	var fade := ColorRect.new()
	fade.color = Color(0, 0, 0, 0)
	fade.set_anchors_preset(Control.PRESET_FULL_RECT)
	fade.mouse_filter = Control.MOUSE_FILTER_STOP
	lay.add_child(fade)
	get_tree().root.add_child(lay)
	var tw := create_tween()
	tw.tween_property(fade, "color:a", 1.0, FADE).set_trans(Tween.TRANS_SINE)
	await tw.finished
	lay.queue_free()
	get_tree().change_scene_to_file(ENGINE_SCENE)
