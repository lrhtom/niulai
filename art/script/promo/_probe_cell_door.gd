extends Node

## 探针：**牢门打开那一段不许闪**（用户 2026-09-12「牢房的打开门有异常 一闪一闪的」）
##
##     python art/script/gdlock.py -- python art/script/run_isolated.py \
##         res://art/script/promo/_probe_cell_door.tscn --windowed --resolution 1280x800 \
##         --audio-driver Dummy
##     ... 后面加 `-- twosprite` 就**故意用回出问题的老画法**，这几条必须变红
##     ... 后面加 `-- shots` 顺便把几个相位截下来
##
## **要带窗口**：headless 下 SubViewport 取回来是空的，量什么都是 0。
## **走 run_isolated**：`prison.tscn` 的键面上要印钱数，会读存档。
##
## ## 当时是怎么闪的
##
## 那 18 帧是 RGBA 补丁（`_anim_post.cut_sequence`：RGB 是那一帧的像素、
## alpha 是「跟底板差多少」），原来拿**两个精灵各画一遍**来做交叉淡化 ——
## 下面画第 i 帧、alpha 给 1-f，上面画第 i+1 帧、alpha 给 f。
##
## 可正常混合是**依次盖**的，盖两次之后底板剩下的权重是 `(1-α(1-f))(1-αf)`，
## 不是 `1-α`。α=1 的地方 f=0.5 时底板漏出 **25%** —— 而这儿的底板正是
## **关着门**的那张原图。18 帧撑 1.6 秒，于是每秒 11 下地闪。
##
## 现在改成**一个节点**，在 `code/fx/seq_xfade.gdshader` 里预乘之后混，
## 底板权重永远是 1-A。走廊过人、B2 那只牛来也一起换了（同一个错）。
##
## ## 查什么
##
## 结构    牢门只有**一个**精灵，挂着那张 shader
## 画面    真放一遍，**每一格的中间不许比两头都暗**（那就是闪）——
##         端点取的是整帧、没有混合误差，所以"比两端低多少"就是纯误差
## 走完    末了确实停在门开着，而且比一开始亮（光灌进来了）
##
## ## 这个探针**证得了自己会红**
##
## `-- twosprite` 会把真的那个节点藏起来、当场摆两个老式精灵按老算法推一遍。
## 那一路的最大下探实测 1 个色阶以上，修好之后是 0.0x —— 中间隔着两个数量级。

const PARTS := "res://2d/ending/anim/parts.json"
const SHOT := Vector2i(1280, 800)
const TIMEOUT := 240.0
## 每一格里允许比两端低多少（0..255，只量门那一块）。
## 老画法实测 1 个色阶以上，修好之后 < 0.05
const DIP_MAX := 0.25
## 每帧切几小步
const SUB := 4

var _ok := 0
var _bad := 0
var _ms0 := 0
var _old := false
var _shots := false
var vp: SubViewport
var _rect := Rect2i()


func _ready() -> void:
	_ms0 = Time.get_ticks_msec()
	var args := OS.get_cmdline_user_args()
	_old = args.has("twosprite")
	_shots = args.has("shots")
	if _old:
		print("[celldoor] **故意用回老画法**（两个精灵各画一遍）—— 下面那条应该红")
	_run()


func _process(_dt: float) -> void:
	if Time.get_ticks_msec() - _ms0 > TIMEOUT * 1000.0:
		printerr("[celldoor] 超时")
		get_tree().quit(2)


func _check(what: String, ok: bool, note := "") -> void:
	if ok:
		_ok += 1
		print("  ok   %s%s" % [what, ("  (" + note + ")") if not note.is_empty() else ""])
	else:
		_bad += 1
		print("  BAD  %s%s" % [what, ("  (" + note + ")") if not note.is_empty() else ""])


func _run() -> void:
	await _door()
	print("")
	if _bad == 0:
		print("通过 %d 项" % _ok)
		print("全部通过")
		get_tree().quit(0)
	else:
		printerr("通过 %d 项，**%d 项没过**" % [_ok, _bad])
		get_tree().quit(1)


