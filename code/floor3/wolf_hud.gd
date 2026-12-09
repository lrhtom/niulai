extends Control

## 挂在 `wolf_fix.tscn` 的 `pov/ui` 下（**由 `wolf_pov.gd` 代码建**）——
## 狼机体里的那一套机器视觉仪表
##
## 用户令 2026-09-05：「将里面的的鼠标 ui 中心 ui 水准线 和边框 ui
## 移植 3 楼的狼视角」。「里面」指梦境那一层（`code/dream/dream_hud.gd`）。
##
## 移植过来的正好四件，一件不多：
##
##   1. **中心 ui** —— 两圈反着转的环 + 一个会呼吸的准星。压在病毒上会
##      **放大 + 变金**（跟梦里同一套语言）。
##   2. **边框 ui** —— 四角括号，跟着呼吸往外推。
##   3. **水准线** —— 画面下方那条航向带，跟着转头横滚；带子上标着**病毒**
##      在哪个方位（梦里标的是出口，这儿标的是你要点掉的东西）。
##   4. **鼠标 ui** —— 一圈细环 + 一个方框跟着指针走，压在病毒上张开变金。
##
## ## 为什么这四件搬过来是对的，不是套皮
##
## 这两处本来就是**同一台机器的两只眼睛**：梦里你在牛来妈的机体里，
## 这儿你在狼的机体里，连滤镜都是同一路子（`robot_view.gdshader` 对
## `dream_view.gdshader`）。仪表长得一样，玩家第二次见到就不用重新学。
##
## 而且这一层比梦里更需要**鼠标 ui**：3F 的病毒是**用鼠标点掉的**
## （梦里鼠标只是指指点点）。指针上有个会张开的框，"这一下点得中"
## 才有反馈 —— 在满屏噪点和雪花里，这点反馈是刚需。
##
## ## 跟梦里那份的两处**故意**不一样
##
##   · **航向从 `look.x` 来，不是从相机来。** 这一层没有全景相机，转头是把
##     一张 2 倍大的图滑来滑去（`wolf_pov.LOOK_SPEED`）。所以把 look.x 的
##     行程线性折算成角度（见 `DEG_PER_PX`）—— 它不是真的方位角，
##     但"滑得越远、带子走得越多"这件事是真的。
##   · **带子上的小菱形标的是病毒**，不是出口。这一层要找的就是它们。
##
## ## 层级
##
## 建在 `pov/ui` 底下 = 在 `fx`（滤镜）**之上**：仪表是焊在机体上的叠加层，
## 不该再被色差和暗角揉一遍。跟梦里那份的理由一字不差。

## **直接借梦里那套 PNG**（`art/svg/gen_dream_hud.py` 出的）。
## 不另出一套：它们本来就是"机器视觉的通用零件"，没有一处是牛来妈专属的；
## 各出各的只会有两套要一起维护、而且迟早长得不一样。
const T_RING_OUT := preload("res://2d/dream/hud/ring_outer.png")
const T_RING_IN := preload("res://2d/dream/hud/ring_inner.png")
const T_RETICLE := preload("res://2d/dream/hud/reticle.png")
const T_CORNER := preload("res://2d/dream/hud/corner.png")
const T_BOX := preload("res://2d/dream/hud/target_box.png")

## 转速（秒 / 圈）。外圈慢、内圈快而且反向 —— 同向同速看起来是一个整体。
const SPIN_OUT := 8.0
const SPIN_IN := -3.1
## 呼吸周期（秒）。
const BREATH := 4.5
## 整层的总透明度。压住一点，别盖过底下那张图。
const HUD_A := 0.62
## 四角括号往外推多远（屏幕像素，随呼吸在 0..这个数之间走）。
const CORNER_PUSH := 18.0

## ---- 锁定：准星压在病毒上 ----
const LOCK_PX := 120.0
const LOCK_SCALE := 1.5
const LOCK_EASE := 9.0

