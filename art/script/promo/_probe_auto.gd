extends Node2D
## 「优秀员工代打」（code/auto_shift.gd）的无人值守回归探针 —— headless。
##
##     Godot --headless --path <项目> art/script/promo/_probe_auto.tscn
##
## 带窗口跑多查一条（指针真的藏起来了）并截 5 张图到 user://autoshot/：
##     Godot --path <项目> --resolution 1280x800 --position 0,0 \
##           art/script/promo/_probe_auto.tscn -- shots
##
## 把用户令 2026-09-10 那几条规则一条条按一遍：
##
##   倍速   0.4 + 0.03 x 最大速度；牛来爸没买不算
##   计时   一台 0.02 秒 / 倍速；拍子 1 秒 / 倍速；闪灯 0.1 + 5 x 0.05（/ 倍速）
##   门     门口（7 / 9）有玩偶 -> 对应的门关上；下一拍看到门口空了 -> 打开
##   升级体 机位里看不到（toy1_loc = -1 / -2）-> 关那一侧的门；回到房间 -> 打开
##   身后   牛妈妈在 16：闪到她一管血（5）掉光、退回楼里；
##          **每一下都照在她露出来的那块身上**（不是墙后面）
##          牛妈妈 + 牛来爸一起来：集中火力，第一轮 5 下全给同一只
##          蛇冒头：同一套闪灯把它的 HP 打到 0
##   鼠标   指针藏起来、盖了一层吃鼠标的 Control；离开值班室指针还回来
##   键盘   Tab / 回车够不着任何按钮
##   开关   cheat 关着 -> player 底下根本没有 auto_shift 节点
##
## 跟 _probe_js_custom 一个路子：用 9 号位隔离存档，跑完删掉。
## 六只速度全给 0 —— `randi_range(1,20) <= 0` 永远不成立，它们一步都不会走，
## 位置完全由探针摆（直接写 Global.*_loc）。要测一倍速的时候，**进场之后**再把
## Global 里的速度改成 20：玩偶只在 _ready 读一次速度（还是 0，不会动），
## 代打每一拍现读（读到 20，一倍速）。

const MAIN := "res://main.tscn"
const AUTO := preload("res://code/auto_shift.gd")
const TORCH := preload("res://code/torch_hit.gd")
const SCRATCH := 9
const SETTLE := 1.0
const TIMEOUT := 300.0
const SPEED_KEYS := ["toy1_speed", "cats_speed", "wolf_speed", "mama_speed",
		"snack_speed", "father_speed"]

var _ok := 0
var _bad := 0
var _shots := false


func _ready() -> void:
	if name != "runner":
		var r := Node2D.new()
		r.name = "runner"
		r.set_script(get_script())
		r.set("_shots", "shots" in OS.get_cmdline_user_args()
				and DisplayServer.get_name() != "headless")
		get_tree().root.add_child.call_deferred(r)
		get_tree().create_timer(TIMEOUT).timeout.connect(func() -> void:
			print("[auto] TIMEOUT")
			get_tree().quit(2))
		return
	_use_scratch()
	_run()


func _exit_tree() -> void:
	if name == "runner":
		_wipe()


# ---------------------------------------------------------------- 存档隔离
func _use_scratch() -> void:
	_wipe()
	PlayersData.slot = SCRATCH
	PlayersData.data = PlayersData.DEFAULT.duplicate(true)
	PlayersData.save_data()
	print("[auto] 用 %d 号位跑：%s" % [SCRATCH, PlayersData.slot_path(SCRATCH)])


func _wipe() -> void:
	var p := PlayersData.slot_path(SCRATCH)
	if FileAccess.file_exists(p):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(p))


# ---------------------------------------------------------------- 断言
func _check(what: String, cond: bool, extra := "") -> void:
	if cond:
		_ok += 1
		print("  ok   %-46s %s" % [what, extra])
	else:
		_bad += 1
		print("  错!  %-46s %s" % [what, extra])


func _near(a: float, b: float, tol: float) -> bool:
	return absf(a - b) <= tol


func _wait(secs: float) -> void:
	await get_tree().create_timer(secs).timeout


func _scene() -> String:
	var cur := get_tree().current_scene
	return cur.scene_file_path if cur != null else ""


func _door(left: bool) -> bool:
	return bool(Global.power_used["l_door_is_use" if left else "r_door_is_use"].is_use)


