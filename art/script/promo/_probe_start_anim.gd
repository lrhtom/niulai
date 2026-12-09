extends Node3D

## 探针：电梯厅（start.tscn）动起来 —— code/start_anim.gd
##
##     python art/script/gdlock.py -- D:/destop/Godot_v4.7.1-stable_win64.exe \
##         --path D:/godot/project/exp --headless \
##         res://art/script/promo/_probe_start_anim.tscn
##
## 带窗口拍照（灯最亮 / 灯最暗 / 电梯运行中 / 有人经过）：
##
##     python art/script/gdlock.py -- D:/destop/Godot_v4.7.1-stable_win64.exe \
##         --path D:/godot/project/exp --resolution 1280x800 --position 0,0 \
##         res://art/script/promo/_probe_start_anim.tscn -- shots
##
## 图落在 `user://startanim/`。
##
## ## `-- dead` 是这个探针的**自检**
##
## 加上它就把 `anim` 的 `_process` 关掉（等于"效果没做"），所有
## 「真的在变」那几条必须**全红**。做完功能顺手跑一遍 `-- dead`，
## 红了才说明这个探针是真的在测，不是在自说自话。
##
## ## 这一屏不碰存档
##
## 只读 `PlayersData.get_v("night")`（楼层解锁）和 `has_rank`，一个字都不写，
## 所以不用走 run_isolated.py 换 APPDATA。**也不点任何热点**
## （memory/probe-viewport-eats-clicks：探针点到界面是真的会点下去的）——
## 电梯全程用 `board_at()` / `pick()` 直接驱动状态机。

const SCENE := "res://start.tscn"
const ANIM := preload("res://code/start_anim.gd")
const ELE := preload("res://code/elevator.gd")
const TIMEOUT := 150.0

var _ok := 0
var _bad := 0
var _shots := false
var _dead := false

var _root: Node3D
var _anim: Node3D
var _ele: ELE            ## 钉成电梯那个脚本的类型，state / floor_at 编译期就查得出来
var _player: Node3D
var _cam: Camera3D


func _ready() -> void:
	if name != "runner":
		var r := Node3D.new()
		r.name = "runner"
		r.set_script(get_script())
		var args := OS.get_cmdline_user_args()
		r.set("_shots", "shots" in args and DisplayServer.get_name() != "headless")
		r.set("_dead", "dead" in args)
		get_tree().root.add_child.call_deferred(r)
		get_tree().create_timer(TIMEOUT).timeout.connect(func() -> void:
			print("[startanim] TIMEOUT")
			get_tree().quit(2))
		return
	_run()


func _check(what: String, cond: bool, extra := "") -> void:
	if cond:
		_ok += 1
		print("  ok   %-48s %s" % [what, extra])
	else:
		_bad += 1
		print("  错!  %-48s %s" % [what, extra])


func _wait(s: float) -> void:
	await get_tree().create_timer(s).timeout


func _grab() -> Image:
	await RenderingServer.frame_post_draw
	return get_viewport().get_texture().get_image()


func _save(img: Image, nm: String) -> void:
	DirAccess.make_dir_recursive_absolute(
			ProjectSettings.globalize_path("user://startanim"))
	var p := "user://startanim/%s.png" % nm
	img.save_png(p)
	print("  [shot] %s" % ProjectSettings.globalize_path(p))


## 一张截图在某个矩形里的平均亮度（0..1）
func _mean(a: Image, r: Rect2i) -> float:
	var s := 0.0
	var n := 0
	for y in range(r.position.y, r.end.y, 2):
		for x in range(r.position.x, r.end.x, 2):
			var c := a.get_pixel(x, y)
			s += c.r + c.g + c.b
			n += 1
	return s / float(maxi(1, n) * 3)