## ---- 准星会**飞到**框里那颗病毒上 + 正中永远有个点（用户令 2026-09-06）----
##
##     「中间的锁定框如果大框范围内有按钮 那么中间的锁定框会移动到
##       最近的框内按钮 然后中间要一直存在一个点(像 start 一样」
##
## 用户说的是梦里那一屏，但这两处准星本来就是**同一套 HUD、同一批 PNG**
## （memory/robot-hud-shared：改要一起改）。而且这边的"按钮"是实打实的
## `TextureButton` —— 病毒（`wolf_pov._btn`），性质完全一样。
##
## `LOCK_R` 是 `ring_outer.png` 量出来的可见半径（图 512、不透明范围
## (6,6)-(506,506) -> 直径 500）。跟梦里那份是同一个数，因为是同一张图；
## 换图两边都要重量。
const LOCK_R := 250.0
const LOCK_MOVE := 16.0         ## 飞过去的速度，比放大那条快一档
## 正中那个点，抄 `start.tscn` 的 `ui/hud/cross`（12x12、0.45 白）。
## 准星飞走之后，它是唯一还钉在"你正对着哪儿"上的东西。
const DOT_PX := 12.0
const C_DOT := Color(0.8784, 0.9333, 0.9451, 0.45)
## 锁定的金色。**故意过曝**（分量 > 1）：整层压着 0.62，外面还罩着
## `robot_view.gdshader` 那层往青绿推的染色 —— 老实给一个 (1.0, 0.8, 0.36)
## 到屏幕上会变成发绿的土黄。乘上去才落成"金"。（同 dream_hud.C_LOCK。）
const C_LOCK := Color(2.10, 1.05, 0.40, 1.0)

## ---- 水准线（航向带）----
const HZ_PX_PER_DEG := 7.0
const HZ_W := 1400.0
const HZ_BOTTOM := 168.0
const HZ_TICK_MIN := 16.0
const HZ_TICK_MAJ := 34.0
const HZ_TICK_CARD := 52.0
const HZ_ROLL_MAX := 5.0
const HZ_ROLL_RATE := 0.06
const HZ_ROLL_EASE := 6.0
const C_HZ := Color(0.502, 0.941, 0.847, 1.0)
const C_HZ_DIM := Color(0.360, 0.706, 0.647, 0.95)
const C_HZ_HOT := Color(0.776, 1.0, 0.941, 1.0)
## 带子上那些小菱形 = 病毒。红 —— 跟 `wolf_pov.C_WARN` 同色。
const C_PIP_VIRUS := Color(0.847, 0.243, 0.227, 1.0)

## look.x 一个像素折多少度。行程是 ±VW/2（`wolf_pov` 夹的），
## 全程 2560 px 折成 120 度 —— 带子上刚好走完两个 60 度，读得出来。
const DEG_PER_PX := 120.0 / 2560.0

## ---- 鼠标那一组 ----
const CUR_RING_K := 0.16
const CUR_BOX_K := 0.40
const CUR_BOX_ON := 0.62
const CUR_SPIN := -5.0
const CUR_EASE := 12.0
const CUR_TICK := 13.0
const CUR_GAP := 26.0
const C_CUR := Color(0.502, 0.941, 0.847, 0.9)

