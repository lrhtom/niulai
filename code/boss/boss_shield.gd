extends Control

## agent boss 战 —— **数码屏蔽**：agent 隔一阵子把玩家的视角整个封掉，连按空格才解开
##
## 用户令 2026-09-11（原话）：
##
##     「agent会在20-30秒 18-28秒... 直到5点 10-20秒 的时候会使用数码屏蔽直接封玩家视角
##       需要点击空格5次解开 并且有进度条和提示」
##
## 由 `boss_fight._build_ui()` 代码建、挂在 layer 30：盖在值班室（1）/ 监控（10）/ 抬头（20）上面，
## 失败那一下闪白（90）还在它上面。**规则不在这儿**（什么时候封、按几下解开 -> `boss_fight._shield_tick()` /
## `shield_tap()`），这儿只画、只把空格转过去。
##
##     整屏     一堵字墙（codespace.gdshader 不叠层、密度拉满、agent 的红），越按越透一点，但始终盖得住
##     正中     一块牌子：标题「数码屏蔽」/ 进度条（这一次要按几下就几格）+ 右边 n/N / 一行提示「按 N 下空格解开」
##              要按几下跟钟点走（用户令「数码入侵改为随着时间需要1 1 2 3 4 5次解锁」），封上那一刻问 fight
##
## 封着的时候**整屏吃鼠标**（点不到门、翻不了监控），空格 / 回车也吃掉 —— 不吃的话键盘焦点停在哪颗按钮上，
## 空格会把那颗按下去（Godot 的 ui_accept 默认含空格）。按住不放的连发（echo）不算。

const W := preload("res://code/boss/boss_world.gd")
const SH_CODE := preload("res://2d/boss/codespace.gdshader")

## 16:9（2026-09-14 用户令「将游戏分辨率写死为 1920x1080」「全部元素也按照 1920x1080 重置」）
const VP := Vector2(2560.0, 1440.0)
const C_INK := Color(0.502, 0.941, 0.847)
const C_INK_DIM := Color(0.360, 0.706, 0.647, 0.9)
const C_AMBER := Color(0.910, 0.659, 0.361)
const C_RED := Color(0.95, 0.32, 0.28)
const C_PANEL := Color(0.02, 0.05, 0.06, 0.9)
const SZ_TITLE := 56
const SZ_TXT := 28
## 正中那块牌子 / 进度条
const PANEL := Rect2(580.0, VP.y * 0.5 - 210.0, 1400.0, 420.0)
const BAR := Rect2(720.0, VP.y * 0.5 - 10.0, 960.0, 60.0)
const SEG_GAP := 14.0
## 字墙越按越透：没按 1.0 -> 按到最后一下之前 WALL_A_MIN（始终盖得住）
const WALL_A_MIN := 0.80
## 解开之后淡掉多久（封上是一下拍满，不淡入）
const FADE_OUT := 0.18

var fight: Node
var _wall: ColorRect
var _mat: ShaderMaterial
var _fg: Control
var _title: Label
var _hint: Label
var _count: Label
var _a := 0.0                   ## 整块的不透明度
var _kick := 0.0                ## 按一下空格的那一抖（1 -> 0）
var _hits := 0                  ## 进度条画几格（解开那一下淡出时停在满格）
var _need := 5
var _was := false
var _t := 0.0


func _ready() -> void:
	position = Vector2.ZERO
	size = VP
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	_wall = ColorRect.new()
	_wall.name = "wall"
	_wall.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_wall.position = Vector2.ZERO
	_wall.size = VP
	_mat = ShaderMaterial.new()
	_mat.shader = SH_CODE
	_mat.set_shader_parameter("seed", 61.0)
	_mat.set_shader_parameter("density", 96.0)
	_mat.set_shader_parameter("aspect", VP.x / VP.y)
	_mat.set_shader_parameter("ink", C_RED)
	_mat.set_shader_parameter("bg", Color(0.030, 0.008, 0.010))
	_mat.set_shader_parameter("gain", 1.25)
	_mat.set_shader_parameter("speed", 2.2)
	_mat.set_shader_parameter("warp", 1.2)
	_mat.set_shader_parameter("vignette", 1.2)
	_mat.set_shader_parameter("overlay", 0.0)
	_wall.material = _mat
	add_child(_wall)
	# 牌子 + 进度条画在 _fg 上；字也挂在 _fg 底下，按一下一起抖
	_fg = Control.new()
	_fg.name = "fg"
	_fg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fg.position = Vector2.ZERO
	_fg.size = VP
	_fg.draw.connect(_draw_fg)
	add_child(_fg)
	_title = _mk("title", C_RED)
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_count = _mk("count", C_AMBER)
	_count.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_hint = _mk("hint", C_INK)
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	I18n.locale_changed.connect(_on_locale)
	_on_locale("")


