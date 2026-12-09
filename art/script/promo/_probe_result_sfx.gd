extends Node

## 探针：**四屏结算页那一声** + **烟花炸开的声音**
##
##     python art/script/run_isolated.py res://art/script/promo/_probe_result_sfx.tscn --headless --audio-driver Dummy
##
## 用户令 2026-09-12：
##     「freesound_community-goodresult-82807.mp3 值班成功使用这个」「兼职成功也使用这个」
##     「如果是兼职/值班失败 使用我们已经有的音效 thud.wav」「这几个都是转到场景后播放」
##     「并且烟花爆炸效果你也找相关音效」
##
## ## 查的是「哪一条流被装上了」，不是「有没有出声」
##
## headless 下音频驱动是 Dummy，听不见也量不到波形。但**接错流 / 接错屏 / 忘了接**
## 这三种能查：读播放器上的 `stream.resource_path` 和 `volume_db`（同 _probe_os_sfx）。
##
## 烟花那一路查的是**声画同步**：一发的 `t0` 是升空那一刻，炸开是 t0 + RISE_SECS，
## 声音必须卡在那个点上、一发只响一次（`snd` 标记）。
##
## 只在单独的 user 目录里跑：兼职结算页会读 `Global.shift_report`，值班那两屏读 Global 的钟，
## 都不写盘，但隔离着稳。

const GUARD := "niulai_probe"
const FX := preload("res://code/fireworks.gd")
const RESULT_SFX := preload("res://code/result_sfx.gd")
const TIMEOUT_MS := 120000

var _ok := 0
var _bad := 0
var _t0 := 0


func _ready() -> void:
	var dir := OS.get_user_data_dir().replace("\\", "/")
	if not dir.contains("/" + GUARD + "/"):
		printerr("[res] 拒绝跑：user 目录是 %s。走 art/script/run_isolated.py" % dir)
		get_tree().quit(2)
		return
	_t0 = Time.get_ticks_msec()
	_run()


func _process(_d: float) -> void:
	if _t0 > 0 and Time.get_ticks_msec() - _t0 > TIMEOUT_MS:
		print("[res] TIMEOUT")
		get_tree().quit(3)


func _check(label: String, cond: bool, extra := "") -> void:
	if cond:
		_ok += 1
		print("[res] 对    ", label)
	else:
		_bad += 1
		print("[res] 错!   ", label, ("   <- " + extra) if extra != "" else "")


func _run() -> void:
	# ================================================ 1. 四屏结算页
	print("[res] ---- 四屏结算页：进去那一下就响")
	for row: Array in [
			["res://you_win_demo.tscn", true, "值班成功（撑到 06:00）"],
			["res://game_over.tscn", false, "值班失败（被摸到）"],
			["res://shift_win.tscn", true, "兼职成功"],
			["res://shift_fail.tscn", false, "兼职失败（活没干完）"],
			["res://shift_over.tscn", false, "兼职被摸到"]]:
		var path := String(row[0])
		var ok := bool(row[1])
		var who := String(row[2])
		Global.shift_report = {"pay": 100, "back_scene": "res://floor_scene/floor2.tscn", "back_room": 9}
		var sc: Node = (load(path) as PackedScene).instantiate()
		add_child(sc)
		await get_tree().process_frame
		var p := sc.get_node_or_null(^"result_sfx") as AudioStreamPlayer
		var want := "freesound_community-goodresult-82807.mp3" if ok else "thud.wav"
		var got := "没有播放器"
		if p != null and p.stream != null:
			got = p.stream.resource_path.get_file()
		_check("%s -> %s（实际 %s）" % [who, want, got], got == want)
		if p != null:
			var want_db: float = RESULT_SFX.DB_OK if ok else RESULT_SFX.DB_BAD
			_check("  音量 %.1f dB（应 %.1f）" % [p.volume_db, want_db], is_equal_approx(p.volume_db, want_db))
			_check("  在放、而且挂在这一屏自己身上（走人就停）", p.playing and p.get_parent() == sc)
		sc.queue_free()
		await get_tree().process_frame

	# ================================================ 2. 烟花炸开那一声
	print("[res] ---- 烟花：炸开那一刻才响、一发一声")
	for st: AudioStream in FX.BURST_SFX:
		_check("%s 在、%.2f 秒" % [st.resource_path.get_file(), st.get_length()],
				st.get_length() > 1.0 and st.get_length() < 2.5)
	_check("三条不一样（同一条连放五遍一耳朵就听出来）", FX.BURST_SFX.size() == 3
			and FX.BURST_SFX[0] != FX.BURST_SFX[1] and FX.BURST_SFX[1] != FX.BURST_SFX[2])
	var fx := Node2D.new()
	fx.set_script(FX)
	add_child(fx)
	await get_tree().process_frame
	var sfx := fx.get_node_or_null(^"burst_sfx") as AudioStreamPlayer
	_check("有一个复音播放器在跑", sfx != null and sfx.playing
			and sfx.stream is AudioStreamPolyphonic
			and (sfx.stream as AudioStreamPolyphonic).polyphony >= 6)
	# 升空 RISE_SECS 秒，这之前**一声都不该响**
	var early_bad := 0
	var t_end := float(fx.get("RISE_SECS")) - 0.08
	while float(fx.get("_t")) < t_end:
		for b in (fx.get("_bursts") as Array):
			if bool((b as Dictionary)["snd"]):
				early_bad += 1
		await get_tree().process_frame
	_check("升空途中一声没响（%d 次早响）" % early_bad, early_bad == 0)
	# 炸开之后：每一发都响过、而且只响一次（snd 标记）
	while float(fx.get("_t")) < 1.4:
		await get_tree().process_frame
	var lit := 0
	var late := 0
	for b in (fx.get("_bursts") as Array):
		var d: Dictionary = b
		var age: float = float(fx.get("_t")) - float(d["t0"])
		if age >= float(fx.get("RISE_SECS")):
			if bool(d["snd"]):
				lit += 1
			else:
				late += 1
	_check("炸开了的都响过（%d 发），没有漏的（%d 发）" % [lit, late], lit >= 3 and late == 0)
	fx.queue_free()
	await get_tree().process_frame
	# 关掉声音那一路
	var quiet := Node2D.new()
	quiet.set_script(FX)
	quiet.set("sound", false)
	add_child(quiet)
	await get_tree().process_frame
	_check("sound = false：连播放器都不建", quiet.get_node_or_null(^"burst_sfx") == null)
	quiet.queue_free()
	await get_tree().process_frame

	print("[res] === %d 通过 / %d 失败 ===" % [_ok, _bad])
	get_tree().quit(0 if _bad == 0 else 1)
