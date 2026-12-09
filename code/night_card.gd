extends Node

## 进值班室之前那一页 —— **黑底上打字机打出「第几夜 / 00:00 AM」，停 2 秒，再一个字一个字退回去**
##
## 用户令 2026-09-13（逐字）：
##
##     「现在如果是有天数的值班 那等屏幕完全黑下来后 跳转到一个提醒天数的新场景
##       然后用打字机特效打出第几夜+00：00AM 然后显示2秒后打字机特效回退 然后跳转」
##     「并且有打字的声音」
##     「自定义夜就显示值班+00：00AM」
##
## ## 谁会进这一页
##
## 进值班室（`main.tscn`）一共只有两条路，两条都先到这儿：
##
##     start.gd       电梯到 B1、没开自定义   -> 「第 N 夜」（N = 存档里的进度夜）
##     custom_night.gd  自定义夜那一屏点开始  -> 「值班」
##
## 结算屏 / 失败屏的「重试」都是先回 start.tscn，再从电梯走上面第一条，所以不用单独接。
## 两个调用方都是**先淡到全黑、再切过来**（用户令「等屏幕完全黑下来后」），这一页本身从黑开始，不再淡入。
##
## 显示哪一句**不靠口信**，直接读调用方刚写好的 Global：`custom_night` 为真就是「值班」，
## 否则是 `Global.night`（`start_night(n)` 刚写进去的那一夜）。两边各自已经把这两项设对了，
## 再传一份一次性变量就是第二个真相来源。
##
## ## ★ 这几秒里夜班不能跑
##
## 两个调用方都在切过来**之前**就调了 `Global.start_night()`（自定义夜还紧跟着写了挂和时间法则，
## 那两样会被 `start_night()` 清掉，所以不能挪到这一页之后再开夜）。而开了夜之后：
##
##   · 钟：`Global._process` 看 `running`，关掉就停
##   · 电：`Global.power_reduce()` 那个循环**不看 `running`**，照掉不误
##
## 所以这一页进场时把钟 / 小时 / 电量**记下来**、把 `running` 关掉，离场前**原样还回去**再开。
## 牌子上写着 00:00，进了值班室就真的是 00:00、满电 —— 不管这一页演了几秒。
## （start.gd 原来是"先开夜再淡黑"，淡黑那 3 秒也在跑钟；这次一起改成了淡完再开夜，见 `start._on_start`。）
##
## ## 排版：两行居中，逐字**原地**出现
##
## `visible_characters_behavior = VC_CHARS_AFTER_SHAPING`：整行先按全文排好、再一个字一个字露出来。
## 默认那档是"露几个字就按几个字重新居中"，打字的时候整行会一直往左挪，退格的时候往右挪，
## 看着像字在滑，不像在打。
##
## ## 打字机和打字声不在这个文件里
##
## 在 `code/type_fx.gd`，升职恭喜页也用同一份（2026-09-13 第二页来了之后抽出去的）。
## 声音是三颗机械按键声随机挑、音高抖一点；**空格不响**、退格也响但音高压低一档 [假设]。

const NEXT_SCENE := "res://main.tscn"
const TYPE_FX := preload("res://code/type_fx.gd")
const LOADER := preload("res://code/scene_loader.gd")

## ---- 时间线（秒）
## 全黑之后先空一小会儿再开始打 —— 上一屏刚黑下来就立刻出字，读着像没黑透 [假设]
const T_LEAD := 0.45
## 打一个字用多久 [假设]。这一页一共十来个字，按电影片头那种一下一下的节奏
const CHAR_IN := 0.09
## 第一行打完、换到第二行之前停多久（像打完一行按了回车）[假设]
const T_NEWLINE := 0.22
## 打完之后停多久 —— **用户令「显示 2 秒」**
const HOLD := 2.0
## 退一个字用多久（退格比打字快，这是打字机 / 键盘的通感）[假设]
const CHAR_OUT := 0.045
## 退完之后空一小会儿再切 —— 最后一个字消失的同一帧就切场景，那一下读不出来 [假设]
const T_TAIL := 0.35

## ---- 字
## 两行字号（英文档，中文由 I18n 换算）。**必须是 7 的倍数**：两套都是点阵字，非整数倍缩放会糊
const SZ_TOP := 112
const SZ_TIME := 84
## 两行之间空多少（占屏幕高的比例）
const LINE_GAP := 0.035
const C_TEXT := Color(0.90, 0.93, 0.96)

## 探针用：放快几倍 / 演完不切场景
var speed := 1.0
var test_mode := false
## 探针读
var phase := ""
var phases: PackedStringArray = []
var left := false
var clicks_type := 0
var clicks_erase := 0
## 停住那一段实际停了多久（毫秒，真实时间；乘 speed 就是设计上的秒数）
var hold_real_ms := 0

var _bg: ColorRect
var _top: Label
var _time: Label
var _sfx: AudioStreamPlayer
var _rng := RandomNumberGenerator.new()
## 进场那一刻的夜班状态，离场原样还回去（见文件头「这几秒里夜班不能跑」）
var _saved := {}

signal phase_changed(p: String)