func _shot(nm: String) -> void:
	if not _shots:
		return
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("user://autoshot"))
	var img := get_viewport().get_texture().get_image()
	if img != null:
		var p := "user://autoshot/%s.png" % nm
		img.save_png(p)
		print("  [shot] %s" % ProjectSettings.globalize_path(p))


## 等到 AI 做完 n 拍（或超时）。
func _ticks(ai: Node, n: int, limit: float) -> void:
	var goal := int(ai.get("ticks")) + n
	var left := limit
	while left > 0.0 and is_instance_valid(ai) and int(ai.get("ticks")) < goal:
		await get_tree().process_frame
		left -= get_process_delta_time()


# ---------------------------------------------------------------- 摆场
func _setup(opts: Dictionary) -> void:
	PlayersData.data = PlayersData.DEFAULT.duplicate(true)
	PlayersData.data["night"] = 1
	PlayersData.data["niulai"] = bool(opts.get("adult", false))
	PlayersData.data["niulai_on"] = bool(opts.get("adult", false))
	PlayersData.data["papa"] = bool(opts.get("papa", false))
	PlayersData.save_data()
	_speeds(0.0)
	Global.custom_night = true
	Global.start_night(1)
	# 电别掉光 —— 门关着是耗电的，探针只关心开关，不关心电
	Global.cheat["countless_power"] = true
	Global.cheat["auto_shift"] = bool(opts.get("ai", true))


func _speeds(v: float) -> void:
	for k: String in SPEED_KEYS:
		Global.set(k, v)


func _enter_main() -> Node:
	get_tree().change_scene_to_file(MAIN)
	await _wait(SETTLE)
	return get_tree().current_scene


func _ai() -> Node:
	var cur := get_tree().current_scene
	return cur.get_node_or_null(^"player/auto_shift") if cur else null


# ============================================================================
func _run() -> void:
	print("[auto] 优秀员工代打 · 逐条规则")
	_pace()
	await _off()
	await _mouse_and_keys()
	await _timing(1.0)
	await _timing(0.43)
	await _doors()
	await _adult()
	await _behind_mama()
	await _behind_two()
	await _behind_snake()
	print("[auto] === %d 通过 / %d 失败 ===" % [_ok, _bad])
	_wipe()
	get_tree().quit(0 if _bad == 0 else 1)


# ---- 倍速公式（纯函数，不用进场）
func _pace() -> void:
	print("[auto] >>> 倍速公式")
	PlayersData.data["papa"] = true
	_check("速度 20 -> 1.00 倍", _near(AUTO.pace_for(20.0), 1.0, 1e-6), str(AUTO.pace_for(20.0)))
	_check("速度 1 -> 0.43 倍", _near(AUTO.pace_for(1.0), 0.43, 1e-6), str(AUTO.pace_for(1.0)))
	_check("速度 10 -> 0.70 倍", _near(AUTO.pace_for(10.0), 0.70, 1e-6))
	_check("速度 0 -> 0.40 倍", _near(AUTO.pace_for(0.0), 0.40, 1e-6))
	_speeds(1.0)
	Global.wolf_speed = 17.0
	_check("取六只里最大的（狼 17）", _near(AUTO.pace(), 0.4 + 0.03 * 17.0, 1e-6), str(AUTO.pace()))
	_speeds(1.0)
	Global.father_speed = 20.0
	_check("牛来爸买了：他的 20 算数", _near(AUTO.pace(), 1.0, 1e-6), str(AUTO.pace()))
	PlayersData.data["papa"] = false
	_check("牛来爸没买：他的 20 不算", _near(AUTO.pace(), 0.43, 1e-6), str(AUTO.pace()))
	_speeds(0.0)


# ---- 开关关着：什么都不长
func _off() -> void:
	print("[auto] >>> 开关关着")
	_setup({"ai": false})
	await _enter_main()
	_check("cheat 关着：进得了值班室", _scene() == MAIN, _scene())
	_check("cheat 关着：player 底下没有 auto_shift", _ai() == null)
	_check("cheat 关着：指针没被藏", Input.mouse_mode != Input.MOUSE_MODE_HIDDEN)


