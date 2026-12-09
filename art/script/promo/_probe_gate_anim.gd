extends Node2D

## 探针：主菜单**会动的那几件**（`code/gate_anim.gd`）—— 断言 + 逐张截图。
##
##     Godot --path <项目> --resolution 1280x800 --position 0,0 \
##           res://art/script/promo/_probe_gate_anim.tscn
##
## 图落在 `user://ganim_*.png`（目录名是**项目名**，见 memory/godot-verify-loop）。
## **必须带窗口跑**：headless 是 dummy 渲染器，截出来是空的。
##
## ## 它盯着什么
##
## 这几件东西**平时看不见**：窗要等 6~18 秒才换一格、招牌 22~55 秒抖一次、
## 车 26~62 秒来一辆。真按节奏等着看，一次验收要坐五分钟，还未必碰上。
## 所以这儿**直接把它们掰到该有的状态**再拍：
##
##     全部窗切到"另一个状态"      看有没有摆错位、有没有硬边
##     招牌那一层拉满              看灭掉的灯箱是不是还认得出是灯箱
##     车按帧号手动摆              首 / 中 / 尾三张，看有没有跳位
##
## 另外四条**图上看不出来**的，只能读数据：
##
##     1. 每块图层的矩形都在底图里（越界 = 摆到画外，永远看不见）
##     2. 车两条道的帧数跟 parts.json 对得上（少帧 = 后期漏切）
##     3. 图层是 `bg` 的子节点（挂错父节点就不会跟着 8 字飘移走）
##     4. 车的声音两个方向各有一个（只有一个的话反向那趟声像是反的）
##
## **这个探针不碰存档**（同 `_probe_gate`）：只看主菜单，一颗按钮都不点。

const SCENE := "res://gate.tscn"

var _gate: Node
var _anim: Node
var _fail := 0


func _ready() -> void:
	if name != "runner":
		var r := Node2D.new()
		r.name = "runner"
		r.set_script(get_script())
		get_tree().root.add_child.call_deferred(r)
		get_tree().create_timer(90.0).timeout.connect(func() -> void:
			print("[ganim] TIMEOUT")
			get_tree().quit(2))
		return
	_run()


func _ok(cond: bool, msg: String) -> void:
	if cond:
		print("[ganim] PASS  " + msg)
	else:
		_fail += 1
		print("[ganim] 失败  " + msg)