## ---- 锁定 / 点击的特效（用户令 2026-09-05：「狼视角的鼠标 ui 锁定病毒和
## 点击都有特效」）----
##
## 分两件事，各有各的信号：
##
##   **锁定**（指针压在病毒上）—— 一圈**收紧**的环套在那个病毒上，
##   加四根往里逼的角标，再从指针拉一条细线过去。
##   读作"瞄上了，这一下点得中"。环是收紧不是张开：张开读作"东西变大了"，
##   收紧才读作"卡住了"。
##
##   **点击**（真按下去那一下）—— 原地一圈**炸开**的涟漪 + 四根放射线，
##   0.42 秒烧完。点中病毒时给一圈更大更亮的（`_ping` 的 `hit`）——
##   在满屏噪点里，"我刚才那一下到底中没中"必须有答案。
##
## 涟漪**只画不拦**：这个节点 `mouse_filter = IGNORE`，事件走 `_input()`
## 只读不吞（见那边的注释）—— 吞掉的话病毒就点不掉了。
const LOCK_R0 := 118.0          ## 锁定环起手多大（图上像素）
const LOCK_R1 := 74.0           ## 收紧到多大
const LOCK_TICK := 22.0         ## 四根角标多长
const PING_SEC := 0.42          ## 涟漪烧多久
const PING_R0 := 26.0           ## 涟漪起手半径
const PING_R1 := 132.0          ## 点空时扩到多大
const PING_R1_HIT := 210.0      ## 点中病毒时扩到多大
const PING_MAX := 8             ## 同时最多几圈，超了丢最老的
## 点中病毒那一圈用金（跟准星锁定同色），点空用青 —— 中没中一眼分得开。
const C_PING := Color(0.502, 0.941, 0.847, 1.0)

var pov: Node = null             ## wolf_pov.gd（那一层 CanvasLayer）

var _ring_out: TextureRect
var _ring_in: TextureRect
var _reticle: TextureRect
var _dot: ColorRect              ## 正中那个点，永远不动
var _ret_at := Vector2.ZERO      ## 准星现在飘在哪儿（屏幕坐标，指中心）
var _corners: Array[TextureRect] = []
var _cur_ring: TextureRect
var _cur_box: TextureRect

var _t := 0.0
var _lock := 0.0
var _lock_seen := false         ## 上一帧咬上没有（只给悬停音用）
var _cur_on := 0.0
var _roll := 0.0
var _look_prev := 0.0
var _rate := 0.0
## 点击涟漪。每条 {pos: Vector2, t: float, hit: bool}，`t` 从 0 数到 PING_SEC。
var _pings: Array[Dictionary] = []


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	modulate.a = HUD_A
	pov = _find_pov()
	_build()
	_layout()
	resized.connect(_layout)


## 找 `wolf_pov.gd`。**认能力不认名字**：它给的是 `look` 和视口尺寸。
func _find_pov() -> Node:
	var n: Node = get_parent()
	while n != null:
		if n.get("look") != null and n.get("VW") != null:
			return n
		n = n.get_parent()
	return null


func _mk(tex: Texture2D, z: int = 0) -> TextureRect:
	var t := TextureRect.new()
	t.texture = tex
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	t.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	# **轴心放中心**：这些件全靠 rotation 转，pivot 不在中心会绕着左上角甩。
	t.pivot_offset = tex.get_size() * 0.5
	t.size = tex.get_size()
	t.z_index = z
	add_child(t)
	return t


func _build() -> void:
	_ring_out = _mk(T_RING_OUT)
	_ring_in = _mk(T_RING_IN)
	_reticle = _mk(T_RETICLE, 1)
	# **z 比准星高**：准星飞走之后，留在原地的那一个才是该看见的。
	_dot = ColorRect.new()
	_dot.name = "center_dot"
	_dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_dot.size = Vector2(DOT_PX, DOT_PX)
	_dot.z_index = 2
	# 除以 HUD_A 顶回满不透明 —— 整层压着 0.62，再乘一道就只剩 0.28。
	_dot.color = Color(C_DOT.r, C_DOT.g, C_DOT.b, C_DOT.a / maxf(HUD_A, 0.01))
	add_child(_dot)
	for i in 4:
		var c := _mk(T_CORNER)
		# 一张图摆四个角：右边的水平翻、下面的垂直翻。
		c.flip_h = (i % 2) == 1
		c.flip_v = i >= 2
		_corners.append(c)
	_cur_ring = _mk(T_RING_IN, 3)
	_cur_ring.scale = Vector2(CUR_RING_K, CUR_RING_K)
	_cur_box = _mk(T_BOX, 3)
	_cur_box.scale = Vector2(CUR_BOX_K, CUR_BOX_K)


