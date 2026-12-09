extends Node2D

## 失踪结局 —— `ending/missing.tscn` 的根
##
## 用户令 2026-09-09：
##
##     「点击后 跳转专门播放这个录音的地方 并且带上字幕
##       会播放 ai_ceo_record + 可视化声轨 + 字幕
##       播放完会有重击的声音然后屏幕变红 然后达成失踪结局
##       这个结局可以反复刷 没关系」
##
## 一屏从头演到尾，四段：
##
##   PLAY   放录音。声轨从左扫到右，字幕一句一句换
##   HIT    录音放完 -> 重击一声 -> 屏幕变红
##   WORDS  红底上打字机三句，最后一句翻完**记结局**
##   DONE   一颗键回主菜单
##
## ## 为什么整段做在一个脚本里，不拆成"播放屏"和"结局屏"两个场景
##
## 中间那一下（重击 + 变红）**必须压在录音的最后一个字上**。拆成两屏就得切
## 场景，而切场景要淡黑 —— 一淡黑，"话音刚落就被打断"这件事就没了，
## 变成"听完了，然后进了另一个画面"。这一屏的全部张力就在那个接缝上。
##
## ## 这个结局**不锁存档**
##
## 跟自爆结局相反：那边演完 `PlayersData.go_to_jail()`，那个号从此只在监狱里。
## 这边用户明说了「可以反复刷 没关系」，所以只 `add_ending()`（幂等），
## 玩完回主菜单，想再听一遍就再坐一趟电梯下 B2。
##
## ## 字幕的时间轴是**量出来的**
##
## `CUES` 里每一条的秒数不是估的：`ai_ceo_record.wav` 的包络切出 16 段
## 有人说话的区间（20ms 一帧、阈值取底噪和上四分位之间的 32%），
## 再拿用户给的逐句转录里的时间戳当锚点，段内按字符数分配，
## 最后把每句起点**吸附到最近的声学段起点**（差 0.7 秒以内才吸）。
## 18 句里有 11 句正好落在某一段的起点上。
##
## 换文案不用重算时间轴（`i18n/ui.csv` 的 `B2_REC_xx` 改字就行）；
## **换音频就必须重算**，脚本在会话记录里，判据是每句的字符/秒落在 6~22 之间。

const END := preload("res://code/endings.gd")
const TYPER := preload("res://code/ending/typer.gd")
const TRACK := preload("res://code/ending/wave_track.gd")
const WAVE := preload("res://code/ending/rec_wave.gd")
const SCENE_FADE := preload("res://code/scene_fade.gd")

const S_REC := preload("res://audio/ending/ai_ceo_record.wav")
## 重击。**合成的**，见 art/script/gen_ending_sfx.py 的 `thud()`。
const S_HIT := preload("res://audio/ending/thud.wav")

## 录音的播放音量。**文件峰值 -1.5 dBFS，比全作其余音效高 11.5 dB** ——
## 那条 -13 dBFS 的天花板是给界面音效定的（art/script/quiet_sfx.py，
## `ending/` 在它的跳过名单里），一段 79 秒的独白不按音效的尺子量。
## 但也不能原样满响，压 6 dB 落到跟对白差不多的位置。
const REC_DB := -6.0
const HIT_DB := -1.0

## 打字机那几句的前缀。`END.lines()` 会一路接 `_01` `_02`… 直到查不到为止，
## 所以**最后那个大字不能叫 `B2_END_04`** —— 那样它会先被当成第四句字幕
## 打一遍，然后再作为大字出现一次。它的 key 是 `B2_END_BIG`，故意不在序列里。
## ## 抬头写的是「录音带」不是「证物」
##
## 这一屏原来印的是「证物 01 / EVIDENCE 01」，那是**错的**：游戏里
## 「证据」是一个有编制的东西 —— `os_docs.EVID` 那 6 份，收齐 6 份才发得出
## 举报信（`app_mail._report_ok()` 要求 `已附 == evid_ids().size()`）。
## 这盘带子**不在那张表里**，印个「证物 01」等于宣称自己是第一份证据，
## 玩家会去证据夹里找它，找不到。
##
## **也别顺手把它加进 EVID**：那张表的长度就是举报的门槛，加一条 = 门槛
## 从 6 变 7，所有还没下过 B2 的存档当场发不出举报信、老板结局那条路断掉。
## 要让这盘带子算证据是个玩法决定，得先定"举报要几份"，不是加一行的事。
const KEY_PRE := "B2_END"

