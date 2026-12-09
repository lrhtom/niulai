extends Node2D
## 4F 补给按钮的**截图**探针（带窗口跑；数值和逻辑在 check_f4.gd 里查）。
##
##     Godot --path <项目> --resolution 1280x800 --position 0,0 --audio-driver Dummy \
##           art/script/promo/_probe_f4_fill.tscn
##
## 氧气室 / 充电室各拍「刚进门」「鼠标压上去」两张，中英各一遍，落在 user://f4fill/。
## 先闪一下闪光灯，让按钮底下那台设备看得见（这一层平时是黑的）。
## 同时量一件图上看得出、代码里容易漏的事：**按钮上的字没超框**。
##
## **跑的时候别碰鼠标**：这个探针用 Input.warp_mouse 挪的是真的系统光标，
## 你一动，「压上去在补」那几条就会挂（逻辑本身在 check_f4.gd 里用合成事件查，那边不受影响）。

const F4 := "res://floor_scene/f4/floor4.tscn"

var _ok := 0
var _bad := 0


func _ready() -> void:
	if name != "runner":
		var r := Node2D.new()
		r.name = "runner"
		r.set_script(get_script())
		get_tree().root.add_child.call_deferred(r)
		get_tree().create_timer(90.0).timeout.connect(func() -> void:
			get_tree().quit(2))
		return
	_run()


func _check(what: String, cond: bool, extra := "") -> void:
	if cond:
		_ok += 1
		print("  ok   %-36s %s" % [what, extra])
	else:
		_bad += 1
		print("  错!  %-36s %s" % [what, extra])


func _shot(nm: String) -> void:
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("user://f4fill"))
	var p := "user://f4fill/%s.png" % nm
	get_viewport().get_texture().get_image().save_png(p)
	print("  [shot] %s" % ProjectSettings.globalize_path(p))


func _run() -> void:
	var was := TranslationServer.get_locale()
	get_tree().change_scene_to_file(F4)
	await get_tree().create_timer(1.5).timeout
	var f := get_tree().current_scene
	# 氧气别在拍的时候见底
	f.set("o2", 0.35)
	f.set("power", 0.35)
	var fb := f.get_node(^"hud/fill")
	var btn := fb.get_node(^"fill_btn") as Button
	var fl := f.get_node_or_null(^"flash_light")
	for loc in ["zh_CN", "en"]:
		# **不落盘**：I18n.set_locale() 会写 settings.cfg（_probe_textfit 就这么把
		# 用户的语言改成过中文）。走内部那条 persist=false 的路，信号照发、文件不动
		I18n.call("_set_locale_internal", loc, false)
		for rid in ["air", "ste"]:
			f.call("enter", rid)
			f.set("o2", 0.35)
			f.set("power", 0.35)
			await get_tree().process_frame
			# 相机对准那台设备、冻住（不然鼠标一靠边它就转走，截出来设备不在画里）
			var cam := f.get_node(^"f4_player") as Camera2D
			cam.set_process(false)
			var bg := f.get_node(^"bg") as Sprite2D
			var fill: Dictionary = (f.call("info", rid) as Dictionary)["fill"]
			var pano := bg.texture.get_size()
			var world: Vector2 = bg.get_global_transform() * (
					Vector2(float(fill["px"]), float(fill["py"])) - pano * 0.5)
			cam.position = Vector2(world.x, cam.position.y)
			cam.force_update_scroll()
			var k := Vector2(get_window().size) / get_viewport().get_visible_rect().size
			# 鼠标先停在画面上半截正中（不靠边、不碰底边那条举平板的横条）
			Input.warp_mouse(Vector2(get_window().size) * Vector2(0.5, 0.18))
			await get_tree().create_timer(1.15).timeout     # 闪光灯冷却 1 秒
			if fl != null:
				fl.call("fire")
			await get_tree().create_timer(0.08).timeout
			await _shot("%s_%s_0_idle" % [loc, rid])
			# 字没超框：字宽 <= 按钮宽 - 左右内边距
			var font := btn.get_theme_font("font")
			var fs := btn.get_theme_font_size("font_size")
			var tw := font.get_string_size(btn.text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
			_check("%s %s 按钮字没超框" % [loc, rid], tw <= btn.size.x - 30.0,
					"%s  %.0f / %.0f" % [btn.text, tw, btn.size.x])
			_check("%s %s 按钮在画面里" % [loc, rid],
					get_viewport().get_visible_rect().encloses(btn.get_global_rect()),
					str(btn.get_global_rect()))
			# 鼠标压上去
			Input.warp_mouse(btn.get_global_rect().get_center() * k)
			await get_tree().create_timer(1.15).timeout
			if fl != null:
				fl.call("fire")
			await get_tree().create_timer(0.08).timeout
			# 窗口没拿到焦点（被别的窗口压着）的话，warp 挪的是系统光标，
			# Godot 收不到那次移动 —— 这时候判「在不在补」没有意义，跳过（逻辑在 check_f4 里查）
			if get_window().has_focus():
				_check("%s %s 压上去在补" % [loc, rid], bool(fb.get("filling")))
			else:
				print("  跳过 %s %s 压上去在补（窗口没拿到焦点，鼠标不归它管）" % [loc, rid])
			await _shot("%s_%s_1_hover" % [loc, rid])
			cam.set_process(true)
	# ---- 平板帮助页：补给那句改长了（「鼠标放到设备上那颗按钮上」），那一页的字是
	# 画在屏上的、不是 Label，量宽探针量不到 —— 中英各拍一张看有没有冲出屏幕
	var tb := f.get_node(^"hud_top/tablet")
	for loc in ["zh_CN", "en"]:
		I18n.call("_set_locale_internal", loc, false)
		Input.warp_mouse(Vector2(get_window().size) * Vector2(0.5, 0.18))
		tb.call("raise")
		await get_tree().create_timer(0.6).timeout
		tb.call("_pick", 0)
		await get_tree().create_timer(0.2).timeout
		await _shot("%s_tablet_help" % loc)
		_check("%s 平板只剩 3 个 tab" % loc, (tb.get("_tabs") as Array).size() == 3)
		tb.call("lower")
		await get_tree().create_timer(0.5).timeout
	I18n.call("_set_locale_internal", was, false)
	print("[f4fill] === %d 通过 / %d 失败 ===" % [_ok, _bad])
	get_tree().quit(0 if _bad == 0 else 1)
