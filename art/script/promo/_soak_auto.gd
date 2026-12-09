extends Node2D
## 代打 AI 的**整夜实跑**记录器 —— 风险分析用，不是回归探针（不判对错，只记数）。
##
##     Godot --headless --max-fps 60 --path <项目> art/script/promo/_soak_auto.tscn -- \
##           speed=20 adult=1 papa=1 power=1 slot=10 tag=s20a
##
## 一局自定义夜：六只速度全是 speed（牛来爸没买就不上场），代打开着，**别的特权全关**
## （电会真的掉），时间法则出厂 60 秒 / 小时 = 一夜 6 分钟真实时间。
## `--max-fps 60` 是为了跟普通 60 Hz 屏幕一样的帧粒度 —— 不锁的话 headless
## 跑几千帧每秒，0.02 秒的定时器准得不像话，测出来的余量偏乐观。
##
## 每一帧看一遍 Global，记下：
##   门口   谁、哪扇门、到门口的时刻、门关上的时刻、离开的时刻（= 它查门的那一刻）
##          余量 = 离开 - 关上；没关上就是被抓
##   身后   牛妈妈 / 牛来爸到 16 的时刻、被闪退的时刻
##   蛇     冒头多久
##   电     最低多少、平板 / 两扇门各开了多久
##   结局   天亮 / 谁跳杀的 / 断电
## 结果写到 user://autosoak/<tag>.json，同时打一行摘要。存档走 slot 号位，跑完删掉。

const MAIN := "res://main.tscn"
const TOYS := {"toy1": "toy1_loc", "cats": "cats_loc", "wolf": "wolf_loc",
		"mama_caw": "mama_cow", "cow_father": "father_cow"}
const SPEED_KEYS := ["toy1_speed", "cats_speed", "wolf_speed", "mama_speed",
		"snack_speed", "father_speed"]
const DOOR_OF := {7: "L", 9: "R", -1: "L", -2: "R"}

var _args := {}
var _slot := 10
var _t := 0.0
var _in := false
var _done := false
var _prev := {}
var _open_door := {}        ## 玩偶 -> 正在进行的门口事件
var _open_back := {}        ## 玩偶 -> 正在进行的身后事件
var _snake_t := -1.0
var _ev_door: Array = []
var _ev_back: Array = []
var _ev_snake: Array = []
var _min_power := 100.0
var _use := {"cam": 0.0, "L": 0.0, "R": 0.0}
var _killer := ""
var _toy_nodes := {}


func _ready() -> void:
	if name != "runner":
		var r := Node2D.new()
		r.name = "runner"
		r.set_script(get_script())
		get_tree().root.add_child.call_deferred(r)
		return
	for a in OS.get_cmdline_user_args():
		var kv := String(a).split("=")
		if kv.size() == 2:
			_args[kv[0]] = kv[1]
	_slot = int(_args.get("slot", "10"))
	get_tree().create_timer(6.0 * 60.0 + 90.0).timeout.connect(func() -> void:
		_finish("timeout"))
	_start()


func _exit_tree() -> void:
	if name == "runner":
		_wipe()


func _wipe() -> void:
	var p := PlayersData.slot_path(_slot)
	if FileAccess.file_exists(p):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(p))


func _start() -> void:
	_wipe()
	PlayersData.slot = _slot
	PlayersData.data = PlayersData.DEFAULT.duplicate(true)
	PlayersData.data["rank"] = int(PlayersData.Rank.BOSS)
	PlayersData.data["papa"] = _args.get("papa", "1") == "1"
	PlayersData.data["niulai"] = _args.get("adult", "0") == "1"
	PlayersData.data["niulai_on"] = _args.get("adult", "0") == "1"
	PlayersData.data["power_lv"] = int(_args.get("power", "1"))
	PlayersData.save_data()
	var sp := float(_args.get("speed", "20"))
	for k: String in SPEED_KEYS:
		Global.set(k, sp)
	Global.custom_night = true
	Global.start_night(1)
	Global.cheat["auto_shift"] = true
	get_tree().change_scene_to_file(MAIN)
	await get_tree().create_timer(0.5).timeout
	var cur := get_tree().current_scene
	for n: String in TOYS:
		_toy_nodes[n] = cur.find_child(n, true, false)
	for n: String in TOYS:
		_prev[n] = int(Global.get(TOYS[n]))
	_in = true


func _door_closed(side: String) -> bool:
	return bool(Global.power_used["l_door_is_use" if side == "L" else "r_door_is_use"].is_use)


