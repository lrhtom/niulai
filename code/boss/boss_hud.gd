extends Control

## agent boss 战 —— **抬头显示**：钟 / agent 剩余时间 / 赢了的牌子
##
## 由 `boss_fight._build_ui()` 代码建、挂在 layer 20，铺满屏、不吃鼠标（赢了那块牌子除外）。
## 全是 Label + tr()（memory/ui-text-label-i18n），字号走 `I18n.apply_font`。
##
##     正上         钟 HH:MM（最后一小时变红，同梦境那口钟）
##     钟底下       agent 的血量那一条 = 离 06:00 还剩多少（用户令「agent血量就是上面的时间
##                  也就是6:00的时候agent就会被抑制住」）；**只有玩偶在打的时候钟才走**
##                  （用户令「只要不打boss 时间就不会动」），打着的时候这一条一闪一闪
##                  **举着监控的时候不画**（用户令 2026-09-14「监控里面不要有血条」，见 `_hp_shown()`）
##     （左上原来是电，用户令 2026-09-11「将电力和电力使用数据放监控里面」挪进平板了）
##     （右上原来一行「人格 N / 六合一」，用户令 2026-09-11「人格几的显示可以删掉了」删了）
##     赢了         正中一块牌子，亮 WIN_HOLD 秒自己进舆论结局（点一下提前进）
##
## **没有任何提示文字**（用户令 2026-09-11「全部提示都删掉即可 其他不动」）：原来钟底下那行弹出提示、
## 底边那句操作提示、牌子上的「点击离开」都删了。

## 16:9（2026-09-14 用户令「将游戏分辨率写死为 1920x1080」「全部元素也按照 1920x1080 重置」）
const VP := Vector2(2560.0, 1440.0)
const C_INK := Color(0.502, 0.941, 0.847)
const C_INK_DIM := Color(0.360, 0.706, 0.647, 0.9)
const C_AMBER := Color(0.910, 0.659, 0.361)
const C_RED := Color(0.95, 0.32, 0.28)
const C_PANEL := Color(0.02, 0.05, 0.06, 0.82)
const SZ_TIME := 56
const SZ_TXT := 28
const SZ_SMALL := 21
const HP_BAR := Rect2(Vector2(VP.x * 0.5 - 300.0, 150.0), Vector2(600.0, 18.0))

var fight: Node
var _time: Label
var _hp_lbl: Label
var _over: Control
var _over_title: Label
var _over_sub: Label
var _t := 0.0
## 赢了那块牌子亮多久自己走 [假设]（用户令「打过boss后在新场景播放…」没说要点）
const WIN_HOLD := 2.5
var _over_t := -1.0


func _ready() -> void:
	position = Vector2.ZERO
	size = VP
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_time = _mk("time", C_INK)
	_time.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hp_lbl = _mk("hp_lbl", C_RED)
	_hp_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

	_over = Control.new()
	_over.name = "over"
	_over.visible = false
	_over.mouse_filter = Control.MOUSE_FILTER_STOP
	_over.position = Vector2.ZERO
	_over.size = VP
	_over.gui_input.connect(_on_over_input)
	_over.draw.connect(_draw_over)
	add_child(_over)
	_over_title = _mk("over_title", C_INK, _over)
	_over_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_over_sub = _mk("over_sub", C_AMBER, _over)
	_over_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

	if fight != null:
		fight.connect("game_over", _on_game_over)
	I18n.locale_changed.connect(_on_locale)
	_on_locale("")


func _exit_tree() -> void:
	if I18n.locale_changed.is_connected(_on_locale):
		I18n.locale_changed.disconnect(_on_locale)


func _mk(nm: String, col: Color, parent: Control = self) -> Label:
	var l := Label.new()
	l.name = nm
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	l.add_theme_color_override("font_color", col)
	parent.add_child(l)
	return l