func _door() -> void:
	print("[celldoor] ---- 开门那一段")
	vp = SubViewport.new()
	vp.size = SHOT
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	vp.handle_input_locally = true
	add_child(vp)
	var sc: Node = (load("res://ending/prison.tscn") as PackedScene).instantiate()
	vp.add_child(sc)
	# **等进场那段淡入放完再量**。不等的话量到的是黑幕在淡，跟门一点关系没有
	# （2026-09-12 验牢房图层时就这么假绿过一次，见 prison-anim-and-walker 那条记忆）。
	var lit := false
	for i in 300:
		await get_tree().process_frame
		if sc.find_child("scene_fade_in", true, false) == null:
			lit = true
			break
	for i in 6:
		await get_tree().process_frame
	_check("进场那段黑幕淡完了", lit)
	var a := sc.find_child("anim", true, false)
	_check("找到 anim 那一层", a != null)
	if a == null:
		return
	_check("图层都加载上了", bool(a.call(&"ready_ok")))

	# ---- 结构：一个节点 + 那张 shader
	var sp: Node = a.get(&"_door_sp")
	_check("牢门只有一个精灵（不是两个各画一遍）", sp != null and sp is Sprite2D)
	if sp != null:
		var mat: Material = (sp as Sprite2D).material
		var sh_path := ""
		if mat is ShaderMaterial and (mat as ShaderMaterial).shader != null:
			sh_path = String((mat as ShaderMaterial).shader.resource_path)
		_check("那个精灵挂着交叉淡化的 shader",
				sh_path.ends_with("seq_xfade.gdshader"), sh_path)

	# ---- 把别的会动的东西按住，只留门
	var tex: Array = a.get(&"_door_tex")
	var dur := float(a.call(&"door_sec"))
	_check("那 18 帧都加载上了", tex.size() >= 12, "%d 张" % tex.size())
	if tex.is_empty():
		return
	_check("play_door 放得起来", bool(a.call(&"play_door")))
	# **set_process(false) 必须放在 play_door 后面** —— play_door 自己会把 _process
	# 打开，放前面的话引擎和我这儿一起推时间，量到的相位全是错的
	a.set_process(false)
	a.set(&"_pass_t", -1.0)
	a.set(&"_pass_next", 1.0e9)
	var dust: Node = a.get(&"_dust")
	if dust != null:
		# 灰尘自己有一套模拟，冻住它，不然它那点噪声混进亮度曲线里
		(dust as CPUParticles2D).speed_scale = 0.0

	var old_a: Sprite2D = null
	var old_b: Sprite2D = null
	if _old:
		(sp as Sprite2D).visible = false
		var at: Vector2 = (sp as Sprite2D).position
		for k in 2:
			var s2 := Sprite2D.new()
			s2.centered = false
			s2.position = at
			s2.visible = false
			a.add_child(s2)
			if k == 0:
				old_a = s2
			else:
				old_b = s2

	# ---- 量：每帧切 SUB 小步，整段推一遍
	var n := (tex.size() - 1) * SUB + 1
	var step := dur / float(n - 1)
	_rect = _door_rect()
	if _shots:
		DirAccess.make_dir_recursive_absolute("user://celldoor")
	var lum: Array[float] = []
	for j in n:
		if _old:
			# **老画法这一路不能叫 `_door_tick`** —— 它里面的 `show_pair()` 每次都会把
			# 真的那个节点重新显示出来（我在上面藏的只管一帧），于是真的那层在下面
			# 把底板盖严了，两个老精灵叠在上面，缺口当场被补上、什么都测不出来。
			# 直接推 `_door_t`，画面全交给这两个老精灵。
			a.set(&"_door_t", float(j) * step)
			_old_draw(tex, float(j) * step, dur, old_a, old_b)
		elif j == 0:
			a.call(&"_door_tick", 0.0)
		else:
			a.call(&"_door_tick", step)
		await get_tree().process_frame
		await get_tree().process_frame
		lum.append(_mean())
		# 整段每半帧存一张：**帧边界（j%SUB==0）和帧中间（==SUB/2）都要有**，
		# 老画法的缺口正是出在"中间"那一张上，只存帧边界是看不出来的
		if _shots and (j % SUB == 0 or j % SUB == SUB / 2):
			vp.get_texture().get_image().save_png(
					"user://celldoor/%s%03d.png" % ["old_" if _old else "", j])

	# ---- 判：每一格里的最低点不许比两端低
	var worst := 0.0
	var worst_i := -1
	var rows: Array[String] = []
	for k in (tex.size() - 1):
		var e0: float = lum[k * SUB]
		var e1: float = lum[(k + 1) * SUB]
		var lo := minf(e0, e1)
		var dip := 0.0
		for j in range(k * SUB + 1, (k + 1) * SUB):
			dip = maxf(dip, lo - lum[j])
		rows.append("%d:%.2f" % [k, dip])
		if dip > worst:
			worst = dip
			worst_i = k
	print("    每一格的下探（色阶）：" + "  ".join(rows))
	# 上面那 68 小步加起来正好是 dur，浮点上差一丝就还没到头。
	# 真游戏里 `_process` 会一直加，所以这儿补一下再问"放完没有"
	if _old:
		a.set(&"_door_t", dur + 0.05)
	else:
		a.call(&"_door_tick", 0.05)
	_check("每一帧中间都没有比两头暗（不闪）", worst <= DIP_MAX,
			"最大下探 %.3f 色阶 @ 第 %d 格，允许 %.2f" % [worst, worst_i, DIP_MAX])
	_check("放完了停在门开着", bool(a.call(&"door_open")))
	_check("门开了比一开始亮（光灌进来）", lum[lum.size() - 1] > lum[0] + 1.0,
			"%.1f -> %.1f" % [lum[0], lum[lum.size() - 1]])
	if _shots:
		print("    图 -> %s" % ProjectSettings.globalize_path("user://celldoor"))
	sc.queue_free()
	await get_tree().process_frame


