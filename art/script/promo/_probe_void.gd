extends Node

## 探针：B2 中间那只 agent 牛来 -> 全黑空间 -> 一句话跟着声音打出来 -> 碎裂声闪 -> 黑
##
##     python art/script/run_isolated.py res://art/script/promo/_probe_void.tscn -- zh_CN
##     python art/script/run_isolated.py res://art/script/promo/_probe_void.tscn -- en
##
## 走单独的 user 目录（run_isolated.py 换 APPDATA，落在 `%APPDATA%/niulai_probe/` 里面）：
## 这一段本身不写盘，但探针要在内存里把 `agent` 设成 true、要切语言
## （写 settings.cfg）—— 万一哪儿顺手存了一次档，落在临时目录里就无所谓。
##
## ## 查什么
##
##   · B2：没买 agent -> 中间那只**没有**热区；买了 -> 有，而且摆在 AGENT_RECT 那一块
##   · 黑屏：进来先黑、没字
##   · **字跟着声音**：第一个词说完时只露出第一个词；逗号那段停顿里字停在第一行末尾、
##     不往下走；最后一个词说完字全出来
##   · 字打完 2 秒后碎裂声响、第一下爆点整屏闪
##   · 碎完：字没了、纯黑
##   · 不等它切去 boss 战就收工（切场景会把探针自己换掉）；切过去那一下归 `_probe_boss_open` 查

const GUARD := "niulai_probe"
const SCRATCH := 9
const TIMEOUT := 180.0
const DATA := preload("res://code/floor_b2/agent_void_data.gd")

var _vp: SubViewport
var _sc: Node
var _loc := "zh_CN"
var _out := "user://void"
var _ok := 0
var _bad := 0
var _ms0 := 0


func _ready() -> void:
	var dir := OS.get_user_data_dir().replace("\\", "/")
	if not dir.contains("/" + GUARD + "/"):
		printerr("[void] 拒绝跑：user 目录是 %s。走 art/script/run_isolated.py" % dir)
		get_tree().quit(2)
		return
	var a := OS.get_cmdline_user_args()
	if a.size() > 0:
		_loc = a[0]
	_out = "user://void_%s" % _loc
	# 超时按**真实时间**算（`_process` 里查）：`create_timer` 走的是游戏时钟，
	# `--fixed-fps 60` 下帧一慢它就跟着慢，第一版卡住之后跑了七分钟都没触发。
	_ms0 = Time.get_ticks_msec()
	PlayersData.slot = SCRATCH
	PlayersData.data = PlayersData.DEFAULT.duplicate(true)
	I18n.set_locale(_loc)
	_vp = SubViewport.new()
	_vp.size = Vector2i(2560, 1600)
	_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_vp.handle_input_locally = true
	add_child(_vp)
	DirAccess.make_dir_recursive_absolute(_out)
	_run()


