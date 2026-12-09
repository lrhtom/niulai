extends Node2D

## 录像：把**首页动起来之后的样子**逐帧存下来，给 `art/script/rec_gate_mp4.py` 压成 MP4。
##
##     Godot --path <项目> --resolution 1280x800 --position 0,0 --fixed-fps 30 \
##           res://art/script/promo/_rec_gate.tscn
##     python art/script/rec_gate_mp4.py
##
## 帧落在 `user://rec_gate/f%05d.png`（目录名是**项目名**，见 memory/godot-verify-loop）。
##
## ## `--fixed-fps 30` 不能省
##
## 每帧都要 `save_png()`，一帧几十毫秒 —— 按真实时间跑的话 `delta` 会被拖成
## 0.05 秒往上，录出来的东西全是慢动作，车"开"过去要十几秒。
## `--fixed-fps` 让引擎**不管实际花了多久，都按 1/30 秒报 delta**，
## 这正是它设计出来的用途。
##
## ## 事件是**排好的**，不等它自己随机
##
## 那几件东西平时是随机节奏（窗 6~18 秒、招牌 22~55 秒、车 26~62 秒）。
## 照那个录的话，一段 24 秒的片子大概率一辆车都等不到。
## 所以这儿按 `CUES` 挨个点名触发，保证片子里每样都出现、而且不打架。
##
## **开场那四拍是真跑的**（不是跳过去的）：那是首页最该给人看的一段。

const SCENE := "res://gate.tscn"
const FPS := 30
const SECONDS := 24.0
const OUT := "user://rec_gate"

## 冻住背景的 8 字飘移（车 / 招牌 / 窗灯照常动）。
##
## **这是为了 GIF 的体积。** GIF 靠「这一帧跟上一帧哪些像素没变」压缩，而飘移
## 让整幅画面每帧都在动 —— 实测右上角那片什么都没发生的天空，帧间平均差
## 仍有 1.95（全画面才 2.80），也就是**七成的帧间变化是飘移贡献的**，
## 19% 的像素每帧都在变。关掉之后能省一大截。
##
## 只关 `gate.gd` 自己的 `_process`（那里面**只做飘移**，见它 458 行起），
## 车和招牌在 `bg/anim` 自己的 `_process` 上，不受影响。
## 开场那四拍走的是 tween，也不受影响。
##
## 录 MP4 时应该**关掉这个开关**（留着飘移更好看）；只有做缩略图 GIF 才开。
## **默认关**：这个录像器本来的活是出 MP4，那边留着飘移更好看。
## 只有做缩略图 GIF 时才临时改成 true。
const FREEZE_DRIFT := false

## [秒, 干什么, 参数]
const CUES := [
	[5.0, "win", 0],
	[7.0, "sign", 0],
	[8.6, "win", 1],
	[10.0, "car", "near"],
	[14.5, "win", 2],
	[15.2, "winoff", 0],
	[16.0, "sign", 0],
	[17.5, "car", "far"],
	[21.5, "winoff", 1],
	[22.4, "win", 3],
]

var _gate: Node
var _anim: Node
var _done: Array[bool] = []


func _ready() -> void:
	if name != "runner":
		var r := Node2D.new()
		r.name = "runner"
		r.set_script(get_script())
		get_tree().root.add_child.call_deferred(r)
		get_tree().create_timer(900.0).timeout.connect(func() -> void:
			print("[rec] TIMEOUT")
			get_tree().quit(2))
		return
	_run()


