extends Node

## 值班室**转身动画**的无人值守验收（用户令 2026-09-12「值班室玩家回头我想添加动画」
## +「要有动态模糊特效」）。
##
##     python art/script/run_isolated.py res://art/script/promo/_probe_turn.tscn -- user://turnshot
##
## **要带窗口跑**：headless 下没有渲染设备，截图全是空的（memory/godot-verify-loop）。
##
## 查的（全都是截图看不出来、或者看出来也说不清的）：
##
##   1. 盖板在不在、**排不排在 perspective_fx 前面** —— 排后面的话转身那一下
##      不过柱面重投影，开头结尾跟实景对不上（而且这事儿只有并排比才看得出来）
##   2. 转身期间 `Global.turn_busy` / `cam_blocking()` 立着：不许扫视、不许举平板、
##      不许再点转身条
##   3. 走到一半才翻 `player_look`（早翻晚翻都会在盖板下面露出硬切）
##   4. 转完：相机 y 落到 2064 / 0，盖板收起来，turn_busy 放下
##   5. 长条上滑过的角度**正好 180°**（uniform `center` 差 0.5）
##   6. 糊的长度跟着转速走：中间那几帧最长，两头接近 0
##   7. 转身期间手电筒一律灭着（按着左键转过来，不该在半路"啪"一声亮）
##
## 顺手在转身的 0% / 25% / 50% / 75% / 100% 各截一张，拼成一张联络表。

const SHOT_AT: Array[float] = [0.08, 0.25, 0.5, 0.75, 0.95]

var vp: SubViewport
var scene: Node
var out := "user://turnshot"
var bad := 0
var _shots: Array[Image] = []


## 看门狗：**不走 SceneTree 定时器**。这个场景里跑的是 main.tscn，它自己会换场景
## （跳杀 -> GAME OVER），换的时候「当前场景」= 探针这个节点会被释放，挂在它身上的
## 定时器和回调一起没了 —— 第一版就是这么跑成"永远不退出"的。
## 所以：逻辑整个搬到 root 底下一个 runner 里（同 _probe_door），看门狗用挂钟。
var _t0 := 0


func _ready() -> void:
	if name != "runner":
		var r := Node.new()
		r.name = "runner"
		r.set_script(get_script())
		get_tree().root.add_child.call_deferred(r)
		return
	_t0 = Time.get_ticks_msec()
	set_process(true)
	_run()


func _process(_d: float) -> void:
	if Time.get_ticks_msec() - _t0 > 90_000:
		printerr("[turn] 超时（挂钟 90 秒）")
		get_tree().quit(3)