func _run() -> void:
	# ---- B2：没买 / 买了
	PlayersData.data["agent"] = false
	var b2: Node = (load("res://floor_scene/b2.tscn") as PackedScene).instantiate()
	_vp.add_child(b2)
	await _wait(4)
	_check("没买 agent：中间那只没有热区", b2.get("_agent") == null)
	b2.queue_free()
	await _wait(3)
	PlayersData.data["agent"] = true
	b2 = (load("res://floor_scene/b2.tscn") as PackedScene).instantiate()
	_vp.add_child(b2)
	await _wait(4)
	var ag: Button = b2.get("_agent")
	_check("买了 agent：中间那只有热区", ag != null)
	if ag != null:
		var want: Rect2 = b2.call("_img_to_screen", b2.get("AGENT_RECT"))
		_check("热区摆在它身上", ag.position.distance_to(want.position) < 1.0
				and ag.size.distance_to(want.size) < 1.0, "%s" % [Rect2(ag.position, ag.size)])
		b2.call("_on_agent_hover", true)
		var at: Label = b2.get("_atag")
		_check("悬停标签", at.visible and at.text == tr("CN_AGENT"), "「%s」" % at.text)
	await _wait(80)            # 等 B2 那一下淡入走完再拍
	await _shot("00_b2")
	b2.queue_free()
	await _wait(3)

	# ---- 全黑空间
	_sc = (load("res://floor_scene/b2_void.tscn") as PackedScene).instantiate()
	_vp.add_child(_sc)
	await _wait(10)
	var st: Dictionary = _sc.call("state")
	var txt: PackedStringArray = st["text"]
	var n0 := txt[0].length()
	var n := int(st["n"])
	_check("一进来：黑、没字", int(st["st"]) == 0 and int(st["shown"]) == 0)
	await _shot("01_black")
	_check("那句话劈成了两行", n0 > 0 and txt[1].length() > 0, "「%s」「%s」" % [txt[0], txt[1]])

	# 第一个词说完那一刻
	var segs: Array = DATA.VOICE_SEGS
	await _until_voice(float((segs[0] as Array)[1]) + 0.02)
	st = _sc.call("state")
	var k1 := int(st["shown"])
	var want1 := int(_sc.call("_chars_at", float((segs[0] as Array)[1])))
	_check("★ 第一个词说完：只露出开头那一截", k1 > 0 and absi(k1 - want1) <= 1 and k1 < n0,
			"%d 个字（应 %d）「%s」" % [k1, want1, txt[0].substr(0, k1)])
	if (_sc.get("_words") as Array).size() == segs.size():
		_check("★ 按词走：正好是第一个词", txt[0].substr(0, k1) == txt[0].split(" ")[0],
				"「%s」" % txt[0].substr(0, k1))
	await _shot("02_first_word")
	# 逗号那段停顿：前后两个时刻字数一样、正好停在第一行末尾
	var cs := int(DATA.CLAUSE_SPLIT)
	var p0 := float((segs[cs - 1] as Array)[1]) + 0.06
	var p1 := float((segs[cs] as Array)[0]) - 0.04
	await _until_voice(p0)
	var ka := int((_sc.call("state") as Dictionary)["shown"])
	await _until_voice(p1)
	var kb := int((_sc.call("state") as Dictionary)["shown"])
	_check("★ 逗号停顿里字不走", ka == kb, "%d -> %d" % [ka, kb])
	_check("★ 停在第一行末尾（逗号上）", kb == n0, "%d / 第一行 %d" % [kb, n0])
	await _shot("03_comma_pause")
	# 最后一个词说完 —— **等状态，不等时钟**：字打完那一刻人声时钟就停在
	# last_word_end 上不走了（进了「等 2 秒」），按"时钟过了 +0.05"去等会等到天荒地老
	await _until_state(2)
	await _wait(2)
	st = _sc.call("state")
	_check("最后一个词说完：字全出来了", int(st["shown"]) == n, "%d / %d" % [int(st["shown"]), n])
	_check("进了「等 2 秒」那一步", int(st["st"]) == 2)
	await _shot("04_full_line")

	# 2 秒后碎裂声 + 第一下闪
	await _until_state(3)
	var brk: AudioStreamPlayer = _sc.get("_break")
	_check("字打完 2 秒后碎裂声响了", brk.playing)
	var f0: Array = DATA.FLASHES[0]
	await _until_break(float(f0[0]) + 0.02)
	st = _sc.call("state")
	_check("★ 第一下爆点整屏闪了", float(st["flash"]) > 0.3, "a=%.2f" % float(st["flash"]))
	var fr: ColorRect = _sc.get("_flash")
	_check("闪光那块铺满了屏幕", fr.size.x >= 2000.0 and fr.size.y >= 1200.0, "%s" % fr.size)
	var img_f := await _shot_img("05_flash")
	var c := img_f.get_pixel(60, 60)
	_check("★ 截图上背景真的亮了（不是只有数字在闪）", c.r + c.g + c.b > 0.35,
			"角上 %.2f %.2f %.2f" % [c.r, c.g, c.b])
	var fl2: Array = DATA.FLASHES[2]
	await _until_break(float(fl2[0]) + 0.20)
	await _shot("06_breaking")
	# 碎完：黑
	await _until_state(4)
	await _wait(3)
	st = _sc.call("state")
	var lines: Array = _sc.get("_lines")
	var any := false
	for l: Label in lines:
		any = any or l.visible
	_check("碎完：字没了", not any)
	_check("闪都闪过了", int(st["flashes"]) == DATA.FLASHES.size(), "%d 下" % int(st["flashes"]))
	await _shot("07_black_end")
	print("[void] === %d 通过 / %d 失败 ===   图 -> %s"
			% [_ok, _bad, ProjectSettings.globalize_path(_out)])
	get_tree().quit(1 if _bad > 0 else 0)


func _until_voice(t: float) -> void:
	var g := 0
	while float((_sc.call("state") as Dictionary)["vt"]) < t and g < 1500:
		await get_tree().process_frame
		g += 1


func _until_break(t: float) -> void:
	var g := 0
	while float((_sc.call("state") as Dictionary)["bt"]) < t and g < 1500:
		await get_tree().process_frame
		g += 1


func _until_state(s: int) -> void:
	var g := 0
	while int((_sc.call("state") as Dictionary)["st"]) < s and g < 1500:
		await get_tree().process_frame
		g += 1


func _process(_d: float) -> void:
	if _ms0 > 0 and Time.get_ticks_msec() - _ms0 > int(TIMEOUT * 1000.0):
		print("[void] TIMEOUT（真实时间 %d 秒）" % int(TIMEOUT))
		get_tree().quit(2)


func _wait(n: int) -> void:
	for _i in n:
		await get_tree().process_frame


func _shot(nm: String) -> void:
	await _shot_img(nm)


func _shot_img(nm: String) -> Image:
	await RenderingServer.frame_post_draw
	var img := _vp.get_texture().get_image()
	img.save_png("%s/%s.png" % [_out, nm])
	print("[void] %s" % nm)
	return img


func _check(what: String, cond: bool, extra := "") -> void:
	if cond:
		_ok += 1
		print("  ok   %-36s %s" % [what, extra])
	else:
		_bad += 1
		print("  FAIL %-36s %s" % [what, extra])