## 视口尺寸。**不用 get_viewport_rect()** —— headless 下永远是 64x64
## （memory/godot-verify-loop）。跟 `wolf_pov` 拿同一个数。
func _vp() -> Vector2:
	if pov != null:
		return Vector2(float(pov.get("VW")), float(pov.get("VH")))
	return Vector2(2560, 1440)


func _layout() -> void:
	var s := _vp()
	var c := s * 0.5
	for n in [_ring_out, _ring_in, _reticle]:
		if n != null:
			n.position = c - n.size * 0.5
	if _dot != null:
		_dot.position = c - _dot.size * 0.5
	if _ret_at == Vector2.ZERO:
		_ret_at = c              # 第一帧的落点，之后由 _process 接管


func _process(dt: float) -> void:
	if not visible:
		return
	_t += dt
	var th := _t * TAU / BREATH
	var breath := 0.5 + 0.5 * sin(th)
	var s := _vp()

	# ---- 中心 ui：两圈反着转，准星只呼吸
	if _ring_out != null:
		_ring_out.rotation = _t * TAU / SPIN_OUT
		_ring_out.scale = Vector2.ONE * (1.0 + 0.02 * sin(th))
	if _ring_in != null:
		_ring_in.rotation = _t * TAU / SPIN_IN
	# 压在病毒上 -> 放大 + 变金。**平滑过去不硬切**：病毒在画面里是连续移动的，
	# 硬切会让准星在临界距离上反复跳，那个抖比不做还难受。
	# ---- 准星飞到圈里最近那颗病毒上；圈里空着就回正中（用户令 2026-09-06）。
	var home := _vp() * 0.5
	var tgt: Variant = _lock_at()
	var on: bool = tgt != null
	var goal: Vector2 = (tgt as Vector2) if on else home
	_ret_at = _ret_at.lerp(goal, clampf(dt * LOCK_MOVE, 0.0, 1.0))
	if _reticle != null:
		_reticle.position = _ret_at - _reticle.size * 0.5
	# 准星刚咬上 -> 滴一声（用户令 2026-09-06）。跟梦里那套同一个音、
	# 同一个函数 —— 两处的准星本来就是同一套 HUD（memory/robot-hud-shared）。
	if on and not _lock_seen:
		Global.ui_hover()
	_lock_seen = on
	_lock = lerpf(_lock, 1.0 if on else 0.0,
			clampf(dt * LOCK_EASE, 0.0, 1.0))
	if _reticle != null:
		var k := (0.96 + 0.07 * breath) * lerpf(1.0, LOCK_SCALE, _lock)
		_reticle.scale = Vector2.ONE * k
		_reticle.modulate = Color(1, 1, 1, 1).lerp(C_LOCK, _lock)

	# ---- 边框 ui：四角随呼吸开合
	var push := CORNER_PUSH * breath
	for i in _corners.size():
		var cr := _corners[i]
		if cr == null:
			continue
		var right := (i % 2) == 1
		var bottom := i >= 2
		cr.position = Vector2(
			(s.x - cr.size.x - 24.0 + push) if right else (24.0 - push),
			(s.y - cr.size.y - 24.0 + push) if bottom else (24.0 - push))

	# ---- 水准线的横滚：拿转头**速度**驱动再平滑一下。
	# 直接用速度会抖（按键是一下一下的），指数平滑之后起转和回正都有惯性。
	var lx := _look_x()
	_rate = (lx - _look_prev) / maxf(dt, 0.0001) * DEG_PER_PX
	_look_prev = lx
	var roll_to: float = clampf(-_rate * HZ_ROLL_RATE, -HZ_ROLL_MAX, HZ_ROLL_MAX)
	_roll = lerpf(_roll, roll_to, clampf(dt * HZ_ROLL_EASE, 0.0, 1.0))

	# ---- 鼠标 ui
	_cursor_step(dt)
	# ---- 点击涟漪：往前走，烧完的丢掉。**倒着删**，正着删会跳过一条。
	for i in range(_pings.size() - 1, -1, -1):
		_pings[i]["t"] = float(_pings[i]["t"]) + dt
		if float(_pings[i]["t"]) >= PING_SEC:
			_pings.remove_at(i)
	queue_redraw()


