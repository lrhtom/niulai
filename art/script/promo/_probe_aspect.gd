extends Node

## 【兼容性扫描用的临时副本，照 shot.gd 抄，只多了逻辑视口尺寸参数】宣传图截图器。**渲到 SubViewport 而不是主窗口**：
##   · 主窗口 640x400 小窗，不抢用户的屏幕（project.godot 里 mode=3 是全屏）
##   · SubViewport 钉死 2560x1600 = 项目基准分辨率，跟真机一致
##   · 场景里 get_viewport_rect() 拿到的是 SubViewport 尺寸，
##     不像 --headless 那样退化成 64x64
##
## 用法： Godot --path . _shot.tscn -- <场景> <输出png> [稳定帧] [poke] [pre]
##
## poke 语法（`|` 分步，按顺序执行）：
##   call:<节点路径>:<方法>[:<参数>]     参数自动定型 true/false->bool 数字->int 其余->String
##   set:<节点路径>:<属性>:<值>
##   set2:<节点路径>:<属性>:<x>:<y>      写 Vector2（set: 的 _val 只认标量）
##   signal:<节点路径>:<信号名>
##   mouse:<x>:<y>                        把鼠标挪到 SubViewport 里的这一点
##                                        （拍 hover 态用；见 _mouse() 的说明）
##   click:<x>:<y>                        在那一点按一下左键（拍点击特效用）
##   wait:<帧数>                          等动画走完
## pre 语法（`|` 分步），在**实例化之前**跑（有些场景 _ready 那一刻就要读）：
##   gset:<属性>:<值>       写 Global
##   loc:<en|zh_CN>         切界面语言
##
## `loc:` 走的是 `I18n._set_locale_internal(code, false)` 而**不是** `set_locale()`：
## 后者会把语言写进玩家的存档设置 —— 截一批英文图就把用户自己的游戏改成英文了。
## persist=false 只换这一个进程里的 locale，进程一退什么都没留下。
##
## 语言必须在**实例化之前**设：界面文字是各脚本 `_ready` 里按当前 locale 现填的
## （中英是配对档，字体和字号一起换，见 memory 的 ui-text-label-i18n）。
## 实例化之后再切，靠的是 `locale_changed` 信号，而那条路只有接了信号的节点会跟着变。

var vp: SubViewport

