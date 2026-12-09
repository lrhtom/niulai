extends Node

## 截图探针：舆论结局每一段长什么样 —— **要带窗口跑**（headless 截出来全黑）
##
##     python art/script/run_isolated.py res://art/script/promo/opinion_walk.tscn [-- zh_CN|en]
##
## 图落在 user://opinion_walk_<locale>/。整个场景渲进一个 2560x1600 的 SubViewport，
## `handle_input_locally = true`（memory/probe-viewport-eats-clicks）。场景开 test_mode：演完不换场景。

const GUARD := "niulai_probe"
## 在场景时间的哪几秒拍（跟 opinion_end.gd 的时间线对）
const SHOTS := [[1.5, "00_overload"], [2.12, "01_blast"], [2.8, "02_shatter"], [3.9, "03_collapse"],
		[5.4, "04_crossfade"], [6.7, "05_newspaper"], [10.0, "06_read"], [19.0, "07_credits"]]

var _vp: SubViewport
var _loc := "zh_CN"
var _out := ""
var _ms0 := 0


func _ready() -> void:
	var dir := OS.get_user_data_dir().replace("\\", "/")
	if not dir.contains("/" + GUARD + "/"):
		printerr("[owalk] 拒绝跑：user 目录是 %s。走 art/script/run_isolated.py" % dir)
		get_tree().quit(2)
		return
	var a := OS.get_cmdline_user_args()
	if a.size() > 0:
		_loc = a[0]
	_out = "user://opinion_walk_%s" % _loc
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
	if Time.get_ticks_msec() - _ms0 > 180_000:
		printerr("[owalk] 超时")
		get_tree().quit(2)


func _shot(nm: String) -> void:
	await RenderingServer.frame_post_draw
	var img := _vp.get_texture().get_image()
	var path := "%s/%s.png" % [_out, nm]
	img.save_png(path)
	print("[owalk] %s  %s" % [nm, ProjectSettings.globalize_path(path)])


func _run() -> void:
	var sc: Node = (load("res://ending/opinion.tscn") as PackedScene).instantiate()
	sc.set("test_mode", true)
	_vp.add_child(sc)
	for s: Array in SHOTS:
		while float(sc.get("_t")) < float(s[0]):
			await get_tree().process_frame
		await _shot(String(s[1]))
	while String(sc.get("phase")) != "thanks":
		await get_tree().process_frame
	await get_tree().create_timer(0.6).timeout
	await _shot("08_thanks")
	print("[owalk] done")
	get_tree().quit(0)
