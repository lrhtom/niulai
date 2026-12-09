extends Node

## 截图探针：失踪结局每一段长什么样 —— **要带窗口跑**（headless 截出来全黑）
##
##     python art/script/run_isolated.py res://art/script/promo/missing_walk.tscn [-- zh_CN|en]
##
## 图落在 user://missing_walk_<locale>/。整个场景渲进一个 2560x1600 的 SubViewport，
## `handle_input_locally = true`（memory/probe-viewport-eats-clicks），主窗口的点击进不来，
## 所以演完停在「主菜单」那颗键上、不会切走。
##
## 2026-09-12 补的：四个结局里只有这一个没有截图脚本。end_walk 只拍到开头那句
## 「测试，测试，一、二、三」—— 这一屏真正的高潮是**录音放完那一下重击 + 屏幕变红**，
## 那一帧没人拍过。
##
## ## 不等 78 秒
##
## 录音 78.72 秒。一句一句等完没必要：直接 `seek` 到那一句，再直接调
## `_on_rec_done()`（录音 `finished` 信号接的就是它）跳到重击。
## 这一屏的字幕是按**播放位置**选句的（`_process` 里读 `get_playback_position()`），
## seek 过去字幕自己就对了，不用另外喂。
##
## ## 会写盘
##
## `_on_rec_done()` 里调 `PlayersData.add_ending("missing")` —— 所以必须走 run_isolated，
## 开头查一道 user 目录里有没有 `/niulai_probe/`，没有就拒绝跑。

const GUARD := "niulai_probe"
## 拍录音那一帧时 seek 到第几秒。17.2 = 第 5 句（`B2_REC_05`：「我想用公司的资源，
## 造出我那个完美的智能体」）刚出来 —— 整段录音里点题的那一句。
const PLAY_AT := 17.2

var _vp: SubViewport
var _loc := "zh_CN"
var _out := ""
var _ms0 := 0


func _ready() -> void:
	var dir := OS.get_user_data_dir().replace("\\", "/")
	if not dir.contains("/" + GUARD + "/"):
		printerr("[mwalk] 拒绝跑：user 目录是 %s。走 art/script/run_isolated.py" % dir)
		get_tree().quit(2)
		return
	var a := OS.get_cmdline_user_args()
	if a.size() > 0:
		_loc = a[0]
	_out = "user://missing_walk_%s" % _loc
	DirAccess.make_dir_recursive_absolute(_out)
	I18n.call("_set_locale_internal", _loc, false)
	_ms0 = Time.get_ticks_msec()
	_vp = SubViewport.new()
	_vp.size = Vector2i(int(ProjectSettings.get_setting("display/window/size/viewport_width", 2560)), int(ProjectSettings.get_setting("display/window/size/viewport_height", 1440)))
	_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_vp.handle_input_locally = true
	add_child(_vp)
	_run()


func _process(_dt: float) -> void:
	# 按**真实时间**兜底（--fixed-fps 下 create_timer 走的是游戏时钟，帧一慢就跟着慢）
	if Time.get_ticks_msec() - _ms0 > 120_000:
		printerr("[mwalk] 超时")
		get_tree().quit(2)


func _shot(nm: String) -> void:
	await RenderingServer.frame_post_draw
	var img := _vp.get_texture().get_image()
	var path := "%s/%s.png" % [_out, nm]
	img.save_png(path)
	print("[mwalk] %s  %s" % [nm, ProjectSettings.globalize_path(path)])


func _wait(sec: float) -> void:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < int(sec * 1000.0):
		await get_tree().process_frame


func _run() -> void:
	var sc: Node = (load("res://ending/missing.tscn") as PackedScene).instantiate()
	_vp.add_child(sc)
	await _wait(1.0)                       # 开场淡入

	# ---- 录音放到点题那一句
	var sfx := sc.get("_sfx") as AudioStreamPlayer
	if sfx != null:
		sfx.seek(PLAY_AT)
	await _wait(0.6)
	await _shot("00_play")

	# ---- 录音放完：重击 + 屏幕变红（直接调 finished 接的那个方法）
	sc.call("_on_rec_done")
	await _wait(0.85)                      # HIT_DELAY 0.55 + RED_IN 0.06，再留一点让红压满
	await _shot("01_red")

	# ---- 红底上打字机
	await _wait(3.2)                       # WORDS_DELAY 1.10 之后开始打，给第一句打完的时间
	await _shot("02_words")

	print("[mwalk] done")
	get_tree().quit(0)
