extends Node

## 探针：**回头是整个全黑**（用户令 2026-09-12「回头应该是整个全黑」）
##
##     python art/script/gdlock.py -- python art/script/run_isolated.py \
##         res://art/script/promo/_probe_turn_dark.tscn --windowed --resolution 1280x800 \
##         --audio-driver Dummy
##     ... 后面加 `-- shots` 就顺便把几个相位截下来
##
## **走 run_isolated**：要实例化 `main.tscn`（值班室），那一屏会读存档。
##
## ## 这一屏原来是什么样
##
## 转身那 0.36 秒是**一张 360° 长条上开个窗口横着滑**（`code/turn_anim.gd`）。
## 长条身后那半边当初是**亮着渲**的 —— 储物间的梯子、椅子、纸箱、锥桶，
## 还有一扇很亮的窗。可游戏里回头看到的是**一整块黑**（`look_back.gd`：
## 默认全黑，按住左键才用手电挖个洞）。于是转过去会先亮一下储物间、
## 再"啪"地接到全黑。
##
## 现在身后那半边在 `post_office_turn.back_black()` 里按**列**乘 0 了。
##
## ## 查什么
##
##   长条本身   身后（|deg| > 120）基本是 0；**正前方不许被一起黑掉**
##   接缝       羽化那一段（|90..105|）要单调往下走，不许有台阶
##   真转一遍   从朝前转到朝后，**最暗的那一刻必须基本全黑**
##   别过头     转到一半的时候画面**不能**已经全黑了 —— 那就成了黑屏擦除，
##              而不是"转向一间黑屋子"
##
## ## 怎么确认这个探针真在测
##
## 把 `post_office_turn.BACK_DEG0/1` 调到 170/179（几乎不压黑）重跑一次 post，
## 「身后基本是 0」和「最暗的那一刻基本全黑」两条会红。

const STRIP := "res://2d/office/turn_strip.png"
## 身后允许剩多少亮度（0..255 的平均）
const BACK_MAX := 1.5
## 正前方至少要有这么亮（防止把整条都黑掉）
const FRONT_MIN := 30.0
## "基本全黑"的判据（整幅平均，0..1）
const DARK_MAX := 0.02
## 转到一半时至少要有这么亮，否则说明压过头了
const MID_MIN := 0.04
## 开始转之前，值班室至少要亮到这个程度（等淡入放完的判据）
const LIT_MIN := 0.10

const SHOT := Vector2i(1280, 800)
const TIMEOUT := 180.0

var _ok := 0
var _bad := 0
var _ms0 := 0
var _shots := false
var vp: SubViewport


func _ready() -> void:
	_ms0 = Time.get_ticks_msec()
	_shots = OS.get_cmdline_user_args().has("shots")
	_run()


func _process(_dt: float) -> void:
	if Time.get_ticks_msec() - _ms0 > TIMEOUT * 1000.0:
		printerr("[turndark] 超时")
		get_tree().quit(2)


func _check(what: String, ok: bool, note := "") -> void:
	if ok:
		_ok += 1
		print("  ok   %s%s" % [what, ("  (" + note + ")") if not note.is_empty() else ""])
	else:
		_bad += 1
		print("  BAD  %s%s" % [what, ("  (" + note + ")") if not note.is_empty() else ""])


func _run() -> void:
	_strip()
	await _turn()
	print("")
	if _bad == 0:
		print("通过 %d 项" % _ok)
		print("全部通过")
		get_tree().quit(0)
	else:
		printerr("通过 %d 项，**%d 项没过**" % [_ok, _bad])
		get_tree().quit(1)


# ================================================================ 长条本身
## 长条中间 = 正前方 0 度，两端 = 身后 ±180 度（见 turn_anim 的 center 算法）
func _strip() -> void:
	print("[turndark] ---- 长条")
	var tex := load(STRIP) as Texture2D
	_check("加载得了 %s" % STRIP, tex != null)
	if tex == null:
		return
	var im := tex.get_image()
	var w := im.get_width()
	var h := im.get_height()
	# 按列平均。隔几行取一次就够，整幅逐像素太慢
	var col: Array[float] = []
	col.resize(w)
	for x in w:
		var s := 0.0
		var n := 0
		for y in range(0, h, 16):
			var c := im.get_pixel(x, y)
			s += (c.r + c.g + c.b) / 3.0
			n += 1
		col[x] = s / float(n) * 255.0

	var band := func(lo: float, hi: float) -> float:
		var s := 0.0
		var n := 0
		for x in w:
			var d: float = absf(float(x) / float(w) * 360.0 - 180.0)
			if d >= lo and d < hi:
				s += col[x]
				n += 1
		return s / maxf(1.0, float(n))

	var back: float = band.call(120.0, 180.0)
	var near: float = band.call(105.0, 120.0)
	var seam: float = band.call(90.0, 105.0)
	var front: float = band.call(0.0, 60.0)
	print("    按角度的平均亮度  |0..60|=%.1f  |90..105|=%.1f  |105..120|=%.1f  |120..180|=%.1f"
			% [front, seam, near, back])
	_check("身后（|120..180|）基本是 0", back < BACK_MAX, "%.2f" % back)
	_check("往里一点（|105..120|）也黑了", near < BACK_MAX * 2.0, "%.2f" % near)
	# **反向的护栏**：别把整条都黑掉了
	_check("正前方还亮着（没有连办公室一起黑掉）", front > FRONT_MIN, "%.1f" % front)
	_check("接缝是往下走的，不是台阶", front > seam and seam > near, "%.1f > %.1f > %.1f" % [front, seam, near])


