extends Node

## 动态背景**看一眼** —— 带窗口截图取证（memory/godot-verify-loop 的第二级）
##
##     python art/script/gdlock.py -- D:/destop/Godot_v4.7.1-stable_win64.exe \
##         --path D:/godot/project/exp art/script/promo/bganim_walk.tscn -- \
##         res://floor_scene/f5/floor5.tscn f5shot lobby,dream,cine
##
##     参数 1  哪个场景（楼层场景，或者 res://ending/prison.tscn）
##     参数 2  出图目录（`user://` 下面）
##     参数 3  走哪几间（逗号分隔）；不给就挑前几间
##
## 每间屋出**三张**：
##
##     <屋>_off.png    图层关掉 = 原来那张底图
##     <屋>_on.png     图层开着、而且**推到最亮的那一刻**
##     <屋>_diff.png   两张相减 x8 —— 一眼看出这一屏到底往哪儿加了光
##     <屋>_seq.png    有"隔一阵来一趟"的那种逐帧才出：停在整段正中间的样子
##
## ## 为什么非要有 `_diff`
##
## 这一套的振幅是**故意做得很小**的（AMP 里最大的一档也才 0.85，屏幕和灯管在
## 0.1 上下）。小到什么程度？截一张图肉眼几乎分不出开没开 —— 那正是想要的效果，
## 但也意味着**"根本没画上"和"画得很淡"长得一模一样**。
##
## 坐标要是算错了（比如忘了减半幅），光会整整齐齐地偏到半个屏幕外去，
## 而单看 `_on.png` 完全发现不了。相减放大 8 倍之后，光斑落在哪儿一目了然：
## 该在指示灯上就在指示灯上，偏了就是偏了。
##
## ## 推到"最亮的那一刻"
##
## 各样东西的相位是错开的（一屋子灯整齐划一地眨最假），所以随便截一帧
## 多半赶上大部分都在暗处。这里直接扫一遍时间轴找 `energy()` 最大的那个
## 时刻再截 —— 要看的是"能画成什么样"，不是"这一秒恰好什么样"。
##
## 渲到 SubViewport 不用主窗口，2560x1600 钉死 —— 同 `floor_walk.gd` 那两个坑。

const SHOT := Vector2i(2560, 1440)
## 进场之后先等多久再截（等淡入放完）
const SETTLE := 2.6
## 扫多长的时间轴找最亮的那一刻（秒）、隔多久取一个样
const SCAN_SEC := 24.0
const SCAN_STEP := 0.04
## 牢房那一屏：推到灯管偏离原样这么多才截（1 = 全灭）
const FLICK_WANT := 0.35
const FLICK_STEPS := 900

var vp: SubViewport
var _dir := ""


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var scene := args[0] if args.size() > 0 else "res://floor_scene/f5/floor5.tscn"
	_dir = "user://" + (args[1] if args.size() > 1 else "bganim_shot")
	var only: PackedStringArray = (args[2].split(",") if args.size() > 2
			else PackedStringArray())
	DirAccess.make_dir_recursive_absolute(_dir)

	vp = SubViewport.new()
	vp.size = SHOT
	vp.transparent_bg = false
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	vp.handle_input_locally = true
	add_child(vp)

	var sc := (load(scene) as PackedScene).instantiate()
	vp.add_child(sc)
	# **等淡入放完**。好几屏进场都盖着一层黑往下淡（牢房 `SCENE_FADE` 是 1.4 秒）。
	# 只等三帧就截的话，两张图都还蒙在 95% 的黑幕底下 —— 差出来的不是图层开没开，
	# 是黑幕又淡掉了几个百分点。2026-09-12 这么白验过一次牢房。
	await get_tree().create_timer(SETTLE).timeout
	await get_tree().process_frame

	var anim := sc.find_child("room_anim", true, false)
	if anim == null:
		anim = sc.find_child("anim", true, false)
	if anim == null:
		printerr("[bganim_walk] %s 里没找到动态图层" % scene)
		get_tree().quit(1)
		return

	var rooms: Array = []
	if sc.has_method(&"rooms"):
		rooms = (sc.call(&"rooms") as Dictionary).keys()
	if only.size() > 0:
		rooms = Array(only)
	if rooms.is_empty():
		rooms = ["_"]

	for rid: String in rooms:
		if rid != "_" and sc.has_method(&"enter"):
			sc.call(&"enter", rid)
			await get_tree().process_frame
			await get_tree().process_frame
		await _pair(anim, rid)
	print("[bganim_walk] 出图在 %s" % ProjectSettings.globalize_path(_dir))
	get_tree().quit(0)


