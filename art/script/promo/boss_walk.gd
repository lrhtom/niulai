extends Node

## 截图探针：agent boss 战每一屏长什么样 —— **要带窗口跑**（headless 是 dummy 渲染器，截出来全黑）
##
##     python art/script/run_isolated.py res://art/script/promo/boss_walk.tscn [-- zh_CN|en]
##
## 图落在 user://boss_walk_<locale>/（run_isolated 换了 APPDATA，在 %APPDATA%/niulai_probe/... 底下）。
## 整个场景渲进一个 2560x1600 的 SubViewport；`handle_input_locally = true`，主窗口的点击进不来
## （memory/probe-viewport-eats-clicks）。状态全靠直接改 `fight` 上的字段推，不模拟鼠标。

const W := preload("res://code/boss/boss_world.gd")
const FAIL := preload("res://code/boss/boss_fail.gd")
const GUARD := "niulai_probe"

var _vp: SubViewport
var _loc := "zh_CN"
var _out := ""
var _ms0 := 0


func _ready() -> void:
	var dir := OS.get_user_data_dir().replace("\\", "/")
	if not dir.contains("/" + GUARD + "/"):
		printerr("[walk] 拒绝跑：user 目录是 %s。走 art/script/run_isolated.py" % dir)
		get_tree().quit(2)
		return
	var a := OS.get_cmdline_user_args()
	if a.size() > 0:
		_loc = a[0]
	_out = "user://boss_walk_%s" % _loc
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
	if Time.get_ticks_msec() - _ms0 > 240_000:
		printerr("[walk] 超时")
		get_tree().quit(2)


