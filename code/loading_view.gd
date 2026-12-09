extends Control

## 「加载中」那一块在动的东西（用户令 2026-09-13：「将一开始的黑幕改为动态 loading …
## 并且添加加载页面」）。
##
## 两种样子：
##
##   · `LOGO`   启动页（`boot.tscn`）。**跟 boot splash 同一张 logo、同一个位置、同样大**
##     —— 引擎那张静图一撤，这张当帧接上，看起来是「logo 亮起来、底下开始走进度」，
##     不是换了一屏。logo 上扫一道光，下面一条进度条 + 「加载中」+ 三个跳的点。
##   · `CORNER` 切场景（`scene_loader.gd`）。屏幕中间保持黑，右下角一圈转的短线 +
##     「加载中」。只有加载真的慢才露出来（见 scene_loader 的 SHOW_DELAY）。
##
## 除了 logo 那张图，全是 `_draw()` 现画的：这一块出来的时候正是显存最紧的时候
## （旧场景还没放、新场景在往里装），不该再多吃贴图。
##
## 文字走 Label + `tr()`（memory/ui-text-label-i18n），字体字号走 `I18n.apply_font`。

enum Look { LOGO, CORNER }

const T_LOGO := preload("res://logo/logo_new.png")
const SH_LOGO := preload("res://2d/fx/boot_logo.gdshader")

## logo 线条的青色（logo_new.png 里量的 0,191,255 附近）
const C_LOGO := Color(0.0, 0.75, 1.0)
const C_TEXT := Color(0.90, 0.93, 0.96)
const C_DIM := Color(0.62, 0.66, 0.70)

## 字号（英文档，中文由 I18n 换算）。**必须是 7 的倍数**：两套都是点阵字
const SZ_LABEL := 35

## logo 最多占屏幕高的多少。窗口开得很小的时候（1280x800 窗口化），按 splash
## 原像素算出来的 logo 会比视口还高 —— 那种情况 splash 自己也是裁掉的，这里宁可缩一点
const LOGO_MAX_H := 0.62
## 进度条：宽 = logo 宽的多少；离 logo 底边多远、多高（都按 logo 高的比例，跟着 logo 一起缩放）
const BAR_W := 0.62
const BAR_GAP := 0.075
const BAR_H := 0.009
## 进度条的显示值追真实进度有多快（1/秒）。线程加载报的进度是一格一格跳的，直接画会一顿一顿
const BAR_EASE := 6.0

## 右下角转圈：几根短线、半径、圆心离右下角多远（视口像素）
const SPOKES := 12
const SPIN_R := 30.0
const SPIN_MARGIN := Vector2(150.0, 130.0)
## 一秒走几格。**一格一格跳，不是连续转** —— 像一圈 LED 在跑，跟这栋楼的冷光一个路子
const SPIN_STEPS := 14.0

## 哪种样子。**要在加进树之前设**
var look: int = Look.CORNER
## 真实进度 0..1（调用方写）
var progress := 0.0

var _shown := 0.0
var _t := 0.0
var _logo: TextureRect
var _mat: ShaderMaterial
var _label: Label
var _logo_rect := Rect2()
var _tw: Tween


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	if look == Look.LOGO:
		_logo = TextureRect.new()
		_logo.name = "logo"
		_logo.texture = T_LOGO
		_logo.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		_logo.stretch_mode = TextureRect.STRETCH_SCALE
		_mat = ShaderMaterial.new()
		_mat.shader = SH_LOGO
		# 每个 uniform 先写一遍：没赋过值的 uniform 读回来是 null（memory/office-turn-animation 坑 3）
		_mat.set_shader_parameter("t", 0.0)
		_mat.set_shader_parameter("period", 2.4)
		_mat.set_shader_parameter("glow", 1.0)
		_logo.material = _mat
		add_child(_logo)
	_label = Label.new()
	_label.name = "label"
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	add_child(_label)
	# logo 一出来就是满的（接 splash），其余的（进度条 / 字 / 点）从 0 淡进来
	_label.modulate.a = 0.0
	I18n.locale_changed.connect(_on_locale)
	get_viewport().size_changed.connect(_layout)
	_refresh()