## 字幕时间轴。**秒数别手改** —— 理由见文件头。
const CUES := [
	[0.48, "B2_REC_01"], [4.84, "B2_REC_02"], [8.00, "B2_REC_03"],
	[12.04, "B2_REC_04"], [17.00, "B2_REC_05"], [21.98, "B2_REC_06"],
	[24.32, "B2_REC_07"], [31.00, "B2_REC_08"], [35.96, "B2_REC_09"],
	[38.62, "B2_REC_10"], [41.20, "B2_REC_11"], [46.00, "B2_REC_12"],
	[51.08, "B2_REC_13"], [56.00, "B2_REC_14"], [58.46, "B2_REC_15"],
	[64.46, "B2_REC_16"], [71.00, "B2_REC_17"], [76.64, "B2_REC_18"],
]

# ---------------------------------------------------------------- 版面
## 中间那一栏占屏幕多宽。0.75 是给 2560 留出 1920 —— 正好等于声轨
## 480 格 x 4 px，所以轨是**一格不缩**画出来的（点阵的东西一缩就毛）。
const COL_RATIO := 0.75
const TRACK_H := 220.0
## 各行在屏幕高度上的位置（比例）。
const Y_HEAD := 0.20
const Y_TRACK := 0.40
const Y_TIME := 0.555
const Y_SUB := 0.70

## 字号（英文那一档，**必须是 7 的倍数**，理由同 typer.gd 的 SZ）。
const SZ_HEAD := 28
const SZ_FILE := 21
const SZ_TIME := 28
const SZ_SUB := 42
const SZ_BIG := 112
const SZ_BTN := 35

const C_INK := Color(0.588, 0.804, 0.824)
const C_KEY := Color(0.910, 0.659, 0.361)
const C_DIM := Color(0.290, 0.408, 0.431)
const C_RED := Color(0.847, 0.243, 0.227)
const C_BG := Color(0.031, 0.043, 0.051)

# ---------------------------------------------------------------- 时序
## 最后一个字之后停多久才砸下来。**要有这一拍** —— 话音一落立刻砸是
## 音效叠字，读作"音频出了故障"；停半拍才读作"有人一直在你身后等着"。
const HIT_DELAY := 0.55
## 红闪到最亮用多久 / 亮到多少，然后落回常驻的那一档。
const RED_IN := 0.06
const RED_PEAK := 0.88
const RED_HOLD := 0.55
const RED_FALL := 1.30
## 红下来之后隔多久开始出字。
const WORDS_DELAY := 1.10
const FADE_IN := 1.0
const FADE_OUT := 2.0

enum S { PLAY, HIT, WORDS, DONE }

var _state: S = S.PLAY
var _root: Control
var _bg: ColorRect
var _red: ColorRect
var _panel: Control           ## 抬头 + 声轨 + 读数 + 字幕，整块一起淡出
var _head: Label
var _file: Label
var _rec_dot: ColorRect
var _track: Control
var _time: Label
var _sub: Label
var _big: Label
var _btn: Button
var _ty: CanvasLayer
var _sfx: AudioStreamPlayer
var _hit: AudioStreamPlayer
var _cue := -1
var _leaving := false