# ================================================================ 真转一遍
func _turn() -> void:
	print("[turndark] ---- 真转一遍")
	vp = SubViewport.new()
	vp.size = SHOT
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	vp.handle_input_locally = true
	add_child(vp)
	var sc: Node = (load("res://main.tscn") as PackedScene).instantiate()
	vp.add_child(sc)
	# **等值班室真的亮起来再转**。这一屏进场有一段淡入（`black_in_out`），
	# 只按秒数等的话，机器一忙就会在还黑着的时候开始转 —— 于是"转到一半"
	# 量到的是淡入的黑，不是转身的黑，那条断言时红时绿
	# （2026-09-12 就这么飘过一次：同一份代码两次跑出 0.1056 和 0.0009）。
	var lit := false
	for i in 200:
		await get_tree().process_frame
		if _mean() > LIT_MIN:
			lit = true
			break
	_check("值班室淡入完了（转身之前画面是亮的）", lit, "%.4f" % _mean())
	var fx := sc.find_child("turn_fx", true, false)
	_check("找到转身那块盖板", fx != null)
	if fx == null:
		return
	# 手动推时间：`_process(delta)` 里是 `_t += delta`，所以喂多少就走多少。
	# **`set_process(false)` 要放在 `play()` 后面** —— play() 自己会把 _process 打开，
	# 放前面的话引擎和我这儿一起推时间，0.36 秒的转身几帧就跑完了，
	# 后面采到的全是转完之后的实景（看回头 = 全黑），"转到一半"那条就误报
	# （2026-09-12 这么红过一次）。
	fx.call(&"play", true)
	fx.set_process(false)
	if _shots:
		DirAccess.make_dir_recursive_absolute("user://turndark")
	# DUR 是 const，`get()` 拿不到 —— 跟 turn_anim.gd 的 DUR 保持一致
	var dur := 0.36
	var lum: Array[float] = []
	var step := 0.012
	var n := int(dur / step) + 2
	for i in n:
		fx.call(&"_process", step)
		await get_tree().process_frame
		await get_tree().process_frame
		lum.append(_mean())
		# i=2 开头（办公室）/ 中段 / **原来闪一下的那个位置**（85%）/ 收尾
		if _shots and (i == 2 or i == n / 2 or i == int(float(n) * 0.85) or i == n - 2):
			vp.get_texture().get_image().save_png(
					"user://turndark/%02d_%.2f.png" % [i, float(i) * step])
	var lo := 9.0
	var hi := -9.0
	var mid := lum[lum.size() / 2]
	for v in lum:
		lo = minf(lo, v)
		hi = maxf(hi, v)
	print("    整幅平均亮度：开头 %.4f  中间 %.4f  最暗 %.4f  最亮 %.4f"
			% [lum[0], mid, lo, hi])
	_check("最暗的那一刻基本全黑（回头 = 一整块黑）", lo < DARK_MAX, "%.4f" % lo)
	_check("开头还看得见办公室（不是一上来就黑）", lum[0] > MID_MIN, "%.4f" % lum[0])
	# **别过头**：整段转身里得有"看得清办公室"的时刻，不然就成了黑屏擦除。
	#
	# 守的是**最亮那一刻**，不是"转到一半"那一帧。转到一半黑不黑取决于
	# **转身之前镜头原来朝哪** —— `turn_anim.play()` 的起始角度是从相机的 x
	# 算出来的（`_head_of_x`），本来就侧着看的话会更早转到身后。
	# 拿那一帧当判据是错的，同一份代码换个镜头位置就时红时绿（2026-09-12 立错过一次）。
	_check("整段转身里看得清办公室（不是黑屏擦除）", hi > MID_MIN, "最亮 %.4f" % hi)
	# ---- **尾巴不许再亮起来**（用户令 2026-09-12「回头到全黑的时候黑色的笼罩就应该显示」）
	#
	# 转身盖板在最后 FADE(0.06) 秒会**淡出**去接实景。而那块黑布
	# （`look_back.gd` 的 touch）原来整段转身都 `visible = false`，
	# 要等 `Global.turn_busy` 落下才出现 —— 于是盖板淡出的那几十毫秒里
	# 露出的是**亮着的储物间实景**，闪一下再啪地变黑。
	var tail := 0.0
	var t0 := int(float(lum.size()) * 0.72)
	for i in range(t0, lum.size()):
		tail = maxf(tail, lum[i])
	_check("尾巴那几帧没有再亮起来（黑布已经淡进来了）", tail < DARK_MAX,
			"后 28%% 最亮 %.4f" % tail)
	print("    逐帧亮度：" + " ".join(lum.map(func(v: float) -> String: return "%.3f" % v)))
	print("    （转到一半 %.4f —— 这个数跟转身前镜头朝哪有关，不当判据）" % mid)
	if _shots:
		print("    图 -> %s" % ProjectSettings.globalize_path("user://turndark"))
	sc.queue_free()
	await get_tree().process_frame


func _mean() -> float:
	var im := vp.get_texture().get_image()
	var s := 0.0
	var n := 0
	for y in range(0, im.get_height(), 8):
		for x in range(0, im.get_width(), 8):
			var c := im.get_pixel(x, y)
			s += (c.r + c.g + c.b) / 3.0
			n += 1
	return s / maxf(1.0, float(n))