func _exit_tree() -> void:
	# I18n 是 autoload，活得比这一块久（memory/ui-text-label-i18n）
	if I18n.locale_changed.is_connected(_on_locale):
		I18n.locale_changed.disconnect(_on_locale)


func _on_locale(_code: String) -> void:
	_refresh()


func _refresh() -> void:
	_label.text = tr("LOAD_LOADING")
	I18n.apply_font(_label, SZ_LABEL)
	_label.add_theme_color_override("font_color", C_LOGO if look == Look.LOGO else C_TEXT)
	_layout()


## 字多宽多高。**不能读 `_label.size`**：`add_theme_font_override()` 不会当场更新度量，
## 紧接着读到的还是默认字体那点尺寸（gate.gd 退出框那段踩过）。直接拿字体量。
func _label_size() -> Vector2:
	var f := _label.get_theme_font(&"font")
	var px := _label.get_theme_font_size(&"font_size")
	if f == null:
		return Vector2(float(px) * _label.text.length() * 0.6, float(px))
	return Vector2(f.get_string_size(_label.text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, px).x,
			f.get_height(px))


func _layout() -> void:
	var vs := get_viewport_rect().size
	var ls := _label_size()
	var dots_w := _dot() * 5.0
	if look == Look.LOGO:
		_logo_rect = logo_rect(self)
		_logo.position = _logo_rect.position
		_logo.size = _logo_rect.size
		var bar := _bar_rect()
		# 字 + 三个点当一整块居中；点在字的右边
		_label.position = Vector2((vs.x - (ls.x + dots_w)) * 0.5, bar.end.y + _logo_rect.size.y * 0.035)
	else:
		var c := vs - SPIN_MARGIN
		_label.position = Vector2(c.x - SPIN_R - 34.0 - dots_w - ls.x, c.y - ls.y * 0.5)
	_label.size = ls
	queue_redraw()


## 启动页的 logo 摆在哪（视口坐标）。**跟 boot splash 一个算法**：
## `boot_splash/stretch_mode = 0`（Disabled）= 按图的**原像素**画在窗口正中。
## 窗口像素换成视口单位要除以 canvas_items 拉伸的缩放 s。
## 2026-09-14 起 `aspect = keep`（画面比例锁死、多出来的是黑边），s 取**宽高两个方向里小的那个**
## —— 16:9 的 1920x1080 窗口里 s = 1080/1600，左右各留一条黑边。
## 探针也调它（对位验收）。
static func logo_rect(host: Control) -> Rect2:
	var vs := host.get_viewport_rect().size
	var win := Vector2(DisplayServer.window_get_size())
	var s := 1.0
	if win.x > 1.0 and win.y > 1.0 and vs.x > 1.0 and vs.y > 1.0:
		s = minf(win.x / vs.x, win.y / vs.y)
	var sz := Vector2(T_LOGO.get_size()) / maxf(s, 0.001)
	if sz.y > vs.y * LOGO_MAX_H:
		sz *= vs.y * LOGO_MAX_H / sz.y
	return Rect2((vs - sz) * 0.5, sz)


func _bar_rect() -> Rect2:
	var w := _logo_rect.size.x * BAR_W
	var h := maxf(4.0, _logo_rect.size.y * BAR_H)
	return Rect2(_logo_rect.get_center().x - w * 0.5,
			_logo_rect.end.y + _logo_rect.size.y * BAR_GAP, w, h)


## 点阵的一格多大（跳的点按它来，跟字的笔画一样粗）
func _dot() -> float:
	return float(_label.get_theme_font_size(&"font_size")) / 7.0


## 字、点、进度条淡进来。`secs <= 0` = 当帧满
func appear(secs := 0.25) -> void:
	if _label.modulate.a >= 0.999 or (_tw != null and _tw.is_valid()):
		return
	if secs <= 0.0:
		_label.modulate.a = 1.0
		return
	_tw = create_tween()
	_tw.tween_property(_label, "modulate:a", 1.0, secs)


