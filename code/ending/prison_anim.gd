extends Node2D

## 牢房动起来（用户令 2026-09-12「全加」：给全项目的静态画面加动态背景）
##
## 由 `code/ending/prison.gd` 在 `_ready()` 里建一个，塞在底图**上面**、
## 那片压暗的黑底（`scrim`）**下面** —— 动的是照片，不是字。
##
## ## 为什么这一屏必须动
##
## 它**不是过场**。自爆过的存档从此只剩这一屏，玩家每次从主菜单选到那个号
## 都会再进来一次（见 `prison.gd` 文件头）。一张完全不动的图看第二遍就读成
## "卡住了"，而这一屏恰恰是那个存档剩下的全部内容。
##
## ## 三样在动
##
##     走廊灯管   平时随市电很轻微地颤；隔十来秒**啪啪啪**闪一串
##                （地上那排栅栏条影跟着一起闪 —— 条影本来就是灯管打出来的）
##     出口牌     那点应急绿慢慢脉动；偶尔眨一下
##     灰尘       光柱那一片里飘的微粒（这一样不用渲，Godot 自己撒）
##
## 外加**按了「贿赂」之后那一下开门**（`play_door()`，18 帧一次性、放完停在门开着）——
## 用户令 2026-09-12「出狱的时候有监狱门打开动画+声音」。
##
## 本来还想做**高窗月光像云飘过**，做不成：这一屏是站在后墙边上朝栅栏门看的，
## 那扇高窗在**相机背后**，那盏月光打出去的光落在镜头看不见的地方 ——
## 实测关掉它整幅图最大只差 1 个色阶（`post_cell_anim.py` 那道自检报出来的）。
## 代码里 `moon` 那一路留着（万一以后换机位），`parts.json` 里没有就整个不建。
##
## 外加**走廊里过个人**：隔半分来钟，一个警卫的剪影从门口走过去，36 帧。
##
## ## 「贡献图」：为什么是**减**一层，不是加一层
##
## `2d/ending/anim/tube.png` 是**底板减掉关灯版**得出来的"这盏灯贡献了多少光"
## （管线在 `art/script/post_cell_anim.py`）。而底板 `cell.png` 里**已经含着**
## 这盏灯的光了 —— 所以要让灯暗下去，不能"再加一点"，得把多的减掉：
##
##     屏幕上画的 = (k - 1) x 贡献图        k < 1 走减色，k > 1 走加色
##
## 一层两个节点（一个 ADD 一个 SUB），哪个用哪个看这一刻 k 在 1 的哪边，见 `_Layer`。
##
## 绕这一圈换来的是：**底板一个字都不用改**。万一 `parts.json` 或者哪张图没导入，
## 这个节点整个不建（`_ok` 为假），这一屏长得跟以前一模一样 —— 不会变成一张
## 缺了走廊灯的怪图。
##
## ## 坐标：底板像素，自己跟着 COVER 缩
##
## 底图那个 TextureRect 是 `STRETCH_KEEP_ASPECT_COVERED` 铺的（视口比例不对时
## 宁可裁边也不拉扁）。图层要跟它**严丝合缝**，所以这个节点自己把那套 COVER
## 算一遍摆进 `position` / `scale`，子节点一律用**底板上的原始像素**摆位。
## 视口一变（玩家拉窗口）重算一次，见 `fit()`。

const XFADE := preload("res://code/fx/xfade_sprite.gd")

const DIR := "res://2d/ending/anim/"
const PARTS := DIR + "parts.json"
const DUST_TEX := "res://2d/fx/prop/dust.png"

## ---- 走廊灯管
## 市电那点颤：两条不整除的正弦叠起来，听不出周期
const HUM_A := 0.020
const HUM_B := 0.011
## 隔多久闪一串（秒，随机取）
const FLICK_GAP := Vector2(7.0, 17.0)
## 一串里闪几下
const FLICK_N := Vector2i(2, 5)
## 每一下暗到多少、暗多久、隔多久再来一下
const FLICK_LO := Vector2(0.10, 0.50)
const FLICK_DOWN := Vector2(0.035, 0.095)
const FLICK_UP := Vector2(0.030, 0.130)
## 闪完回弹一下（荧光灯重新起辉会过冲一点）
const FLICK_OVER := 1.14

