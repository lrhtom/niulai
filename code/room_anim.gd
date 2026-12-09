extends Node2D

## 全景房间动起来 —— **一份通用件，五层共用**
## （用户令 2026-09-12「全加」：给全项目的静态背景加动态）
##
##     2F 大堂 11 间   floor_scene/floor2.tscn
##     5F 宿舍 21 间   floor_scene/f5/floor5.tscn
##     6F 顶楼 13 间   floor_scene/f6/floor6.tscn
##     梦境 B1 17 机位 floor_scene/f5/dream_you_are_niulai_ma.tscn
##     B2 研发部 1 间  floor_scene/b2.tscn（这一层是透视图不是全景，一样能用）
##
## 数据是 `art/script/export_room_fx.py` 扫出来的 `2d/<层>/anim/fx.json`：
## 屋里每一样**会亮的东西**投影到全景图上的像素坐标 + 大小 + 颜色 + 归哪一类。
##
## ## 为什么不重渲：62 间屋，重渲两个多小时，扫一遍几分钟
##
## 差分渲染（`home_anim` / `gate_anim` / `prison_anim` 那一套）能做到"这盏灯的光
## 打在整间屋子上"，代价是**每种变化各渲一张全尺寸图**。62 间 Cycles 全景，
## 一张两分钟。
##
## 但让一间屋活过来，最管用的那几样根本不需要重渲 ——
## **指示灯在眨、屏幕在起伏、空气里有灰尘** —— 只需要知道它们在画面的哪儿。
## 这个文件干的就是这件事：拿着坐标，在原图上加一层光。
##
## 真正需要"整屋跟着变"的场合（牢房那盏走廊灯带着一排条影一起闪）仍然走差分，
## 两套并存，各管各的。
##
## ## 挂在 `bg` 底下，坐标是**全景图上的像素减半幅**
##
## 跟 `code/home_anim.gd` 同一个规矩：相机平移、bg 的缩放都是父节点的事，
## 挂在 bg 底下天然继承，一行同步代码都不用写。bg 是 `centered` 的，
## 所以图上的像素 (px, py) 摆到 (px - w/2, py - h/2)。
##
## ## 只有两个画布节点
##
## 一间屋最多 22 样东西，要是一样一个 Sprite 就是几十个节点每帧在算。
## 这里是**两个 `_draw()` 节点**：一个加色一个减色，全部的光在各自的 `_draw` 里
## 一次画完 —— 两次绘制调用，不管屋里有几样东西。
##
## 加色那个管"亮起来"，减色那个管"暗下去"。灯管闪的时候要真的**变暗**，
## 只有加色是做不到的（底图里那盏灯本来就亮着）。
##
## ## 换屋
##
## 玩家走到隔壁屋 -> `show_room(rid)` 换一份清单。节点不重建，只换数据 + 重算相位。

const FX_DIR_FMT := "res://2d/%s/anim/fx.json"
## 逐帧那一套（可选）：屋里"多出点什么"的一小段，比如 B2 那只牛来轻轻转一下
const SEQ_FMT := "res://2d/%s/anim/seq.json"
const SEQ_DIR_FMT := "res://2d/%s/anim/"
const DUST_TEX := "res://2d/fx/prop/dust.png"
## 逐帧那一段用的精灵（一个节点画两帧，见文件里的 `_Seq`）
const XFADE := preload("res://code/fx/xfade_sprite.gd")

## 各类的默认振幅（相对底图的几成）。**都很小** —— 这是"屋里有东西在运转"，
## 不是"闹鬼"。调大到 0.3 以上整间屋就开始一惊一乍了。
const AMP := {
	"led": 0.85,        ## 指示灯本来就在眨，可以大
	"screen": 0.16,
	"tube": 0.12,
	"lamp": 0.09,
}
## 光晕撑多大（半径 = rpx x 这个数）。指示灯那点面积全靠光晕才看得见。
##
## **顶灯这一档不能给大**：一盏 1.2 米的面光在 2.5 米外本来就占 27 度，
## 再乘 5 倍就是大半个画面 —— 那不是"灯在呼吸"，是"整间屋在明灭"。
## 2.2 倍下来差不多就是灯具外面那一圈辉光。
const HALO := {"led": 5.0, "screen": 1.15, "tube": 1.25, "lamp": 2.2}