## 收点击。**用 `_input` 不用 `_gui_input`**：这个节点 `mouse_filter = IGNORE`
## （它不该挡住底下的病毒按钮），根本收不到 gui 事件。`_input` 在 GUI 分发
## **之前**跑，所以病毒那一下也看得见。
##
## **只读不吞**：这儿绝不调 `set_input_as_handled()` —— 吞掉的话病毒就点不掉了，
## 而那是这一层唯一的玩法。
func _input(e: InputEvent) -> void:
	if not visible:
		return
	var mb := e as InputEventMouseButton
	if mb == null or not mb.pressed or mb.button_index != MOUSE_BUTTON_LEFT:
		return
	var at: Variant = _mouse_virus()
	_pings.append({
		"pos": get_local_mouse_position(),
		"t": 0.0,
		"hit": at != null,
	})
	while _pings.size() > PING_MAX:
		_pings.pop_front()


func _look_x() -> float:
	if pov == null:
		return 0.0
	var l: Variant = pov.get("look")
	return (l as Vector2).x if l is Vector2 else 0.0


## 现在朝哪儿（度）。见 DEG_PER_PX：不是真方位角，是 look 行程的线性折算。
func _heading() -> float:
	return _look_x() * DEG_PER_PX


# ================================================================ 病毒在哪儿
## 病毒在**屏幕上**的位置。位置的唯一事实在屋子那边（`wolf_fix.virus_list`），
## 换算跟 `wolf_pov._sync()` 那一行必须一致：屏幕 = 视口中心 + p - look。
func _virus_px() -> Array[Vector2]:
	var out: Array[Vector2] = []
	if pov == null:
		return out
	var room := pov.get_parent()
	if room == null or not room.has_method(&"virus_list"):
		return out
	var s := _vp()
	var l: Variant = pov.get("look")
	var lk: Vector2 = (l as Vector2) if l is Vector2 else Vector2.ZERO
	for p_any in (room.call("virus_list") as Array):
		out.append(s * 0.5 + (p_any as Vector2) - lk)
	return out


## 准星现在压在病毒上没有。**只看横向**：跟梦里那条同一个理由 ——
## 判定要跟玩家读到的"我正对着它"对上，拿横向距离量比假装做矩形相交诚实。
func _locked_on() -> bool:
	return _lock_at() != null


## 圈里离正中最近的那颗病毒在屏幕上的哪儿。**没有就返回 `null`** ——
## 用 Variant 是因为 Vector2 没有"空"这个值（同 `_mouse_virus()` 那条）。
##
## **改成量真的二维距离了**（2026-09-06）：以前只比横坐标，够用是因为那时
## 准星钉死在正中、只回答"是不是正对着"。现在它要飞过去，就得有个落点，
## 纵向不能再装作不存在。
func _lock_at() -> Variant:
	var c := _vp() * 0.5
	var best := LOCK_R
	var hit: Variant = null
	for p in _virus_px():
		var d := p.distance_to(c)
		if d < best:
			best = d
			hit = p
	return hit


