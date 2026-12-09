extends Node2D

## 临时探针：值班室卷帘门从全开到全关要多少**毫秒**、跨了多少**帧**。
## 改成按时间攒格之后，毫秒数应当 ≈ 150（9 格 x 1/60 s），跟帧数无关。
## headless 跑就行（不看图，只看 Sprite2D.frame）。

var _floor: Node


func _ready() -> void:
	if name != "runner":
		var r := Node2D.new()
		r.name = "runner"
		r.set_script(get_script())
		get_tree().root.add_child.call_deferred(r)
		get_tree().create_timer(30.0).timeout.connect(func() -> void:
			print("[probe] TIMEOUT")
			get_tree().quit(2))
		return
	_run()


func _run() -> void:
	_floor = (load("res://main.tscn") as PackedScene).instantiate()
	add_child(_floor)
	await get_tree().create_timer(0.5).timeout
	var ld: Sprite2D = _floor.get_node("background_front/left_door")
	var rd: Sprite2D = _floor.get_node("background_front/right_door")
	print("[probe] fps=%d  left.frame=%d right.frame=%d" % [Engine.get_frames_per_second(), ld.frame, rd.frame])
	await _measure("shut L", ld, true, 8)
	await _measure("open L", ld, false, 0)
	# 两道门同时关
	await _measure("shut L+R", ld, true, 8, rd)
	print("[probe] right.frame after both = %d" % rd.frame)
	get_tree().quit()


func _measure(tag: String, spr: Sprite2D, shut: bool, want: int, other: Sprite2D = null) -> void:
	Global.power_used.l_door_is_use.is_use = shut
	if other != null:
		Global.power_used.r_door_is_use.is_use = shut
	var t0 := Time.get_ticks_usec()
	var frames := 0
	while spr.frame != want and frames < 100000:
		await get_tree().process_frame
		frames += 1
		if Time.get_ticks_usec() - t0 > 3_000_000:
			break
	var ms := (Time.get_ticks_usec() - t0) / 1000.0
	print("[probe] %-9s -> frame %d  in %.1f ms  over %d frames" % [tag, spr.frame, ms, frames])
