extends Node

## 探针：狼维修室里**打爆病毒有像素爆破声**（用户令 2026-09-12「第3夜里面狼修理室打爆病毒会有像素爆破的声音」）—— headless
##
##     python art/script/run_isolated.py res://art/script/promo/_probe_virus_pop.tscn --headless --audio-driver Dummy
##
## 查什么：
##   素材     三条都在、不循环、0.3~0.6 秒、**峰值 -13 dBFS**（全作音效那条线）
##   接上了   真点一下病毒按钮（发 `pressed`，走的是玩家那条路）-> 病毒少一个、**响了一声**
##   叠着响   连着点两个 -> 响两声；复音播放器同时能放 6 条，连点不会互相掐断
##   不乱响   没点中（点的是已经不在的按钮）-> 不响
##
## **怎么确认它真在测**：把 `wolf_pov._kill()` 里那句 `_play_pop()` 注释掉，
## 「点一下 -> 响一声」「连点两个 -> 响两声」两条会红（2026-09-12 这么验过）。

const POV := preload("res://code/floor3/wolf_pov.gd")
const PEAK_DB := -13.0

var _ok := 0
var _bad := 0


func _ready() -> void:
	_run()


func _check(what: String, ok: bool, note := "") -> void:
	if ok:
		_ok += 1
		print("  ok   %s%s" % [what, ("  (" + note + ")") if not note.is_empty() else ""])
	else:
		_bad += 1
		print("  BAD  %s%s" % [what, ("  (" + note + ")") if not note.is_empty() else ""])


func _run() -> void:
	if not OS.get_user_data_dir().replace("\\", "/").contains("/niulai_probe/"):
		printerr("[pop] 拒绝跑：走 run_isolated.py（这一屏会读存档）")
		get_tree().quit(2)
		return
	print("[pop] ---- 素材")
	for st: AudioStream in POV.POP_SFX:
		var w := st as AudioStreamWAV
		var nm := st.resource_path.get_file()
		_check("%s 是 wav" % nm, w != null)
		if w == null:
			continue
		var sec := st.get_length()
		_check("%s 长度像一声爆破" % nm, sec > 0.3 and sec < 0.6, "%.2f 秒" % sec)
		_check("%s 不循环" % nm, w.loop_mode == AudioStreamWAV.LOOP_DISABLED)
		var pk := _peak_db_file(st.resource_path)
		_check("%s 峰值在 -13 dBFS 那条线上" % nm, absf(pk - PEAK_DB) < 0.6, "%.1f dBFS" % pk)

	print("[pop] ---- 真点一下")
	var room: Node = (load("res://floor_scene/f3/wolf_fix.tscn") as PackedScene).instantiate()
	add_child(room)
	for i in 4:
		await get_tree().process_frame
	# 长三个病毒：倒计时按到 0 再敲一下（同 run.sh 26_f3_pov 那条）
	for i in 3:
		room.set(&"_spawn", 0.0)
		room.call(&"_tick_virus", 0.02)
	var pov: Node = room.get_node_or_null(^"pov")
	_check("找到机器人视角那一层", pov != null)
	if pov == null:
		_finish()
		return
	pov.call(&"_sync")
	var btns: Array = pov.get(&"_btn")
	var n0 := int(room.call(&"virus_count")) if room.has_method(&"virus_count") else (room.call(&"virus_list") as Array).size()
	_check("长出来三个病毒、三颗按钮", n0 == 3 and btns.size() == 3, "病毒 %d / 按钮 %d" % [n0, btns.size()])
	var player: AudioStreamPlayer = pov.get(&"_pop")
	_check("有打爆病毒的播放器", player != null)
	if player != null:
		_check("是复音的（连点不互相掐）", player.stream is AudioStreamPolyphonic
				and (player.stream as AudioStreamPolyphonic).polyphony >= 4,
				"polyphony %d" % ((player.stream as AudioStreamPolyphonic).polyphony if player.stream is AudioStreamPolyphonic else 0))
	var p0 := int(pov.get(&"_pops"))
	(btns[1] as TextureButton).pressed.emit()
	await get_tree().process_frame
	var n1 := (room.call(&"virus_list") as Array).size()
	_check("点一下 -> 病毒少一个", n1 == 2, "%d -> %d" % [n0, n1])
	_check("点一下 -> 响一声", int(pov.get(&"_pops")) == p0 + 1, "响了 %d 声" % (int(pov.get(&"_pops")) - p0))
	# 连着点剩下两个（按钮池会跟着缩，所以每次现拿第 0 颗）
	btns = pov.get(&"_btn")
	(btns[0] as TextureButton).pressed.emit()
	btns = pov.get(&"_btn")
	(btns[0] as TextureButton).pressed.emit()
	await get_tree().process_frame
	_check("连点两个 -> 再响两声、病毒清空", int(pov.get(&"_pops")) == p0 + 3
			and (room.call(&"virus_list") as Array).is_empty(),
			"一共 %d 声，剩 %d 个" % [int(pov.get(&"_pops")) - p0, (room.call(&"virus_list") as Array).size()])
	# 按钮已经被收掉了、再发一次 pressed：_kill 反查不到索引，不该响
	var before := int(pov.get(&"_pops"))
	var stale := TextureButton.new()
	pov.call(&"_kill", stale)
	stale.free()
	_check("点的不是池子里的按钮 -> 不响", int(pov.get(&"_pops")) == before)
	var got: Variant = pov.call(&"_play_pop")
	_check("每一声都是那三条里的一条", got != null and POV.POP_SFX.has(got))
	room.queue_free()
	await get_tree().process_frame
	_finish()


func _finish() -> void:
	print("")
	if _bad == 0:
		print("通过 %d 项" % _ok)
		print("全部通过")
		get_tree().quit(0)
	else:
		printerr("通过 %d 项，**%d 项没过**" % [_ok, _bad])
		get_tree().quit(1)


## 源文件的峰值（dBFS）。**读 .wav 原文件，不读导入后的资源** —— 这个工程的 wav 导入是
## `compress/mode=2`（QOA 有损压缩），导入后的 `AudioStreamWAV.data` 不是 PCM，量不出峰值
func _peak_db_file(path: String) -> float:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return -99.0
	var b := f.get_buffer(f.get_length())
	f.close()
	if b.size() < 44 or b.slice(0, 4).get_string_from_ascii() != "RIFF":
		return -99.0
	var bits := b.decode_u16(34)
	# 找 data 块（前面可能还有 LIST 之类的块）
	var p := 12
	while p + 8 <= b.size():
		var id := b.slice(p, p + 4).get_string_from_ascii()
		var sz := b.decode_u32(p + 4)
		if id == "data":
			if bits != 16:
				return -99.0
			var mx := 0
			var i := p + 8
			var end := mini(b.size(), p + 8 + sz)
			while i + 1 < end:
				mx = maxi(mx, absi(b.decode_s16(i)))
				i += 2
			return 20.0 * log(maxf(1.0, float(mx)) / 32767.0) / log(10.0)
		p += 8 + sz + (sz & 1)
	return -99.0