## 鼠标压着的那个病毒在屏幕上的位置。**没压着返回 `null`** ——
## 用 Variant 是因为 Vector2 没有"空"这个值，拿 Vector2.ZERO 当空会在
## 病毒正好落在左上角原点时出错（概率很低，但那种 bug 查起来最费劲）。
##
## 这儿是**真的圆形命中**：病毒是要点掉的，指针上的框该在"点下去有用"
## 的时候才张开。（准星那条 `_locked_on` 只看横向，理由见那边。）
func _mouse_virus() -> Variant:
	if pov == null:
		return null
	var m := get_local_mouse_position()
	var r := 0.5 * float(pov.get("VIRUS_PX"))
	var best := r
	var hit: Variant = null
	for p in _virus_px():
		var d := m.distance_to(p)
		if d < best:
			best = d
			hit = p
	return hit


func _mouse_on_virus() -> bool:
	return _mouse_virus() != null


# ================================================================ 鼠标那一组
func _cursor_step(dt: float) -> void:
	var m := get_local_mouse_position()
	_cur_on = lerpf(_cur_on, 1.0 if _mouse_on_virus() else 0.0,
			clampf(dt * CUR_EASE, 0.0, 1.0))
	if _cur_ring != null:
		_cur_ring.position = m - _cur_ring.size * 0.5
		_cur_ring.rotation = _t * TAU / CUR_SPIN
	if _cur_box != null:
		_cur_box.position = m - _cur_box.size * 0.5
		_cur_box.scale = Vector2.ONE * lerpf(CUR_BOX_K, CUR_BOX_ON, _cur_on)
		_cur_box.rotation = -_t * TAU / (CUR_SPIN * 2.4)
		var cb := Color(1, 1, 1, 0.55 + 0.45 * _cur_on)
		_cur_box.modulate = cb.lerp(C_LOCK, _cur_on * 0.9)


# ================================================================ 画
func _draw() -> void:
	_draw_horizon()
	_draw_lock()
	_draw_cursor()
	_draw_pings()


## 锁定特效：指针压着的那个病毒身上套一圈**收紧**的环 + 四根往里逼的角标 +
## 一条从指针拉过去的细线。理由见 LOCK_R0 那段。
func _draw_lock() -> void:
	if _cur_on < 0.02:
		return
	var at: Variant = _mouse_virus()
	if at == null:
		return
	var p: Vector2 = at
	var m := get_local_mouse_position()
	var c := Color(C_CUR.r, C_CUR.g, C_CUR.b, 1.0).lerp(C_LOCK, _cur_on)
	c.a = _cur_on
	# 环：从 LOCK_R0 收到 LOCK_R1
	var r := lerpf(LOCK_R0, LOCK_R1, _cur_on)
	draw_arc(p, r, 0.0, TAU, 48, c, 3.0, true)
	# 四根角标，卡在环外面一点，跟着一起往里逼
	var t := LOCK_TICK * _cur_on
	for d in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
		draw_line(p + d * (r + 6.0), p + d * (r + 6.0 + t), c, 4.0, true)
	# 指针到病毒的那条线。指针本来就压在上面，所以这条通常很短 ——
	# 它的作用是在两个圆之间**把关系说死**，不是指路。
	if m.distance_to(p) > r * 0.5:
		draw_line(m, p, Color(c.r, c.g, c.b, c.a * 0.5), 2.0, true)


## 点击涟漪：一圈炸开的环 + 四根放射线。点中病毒的那一圈更大更亮（金）。
func _draw_pings() -> void:
	for d in _pings:
		var k: float = clampf(float(d["t"]) / PING_SEC, 0.0, 1.0)
		var hit: bool = bool(d["hit"])
		var p: Vector2 = d["pos"]
		# 扩得先快后慢（1 - (1-k)^2）：炸开那一下要冲出去，收尾要拖住
		var e := 1.0 - (1.0 - k) * (1.0 - k)
		var r := lerpf(PING_R0, PING_R1_HIT if hit else PING_R1, e)
		var a := (1.0 - k) * (1.0 if hit else 0.8)
		var c := C_LOCK if hit else C_PING
		draw_arc(p, r, 0.0, TAU, 40, Color(c.r, c.g, c.b, a),
				(5.0 if hit else 3.0) * (1.0 - k * 0.6), true)
		# 放射线：从环上往外挑一小截，点中时给八根、点空给四根
		var n := 8 if hit else 4
		var off := 0.0 if hit else PI * 0.25
		for i in n:
			var ang := off + TAU * float(i) / float(n)
			var dir := Vector2(cos(ang), sin(ang))
			draw_line(p + dir * r, p + dir * (r + 18.0 * (1.0 - k)),
					Color(c.r, c.g, c.b, a * 0.8), 3.0, true)


