extends Node

## 楼层走一遍 —— **进游戏**逐间截图 + 数门按钮
##
##     Godot --path . art/script/promo/floor_walk.tscn -- \
##           res://floor_scene/f6/floor6.tscn user://f6shot lobby,corc,ceo
##
##     参数 1  楼层场景
##     参数 2  截图输出目录（user:// 下）
##     参数 3  走哪几间（逗号分隔）；不给就照 rooms() 的顺序全走一遍
##
## ## 为什么要有这个
##
## `qa_plan.py` 量的是**建模**（家具在不在墙里、挡不挡门），
## 它看不见"游戏里到底显示成什么样"：贴图导没导进来、朝向对不对、
## 门按钮画在哪、界面文字有没有超框。这几样只有真跑一遍才知道
## （memory/godot-verify-loop：headless 冒烟 + 带窗口截图取证的两级套路，
## 这是第二级）。
##
## ## 两个坑
##
## **1. 渲到 SubViewport，不要主窗口。** `--headless` 下 `get_viewport_rect()`
## 会退化成 64x64，截出来的图没法看；主窗口又是全屏、会抢用户的屏幕。
## SubViewport 钉死 2560x1600 = 项目基准分辨率，跟真机一致。
##
## **2. 每间屋都要把镜头拨回正中。** `enter()` 只换背景**不动相机** ——
## 上一间转到哪儿就带到下一间，截出来的不是"默认视野"而是"上一间的角度"。
## 2026-09-07 拿这个比对 6F 的朝向，前两轮全是错的，就栽在这儿。

var vp: SubViewport


func _ready() -> void:
	var a := OS.get_cmdline_user_args()
	if a.size() < 2:
		printerr("用法: <楼层场景> <输出目录> [房间,逗号分隔]")
		get_tree().quit(2)
		return
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)

	vp = SubViewport.new()
	vp.size = Vector2i(
		int(ProjectSettings.get_setting("display/window/size/viewport_width", 2560)),
		int(ProjectSettings.get_setting("display/window/size/viewport_height", 1600)))
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	# **`false` = 这个 SubViewport 接主窗口的事件。** 这里是故意的（要能
	# 手动点几下看效果），但要知道它意味着什么：主窗口小、场景渲在 2560x1600，
	# 项目的 stretch 是 canvas_items，引擎会**按倍数换算**把窗口坐标送进来 ——
	# 也就是在小窗里随手点一下，等于在满分辨率的界面上精准点中某颗按钮。
	# 2026-09-07 `os_walk.gd` 就是这么被点中了邮箱的「领取」、
	# 把用户存档里两封没领的赏金给领了。那边现在改成 `true`（谁都别想送进来）。
	# 这个探针只看图不改存档，留着 false 无所谓；**要是以后加了会写盘的场景，
	# 先把这一行改掉。**
	vp.handle_input_locally = false
	add_child(vp)

	var ps: PackedScene = load(a[0])
	if ps == null:
		printerr("载不进 ", a[0])
		get_tree().quit(3)
		return
	var sc: Node = ps.instantiate()
	vp.add_child(sc)
	await get_tree().process_frame
	await get_tree().process_frame
	await _run(sc, a[1], (a[2].split(",", false) if a.size() > 2
			else PackedStringArray()))


func _run(fl: Node, out_dir: String, only: PackedStringArray) -> void:
	if not fl.has_method("rooms") or not fl.has_method("enter"):
		printerr("[walk] ", fl.name, " 没有 rooms() / enter()，不是楼层场景")
		get_tree().quit(4)
		return
	var rm: Dictionary = fl.call("rooms")
	print("[walk] %s  房间 %d 间" % [fl.name, rm.size()])
	var ids: Array = (Array(only) if only.size() > 0 else rm.keys())
	DirAccess.make_dir_recursive_absolute(out_dir)

	# 相机节点各层叫法不一样（f2_player / f6_player ...），按类型找
	var cam: Node = null
	for c in fl.get_children():
		if c is Camera2D:
			cam = c
			break

	for rid in ids:
		if not rm.has(rid):
			print("[walk] !! 没有 %s 这间屋" % rid)
			continue
		fl.call("enter", rid)
		if cam != null and cam.has_method("look_at_yaw"):
			cam.call("look_at_yaw", 0.0, 0.0)      # 见文件头第 2 条
		for _i in 8:
			await get_tree().process_frame
		vp.get_texture().get_image().save_png(
				out_dir.path_join(str(rid) + ".png"))
		var doors := 0
		var hud := fl.get_node_or_null(^"hud/doors")
		if hud != null:
			for c in hud.get_children():
				# **BaseButton 不是 Button** —— 门按钮是 TextureButton，
				# 按 `is Button` 数出来永远是 0（2026-09-07 踩过）。
				if c is BaseButton and c.visible:
					doors += 1
		print("[walk] %-8s 门按钮 %d" % [rid, doors])
	print("[walk] 图 -> ", ProjectSettings.globalize_path(out_dir))
	get_tree().quit()
