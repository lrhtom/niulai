extends Node

## 截图探针：进值班室之前那一页长什么样 —— **要带窗口跑**（headless 截出来全黑）
##
##     python art/script/run_isolated.py res://art/script/promo/night_card_walk.tscn [-- zh_CN|en]
##
## 图落在 user://night_card_walk_<locale>/。每种（有夜数 / 自定义夜）拍三张：打到一半 / 打全停住 / 退到一半。
## 规则对不对归 `_probe_night_card`（36 项），这里只给眼睛看版面。

const GUARD := "niulai_probe"
const CARD := preload("res://night_card.tscn")

var _vp: SubViewport
var _loc := "zh_CN"
var _out := ""
var _ms0 := 0


func _ready() -> void:
	var dir := OS.get_user_data_dir().replace("\\", "/")
	if not dir.contains("/" + GUARD + "/"):
		printerr("[ncwalk] 拒绝跑：user 目录是 %s。走 art/script/run_isolated.py" % dir)
		get_tree().quit(2)
		return
	var a := OS.get_cmdline_user_args()
	if a.size() > 0:
		_loc = a[0]
	_out = "user://night_card_walk_%s" % _loc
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
	if Time.get_ticks_msec() - _ms0 > 90_000:
		printerr("[ncwalk] 超时")
		get_tree().quit(2)


func _shot(nm: String) -> void:
	await RenderingServer.frame_post_draw
	var img := _vp.get_texture().get_image()
	var path := "%s/%s.png" % [_out, nm]
	img.save_png(path)
	print("[ncwalk] %s  %s" % [nm, ProjectSettings.globalize_path(path)])


func _run() -> void:
	await _one(false, "night")
	await _one(true, "duty")
	print("[ncwalk] done")
	get_tree().quit(0)


func _one(custom: bool, tag: String) -> void:
	Global.custom_night = custom
	Global.start_night(1 if custom else 4)
	var c: Node = CARD.instantiate()
	c.set("test_mode", true)
	_vp.add_child(c)
	var top: Label = c.get("_top")
	var tm: Label = c.get("_time")
	# 打到一半：第二行打出三个字
	while not (String(c.get("phase")) == "type" and tm.visible_characters >= 3):
		await get_tree().process_frame
	await _shot("%s_1_typing" % tag)
	while String(c.get("phase")) != "hold":
		await get_tree().process_frame
	await get_tree().create_timer(0.3).timeout
	await _shot("%s_2_hold" % tag)
	# 退到一半：第二行退空、第一行还剩一截
	while not (String(c.get("phase")) == "erase" and tm.visible_characters == 0 and top.visible_characters <= 3):
		await get_tree().process_frame
	await _shot("%s_3_erasing" % tag)
	while not bool(c.get("left")):
		await get_tree().process_frame
	c.queue_free()
	await get_tree().process_frame