## 整块淡出（切场景之前）。logo 也一起走。
##
## **不 await 这条 tween**：调用方淡完当帧就换场景，这一块跟着被放掉，tween 被掐 ——
## 等在 `finished` 上的协程永远醒不过来，退出时报「ObjectDB instances leaked」。
## 调用方自己等 `secs` 秒。
func vanish(secs := 0.35) -> void:
	if _tw != null and _tw.is_valid():
		_tw.kill()
	_tw = create_tween()
	_tw.tween_property(self, "modulate:a", 0.0, secs).set_trans(Tween.TRANS_SINE)


func is_showing() -> bool:
	return _label != null and _label.modulate.a > 0.01 and modulate.a > 0.01


func _process(delta: float) -> void:
	_t += delta
	_shown = move_toward(_shown, clampf(progress, 0.0, 1.0),
			delta * BAR_EASE * maxf(0.05, absf(progress - _shown)))
	if _mat != null:
		_mat.set_shader_parameter("t", _t)
		_mat.set_shader_parameter("glow", 0.93 + 0.07 * sin(_t * TAU / 3.2))
	queue_redraw()


func _draw() -> void:
	var a := _label.modulate.a if _label != null else 0.0
	if a <= 0.0:
		return
	var d := _dot()
	var col: Color = C_LOGO if look == Look.LOGO else C_TEXT
	# ---- 三个跳的点：一个接一个亮
	var lp := _label.position
	var ls := _label_size()
	for i in 3:
		var ph := fmod(_t * 1.6 - float(i) * 0.22 + 1.0, 1.0)
		var k := clampf(1.0 - absf(ph - 0.25) * 3.0, 0.18, 1.0)
		var r := Rect2(lp.x + ls.x + d * (1.0 + i * 1.6), lp.y + ls.y * 0.5 + d * 1.5, d, d)
		draw_rect(r, Color(col.r, col.g, col.b, a * k))
	if look == Look.LOGO:
		_draw_bar(a)
	else:
		_draw_spinner(a)


func _draw_bar(a: float) -> void:
	var r := _bar_rect()
	draw_rect(r, Color(C_LOGO.r, C_LOGO.g, C_LOGO.b, 0.16 * a))
	draw_rect(Rect2(r.position, Vector2(r.size.x * _shown, r.size.y)),
			Color(C_LOGO.r, C_LOGO.g, C_LOGO.b, 0.95 * a))
	# 一小段亮光沿整条来回走：进度卡住不动的时候，画面也不是死的
	var seg := r.size.x * 0.14
	var x := r.position.x + (r.size.x - seg) * (0.5 - 0.5 * cos(_t * TAU / 1.6))
	draw_rect(Rect2(x, r.position.y, seg, r.size.y), Color(0.75, 0.95, 1.0, 0.45 * a))


func _draw_spinner(a: float) -> void:
	var c := get_viewport_rect().size - SPIN_MARGIN
	var head := floori(_t * SPIN_STEPS) % SPOKES
	for i in SPOKES:
		# 离「头」越远越暗，拖一条尾巴
		var k := 1.0 - float(posmod(head - i, SPOKES)) / float(SPOKES)
		var ang := TAU * float(i) / float(SPOKES) - PI * 0.5
		var dir := Vector2(cos(ang), sin(ang))
		draw_line(c + dir * SPIN_R * 0.55, c + dir * SPIN_R,
				Color(C_TEXT.r, C_TEXT.g, C_TEXT.b, a * (0.12 + 0.88 * k * k)), 6.0)
	if progress > 0.0:
		var w := 300.0
		var y := c.y + SPIN_R + 34.0
		var x0 := c.x + SPIN_R - w
		draw_rect(Rect2(x0, y, w, 4.0), Color(C_DIM.r, C_DIM.g, C_DIM.b, 0.25 * a))
		draw_rect(Rect2(x0, y, w * _shown, 4.0), Color(C_TEXT.r, C_TEXT.g, C_TEXT.b, 0.85 * a))