## 画面下方那条航向带。**整条绕自己的中心横滚**：`draw_set_transform`
## 一次搞定，比给每根刻度各自算旋转短得多，也不会在转角处累积误差。
func _draw_horizon() -> void:
	var s := _vp()
	var mid := Vector2(s.x * 0.5, s.y - HZ_BOTTOM)
	var half := HZ_W * 0.5
	var yaw := _heading()
	draw_set_transform(mid, deg_to_rad(_roll), Vector2.ONE)
	# 基准线
	draw_line(Vector2(-half, 0.0), Vector2(half, 0.0), C_HZ_DIM, 2.0, true)
	# 刻度：5 度一小根、15 度一中根、45 度一大根
	var span := half / HZ_PX_PER_DEG
	var first := int(floor((yaw - span) / 5.0)) * 5
	var last := int(ceil((yaw + span) / 5.0)) * 5
	var deg := first
	while deg <= last:
		var x := (float(deg) - yaw) * HZ_PX_PER_DEG
		if absf(x) <= half:
			var t := HZ_TICK_MIN
			var c := C_HZ_DIM
			if deg % 45 == 0:
				t = HZ_TICK_CARD
				c = C_HZ_HOT
			elif deg % 15 == 0:
				t = HZ_TICK_MAJ
				c = C_HZ
			draw_line(Vector2(x, -t * 0.5), Vector2(x, t * 0.5), c, 2.5, true)
		deg += 5
	_draw_pips(yaw, half)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	# 正中那个指标三角**不跟着滚** —— 它是机体本身，滚的是外面的世界
	var a := mid + Vector2(0.0, HZ_TICK_CARD * 0.5 + 10.0)
	draw_colored_polygon(PackedVector2Array([
			a, a + Vector2(-13.0, 20.0), a + Vector2(13.0, 20.0)]), C_HZ_HOT)


## 带子上的小菱形 = 病毒在哪个方位。梦里标的是出口，这一层要找的是它们。
func _draw_pips(yaw: float, half: float) -> void:
	var s := _vp()
	for p in _virus_px():
		# 屏幕 x -> 相对方位（度）。屏幕正中就是 yaw 本身。
		var rel := (p.x - s.x * 0.5) * DEG_PER_PX
		var x := rel * HZ_PX_PER_DEG
		if absf(x) > half:
			continue
		var o := Vector2(x, -HZ_TICK_CARD * 0.5 - 16.0)
		draw_colored_polygon(PackedVector2Array([
				o + Vector2(0.0, -9.0), o + Vector2(7.0, 0.0),
				o + Vector2(0.0, 9.0), o + Vector2(-7.0, 0.0)]), C_PIP_VIRUS)


## 跟着鼠标那一组里**画出来**的那半：四根短刻度。
## 不做成 PNG：它们要跟着"压没压在病毒上"张合，每帧都在变。
func _draw_cursor() -> void:
	var m := get_local_mouse_position()
	var gap := CUR_GAP + 10.0 * _cur_on
	var col := Color(C_CUR.r, C_CUR.g, C_CUR.b, C_CUR.a).lerp(C_LOCK, _cur_on)
	var w := 2.0 + 1.6 * _cur_on
	for d in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
		draw_line(m + d * gap, m + d * (gap + CUR_TICK), col, w, true)