## ---- 出口牌
const EXIT_PULSE := 0.13         ## 脉动幅度
const EXIT_HZ := 0.13            ## 多慢
const EXIT_BLINK_GAP := Vector2(18.0, 44.0)

## ---- 月光（云过去）
const MOON_LO := 0.42            ## 最暗到底板的几成
const MOON_HI := 1.28

## ---- 走廊过人
const PASS_GAP := Vector2(26.0, 58.0)

## ---- 灰尘
const DUST_N := 46

var _ok := false
var _plate := Vector2(2560, 1600)

var _tube: _Layer
var _exit: _Layer
var _moon: _Layer

var _pass_sp: Sprite2D            ## 一个节点画两帧（见 code/fx/xfade_sprite.gd）
var _pass_tex: Array[Texture2D] = []
var _pass_dur := 3.6
var _pass_t := -1.0              ## 负数 = 这会儿没人在走
var _pass_next := 0.0

var _dust: CPUParticles2D

## ---- 牢门打开（贿赂出狱那一下，一次性）
var _door_tex: Array[Texture2D] = []
var _door_sp: Sprite2D            ## 同上，一个节点
var _door_dur := 1.6
var _door_t := -1.0             ## 负数 = 没在放

var _t := 0.0
var _flick_next := 0.0
var _flick: Array = []           ## [[到几秒为止, k], ...]，从头往后走
var _exit_blink_next := 0.0
var _exit_blink := -1.0


## 一层「贡献图」= 两个精灵。k > 1 用上面那个（加色），k < 1 用下面那个（减色）。
##
## **两个节点比一个 shader 划算**：切混合模式要换材质，而 `CanvasItemMaterial`
## 换一次就是一次重新编译；两个节点摆在那儿，每帧只改 `self_modulate.a`。
class _Layer:
	var add: Sprite2D
	var sub: Sprite2D

	func _init(parent: Node, tex: Texture2D, at: Vector2) -> void:
		for m in [CanvasItemMaterial.BLEND_MODE_ADD, CanvasItemMaterial.BLEND_MODE_SUB]:
			var s := Sprite2D.new()
			s.texture = tex
			s.centered = false
			s.position = at
			var mat := CanvasItemMaterial.new()
			mat.blend_mode = m
			s.material = mat
			s.self_modulate = Color(1, 1, 1, 0)
			parent.add_child(s)
			if m == CanvasItemMaterial.BLEND_MODE_ADD:
				add = s
			else:
				sub = s

	## k = 这一刻这盏灯该有底板的几成。1 = 原样
	func set_k(k: float) -> void:
		add.self_modulate.a = clampf(k - 1.0, 0.0, 4.0)
		sub.self_modulate.a = clampf(1.0 - k, 0.0, 1.0)


func _ready() -> void:
	name = "anim"
	# **别在这儿动 z_index**。曾经写过一句 `z_index = -1` 想"保险"，
	# 结果把整层压到底图 `cell`（不透明、铺满）**后面**去了 —— 屏幕上一点效果都没有。
	# 而它当时看着是有效果的：截图赶在 1.4 秒淡入还没放完的时候拍的，
	# 两张差出来的是黑幕又淡掉的那几个百分点，不是图层。
	#
	# 正确的层次靠**兄弟顺序**：`prison.gd` 把这个节点加在 `cell` 之后、
	# `scrim` 之前，于是画在照片上、压暗的黑底和字下面。探针那条
	# 「动的图层排在底图后面、scrim 前面」就是守这个的。
	var f := FileAccess.open(PARTS, FileAccess.READ)
	if f == null:
		# 图层没做好 / 没导入 —— 这一屏照旧是静的，比露一张怪图强
		push_warning("[prison_anim] 没有 %s，牢房保持静止" % PARTS)
		return
	var j: Variant = JSON.parse_string(f.get_as_text())
	f.close()
	if typeof(j) != TYPE_DICTIONARY:
		push_warning("[prison_anim] %s 读不出来" % PARTS)
		return
	var d: Dictionary = j
	_plate = Vector2(float(d["size"][0]), float(d["size"][1]))

	_tube = _make(d, "tube")
	_exit = _make(d, "exit")
	_moon = _make(d, "moon")
	_make_pass(d)
	_make_door(d)
	_make_dust(d)
	_ok = _tube != null or _exit != null or _moon != null or _dust != null 			or not _door_tex.is_empty()
	if not _ok:
		return

	var rng := RandomNumberGenerator.new()
	rng.randomize()
	_flick_next = rng.randf_range(FLICK_GAP.x, FLICK_GAP.y)
	_exit_blink_next = rng.randf_range(EXIT_BLINK_GAP.x, EXIT_BLINK_GAP.y)
	# 第一趟人来得早一点，别让玩家等一分钟才看见这一屏在动
	_pass_next = rng.randf_range(6.0, 14.0)
	fit()


