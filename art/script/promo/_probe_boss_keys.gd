extends Node

## 探针：agent boss 战监控上的**键盘**和**点地图头像**
##
##     python art/script/run_isolated.py res://art/script/promo/_probe_boss_keys.tscn --headless -- en
##     python art/script/run_isolated.py res://art/script/promo/_probe_boss_keys.tscn --headless -- zh_CN
##
## 用户令 2026-09-11（一串，逐句）：
##     「入侵按钮可以使用空格 并且攻击agent按钮也可以使用空格」
##     「点击w可以去守中间」
##     「并且可以直接点击监控地图里面玩偶的图标…控制」「不是拖动是点击」「监控地图 不是监控」
##     「并且相关按钮上面要显示可以这么做」
##     「修复也可以使用空格 说明即可」
##
## **键走 `root.push_input()`、鼠标也走 `push_input()`**（经过 _input -> 界面 -> unhandled 那条真路），
## 不直接调 `_on_cmd` / `_on_icon` —— 要查的恰恰是「按下去 / 点下去有没有到那儿」。
## 点头像还先查一次「鼠标底下是谁」（`gui_get_hovered_control`）：透明按钮要压在机位按钮上面。
##
## 只在单独的 user 目录里跑（boss 战不写盘，但切语言用的是不落盘那条，还是隔离着稳）。

const GUARD := "niulai_probe"
const BOSS := "res://floor_scene/boss/agent_boss.tscn"
const W := preload("res://code/boss/boss_world.gd")
const TIMEOUT_MS := 180000

var _ok := 0
var _bad := 0
var _t0 := 0
var _loc := "en"
var sc: Node
var mon: Node
var T := {}                          ## Task 名 -> 数（从脚本里读，不抄）
var _gt := 0.0                       ## 游戏时间（逐帧累加 delta）


func _ready() -> void:
	var dir := OS.get_user_data_dir().replace("\\", "/")
	if not dir.contains("/" + GUARD + "/"):
		printerr("[keys] 拒绝跑：user 目录是 %s。走 art/script/run_isolated.py" % dir)
		get_tree().quit(2)
		return
	var a := OS.get_cmdline_user_args()
	if a.size() > 0:
		_loc = a[0]
	_t0 = Time.get_ticks_msec()
	I18n.call("_set_locale_internal", _loc, false)
	_run()


func _process(d: float) -> void:
	_gt += d
	if _t0 > 0 and Time.get_ticks_msec() - _t0 > TIMEOUT_MS:
		print("[keys] TIMEOUT")
		get_tree().quit(3)


func _check(label: String, cond: bool, extra := "") -> void:
	if cond:
		_ok += 1
		print("[keys] 对    ", label)
	else:
		_bad += 1
		print("[keys] 错!   ", label, ("   <- " + extra) if extra != "" else "")