func _wait(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _shot(nm: String) -> void:
	await RenderingServer.frame_post_draw
	var img := _vp.get_texture().get_image()
	var path := "%s/%s.png" % [_out, nm]
	img.save_png(path)
	print("[walk] %s  %s" % [nm, ProjectSettings.globalize_path(path)])


func _toy(f: Node, i: int) -> Dictionary:
	return (f.get("toys") as Array)[i]


func _run() -> void:
	var f: Node = (load("res://floor_scene/boss/agent_boss.tscn") as PackedScene).instantiate()
	f.set("world_seed", 20260911)            # 地图固定，每次拍出来一样
	_vp.add_child(f)
	# 把六只都钉住（休眠），免得拍到一半有人摸到门口把局结束了
	for i in 6:
		_toy(f, i)["side"] = 2
		_toy(f, i)["task"] = 0
	f.set("infect_t", 1e9)
	f.set("shield_t", 1e9)                   # 数码屏蔽等拍到那一张再手动封
	f.set("break_t", 1e9)                    # 摄像头也不自己坏，拍到那一张再手动弄坏
	f.set("switch_t", 1e9)                   # 也不自己换图（换图会让你手里的玩偶脱手）
	# 开场一下白 + 雷（用户令 2026-09-11）：拍满白那一下和淡到一半，再等白整层收掉
	await _wait(2)
	await _shot("00a_open_white")
	await _wait(int(ceil((float(f.get("OPEN_HOLD")) + float(f.get("OPEN_FADE")) * 0.5) * 60.0)))
	await _shot("00b_open_fading")
	for i in 240:
		if f.get_node_or_null("open_flash") == null:
			break
		await get_tree().process_frame
	await _wait(4)
	await _shot("00_office")

	# 左门关、狼在右门敲、牛来妈堵着走廊
	f.call("toggle_door", W.AP_L)
	var wolf := _toy(f, 2)
	wolf["side"] = 0
	wolf["node"] = W.AP_R
	wolf["task"] = 2
	wolf["knock_t"] = 1.2
	var mama := _toy(f, 3)
	mama["side"] = 2
	mama["node"] = W.AP_M
	mama["task"] = 7
	await _wait(8)
	await _shot("01_office_busy")
	# 收拾：狼回屋、门开
	wolf["side"] = 2
	wolf["task"] = 0
	wolf["node"] = W.nid(0, 2)
	f.call("toggle_door", W.AP_L)

	# 举起监控，翻到核心那间（那间开局就有一只休眠的）
	var mon: Node = f.get("monitor")
	mon.call("flip", true)
	await _wait(40)
	var br := int(f.get("boss_room"))
	var toy_here := _toy(f, 4)
	toy_here["node"] = br
	toy_here["side"] = 0
	toy_here["task"] = 0
	(f.get("broken") as Dictionary).clear()
	mon.call("set_view", br)
	await _wait(30)
	await _shot("02_monitor_boss_room")      # 核心那间：站着一只也**没有入侵键**（用户令「无法在boss所在地控制玩偶」）

	# 挪出核心那间才入侵得了（同上那条令）
	var hk_room := br
	for n in (f.call("active_rooms") as Array):
		if int(n) != br:
			hk_room = int(n)
			break
	toy_here["node"] = hk_room
	mon.call("set_view", hk_room)
	await _wait(20)
	f.call("hack_start", 4)
	await _wait(15)                          # 入侵只要 0.5 秒：拍在一半（0.25 秒）
	await _shot("03_hacking")
	await _wait(60)
	print("[walk] hack 之后 side = %d（1 = 你的），还在 %s" % [int(toy_here["side"]), W.room_label(int(toy_here["node"]))])
	await _shot("04a_after_hack")               # 到手不瞬移（用户令「如果是玩家控制 不会瞬移」）：还站在这间
	# 同一间里还站着狼（休眠），准星按离鼠标远近会咬到它。**点地图上 4 号的头像**
	# （用户令「直接点击监控地图里面玩偶的图标…控制」）= 翻过去 + 准星直接咬上它 -> 出它的命令那排
	mon.call("_on_icon", 4)
	await _wait(30)
	await _shot("04_cmd_panel")
	# 地图上它那颗头像悬停亮起来（用户令「直接点击监控地图里面玩偶的图标」：点得动的记号）。
	# 截图探针里不真挪鼠标（handle_input_locally，见 memory/probe-viewport-eats-clicks），直接置悬停
	mon.set("_hover_icon", 4)
	await _wait(6)
	await _shot("04c_icon_hover")
	mon.set("_hover_icon", -1)

	# 移动命令：走去离它最远的那间，地图上画路
	var far := int(toy_here["node"])
	var fl := -1
	for i in W.room_count(0):
		var n := W.nid(0, i)
		var l := W.path(int(toy_here["node"]), n, false, 0).size()
		if l > fl:
			fl = l
			far = n
	f.call("cmd_move", 4, far)
	await _wait(6)
	await _shot("05_path")
	# 云雀：平时地图上只有你派出去的；放一发，六只的位置亮起来（拍在波还在扩的时候）
	f.call("echo_ping")
	await _wait(20)
	await _shot("05b_echo")
	# 代码控制的预警：这一间 + 另外两间红起来
	var wv := int(mon.call("view_node"))
	(f.get("infect_next") as Array).append(wv)
	for n in (f.call("active_rooms") as Array).slice(0, 3):
		if int(n) != wv and (f.get("infect_next") as Array).size() < 3:
			(f.get("infect_next") as Array).append(int(n))
	await _wait(8)
	await _shot("05c_infect_warn")
	(f.get("infect_next") as Array).clear()

	# 5 点那张 50~55 间的大图（用户令「改为5点之间每10秒变化50-55房间的地图 而不是全部合体」），
	# 再让它到点重长一次，拍前后两张（不印 P 几：「p几字样一直都不显示」）
	f.set("hour", 5)
	f.call("fuse")
	f.set("switch_t", 1e9)                   # 先别自己换，拍完第一张手动换
	await _wait(12)
	await _shot("06_big_map")
	f.set("switch_t", 0.01)
	await _wait(3)
	f.set("switch_t", 1e9)
	await _wait(12)
	await _shot("06b_big_map_next")
	f.set("hour", 4)

	# 没信号
	(f.get("broken") as Dictionary)[int(mon.call("view_node"))] = true
	await _wait(6)
	await _shot("07_no_signal")
	(f.get("broken") as Dictionary).clear()

	# 数码屏蔽：封上 -> 按两下 -> 按满解开
	f.set("shield_t", 0.0)
	await _wait(4)
	await _shot("07b_shield")
	f.call("shield_tap")
	f.call("shield_tap")
	await _wait(3)
	await _shot("07c_shield_taps")
	for k in 3:
		f.call("shield_tap")
	f.set("shield_t", 1e9)
	await _wait(20)

	# 赢的牌子
	mon.call("flip", false)
	await _wait(30)
	f.call("_win", "dawn")
	await _wait(6)
	await _shot("08_win")
	f.queue_free()
	await _wait(3)

	# 失败屏
	FAIL.last = {"toy": "cats", "name": "CN_LEOPARD", "ap": "BOSS_DOOR_L", "time": "03:12"}
	var fs: Node = (load("res://floor_scene/boss/boss_fail.tscn") as PackedScene).instantiate()
	fs.set("test_mode", true)             # 它闪够 4 秒会自己换场景，那会把这个探针也换掉
	_vp.add_child(fs)
	await _wait(100)
	await _shot("09_fail_typing")
	var frames := 0
	while not bool((fs.call("state"))["done"]) and frames < 900:
		await get_tree().process_frame
		frames += 1
	await _wait(90)
	# 等到大字亮着的那一帧再拍
	for k in 60:
		if bool((fs.call("state"))["big"]):
			break
		await get_tree().process_frame
	await _shot("10_fail_blink")
	print("[walk] done")
	get_tree().quit(0)