func _make(d: Dictionary, key: String) -> _Layer:
	if not d.has(key):
		return null
	var e: Dictionary = d[key]
	var tex := load(DIR + String(e["file"])) as Texture2D
	if tex == null:
		push_warning("[prison_anim] 加载不了 %s%s" % [DIR, e["file"]])
		return null
	var r: Array = e["rect"]
	return _Layer.new(self, tex, Vector2(float(r[0]), float(r[1])))


## 逐帧那一段：**一个节点**里把相邻两帧混起来（`code/fx/xfade_sprite.gd`）。
##
## 36 帧撑 3.6 秒 = 10 fps，硬切的话人是一跳一跳挪过去的。两帧按小数位对着淡，
## 看起来就是带一点动态模糊的走路（同 `home_anim.gd` 那阵风的做法）。
##
## **不能拿两个精灵各画一遍**（2026-09-12 之前就是那么写的）：正常混合是依次盖的，
## 盖两次底板会漏出最多 25%，于是每过一帧闪一下。算式在 shader 文件头。
func _make_pass(d: Dictionary) -> void:
	if not d.has("pass"):
		return
	var e: Dictionary = d["pass"]
	var n := int(e["frames"])
	var fmt := String(e["files"])
	for i in n:
		var tex := load(DIR + fmt % i) as Texture2D
		if tex == null:
			push_warning("[prison_anim] 逐帧缺 %s" % (fmt % i))
			_pass_tex.clear()
			return
		_pass_tex.append(tex)
	_pass_dur = float(e.get("dur", 3.6))
	var r: Array = e["rect"]
	_pass_sp = XFADE.new()
	_pass_sp.position = Vector2(float(r[0]), float(r[1]))
	add_child(_pass_sp)


## 牢门打开那一段（18 帧）。**建好就摆在那儿，藏着** —— 只有按了「贿赂」才放。
##
## 跟走廊过人那一段的区别：**这是一次性的**，放完**停在最后一帧**（门开着），
## 不回位。所以后期那边是 `cut_sequence(loop=False)`，这边放完也不隐藏。
##
## 这一段是「一个节点画两帧」那条规矩最要命的地方：门那张补丁 2414x1271，
## 占了画面的 94%，两次盖漏出来的底板就是**关着门的那张原图**。
func _make_door(d: Dictionary) -> void:
	if not d.has("door"):
		return
	var e: Dictionary = d["door"]
	var n := int(e["frames"])
	var fmt := String(e["files"])
	for i in n:
		var tex := load(DIR + fmt % i) as Texture2D
		if tex == null:
			push_warning("[prison_anim] 牢门逐帧缺 %s" % (fmt % i))
			_door_tex.clear()
			return
		_door_tex.append(tex)
	_door_dur = float(e.get("dur", 1.6))
	var r: Array = e["rect"]
	_door_sp = XFADE.new()
	_door_sp.position = Vector2(float(r[0]), float(r[1]))
	add_child(_door_sp)


## 放开门那一段。返回放得起来没有（没渲那批帧就返回 false，调用方照常往下走）
func play_door() -> bool:
	if _door_tex.is_empty() or _door_t >= 0.0:
		return false
	_door_t = 0.0
	set_process(true)
	return true


