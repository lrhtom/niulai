extends Node2D
## 自定义夜按键音的回归探针（用户令 2026-09-10：「自定义夜晚除了开始按钮全部使用
## os_click 音效 开始按钮使用 btn_confirm」）—— headless。
##
##     Godot --headless --path <项目> art/script/promo/_probe_cn_sfx.tscn
##
## 查三件事：每一颗按钮都接上了、接的是对的那条、真按下去响的是那条。
## 走 9 号位（START 会真的开一夜，不能碰玩家的号）。

const CN := "res://custom_night.tscn"
const S_CLICK := preload("res://audio/ui/os_click.mp3")
const S_CONFIRM := preload("res://audio/ui/btn_confirm.ogg")
const SCRATCH := 9

var _ok := 0
var _bad := 0


func _ready() -> void:
	if name != "runner":
		var r := Node2D.new()
		r.name = "runner"
		r.set_script(get_script())
		get_tree().root.add_child.call_deferred(r)
		get_tree().create_timer(60.0).timeout.connect(func() -> void:
			print("[cnsfx] TIMEOUT")
			get_tree().quit(2))
		return
	_run()


func _exit_tree() -> void:
	if name == "runner":
		var p := PlayersData.slot_path(SCRATCH)
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(p))


func _check(what: String, cond: bool, extra := "") -> void:
	if cond:
		_ok += 1
		print("  ok   %-42s %s" % [what, extra])
	else:
		_bad += 1
		print("  错!  %-42s %s" % [what, extra])


## 这颗按钮的某个信号上有没有接 `_play_sfx`，接的是哪条流。
func _wired(b: Object, sig: String) -> AudioStream:
	for c: Dictionary in b.get_signal_connection_list(sig):
		var cb: Callable = c["callable"]
		if cb.get_method() == &"_play_sfx":
			var args := cb.get_bound_arguments()
			return args[0] as AudioStream if args.size() > 0 else null
	return null


func _run() -> void:
	PlayersData.slot = SCRATCH
	PlayersData.data = PlayersData.DEFAULT.duplicate(true)
	PlayersData.data["rank"] = int(PlayersData.Rank.BOSS)
	PlayersData.save_data()
	get_tree().change_scene_to_file(CN)
	await get_tree().create_timer(1.3).timeout
	var cn := get_tree().current_scene
	_check("进得了自定义夜", cn != null and cn.scene_file_path == CN)
	if cn == null:
		return _end()
	var sfx := cn.get_node_or_null(^"sfx") as AudioStreamPlayer
	_check("这一屏有自己的按键音播放器", sfx != null)
	if sfx == null:
		return _end()
	# ---- 每一颗按钮都接了，START 接确定音，其余接 os_click
	var n := 0
	for node in cn.find_children("*", "BaseButton", true, false):
		var b := node as BaseButton
		var nm := String(b.name)
		var sig := "button_down" if (nm.ends_with("_minus") or nm.ends_with("_plus")) else "pressed"
		var st := _wired(b, sig)
		var want: AudioStream = S_CONFIRM if nm == "start" else S_CLICK
		_check("%s 的 %s 接了 %s" % [nm, sig, want.resource_path.get_file()], st == want,
				st.resource_path.get_file() if st else "没接")
		n += 1
	_check("按钮一颗没漏（%d 颗）" % n, n >= 20)
	var sl := cn.get_node_or_null(^"perk3_sl")
	_check("时间法则滑条抓住那一下接了 os_click", sl != null and _wired(sl, "drag_started") == S_CLICK)
	# ---- 真按：加一档 -> os_click @-13；START -> btn_confirm @0
	var plus := cn.get_node_or_null(^"wolf_plus") as BaseButton
	if plus != null:
		plus.button_down.emit()
		plus.button_up.emit()
		_check("按 + ：响的是 os_click", sfx.stream == S_CLICK and sfx.playing)
		_check("  音量 -13 dB", is_equal_approx(sfx.volume_db, -13.0), str(sfx.volume_db))
	var start := cn.get_node_or_null(^"start") as BaseButton
	if start != null:
		start.pressed.emit()
		_check("按 START：响的是 btn_confirm", sfx.stream == S_CONFIRM and sfx.playing)
		_check("  音量 0 dB（原件已经压到 -13）", is_equal_approx(sfx.volume_db, 0.0), str(sfx.volume_db))
	_end()


func _end() -> void:
	print("[cnsfx] === %d 通过 / %d 失败 ===" % [_ok, _bad])
	get_tree().quit(0 if _bad == 0 else 1)
