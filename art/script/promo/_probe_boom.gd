extends Node

## 探针：自爆结局那一屏（Blender 板子 + 2D 图层版，2026-09-10）—— 逐层炸 / 烧 / 8 字 / 字幕
##
##     Godot --path . --windowed --resolution 640x400 --position 0,0 \
##           --audio-driver Dummy --fixed-fps 60 --quit-after 6000 \
##           art/script/promo/_probe_boom.tscn -- user://boom
##
## **要带窗口跑**：headless 是 dummy 渲染器，截出来是空的，而这一屏
## 最该查的正是"画出来了没有"。`--fixed-fps 60` 让那一屏的时钟按 1/60 走，
## 截图的时刻才对得上（同 _rec_gate 的理由）。
##
## ## 查什么
##
##   · 三张序列图 + 每层的灭 / 烧图层都载进来了（七层：六层 + 屋面）
##   · 炸过之后：这一层的灭图层盖上了、爆炸序列帧在放、碎块在飞
##   · 烧起来之后：火苗序列帧排上了、烧图层亮着、烟在冒、火声在放（循环）
##   · 镜头真的在走 8 字（最后一炸之后两个时刻底板位置不同）
##   · 字幕按 `subs_at()` 那一刻出来，句数对
##   · **截图相减**：炸前 / 炸后那两张真的不一样，烧着的两张也不一样 ——
##     「属性对」证明不了「画出来了」（memory/gate-background-animated 那条教训）
##
## ## 不碰玩家存档
##
## 这一屏只在最后一句翻完才写盘（`go_to_jail`），这里**永远不翻到最后一句**。
## 再加一道：换到 9 号位跑（同 _probe_ending 的 SCRATCH），从根上不碰那三个号。

const SCENE := "res://ending/boom.tscn"
const SCRATCH := 9
const TIMEOUT := 120.0

var _vp: SubViewport
var _sc: Node
var _out := "user://boom"
var _ok := 0
var _bad := 0
var _ms0 := 0
var _fr0 := 0


func _ready() -> void:
	var a := OS.get_cmdline_user_args()
	_out = a[0] if a.size() > 0 else "user://boom"
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	get_tree().create_timer(TIMEOUT).timeout.connect(func() -> void:
		print("[boom] TIMEOUT")
		get_tree().quit(2))
	_wipe()
	PlayersData.slot = SCRATCH
	PlayersData.data = PlayersData.DEFAULT.duplicate(true)

	_vp = SubViewport.new()
	_vp.size = Vector2i(
			int(ProjectSettings.get_setting("display/window/size/viewport_width", 2560)),
			int(ProjectSettings.get_setting("display/window/size/viewport_height", 1600)))
	_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_vp.handle_input_locally = true
	add_child(_vp)
	DirAccess.make_dir_recursive_absolute(_out)
	_run()


func _exit_tree() -> void:
	_wipe()


func _wipe() -> void:
	var p := PlayersData.slot_path(SCRATCH)
	if FileAccess.file_exists(p):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(p))