## 灰尘：撒在画面中间那条带子上（上下两头是天花和地板，等距柱状图在那儿拉得很扁）
const DUST_BAND := Vector2(0.30, 0.78)      ## 占全景高度的哪一段
const DUST_N := 34

var pano := Vector2(2880, 960)
## 父节点是 `centered` 的 Sprite2D（2F/5F/6F/梦境那四层的 `bg`）
var centered := true
## 父节点是**铺满视口的 TextureRect**（B2 那一张透视图）——
## 那种情况父节点没有"图上像素"这个坐标系，得自己把 COVER 那套缩放算一遍。
## 同 `code/ending/prison_anim.gd` 的 `fit()`。
var cover := false

var _fx: Dictionary = {}          ## rid -> Array[Dictionary]
var _seq_all: Dictionary = {}     ## rid -> Array[Dictionary]（逐帧的清单）
var _seq_dir := ""
var _seq: Array = []              ## 这间屋活着的逐帧播放器
var _cur: Array = []              ## 这间屋的清单（加上算好的相位）
var _add: _Paint
var _sub: _Paint
var _dust: CPUParticles2D
var _blob: GradientTexture2D
var _t := 0.0
var _rid := ""


## 画的那一层。加色和减色各一个，数据同一份，各自只画自己那一半。
class _Paint extends Node2D:
	var owner_ref: Node2D
	var positive := true

	func _draw() -> void:
		if owner_ref == null:
			return
		# 走 `call` 不直接点出来：`owner_ref` 静态类型是 Node2D，`paint()` 不在
		# Node2D 上，直接写 `owner_ref.paint(...)` 会吃一条 UNSAFE_METHOD_ACCESS。
		# 内部类引用不到外层脚本自己的类型（这个文件没有 class_name），
		# 所以照工程里别处的写法用 `call`。
		owner_ref.call(&"paint", self, positive)


func _ready() -> void:
	name = "room_anim"
	_blob = GradientTexture2D.new()
	_blob.width = 96
	_blob.height = 96
	_blob.fill = GradientTexture2D.FILL_RADIAL
	_blob.fill_from = Vector2(0.5, 0.5)
	_blob.fill_to = Vector2(1.0, 0.5)
	var g := Gradient.new()
	# 中间实、往外**二次方**掉下去。线性掉的话边缘是一圈看得见的硬线
	g.offsets = PackedFloat32Array([0.0, 0.22, 0.55, 1.0])
	g.colors = PackedColorArray([
		Color(1, 1, 1, 1), Color(1, 1, 1, 0.62),
		Color(1, 1, 1, 0.17), Color(1, 1, 1, 0)])
	_blob.gradient = g

	for pos in [true, false]:
		var p := _Paint.new()
		p.owner_ref = self
		p.positive = pos
		p.name = "add" if pos else "sub"
		var m := CanvasItemMaterial.new()
		m.blend_mode = (CanvasItemMaterial.BLEND_MODE_ADD if pos
				else CanvasItemMaterial.BLEND_MODE_SUB)
		p.material = m
		add_child(p)
		if pos:
			_add = p
		else:
			_sub = p


## 读一层的清单。`tag` 是 "f2" / "f5" / "f6" / "dream" / "b2"。
## 读不到就整个不工作 —— 这一层照旧是静的，比露怪东西强。
func load_fx(tag: String) -> bool:
	var path := FX_DIR_FMT % tag
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		push_warning("[room_anim] 没有 %s，%s 保持静止" % [path, tag])
		return false
	var j: Variant = JSON.parse_string(f.get_as_text())
	f.close()
	if typeof(j) != TYPE_DICTIONARY or not (j as Dictionary).has("rooms"):
		push_warning("[room_anim] %s 读不出来" % path)
		return false
	var d: Dictionary = j
	pano = Vector2(float(d["size"][0]), float(d["size"][1]))
	_fx = d["rooms"]
	return true