func _run() -> void:
	sc = (load(BOSS) as PackedScene).instantiate()
	sc.set("world_seed", 25)
	add_child(sc)
	T = (sc.get_script() as Script).get_script_constant_map()["Task"]
	await get_tree().process_frame
	for i in 6:
		_toy(i)["side"] = 2
		_toy(i)["task"] = 0
	for k in ["infect_t", "shield_t", "break_t", "switch_t"]:
		sc.set(k, 1e9)
	sc.set("hour_sec", 1e6)
	# 开场那层白是吃鼠标的：等它整层收掉再点
	while sc.get_node_or_null("open_flash") != null:
		await get_tree().process_frame
	mon = sc.get("monitor")
	mon.call("flip", true)
	await _real_wait(0.7)
	_check("监控举起来了", bool(mon.call("is_up")))

	var rooms: Array = sc.call("active_rooms")
	var boss_room := int(sc.get("boss_room"))
	var R: Array[int] = []
	for n in rooms:
		if int(n) != boss_room:
			R.append(int(n))
	var hack_b: Button = mon.get("_hack_btn")
	var cmd: Dictionary = mon.get("_cmd_btns")
	var rep_b: Button = mon.get("_repair_btn")
	var echo_b: Button = mon.get("_echo_btn")
	var space_name := "[SPACE]" if _loc == "en" else "[空格]"

	# ================================================ 1. 键上写着键名
	print("[keys] ---- 键上写着键名（%s）" % _loc)
	_check("入侵键写着 %s（%s）" % [space_name, tr("BOSS_HACK")], tr("BOSS_HACK").contains(space_name))
	_check("进攻 agent 写着 %s（%s）" % [space_name, (cmd["attack"] as Button).text],
			(cmd["attack"] as Button).text.contains(space_name))
	_check("堵走廊写着 [W]（%s）" % (cmd["M"] as Button).text, (cmd["M"] as Button).text.contains("[W]"))
	_check("修复写着 %s（%s）" % [space_name, rep_b.text], rep_b.text.contains(space_name))
	_check("云雀照旧写着 [S]（%s）" % echo_b.text, echo_b.text.contains("[S]"))
	_check("另外三颗命令没加键名（没有快捷键就不写）", not (cmd["move"] as Button).text.contains("[")
			and not (cmd["L"] as Button).text.contains("[") and not (cmd["R"] as Button).text.contains("["))
	var bars_ok := (mon.get("_bar_raise") as BaseButton).focus_mode == Control.FOCUS_NONE \
			and (mon.get("_bar_lower") as BaseButton).focus_mode == Control.FOCUS_NONE
	_check("举 / 放那两条不拿键盘焦点（拿了空格就被它吃掉）", bars_ok)

	# ================================================ 2. 空格 = 入侵
	print("[keys] ---- 空格：入侵")
	var ag := _toy(3)
	ag["side"] = 0
	ag["task"] = T["RETREAT"]
	ag["stun"] = 1e9
	ag["node"] = R[0]
	await _view_and_lock(R[0], 3)
	_check("准星咬着 agent 那只、入侵键亮着", int(mon.get("_lock")) == 3 and hack_b.visible)
	await _key(KEY_SPACE, true, true)            # 按住不放的连发：不算
	_check("连发（echo）不算", int(sc.get("hacking")) == -1)
	await _tap(KEY_SPACE)
	_check("按空格 = 入侵（hacking %d）" % int(sc.get("hacking")), int(sc.get("hacking")) == 3)
	await _tap(KEY_SPACE)
	_check("入侵中再按不会重来（hack_t 没清零）", int(sc.get("hacking")) == 3 and float(sc.get("hack_t")) > 0.0)
	sc.call("_cancel_hack")
	var nt := _toy(4)
	nt["node"] = R[0]
	await _view_and_lock(R[0], 4)
	await _tap(KEY_SPACE)
	_check("中立的按空格当场到手", int(nt["side"]) == 1)
	nt["side"] = 2
	nt["task"] = 0

	# ================================================ 2b. 核心那间抢不到（用户令「设定玩家无法在boss所在地控制玩偶」）
	print("[keys] ---- 核心那间不能入侵")
	nt["side"] = 2
	nt["task"] = 0
	nt["node"] = boss_room
	await _view_and_lock(boss_room, 4)
	_check("核心那间里的玩偶：can_hack 是假的、入侵键不出", not bool(sc.call("can_hack", 4)) and not hack_b.visible)
	await _tap(KEY_SPACE)
	_check("在核心那间按空格：什么都没发生（还是中立、没在入侵）",
			int(nt["side"]) == 2 and int(sc.get("hacking")) == -1)
	nt["node"] = R[0]
	await _view_and_lock(R[0], 4)
	_check("挪出核心那间就又能入侵了", bool(sc.call("can_hack", 4)) and hack_b.visible)
	await _tap(KEY_SPACE)
	_check("按空格到手", int(nt["side"]) == 1)
	nt["side"] = 2
	nt["task"] = 0

	# ================================================ 3. 空格 = 进攻 agent，W = 堵走廊
	print("[keys] ---- 空格：进攻 agent / W：堵走廊")
	var mine := _toy(1)
	mine["side"] = 1
	mine["task"] = 0
	mine["node"] = R[1]
	await _view_and_lock(R[1], 1)
	_check("咬着你的：命令那排在、入侵键不在", (mon.get("_cmd") as Control).visible and not hack_b.visible)
	var row: Control = mon.get("_cmd")
	var map_x := float((mon.get_script() as Script).get_script_constant_map()["MAP_RECT"].position.x)
	_check("命令那一排整排放得下（%.0f..%.0f，画面那半边到 %.0f）" % [row.position.x, row.position.x + row.size.x, map_x - 24.0],
			row.position.x >= 23.5 and row.position.x + row.size.x <= map_x - 23.5)
	for k in cmd:
		var b: Button = cmd[k]
		var f := b.get_theme_font(&"font")
		var fw := f.get_string_size(b.text, HORIZONTAL_ALIGNMENT_LEFT, -1, b.get_theme_font_size(&"font_size")).x
		_check("「%s」字没冲出键（字 %.0f / 键 %.0f）" % [b.text, fw, b.size.x], fw <= b.size.x - 8.0)
	await _tap(KEY_W)
	_check("按 W = 堵走廊（task %d target %d）" % [int(mine["task"]), int(mine["target"])],
			int(mine["task"]) == int(T["DEPLOY"]) and int(mine["target"]) == W.AP_M)
	mine["task"] = 0
	mine["path"] = []
	await _tap(KEY_SPACE)
	_check("按空格 = 进攻 agent（task %d）" % int(mine["task"]), int(mine["task"]) == int(T["ATTACK"]))
	mine["task"] = 0
	mine["path"] = []
	# 走廊已经有人堵：那颗是灰的，W 什么都不做
	var wall := _toy(5)
	wall["side"] = 2
	wall["task"] = T["BLOCK"]
	wall["node"] = W.AP_M
	await get_tree().process_frame
	await get_tree().process_frame
	_check("走廊有人堵着：堵走廊那颗灰了", (cmd["M"] as Button).disabled)
	await _tap(KEY_W)
	_check("灰着按 W 什么都不做", int(mine["task"]) == 0)

	# ================================================ 3b. 狂按（用户报的 bug「高频点击空格会导致无法进攻」）
	# 原来每按一下都重排路、把走了一半的那一步清零：0.5 秒一间，按得比这快就永远迈不出去
	print("[keys] ---- 狂按空格 / W 照样走得动")
	wall["node"] = W.AP_L                    # 走廊让出来，W 才点得动
	var far_r := -1
	var far_len := 0
	for n in R:
		var l := (W.path(n, boss_room, false, int(sc.get("shard"))) as Array).size()
		if l > far_len:
			far_len = l
			far_r = n
	mine["node"] = far_r
	mine["task"] = 0
	mine["path"] = []
	await _view_and_lock(far_r, 1)
	# 按**游戏时间**狂按 1.2 秒（够走两间）：headless 下一帧只有几毫秒，按下数算时间会差好几倍
	var gt0 := _gt
	var taps := 0
	while _gt - gt0 < 1.2:
		await _tap(KEY_SPACE)
		taps += 1
	_check("狂按空格 1.2 秒（%d 下）：它照样走出去了（%d -> %d，离核心 %d 步）" % [taps, far_r, int(mine["node"]), far_len - 1],
			int(mine["node"]) != far_r and int(mine["task"]) == int(T["ATTACK"]))
	mine["node"] = far_r
	mine["task"] = 0
	mine["path"] = []
	await _view_and_lock(far_r, 1)
	gt0 = _gt
	while _gt - gt0 < 1.2:
		await _tap(KEY_W)
	_check("狂按 W 1.2 秒：它照样往走廊走（%d -> %d）" % [far_r, int(mine["node"])],
			int(mine["node"]) != far_r and int(mine["task"]) == int(T["DEPLOY"]))
	# 已经在核心那间打着：狂按空格不能把「正在打」和「打多久必被策反」清零
	mine["node"] = boss_room
	mine["task"] = 0
	mine["path"] = []
	await _view_and_lock(boss_room, 1)
	await _tap(KEY_SPACE)
	var e0 := float(mine["expo"])
	var h0 := float(sc.get("hour_t")) + float(sc.get("hour")) * float(sc.get("hour_sec"))
	gt0 = _gt
	while _gt - gt0 < 0.8:
		await _tap(KEY_SPACE)
	var dt_m := _gt - gt0
	var h1 := float(sc.get("hour_t")) + float(sc.get("hour")) * float(sc.get("hour_sec"))
	# 一只在打 = 钟每秒多走 ATTACK_TIME（5）秒；策反计时每秒 +1。清零过一次就差一大截
	_check("在核心狂按空格 %.2f 秒：钟照走（+%.2f 秒）、策反计时一路涨（%.2f -> %.2f）没被清零" % [dt_m, h1 - h0, e0, float(mine["expo"])],
			h1 - h0 > 5.0 * dt_m * 0.8 and float(mine["expo"]) - e0 > dt_m * 0.8)
	mine["node"] = R[1]
	mine["task"] = 0
	mine["path"] = []
	mine["expo"] = 0.0
	wall["node"] = W.AP_M
	await _view_and_lock(R[1], 1)            # 下面修复那段翻的是 R[1] 那台

	# ================================================ 4. 空格 = 修复
	print("[keys] ---- 空格：修复")
	(sc.get("broken") as Dictionary)[R[1]] = true
	await get_tree().process_frame
	await get_tree().process_frame
	_check("这一台坏了：修复键亮着、准星咬不上", rep_b.visible and int(mon.get("_lock")) == -1)
	await _tap(KEY_SPACE)
	_check("按空格 = 修复（这一台好了）", not bool(sc.call("is_broken", R[1])))
	_check("修的那一下没顺手进攻（task 还是 %d）" % int(mine["task"]), int(mine["task"]) == 0)

	# ================================================ 5. 封着 / 放下 / 局外
	print("[keys] ---- 封着、放下监控的时候不算")
	await _view_and_lock(R[1], 1)
	sc.set("hour", 3)                        # 3 点那一档要按 3 下，按一下还封着
	sc.set("shield_t", 0.0)
	await get_tree().process_frame
	await get_tree().process_frame
	_check("封上了（要按 %d 下）" % int(sc.get("shield_need_n")), bool(sc.get("shielded")) and int(sc.get("shield_need_n")) == 3)
	await _tap(KEY_SPACE)
	_check("封着：空格归屏蔽（按了 %d 下）、没去进攻" % int(sc.get("shield_hits")),
			int(sc.get("shield_hits")) == 1 and bool(sc.get("shielded")) and int(mine["task"]) == 0)
	await _tap(KEY_SPACE)
	await _tap(KEY_SPACE)
	_check("解开了，解开那最后一下也没顺手进攻", not bool(sc.get("shielded")) and int(mine["task"]) == 0)
	sc.set("hour", 0)
	sc.set("shield_t", 1e9)
	await _real_wait(0.3)
	mon.call("flip", false)
	await _real_wait(0.5)
	await _tap(KEY_SPACE)
	await _tap(KEY_W)
	_check("放下监控：空格 / W 都不算", int(mine["task"]) == 0)
	mon.call("flip", true)
	await _real_wait(0.7)

	# ================================================ 6. 点地图上的头像
	print("[keys] ---- 点地图上的头像")
	# 两只你的挤在同一间：点**离鼠标远**的那只（屏幕左边那个位子），按远近挑的话会挑错
	var other := _toy(2)
	other["side"] = 1
	other["task"] = 0
	other["node"] = R[2]
	mine["node"] = R[2]
	# **把别的都挪走**：开局六只站哪是每局随机的（`_init_world` 里 rng.randomize()），
	# 不挪的话 R[2] 里可能混进一只休眠的 —— 它没有头像（地图上只画你派出去的），
	# 按"第 0 个位子"挑就挑到它身上了（2026-09-11 英文那一遍就是这么假失败的）
	for i in [0, 3, 4]:
		_toy(i)["node"] = R[0]
	wall["node"] = W.AP_L                    # 墙挪到左门：口子上的头像不给点
	mon.call("set_view", R[0])
	await get_tree().process_frame
	await get_tree().process_frame
	var ib: Array = mon.get("_icon_btns")
	var icons: Array = mon.call("_map_icons")
	var far := -1
	var here: Array = sc.call("toys_at", R[2])
	far = int(here[0])                       # 第 0 个位子 = 最左边
	var near_i := int(here[here.size() - 1])
	_check("两只都在 %d 号屋（位子 %s）" % [R[2], str(here)], here.size() >= 2 and far != near_i)
	var fb: Button = ib[far]
	_check("它的头像上有一颗透明按钮", fb.visible)
	var drawn := Rect2()
	for e in icons:
		if int(e[0]) == far:
			drawn = e[3]
	var btn_r := Rect2(fb.position, fb.size)
	_check("按钮就盖在画出来的那个头像上（%s ⊂ %s）" % [drawn, btn_r], drawn.size.x > 0.0 and btn_r.encloses(drawn))
	_check("口子上的墙（左门）没有按钮", not (ib[5] as Button).visible)
	var p := fb.get_global_transform_with_canvas() * (fb.size * 0.5)
	await _move_to(p)
	var hov := get_viewport().gui_get_hovered_control()
	_check("鼠标底下是头像按钮、不是机位按钮（%s）" % (hov.name if hov != null else "没有"), hov == fb)
	_check("悬停：亮起来（_hover_icon %d）、手形指针" % int(mon.get("_hover_icon")),
			int(mon.get("_hover_icon")) == far and fb.mouse_default_cursor_shape == Control.CURSOR_POINTING_HAND)
	await _click(p)
	await get_tree().process_frame
	_check("点了：翻到 %d 号屋（现在 %d）" % [R[2], int(mon.call("view_node"))], int(mon.call("view_node")) == R[2])
	_check("准星咬的是点的那只（%d，不是离鼠标近的 %d）：现在 %d" % [far, near_i, int(mon.get("_lock"))],
			int(mon.get("_lock")) == far)
	_check("出来的是它的命令那排", (mon.get("_cmd") as Control).visible)
	await _tap(KEY_SPACE)
	_check("点完头像按空格 = 让它进攻 agent", int(_toy(far)["task"]) == int(T["ATTACK"]))
	_toy(far)["task"] = 0
	_toy(far)["path"] = []

	# 挑「移动到」哪间的时候点头像 = 点那间屋
	var nr := _toy(near_i)
	nr["node"] = R[3]
	await get_tree().process_frame
	await get_tree().process_frame
	(mon.get("_cmd_btns")["move"] as Button).emit_signal("pressed")
	_check("按了「移动到」，在挑屋", bool(mon.get("_pick_move")))
	var nb: Button = ib[near_i]
	await _click(nb.get_global_transform_with_canvas() * (nb.size * 0.5))
	_check("挑屋的时候点头像 = 往它那间走（task %d target %d）" % [int(_toy(far)["task"]), int(_toy(far)["target"])],
			int(_toy(far)["task"]) == int(T["MOVE"]) and int(_toy(far)["target"]) == R[3])
	_check("而且没翻机位、没换咬的那只", int(mon.call("view_node")) == R[2] and int(mon.get("_lock")) == far)
	_toy(far)["task"] = 0
	_toy(far)["path"] = []

	# 那一台坏着：点头像 = 翻过去、无信号、咬不上；空格修好那一刻咬上点的那只
	(sc.get("broken") as Dictionary)[R[3]] = true
	await get_tree().process_frame
	await _click(nb.get_global_transform_with_canvas() * (nb.size * 0.5))
	await get_tree().process_frame
	_check("[假设] 坏着的那台：翻过去了、咬不上", int(mon.call("view_node")) == R[3] and int(mon.get("_lock")) == -1
			and rep_b.visible)
	await _tap(KEY_SPACE)
	await get_tree().process_frame
	await get_tree().process_frame
	_check("空格修好那一刻咬上点的那只（%d）" % int(mon.get("_lock")), int(mon.get("_lock")) == near_i)

	print("[keys] === %d 通过 / %d 失败 ===" % [_ok, _bad])
	get_tree().quit(0 if _bad == 0 else 1)