# ---- 鼠标锁死 + 隐藏；键盘也够不着按钮
func _mouse_and_keys() -> void:
	print("[auto] >>> 鼠标 / 键盘")
	_setup({})
	var cur := await _enter_main()
	var ai := _ai()
	_check("开着：player 底下有 auto_shift", ai != null)
	if ai == null:
		return
	# headless 的 DisplayServer 不存指针模式（设成 HIDDEN 读回来还是 VISIBLE）
	if DisplayServer.get_name() == "headless":
		print("  跳过 指针藏起来了（headless 不存 mouse_mode）")
	else:
		_check("指针藏起来了", Input.mouse_mode == Input.MOUSE_MODE_HIDDEN)
	var shield := ai.get_node_or_null(^"mouse_block/shield") as Control
	_check("盖了一层吃鼠标的 Control", shield != null)
	if shield:
		_check("那层是 STOP", shield.mouse_filter == Control.MOUSE_FILTER_STOP)
		_check("那层铺满", shield.get_global_rect().size == get_viewport().get_visible_rect().size,
				str(shield.get_global_rect().size))
	# 平板翻到位那一刻截一张
	var cam := cur.get_node_or_null(^"player/cam")
	if _shots and cam != null:
		var left0 := 2.5
		while left0 > 0.0 and int(cam.get("state")) != 2:
			await get_tree().process_frame
			left0 -= get_process_delta_time()
		await _shot("00_cam_up_sweep")
	await _ticks(ai, 2, 6.0)
	_check("翻了监控（ticks >= 2）", int(ai.get("ticks")) >= 2, str(ai.get("ticks")))
	var down := false
	var left := 3.0
	while cam != null and left > 0.0 and not down:
		down = int(cam.get("state")) == 0
		await get_tree().process_frame
		left -= get_process_delta_time()
	_check("翻完平板会放下来", down)
	_check("看的机位还回翻之前那台", Global.player_view_cam == 1, str(Global.player_view_cam))
	_check("门口没东西：两扇门都开着", not _door(true) and not _door(false))
	# 键盘：Tab 走焦点、回车 / 空格按下 —— 这一夜什么都不该动
	for act: String in ["ui_focus_next", "ui_accept", "ui_focus_next", "ui_select",
			"ui_focus_prev", "ui_accept"]:
		for pressed: bool in [true, false]:
			var e := InputEventAction.new()
			e.action = act
			e.pressed = pressed
			Input.parse_input_event(e)
		await get_tree().process_frame
	await get_tree().process_frame
	_check("键盘：没有任何控件拿到焦点", get_viewport().gui_get_focus_owner() == null,
			str(get_viewport().gui_get_focus_owner()))
	_check("键盘：门没被按动", not _door(true) and not _door(false))
	# 离开值班室指针要还回来
	get_tree().change_scene_to_file("res://game_over.tscn")
	await _wait(0.5)
	_check("离开值班室：指针还回来了", Input.mouse_mode != Input.MOUSE_MODE_HIDDEN)


# ---- 计时：扫台、拍子、闪灯，按倍速
func _timing(p: float) -> void:
	print("[auto] >>> 计时 · %.2f 倍速" % p)
	_setup({})
	var cur := await _enter_main()
	var ai := _ai()
	if ai == null:
		_check("计时：AI 在", false)
		return
	# 进场之后再改 Global：玩偶已经按 0 定死，代打按这个现读
	_speeds((p - 0.4) / 0.03)
	await _ticks(ai, 3, 12.0)
	var fr := 1.0 / maxf(1.0, Engine.get_frames_per_second())
	var want_sweep := 15.0 * 0.02 / p
	_check("倍速读对了", _near(float(ai.get("last_pace")), p, 1e-3), str(ai.get("last_pace")))
	_check("扫 15 台 = 15 x 0.02 / 倍速", _near(float(ai.get("last_sweep")), want_sweep, 2.0 * fr + 0.02),
			"%.3f s（应 %.3f）" % [float(ai.get("last_sweep")), want_sweep])
	# 拍子 = max(1 / 倍速, 这一拍本身要多久)。一拍 = 翻上 0.38 + 扫 + 翻下 0.30
	var tick_len := 0.38 + want_sweep + 0.30
	var want_gap := maxf(1.0 / p, tick_len)
	_check("两拍间隔 = max(1 / 倍速, 一拍本身)", _near(float(ai.get("last_gap")), want_gap, 0.08),
			"%.3f s（应 %.3f）" % [float(ai.get("last_gap")), want_gap])
	# 闪灯节奏：把牛妈妈按进窗口，量每一下亮起的时刻
	var mama := cur.get_node_or_null(^"player/cam/display_screen/mama_caw")
	var touch := cur.get_node_or_null(^"player/touch")
	if mama == null or touch == null:
		_check("计时：牛妈妈 / 手电筒节点在", false)
		return
	var ons: Array[float] = []
	var t0 := [0.0]
	var clock := [0.0]
	var tick_fn := func() -> void:
		clock[0] += get_process_delta_time()
	get_tree().process_frame.connect(tick_fn)
	touch.torch_toggled.connect(func(on: bool) -> void:
		if on:
			ons.append(clock[0]))
	Global.mama_cow = 16
	mama.call("moves", 16)
	var left := 3.0 / p + 2.0
	while left > 0.0 and ons.size() < 6:
		await get_tree().process_frame
		left -= get_process_delta_time()
	get_tree().process_frame.disconnect(tick_fn)
	_check("闪了 6 下（正中 1 + 对准 5）", ons.size() >= 6, str(ons.size()))
	if ons.size() >= 6:
		var gaps: Array[String] = []
		var ok := _near(ons[1] - ons[0], 0.1 / p, 2.0 * fr + 0.01)
		gaps.append("%.3f" % (ons[1] - ons[0]))
		for i in range(2, 6):
			var g := ons[i] - ons[i - 1]
			gaps.append("%.3f" % g)
			ok = ok and _near(g, 0.05 / p, 2.0 * fr + 0.01)
		_check("节奏 = 0.1 然后 4 x 0.05（/ 倍速）", ok,
				"%s（应 %.3f / %.3f）" % [", ".join(gaps), 0.1 / p, 0.05 / p])


