extends Node

## 探针：进值班室之前那一页（`night_card.tscn` / `code/night_card.gd`）—— headless，**走 run_isolated**
##
##     python art/script/run_isolated.py res://art/script/promo/_probe_night_card.tscn --headless --audio-driver Dummy
##
## 用户令 2026-09-13：
##   「有天数的值班 那等屏幕完全黑下来后 跳转到一个提醒天数的新场景 然后用打字机特效打出第几夜+00：00AM
##     然后显示2秒后打字机特效回退 然后跳转」「并且有打字的声音」「自定义夜就显示值班+00：00AM」
##
## 两段：
##   A  单测这一页：字对不对、先打第一行再打第二行、停 2 秒、从最后一个字退回去、每个字响一下、
##      **演的这几秒夜班状态被冻住、离场原样还回去**（自定义夜的挂不能被清掉）
##   B  **真走一遍两条入口**：start.tscn 电梯那条 `_on_start()`、custom_night.tscn 的 `_on_start()` ——
##      黑透之后才到提醒页、到值班室时钟是 00:00 满电
##
## 探针不能是 current_scene（B 要切场景，会把自己释放掉，await 再也不醒）：根节点只往 root 底下丢一个
## 同脚本的 `runner`，正事全在 runner 里做（memory/godot-verify-loop 3.5）。

const GUARD := "niulai_probe"
const CARD := preload("res://night_card.tscn")
const CARD_GD := preload("res://code/night_card.gd")
const TIMEOUT_MS := 90_000

var _ok := 0
var _bad := 0
var _ms0 := 0


func _ready() -> void:
	if name != "runner":
		var dir := OS.get_user_data_dir().replace("\\", "/")
		if not dir.contains("/" + GUARD + "/"):
			printerr("[ncard] 拒绝跑：user 目录是 %s。走 art/script/run_isolated.py" % dir)
			get_tree().quit(2)
			return
		var r: Node = (load(scene_file_path) as PackedScene).instantiate()
		r.name = "runner"
		get_tree().root.add_child.call_deferred(r)
		return
	_ms0 = Time.get_ticks_msec()
	_run()


func _process(_dt: float) -> void:
	if name == "runner" and Time.get_ticks_msec() - _ms0 > TIMEOUT_MS:
		printerr("[ncard] 超时")
		print("[ncard] ==== %d ok / %d bad（超时）" % [_ok, _bad + 1])
		get_tree().quit(2)


func _check(what: String, ok: bool, note := "") -> void:
	if ok:
		_ok += 1
		print("  ok   %s%s" % [what, ("  (" + note + ")") if not note.is_empty() else ""])
	else:
		_bad += 1
		print("  BAD  %s%s" % [what, ("  (" + note + ")") if not note.is_empty() else ""])


func _src(path: String) -> String:
	var f := FileAccess.open(path, FileAccess.READ)
	return f.get_as_text() if f != null else ""