func _process(delta: float) -> void:
	if not _in or _done:
		return
	var cur := get_tree().current_scene
	if cur == null:
		return                      # 换场景的那一两帧 current_scene 是空的，等它落地再判
	var path := cur.scene_file_path
	if path != MAIN:
		var why := "win" if path.contains("you_win") or path.contains("promotion") \
				else ("power_out" if path.contains("power_out") else "js:" + _killer)
		if path.contains("game_over") and _killer == "":
			why = "game_over"
		_finish(why)
		return
	_t += delta
	_min_power = minf(_min_power, Global.power)
	if Global.power_used.cam_is_use.is_use:
		_use["cam"] += delta
	if _door_closed("L"):
		_use["L"] += delta
	if _door_closed("R"):
		_use["R"] += delta
	for n: String in _toy_nodes:
		var nd: Node = _toy_nodes[n]
		if _killer == "" and is_instance_valid(nd) and bool(nd.get("_js_playing")):
			_killer = n
	# 门口 / 身后事件
	for n: String in TOYS:
		var loc := int(Global.get(TOYS[n]))
		var was := int(_prev[n])
		if loc != was:
			if _open_door.has(n):
				var e: Dictionary = _open_door[n]
				e["leave"] = _t
				e["closed_at_leave"] = _door_closed(String(e["door"]))
				_ev_door.append(e)
				_open_door.erase(n)
			if _open_back.has(n):
				var b: Dictionary = _open_back[n]
				b["clear"] = _t
				_ev_back.append(b)
				_open_back.erase(n)
			if DOOR_OF.has(loc):
				_open_door[n] = {"toy": n, "door": DOOR_OF[loc], "loc": loc,
						"arrive": _t, "closed": (_t if _door_closed(DOOR_OF[loc]) else -1.0),
						"hour": Global.hour}
			if loc == 16:
				_open_back[n] = {"toy": n, "arrive": _t, "hour": Global.hour}
			_prev[n] = loc
		elif _open_door.has(n):
			var e2: Dictionary = _open_door[n]
			if float(e2["closed"]) < 0.0 and _door_closed(String(e2["door"])):
				e2["closed"] = _t
	if Global.snack_is_show and _snake_t < 0.0:
		_snake_t = _t
	elif not Global.snack_is_show and _snake_t >= 0.0:
		_ev_snake.append(_t - _snake_t)
		_snake_t = -1.0


func _finish(why: String) -> void:
	if _done:
		return
	_done = true
	# 还没收尾的门口事件：当场被抓的那一次就在这儿
	for n: String in _open_door:
		var e: Dictionary = _open_door[n]
		e["leave"] = _t
		e["closed_at_leave"] = _door_closed(String(e["door"])) if _in else false
		e["open_at_end"] = true
		_ev_door.append(e)
	for n: String in _open_back:
		var b: Dictionary = _open_back[n]
		b["clear"] = -1.0
		_ev_back.append(b)
	var margins: Array[float] = []
	var lat: Array[float] = []
	for e: Dictionary in _ev_door:
		if e.has("open_at_end"):
			continue
		if float(e["closed"]) >= 0.0:
			lat.append(float(e["closed"]) - float(e["arrive"]))
			margins.append(float(e["leave"]) - float(e["closed"]))
	var back_lat: Array[float] = []
	for b: Dictionary in _ev_back:
		if float(b["clear"]) >= 0.0:
			back_lat.append(float(b["clear"]) - float(b["arrive"]))
	var summary := {
		"tag": _args.get("tag", ""), "speed": float(_args.get("speed", "20")),
		"adult": _args.get("adult", "0") == "1", "papa": _args.get("papa", "1") == "1",
		"power_lv": int(_args.get("power", "1")),
		"result": why, "t_end": snappedf(_t, 0.01), "hour_end": Global.hour,
		"min_power": snappedf(_min_power, 0.1), "power_end": snappedf(Global.power, 0.1),
		"cam_pct": snappedf(100.0 * _use["cam"] / maxf(_t, 0.001), 0.1),
		"doorL_pct": snappedf(100.0 * _use["L"] / maxf(_t, 0.001), 0.1),
		"doorR_pct": snappedf(100.0 * _use["R"] / maxf(_t, 0.001), 0.1),
		"door_events": _ev_door.size(),
		"door_latency_max": snappedf(_max(lat), 0.01),
		"door_margin_min": snappedf(_min(margins), 0.01),
		"door_not_closed": _ev_door.filter(func(e): return not bool(e["closed_at_leave"])).size(),
		"behind_events": _ev_back.size(),
		"behind_clear_max": snappedf(_max(back_lat), 0.01),
		"snake_shows": _ev_snake.size(),
		"snake_max": snappedf(_max(_ev_snake), 0.01),
	}
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("user://autosoak"))
	var f := FileAccess.open("user://autosoak/%s.json" % String(summary["tag"]), FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify({"summary": summary, "door": _ev_door,
				"behind": _ev_back, "snake": _ev_snake}, "  "))
		f.close()
	print("[soak] " + JSON.stringify(summary))
	_wipe()
	get_tree().quit(0)


func _max(a: Array) -> float:
	var m := -1.0
	for v in a:
		m = maxf(m, float(v))
	return m


func _min(a: Array) -> float:
	var m := INF
	for v in a:
		m = minf(m, float(v))
	return m if m != INF else -1.0
