extends Node2D

## 探针：转头手感 —— 起步曲线、到头缓冲、画布变换和门按钮是否同帧。
## root 只负责往 root 底下丢一个 runner（memory/godot-verify-loop 第 3.5 条），
## 正事全在 runner 里。**要带窗口跑**（warp_mouse 在 headless 下没意义）：
##
##     Godot --path <项目> --resolution 1280x800 --position 0,0 \
##           res://art/script/promo/_probe_pan.tscn [-- office]
##
## 判据：canvasD / doorD 全程 0；到头时 x 正好等于限位、v 归 0；
## 峰值 v 逼近那一屏的满速（4F 7200 / 值班室 4000）。
##
## ## ⚠ 人要是正在用这台机器，结果会时好时坏
##
## `warp_mouse` 摆进去的位置会被**真鼠标的移动事件盖掉**（同
## memory/godot-verify-loop 最后那节）。2026-09-08 就见过一次"转到一半停住"，
## 查了半天是日志里 `scr=` 那一列一直在飘 —— 人在动鼠标。
## **所以每行都把 mouse / push / blk / foc / scr 打出来**：
## 停住时先看 `scr` 稳不稳，稳的才是代码的问题。

const SCENE := "res://floor_scene/f4/floor4.tscn"

var _floor: Node
var _cam: Camera2D
var _bg: Node2D
var _doors: Node
var _prev_x := 0.0


func _ready() -> void:
	if name != "runner":
		var r := Node2D.new()
		r.name = "runner"
		r.set_script(get_script())
		get_tree().root.add_child.call_deferred(r)
		get_tree().create_timer(40.0).timeout.connect(func() -> void:
			print("[probe] TIMEOUT")
			get_tree().quit(2))
		return
	_run()


func _run() -> void:
	# `-- office` = 测值班室（main.tscn / player），默认测 4F
	var office := OS.get_cmdline_user_args().has("office")
	var scene := "res://main.tscn" if office else SCENE
	_floor = (load(scene) as PackedScene).instantiate()
	add_child(_floor)
	await get_tree().process_frame
	_cam = _floor.get_node("player" if office else "f4_player") as Camera2D
	_bg = _floor.get_node_or_null("bg") as Node2D
	_doors = _floor.get_node_or_null("hud/doors")
	var ws := Vector2(get_window().size)
	for i in 40:
		await get_tree().process_frame
	print("[probe] window %s  lim %s  pos %s  focus=%s" % [ws, _cam.get("_lim"),
			_cam.position, _cam.get("_feel").app_focused])
	# 1) 右带全速
	Input.warp_mouse(Vector2(ws.x * 0.985, ws.y * 0.5))
	await _sample("RIGHT", 40)
	# 2) 回中：看减速
	Input.warp_mouse(ws * 0.5)
	await _sample("CENTER", 24)
	# 3) 左带一路到头：看缓冲和钉住
	Input.warp_mouse(Vector2(ws.x * 0.015, ws.y * 0.5))
	await _sample("LEFT", 110)
	var lim_v: Variant = _cam.get("_lim")            # 值班室没有 _lim（限位是 LIMIT_X）
	var lim: Rect2 = lim_v if lim_v is Rect2 else Rect2()
	print("[probe] final x=%.2f  lim.x0=%.2f  vel=%s" % [_cam.position.x, lim.position.x,
			_cam.get("_feel").vel])
	get_tree().quit()


func _sample(tag: String, n: int) -> void:
	for i in n:
		await get_tree().process_frame
		var vp := get_viewport()
		var xf := vp.get_canvas_transform()
		var vs := vp.get_visible_rect().size
		# zoom=1、anchor 居中：画布原点 = -(position + offset) + 半个视口
		var expect_x: float = -(_cam.position.x + _cam.offset.x) + vs.x * 0.5
		var cdiff := xf.origin.x - expect_x
		var ddiff := _door_diff(xf)
		var feel: RefCounted = _cam.get("_feel")
		var dx := _cam.position.x - _prev_x
		_prev_x = _cam.position.x
		var mp := vp.get_mouse_position()
		var push: Vector2 = feel.mouse_push(vp)
		var blocked: bool = _cam.call("_blocked") if _cam.has_method("_blocked") else false
		if i < 12 or i % 6 == 0 or i == n - 1:
			print(("[probe] %-6s f%03d x=%8.1f dx=%6.1f v=%8.1f canvasD=%4.1f doorD=%4.1f"
					+ "  mouse=%s push=%5.2f blk=%s foc=%s scr=%s")
					% [tag, i, _cam.position.x, dx, feel.vel.x, cdiff, ddiff,
					   mp, push.x, blocked, feel.app_focused,
					   DisplayServer.mouse_get_position()])


## 门按钮现在画在哪 vs 按**此刻**的画布变换应该画在哪，最大差多少像素。
func _door_diff(xf: Transform2D) -> float:
	if _doors == null or _bg == null:
		return -1.0
	var worst := 0.0
	for b in (_doors.get("_btns") as Array):
		if not is_instance_valid(b):
			continue
		var world: Vector2 = _bg.get_global_transform() * (b.get_meta(&"local") as Vector2)
		var want: Vector2 = xf * world - b.size * 0.5
		worst = maxf(worst, absf(b.position.x - want.x))
	return worst