## 逐帧那一套是**可选**的：只有 B2 有（那只牛来轻轻转一下）。没有就不装。
##
## 跟 fx 那一套分开放，因为来路完全不同：fx 是**扫场景**扫出来的坐标
## （`export_room_fx.py`，不渲染），逐帧是**渲出来的图**
## （`post_b2_turn.py` 那条差分管线）。混在一份 json 里，重扫一次坐标
## 就会把渲了半天的逐帧清单冲掉。
func load_seq(tag: String) -> bool:
	var path := SEQ_FMT % tag
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return false
	var j: Variant = JSON.parse_string(f.get_as_text())
	f.close()
	if typeof(j) != TYPE_DICTIONARY or not (j as Dictionary).has("rooms"):
		push_warning("[room_anim] %s 读不出来" % path)
		return false
	_seq_all = (j as Dictionary)["rooms"]
	_seq_dir = SEQ_DIR_FMT % tag
	return true


## 一段逐帧：**一个节点**里把相邻两帧混起来（`code/fx/xfade_sprite.gd`，同 prison_anim）。
## 10 fps 左右硬切的话东西是一跳一跳挪的，按小数位对着淡就成了带动态模糊的动作。
##
## **不是两张精灵各画一遍** —— 那么写的话正常混合要盖两次，帧中间底板会漏出
## 最多 25%，每过一帧闪一下（用户 2026-09-12 在牢门那一段看出来的，算式在
## `code/fx/seq_xfade.gdshader` 文件头）。这儿的补丁小、对比低，看不太出来，
## 但错是同一个错。
class _Seq:
	var tex: Array[Texture2D] = []
	var sp: Sprite2D
	var dur := 2.6
	var gap := Vector2(22.0, 55.0)
	var t := -1.0                 ## 负数 = 这会儿没在播
	var next := 0.0

	func tick(dt: float) -> void:
		if tex.is_empty():
			return
		if t < 0.0:
			next -= dt
			if next <= 0.0:
				t = 0.0
			return
		t += dt
		if t >= dur:
			t = -1.0
			sp.call(&"hide_pair")
			var rng := RandomNumberGenerator.new()
			rng.randomize()
			next = rng.randf_range(gap.x, gap.y)
			return
		var f := t / dur * float(tex.size() - 1)
		var i := mini(int(f), tex.size() - 1)
		var frac := f - float(i)
		sp.call(&"show_pair", tex[i], tex[i + 1] if i + 1 < tex.size() else null, frac)


func _build_seq(rid: String) -> void:
	for q: _Seq in _seq:
		if q.sp != null:
			q.sp.queue_free()
	_seq = []
	var off := -pano * 0.5 if centered else Vector2.ZERO
	for e: Dictionary in (_seq_all.get(rid, []) as Array):
		var q := _Seq.new()
		var fmt := String(e["files"])
		for i in int(e["frames"]):
			var tex := load(_seq_dir + fmt % i) as Texture2D
			if tex == null:
				push_warning("[room_anim] 逐帧缺 %s%s" % [_seq_dir, fmt % i])
				q.tex.clear()
				break
			q.tex.append(tex)
		if q.tex.is_empty():
			continue
		q.dur = float(e.get("dur", 2.6))
		var g: Array = e.get("gap", [22.0, 55.0])
		q.gap = Vector2(float(g[0]), float(g[1]))
		var r: Array = e["rect"]
		q.sp = XFADE.new()
		q.sp.position = Vector2(float(r[0]), float(r[1])) + off
		add_child(q.sp)
		var rng := RandomNumberGenerator.new()
		rng.randomize()
		# 第一趟来得早一点，别让玩家站一分钟才看见它动
		q.next = rng.randf_range(5.0, 13.0)
		_seq.append(q)


