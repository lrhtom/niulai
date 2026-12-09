extends Node2D
## 「回家」那间屋动起来（code/home_anim.gd）的回归探针。
##
##     Godot --headless --path <项目> art/script/promo/_probe_home_anim.tscn
##
## 带窗口多拍几张图、并用**两张图相减**证明每一样真的画出来了
## （gate 那边学到的：「位置对、纹理对、visible 是 true」证明不了它画出来了）：
##     Godot --path <项目> --resolution 1280x800 --position 0,0 \
##           art/script/promo/_probe_home_anim.tscn -- shots
## 截图落在 user://homeanim/。
##
## 这一屏不碰存档（home.gd 只读邮箱未读数），所以不用换号位。

const HOME := "res://home-behind_the_screen.tscn"
const ANIM := preload("res://code/home_anim.gd")
const TIMEOUT := 90.0

var _ok := 0
var _bad := 0
var _shots := false


func _ready() -> void:
	if name != "runner":
		var r := Node2D.new()
		r.name = "runner"
		r.set_script(get_script())
		r.set("_shots", "shots" in OS.get_cmdline_user_args()
				and DisplayServer.get_name() != "headless")
		get_tree().root.add_child.call_deferred(r)
		get_tree().create_timer(TIMEOUT).timeout.connect(func() -> void:
			print("[homeanim] TIMEOUT")
			get_tree().quit(2))
		return
	_run()


func _check(what: String, cond: bool, extra := "") -> void:
	if cond:
		_ok += 1
		print("  ok   %-44s %s" % [what, extra])
	else:
		_bad += 1
		print("  错!  %-44s %s" % [what, extra])


func _wait(s: float) -> void:
	await get_tree().create_timer(s).timeout


func _grab() -> Image:
	await RenderingServer.frame_post_draw
	return get_viewport().get_texture().get_image()


func _save(img: Image, nm: String) -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("user://homeanim"))
	var p := "user://homeanim/%s.png" % nm
	img.save_png(p)
	print("  [shot] %s" % ProjectSettings.globalize_path(p))


## 两张截图在某个矩形（截图像素）里的平均差（0..1）
func _diff(a: Image, b: Image, r: Rect2i) -> float:
	var s := 0.0
	var n := 0
	for y in range(r.position.y, r.end.y, 2):
		for x in range(r.position.x, r.end.x, 2):
			var ca := a.get_pixel(x, y)
			var cb := b.get_pixel(x, y)
			s += absf(ca.r - cb.r) + absf(ca.g - cb.g) + absf(ca.b - cb.b)
			n += 1
	return s / float(maxi(1, n) * 3)