## 找"最值得看的那一刻" -> 截开着的 + 关掉的 -> 相减
##
## 两套图层的挑法不一样：
##
##   `room_anim`     `energy()` 只跟 `_t` 有关，**扫一遍时间轴挑最大的**，
##                   然后把 `_t` 拨回去 —— 可重放，每次截的是同一刻
##   `prison_anim`   灯管闪那一串是**随机排的**（`_roll_flicker`），拨 `_t` 拨不出来。
##                   所以改成**一直推进到它真的闪起来为止**（`|k-1| > FLICK_WANT`）
##                   再截 —— 要看的正是"灯灭了那一下地上那排条影跟着灭"，
##                   平时那点市电微颤肉眼根本分不出来。
## 有"隔一阵来一趟"的那种逐帧（牢房走廊过人 / B2 那只牛来转身）就多截一张，
## **停在整段的正中间** —— 那一刻东西正在画面里，一眼看得出它长什么样、摆在哪儿。
## 不截的话这一段只有数值断言在守：帧都在、框不是整幅，但"人是不是站在门口"看不到。
func _seq_shot(anim: Node, rid: String) -> void:
	var mid := 0.0
	if anim.has_method(&"force_pass"):
		anim.call(&"force_pass")
		anim.call(&"_pass_tick", 0.001)
		mid = float(anim.get(&"_pass_dur")) * 0.5
		anim.call(&"_pass_tick", mid)
	elif anim.has_method(&"force_seq"):
		anim.call(&"force_seq")
		anim.call(&"_process", 0.001)
		anim.call(&"_process", 1.3)
	else:
		return
	await get_tree().process_frame
	await get_tree().process_frame
	vp.get_texture().get_image().save_png("%s/%s_seq.png" % [_dir, rid])
	print("[bganim_walk] %-16s 逐帧那一段截在正中间 -> %s_seq.png" % [rid, rid])
	# 牢房还有一段**一次性**的：按了「贿赂」之后开门。截两张 —— 开到一半、开完
	if anim.has_method(&"play_door") and bool(anim.call(&"play_door")):
		var ds := float(anim.call(&"door_sec"))
		for spec: Array in [[ds * 0.45, "door_half"], [ds * 0.6, "door_open"]]:
			anim.call(&"_door_tick", float(spec[0]))
			await get_tree().process_frame
			await get_tree().process_frame
			vp.get_texture().get_image().save_png("%s/%s_%s.png" % [_dir, rid, spec[1]])
		print("[bganim_walk] %-16s 开门那一段 -> %s_door_half / _door_open.png" % [rid, rid])


func _pair(anim: Node, rid: String) -> void:
	# **先把它冻住**。不冻的话：我这儿刚把时间拨到某一刻，等两帧让画面出来，
	# 这两帧里引擎自己的 `_process` 又把时间往前推了 0.03 秒 —— 灯管闪那一下
	# 只有几十毫秒，等截到图它早就过去了（2026-09-12 踩过：k 明明推到了 0.14，
	# 两张图却几乎一模一样）。
	anim.set_process(false)
	var best := 0.0
	var best_t := 0.0
	if anim.has_method(&"tube_k"):
		var n := 0
		while n < FLICK_STEPS:
			anim.call(&"_tube_tick", SCAN_STEP)
			anim.set(&"_t", float(n) * SCAN_STEP)
			var k := float(anim.call(&"tube_k"))
			if absf(k - 1.0) > best:
				best = absf(k - 1.0)
			if absf(k - 1.0) > FLICK_WANT:
				break
			n += 1
		best_t = float(n) * SCAN_STEP
	elif anim.has_method(&"energy"):
		var t := 0.0
		while t < SCAN_SEC:
			anim.set(&"_t", t)
			var v := absf(float(anim.call(&"energy")))
			if v > best:
				best = v
				best_t = t
			t += SCAN_STEP
		anim.set(&"_t", best_t)
	anim.visible = true
	# 图层是 `_draw()` 画的，改了 `_t` 要叫它重画，不然还是上一帧
	for c in anim.get_children():
		if c is CanvasItem:
			(c as CanvasItem).queue_redraw()
	await get_tree().process_frame
	await get_tree().process_frame
	var on := vp.get_texture().get_image()

	anim.visible = false
	await get_tree().process_frame
	await get_tree().process_frame
	var off := vp.get_texture().get_image()
	anim.visible = true

	on.save_png("%s/%s_on.png" % [_dir, rid])
	off.save_png("%s/%s_off.png" % [_dir, rid])

	# 相减 x8。**取绝对值** —— 减色那一层会让像素变暗，只看正的会漏掉一半
	var d := Image.create(on.get_width(), on.get_height(), false, Image.FORMAT_RGB8)
	var diff := 0.0
	for y in range(0, on.get_height(), 2):
		for x in range(0, on.get_width(), 2):
			var a := on.get_pixel(x, y)
			var b := off.get_pixel(x, y)
			var c := Color(absf(a.r - b.r) * 8.0, absf(a.g - b.g) * 8.0,
					absf(a.b - b.b) * 8.0, 1.0)
			diff += (c.r + c.g + c.b) / 3.0
			d.set_pixel(x, y, c)
			d.set_pixel(x + 1, y, c)
			d.set_pixel(x, y + 1, c)
			d.set_pixel(x + 1, y + 1, c)
	d.save_png("%s/%s_diff.png" % [_dir, rid])
	await _seq_shot(anim, rid)
	anim.set_process(true)
	print("[bganim_walk] %-16s 最亮在 t=%.2f（净 %.3f）  两张差了 %.4f"
			% [rid, best_t, best, diff / float(on.get_width() * on.get_height() / 4)])