func _run() -> void:
	# **切英文录**（用户令 2026-09-09：宣传物料统一走英文）。
	# 走 `_set_locale_internal(code, false)` 而不是 `set_locale()` ——
	# 后者会把语言写进玩家的 settings.cfg，录一段英文片就把用户自己的游戏
	# 改成英文了（同 shot.gd 的 `loc:` 那条注释）。
	I18n._set_locale_internal("en", false)
	print("[rec] locale = ", I18n.current_locale())
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	for i in CUES.size():
		_done.append(false)
	# ---- **先开一份"预热用"的 gate 把车的纹理载进来，再开正式那一份**
	#
	# 车那 171 张图是后台线程载的，要五六秒。等在正式那一份上的话，
	# 开场四拍（0~4 秒）在等的过程中就演完了 —— 录出来第一帧就是菜单，
	# 首页最该给人看的那一段没了。
	# 载完之后 Godot 的资源缓存里已经有这些纹理，第二份 gate 一帧就拿到。
	var warm: Node = (load(SCENE) as PackedScene).instantiate()
	add_child(warm)
	var wa: Node = warm.get_node_or_null(^"bg/anim")
	var waited := 0.0
	while wa != null and waited < 60.0:
		var ready: Dictionary = wa.get("_car_ready")
		var ok := not ready.is_empty()
		for k: String in ready.keys():
			if not ready[k]:
				ok = false
		if ok:
			break
		await get_tree().process_frame
		waited += 1.0 / float(FPS)
	print("[rec] 车帧载完，等了 %.1f 秒（逻辑时间）" % waited)
	remove_child(warm)
	warm.queue_free()
	await get_tree().process_frame

	_gate = (load(SCENE) as PackedScene).instantiate()
	add_child(_gate)
	_anim = _gate.get_node_or_null(^"bg/anim")
	if FREEZE_DRIFT:
		_gate.set_process(false)
		# **关掉 _process 之后必须把 bg 摆回中心。**
		# gate.gd 里那一句是 `_bg.position = home + fig8 + 鼠标` ——
		# 居中（home）跟飘移（fig8）**是同一句写的**，`_fit_bg()` 只算好
		# 缩放和 home 这个 meta，从不自己写 position。所以一关 _process，
		# 背景就掉回原点 (0,0)、只铺住左上角一块，其余全黑。
		# 第一版就是这么录废的（1280x800 里只有 25% 不是黑的）。
		var bg := _gate.get_node_or_null(^"bg") as Node2D
		if bg != null:
			bg.position = bg.get_meta(&"home", Vector2.ZERO)
		print("[rec] 飘移已冻住（车/招牌照常），bg 摆回 ", bg.position if bg != null else "?")
	# 第二份是从零开始的，开场四拍从这一帧起算
	var total := int(SECONDS * FPS)
	for i in total:
		var t := float(i) / float(FPS)
		_fire(t)
		await RenderingServer.frame_post_draw
		var img := get_viewport().get_texture().get_image()
		img.save_png("%s/f%05d.png" % [OUT, i])
		if i % 90 == 0:
			print("[rec] %d / %d" % [i, total])
	print("[rec] 完事：%d 帧 -> %s" % [total, ProjectSettings.globalize_path(OUT)])
	get_tree().quit(0)


func _fire(t: float) -> void:
	if _anim == null:
		return
	for k in CUES.size():
		if _done[k] or t < float(CUES[k][0]):
			continue
		_done[k] = true
		var what := String(CUES[k][1])
		var arg: Variant = CUES[k][2]
		match what:
			"win":
				var wins: Array = _anim.get("_wins")
				var st: Array = _anim.get("_win_state")
				var i := int(arg)
				if i < wins.size():
					st[i] = 60.0
					_anim.call("_fade", wins[i], 1.0, 0.5)
			"winoff":
				var wins2: Array = _anim.get("_wins")
				var st2: Array = _anim.get("_win_state")
				var i2 := int(arg)
				if i2 < wins2.size():
					st2[i2] = 0.0
					_anim.call("_fade", wins2[i2], 0.0, 0.7)
			"sign":
				# 把倒计时清零，下一帧 `_tick_sign` 自己会抖一串
				_anim.set("_sign_t", 0.0)
			"car":
				_anim.call("_start_car", String(arg))
		print("[rec] %.1fs  %s %s" % [t, what, arg])