# ---- 门：门口有玩偶就关，空了就开
func _doors() -> void:
	print("[auto] >>> 门")
	_setup({})
	await _enter_main()
	var ai := _ai()
	if ai == null:
		_check("门：AI 在", false)
		return
	_speeds(20.0)                    # 一倍速跑得快一点（玩偶已经按 0 定死）
	var step := func(what: String, fn: Callable) -> void:
		fn.call()
		await _ticks(ai, 2, 6.0)
	await step.call("", func() -> void: Global.cats_loc = 7)
	_check("豹拉在 7：左门关了", _door(true))
	_check("豹拉在 7：右门还开着", not _door(false))
	await _shot("01_cats_at_7_left_shut")
	await step.call("", func() -> void: Global.wolf_loc = 9)
	_check("狼在 9：右门也关了", _door(false))
	await _shot("02_both_shut")
	await step.call("", func() -> void: Global.cats_loc = 1)
	_check("豹拉走了：左门开了", not _door(true))
	_check("狼还在 9：右门还关着", _door(false))
	await step.call("", func() -> void:
		Global.wolf_loc = 3
		Global.toy1_loc = 7)
	_check("牛来在 7：左门关", _door(true))
	_check("狼走了：右门开", not _door(false))
	await step.call("", func() -> void:
		Global.toy1_loc = 2
		Global.mama_cow = 9)
	_check("牛妈妈在 9：右门关", _door(false))
	_check("牛来走了：左门开", not _door(true))
	await step.call("", func() -> void: Global.mama_cow = 3)
	_check("全空：两扇门都开", not _door(true) and not _door(false))


# ---- 升级体：机位里看不到 = 在门口
func _adult() -> void:
	print("[auto] >>> 升级体")
	_setup({"adult": true})
	var cur := await _enter_main()
	var toy := cur.get_node_or_null(^"player/cam/display_screen/toy1")
	_check("这一夜是升级体", toy != null and bool(toy.get("adult")))
	var ai := _ai()
	if ai == null:
		_check("升级体：AI 在", false)
		return
	_speeds(20.0)
	Global.toy1_loc = -2
	await _ticks(ai, 2, 6.0)
	_check("顺移到右门：右门关", _door(false))
	_check("顺移到右门：左门开", not _door(true))
	Global.toy1_loc = -1
	await _ticks(ai, 2, 6.0)
	_check("换到左门：左门关", _door(true))
	_check("换到左门：右门开", not _door(false))
	Global.toy1_loc = 3
	await _ticks(ai, 2, 6.0)
	_check("回到房间里：两扇门都开", not _door(true) and not _door(false))


## 截一张，并把这一下的瞄准点、以及第一版会瞄的点（整张图的重心，不管遮挡）
## 打出来 —— 给截图上标十字用（art/script/promo/mark_aim.py）。
func _shot_aim(nm: String, spr: Sprite2D, at: Vector2) -> void:
	if not _shots:
		return
	var old := spr.get_global_transform_with_canvas() * TORCH.centroid(spr, maxi(1, spr.hframes))
	print("  [shotaim] %s new=%.1f,%.1f old=%.1f,%.1f view=%.0f,%.0f" % [nm, at.x, at.y,
			old.x, old.y, get_viewport().get_visible_rect().size.x, get_viewport().get_visible_rect().size.y])
	await _shot(nm)