# ============================================================================
func _run() -> void:
	print("[homeanim] 回家那间屋 · 窗帘 / 灯光呼吸 / 烟感灯")
	get_tree().change_scene_to_file(HOME)
	await _wait(1.2)
	var cur := get_tree().current_scene
	_check("进得了家", cur != null and cur.scene_file_path == HOME,
			cur.scene_file_path if cur else "")
	if cur == null:
		return _end()
	var bg := cur.get_node_or_null(^"bg") as Sprite2D
	var anim := cur.get_node_or_null(^"bg/anim")
	_check("bg 底下有 anim", anim != null)
	if bg == null or anim == null:
		return _end()
	_check("anim 是 bg 的第一个孩子（热点按钮画在它上面）", anim.get_index() == 0,
			str(anim.get_index()))
	var parts: Dictionary = anim.get("parts")
	_check("读到 parts.json", not parts.is_empty())
	if parts.is_empty():
		return _end()
	var half := bg.texture.get_size() * 0.5
	var g: Dictionary = parts["gust"]
	var r: Array = g["rect"]
	var a := anim.get_node_or_null(^"gust_a") as Sprite2D
	var b := anim.get_node_or_null(^"gust_b") as Sprite2D
	_check("风那一块两张图层都在", a != null and b != null)
	if a != null:
		_check("摆在矩形左上角（bg 局部坐标）",
				a.position.is_equal_approx(Vector2(float(r[0]), float(r[1])) - half), str(a.position))
		_check("图层尺寸 = 矩形尺寸", a.texture.get_size() == Vector2(float(r[2]), float(r[3])),
				str(a.texture.get_size()))
	_check("矩形在图内", int(r[0]) >= 0 and int(r[1]) >= 0
			and int(r[0]) + int(r[2]) <= 2880 and int(r[1]) + int(r[3]) <= 960, str(r))
	var led := anim.get_node_or_null(^"smoke_led") as Node2D
	var lp: Array = parts["led"]
	_check("烟感灯在 parts 标的那一点", led != null and led.position.is_equal_approx(
			Vector2(float(lp[0]), float(lp[1])) - half), str(led.position) if led else "")
	var mat := bg.material as ShaderMaterial
	_check("底板挂着呼吸 shader", mat != null and mat.shader == preload("res://2d/fx/home_breath.gdshader"))

	# ---- 呼吸：量 8 秒，值在 [0, BREATH_MAX] 里、而且真的在变
	var lo := 1.0
	var hi := -1.0
	var t := 0.0
	while t < 8.0:
		await get_tree().process_frame
		t += get_process_delta_time()
		var br := float(anim.get("breath"))
		lo = minf(lo, br)
		hi = maxf(hi, br)
	_check("呼吸在 0..%.2f 之间" % ANIM.BREATH_MAX, lo >= 0.0 and hi <= ANIM.BREATH_MAX + 1e-4,
			"%.3f..%.3f" % [lo, hi])
	_check("呼吸真的在起伏（幅度 > 一半）", hi - lo > ANIM.BREATH_MAX * 0.5, "%.3f" % (hi - lo))
	if mat != null:
		_check("shader 的 breath 跟着走", is_equal_approx(float(mat.get_shader_parameter("breath")),
				float(anim.get("breath"))))

	# ---- 烟感灯：量 3.6 秒（三个周期），亮的时间占比 ≈ (ON + FADE) / PERIOD，亮灭换了 ≈ 6 次
	var lit := 0.0
	var flips := 0
	var was := false
	t = 0.0
	while t < ANIM.LED_PERIOD * 3.0:
		await get_tree().process_frame
		var dt := get_process_delta_time()
		t += dt
		var on := float(anim.get("led_level")) > 0.5
		if on:
			lit += dt
		if on != was:
			flips += 1
			was = on
	var want := (ANIM.LED_ON + ANIM.LED_FADE) / ANIM.LED_PERIOD
	_check("烟感灯亮的时间占比 ≈ %.2f" % want, absf(lit / t - want) < 0.08, "%.2f" % (lit / t))
	_check("三个周期亮灭换了 5~7 次", flips >= 5 and flips <= 7, str(flips))

	# ---- 风：整阵 / 半阵，都要回到第 0 帧
	var n := int(g["frames"])
	anim.set("_wait", 999.0)          # 别让随机那一阵插进来
	anim.call("gust_now", 1.0)
	var top := 0.0
	t = 0.0
	while t < 6.0 and bool(anim.call("gusting")):
		await get_tree().process_frame
		t += get_process_delta_time()
		top = maxf(top, float(anim.get("pos")))
	_check("整阵：播到最后一帧", top >= float(n - 1) - 0.6, "%.1f / %d" % [top, n - 1])
	_check("整阵：播完回到第 0 帧", float(anim.get("pos")) == 0.0 and not bool(anim.call("gusting")))
	_check("整阵：用了约 %.1f 秒" % float(g["dur"]), absf(t - float(g["dur"])) < 0.4, "%.2f" % t)
	anim.call("gust_now", 0.5)
	top = 0.0
	t = 0.0
	while t < 6.0 and bool(anim.call("gusting")):
		await get_tree().process_frame
		t += get_process_delta_time()
		top = maxf(top, float(anim.get("pos")))
	_check("半阵：最远到一半左右", absf(top - float(n - 1) * 0.5) < 1.2, "%.1f" % top)
	_check("半阵：倒回第 0 帧", float(anim.get("pos")) == 0.0)
	_check("随机那一阵会自己来（_wait 在数）", float(anim.get("_wait")) > 0.0)

	# ---- 热点按钮还在、还点得到（anim 没盖住它们）
	var btns := bg.find_children("*", "BaseButton", true, false)
	_check("两颗热点按钮还在", btns.size() >= 2, str(btns.size()))

	if _shots:
		await _shots_run(cur, anim, bg)
	if "rec" in OS.get_cmdline_user_args() and DisplayServer.get_name() != "headless":
		await _rec(cur, anim, bg)
	_end()


## `-- rec`（配 --fixed-fps 20）：相机对着窗，来一整阵风，逐帧存 4.5 秒，
## 拿去拼 GIF 给人看（art/script/promo/_probe_home_anim.gd 同目录没有拼图脚本，
## 用 PIL 直接拼就行）。烟感灯和呼吸照常跑，所以 GIF 里三样都在动。
func _rec(cur: Node, anim: Node, bg: Sprite2D) -> void:
	var look := cur.get_node_or_null(^"look") as Camera2D
	if look == null:
		return
	look.set_process(false)
	anim.set_process(true)
	var parts: Dictionary = anim.get("parts")
	var r: Array = parts["gust"]["rect"]
	var half := bg.texture.get_size() * 0.5
	look.position = Vector2((float(r[0]) + float(r[2]) * 0.5 - half.x) * bg.scale.x, 0.0)
	look.force_update_scroll()
	anim.set("_wait", 999.0)
	await _wait(0.3)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("user://homeanim/rec"))
	anim.call("gust_now", 1.0)
	for i in 90:
		var img := await _grab()
		img.save_png("user://homeanim/rec/%03d.png" % i)
	print("  [rec] 90 帧 -> %s" % ProjectSettings.globalize_path("user://homeanim/rec"))