func _run() -> void:
	await get_tree().process_frame
	print("[ncard] ---- 接线")
	_check("场景常量指着新场景，场景文件在", Global.NIGHT_CARD_SCENE == "res://night_card.tscn"
			and ResourceLoader.exists(Global.NIGHT_CARD_SCENE))
	_check("这一页演完进值班室", CARD_GD.NEXT_SCENE == "res://main.tscn")
	var st := _src("res://code/start.gd")
	var cn := _src("res://code/custom_night.gd")
	_check("电梯那条（start._on_start）先去提醒页，开夜放在黑透之后",
			st.contains("await _leave(Global.NIGHT_CARD_SCENE, func(): Global.start_night(n))"))
	_check("自定义夜那条也先去提醒页", cn.contains("change_scene_to_file(Global.NIGHT_CARD_SCENE)"))
	# 全 code/ 里除了提醒页自己，**没有别人直接切进 main.tscn** —— 有的话那条路就绕过了这一页
	var direct: PackedStringArray = []
	_scan_direct("res://code", direct)
	_check("没有别的地方直接切进 main.tscn（绕过提醒页）", direct.is_empty(), ", ".join(direct))

	print("[ncard] ---- A1 有夜数（中文）")
	I18n.call("_set_locale_internal", "zh_CN", false)
	Global.custom_night = false
	Global.start_night(4)
	var r := await _play_card()
	_check("第一行「第 4 夜」、第二行「00:00 AM」", (r["lines"] as PackedStringArray) == PackedStringArray(["第 4 夜", "00:00 AM"]),
			str(r["lines"]))
	_check("停住的时候两行都打全了", (r["at_hold"] as PackedStringArray) == (r["lines"] as PackedStringArray),
			str(r["at_hold"]))
	_check("先打第一行、打完才开始第二行", bool(r["type_order_ok"]))
	_check("退格从最后一个字往回退：先退第二行、退完才退第一行", bool(r["erase_order_ok"]))
	_check("退完两行都空了", (r["end"] as PackedStringArray) == PackedStringArray(["", ""]), str(r["end"]))
	var hold_s: float = float(r["hold_ms"]) * float(r["speed"]) / 1000.0
	_check("打完停 2 秒（用户令）", absf(hold_s - CARD_GD.HOLD) < 0.3, "%.2f 秒" % hold_s)
	_check("顺序：空一下 -> 打 -> 停 -> 退 -> 离场", (r["phases"] as PackedStringArray)
			== PackedStringArray(["lead", "type", "hold", "erase", "out"]), str(r["phases"]))
	_check("每打一个字响一下（空格不响）", int(r["clicks_type"]) == int(r["nonspace"]),
			"%d 下 / %d 个字" % [int(r["clicks_type"]), int(r["nonspace"])])
	_check("每退一个字也响一下", int(r["clicks_erase"]) == int(r["nonspace"]),
			"%d 下 / %d 个字" % [int(r["clicks_erase"]), int(r["nonspace"])])
	_check("演的时候钟是停的（running = false）", not bool(r["running_during"]))
	_check("离场：钟 / 电 / 小时原样还回去（中途故意改成 03 点 30 秒、电 50 也还回来）",
			bool(r["restored"]), str(r["after"]))
	_check("离场：running 开回来了", Global.running)
	_check("逐字原地出现（整行先排好再露字，不是露几个字重新居中）", bool(r["after_shaping"]))

	print("[ncard] ---- A2 自定义夜（中文）")
	Global.custom_night = true
	Global.start_night(1)
	Global.cheat["countless_power"] = true
	r = await _play_card()
	_check("第一行「值班」、第二行「00:00 AM」（用户令）",
			(r["lines"] as PackedStringArray) == PackedStringArray(["值班", "00:00 AM"]), str(r["lines"]))
	_check("自定义夜写好的挂没被清掉（这一页不许自己 start_night）", bool(Global.cheat["countless_power"]))
	Global.cheat["countless_power"] = false

	print("[ncard] ---- A3 英文")
	I18n.call("_set_locale_internal", "en", false)
	Global.custom_night = false
	Global.start_night(7)
	var c: Node = CARD.instantiate()
	c.set("test_mode", true)
	c.set("speed", 50.0)
	add_child(c)
	await get_tree().process_frame
	var ln: PackedStringArray = c.call("lines")
	_check("有夜数：NIGHT 7 / 00:00 AM", ln == PackedStringArray(["NIGHT 7", "00:00 AM"]), str(ln))
	var top: Label = c.get("_top")
	var f := top.get_theme_font(&"font")
	var w := f.get_string_size(top.text, HORIZONTAL_ALIGNMENT_LEFT, -1, top.get_theme_font_size(&"font_size")).x
	_check("英文那一行宽度放得下", w < 2400.0, "%.0f px" % w)
	await _until(func(): return bool(c.get("left")), 20_000)
	c.queue_free()
	Global.custom_night = true
	Global.start_night(1)
	c = CARD.instantiate()
	c.set("test_mode", true)
	c.set("speed", 50.0)
	add_child(c)
	await get_tree().process_frame
	ln = c.call("lines")
	_check("自定义夜：ON DUTY / 00:00 AM", ln == PackedStringArray(["ON DUTY", "00:00 AM"]), str(ln))
	await _until(func(): return bool(c.get("left")), 20_000)
	c.queue_free()
	I18n.call("_set_locale_internal", "zh_CN", false)
	Global.custom_night = false
	await get_tree().process_frame

	print("[ncard] ---- B1 真走一遍：电梯到 B1（start.tscn 的 _on_start）")
	await _flow("res://start.tscn", false)
	print("[ncard] ---- B2 真走一遍：自定义夜那一屏点开始（custom_night.tscn 的 _on_start）")
	await _flow("res://custom_night.tscn", true)

	print("[ncard] ==== %d ok / %d bad" % [_ok, _bad])
	get_tree().quit(0 if _bad == 0 else 1)