## 手电筒亮起的那一帧，光斑中心在视口里的哪儿（look_back 的 position 是相对画幅中心的）。
func _torch_at(touch: Node) -> Vector2:
	return (touch as Node2D).position + get_viewport().get_visible_rect().size * 0.5


# ---- 身后：牛妈妈（照得中 + 照在露出来的那块上）
func _behind_mama() -> void:
	print("[auto] >>> 身后 · 牛妈妈")
	_setup({})
	var cur := await _enter_main()
	var ai := _ai()
	var mama := cur.get_node_or_null(^"player/cam/display_screen/mama_caw")
	var win := cur.get_node_or_null(^"background_look_back/mama_cow_in_window") as Sprite2D
	var wall := cur.get_node_or_null(^"background_look_back/bg") as Sprite2D
	var touch := cur.get_node_or_null(^"player/touch")
	_check("牛妈妈 / 墙 / 手电筒节点在", mama != null and win != null and wall != null and touch != null)
	if ai == null or mama == null or win == null or wall == null or touch == null:
		return
	_speeds(20.0)
	# 速度 0 时她的 _ready 不起 moves()，而且起的也是写死的 moves(3) ——
	# 直接按进窗口那一支：moves(16) 第一句就是 visible = true + HP = 5，
	# 撑住的时长 1000/0 = inf，只有 HP 掉光这一条出路（不会跳杀）。
	Global.mama_cow = 16
	mama.call("moves", 16)
	await get_tree().process_frame
	_check("她在窗口里", win.visible and int(mama.get("HP")) == 5, "HP=%s" % str(mama.get("HP")))
	# 每亮一下，**当帧**量：光斑中心在不在她身上、在不在墙后面
	var lit := [0, 0, 0, 0]     # [对准她的下数, 其中照在她身上的, 其中被墙挡着的, 总亮起]
	var worst := [0.0]
	touch.torch_toggled.connect(func(on: bool) -> void:
		if not on:
			return
		lit[3] += 1
		if lit[3] == 1:
			_shot("03_flash_center")
			return                     # 第一下是正中那一下，不算瞄准
		if not win.visible:
			return
		var at := _torch_at(touch)
		lit[0] += 1
		if TORCH.hit(win, at, 5, 0.0):
			lit[1] += 1
		if TORCH.hit(wall, at, 1, 0.0):
			lit[2] += 1
		if lit[0] == 2:
			_shot_aim("04_flash_on_mama", win, at))
	await _ticks(ai, 2, 8.0)
	await _wait(0.6)
	# 正中那一下也可能照中她（窗口位置是随机的），那样对准的只要 4 下就够 5 滴血
	_check("对准她闪过", lit[0] >= 4, str(lit[0]))
	_check("每一下都照在她身上（光斑中心不透明）", lit[0] > 0 and lit[1] == lit[0], "%d/%d" % [lit[1], lit[0]])
	_check("没有一下照在墙上（窗框以下）", lit[2] == 0, "%d 下被墙挡着" % lit[2])
	_check("她一管血掉光了（HP <= 0）", int(mama.get("HP")) <= 0, "HP=%s" % str(mama.get("HP")))
	_check("她从窗口退走了", not win.visible)
	_check("退回楼里（mama_cow != 16）", Global.mama_cow != 16, str(Global.mama_cow))
	_check("闪完转回朝前", Global.player_look)
	_check("闪完手电筒灭了", not bool(touch.get("torch_on")))
	# 瞄准点离她露出来那块的中心多远（参考数，不判）
	var aims: Array = ai.get("aims")
	if aims.size() > 1:
		print("  [aim] 第一下对准 %s  -> %s" % [aims[1]["who"], str(aims[1]["at"])])