## 带窗口时：相机转到窗那头，拍「静止 / 风最猛 / 灯最暗 / 烟感灯亮」四张，
## 两两相减证明各自真的画出来了。
func _shots_run(cur: Node, anim: Node, bg: Sprite2D) -> void:
	var look := cur.get_node_or_null(^"look") as Camera2D
	if look == null:
		return
	# 冻住相机和动画，全部手摆
	look.set_process(false)
	anim.set_process(false)
	var parts: Dictionary = anim.get("parts")
	var r: Array = parts["gust"]["rect"]
	var half := bg.texture.get_size() * 0.5
	var cx := (float(r[0]) + float(r[2]) * 0.5 - half.x) * bg.scale.x
	look.position = Vector2(cx, 0.0)
	look.force_update_scroll()
	var mats: Array = anim.get("_mats")
	var set_breath := func(v: float) -> void:
		for m: ShaderMaterial in mats:
			m.set_shader_parameter("breath", v)
	var led := anim.get_node(^"smoke_led")
	var set_led := func(v: float) -> void:
		(led.get_node(^"core") as Sprite2D).modulate.a = v
		(led.get_node(^"halo") as Sprite2D).modulate.a = v * ANIM.LED_HALO_A
	set_breath.call(0.0)
	set_led.call(0.0)
	anim.call("_show", 0.0)
	await _wait(0.2)
	var rest := await _grab()
	_save(rest, "00_rest")
	var n := int(parts["gust"]["frames"])
	anim.call("_show", float(n - 1) * 0.5)
	await _wait(0.1)
	var peak := await _grab()
	_save(peak, "01_gust_peak")
	anim.call("_show", 0.0)
	set_breath.call(ANIM.BREATH_MAX)
	await _wait(0.1)
	var dim := await _grab()
	_save(dim, "02_breath_dim")
	set_breath.call(0.0)
	set_led.call(1.0)
	await _wait(0.1)
	var lit := await _grab()
	_save(lit, "03_led_on")
	set_led.call(0.0)
	# 截图像素 <- bg 像素：屏幕 = (bg 局部 * 2 - 相机) + 半屏，再按截图/视口缩
	var vs := get_viewport().get_visible_rect().size
	var k := float(rest.get_width()) / vs.x
	var to_shot := func(px: Vector2) -> Vector2:
		return ((px - half) * bg.scale - look.position + vs * 0.5) * k
	var g0: Vector2 = to_shot.call(Vector2(float(r[0]), float(r[1])))
	var g1: Vector2 = to_shot.call(Vector2(float(r[0] + r[2]), float(r[1] + r[3])))
	var gr := Rect2i(Vector2i(g0), Vector2i(g1 - g0)).intersection(
			Rect2i(0, 0, rest.get_width(), rest.get_height()))
	var lp: Array = parts["led"]
	var lc: Vector2 = to_shot.call(Vector2(float(lp[0]), float(lp[1])))
	var lr := Rect2i(Vector2i(lc) - Vector2i(24, 24), Vector2i(48, 48)).intersection(
			Rect2i(0, 0, rest.get_width(), rest.get_height()))
	var d_gust := _diff(rest, peak, gr)
	var d_led := _diff(rest, lit, lr)
	var d_dim := _diff(rest, dim, Rect2i(0, 0, rest.get_width(), rest.get_height()))
	_check("截图：风最猛那一帧跟静止真的不一样", d_gust > 0.004, "%.4f" % d_gust)
	_check("截图：烟感灯亮起来那一小块变红了", d_led > 0.02, "%.4f" % d_led)
	var c_on := lit.get_pixelv(Vector2i(lc))
	_check("截图：灯芯那一点是红的", c_on.r > c_on.g * 1.6 and c_on.r > 0.35, str(c_on))
	_check("截图：灯最暗时整幅变暗了一点", d_dim > 0.002, "%.4f" % d_dim)


func _end() -> void:
	print("[homeanim] === %d 通过 / %d 失败 ===" % [_ok, _bad])
	get_tree().quit(0 if _bad == 0 else 1)