## 放一遍提醒页（test_mode，放快），一路记下探针要的东西
func _play_card() -> Dictionary:
	var spd := 6.0
	var c: Node = CARD.instantiate()
	c.set("test_mode", true)
	c.set("speed", spd)
	add_child(c)
	# **add_child 当场就跑完了 _ready**，快照就在这一刻读 —— 隔一帧再读的话掉电循环可能已经掉了一点，
	# 跟提醒页自己记的那份对不上，"原样还回去"就会假红
	var snap: Dictionary = (c.get("_saved") as Dictionary).duplicate()
	await get_tree().process_frame
	var lines: PackedStringArray = c.call("lines")
	var top: Label = c.get("_top")
	var nonspace := 0
	for s in lines:
		nonspace += s.replace(" ", "").length()
	var type_ok := true
	var erase_ok := true
	var running_during := true
	var at_hold := PackedStringArray()
	var tampered := false
	var prev := PackedStringArray(["", ""])
	var saved_power := float(snap.get("power", -1.0))
	var saved_hour_t := float(snap.get("hour_t", -1.0))
	var saved_hour := int(snap.get("hour", -1))
	while not bool(c.get("left")):
		var ph := String(c.get("phase"))
		var sh: PackedStringArray = c.call("shown")
		if ph == "type":
			# 第二行出了字，第一行必须已经打全；每一行只会变长
			if sh[1].length() > 0 and sh[0] != lines[0]:
				type_ok = false
			if sh[0].length() < prev[0].length() or sh[1].length() < prev[1].length():
				type_ok = false
		elif ph == "hold":
			if at_hold.is_empty():
				at_hold = sh
			running_during = running_during and Global.running
			if not tampered:
				# 模拟"这几秒夜班在跑"：离场时必须原样还回去
				tampered = true
				Global.hour = 3
				Global.hour_t = 30.0
				Global.power = 50.0
		elif ph == "erase":
			# 第一行少了字，第二行必须已经退空；每一行只会变短
			if sh[0].length() < lines[0].length() and sh[1].length() > 0:
				erase_ok = false
			if sh[0].length() > prev[0].length() or sh[1].length() > prev[1].length():
				erase_ok = false
		prev = sh
		await get_tree().process_frame
	var end: PackedStringArray = c.call("shown")
	var restored := is_equal_approx(float(Global.power), saved_power) and is_equal_approx(float(Global.hour_t), saved_hour_t) \
			and int(Global.hour) == saved_hour
	var out := {"lines": lines, "at_hold": at_hold, "type_order_ok": type_ok, "erase_order_ok": erase_ok,
			"end": end, "hold_ms": int(c.get("hold_real_ms")), "speed": spd, "phases": c.get("phases"),
			"clicks_type": int(c.get("clicks_type")), "clicks_erase": int(c.get("clicks_erase")),
			"nonspace": nonspace, "running_during": running_during, "restored": restored and tampered,
			"after": "hour %d / hour_t %.2f / power %.1f" % [Global.hour, Global.hour_t, Global.power],
			"after_shaping": top.visible_characters_behavior == TextServer.VC_CHARS_AFTER_SHAPING}
	c.queue_free()
	await get_tree().process_frame
	return out