## 两张截图在某个矩形（截图像素）里的平均差（0..1）
func _diff(a: Image, b: Image, r: Rect2i) -> float:
	var s := 0.0
	var n := 0
	for y in range(r.position.y, r.end.y, 2):
		for x in range(r.position.x, r.end.x, 2):
			var ca := a.get_pixel(x, y)
			var cb := b.get_pixel(x, y)
			s += absf(ca.r - cb.r) + absf(ca.g - cb.g) + absf(ca.b - cb.b)
			n += 1
	return s / float(maxi(1, n) * 3)


# ============================================================================
func _run() -> void:
	print("[startanim] 电梯厅 · 楼层指示 / 灯呼吸 / 走廊人影%s"
			% ("   【-- dead：效果已停，下面那几条该全红】" if _dead else ""))
	# **不用 change_scene_to_file**：直接挂在 root 底下，省掉一次场景切换，
	# 也不会把当前场景换走（探针自己就是当前场景）。
	_root = (load(SCENE) as PackedScene).instantiate() as Node3D
	add_child(_root)
	await get_tree().process_frame
	await get_tree().process_frame
	_anim = _root.get_node_or_null(^"anim") as Node3D
	_ele = _root.get_node_or_null(^"elevator") as ELE
	_player = _root.get_node_or_null(^"player") as Node3D
	_cam = _root.get_node_or_null(^"player/head/cam") as Camera3D
	_check("start.tscn 底下有 anim", _anim != null)
	_check("anim 挂的是 start_anim.gd", _anim != null and _anim.get_script() == ANIM)
	if _anim == null or _ele == null:
		return _end()
	# 鼠标还给人（roam.gd 的 _ready 会抢过去 capture），并冻住走路 / 转视角，
	# 免得桌上真鼠标一动就把截图晃掉（memory/godot-verify-loop 最后那节）。
	if _player != null and _player.has_method(&"set_active"):
		_player.call(&"set_active", false)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if _dead:
		_anim.set_process(false)

	_t_setup()
	await _t_breath()
	await _t_flicker()
	await _t_indicator()
	await _t_passby()
	if _shots:
		await _shots_run()
	_end()


# ============================================================================
#  收灯：收对了没有
# ============================================================================
func _t_setup() -> void:
	var lights: Array = _anim.get("_lights")
	var pool: PackedInt32Array = _anim.get("_flick_pool")
	var mats: Array = _anim.get("_t_mat")
	_check("收到 9 盏灯（6 管 + 电梯筒灯 + 轿厢灯 + 回家暖灯）",
			lights.size() == 9, str(lights.size()))
	_check("6 根日光灯都进了抖动池", pool.size() == 6, str(pool.size()))
	var paired := 0
	for i in pool:
		if mats[int(i)] != null:
			paired += 1
	_check("6 根管子都按位置配上了自发光亮条", paired == 6, "%d/6" % paired)
	# 轿厢那盏的亮条是 .tscn 里的 elevator/car/lamp（指名给的，不靠位置猜）
	var lamp := _root.get_node_or_null(^"elevator/car/lamp") as MeshInstance3D
	_check("轿厢顶灯板拿到了自己那份材质",
			lamp != null and lamp.material_override != null)
	# 应急绿**一盏都不许进来**
	var names: Array[String] = []
	for l in lights:
		names.append(String((l as Node).name))
	_check("两盏应急绿没被收进去（应急灯不呼吸）",
			not ("exit_green" in names) and not ("exit_green_quit" in names),
			", ".join(names))


