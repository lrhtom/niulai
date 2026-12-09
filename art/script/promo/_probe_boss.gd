extends Node

## 探针：老板结局那一屏（2026-09-10 重做：警车 / 警戒带 / 踱步的警察 / CEO 办公室铭牌）
##
##     python art/script/run_isolated.py res://art/script/promo/_probe_boss.tscn -- zh_CN 张三丰
##     python art/script/run_isolated.py res://art/script/promo/_probe_boss.tscn -- en Tom
##
## ## 必须跑在临时 user 目录里
##
## 这一屏 `_ready()` 就调 `PlayersData.win_boss()`（兜底），而且探针要切语言
## （写 settings.cfg）—— 直接跑就是在玩家的真存档上记一次老板结局。
## `run_isolated.py` 给 Godot 换了 APPDATA，user 目录整个落在 `%APPDATA%/niulai_probe/` 里面；
## 这里开头再查一道（路径里要有 `/niulai_probe/` 这一段），对不上就拒绝跑。
## 另外照自爆那个探针的做法换到 9 号位（只在内存里），双保险。
##
## ## 查什么（按字幕一句一句推进，每一拍拍一张）
##
##   · 图层都载进来了：断电七层 / 三张光 / 带子四张 / 车的帧 / 警察图集 / 深度图 / 办公室两张
##   · 第 2 句：车开进来、刹停、四个人下车；警灯真的在楼上闪（两个时刻截图不一样）
##   · 第 3 句：带子拉上了、四个人都在自己的活动区里、楼亮了几层
##   · 第 4 句：六楼灭了
##   · 一半：办公室淡进来的同时门口淡出（中间拍一张两场叠着的）；灯亮；铭牌上是这个名字
##   · **不翻最后一句**（翻完会切场景）
##   · 帧率：2560x1600 的 SubViewport 里跑多快

const SCENE := "res://ending/you are boss.tscn"
const GUARD := "niulai_probe"
const SCRATCH := 9
const TIMEOUT := 420.0

var _vp: SubViewport
var _sc: Node
var _out := "user://boss"
var _loc := "zh_CN"
var _who := "张三丰"
var _ok := 0
var _bad := 0
var _ms0 := 0
var _fr0 := 0
var _worst := 0            ## 最慢的一帧（毫秒）
var _worst_t := 0.0        ## 它发生在这一屏的第几秒
var _last_ms := 0


func _ready() -> void:
	var dir := OS.get_user_data_dir().replace("\\", "/")
	if not dir.contains("/" + GUARD + "/"):
		printerr("[boss] 拒绝跑：user 目录是 %s，不在 %s 里面。走 art/script/run_isolated.py"
				% [dir, GUARD])
		get_tree().quit(2)
		return
	var a := OS.get_cmdline_user_args()
	if a.size() > 0:
		_loc = a[0]
	if a.size() > 1:
		_who = a[1]
	_out = "user://boss_%s" % _loc
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	get_tree().create_timer(TIMEOUT).timeout.connect(func() -> void:
		print("[boss] TIMEOUT")
		get_tree().quit(2))
	PlayersData.slot = SCRATCH
	PlayersData.data = PlayersData.DEFAULT.duplicate(true)
	PlayersData.data["name"] = _who
	I18n.set_locale(_loc)

	_vp = SubViewport.new()
	_vp.size = Vector2i(
			int(ProjectSettings.get_setting("display/window/size/viewport_width", 2560)),
			int(ProjectSettings.get_setting("display/window/size/viewport_height", 1600)))
	_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_vp.handle_input_locally = true
	add_child(_vp)
	DirAccess.make_dir_recursive_absolute(_out)
	_run()