## 那一段多长（秒）—— 调用方拿它定"等多久再淡黑"
func door_sec() -> float:
	return _door_dur


func door_playing() -> bool:
	return _door_t >= 0.0


## 门开着没有（放完了就一直是真）
func door_open() -> bool:
	return _door_t >= _door_dur


func _door_tick(dt: float) -> void:
	if _door_tex.is_empty() or _door_t < 0.0:
		return
	_door_t += dt
	# **夹住不清零**：放完停在最后一帧，门就一直开着
	var f := clampf(_door_t / _door_dur, 0.0, 1.0) * float(_door_tex.size() - 1)
	var i := mini(int(f), _door_tex.size() - 1)
	var frac := f - float(i)
	# 停在最后一帧时第二张传 null —— 就画最后那一帧，门一直开着
	_door_sp.call(&"show_pair", _door_tex[i],
			_door_tex[i + 1] if i + 1 < _door_tex.size() else null, frac)


## 光柱里的灰尘。**这一样不用渲** —— 它是屏幕空间的东西，Blender 里渲出来
## 是钉死的一帧，反而不如 Godot 自己撒。
##
## 撒在哪：`parts.json` 的 `at.shaft`，那是走廊灯的光落在地上的那一片，
## **投影算出来的**，不是在截图上量的（量的数一改相机就全错）。
func _make_dust(d: Dictionary) -> void:
	var at: Dictionary = d.get("at", {})
	if not at.has("shaft"):
		return
	var r: Array = at["shaft"]
	var tex := load(DUST_TEX) as Texture2D
	if tex == null:
		return
	var p := CPUParticles2D.new()
	p.texture = tex
	p.amount = DUST_N
	p.lifetime = 9.0
	p.preprocess = 9.0           # 一进来就已经飘满了，不是从零开始慢慢冒
	p.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	p.emission_rect_extents = Vector2(float(r[2]) * 0.5, float(r[3]) * 0.5)
	p.position = Vector2(float(r[0]) + float(r[2]) * 0.5,
			float(r[1]) + float(r[3]) * 0.5)
	# 往上飘一点点、左右晃 —— 灰尘是被暖气流托着的，不是往下掉的
	p.direction = Vector2(0.25, -1.0)
	p.spread = 34.0
	p.gravity = Vector2(0, -3.0)
	p.initial_velocity_min = 3.0
	p.initial_velocity_max = 13.0
	p.scale_amount_min = 0.10
	p.scale_amount_max = 0.34
	p.color = Color(0.74, 0.82, 0.95, 0.30)
	var mat := CanvasItemMaterial.new()
	mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	p.material = mat
	add_child(p)
	_dust = p


## 跟着底图那套 COVER 缩放摆位。`prison.gd` 在 `_layout()` 里叫一次，
## 视口一变也要再叫一次 —— 不然玩家把窗口拉宽之后，图层会在底图上滑开。
func fit() -> void:
	if not _ok:
		return
	var vp := Vector2(get_viewport().get_visible_rect().size)
	var s := maxf(vp.x / _plate.x, vp.y / _plate.y)
	scale = Vector2(s, s)
	position = (vp - _plate * s) * 0.5


func _process(dt: float) -> void:
	if not _ok:
		return
	_t += dt
	_tube_tick(dt)
	_exit_tick(dt)
	_moon_tick()
	_pass_tick(dt)
	_door_tick(dt)


# ================================================================ 灯管
func _tube_tick(dt: float) -> void:
	if _tube == null:
		return
	# 平时：市电那点颤。两条不整除的正弦，听不出周期
	var k := 1.0 + HUM_A * sin(_t * TAU * 1.9) + HUM_B * sin(_t * TAU * 5.27)
	# 正在闪的那一串盖掉平时的
	if not _flick.is_empty():
		while not _flick.is_empty() and _t >= float(_flick[0][0]):
			_flick.pop_front()
		if not _flick.is_empty():
			k = float(_flick[0][1])
	else:
		_flick_next -= dt
		if _flick_next <= 0.0:
			_roll_flicker()
	_tube.set_k(k)
	# 灰尘跟着灯一起明灭 —— 灯灭了灰尘还亮着就穿帮了（那些粒子是被这盏灯照亮的）
	if _dust != null:
		_dust.modulate.a = clampf(k, 0.0, 1.0)