func _ready() -> void:
	var lay := CanvasLayer.new()
	lay.name = "ui"
	add_child(lay)

	_root = Control.new()
	_root.name = "root"
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lay.add_child(_root)

	_bg = ColorRect.new()
	_bg.name = "bg"
	_bg.color = C_BG
	_bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_bg)

	_panel = Control.new()
	_panel.name = "panel"
	_panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_panel)

	_head = _mk_label("head", SZ_HEAD, C_KEY, HORIZONTAL_ALIGNMENT_LEFT)
	_file = _mk_label("file", SZ_FILE, C_DIM, HORIZONTAL_ALIGNMENT_LEFT)
	_time = _mk_label("time", SZ_TIME, C_INK, HORIZONTAL_ALIGNMENT_RIGHT)
	_sub = _mk_label("sub", SZ_SUB, C_INK, HORIZONTAL_ALIGNMENT_CENTER)
	_sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART

	# REC 那颗红点。**跟着录音闪** —— 它是这一屏唯一在动的装饰，
	# 说明"机器正在放"，跟录音机上那颗灯是同一颗。
	_rec_dot = ColorRect.new()
	_rec_dot.name = "rec_dot"
	_rec_dot.color = C_RED
	_rec_dot.size = Vector2(18, 18)
	_rec_dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.add_child(_rec_dot)

	_track = TRACK.new()
	_track.name = "track"
	_panel.add_child(_track)

	# 红幕。**排在 panel 之后** = 画在上面；一开始全透明。
	_red = ColorRect.new()
	_red.name = "red"
	_red.color = Color(C_RED.r, C_RED.g, C_RED.b, 0.0)
	_red.set_anchors_preset(Control.PRESET_FULL_RECT)
	_red.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_red)

	_big = _mk_label("big", SZ_BIG, Color(1, 1, 1, 0.92),
			HORIZONTAL_ALIGNMENT_CENTER, _root)
	_big.visible = false

	_sfx = AudioStreamPlayer.new()
	_sfx.name = "rec"
	_sfx.stream = S_REC
	_sfx.volume_db = REC_DB
	add_child(_sfx)
	_sfx.finished.connect(_on_rec_done)

	_hit = AudioStreamPlayer.new()
	_hit.name = "hit"
	_hit.stream = S_HIT
	_hit.volume_db = HIT_DB
	add_child(_hit)

	I18n.locale_changed.connect(_on_locale)
	get_viewport().size_changed.connect(_layout)
	_on_locale("")
	_layout()
	SCENE_FADE.play(self, FADE_IN)
	_sfx.play()


func _exit_tree() -> void:
	if I18n.locale_changed.is_connected(_on_locale):
		I18n.locale_changed.disconnect(_on_locale)


func _mk_label(nm: String, sz: int, col: Color, al: int,
		host: Control = null) -> Label:
	var l := Label.new()
	l.name = nm
	l.horizontal_alignment = al
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	l.set_meta(&"sz", sz)
	l.set_meta(&"col", col)
	(host if host != null else _panel).add_child(l)
	return l


## 字体和字号成对换（memory/ui-text-label-i18n）。
func _skin(l: Label) -> void:
	var f := I18n.ui_font()
	if f:
		l.add_theme_font_override("font", f)
	else:
		l.remove_theme_font_override("font")
	l.add_theme_font_size_override("font_size",
			I18n.ui_font_size(int(l.get_meta(&"sz", 21))))
	l.add_theme_color_override("font_color", l.get_meta(&"col", C_INK))


func _on_locale(_c: String) -> void:
	_head.text = tr("B2_PLAY_HEAD")
	_file.text = tr("B2_PLAY_FILE")
	_big.text = tr("B2_END_BIG")
	for l in [_head, _file, _time, _sub, _big]:
		_skin(l)
	if _btn != null:
		_btn.text = tr("PRISON_MENU")
		I18n.apply_font(_btn, SZ_BTN)
	_show_cue(_cue, true)
	_layout()


## 版面。**按视口现算**，不写死 2560x1600 —— 玩家拉窗口 / 换分辨率之后
## `stretch/aspect=expand` 会给到更宽的逻辑视口。
func _layout() -> void:
	if _root == null:
		return
	var vp := get_viewport().get_visible_rect().size
	# headless 下视口退化成 64x64（memory/godot-verify-loop），
	# 那种情况下按项目基准尺寸排，免得算出一堆负数。
	if vp.x < 320.0 or vp.y < 240.0:
		vp = Vector2(
			float(ProjectSettings.get_setting("display/window/size/viewport_width", 2560)),
			float(ProjectSettings.get_setting("display/window/size/viewport_height", 1600)))
	var cw: float = vp.x * COL_RATIO
	var cx: float = (vp.x - cw) * 0.5

	_head.position = Vector2(cx, vp.y * Y_HEAD)
	_head.size = Vector2(cw * 0.7, 0.0)
	_file.position = Vector2(cx, vp.y * Y_HEAD + 46.0)
	_file.size = Vector2(cw * 0.7, 0.0)
	_rec_dot.position = Vector2(cx + cw - 26.0, vp.y * Y_HEAD + 12.0)

	_track.position = Vector2(cx, vp.y * Y_TRACK)
	_track.size = Vector2(cw, TRACK_H)
	_track.queue_redraw()

	_time.position = Vector2(cx, vp.y * Y_TIME)
	_time.size = Vector2(cw, 0.0)

	_sub.position = Vector2(cx, vp.y * Y_SUB)
	_sub.size = Vector2(cw, 0.0)

	_big.position = Vector2(cx, vp.y * 0.38)
	_big.size = Vector2(cw, 0.0)

	if _btn != null:
		_btn.size = Vector2(420.0, 96.0)
		_btn.position = Vector2((vp.x - 420.0) * 0.5, vp.y * 0.74)