## 老画法：两个精灵各画一遍（**这是坏的那一版**，只给 `-- twosprite` 用）
func _old_draw(tex: Array, t: float, dur: float, a: Sprite2D, b: Sprite2D) -> void:
	var f := clampf(t / dur, 0.0, 1.0) * float(tex.size() - 1)
	var i := mini(int(f), tex.size() - 1)
	var frac := f - float(i)
	a.texture = tex[i]
	a.visible = true
	a.self_modulate.a = 1.0 - frac
	if i + 1 < tex.size():
		b.texture = tex[i + 1]
		b.visible = true
		b.self_modulate.a = frac
	else:
		a.self_modulate.a = 1.0
		b.visible = false


## 门那块补丁在视口上占哪一块（按 parts.json + COVER 算，别在截图上量）
func _door_rect() -> Rect2i:
	var f := FileAccess.open(PARTS, FileAccess.READ)
	if f == null:
		return Rect2i(Vector2i.ZERO, SHOT)
	var j: Variant = JSON.parse_string(f.get_as_text())
	f.close()
	if typeof(j) != TYPE_DICTIONARY or not (j as Dictionary).has("door"):
		return Rect2i(Vector2i.ZERO, SHOT)
	var d: Dictionary = j
	var plate := Vector2(float(d["size"][0]), float(d["size"][1]))
	var r: Array = (d["door"] as Dictionary)["rect"]
	var vps := Vector2(SHOT)
	var s := maxf(vps.x / plate.x, vps.y / plate.y)
	var off := (vps - plate * s) * 0.5
	var p0 := off + Vector2(float(r[0]), float(r[1])) * s
	var p1 := p0 + Vector2(float(r[2]), float(r[3])) * s
	var q0 := Vector2i(maxi(int(p0.x), 0), maxi(int(p0.y), 0))
	var q1 := Vector2i(mini(int(p1.x), SHOT.x), mini(int(p1.y), SHOT.y))
	return Rect2i(q0, q1 - q0)


## 门那一块的平均亮度（0..255）。**只量那一块** —— 摊到整幅上会被压暗的黑底
## 和字稀释掉，本来就只有一两个色阶的事，稀释完就淹了
func _mean() -> float:
	var im := vp.get_texture().get_image()
	var s := 0.0
	var n := 0
	var y := _rect.position.y
	while y < _rect.end.y:
		var x := _rect.position.x
		while x < _rect.end.x:
			var c := im.get_pixel(x, y)
			s += (c.r + c.g + c.b) / 3.0
			n += 1
			x += 4
		y += 4
	return s / maxf(1.0, float(n)) * 255.0