## 排一串「啪啪啪」。**排成一串时间段**，不是每帧扔骰子：
## 每帧随机的话闪起来是均匀的沙沙声，真荧光灯是**成串**的 —— 连着几下，然后安静。
func _roll_flicker() -> void:
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	var t := _t
	var n := rng.randi_range(FLICK_N.x, FLICK_N.y)
	_flick.clear()
	for i in n:
		t += rng.randf_range(FLICK_DOWN.x, FLICK_DOWN.y)
		_flick.append([t, rng.randf_range(FLICK_LO.x, FLICK_LO.y)])
		t += rng.randf_range(FLICK_UP.x, FLICK_UP.y)
		_flick.append([t, 1.0])
	# 重新起辉过冲一下再落回来
	t += 0.05
	_flick.append([t, FLICK_OVER])
	t += 0.22
	_flick.append([t, 1.0])
	_flick_next = rng.randf_range(FLICK_GAP.x, FLICK_GAP.y)


# ================================================================ 出口牌
func _exit_tick(dt: float) -> void:
	if _exit == null:
		return
	var k := 1.0 + EXIT_PULSE * sin(_t * TAU * EXIT_HZ)
	if _exit_blink >= 0.0:
		_exit_blink -= dt
		# 眨两下：0.22 秒里 亮-灭-亮-灭
		k = 0.18 if fmod(_exit_blink, 0.11) > 0.055 else k
		if _exit_blink <= 0.0:
			_exit_blink = -1.0
	else:
		_exit_blink_next -= dt
		if _exit_blink_next <= 0.0:
			_exit_blink = 0.22
			var rng := RandomNumberGenerator.new()
			rng.randomize()
			_exit_blink_next = rng.randf_range(EXIT_BLINK_GAP.x, EXIT_BLINK_GAP.y)
	_exit.set_k(k)


# ================================================================ 月光
## 云过去。**两条周期不整除的正弦**（23 秒 / 37 秒），所以几分钟内不会重样。
func _moon_tick() -> void:
	if _moon == null:
		return
	var a := sin(_t * TAU / 23.0)
	var b := sin(_t * TAU / 37.0 + 1.3)
	var k := 1.0 + 0.20 * a + 0.13 * b
	_moon.set_k(clampf(k, MOON_LO, MOON_HI))


# ================================================================ 走廊过人
func _pass_tick(dt: float) -> void:
	if _pass_tex.is_empty():
		return
	if _pass_t < 0.0:
		_pass_next -= dt
		if _pass_next <= 0.0:
			_pass_t = 0.0
		return
	_pass_t += dt
	if _pass_t >= _pass_dur:
		_pass_t = -1.0
		_pass_sp.call(&"hide_pair")
		var rng := RandomNumberGenerator.new()
		rng.randomize()
		_pass_next = rng.randf_range(PASS_GAP.x, PASS_GAP.y)
		return
	var f := _pass_t / _pass_dur * float(_pass_tex.size() - 1)
	var i := mini(int(f), _pass_tex.size() - 1)
	var frac := f - float(i)
	_pass_sp.call(&"show_pair", _pass_tex[i],
			_pass_tex[i + 1] if i + 1 < _pass_tex.size() else null, frac)


# ---------------------------------------------------------------- 给探针用
## 这一刻灯管的 k（1 = 原样）。探针拿它判断"灯是不是真的在颤"
func tube_k() -> float:
	return 1.0 + (_tube.add.self_modulate.a if _tube != null else 0.0) \
			- (_tube.sub.self_modulate.a if _tube != null else 0.0)


func ready_ok() -> bool:
	return _ok


func passing() -> bool:
	return _pass_t >= 0.0


## 让探针不用干等：直接把下一趟人提到现在
func force_pass() -> void:
	_pass_next = 0.0
