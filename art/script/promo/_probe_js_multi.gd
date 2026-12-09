extends Node2D
## 「几只同时跳杀」到底会看到 / 听到什么 —— **诊断探针，只记录不修**（headless）。
##
##     Godot --headless --path <项目> art/script/promo/_probe_js_multi.tscn
##
## 背景：值班室五只（toy1 / cats / wolf / mama_caw / cow_father）共用
## `player/jumpscare` 一个 Sprite2D，各自只有自己的 `_js_playing`；跳杀声是
## Global 一个播放器，正在响就不接下一声。`_probe_js_custom` 的 two_at_once 只查了
## "不崩、落到结算屏"，没查画面和声音对不对得上。这里逐帧记下来：
##
##   · 跳杀图当前是谁的贴图、第几帧、看不看得见
##   · 正在响的是谁的声音
##   · 当前在哪一屏
##
## 几种撞法：同一帧 / 隔 0.3 秒 / 隔 0.9 秒 / 跳杀中途电耗光 / 跳杀和 6 点同一帧。
## 走 9 号位，六只速度全 0（它们自己不会走），跳杀由探针手动触发。

const MAIN := "res://main.tscn"
const SCRATCH := 9

var _log: Array[String] = []


func _ready() -> void:
	if name != "runner":
		var r := Node2D.new()
		r.name = "runner"
		r.set_script(get_script())
		get_tree().root.add_child.call_deferred(r)
		get_tree().create_timer(200.0).timeout.connect(func() -> void:
			print("[jsm] TIMEOUT")
			get_tree().quit(2))
		return
	_run()


func _exit_tree() -> void:
	if name == "runner":
		var p := PlayersData.slot_path(SCRATCH)
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(p))


func _setup() -> void:
	PlayersData.slot = SCRATCH
	PlayersData.data = PlayersData.DEFAULT.duplicate(true)
	PlayersData.data["papa"] = true
	PlayersData.save_data()
	for k: String in ["toy1_speed", "cats_speed", "wolf_speed", "mama_speed",
			"snack_speed", "father_speed"]:
		Global.set(k, 0.0)
	Global.custom_night = true
	Global.start_night(1)
	var sfx: AudioStreamPlayer = Global.get("_js_sfx")
	if is_instance_valid(sfx):
		sfx.stop()


func _scene() -> String:
	var c := get_tree().current_scene
	return c.scene_file_path.get_file() if c != null else "(换场中)"


func _state() -> String:
	var c := get_tree().current_scene
	var js: Sprite2D = c.find_child("jumpscare", true, false) as Sprite2D if c else null
	var img := "-"
	if js != null and js.visible and js.texture != null:
		img = "%s#%02d" % [js.texture.resource_path.get_file().get_basename(), js.frame]
	var sfx: AudioStreamPlayer = Global.get("_js_sfx")
	var snd := "-"
	if is_instance_valid(sfx) and sfx.playing and sfx.stream != null:
		snd = sfx.stream.resource_path.get_file().get_basename()
	return "%-14s 图=%-18s 声=%-14s" % [_scene(), img, snd]


## 从现在起录 secs 秒，只在状态**变了**的那一帧记一行
func _record(secs: float) -> Array[String]:
	var out: Array[String] = []
	var t0 := Time.get_ticks_msec()
	var last := ""
	var t := 0.0
	while t < secs:
		await get_tree().process_frame
		t = (Time.get_ticks_msec() - t0) / 1000.0
		var s := _state()
		# 帧号每帧都在变，只按"谁的图 / 谁的声 / 哪一屏"去重，但帧号倒退要记
		var key := s.substr(0, 14) + s.get_slice("#", 0).substr(14) + s.substr(34)
		if key != last:
			out.append("  %5.2fs  %s" % [t, s])
			last = key
	return out