func _exit_tree() -> void:
	if I18n.locale_changed.is_connected(_on_locale):
		I18n.locale_changed.disconnect(_on_locale)


func _mk(nm: String, col: Color) -> Label:
	var l := Label.new()
	l.name = nm
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	l.add_theme_color_override("font_color", col)
	_fg.add_child(l)
	return l


## 这一次要按几下（封上那一刻按钟点定的）
func _sync_need() -> void:
	if fight != null:
		_need = int(fight.call("shield_need"))
	_hint.text = tr("BOSS_SHIELD_HINT") % _need
	I18n.apply_font(_hint, SZ_TXT, PANEL.size.x - 80.0)


func _on_locale(_c: String) -> void:
	_title.text = tr("BOSS_SHIELD")
	I18n.apply_font(_title, SZ_TITLE, PANEL.size.x - 80.0)
	_sync_need()
	I18n.apply_font(_count, SZ_TXT)
	_title.size = Vector2(PANEL.size.x, 0.0)
	_title.position = Vector2(PANEL.position.x, PANEL.position.y + 40.0)
	_count.size = Vector2(200.0, BAR.size.y)
	_count.position = Vector2(BAR.end.x + 26.0, BAR.position.y)
	_hint.size = Vector2(PANEL.size.x, 0.0)
	_hint.position = Vector2(PANEL.position.x, BAR.end.y + 44.0)


func _process(dt: float) -> void:
	_t += dt
	if fight == null:
		return
	var on := bool(fight.get("shielded")) and not bool(fight.get("over"))
	if on:
		if not _was:
			_kick = 1.0             # 封上那一下
			_sync_need()
		var h := int(fight.get("shield_hits"))
		if h > _hits:
			_kick = 1.0             # 按了一下
		_hits = h
		_a = 1.0
	else:
		if _was:
			_hits = _need           # 刚解开：淡出的那几帧停在满格
		_a = maxf(0.0, _a - dt / FADE_OUT)
	_was = on
	mouse_filter = Control.MOUSE_FILTER_STOP if on else Control.MOUSE_FILTER_IGNORE
	visible = _a > 0.001
	if not visible:
		_hits = 0
		return
	_kick = maxf(0.0, _kick - dt * 4.0)
	modulate.a = _a
	_wall.modulate.a = lerpf(1.0, WALL_A_MIN, float(_hits) / float(maxi(1, _need)))
	_mat.set_shader_parameter("flash", _kick * 0.2)
	_mat.set_shader_parameter("accent", W.persona_hue(int(fight.get("shard"))))
	_count.text = "%d/%d" % [_hits, _need]
	_hint.modulate.a = 0.7 + 0.3 * (0.5 + 0.5 * sin(_t * 6.0))
	_fg.position = (Vector2(sin(_t * 71.0), cos(_t * 57.0)) * 10.0 * _kick).round()
	_fg.queue_redraw()


func _draw_fg() -> void:
	_fg.draw_rect(PANEL, C_PANEL, true)
	_fg.draw_rect(PANEL, C_RED, false, 3.0)
	# 进度条：一下一格
	var n := maxi(1, _need)
	var w := (BAR.size.x - SEG_GAP * float(n - 1)) / float(n)
	for k in n:
		var r := Rect2(BAR.position.x + float(k) * (w + SEG_GAP), BAR.position.y, w, BAR.size.y)
		_fg.draw_rect(r, Color(0, 0, 0, 0.6), true)
		if k < _hits:
			var c := C_INK
			if k == _hits - 1:
				c = C_INK.lerp(Color(1, 1, 1), _kick * 0.8)
			_fg.draw_rect(r.grow(-5.0), c, true)
		_fg.draw_rect(r, C_INK_DIM, false, 2.0)


## 空格转给 fight。封着的时候空格 / 回车一律吃掉（见文件头）
func _input(e: InputEvent) -> void:
	if fight == null or not bool(fight.get("shielded")) or bool(fight.get("over")):
		return
	var k := e as InputEventKey
	if k == null:
		return
	if k.keycode == KEY_SPACE or k.physical_keycode == KEY_SPACE:
		if k.pressed and not k.echo:
			fight.call("shield_tap")
		get_viewport().set_input_as_handled()
	elif k.is_action("ui_accept") or k.is_action("ui_select"):
		get_viewport().set_input_as_handled()
