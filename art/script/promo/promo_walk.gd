extends Node

## 截图探针：升职恭喜页两版长什么样 —— **要带窗口跑**（headless 截出来全黑）
##
##     python art/script/run_isolated.py res://art/script/promo/promo_walk.tscn [-- zh_CN|en]
##
## 图落在 user://promo_walk_<locale>/：每版两张（打到一半 / 打完）。
## 规则归 `_probe_promo`（26 项），这里只给眼睛看：底图 + 暗幕 + 投影之后字读不读得清。

const GUARD := "niulai_probe"
const SCENE := preload("res://promotion.tscn")

var _vp: SubViewport
var _loc := "zh_CN"
var _out := ""
var _ms0 := 0


func _ready() -> void:
	var dir := OS.get_user_data_dir().replace("\\", "/")
	if not dir.contains("/" + GUARD + "/"):
		printerr("[pwalk] 拒绝跑：user 目录是 %s。走 art/script/run_isolated.py" % dir)
		get_tree().quit(2)
		return
	var a := OS.get_cmdline_user_args()
	if a.size() > 0:
		_loc = a[0]
	_out = "user://promo_walk_%s" % _loc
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
		printerr("[pwalk] 超时")
		get_tree().quit(2)


func _shot(nm: String) -> void:
	await RenderingServer.frame_post_draw
	var img := _vp.get_texture().get_image()
	var path := "%s/%s.png" % [_out, nm]
	img.save_png(path)
	print("[pwalk] %s  %s" % [nm, ProjectSettings.globalize_path(path)])


func _run() -> void:
	for kind in ["staff", "manager"]:
		Global.promo_kind = kind
		var c: Node = SCENE.instantiate()
		_vp.add_child(c)
		var sub := c.get_node(^"sub") as Label
		while sub.visible_characters < maxi(sub.text.length() / 2, 1):
			await get_tree().process_frame
		await _shot("%s_1_typing" % kind)
		while not bool(c.get("typed_done")):
			await get_tree().process_frame
		await get_tree().create_timer(0.8).timeout
		await _shot("%s_2_done" % kind)
		c.queue_free()
		await get_tree().process_frame
	print("[pwalk] done")
	get_tree().quit(0)