func _run() -> void:
	_gate = (load(SCENE) as PackedScene).instantiate()
	add_child(_gate)
	await get_tree().create_timer(4.4).timeout      # 等开场四拍走完
	var bg := _gate.get_node_or_null(^"bg") as Sprite2D
	_anim = _gate.get_node_or_null(^"bg/anim")
	_ok(_anim != null, "会动的那层挂在 bg 底下（跟着 8 字飘移走）")
	if _anim == null:
		get_tree().quit(1)
		return
	var parts: Dictionary = _anim.get("_parts")
	_ok(not parts.is_empty(), "parts.json 读到了")
	var size: Array = parts.get("size", [0, 0])
	var wins: Array = parts.get("windows", [])
	var signs: Array = parts.get("sign", [])
	var cars: Dictionary = parts.get("cars", {})
	print("[ganim] 窗 %d 块 / 招牌 %d 块 / 车道 %d 条 / 底图 %s"
			% [wins.size(), signs.size(), cars.size(), size])
	_ok(wins.size() >= 4, "会亮灭的窗至少 4 格（实际 %d）" % wins.size())
	_ok(signs.size() >= 1, "招牌有图层")
	_ok(cars.size() == 2, "两条车道都有（实际 %d）" % cars.size())

	# ---- 1. 每块图层的矩形都得在底图里
	var bad := 0
	var all: Array = []
	all.append_array(wins)
	all.append_array(signs)
	for lane: String in cars.keys():
		all.append_array((cars[lane] as Dictionary)["frames"])
	for item: Dictionary in all:
		var r: Array = item["rect"]
		if int(r[0]) < 0 or int(r[1]) < 0 \
				or int(r[0]) + int(r[2]) > int(size[0]) \
				or int(r[1]) + int(r[3]) > int(size[1]):
			bad += 1
			print("[ganim]   越界 %s %s" % [item.get("file", "?"), r])
	_ok(bad == 0, "%d 块图层全在底图里" % all.size())

	# ---- 2. 声音两个方向各一个
	for p in ["res://audio/sfx/car_pass_l2r.wav", "res://audio/sfx/car_pass_r2l.wav"]:
		_ok(ResourceLoader.exists(p), "有 " + p.get_file())

	await _shot("00_idle", 0.2)

	# ---- 3. 把所有窗切到"另一个状态"
	var sprites: Array = _anim.get("_wins")
	for s: Sprite2D in sprites:
		s.modulate.a = 1.0
	_ok(not sprites.is_empty(), "窗的图层建出来了（%d 个精灵）" % sprites.size())
	await _shot("01_windows_flipped", 0.35)
	for s: Sprite2D in sprites:
		s.modulate.a = 0.0

	# ---- 4. 招牌灭掉
	var sg := _anim.get("_sign_grp") as Node2D
	if sg != null:
		sg.modulate.a = 1.0
	await _shot("02_sign_off", 0.30)
	if sg != null:
		sg.modulate.a = 0.0

	# ---- 5. 车：等后台把纹理载完，再按帧号手动摆
	var waited := 0.0
	while waited < 25.0:
		var ready: Dictionary = _anim.get("_car_ready")
		var done := true
		for k: String in ready.keys():
			if not ready[k]:
				done = false
		if done:
			break
		await get_tree().create_timer(0.25).timeout
		waited += 0.25
	var ready2: Dictionary = _anim.get("_car_ready")
	var loaded := true
	for k: String in ready2.keys():
		if not ready2[k]:
			loaded = false
	_ok(loaded, "两条道的车帧都载完了（等了 %.1f 秒）" % waited)
	for lane: String in cars.keys():
		var n: int = ((cars[lane] as Dictionary)["frames"] as Array).size()
		var got: int = (_anim.get("_car_tex") as Dictionary)[lane].size()
		_ok(got == n, "%s 载了 %d / %d 帧" % [lane, got, n])
		if not loaded:
			continue
		# **手动摆帧**，不等它自己排（那要等半分钟，还未必等到这条道）。
		#
		# 摆之前先把 `_process` 关掉：不关的话下一帧 `_advance_car()` 就按
		# `_car_t` 把帧号推走，手动摆的那一帧当场作废 —— 第一版就是这么
		# 拍出三张"车在画外"的空图（文件名还写着 41 帧）。
		# 连 gate 的 `_process` 一起冻住：底图一直在走 8 字飘移，
		# 不冻的话「有车 / 无车」两张的差全是位移，什么都比不出来
		_gate.set_process(false)
		_anim.set_process(false)
		_anim.set("_car_lane", lane)
		var car := _anim.get("_car") as Sprite2D
		car.visible = false
		await _shot("03_car_%s_none" % lane, 0.10)
		var without := _grab()
		car.visible = true
		for k in 3:
			var idx: int = int(float(n - 1) * (0.2 + 0.3 * k))
			_anim.call("_show_car_frame", idx)
			print("[ganim]   %s#%d  pos %s  tex %s  vis %s  mod %.2f"
					% [lane, idx, car.position,
					   car.texture.get_size() if car.texture != null else "无",
					   car.visible, car.modulate.a])
			await _shot("03_car_%s_%d" % [lane, idx], 0.18)
			if k == 0:
				# **画面必须真的变了**。位置、纹理、visible 全对，车照样可能
				# 一个像素都没画出来（图层没导入、alpha 全 0、被挡住……），
				# 而那些属性一个都测不出来。冻住飘移之后拍"有车/无车"两张
				# 一比，是唯一能把这件事钉死的办法。
				_ok(_differs(without, _grab()) > 2000,
						"%s 的车真的画在屏幕上了" % lane)
		car.visible = false
		_anim.set("_car_lane", "")
		_anim.set_process(true)
		_gate.set_process(true)

	# ---- 6. 呼吸光：**拍两张不同相位**，一样就是没在动
	var glow: Array = _anim.get("_glow")
	_ok(not glow.is_empty(), "呼吸光建出来了（%d 处）" % glow.size())
	var a0: float = (glow[0] as Sprite2D).modulate.a if not glow.is_empty() else 0.0
	await _shot("04_breathe_a", 2.2)
	var a1: float = (glow[0] as Sprite2D).modulate.a if not glow.is_empty() else 0.0
	_ok(absf(a1 - a0) > 0.0005, "呼吸光真的在变（%.4f -> %.4f）" % [a0, a1])

	if bg != null:
		print("[ganim] bg scale %.4f  anim 子节点 %d 个"
				% [bg.scale.x, _anim.get_child_count()])
	print("[ganim] 失败 %d 处" % _fail)
	get_tree().quit(1 if _fail > 0 else 0)


## 当前这一帧的画面
func _grab() -> Image:
	return get_viewport().get_texture().get_image()


## 两张图有多少个像素差得明显
func _differs(a: Image, b: Image) -> int:
	if a == null or b == null or a.get_size() != b.get_size():
		return 0
	var n := 0
	# 隔 4 个像素采一次就够了 —— 要的是"有没有变"，不是精确面积
	for y in range(0, a.get_height(), 4):
		for x in range(0, a.get_width(), 4):
			var ca := a.get_pixel(x, y)
			var cb := b.get_pixel(x, y)
			if absf(ca.r - cb.r) + absf(ca.g - cb.g) + absf(ca.b - cb.b) > 0.08:
				n += 1
	return n * 16


func _shot(nm: String, wait: float) -> void:
	await get_tree().create_timer(wait).timeout
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.save_png("user://ganim_%s.png" % nm)
	print("[ganim] shot %s" % nm)