func _ready() -> void:
	_rng.randomize()
	_freeze_night()
	var lay := CanvasLayer.new()
	lay.name = "card"
	add_child(lay)
	_bg = ColorRect.new()
	_bg.name = "black"
	_bg.color = Color(0, 0, 0, 1)
	# 吃掉点击：这一页没有能点的东西，点穿下去也没有东西可点，但光标停在上面不该有反应
	_bg.mouse_filter = Control.MOUSE_FILTER_STOP
	lay.add_child(_bg)
	_top = _mk_label("top")
	_time = _mk_label("time")
	lay.add_child(_top)
	lay.add_child(_time)
	_sfx = TYPE_FX.make_player(self)
	_fill_text()
	get_viewport().size_changed.connect(_layout)
	_layout()
	_run()


func _exit_tree() -> void:
	# 被外面提前换掉场景（理论上没有入口，但 F6 单跑时会关窗）也要把夜班状态还回去，
	# 不然 `running` 留在 false，下一次进值班室钟不走
	if not left:
		_thaw_night()


func _mk_label(nm: String) -> Label:
	var l := Label.new()
	l.name = nm
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.autowrap_mode = TextServer.AUTOWRAP_OFF
	TYPE_FX.prep(l)
	l.add_theme_color_override("font_color", C_TEXT)
	return l


## 两行的字。**只在这儿定一次**：打字打到一半切语言没有意义（这一页四五秒就过去了）
func _fill_text() -> void:
	if Global.custom_night:
		_top.text = tr("NCARD_DUTY")
	else:
		_top.text = tr("EL_NIGHT") % maxi(1, int(Global.night))
	_time.text = tr("NCARD_TIME")
	I18n.apply_font(_top, SZ_TOP)
	I18n.apply_font(_time, SZ_TIME)


func _layout() -> void:
	var vs := get_viewport().get_visible_rect().size
	# headless 下视口是 64x64（memory/godot-verify-loop），按项目设置兜底
	if vs.x < 200.0:
		vs = Vector2(float(ProjectSettings.get_setting("display/window/size/viewport_width", 2560)),
				float(ProjectSettings.get_setting("display/window/size/viewport_height", 1600)))
	_bg.position = Vector2.ZERO
	_bg.size = vs
	var h_top := _line_h(_top)
	var h_time := _line_h(_time)
	var gap := vs.y * LINE_GAP
	var y0 := (vs.y - (h_top + gap + h_time)) * 0.5
	_top.position = Vector2(0.0, y0)
	_top.size = Vector2(vs.x, h_top)
	_time.position = Vector2(0.0, y0 + h_top + gap)
	_time.size = Vector2(vs.x, h_time)


func _line_h(l: Label) -> float:
	var f := l.get_theme_font(&"font")
	var s := l.get_theme_font_size(&"font_size")
	return f.get_height(s) if f != null else float(s)


# ============================================================================
#  夜班状态：进场冻住、离场还回去
# ============================================================================
func _freeze_night() -> void:
	_saved = {"running": Global.running, "hour": Global.hour, "hour_t": Global.hour_t,
			"power": Global.power}
	Global.running = false


func _thaw_night() -> void:
	if _saved.is_empty():
		return
	Global.hour = int(_saved["hour"])
	Global.hour_t = float(_saved["hour_t"])
	Global.power = float(_saved["power"])
	Global.running = bool(_saved["running"])
	_saved = {}


# ============================================================================
#  演
# ============================================================================
func _run() -> void:
	_enter("lead")
	await _wait(T_LEAD)
	# **趁打字这几秒在后台读值班室**（用户令 2026-09-13「添加加载页面」）。
	# main.tscn 在开发机上要读 2.1 秒，原来是这一页演完、黑着停两秒才进去；
	# 这一页本身就有三四秒，读完绰绰有余，快机器上一点都不用多等。
	# 探针的 test_mode 不读（演完不切场景，读了九百兆没人要）
	if not test_mode:
		LOADER.request(NEXT_SCENE)
	_enter("type")
	await _type(_top)
	await _wait(T_NEWLINE)
	await _type(_time)
	_enter("hold")
	var t0 := Time.get_ticks_msec()
	await _wait(HOLD)
	hold_real_ms = Time.get_ticks_msec() - t0
	_enter("erase")
	# 退格从最后一个字往回退：先退第二行，再退第一行
	await _erase(_time)
	await _erase(_top)
	await _wait(T_TAIL)
	_enter("out")
	if test_mode or not is_inside_tree():
		_thaw_night()
		left = true
		return
	# 没读完就在这一页上接着等（露「加载中」），**钟一直冻着** ——
	# 还钟放在读完、马上要换的那一刻（before_change）
	await LOADER.change_scene(self, NEXT_SCENE, _leave_now)


func _leave_now() -> void:
	_thaw_night()
	left = true


func _type(l: Label) -> void:
	await TYPE_FX.type_in(self, l, CHAR_IN / maxf(speed, 0.01), func(): _click(false))


func _erase(l: Label) -> void:
	await TYPE_FX.erase(self, l, CHAR_OUT / maxf(speed, 0.01), func(): _click(true))


func _click(erasing: bool) -> void:
	if erasing:
		clicks_erase += 1
	else:
		clicks_type += 1
	TYPE_FX.click(_sfx, _rng, erasing)


func _wait(sec: float) -> void:
	await get_tree().create_timer(sec / maxf(speed, 0.01)).timeout


func _enter(p: String) -> void:
	phase = p
	phases.append(p)
	phase_changed.emit(p)


## 探针读
func lines() -> PackedStringArray:
	return PackedStringArray([_top.text, _time.text])


func shown() -> PackedStringArray:
	return PackedStringArray([TYPE_FX.shown(_top), TYPE_FX.shown(_time)])