func _run() -> void:
	var ps := load(SCENE) as PackedScene
	_check("载得进 you are boss.tscn", ps != null)
	if ps == null:
		_finish()
		return
	_sc = ps.instantiate()
	_vp.add_child(_sc)
	await _wait(6)
	_ms0 = Time.get_ticks_msec()
	_fr0 = Engine.get_process_frames()

	# ---- 图层
	_check("断电七层", (_sc.get("_dark") as Array).size() == 7,
			"%d" % (_sc.get("_dark") as Array).size())
	_check("三张光（车灯 / 红 / 蓝）", (_sc.get("_rl") as Dictionary).size() == 3)
	_check("带子本体 + 三张光", _sc.get("_tape") != null
			and (_sc.get("_tape_rl") as Dictionary).size() == 3)
	var nf := (_sc.get("_car_tex") as Array).size()
	_check("车的帧", nf >= 50, "%d 帧" % nf)
	_check("警察图集 + 深度图", _sc.get("cop_amb") != null and _sc.get("cop_key") != null
			and _sc.get("depth_tex") != null)
	var cops: Array = _sc.get("cops")
	_check("四个警察", cops.size() == 4, "%d" % cops.size())
	_check("办公室两张", (_sc.get("_ob") as Sprite2D).texture != null
			and (_sc.get("_olit") as Sprite2D).texture != null)
	_check("铭牌在", _sc.get("_plate") != null)

	var ty: Node = null
	while ty == null or int(ty.call("at")) < 0:
		await _wait(2)
		ty = _sc.get("_typer")
	await _sec(1.2)
	var s0 := await _shot("00_line1_dark")
	_check("第一句：还没有车", not bool((_sc.get("_car") as Sprite2D).visible))

	# ---- 第 2 句：车来了
	ty.call("_next")
	await _sec(1.5)
	await _shot("01_glimmer")
	var glim := float(_sc.get("_raid"))
	_check("车进画之前楼上已经有红蓝", glim > 0.05 and glim < 0.5, "raid=%.2f" % glim)
	var gl := float(_sc.get("GLIMMER"))
	await _sec(gl - 1.5 + 1.3)
	var s_drive := await _shot("02_car_driving")
	_check("车在画里（开着）", bool((_sc.get("_car") as Sprite2D).visible)
			and not bool(_sc.get("_parked")))
	await _sec(3.4)
	var s_park := await _shot("03_parked_cops_out")
	_check("刹停了", bool(_sc.get("_parked")))
	var out := 0
	for c: Node2D in cops:
		out += int(c.visible)
	_check("四个人都下车了", out == 4, "%d" % out)
	_check("★ 有车 / 没车那两张不一样", _differs(s0, s_park) > 2000,
			"%d" % _differs(s0, s_park))
	await _sec(0.37)
	var s_flash := await _shot("03b_other_flash")
	_check("★ 警灯在楼上闪（隔 0.37 秒两张不一样）", _differs(s_park, s_flash) > 400,
			"%d" % _differs(s_park, s_flash))
	var siren: AudioStreamPlayer = _sc.get("_siren")
	_check("警笛在响（循环）", siren.playing and (siren.stream as AudioStreamWAV).loop_mode
			== AudioStreamWAV.LOOP_FORWARD)

	# ---- 第 3 句：带子 + 搜楼
	ty.call("_next")
	# 暗场那一下（时间过去了）：压到最黑的时候拍一张，整屏要真的暗下去
	await _sec(float(_sc.get("DIP_IN")) + 0.06)
	var s_dip := await _shot("03c_dip")
	_check("★ 第三句暗了一下（截图真的暗）", _mean(s_dip) < _mean(s_flash) * 0.35,
			"%.1f vs %.1f" % [_mean(s_dip), _mean(s_flash)])
	await _sec(1.0)
	_check("带子拉上了", float(_sc.get("_tape_a")) > 0.99)
	var inz := 0
	for c: Node2D in cops:
		inz += int(bool(c.call("in_zone")))
	_check("四个人都在自己的活动区里", inz == 4, "%d" % inz)
	await _sec(2.2)
	await _shot("04_tape_search")
	await _sec(4.0)
	var s_up := await _shot("05_floors_lit")
	var dark: Array = _sc.get("_dark")
	var lit := 0
	for s: Sprite2D in dark:
		lit += int(s.modulate.a < 0.05)
	_check("七层都亮了（搜楼）", lit == 7, "%d 层" % lit)
	# 人在走：同一个人隔几秒位置变了（至少有一个在走）
	var p0: Array = []
	for c: Node2D in cops:
		p0.append(c.get("world"))
	await _sec(3.0)
	var moved := 0
	for i in cops.size():
		if (cops[i].get("world") as Vector2).distance_to(p0[i]) > 0.3:
			moved += 1
	_check("★ 有人在踱步（三秒里挪了位置）", moved >= 1, "%d 个" % moved)

	# ---- 第 4 句：六楼灭灯
	ty.call("_next")
	await _sec(2.4)
	var s6 := await _shot("06_6f_dark")
	var k6 := (_sc.get("_dark_names") as Array).find("6F")
	_check("六楼灭了", k6 >= 0 and (dark[k6] as Sprite2D).modulate.a > 0.95)
	_check("★ 六楼灭灯前后两张不一样", _differs(s_up, s6) > 200, "%d" % _differs(s_up, s6))

	# ---- 一半：交叉淡化到办公室
	ty.call("_next")
	var cross := float(_sc.get("CROSS"))
	await _sec(cross * 0.5)
	await _shot("07_crossfade_mid")
	var st: Dictionary = _sc.call("state")
	_check("交叉淡化中两场都在", bool(st["office"]) and bool(st["street"])
			and float(st["cross"]) > 0.2 and float(st["cross"]) < 0.8,
			"cross=%.2f" % float(st["cross"]))
	await _sec(cross * 0.5 + 0.3)
	await _shot("08_office_dim")
	st = _sc.call("state")
	_check("门口收掉了", not bool(st["street"]))
	await _sec(float(_sc.get("LIGHTS_WAIT")) + float(_sc.get("LIGHTS_UP")) + 0.6)
	var s_lit := await _shot("09_office_lit")
	_check("灯亮了", float(_sc.call("state")["lit"]) > 0.95)
	var pl: Node = _sc.get("_plate")
	var nm_lbl: Label = pl.get("_name")
	_check("铭牌上是这个名字", nm_lbl.text == _who, "「%s」" % nm_lbl.text)
	_check("铭牌头衔按语言", (pl.get("_title") as Label).text == tr("END_BOSS_PLATE"),
			"「%s」" % (pl.get("_title") as Label).text)
	_check("警笛淡掉了", not siren.playing or siren.volume_db < -40.0)

	# ---- 推镜 + 反光
	ty.call("_next")
	ty.call("_next")
	await _sec(0.45)
	await _shot("10_plate_glint")
	await _sec(6.0)
	var s_push := await _shot("11_pushed_in")
	_check("★ 镜头在往前推（隔几秒两张不一样）", _differs(s_lit, s_push) > 800,
			"%d" % _differs(s_lit, s_push))
	_check("没翻到最后一句", int(ty.call("at")) < int(ty.call("line_count")) - 1)
	_finish()