func _ready() -> void:
	var a: PackedStringArray = OS.get_cmdline_user_args()
	if a.size() < 2:
		printerr("用法: <场景> <输出> [帧数] [poke] [pre] [连拍]")
		get_tree().quit(2)
		return
	var scene_path: String = a[0]
	var out: String = a[1]
	var frames: int = int(a[2]) if a.size() > 2 else 60
	var poke: String = a[3] if a.size() > 3 else ""
	var pre: String = a[4] if a.size() > 4 else ""
	var burst: String = a[5] if a.size() > 5 else ""
	# "-" 占位 = 空（命令行里传空串不可靠）
	if poke == "-":
		poke = ""
	if pre == "-":
		pre = ""
	if burst == "-":
		burst = ""

	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)

	vp = SubViewport.new()
	# 兼容性扫描用：逻辑视口尺寸从参数 6/7 来（canvas_items + expand 下，
	# 1920x1080 的窗口给场景看到的是 2844x1600、3440x1440 是 3822x1600、4:3 是 2560x1920）
	vp.size = Vector2i(int(a[6]), int(a[7])) if a.size() > 7 else Vector2i(
		int(ProjectSettings.get_setting("display/window/size/viewport_width", 2560)),
		int(ProjectSettings.get_setting("display/window/size/viewport_height", 1600)))
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	vp.own_world_3d = true                      # start.tscn 是 3D，得有自己的世界
	vp.handle_input_locally = false
	add_child(vp)

	# **先写 Global 再实例化** —— 结算页之类的场景 _ready 那一刻就要读
	if pre != "":
		var g: Node = get_node_or_null(^"/root/Global")
		var i18n: Node = get_node_or_null(^"/root/I18n")
		for st: String in pre.split("|"):
			var kv: PackedStringArray = st.split(":")
			match kv[0]:
				"gset":
					if g == null:
						printerr("[pre] 没有 /root/Global，跳过 ", st)
						continue
					g.set(kv[1], _val(kv[2]))
					print("[pre] Global.%s = %s" % [kv[1], kv[2]])
				"loc":
					if i18n == null:
						printerr("[pre] 没有 /root/I18n，跳过 ", st)
						continue
					i18n.call("_set_locale_internal", kv[1], false)
					print("[pre] locale = %s" % kv[1])
				"pdata":
					# 改**内存里**的存档字段，用来拍"买了 / 没买"两种界面。
					# **直接写 `data` 字典、不调 set_v()** —— set_v 会立刻写盘，
					# 那就把截图用的假数据存进玩家真正的存档里了。
					var pd: Node = get_node_or_null(^"/root/PlayersData")
					if pd == null:
						printerr("[pre] 没有 /root/PlayersData，跳过 ", st)
						continue
					(pd.get("data") as Dictionary)[kv[1]] = _val(kv[2])
					print("[pre] PlayersData.data[%s] = %s" % [kv[1], kv[2]])
				_:
					printerr("[pre] 不认识: ", st)

	var ps: PackedScene = load(scene_path)
	if ps == null:
		printerr("加载不出来: ", scene_path)
		get_tree().quit(3)
		return
	var sc: Node = ps.instantiate()
	vp.add_child(sc)

	for i in frames:
		await get_tree().process_frame

	if poke != "":
		await _poke(sc, poke)

	if burst != "":
		get_tree().quit(await _burst(scene_path, out, burst))
		return

	await RenderingServer.frame_post_draw
	var img: Image = vp.get_texture().get_image()
	if img == null:
		printerr("拿不到画面")
		get_tree().quit(4)
		return
	var err: int = img.save_png(out)
	print("[shot] %s -> %s  %dx%d  err=%d"
			% [scene_path.get_file(), out.get_file(), img.get_width(), img.get_height(), err])
	get_tree().quit(0 if err == OK else 5)


## 连拍：`<张数>:<间隔帧>`，poke 走完之后连着存一串 PNG，
## 文件名是 `<out 去掉 .png>_000.png` 起。给 GIF 用。
##
## ## 为什么第一张就是 poke 结束的那一帧
##
## 做闪光灯那种 GIF 时，poke 的最后一步正是 `flash_light:fire`。所以第 0 张
## 是最亮的那一帧 —— 既是循环的起点，也是浏览器没在放动画时显示的那张静帧。
## 反过来（先黑几帧再闪）静帧就是一块黑，缩略图等于没有。
##
## ## 间隔帧不是"越密越好"
##
## GIF 每帧都是一整张调色板图，帧数直接乘进文件大小，而缩略图有体积上限。
## 引擎 60 fps，间隔 4 帧 = 15 fps —— 淡出这种连续变化 15 fps 够用，
## 再密只是让文件变大。**要更顺不如加张数、缩画幅**，别去减间隔。
func _burst(scene_path: String, out: String, spec: String) -> int:
	var kv: PackedStringArray = spec.split(":")
	var n: int = int(kv[0])
	var step: int = int(kv[1]) if kv.size() > 1 else 4
	if n <= 0:
		printerr("[burst] 张数要 > 0: ", spec)
		return 6
	var stem: String = out.trim_suffix(".png")
	for i in n:
		if i > 0:
			for _f in step:
				await get_tree().process_frame
		await RenderingServer.frame_post_draw
		var img: Image = vp.get_texture().get_image()
		if img == null:
			printerr("[burst] 第 %d 张拿不到画面" % i)
			return 4
		var err: int = img.save_png("%s_%03d.png" % [stem, i])
		if err != OK:
			printerr("[burst] 第 %d 张存不下来 err=%d" % [i, err])
			return 5
	print("[burst] %s -> %s_000..%03d.png  共 %d 张  间隔 %d 帧"
			% [scene_path.get_file(), stem.get_file(), n - 1, n, step])
	return 0


## 字符串定型。true/false -> bool，纯数字 -> int，其余原样当 String。
func _val(s: String) -> Variant:
	if s == "true":
		return true
	if s == "false":
		return false
	if s.is_valid_int():
		return int(s)
	if s.is_valid_float():
		return float(s)
	return s


