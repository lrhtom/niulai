extends Node

## 截图探针：**两份制作名单的收尾那一段**长什么样 —— 要带窗口跑（headless 截出来全黑）
##
##     python art/script/run_isolated.py res://art/script/promo/credits_walk.tscn [-- zh_CN|en]
##
## 图落在 user://credits_walk_<locale>/：
##
##     os_end.png      牛来 OS 浏览器里那份（循环滚），滚到「感谢游玩」+ 致敬那一句在视野中间
##     ending_end.png  舆论结局片尾，「感谢游玩」停在正中、致敬在正下方那一刻
##
## 2026-09-12 加的：用户令「os里面的制作名单和结局那份名单使用同一份数据」+「鸣谢字幕最后加一句
## 向全部给我们带来快乐的游戏作者 致敬」。两份现在读同一个 `code/credits_data.gd`，这张图是给眼睛对的 ——
## 数据对不对由 `_probe_opinion` 查（它查两个脚本 preload 的是同一个文件）。
##
## 结局那一屏进来就记结局（写存档），所以走 run_isolated；开头查一道 `/niulai_probe/`。

const GUARD := "niulai_probe"
const ROLL := preload("res://code/os/credits_roll.gd")
## 浏览器右半边那一块大约多大（2560x1600 坐标系里）。credits_roll.gd 的注释里量过是 2006 宽
const OS_PANE := Vector2(2006, 1300)

var _vp: SubViewport
var _loc := "zh_CN"
var _out := ""
var _ms0 := 0


func _ready() -> void:
	var dir := OS.get_user_data_dir().replace("\\", "/")
	if not dir.contains("/" + GUARD + "/"):
		printerr("[cwalk] 拒绝跑：user 目录是 %s。走 art/script/run_isolated.py" % dir)
		get_tree().quit(2)
		return
	var a := OS.get_cmdline_user_args()
	if a.size() > 0:
		_loc = a[0]
	_out = "user://credits_walk_%s" % _loc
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
	if Time.get_ticks_msec() - _ms0 > 120_000:
		printerr("[cwalk] 超时")
		get_tree().quit(2)


func _shot(nm: String) -> void:
	await RenderingServer.frame_post_draw
	var img := _vp.get_texture().get_image()
	var path := "%s/%s.png" % [_out, nm]
	img.save_png(path)
	print("[cwalk] %s  %s" % [nm, ProjectSettings.globalize_path(path)])


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _run() -> void:
	await _os_end()
	await _ending_end()
	print("[cwalk] done")
	get_tree().quit(0)


## OS 那份：搭一块跟浏览器右半边一样大的底，名单放进去，滚到收尾那两句在视野中间
func _os_end() -> void:
	var bg := ColorRect.new()
	bg.color = Color(0.03, 0.04, 0.05)
	bg.size = Vector2(_vp.size)
	_vp.add_child(bg)
	var host := Control.new()
	host.position = (Vector2(_vp.size) - OS_PANE) * 0.5
	host.size = OS_PANE
	_vp.add_child(host)
	var roll: Control = ROLL.new()
	roll.size = OS_PANE
	host.add_child(roll)
	roll.call("build")
	roll.call("refresh_lang")
	await _frames(6)                        # 等 VBox 排版
	# 找第一份名单里致敬那一行，把它挪到视野正中偏下（上面露出「感谢游玩」）
	var view: Control = roll.get("_view")
	var rows: Array = roll.get("_rows")
	var trb: Label = null
	for r: Array in rows:
		if String(r[1]) == "@tribute":
			trb = r[0]
			break
	if trb == null or view == null:
		printerr("[cwalk] OS 那份找不到致敬那一行")
		return
	var ylocal := trb.position.y + trb.size.y * 0.5
	# **冻住滚动、直接摆位置，别去改 `_y`。** 名单是两份摞着循环的，`_y` 只在 [0, 一份高度) 里打转，
	# 超过就减掉一份 —— 致敬那行在第一份的末尾，想把它摆到视野中间算出来的 `_y` 恰好超一份，
	# 一绕回去拍到的是片名从底下探出头（第一版就这么拍错了）。截图要的是一个定格，不是一段滚动。
	roll.process_mode = Node.PROCESS_MODE_DISABLED
	var col: Control = roll.get("_roll")
	col.size.x = view.size.x
	col.position = Vector2(0.0, view.size.y * 0.55 - ylocal)
	await _frames(2)
	print("[cwalk] OS  致敬「%s」 宽 %.0f / 字号 %d" % [trb.text, trb.size.x,
			trb.get_theme_font_size(&"font_size")])
	await _shot("os_end")
	bg.queue_free()
	host.queue_free()
	await _frames(2)


## 结局那份：8 倍速放到「感谢游玩」停住，当场拍
func _ending_end() -> void:
	var sc: Node = (load("res://ending/opinion.tscn") as PackedScene).instantiate()
	sc.set("test_mode", true)
	sc.set("speed", 8.0)
	_vp.add_child(sc)
	while String(sc.get("phase")) != "thanks":
		if Time.get_ticks_msec() - _ms0 > 110_000:
			printerr("[cwalk] 等不到 thanks")
			return
		await get_tree().process_frame
	await _frames(2)
	await _shot("ending_end")
	sc.queue_free()