func _run() -> void:
	var ps := load(SCENE) as PackedScene
	_check("载得进 boom.tscn", ps != null)
	if ps == null:
		_finish()
		return
	_sc = ps.instantiate()
	_vp.add_child(_sc)
	await _wait(6)
	_ms0 = Time.get_ticks_msec()
	_fr0 = Engine.get_process_frames()

	var floors: Array = _sc.get("_floors")
	_check("七层（六层 + 屋面）", floors.size() == 7, "实际 %d" % floors.size())
	var with_tex := 0
	for fl in floors:
		if (fl.get("dark") as Sprite2D).texture != null and (fl.get("fire") as Sprite2D).texture != null:
			with_tex += 1
	_check("每层的灭 / 烧图层都有图", with_tex == floors.size(), "%d / %d" % [with_tex, floors.size()])
	_check("三张序列图载进来了", _sc.get("_tex_flame") != null and _sc.get("_tex_boom") != null
			and _sc.get("_tex_smoke") != null)
	_check("底板载进来了", (_sc.get("_bg") as Sprite2D).texture != null)
	_check("广场火光那一层在", _sc.get("_ground") != null)
	if floors.is_empty():
		_finish()
		return

	var t_first := float(_sc.get("T_FIRST"))
	var t_step := float(_sc.get("T_STEP"))
	var t_last := float(_sc.call("last_blast_at"))
	var t_subs := float(_sc.call("subs_at"))

	# ---- 炸前
	await _until(t_first - 0.3)
	var before := await _shot("00_before")
	_check("炸前没有一层炸过", int(_sc.get("_next")) == 0)

	# ---- 第一层炸了
	await _until(t_first + 0.35)
	var blast := await _shot("01_blast_1f")
	_check("第一层炸过了", int(_sc.get("_next")) == 1)
	var f0: Object = floors[0]
	_check("1F 的灭图层盖上了", (f0.get("dark") as Sprite2D).modulate.a > 0.95)
	_check("爆炸序列帧在放", (_sc.get("_booms") as Array).size() >= 2,
			"%d 团" % (_sc.get("_booms") as Array).size())
	_check("碎块在飞", (f0.get("debris") as CPUParticles2D).emitting)
	_check("★ 炸前 / 炸后那两张真的不一样", _differs(before, blast) > 3000)

	# ---- 炸到一半
	await _until(t_first + 3.0 * t_step + 0.25)
	await _shot("02_blast_mid")
	_check("炸到第四层", int(_sc.get("_next")) == 4)

	# ---- 全炸完、烧起来
	await _until(t_last + 1.6)
	var burn_a := await _shot("03_burning")
	_check("七层全炸了", int(_sc.get("_next")) == 7)
	var burning := 0
	var flames := 0
	var smokes := 0
	for fl in floors:
		if bool(fl.get("burning")):
			burning += 1
		flames += (fl.get("flames") as Array).size()
		smokes += (fl.get("smokes") as Array).size()
	_check("七层全在烧", burning == 7, "%d 层" % burning)
	_check("窗带上排了火苗", flames >= 20, "%d 朵" % flames)
	_check("烟在冒", smokes >= 3, "%d 团" % smokes)
	_check("1F 的烧图层亮着", (f0.get("fire") as Sprite2D).modulate.a > 0.5,
			"a=%.2f" % (f0.get("fire") as Sprite2D).modulate.a)
	_check("火星在飘", (f0.get("embers") as CPUParticles2D).emitting)
	var fs: AudioStreamPlayer = _sc.get("_fire_sfx")
	_check("火声在放（循环）", fs.playing and fs.stream is AudioStreamWAV
			and (fs.stream as AudioStreamWAV).loop_mode == AudioStreamWAV.LOOP_FORWARD)
	_check("字幕还没出", not bool(_sc.get("_subs")))
	var bg: Sprite2D = _sc.get("_bg")
	var p1 := bg.position

	# ---- 8 字：再过两秒位置得变了
	await _until(t_last + 3.6)
	var burn_b := await _shot("04_burning_eight")
	var p2 := bg.position
	_check("★ 镜头在走 8 字（两个时刻底板位置不同）", p1.distance_to(p2) > 8.0,
			"%.1f 像素" % p1.distance_to(p2))
	_check("★ 烧着的两张也不一样（火在动）", _differs(burn_a, burn_b) > 1500)

	# ---- 字幕
	await _until(t_subs + 0.7)
	await _shot("05_subs_line1")
	_check("字幕按点出来了", bool(_sc.get("_subs")))
	var ty: Node = _sc.get("_typer")
	var n: int = int(ty.call("line_count"))
	_check("字幕有正文", n >= 5, "%d 句" % n)
	_check("正在第一句", int(ty.call("at")) == 0)
	# 翻到倒数第二句拍一张。**绝不翻完** —— 最后一句翻完会 go_to_jail + 切场景。
	for i in maxi(0, n - 2):
		ty.call("_next")
		await _wait(3)
	await _wait(60)
	await _shot("06_subs_last")
	_check("停在倒数第二句", int(ty.call("at")) == n - 2, "at=%d" % int(ty.call("at")))
	_check("没写盘（探针位没有文件）",
			not FileAccess.file_exists(PlayersData.slot_path(SCRATCH)))
	_finish()


func _finish() -> void:
	# 实际帧率：`--fixed-fps 60` 下时钟按 1/60 走，但真跑了多久是另一回事。
	var ms := Time.get_ticks_msec() - _ms0
	var fr := Engine.get_process_frames() - _fr0
	if ms > 0:
		print("[boom] 实际 %.1f fps（%d 帧 / %.1f 秒，2560x1600 SubViewport）"
				% [fr * 1000.0 / float(ms), fr, ms / 1000.0])
	print("[boom] === %d 通过 / %d 失败 ===   图 -> %s"
			% [_ok, _bad, ProjectSettings.globalize_path(_out)])
	get_tree().quit(1 if _bad > 0 else 0)


# ---------------------------------------------------------------- 工具
func _until(t: float) -> void:
	var guard := 0
	while float(_sc.get("_t")) < t and guard < 4000:
		await get_tree().process_frame
		guard += 1


func _wait(n: int) -> void:
	for _i in n:
		await get_tree().process_frame


func _shot(nm: String) -> Image:
	await RenderingServer.frame_post_draw
	var img := _vp.get_texture().get_image()
	img.save_png("%s/%s.png" % [_out, nm])
	print("[boom] %-18s t=%.2f" % [nm, float(_sc.get("_t"))])
	return img


## 两张图差多少：抽样 1/16 的像素，数「明显不同」的点。
func _differs(a: Image, b: Image) -> int:
	if a == null or b == null:
		return 0
	var n := 0
	var w := mini(a.get_width(), b.get_width())
	var h := mini(a.get_height(), b.get_height())
	for y in range(0, h, 4):
		for x in range(0, w, 4):
			var ca := a.get_pixel(x, y)
			var cb := b.get_pixel(x, y)
			if absf(ca.r - cb.r) + absf(ca.g - cb.g) + absf(ca.b - cb.b) > 0.12:
				n += 1
	return n


func _check(what: String, cond: bool, extra := "") -> void:
	if cond:
		_ok += 1
		print("  ok   %-40s %s" % [what, extra])
	else:
		_bad += 1
		print("  FAIL %-40s %s" % [what, extra])