# ============================================================================
#  呼吸
# ============================================================================
func _t_breath() -> void:
	var lights: Array = _anim.get("_lights")
	var base: PackedFloat32Array = _anim.get("_l_base")
	var mats: Array = _anim.get("_t_mat")
	var tbase: PackedFloat32Array = _anim.get("_t_base")
	var pool: PackedInt32Array = _anim.get("_flick_pool")
	var i := int(pool[0])
	var l := lights[i] as Light3D
	var m := mats[i] as StandardMaterial3D
	var green := _root.get_node_or_null(^"lights/exit_green") as Light3D
	var g0 := green.light_energy

	# **别让随机那一下抖动插进来**：测的是呼吸，抖起来会把幅度顶穿
	_anim.set("_flick_wait", 999.0)
	_anim.set("_pass_wait", 999.0)
	var lo := 9.0
	var hi := -9.0
	var blo := 9.0
	var bhi := -9.0
	var mlo := 9.0
	var mhi := -9.0
	var gmove := 0.0
	var t := 0.0
	while t < 9.0:
		await get_tree().process_frame
		t += get_process_delta_time()
		var b := float(_anim.get("breath"))
		blo = minf(blo, b)
		bhi = maxf(bhi, b)
		lo = minf(lo, l.light_energy)
		hi = maxf(hi, l.light_energy)
		if m != null:
			mlo = minf(mlo, m.emission_energy_multiplier)
			mhi = maxf(mhi, m.emission_energy_multiplier)
		gmove = maxf(gmove, absf(green.light_energy - g0))
	_check("呼吸波在 0..1 之间", blo >= -1e-4 and bhi <= 1.0 + 1e-4,
			"%.3f..%.3f" % [blo, bhi])
	_check("呼吸波真的在起伏（走了大半个行程）", bhi - blo > 0.55,
			"%.3f" % (bhi - blo))
	var b0 := base[i]
	_check("日光灯能量压在 (基准×%.2f, 基准] 里" % (1.0 - ANIM.BREATH),
			lo >= b0 * (1.0 - ANIM.BREATH) - 1e-3 and hi <= b0 + 1e-3,
			"%.4f..%.4f  基准 %.4f" % [lo, hi, b0])
	_check("日光灯能量真的在变（幅度过了一半）",
			hi - lo > b0 * ANIM.BREATH * 0.5, "%.4f" % (hi - lo))
	_check("亮条自发光跟着灯一起变", mhi - mlo > tbase[i] * ANIM.BREATH * 0.5,
			"%.4f..%.4f" % [mlo, mhi])
	_check("应急绿一动不动", gmove < 1e-5, "%.6f" % gmove)
	# 九盏各有各的相位：同一刻九个系数不该一样
	var k: Array[float] = []
	for j in lights.size():
		k.append((lights[j] as Light3D).light_energy / base[j])
	var kspread := 0.0
	for a in k:
		for b in k:
			kspread = maxf(kspread, absf(a - b))
	_check("九盏灯相位错开（同一刻系数不一样）", kspread > 0.01,
			"%.4f" % kspread)


# ============================================================================
#  抖一下
# ============================================================================
func _t_flicker() -> void:
	var lights: Array = _anim.get("_lights")
	var base: PackedFloat32Array = _anim.get("_l_base")
	_anim.set("_pass_wait", 999.0)
	_anim.call(&"flicker_now", 0)          # 钉死第 0 盏，好取样
	var l := lights[0] as Light3D
	_check("抖：flick_i 指着第 0 盏", int(_anim.get("flick_i")) == 0,
			str(_anim.get("flick_i")))
	# **整串取最小值，不是"抖完之后量一下"**：一下最短才 45 毫秒，
	# 带窗口跑一帧可能就 30 毫秒 —— 固定等两帧去量，运气不好那一下已经过去了，
	# 量到的是亮着的那一档（第一版就这么红过一次）。
	# 一串最长 = 3 下 × (0.105 暗 + 0.18 亮) ≈ 0.9 秒
	var dip := 9.0
	var other := 9.0
	var t := 0.0
	while t < 2.5 and int(_anim.get("flick_i")) >= 0:
		await get_tree().process_frame
		t += get_process_delta_time()
		dip = minf(dip, l.light_energy / base[0])
		# 别的灯不许跟着抖（材质和能量都是一盏一份的）
		other = minf(other, (lights[1] as Light3D).light_energy / base[1])
	_check("抖：那一盏掉到基准的一半以下", dip < 0.5, "%.3f" % dip)
	_check("抖：隔壁那盏没跟着抖（一盏一份）", other > 1.0 - ANIM.BREATH - 1e-3,
			"%.3f" % other)
	_check("抖：一串在 2.5 秒内抖完自己收了", int(_anim.get("flick_i")) < 0,
			"%.2f 秒" % t)
	_check("抖：收完系数回到 1", is_equal_approx(float(_anim.get("flick")), 1.0),
			str(_anim.get("flick")))
	_check("抖：那一盏亮回基准附近", l.light_energy > base[0] * (1.0 - ANIM.BREATH) - 1e-3,
			"%.4f / %.4f" % [l.light_energy, base[0]])
	_anim.set("_flick_wait", 999.0)


