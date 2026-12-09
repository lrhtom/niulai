extends Node

## 探针：值班台**左屏装备页**的竖向排版体检 —— 中英两门都量、都出图。
##
##     Godot --path . --windowed --resolution 640x400 --audio-driver Dummy \
##           res://art/script/promo/_probe_gear.tscn -- <出图目录>
##
## ## 为什么不用 shot.tscn 拍
##
## 办公室那一屏的取景是**跟着鼠标推**的（pan_feel），拍的时候鼠标在哪
## 全看运气 —— 同一条命令连拍两张，左屏可能在画面左边也可能在右边，
## 裁图裁不准。这里换个办法：自己起一个 2560x1600 的 SubViewport，
## 拍完**按节点的 global_transform 去裁**，取景漂到哪都无所谓。
##
## ## 量什么
##
## 版面写死在 main.tscn 的 offset 里（标签框 180 高），而行高是运行时
## 才知道的。2026-09-09 那次翻车就出在这条缝里：join 的分隔符在源码里
## 是**直接敲的换行**，文件存的是 CRLF，于是分隔符成了 CR + LF 两个断行符
## （Godot 的文本服务器两个都认），5 行变 9 行，文字长到电池键上去。
## 所以这里盯死三个数：**视觉行数**、`txt` 的最小高、以及它跟按钮顶边的关系。

const SCREEN := ^"background_front/left_screen_display"
const ROWS := 5                       # 四件装备 + 一行电池

var _bad := 0


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var out_dir: String = args[0] if args.size() > 0 else "user://"
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	for loc: String in ["en", "zh_CN"]:
		await _one(loc, out_dir)
	print("---- 结论：", "全部通过" if _bad == 0 else "%d 处不合格" % _bad)
	get_tree().quit(0 if _bad == 0 else 1)


func _one(loc: String, out_dir: String) -> void:
	I18n.call("_set_locale_internal", loc, false)
	var vp := SubViewport.new()
	vp.size = Vector2i(
		int(ProjectSettings.get_setting("display/window/size/viewport_width", 2560)),
		int(ProjectSettings.get_setting("display/window/size/viewport_height", 1600)))
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	vp.own_world_3d = true
	vp.handle_input_locally = false
	add_child(vp)
	var sc: Node = load("res://main.tscn").instantiate()
	vp.add_child(sc)
	for i in 40:
		await get_tree().process_frame
	var s: Node2D = sc.get_node(SCREEN)
	s.call("show_page", 1)                     # 1 = Page.GEAR
	for i in 10:
		await get_tree().process_frame

	var txt: Label = s.get_node("gear_display/txt")
	var btn: Button = s.get_node("gear_display/use_batt")
	var f: Font = txt.get_theme_font("font")
	var fs: int = txt.get_theme_font_size("font_size")
	# 标签和按钮同属 gear_display，直接比 gear_display 里的坐标就行。
	var txt_bot: float = txt.position.y + txt.get_combined_minimum_size().y
	var btn_top: float = btn.position.y
	print("---- ", loc, "  ", f.resource_path.get_file(), "@", fs,
			"  行距 ", txt.get_theme_constant("line_spacing"))
	print("   视觉行数 ", txt.get_line_count(), "（应为 ", ROWS, "）",
			"  行高 ", txt.get_line_height())
	print("   文字最小高 ", txt.get_combined_minimum_size().y,
			"  框高 ", txt.size.y, "  文字底 ", txt_bot, "  按钮顶 ", btn_top)
	if txt.get_line_count() != ROWS:
		_bad += 1
		printerr("   ✗ 行数不对：多出来的多半是字符串里混进了 CR")
	if txt_bot > btn_top:
		_bad += 1
		printerr("   ✗ 文字压到电池键上，超出 %.0f px" % (txt_bot - btn_top))

	await RenderingServer.frame_post_draw
	var img: Image = vp.get_texture().get_image()
	# **按节点自己的变换裁**：sub_screen.png 是 520x283、居中，
	# 取景漂到哪，这个矩形都跟着走。
	# **要带 canvas 的那个**：场景里有 Camera2D，`get_global_transform()`
	# 拿到的是画布坐标，跟出图的像素坐标差一整个相机变换。
	var xf := s.get_global_transform_with_canvas()
	var half := Vector2(520.0, 283.0) * xf.get_scale() * 0.5
	var c := xf.origin
	var r := Rect2i(Vector2i(c - half) - Vector2i(6, 6),
			Vector2i(half * 2.0) + Vector2i(12, 12))
	r = r.intersection(Rect2i(Vector2i.ZERO, img.get_size()))
	var crop := img.get_region(r)
	crop.resize(crop.get_width() * 2, crop.get_height() * 2,
			Image.INTERPOLATE_NEAREST)
	DirAccess.make_dir_recursive_absolute(out_dir)
	var p := "%s/gear_%s.png" % [out_dir.rstrip("/"), loc]
	crop.save_png(p)
	print("   -> ", p, "  ", crop.get_size())
	sc.queue_free()
	vp.queue_free()
	await get_tree().process_frame