func _on_locale(_c: String) -> void:
	I18n.apply_font(_time, SZ_TIME)
	I18n.apply_font(_hp_lbl, SZ_SMALL)
	I18n.apply_font(_over_title, SZ_TIME)
	I18n.apply_font(_over_sub, SZ_TXT)
	_layout()


func _layout() -> void:
	_time.size = Vector2(600.0, 0.0)
	_time.position = Vector2(VP.x * 0.5 - 300.0, 36.0)
	_hp_lbl.size = Vector2(600.0, 0.0)
	_hp_lbl.position = Vector2(VP.x * 0.5 - 300.0, HP_BAR.position.y + HP_BAR.size.y + 6.0)
	_over_title.size = Vector2(1400.0, 0.0)
	_over_title.position = Vector2(VP.x * 0.5 - 700.0, VP.y * 0.5 - 140.0)
	_over_sub.size = Vector2(1400.0, 0.0)
	_over_sub.position = Vector2(VP.x * 0.5 - 700.0, VP.y * 0.5 - 20.0)


func _process(dt: float) -> void:
	_t += dt
	if _over_t >= 0.0:
		_over_t += dt
		if _over_t >= WIN_HOLD:
			_leave()
	if fight == null:
		return
	_time.text = String(fight.call("time_text"))
	var h := int(fight.get("hour"))
	_time.add_theme_color_override("font_color", C_RED if h >= 5 else C_INK)
	_hp_lbl.text = tr("BOSS_HP") % String(fight.call("time_left_text"))
	_hp_lbl.visible = _hp_shown()
	queue_redraw()


## **监控里面不要有血条**（用户令 2026-09-14）。平板一离开底边（正在举 / 举着 / 正在放）
## 这一条连同底下那行字就不画 —— 平板为了 16:9 抬高之后上沿正好顶到它，
## 玩偶在打的时候它一闪一闪往白里变，压在监控画面上像一条白杠
func _hp_shown() -> bool:
	var mon: Node = fight.get("monitor") if fight != null else null
	return mon == null or bool(mon.call("is_down"))


func _on_game_over(kind: String) -> void:
	if kind == "fail":
		return                  # 输了整屏直接切走，这儿不画
	_over.visible = true
	_over_t = 0.0
	_over_title.text = tr("BOSS_WIN_DAWN")
	_over_sub.text = tr("BOSS_WIN_SUB") % String(fight.call("time_text"))
	_over.queue_redraw()


func _on_over_input(e: InputEvent) -> void:
	var mb := e as InputEventMouseButton
	if mb == null or not mb.pressed or mb.button_index != MOUSE_BUTTON_LEFT:
		return
	_leave()


func _leave() -> void:
	if _over_t < -0.5:
		return
	_over_t = -1.0
	_over.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fight.call("leave")


func _draw() -> void:
	if fight == null:
		return
	# agent 的血量那一条 = 离 06:00 还剩几成
	if not _hp_shown():
		return
	var hp := float(fight.call("hp_frac"))
	draw_rect(HP_BAR, Color(0, 0, 0, 0.7), true)
	var pulse := 0.5 + 0.5 * sin(_t * 4.0)
	var n_att := 0
	for t in (fight.get("toys") as Array):
		if bool(t["attacking"]):
			n_att += 1
	var col := C_RED if n_att == 0 else C_RED.lerp(Color(1.0, 0.85, 0.6), 0.5 * pulse)
	draw_rect(Rect2(HP_BAR.position, Vector2(HP_BAR.size.x * hp, HP_BAR.size.y)), col, true)
	draw_rect(HP_BAR, Color(1.0, 0.8, 0.75, 0.9), false, 2.0)


func _draw_over() -> void:
	_over.draw_rect(Rect2(Vector2.ZERO, VP), Color(0, 0, 0, 0.72), true)
	var panel := Rect2(Vector2(VP.x * 0.5 - 760.0, VP.y * 0.5 - 200.0), Vector2(1520.0, 400.0))
	_over.draw_rect(panel, C_PANEL, true)
	_over.draw_rect(panel, C_INK, false, 3.0)