# ============================================================================
#  门外楼层指示：跟状态机走
# ============================================================================
func _t_indicator() -> void:
	var lbl := _anim.get_node_or_null(^"ind_num") as Label3D
	var up := _anim.get_node_or_null(^"ind_up") as MeshInstance3D
	var dn := _anim.get_node_or_null(^"ind_dn") as MeshInstance3D
	_check("门外指示屏三件都建起来了",
			lbl != null and up != null and dn != null)
	if lbl == null:
		return
	# 屏在门楣上方、在电梯门正前方（别摆到墙里去了）
	_check("指示屏摆在门楣上方（y > 2.3）", lbl.global_position.y > 2.3,
			"%.3f" % lbl.global_position.y)
	_check("指示屏在后墙内表面这一侧（z > -5.45）",
			lbl.global_position.z > -5.45, "%.3f" % lbl.global_position.z)
	_check("停着的时候写当前层 = 出发层 1F",
			String(_anim.get("ind_code")) == "1F" and lbl.text == "1F",
			"%s / %s" % [_anim.get("ind_code"), lbl.text])
	_check("停着的时候两个箭头都不亮",
			not up.visible and not dn.visible and int(_anim.get("ind_dir")) == 0)

	# ---- 状态机：CLOSED -> OPENING -> OPEN -> CLOSING -> RIDING
	_check("一开始门是关的（CLOSED）", _ele.state == ELE.CLOSED,
			str(_ele.state))
	var ok := _ele.request_open()
	await get_tree().process_frame
	_check("按外面的 START：叫得动电梯（OPENING）",
			ok and _ele.state == ELE.OPENING, str(_ele.state))
	await _wait(ELE.DOOR_TIME + 0.5)
	_check("门开完了（OPEN）", _ele.state == ELE.OPEN, str(_ele.state))
	# 人走进车厢（不点任何界面，直接摆位置）
	if _player != null and _player.has_method(&"place"):
		_player.call(&"place", ELE.CAR_MID, ELE.CAR_FACE)
	await _wait(0.3)
	var t := 0.0
	while t < ELE.HOLD + ELE.DOOR_TIME + 2.0 and _ele.state != ELE.RIDING:
		await get_tree().process_frame
		t += get_process_delta_time()
	_check("人进车厢、门自己关上 -> RIDING", _ele.state == ELE.RIDING,
			"%s（等了 %.1f 秒）" % [_ele.state, t])
	if _ele.state != ELE.RIDING:
		return

	# ---- 下行：1F -> B1
	await _ride("f_b1", "B1", -1, dn, up, lbl)
	# ---- 上行：B1 -> 1F（1F 永远开着，不看夜数）
	await _ride("f_1f", "1F", 1, up, dn, lbl)