# ---- 身后：牛妈妈 + 牛来爸一起来 → 集中火力
func _behind_two() -> void:
	print("[auto] >>> 身后 · 两只一起（集中火力）")
	_setup({"papa": true})
	var cur := await _enter_main()
	var ai := _ai()
	var mama := cur.get_node_or_null(^"player/cam/display_screen/mama_caw")
	var dad := cur.get_node_or_null(^"player/cam/display_screen/cow_father")
	if ai == null or mama == null or dad == null:
		_check("两只：节点在", false)
		return
	_speeds(20.0)
	Global.mama_cow = 16
	mama.call("moves", 16)
	Global.father_cow = 16
	dad.call("moves", 16)
	await get_tree().process_frame
	var dad_win := cur.get_node_or_null(^"background_look_back/cow_father_in_window") as Sprite2D
	var touch2 := cur.get_node_or_null(^"player/touch")
	var shot_dad := [false]
	if touch2 != null and dad_win != null:
		touch2.torch_toggled.connect(func(on: bool) -> void:
			if not on or shot_dad[0]:
				return
			var last: Array = ai.get("aims")
			if not last.is_empty() and String(last[-1]["who"]) == String(dad.name) and dad_win.visible:
				shot_dad[0] = true
				_shot_aim("05_flash_on_father", dad_win, _torch_at(touch2)))
	_check("两只都在窗口里", int(mama.get("HP")) == 5 and int(dad.get("HP")) == 5,
			"mama=%s dad=%s" % [str(mama.get("HP")), str(dad.get("HP"))])
	# 等第一轮闪灯做完
	var f0 := int(ai.get("flashes"))
	var left := 6.0
	while left > 0.0 and int(ai.get("flashes")) < f0 + 6:
		await get_tree().process_frame
		left -= get_process_delta_time()
	await _wait(0.2)
	var aims: Array = ai.get("aims")
	var whos: Array[String] = []
	for a: Dictionary in aims:
		whos.append(String(a["who"]))
	# 集中火力 = 盯住一只直到它倒下才换，**换过去就不再换回来**。
	# （正中那一下也可能照中她，那样第 4 下就倒了、第 5 下改照另一只 —— 这是对的。）
	var first := whos[1] if whos.size() > 1 else ""
	var switched := false
	var focused := whos.size() >= 6
	for i in range(1, mini(6, whos.size())):
		if whos[i] != first:
			switched = true
		elif switched:
			focused = false            # 换走之后又换回来 = 轮流照
	_check("盯住一只打，打倒才换、不换回来", focused, ", ".join(whos))
	var first_node: Node = mama if first == String(mama.name) else dad
	_check("第一轮就清掉先照的那只", int(first_node.get("HP")) <= 0,
			"mama=%s dad=%s" % [str(mama.get("HP")), str(dad.get("HP"))])
	await _ticks(ai, 2, 8.0)
	await _wait(0.6)
	_check("第二轮清掉另一只", int(mama.get("HP")) <= 0 and int(dad.get("HP")) <= 0,
			"mama=%s dad=%s" % [str(mama.get("HP")), str(dad.get("HP"))])
	_check("两只都不在 16 了", Global.mama_cow != 16 and Global.father_cow != 16,
			"mama_cow=%d father_cow=%d" % [Global.mama_cow, Global.father_cow])


# ---- 身后：蛇
func _behind_snake() -> void:
	print("[auto] >>> 身后 · 蛇")
	_setup({})
	var cur := await _enter_main()
	var ai := _ai()
	var snake := cur.get_node_or_null(^"background_look_back/snack") as Sprite2D
	var touch := cur.get_node_or_null(^"player/touch")
	_check("蛇节点在", snake != null)
	if ai == null or snake == null or touch == null:
		return
	_speeds(20.0)
	var on_body := [0, 0, 0]       # [对准它的下数, 其中光斑中心在它身上的, 总亮起]
	touch.torch_toggled.connect(func(on: bool) -> void:
		if not on:
			return
		on_body[2] += 1
		if on_body[2] == 1:
			return                     # 正中那一下，不算瞄准
		if Global.snack_is_show and int(snake.get("HP")) > 0:
			on_body[0] += 1
			if TORCH.hit(snake, _torch_at(touch), 5, 0.0):
				on_body[1] += 1
			if on_body[0] == 1:
				_shot_aim("06_flash_on_snake", snake, _torch_at(touch)))
	# 速度 0 它的 move() 根本不起，手动让它冒头
	snake.set("HP", 3)
	Global.snack_is_show = true
	await _ticks(ai, 2, 8.0)
	await _wait(0.6)
	_check("蛇冒头：闪过灯", int(ai.get("flashes")) >= 6, str(ai.get("flashes")))
	_check("蛇被闪到 HP <= 0", int(snake.get("HP")) <= 0, "HP=%s" % str(snake.get("HP")))
	_check("对准蛇的每一下，光斑中心都在它身上", on_body[0] > 0 and on_body[1] == on_body[0],
			"%d/%d" % [on_body[1], on_body[0]])
