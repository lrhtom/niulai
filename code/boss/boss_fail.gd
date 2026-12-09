extends Node2D

## agent boss 战输了 —— `floor_scene/boss/boss_fail.tscn` 的根：**一屏命令行输出，最后一行闪**
##
## 用户令 2026-09-11：「游戏失败会直接跳转一个命名输出并且闪烁 说明我没玩够的字样」
##
## 读法：输了**直接**切到这一屏（不放跳杀），屏幕是 agent 的终端，一行一行**打**出来：
##
##     > SESSION <玩家名> TERMINATED           （"命名"：印的是这个存档的名字）
##     > <哪只> GOT IN THROUGH <哪个口子>
##     > AGENT NIULAI:
##       我没玩够                                <- 大字，闪 AUTO_LEAVE 秒
##     （淡黑）-> 直接回到 boss 战重开
##
## 「我没玩够」是 **agent 说的**（它没玩够你），不是玩家说的 —— 英文是 I HAVEN'T PLAYED ENOUGH。
##
## **不用点**（用户令 2026-09-11「黑屏后 玩家不是点击回去 是直接回到游戏」）：闪够 AUTO_LEAVE 秒
## 自己淡黑、回 `agent_boss.tscn` 重开一局。第一版有一行「点击离开」，按这条令删了。
##
## ## 谁告诉这一屏是谁进来的
##
## `change_scene_to_file()` 带不了参数。这里用**脚本上的静态变量** `last`（boss_fight._fail 在换场景
## 之前写好），不往 Global 上加口信 —— 那一堆一次性口信（board_from / f5_entry…）已经够多了，
## 而且这一屏是自己一家的事。**读完就清**，同一套规矩。
##
## 不写盘。

const SCENE_FADE := preload("res://code/scene_fade.gd")
const S_BREAK := preload("res://audio/ending/agent_break.mp3")
## 回哪儿：**直接回 boss 战**（"回到游戏"）。要改成回 B2 就换这一行。
const BACK_SCENE := "res://floor_scene/boss/agent_boss.tscn"

## boss_fight._fail 写的口信：{"toy": key, "name": i18n key, "ap": i18n key, "time": "HH:MM"}
static var last := {}

## 16:9（2026-09-14 用户令「将游戏分辨率写死为 1920x1080」「全部元素也按照 1920x1080 重置」）
const VP := Vector2(2560.0, 1440.0)
const SZ := 35
const SZ_BIG := 112
## 打字：每秒几个字 / 行与行之间停多久
const CPS := 34.0
const LINE_GAP := 0.45
## 大字闪：几赫兹 / 亮的那半占多少 / 闪一下背景红几成
const BLINK_HZ := 2.6
const BLINK_ON := 0.55
const BG_RED := 0.14
## 大字闪多久之后自己走（秒）
const AUTO_LEAVE := 4.0
const LEAVE_FADE := 1.0
const C_TXT := Color(0.502, 0.941, 0.847)
const C_BIG := Color(1.0, 0.36, 0.30)

var _lay: CanvasLayer
var _bg: ColorRect
var _lines: Array[Label] = []
var _texts := PackedStringArray()
var _big: Label
var _li := 0                    ## 正在打第几行
var _shown := 0.0               ## 这一行露出几个字（浮点累加）
var _gap := 0.0
var _done := false
var _t := 0.0
var _hold := 0.0                ## 大字闪了多久
var _leaving := false
## 探针用：true 时不换场景，只把 `left` 置真
var test_mode := false
var left := false
var _snd: AudioStreamPlayer
var _info := {}


func _ready() -> void:
	_info = last.duplicate()
	last = {}
	_lay = CanvasLayer.new()
	_lay.name = "console"
	add_child(_lay)
	_bg = ColorRect.new()
	_bg.name = "black"
	_bg.color = Color(0, 0, 0, 1)
	_bg.mouse_filter = Control.MOUSE_FILTER_STOP
	_bg.position = Vector2.ZERO
	_bg.size = VP
	_lay.add_child(_bg)
	var who := tr(String(_info.get("name", "CN_NIULAI")))
	var where := tr(String(_info.get("ap", "BOSS_MID")))
	_texts = PackedStringArray([
		tr("BOSS_FAIL_L1") % PlayersData.player_name(),
		tr("BOSS_FAIL_L2") % [who, where],
		tr("BOSS_FAIL_L3"),
	])
	var y := 420.0
	for i in _texts.size():
		var l := _mk("line%d" % i, C_TXT)
		# 第一行有玩家名（可能是汉字），钉死 CJK 字体
		I18n.apply_font(l, SZ, 0.0, i == 0)
		l.text = _texts[i]
		l.visible_characters = 0
		l.position = Vector2(220.0, y)
		l.size = Vector2(VP.x - 440.0, 0.0)
		y += _line_h(l) + 18.0
		_lines.append(l)
	_big = _mk("big", C_BIG)
	I18n.apply_font(_big, SZ_BIG)
	_big.text = tr("BOSS_FAIL_LINE")
	_big.position = Vector2(220.0, y + 40.0)
	_big.size = Vector2(VP.x - 440.0, 0.0)
	_big.visible = false
	_snd = AudioStreamPlayer.new()
	_snd.name = "snd"
	var bs := S_BREAK.duplicate() as AudioStreamMP3
	bs.loop = false
	_snd.stream = bs
	_snd.volume_db = -4.0
	add_child(_snd)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _mk(nm: String, col: Color) -> Label:
	var l := Label.new()
	l.name = nm
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	l.add_theme_color_override("font_color", col)
	_lay.add_child(l)
	return l


func _line_h(l: Label) -> float:
	var f := l.get_theme_font(&"font")
	if f == null:
		return 48.0
	return f.get_height(l.get_theme_font_size(&"font_size"))


func _process(dt: float) -> void:
	_t += dt
	if not _done:
		if _gap > 0.0:
			_gap -= dt
		elif _li < _lines.size():
			_shown += dt * CPS
			var l := _lines[_li]
			l.visible_characters = mini(int(_shown), l.text.length())
			if l.visible_characters >= l.text.length():
				_li += 1
				_shown = 0.0
				_gap = LINE_GAP
		else:
			_done = true
			_big.visible = true
			_snd.play()
		return
	# 闪够了就自己走（用户令：不用点）
	_hold += dt
	if _hold >= AUTO_LEAVE and not _leaving:
		_leave()
	# 大字闪：方波 + 每次亮起横着抖一下；背景跟着往红里顶一下
	var ph := fmod(_t * BLINK_HZ, 1.0)
	var on := ph < BLINK_ON
	_big.visible = on
	if on:
		var jit := sin(_t * 91.0) * 6.0 * (1.0 - ph / BLINK_ON)
		_big.position.x = 220.0 + jit
	var red := BG_RED * (1.0 - ph / BLINK_ON) if on else 0.0
	_bg.color = Color(red, red * 0.12, red * 0.10, 1.0)


## 淡黑 -> 直接回 boss 战。探针模式只记一笔。
func _leave() -> void:
	_leaving = true
	if test_mode:
		left = true
		return
	SCENE_FADE.play_out(self, LEAVE_FADE)
	await get_tree().create_timer(LEAVE_FADE).timeout
	if not is_inside_tree():
		return
	get_tree().change_scene_to_file(BACK_SCENE)


## 探针用
func state() -> Dictionary:
	return {"done": _done, "li": _li, "big": _big.visible, "leaving": _leaving, "left": left,
			"hold": _hold, "texts": _texts, "info": _info}