## 按一颗楼层键，跟着跑完一趟，一路核对指示屏。
## `lit` 是这一趟**该亮**的那个箭头，`dark` 是该灭的那个。
func _ride(key: String, code: String, dir: int, lit: MeshInstance3D,
		dark: MeshInstance3D, lbl: Label3D) -> void:
	var from := _ele.floor_at
	_ele.pick(key)
	await get_tree().process_frame
	await get_tree().process_frame
	_check("按 %s：电梯跑起来了（MOVING）" % key,
			_ele.state == ELE.MOVING, str(_ele.state))
	_check("按 %s：箭头指对方向（%+d）" % [key, dir],
			int(_anim.get("ind_dir")) == dir and lit.visible and not dark.visible,
			str(_anim.get("ind_dir")))
	# 一路上每一帧：屏上的字必须 == CODES[状态机的 floor_at]
	var mismatch := 0
	var seen := {}
	var t := 0.0
	var arrow_off := 0
	while t < 12.0 and _ele.state == ELE.MOVING:
		await get_tree().process_frame
		t += get_process_delta_time()
		var want: String = String(ELE.CODES[_ele.floor_at])
		if lbl.text != want:
			mismatch += 1
		seen[want] = true
		# **必须再问一次 state**：while 的条件是在 await **之前**判的，
		# 等回来的这一帧电梯很可能已经到站了（箭头本来就该在那一帧灭）。
		# 不重判的话每趟都会白记一帧"箭头灭了"。
		if _ele.state == ELE.MOVING and not lit.visible:
			arrow_off += 1
	_check("跑 %s：读数全程跟状态机的 floor_at 对得上" % code, mismatch == 0,
			"对不上 %d 帧" % mismatch)
	_check("跑 %s：箭头一路亮到停稳" % code, arrow_off == 0,
			"灭了 %d 帧" % arrow_off)
	_check("跑 %s：读数真的跳过（%d -> %d，看见 %d 个楼层）"
			% [code, from, _ele.floor_at, seen.size()],
			seen.size() >= absi(_ele.floor_at - from) + 1, str(seen.keys()))
	await _wait(0.2)
	_check("到 %s：停在 ARRIVED" % code, _ele.state == ELE.ARRIVED,
			str(_ele.state))
	_check("到 %s：屏上写着 %s" % [code, code],
			String(_anim.get("ind_code")) == code and lbl.text == code,
			"%s / %s" % [_anim.get("ind_code"), lbl.text])
	_check("到 %s：箭头灭了" % code,
			int(_anim.get("ind_dir")) == 0 and not lit.visible)


# ============================================================================
#  走廊上有人经过
# ============================================================================
func _t_passby() -> void:
	var body := _anim.get_node_or_null(^"passer") as MeshInstance3D
	var spill := _anim.get_node_or_null(^"passer_spill") as OmniLight3D
	_check("人影 + 光斑两件都建起来了", body != null and spill != null)
	if body == null or spill == null:
		return
	_check("人影只投影、自己不上屏",
			body.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY,
			str(body.cast_shadow))
	_check("光斑不开阴影（开了每帧重渲 cubemap）", not spill.shadow_enabled)
	_check("没人经过的时候两件都是藏着的、光是 0",
			not body.visible and not spill.visible
			and is_equal_approx(spill.light_energy, 0.0))
	_anim.call(&"passby_now", 1)          # 钉死左往右
	await get_tree().process_frame
	_check("来人了：两件都露面", body.visible and spill.visible)
	var x0 := body.position.x
	var xmax := x0
	var emax := 0.0
	var t := 0.0
	while t < ANIM.PASS_DUR.y + 2.0 and float(_anim.get("pass_u")) >= 0.0:
		await get_tree().process_frame
		t += get_process_delta_time()
		xmax = maxf(xmax, body.position.x)
		emax = maxf(emax, spill.light_energy)
		if not is_equal_approx(spill.position.x, body.position.x):
			emax = -99.0                  # 光斑没跟着人走
	_check("人从左走到右（x %.2f -> %.2f）" % [x0, xmax],
			absf(x0 - ANIM.PASS_X.x) < 1e-3
			and absf(xmax - ANIM.PASS_X.y) < 1e-3, "%.3f" % xmax)
	_check("光斑中途亮起来过（峰值 > 一半）", emax > ANIM.PASS_SPILL_E * 0.5,
			"%.3f" % emax)
	_check("走完了：两件收回去、光归 0",
			not body.visible and not spill.visible
			and is_equal_approx(spill.light_energy, 0.0)
			and float(_anim.get("pass_u")) < 0.0,
			"%.2f 秒" % t)
	_check("走一趟用了 %.1f~%.1f 秒" % [ANIM.PASS_DUR.x, ANIM.PASS_DUR.y],
			t > ANIM.PASS_DUR.x - 0.4 and t < ANIM.PASS_DUR.y + 0.6, "%.2f" % t)
	_check("下一个人还在排队（_pass_wait 在数）",
			float(_anim.get("_pass_wait")) > 0.0, str(_anim.get("_pass_wait")))