## 截图前把场景戳到想要的状态。**每一步都先找节点、找不到就说一声**而不是硬崩 ——
## 场景改名时至少还能出一张默认状态的图，不至于整批断掉。
func _poke(sc: Node, poke: String) -> void:
	for step: String in poke.split("|"):
		var kv: PackedStringArray = step.split(":")
		if kv[0] == "wait":
			for i in int(kv[1]):
				await get_tree().process_frame
			continue
		if kv[0] == "mouse":
			_mouse(Vector2(float(kv[1]), float(kv[2])))
			continue
		if kv[0] == "click":
			_click(Vector2(float(kv[1]), float(kv[2])))
			continue
		var n: Node = sc.get_node_or_null(NodePath(kv[1])) if kv.size() > 1 else null
		if n == null:
			printerr("[poke] 找不到节点 %s（这一步跳过）" % (kv[1] if kv.size() > 1 else "?"))
			continue
		match kv[0]:
			"call":
				if not n.has_method(kv[2]):
					printerr("[poke] %s 没有方法 %s" % [kv[1], kv[2]])
					continue
				if kv.size() > 3:
					n.call(kv[2], _val(kv[3]))
				else:
					n.call(kv[2])
				print("[poke] %s.%s()" % [kv[1], kv[2]])
			"set":
				n.set(kv[2], _val(kv[3]))
				print("[poke] %s.%s = %s" % [kv[1], kv[2], kv[3]])
			"set2":
				# Vector2 属性。**不限 Node2D** —— CanvasLayer 上的脚本变量
				# （比如机器人视角的 look）也要能摆，那种拿 pos: 够不着。
				n.set(kv[2], Vector2(float(kv[3]), float(kv[4])))
				print("[poke] %s.%s = (%s, %s)" % [kv[1], kv[2], kv[3], kv[4]])
			"pos":
				# pos:<路径>:<x>:<y> —— Vector2 走不了 set:（_val 只认标量）
				(n as Node2D).position = Vector2(float(kv[2]), float(kv[3]))
				print("[poke] %s.position = (%s, %s)" % [kv[1], kv[2], kv[3]])
			"signal":
				n.emit_signal(kv[2])
				print("[poke] %s 发 %s" % [kv[1], kv[2]])
			_:
				printerr("[poke] 不认识: ", step)
		await get_tree().process_frame


## 把鼠标挪到 SubViewport 里的 (x, y)，好拍 hover 态。
##
## **不能用 `Input.warp_mouse()`** —— 那挪的是**真窗口**里的指针，而这个探针
## 的窗口只有 640x400、场景却渲在 2560x1600 的 SubViewport 里，两边坐标对不上
## （而且真去动用户的鼠标也不像话）。
##
## 走 `push_input` 直接往这个 SubViewport 里塞一个鼠标移动事件：
## 坐标就是 SubViewport 自己的像素，Control 的 `is_hovered()` /
## `get_local_mouse_position()` 立刻就对。
##
## `handle_input_locally` 建的时候是 false（事件交给父视口处理）——
## 要自己吃这一下就得先打开。只在用了 `mouse:` 的那一趟打开，
## 没用到的批次行为一点不变。
func _mouse(p: Vector2) -> void:
	if vp == null:
		return
	vp.handle_input_locally = true
	var e := InputEventMouseMotion.new()
	e.position = p
	e.global_position = p
	vp.push_input(e, true)
	print("[poke] mouse -> (%.0f, %.0f)" % [p.x, p.y])


## 在 (x, y) 按一下左键。先挪过去再按 —— 很多界面是靠 hover 状态决定
## 这一下点在谁身上的，不先挪的话按到的是上一个位置。
##
## 按下和抬起**都要发**：只发按下的话，按钮会停在 pressed 态，
## 拍出来的图上那颗键是按着的。
func _click(p: Vector2) -> void:
	if vp == null:
		return
	_mouse(p)
	for pressed in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.pressed = pressed
		e.position = p
		e.global_position = p
		vp.push_input(e, true)
	print("[poke] click -> (%.0f, %.0f)" % [p.x, p.y])