## 两只：a 先跳，隔 gap 秒 b 再跳。顺带记帧号有没有倒退（= 两条循环在抢同一张图）
func _pair(a: String, b: String, gap: float) -> void:
	print("\n[jsm] >>> %s 先跳，%.2f 秒后 %s 跳" % [a, gap, b])
	_setup()
	get_tree().change_scene_to_file(MAIN)
	await get_tree().create_timer(1.0).timeout
	var c := get_tree().current_scene
	var na := c.find_child(a, true, false)
	var nb := c.find_child(b, true, false)
	na.call("jumpscares")
	var back := [0]
	var last_frame := [-1]
	var last_tex := [""]
	var watch := func() -> void:
		var cc := get_tree().current_scene
		var js: Sprite2D = cc.find_child("jumpscare", true, false) as Sprite2D if cc else null
		if js == null or not js.visible or js.texture == null:
			return
		var tex := js.texture.resource_path
		if tex == last_tex[0] and js.frame < last_frame[0]:
			back[0] += 1
		last_frame[0] = js.frame
		last_tex[0] = tex
	get_tree().process_frame.connect(watch)
	if gap > 0.0:
		var pre := await _record(gap)
		for l in pre:
			print(l)
	nb.call("jumpscares")
	for l in await _record(2.0):
		print(l)
	get_tree().process_frame.disconnect(watch)
	print("  帧号倒退（两条循环抢同一张图）%d 次" % back[0])


func _power_mid() -> void:
	print("\n[jsm] >>> 牛来跳杀放到一半，电刚好耗光（门关着）")
	_setup()
	get_tree().change_scene_to_file(MAIN)
	await get_tree().create_timer(1.0).timeout
	var c := get_tree().current_scene
	Global.power_used.l_door_is_use.is_use = true
	Global.power_used.r_door_is_use.is_use = true
	Global.power = 0.6            # 两扇门 usage=4 -> 每秒掉 0.67，约 0.9 秒见底
	c.find_child("toy1", true, false).call("jumpscares")
	for l in await _record(3.0):
		print(l)


func _dawn_same_frame() -> void:
	print("\n[jsm] >>> 跳杀和 6 点撞在同一帧")
	_setup()
	get_tree().change_scene_to_file(MAIN)
	await get_tree().create_timer(1.0).timeout
	var c := get_tree().current_scene
	Global.hour = 5
	Global.hour_t = Global.hour_seconds - 0.0001    # 下一帧就到 6 点
	await get_tree().process_frame
	# 6 点那一下（Global._process）跟这一句在同一帧里谁先谁后，由节点顺序决定；
	# 这里用 call_deferred 把跳杀排到这一帧的末尾，模拟"同一帧里后到"
	c.find_child("wolf", true, false).call_deferred("jumpscares")
	for l in await _record(2.5):
		print(l)


## 6 点**先到**、同一帧里又有一只查门扑空（跳杀）。这个探针节点排在 Global 后面、
## 值班室前面，所以在 `_process` 里看到 hour 刚到 6 就当帧叫它跳 —— 正好是
## "Global 已经判了天亮、换场景还没落地"那个窗口。
var _arm_dawn: Node = null


func _process(_d: float) -> void:
	if _arm_dawn != null and Global.hour >= Global.HOUR_MAX:
		var n := _arm_dawn
		_arm_dawn = null
		# 实测：Global 判天亮时 change_scene_to_file 当场就把值班室摘出了树。
		# 玩偶自己的走位协程每次 await 醒来都先查 is_inside_tree()，这时会直接返回，
		# 根本走不到查门那一句 —— 所以真实游戏里「天亮之后同一帧再跳」不会发生。
		# 这里只报告，不硬调（硬调 jumpscares() 是在一个已经离树的节点上跑，游戏里没这条路）。
		print("  天亮那一帧：值班室还在树上吗 = %s（false = 玩偶那条路会在护栏上返回）"
				% n.is_inside_tree())


func _dawn_first() -> void:
	print("\n[jsm] >>> 6 点先到，同一帧里狼扑进来")
	_setup()
	get_tree().change_scene_to_file(MAIN)
	await get_tree().create_timer(1.0).timeout
	var c := get_tree().current_scene
	_arm_dawn = c.find_child("wolf", true, false)
	Global.hour = 5
	Global.hour_t = Global.hour_seconds - 0.0001
	for l in await _record(2.5):
		print(l)


func _run() -> void:
	print("[jsm] 值班室几只同时跳杀：逐帧记录（只在谁的图 / 谁的声 / 哪一屏变了时记一行）")
	await _pair("toy1", "wolf", 0.0)
	await _pair("toy1", "wolf", 0.30)
	await _pair("cats", "mama_caw", 0.90)
	await _power_mid()
	await _dawn_same_frame()
	await _dawn_first()
	print("\n[jsm] done")
	get_tree().quit(0)