func _run() -> void:
	print("[turn] 开跑")
	var a := OS.get_cmdline_user_args()
	out = a[0] if a.size() > 0 else "user://turnshot"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out))
	# 基准尺寸。**小视口 = 画面被放大**（Camera2D 缩放 1，视口多大就看多大一块），
	# 截图是要给人看构图的，不能拿半尺寸糊弄
	vp = SubViewport.new()
	vp.size = Vector2i(2560, 1600)
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	# 这个场景会响、会动，但**不会写盘**；handle_input_locally 照旧设上，
	# 别让主窗口的点击漏进去（memory/probe-viewport-eats-clicks）
	vp.handle_input_locally = true
	add_child(vp)
	print("[turn] 载 main.tscn")
	scene = (load("res://main.tscn") as PackedScene).instantiate()
	vp.add_child(scene)
	print("[turn] 进树了，等黑幕淡完")
	await _wait(1.6)               # 开场那一秒的黑幕淡完
	print("[turn] 开查")

	var player: Node2D = scene.get_node("player")
	var fx: Control = player.get_node_or_null("turn_fx")
	var persp: Control = player.get_node_or_null("perspective_fx")
	_ok(fx != null, "盖板 turn_fx 建出来了")
	if fx == null:
		_end()
		return
	_ok(player.get_children().find(fx) == 0, "盖板排在 0 号位（= perspective_fx 前面）")
	_ok(persp != null and player.get_children().find(persp) > 0, "perspective_fx 还在它后面")
	var mat := fx.material as ShaderMaterial
	_ok(mat != null, "盖板挂着 shader")
	var tex: Texture2D = mat.get_shader_parameter("strip") if mat != null else null
	_ok(tex != null and tex.get_width() == 4915 and tex.get_height() == 960,
			"长条 4915x960（实际 %s）" % [tex.get_size() if tex != null else "没有"])

	# ---- 转过去
	_ok(Global.player_look and not Global.turn_busy, "开局朝前、没在转")
	player.call("_on_turn_pressed")
	await get_tree().process_frame
	# **起点在转起来之后读**：main.tscn 里相机开局就停在 x=-1086（往左看着的），
	# 对应 -33°，不是正前方 —— 在 play() 之前读到的还是 _ready 里那个 0
	var c0 := _param(mat, "center")
	_ok(Global.turn_busy and Global.cam_blocking(), "转身期间 turn_busy / cam_blocking 立着")
	_ok(fx.visible, "盖板露出来了")
	# 再点一下：不该有第二次
	var look_mid: bool = Global.player_look
	player.call("_on_turn_pressed")
	await get_tree().process_frame
	_ok(Global.player_look == look_mid, "转到一半再点转身条没反应")

	var dur: float = fx.get_script().get_script_constant_map()["DUR"]
	var flipped_at := -1.0
	var blurs: Array[float] = []
	var t := 0.0
	while Global.turn_busy and t < dur * 2.0:
		await get_tree().process_frame
		t += get_process_delta_time()
		blurs.append(_param(mat, "blur_u"))
		if flipped_at < 0.0 and not Global.player_look:
			flipped_at = t / dur

	_ok(flipped_at > 0.35 and flipped_at < 0.65,
			"走到一半才翻朝向（在 %.0f%% 处）" % (flipped_at * 100.0))
	_ok(not Global.turn_busy and not fx.visible, "转完盖板收起来、turn_busy 放下")
	_ok(not Global.player_look, "朝向落在身后")
	await _wait(0.1)
	_ok(absf(player.position.y - 2064.0) < 1.0,
			"相机落到 y=2064（实际 %.0f）" % player.position.y)
	var c1 := _param(mat, "center")
	_ok(absf(absf(c1 - c0) - 0.5) < 0.002,
			"长条上正好滑了 180°（差 %.4f，应该 0.5）" % absf(c1 - c0))
	var mx: float = 0.0
	for b in blurs:
		mx = maxf(mx, b)
	var mx_at := 0
	for i in blurs.size():
		if blurs[i] >= mx:
			mx_at = i
	_ok(mx > 0.004 and blurs[0] < mx * 0.5 and blurs[blurs.size() - 1] < mx * 0.6,
			"糊的长度跟着转速走（最长 %.4f、开头 %.4f、结尾 %.4f）"
			% [mx, blurs[0], blurs[blurs.size() - 1]])
	# 样本太少（探针这边跑不到实时、一次转身只摊到三四帧）就不查这一条 ——
	# 查了也只是在查探针自己的帧率
	# **查"最糊的那一帧落在中段"，不查"正中那一帧最糊"**：探针这边帧长忽长忽短
	# （还夹着存 png 的停顿），采样数组的正中根本不是转身的正中
	var pos := float(mx_at) / maxf(1.0, float(blurs.size() - 1))
	_ok(pos > 0.15 and pos < 0.85,
			"最糊的那一帧落在中段（第 %d/%d 帧 = %.0f%%）" % [mx_at + 1, blurs.size(), pos * 100.0])

	# ---- 手电筒：转身期间一律灭着
	var touch: Node = player.get_node_or_null("touch")
	if touch != null:
		Global.turn_busy = true
		touch.call("set_torch", true)
		await _wait(0.1)
		_ok(not bool(touch.get("torch_on")), "转身期间手电筒被摁着灭")
		Global.turn_busy = false

	# ---- 截图：**摆拍，不是抓拍**
	#
	# 抓拍不行：存一张 2560x1600 的 png 要一百多毫秒，而整段转身只有 360 毫秒 ——
	# 第一张之后时间早就冲过去了，后面四张全是转完之后那个纯黑的身后画面
	# （第一版拍出来就是一张有画面 + 四张全黑）。
	#
	# 摆拍 = 把 `_t` 摆到想要的位置，先叫一次 `_process(0)` 把"上一帧的角度"对齐，
	# 再叫一次 `_process(1/60)` —— 出来的就是**那台机器 60 帧时第 k 帧**的样子，
	# 跟探针自己跑多快没关系。
	await _pose_shots(player, fx, dur)

	# ---- 转回来
	player.call("_on_turn_pressed")
	await _wait(dur + 0.15)
	_ok(Global.player_look and not Global.turn_busy, "转回来了")
	_ok(absf(player.position.y) < 1.0, "相机落回 y=0（实际 %.0f）" % player.position.y)
	var c2 := _param(mat, "center")
	_ok(absf(c2 - c0) < 0.002, "角度回到出发点（差 %.4f）" % absf(c2 - c0))
	_end()


## 没被赋过值的 uniform 读回来是 null —— 别让它把整个 _run 崩掉
func _param(mat: ShaderMaterial, key: String) -> float:
	var v: Variant = mat.get_shader_parameter(key)
	return float(v) if v != null else 0.0


## 摆拍一组：0.08 / 0.25 / 0.5 / 0.75 / 0.95 各一张（0 和 1 没意思，那是实景）
func _pose_shots(player: Node2D, fx: Control, dur: float) -> void:
	var dt := 1.0 / 60.0
	fx.call("play", true)
	await get_tree().process_frame
	# **把它自己的 _process 关掉**：不关的话等截图那一帧它照样在跑，
	# 探针这边一帧一百多毫秒，它当场就跑完 0.36 秒收工了 —— 拍出来全是黑的
	fx.set_process(false)
	for k in SHOT_AT:
		fx.set("_t", maxf(0.0, k * dur - dt))
		fx.call("_process", 0.0)        # 对齐"上一帧转到哪儿了"
		fx.call("_process", dt)         # 这一帧：角度 + 糊多长都按 60 帧算
		await _shot()
	# 摆完把状态收干净：朝向按转过去算，盖板收起来
	fx.call("_stop")
	Global.player_look = false
	await _wait(0.15)


func _shot() -> void:
	await RenderingServer.frame_post_draw
	var img := vp.get_texture().get_image()
	_shots.append(img)
	var p := out.path_join("turn_%02d.png" % _shots.size())
	img.save_png(p)
	print("[turn] ", ProjectSettings.globalize_path(p))


func _wait(sec: float) -> void:
	await get_tree().create_timer(sec).timeout


func _ok(cond: bool, msg: String) -> void:
	if cond:
		print("[turn] PASS  ", msg)
	else:
		printerr("[turn] FAIL  ", msg)
		bad += 1


func _end() -> void:
	print("[turn] 不合格 %d 条" % bad)
	get_tree().quit(1 if bad > 0 else 0)