# ============================================================================
#  带窗口：亲眼看五张
# ============================================================================
## 两个机位：
##
##   全屋   站在屋子中段侧身看安全出口那一边 —— 天花上的灯管、后墙、
##          雕像、货架全在画面里。**呼吸和人影必须在这个机位拍**：
##          呼吸压的是六根灯管，对着电梯门那个机位里它们一根都看不见，
##          整幅平均只差千分之一，等于什么都没测到（第一版就这么红的）。
##   门口   正对电梯门、稍微抬头 —— 门楣上那块指示屏拍这个。
##
## 呼吸那两张是**手摆 `_clock`** 摆出来的：先扫一遍时间轴找"九盏加起来
## 最亮 / 最暗"那两刻，再调**真代码那条路**（`_process(0.0)`）去摆，
## 不是另写一份算法糊弄自己。
func _shots_run() -> void:
	if _player == null or _cam == null:
		return
	_anim.set_process(false)
	var head := _player.get_node_or_null(^"head") as Node3D
	# 全屋机位。yaw 取正 = 往 -X 那边转（Godot 里 rotation.y = 0 朝 -Z）。
	# 人影走后墙左半边，这个机位正对着那一段。
	var wide := func() -> void:
		_player.call(&"place", Vector3(1.30, 0.0, -1.70), 0.62)
		if head != null:
			head.rotation.x = 0.02
	# 深处机位：背对电梯望向屋子那一头，**两排灯管都在头顶**。
	# 呼吸压的就是那六根，拍这个机位才看得见（对着电梯门拍是一根都看不见的）。
	var deep := func() -> void:
		_player.call(&"place", Vector3(1.15, 0.0, -4.20), PI)
		if head != null:
			head.rotation.x = 0.12
	# 门口机位
	var door := func() -> void:
		_player.call(&"place", Vector3(1.15, 0.0, -2.05), 0.0)
		if head != null:
			head.rotation.x = 0.20
	deep.call()
	await _wait(3.6)                       # 等 start.gd 那 3 秒黑幕淡完

	var base: PackedFloat32Array = _anim.get("_l_base")
	var lights: Array = _anim.get("_lights")
	var phase: PackedFloat32Array = _anim.get("_l_phase")
	# 扫一遍时间轴，找"九盏加起来最亮 / 最暗"那两刻
	var t_hi := 0.0
	var t_lo := 0.0
	var s_hi := -1.0
	var s_lo := 1e9
	for i in 4000:
		var t := float(i) * 0.05
		var s := 0.0
		for j in lights.size():
			s += 1.0 - ANIM.BREATH * _anim.call(&"_breath_at", t + phase[j])
		if s > s_hi:
			s_hi = s
			t_hi = t
		if s < s_lo:
			s_lo = s
			t_lo = t
	var put := func(t: float) -> void:
		_anim.set("_clock", t)
		_anim.set("_flick_wait", 999.0)
		_anim.set("_pass_wait", 999.0)
		_anim.call(&"_process", 0.0)

	# ---- 呼吸：最亮 / 最暗各一张（深处机位，两排灯管都在画面里）
	deep.call()
	await _wait(0.3)
	put.call(t_hi)
	await _wait(0.25)
	var bright := await _grab()
	_save(bright, "00_breath_bright")
	var e_hi: float = (lights[0] as Light3D).light_energy
	put.call(t_lo)
	await _wait(0.25)
	var dim := await _grab()
	_save(dim, "01_breath_dim")
	var w := bright.get_width()
	var h := bright.get_height()
	var full := Rect2i(0, 0, w, h)
	var d := _diff(bright, dim, full)
	# **判据要有方向**：光靠"两张不一样"证明不了是**变暗**了。
	# 门槛给得低 —— 压的是 6% 的灯能量，而屋里还有环境光、雾、应急绿托底，
	# 落到屏幕上的平均差本来就是千分之几（拍脑袋写 0.0015 会白红一次）。
	var m_hi := _mean(bright, full)
	var m_lo := _mean(dim, full)
	_check("截图：灯最暗那一张整幅真的更暗", m_lo < m_hi,
			"亮 %.4f > 暗 %.4f" % [m_hi, m_lo])
	_check("截图：两张确实不是同一帧", d > 0.0004, "%.4f" % d)
	_check("截图：两张的灯能量确实不同",
			absf(e_hi - (lights[0] as Light3D).light_energy) > 1e-4,
			"%.4f / %.4f" % [e_hi, (lights[0] as Light3D).light_energy])

	# ---- 有人经过：没人 / 走到半途各一张（回全屋机位，两张同机位好相减）
	wide.call()
	await _wait(0.3)
	put.call(t_hi)
	await _wait(0.15)
	var rest := await _grab()
	_save(rest, "02_passby_before")
	_anim.call(&"passby_now", 1)
	_anim.set("_pass_len", 6.0)
	_anim.set("_pass_t", 3.0)              # 钉在半途：人正好走到画面中段
	_anim.call(&"_process", 0.0)
	await _wait(0.25)
	var pass_img := await _grab()
	_save(pass_img, "03_passby")
	var dp := _diff(rest, pass_img, full)
	_check("截图：有人经过那一张跟没人时不一样", dp > 0.002, "%.4f" % dp)
	_check("截图：有人经过时那一侧更亮了（光斑）",
			_mean(pass_img, full) > _mean(rest, full),
			"%.4f > %.4f" % [_mean(pass_img, full), _mean(rest, full)])

	# ---- 门外指示屏：停着 / 运行中各一张（门口机位）
	door.call()
	put.call(t_hi)
	await _wait(0.3)
	var lbl := _anim.get_node_or_null(^"ind_num") as Label3D
	var sp := _cam.unproject_position(lbl.global_position)
	var k := float(w) / get_viewport().get_visible_rect().size.x
	var rect := Rect2i(Vector2i(sp * k) - Vector2i(110, 46),
			Vector2i(220, 92)).intersection(full)
	_check("截图：指示屏落在画面里", rect.size.x > 40 and rect.size.y > 20,
			"%s @ %s" % [rect, sp])
	var idle := await _grab()
	_save(idle, "04_ind_idle")

	# 开一趟：直接摆进车厢再按 B1，屏上就该是运行中的样子。
	#
	# **board_at() 会把人搬进车厢**（它本来就是"从别的楼层走回电梯"那条路），
	# 按完楼层键必须把人再摆回门口 —— 不摆回来，这一张拍到的是车厢内壁
	# （第一版就这么翻的车）。电梯在 MOVING 期间不看人在哪儿，
	# 所以中途把人搬走它照跑不误。
	_ele.board_at("1F")
	await get_tree().process_frame
	_ele.pick("f_b1")
	door.call()
	# 电梯自己在跑（elevator.gd 的 _process 没关），anim 要手动刷
	var shot: Image = null
	var t2 := 0.0
	while t2 < 3.0 and _ele.state == ELE.MOVING:
		await get_tree().process_frame
		t2 += get_process_delta_time()
		_anim.call(&"_process", 0.0)
		if t2 > 0.8 and shot == null:
			shot = await _grab()
			_save(shot, "05_ind_moving")
	if shot != null:
		_check("截图：运行中那块指示屏跟停着时不一样",
				_diff(idle, shot, rect) > 0.01,
				"%.4f" % _diff(idle, shot, rect))
		# 屏心该是橙的（R 明显大于 B）—— 建模时给的就是橙红点阵
		var c := shot.get_pixelv(Vector2i(sp * k))
		_check("截图：指示屏是橙的（R > B）", c.r > c.b + 0.2, str(c))


func _end() -> void:
	print("[startanim] === %d 通过 / %d 失败 ===" % [_ok, _bad])
	get_tree().quit(0 if _bad == 0 else 1)