func _process(_dt: float) -> void:
	if _state != S.PLAY:
		return
	var t := _sfx.get_playback_position()
	_track.call("set_pos", t)
	_time.text = "%s / %s" % [_mmss(t), _mmss(WAVE.DUR)]
	# REC 红点：一秒一闪，占空比一半。跟录音机上那颗是同一颗灯。
	_rec_dot.color.a = 1.0 if fmod(t, 1.0) < 0.5 else 0.18
	# 走到第几句了。**从后往前找**：允许时间轴回跳（重听）也不会串行。
	var k := -1
	for i in range(CUES.size() - 1, -1, -1):
		if t >= float(CUES[i][0]):
			k = i
			break
	if k != _cue:
		_show_cue(k)


func _show_cue(k: int, force := false) -> void:
	if k == _cue and not force:
		return
	_cue = k
	_sub.text = "" if k < 0 else tr(String(CUES[k][1]))


func _mmss(t: float) -> String:
	var s := int(t)
	return "%02d:%02d" % [s / 60, s % 60]


# ---------------------------------------------------------------- 重击
func _on_rec_done() -> void:
	if _state != S.PLAY:
		return
	_state = S.HIT
	_rec_dot.color.a = 0.0
	# 最后一句留在屏幕上。**别清掉** —— 砸下来那一刻画面上该还有他的话。
	await get_tree().create_timer(HIT_DELAY).timeout
	if not is_inside_tree():
		return
	_hit.play()
	var tw := create_tween()
	tw.tween_property(_red, "color:a", RED_PEAK, RED_IN)
	tw.tween_interval(RED_HOLD)
	tw.parallel().tween_property(_panel, "modulate:a", 0.0, RED_HOLD)
	tw.tween_property(_red, "color:a", 0.62, RED_FALL)
	# **结局在这一刻就算达成**（用户令的原话是"屏幕变红 然后达成失踪结局"）。
	# 跟自爆结局那边"演完最后一句才记"不一样，是因为那一个会把存档锁死，
	# 记早了对玩家不公；这一个只是往列表里加一条，而且可以反复刷。
	PlayersData.add_ending(END.MISSING)
	await get_tree().create_timer(WORDS_DELAY).timeout
	if not is_inside_tree():
		return
	_words()


func _words() -> void:
	_state = S.WORDS
	_ty = TYPER.new()
	add_child(_ty)
	_ty.finished.connect(_on_words_done)
	_ty.call("play", END.lines(KEY_PRE))


func _on_words_done() -> void:
	_state = S.DONE
	# 打字机翻完之后会**自己**把提示语收掉、并且不再吃点击（见 typer.gd
	# 的 `_next()`）—— 那颗「主菜单」键就是靠这一条才按得动的。
	_big.visible = true
	_big.modulate.a = 0.0
	var tw := create_tween()
	tw.tween_property(_big, "modulate:a", 1.0, 0.9)

	_btn = Button.new()
	_btn.name = "back"
	_btn.text = tr("PRISON_MENU")
	_btn.add_theme_color_override("font_color", Color(0.95, 0.93, 0.93))
	_btn.add_theme_color_override("font_hover_color", Color(1, 1, 1))
	for st in ["normal", "hover", "pressed", "focus"]:
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0.10, 0.02, 0.02, 0.85 if st == "normal" else 1.0)
		sb.border_color = Color(0.95, 0.62, 0.58)
		sb.set_border_width_all(2)
		sb.set_corner_radius_all(8)
		_btn.add_theme_stylebox_override(st, sb)
	I18n.apply_font(_btn, SZ_BTN)
	_btn.pressed.connect(_leave)
	_root.add_child(_btn)
	_layout()


func _leave() -> void:
	if _leaving:
		return
	_leaving = true
	SCENE_FADE.play_out(self, FADE_OUT)
	await get_tree().create_timer(FADE_OUT).timeout
	if not is_inside_tree():
		return
	var e := END.of(END.MISSING)
	get_tree().change_scene_to_file(String(e.get("back", END.MENU_SCENE)))