## COVER 模式下跟着视口重算缩放。`cover` 为假时什么都不做
## （那时候缩放是父节点 bg 的事，这儿一个字都不该管）。
func fit() -> void:
	if not cover:
		return
	var vp := Vector2(get_viewport().get_visible_rect().size)
	var s := maxf(vp.x / pano.x, vp.y / pano.y)
	scale = Vector2(s, s)
	position = (vp - pano * s) * 0.5


## 换到这间屋。没这间屋就什么都不画（比如还没扫过的房间）。
func show_room(rid: String) -> void:
	if rid == _rid:
		return
	_rid = rid
	_cur = []
	for i in (_fx.get(rid, []) as Array).size():
		var src: Dictionary = (_fx[rid] as Array)[i]
		var e := src.duplicate()
		# 每一样东西**各有各的节奏**：拿"屋名 + 第几个"当种子，
		# 所以同一间屋每次进来眨的花样是一样的（不会这次快下次慢），
		# 不同的灯之间又互不同步（一屋子灯整齐划一地眨最假）
		var h := hash(rid + "#" + str(i))
		var r := RandomNumberGenerator.new()
		r.seed = h
		e["ph"] = r.randf() * TAU
		e["hz"] = r.randf_range(0.35, 1.9)
		e["style"] = r.randi_range(0, 3)
		e["next"] = r.randf_range(1.0, 9.0)
		e["burst"] = 0.0
		_cur.append(e)
	_build_seq(rid)
	_make_dust()
	queue_redraw()


func _process(dt: float) -> void:
	_t += dt
	for e: Dictionary in _cur:
		if float(e.get("burst", 0.0)) > 0.0:
			e["burst"] = float(e["burst"]) - dt
		else:
			e["next"] = float(e.get("next", 5.0)) - dt
			if float(e["next"]) <= 0.0:
				var r := RandomNumberGenerator.new()
				r.randomize()
				e["burst"] = r.randf_range(0.10, 0.45)
				e["next"] = r.randf_range(4.0, 17.0)
	for q: _Seq in _seq:
		q.tick(dt)
	if _add != null:
		_add.queue_redraw()
	if _sub != null:
		_sub.queue_redraw()


## 这一刻这一样东西该亮多少（-1..+1，0 = 跟底图一样）
func _wave(e: Dictionary) -> float:
	var k := String(e["k"])
	var ph := float(e["ph"])
	var hz := float(e["hz"])
	match k:
		"led":
			match int(e["style"]):
				0:      # 常亮，只有一点点呼吸
					return 0.25 + 0.25 * sin(_t * TAU * 0.33 + ph)
				1:      # 慢闪：亮一下停一下
					return 1.0 if fmod(_t * hz + ph, 1.0) < 0.42 else -0.15
				2:      # 数据灯：乱闪
					return 1.0 if fmod(sin((_t * 7.3 + ph) * 12.9898) * 43758.5, 1.0) > 0.45 else -0.1
				_:      # 心跳：连眨两下再停
					var c := fmod(_t * 0.62 + ph / TAU, 1.0)
					return 1.0 if (c < 0.09 or (c > 0.17 and c < 0.26)) else -0.2
		"screen":
			# 屏幕：很轻的起伏 + 偶尔一下"刷新"
			var s := 0.35 * sin(_t * TAU * 0.21 + ph) + 0.2 * sin(_t * TAU * 1.7 + ph * 2.0)
			if float(e.get("burst", 0.0)) > 0.0:
				s += 0.55
			return clampf(s, -1.0, 1.0)
		"tube":
			# 灯管：市电微颤；偶尔啪一串（burst 期间往下掉）
			var v := 0.30 * sin(_t * TAU * 1.9 + ph) + 0.18 * sin(_t * TAU * 5.3)
			if float(e.get("burst", 0.0)) > 0.0:
				v = -1.0 if fmod(_t, 0.09) > 0.045 else 0.5
			return v
		_:
			# 灯：很慢的呼吸，两条周期不整除的正弦叠起来
			return 0.6 * sin(_t * TAU * 0.083 + ph) + 0.4 * sin(_t * TAU * 0.037 + ph * 1.7)