## 真切场景走一遍入口：叫那一屏的 `_on_start()`，看它黑透 -> 提醒页 -> 值班室
func _flow(entry: String, custom: bool) -> void:
	get_tree().change_scene_to_file(entry)
	var ok := await _until(func(): return _cur_path() == entry, 15_000)
	if not ok:
		_check("进得了 %s" % entry, false)
		return
	await get_tree().create_timer(0.5).timeout
	var sc := get_tree().current_scene
	var n := maxi(1, int(PlayersData.get_v("night")))
	sc.call("_on_start")
	# 黑透之前不许切走：还在入口那一屏的时候，这一段至少要有淡黑那么长
	var t0 := Time.get_ticks_msec()
	ok = await _until(func(): return _cur_path() == Global.NIGHT_CARD_SCENE, 20_000)
	var black_ms := Time.get_ticks_msec() - t0
	_check("%s：先淡黑（%.1f 秒）再到提醒页" % [entry.get_file(), black_ms / 1000.0], ok and black_ms > 2000)
	if not ok:
		return
	await get_tree().process_frame
	var card := get_tree().current_scene
	var ln: PackedStringArray = card.call("lines")
	var want := tr("NCARD_DUTY") if custom else (tr("EL_NIGHT") % n)
	_check("%s：提醒页第一行是「%s」" % [entry.get_file(), want], ln.size() == 2 and ln[0] == want and ln[1] == "00:00 AM",
			str(ln))
	# 刚开的夜：钟在 0、满电（黑透之后才开夜，淡黑那 3 秒没算进去）
	var saved: Dictionary = card.get("_saved")
	_check("%s：到提醒页时这一夜刚开（钟 %.2f 秒、电 %.1f）" % [entry.get_file(), float(saved.get("hour_t", -1.0)),
			float(saved.get("power", -1.0))],
			int(saved.get("hour", -1)) == 0 and float(saved.get("hour_t", 99.0)) < 0.25 and float(saved.get("power", 0.0)) > 99.5)
	ok = await _until(func(): return _cur_path() == "res://main.tscn", 30_000)
	_check("%s：提醒页演完进值班室" % entry.get_file(), ok)
	if not ok:
		return
	await get_tree().process_frame
	_check("%s：进门时钟 00:00、满电、在跑（hour %d / %.2f 秒 / 电 %.1f）" % [entry.get_file(), Global.hour, Global.hour_t,
			Global.power], Global.running and Global.hour == 0 and Global.hour_t < 0.5 and Global.power > 99.0)
	_check("%s：自定义夜标记对（%s）" % [entry.get_file(), str(Global.custom_night)], Global.custom_night == custom)
	if not custom:
		_check("start.tscn：开的是存档里那一夜（第 %d 夜）" % n, Global.night == n)
	# 离开值班室，别让夜班在后面跑着影响下一段
	Global.running = false
	get_tree().change_scene_to_file("res://gate.tscn")
	await _until(func(): return _cur_path() == "res://gate.tscn", 15_000)


func _cur_path() -> String:
	var cs := get_tree().current_scene
	return cs.scene_file_path if cs != null else ""


func _until(cond: Callable, limit_ms: int) -> bool:
	var t0 := Time.get_ticks_msec()
	while not bool(cond.call()):
		if Time.get_ticks_msec() - t0 > limit_ms:
			return false
		await get_tree().process_frame
	return true


func _scan_direct(dir: String, out: PackedStringArray) -> void:
	var d := DirAccess.open(dir)
	if d == null:
		return
	for f in d.get_files():
		if not f.ends_with(".gd"):
			continue
		var path := dir + "/" + f
		if path == "res://code/night_card.gd":
			continue
		for line in _src(path).split("\n"):
			var s := line.strip_edges()
			if s.begins_with("#"):
				continue
			if s.contains("change_scene_to_file") and s.contains("main.tscn"):
				out.append("%s: %s" % [path.get_file(), s])
	for sub in d.get_directories():
		_scan_direct(dir + "/" + sub, out)