func _finish() -> void:
	var ms := Time.get_ticks_msec() - _ms0
	var fr := Engine.get_process_frames() - _fr0
	if ms > 0:
		print("[boss] 实际 %.1f fps（%d 帧 / %.1f 秒，2560x1600 SubViewport）"
				% [fr * 1000.0 / float(ms), fr, ms / 1000.0])
	print("[boss] 最慢的一帧 %d 毫秒（t=%.2f 秒；截图那几帧不算）" % [_worst, _worst_t])
	print("[boss] === %d 通过 / %d 失败 ===   图 -> %s"
			% [_ok, _bad, ProjectSettings.globalize_path(_out)])
	get_tree().quit(1 if _bad > 0 else 0)


# ---------------------------------------------------------------- 工具
## 等这一屏自己的时钟走过 `s` 秒（`--fixed-fps 60` 下 = 60 帧一秒）。
func _sec(s: float) -> void:
	var t0 := float(_sc.get("_t"))
	var guard := 0
	var ms := Time.get_ticks_msec()
	while float(_sc.get("_t")) < t0 + s and guard < 20000:
		await get_tree().process_frame
		guard += 1
		# 最慢的一帧：头一回画警察 / 头一回换场的时候有没有卡一下（着色器现编）
		var nowf := Time.get_ticks_msec()
		if _last_ms > 0 and nowf - _last_ms > _worst:
			_worst = nowf - _last_ms
			_worst_t = float(_sc.get("_t"))
		_last_ms = nowf
		# 卡住的时候看得出卡在哪儿：每 120 帧报一次真实耗时（正常 ~2.5 秒）
		if guard % 120 == 0:
			var now := Time.get_ticks_msec()
			if now - ms > 6000:
				print("[boss]   ...慢：t=%.2f  这 120 帧用了 %.1f 秒" % [float(_sc.get("_t")),
						(now - ms) / 1000.0])
			ms = now


func _wait(n: int) -> void:
	for _i in n:
		await get_tree().process_frame


func _shot(nm: String) -> Image:
	await RenderingServer.frame_post_draw
	var img := _vp.get_texture().get_image()
	img.save_png("%s/%s.png" % [_out, nm])
	_last_ms = 0
	print("[boss] %-22s t=%.2f" % [nm, float(_sc.get("_t"))])
	return img


func _differs(a: Image, b: Image) -> int:
	if a == null or b == null:
		return 0
	var n := 0
	var w := mini(a.get_width(), b.get_width())
	var h := mini(a.get_height(), b.get_height())
	for y in range(0, h, 4):
		for x in range(0, w, 4):
			var ca := a.get_pixel(x, y)
			var cb := b.get_pixel(x, y)
			if absf(ca.r - cb.r) + absf(ca.g - cb.g) + absf(ca.b - cb.b) > 0.12:
				n += 1
	return n


## 一张图的平均亮度（0..255，抽样）。
func _mean(img: Image) -> float:
	var s := 0.0
	var n := 0
	for y in range(0, img.get_height(), 16):
		for x in range(0, img.get_width(), 16):
			var c := img.get_pixel(x, y)
			s += (c.r + c.g + c.b) / 3.0
			n += 1
	return s / maxf(1.0, float(n)) * 255.0


func _check(what: String, cond: bool, extra := "") -> void:
	if cond:
		_ok += 1
		print("  ok   %-40s %s" % [what, extra])
	else:
		_bad += 1
		print("  FAIL %-40s %s" % [what, extra])