## 两个画布节点都调这个，`positive` 决定画哪一半
func paint(node: Node2D, positive: bool) -> void:
	var off := -pano * 0.5 if centered else Vector2.ZERO
	for e: Dictionary in _cur:
		var k := String(e["k"])
		var v := _wave(e)
		if (v > 0.0) != positive or absf(v) < 0.004:
			continue
		var a := absf(v) * float(AMP.get(k, 0.1))
		var col := Color(float(e["c"][0]), float(e["c"][1]), float(e["c"][2]), a)
		# 颜色归一化：自发光颜色常常是 (1, 0.09, 0.05) 这种，直接用会偏暗
		var mx := maxf(maxf(col.r, col.g), maxf(col.b, 0.001))
		col = Color(col.r / mx, col.g / mx, col.b / mx, a)
		var at := Vector2(float(e["at"][0]), float(e["at"][1])) + off
		var rr := float(e.get("rpx", 4.0)) * float(HALO.get(k, 3.0))
		if k == "screen" or k == "tube":
			# 成片的东西照它自己的框画，不画成圆的
			var r: Array = e.get("rect", [])
			if r.size() == 4:
				var rect := Rect2(Vector2(float(r[0]), float(r[1])) + off,
						Vector2(float(r[2]), float(r[3])))
				var pad := rect.size * (float(HALO.get(k, 1.2)) - 1.0) * 0.5
				node.draw_texture_rect(_blob, rect.grow_individual(
						pad.x, pad.y, pad.x, pad.y), false, col)
				continue
		node.draw_texture_rect(_blob, Rect2(at - Vector2(rr, rr),
				Vector2(rr, rr) * 2.0), false, col)


## 空气里飘的灰尘。**这一样跟 fx.json 无关** —— 它是屏幕空间的东西，
## 渲进图里就是钉死的一帧。撒在画面中间那条带子上：等距柱状图的上下两头
## 是天花和地板，在那儿一个粒子会被拉成一条横杠。
func _make_dust() -> void:
	if _dust != null:
		return
	var tex := load(DUST_TEX) as Texture2D
	if tex == null:
		return
	var p := CPUParticles2D.new()
	p.name = "dust"
	p.texture = tex
	p.amount = DUST_N
	p.lifetime = 11.0
	p.preprocess = 11.0
	p.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	var band := pano.y * (DUST_BAND.y - DUST_BAND.x)
	p.emission_rect_extents = Vector2(pano.x * 0.5, band * 0.5)
	var mid := pano.y * (DUST_BAND.x + DUST_BAND.y) * 0.5
	p.position = Vector2(0.0 if centered else pano.x * 0.5,
			mid - (pano.y * 0.5 if centered else 0.0))
	p.direction = Vector2(0.4, -1.0)
	p.spread = 40.0
	p.gravity = Vector2(0, -2.0)
	p.initial_velocity_min = 2.0
	p.initial_velocity_max = 11.0
	p.scale_amount_min = 0.10
	p.scale_amount_max = 0.30
	p.color = Color(0.80, 0.85, 0.95, 0.20)
	var m := CanvasItemMaterial.new()
	m.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	p.material = m
	add_child(p)
	_dust = p


# ---------------------------------------------------------------- 给探针用
func room_count() -> int:
	return _fx.size()


func fx_count(rid: String = "") -> int:
	if rid.is_empty():
		return _cur.size()
	return (_fx.get(rid, []) as Array).size()


## 这间屋有几段逐帧
func seq_count() -> int:
	return _seq.size()


## 有没有哪一段正在播
func seq_playing() -> bool:
	for q: _Seq in _seq:
		if q.t >= 0.0:
			return true
	return false


## 让探针不用干等：把下一趟提到现在
func force_seq() -> void:
	for q: _Seq in _seq:
		q.next = 0.0


## 这一刻全部东西的净亮度（加起来）。探针拿它判断"是不是真的在动"
func energy() -> float:
	var s := 0.0
	for e: Dictionary in _cur:
		s += _wave(e) * float(AMP.get(String(e["k"]), 0.1))
	return s