func _toy(i: int) -> Dictionary:
	return (sc.get("toys") as Array)[i]


## 翻到 n 号屋，把准星钉在 i 身上。**先放掉原来咬着的**：同一台里 set_view 直接返回、不清准星，
## 而准星「还咬着的那只还在就不换」—— 不放的话空格还是冲着原来那只去
func _view_and_lock(n: int, i: int) -> void:
	mon.call("set_view", n)
	mon.set("_lock", -1)
	mon.set("_icon_pick", i)
	for k in 4:
		await get_tree().process_frame


func _key(code: Key, down: bool, echo := false) -> void:
	var e := InputEventKey.new()
	e.keycode = code
	e.physical_keycode = code
	e.pressed = down
	e.echo = echo
	get_tree().root.push_input(e)
	await get_tree().process_frame


func _tap(code: Key) -> void:
	await _key(code, true)
	await _key(code, false)


func _move_to(p: Vector2) -> void:
	var mm := InputEventMouseMotion.new()
	mm.position = p
	mm.global_position = p
	get_tree().root.push_input(mm, true)
	await get_tree().process_frame
	await get_tree().process_frame


func _click(p: Vector2) -> void:
	await _move_to(p)
	for down in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.pressed = down
		e.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
		e.position = p
		e.global_position = p
		get_tree().root.push_input(e, true)
		await get_tree().process_frame


func _real_wait(sec: float) -> void:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < int(sec * 1000.0):
		await get_tree().process_frame
