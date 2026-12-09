extends RefCounted

## 「左右看」的手感 —— 全作只此一份（2026-09-08）
##
## 三处平移都走这里：值班室 `code/player.gd`、其余全景屋共用的
## `code/floor2/floor2_player.gd`（2F / 维修室 / 4F / 5F / 6F / 梦境 / 家）、
## 3F 狼视角 `code/floor3/wolf_pov.gd`。以前每处各抄一份 `_ramp`，注释里互相写着
## "跟那边同一个数" —— 现在数只有一份，改一处三处一起变。
##
## 用法（Camera2D 脚本里）：
##
##     const PanFeel := preload("res://code/pan_feel.gd")
##     var _feel: RefCounted = PanFeel.new()
##
##     func _process(dt):
##         var push: Vector2 = _feel.mouse_push(get_viewport())   # -1..1，两轴
##         position = _feel.step(position, push, speed, lim, dt)
##         force_update_scroll()                                   # 见下面第 5 条
##
##     func _notification(what): _feel.on_notification(what)
##
## ## 它管五件事
##
## 1. **边缘带推力曲线** `ramp()`。屏幕两侧各 EDGE 算"看那边"，带子内沿就有
##    EDGE_FLOOR 的起步速度、越贴边越接近满速（用户令 2026-08-30）。
##    **曲线本身没动**，只是搬了个家。
##
## 2. **速度平滑**。以前是"鼠标一进带子速度立刻从 0 跳到 15%、离开立刻归 0、
##    换向当帧掉头"，画面每次起停都是一顿。现在速度朝目标做指数逼近：
##    起步用 T_ACC，停下和换向用 T_DEC。两个数都很短 —— 这不是加"惯性"，
##    是把那一顿磨掉：一进带子第 2~3 帧就看得见在动，松开 0.15 秒内停稳。
##
## 3. **到头缓冲**。离限位 CUSHION 像素以内按剩余距离减速，最慢保留
##    CUSHION_MIN，到头再钉住。以前是全速撞停。**到头之后速度清零** ——
##    反向推时不会先带着"撞墙那股劲"再掉头。
##
## 4. **守门**。游戏窗口失焦（alt-tab 切出去了）、或者鼠标根本不在窗口里
##    （窗口模式下光标划出去），一律不推。以前切出去时光标停在边上，
##    画面会自己一直转；回来时朝向已经不是走时那个。
##
## 5. **画布变换要当帧刷新**（这一条不在这个文件里，但跟它配套）。
##    Camera2D 是在**内部 process** 里把自己的位置写进视口的画布变换的，
##    而内部 process 跑在脚本 `_process` **之前**。于是脚本挪完相机之后，
##    同一帧里别的节点读到的 `get_canvas_transform()` 还是上一帧的位置
##    （渲染前引擎会再刷一次，所以画面本身是对的）。4F/5F/6F/梦境那批
##    每帧投影到屏幕上的门按钮、以及 `look_back.gd` 量到的"光斑拖后 11 px"，
##    都是这一帧之差：全速 3600 px/s 时 60 fps 差 60 px，肉眼看得见
##    按钮相对门框滑走。挪完位置立刻 `force_update_scroll()`，同帧就对上了。
##    （2026-09-08 用 art/script/promo 下的探针实测：`_process` 里读差一帧，
##    `frame_pre_draw` 时读差 0。）

## 屏幕两侧各多少比例算"看那边"。
const EDGE := 0.2
## 鼠标刚进边缘带时最慢也有这么快（占满速的比例）。
## 纯线性斜坡带子内沿是 0，那一段几乎不动，玩家会以为没生效。
const EDGE_FLOOR := 0.15

## 起步的时间常数（秒）。速度朝目标指数逼近，一个 T_ACC 走完 63%、三个走完 95%。
## 0.07 = 第一帧就动、四五帧到八成 —— 比"立刻满速"柔，比"有惯性"快得多。
const T_ACC := 0.07
## 停下 / 换向的时间常数（秒）。**比起步短**：想停就得停得住，
## 松手之后还在滑会让人以为鼠标不听话。
const T_DEC := 0.05

## 到头前**多久**开始减速（秒）。减速距离 = 满速 × 这个数，现算不写死。
##
## **2026-09-08 从"写死 140 像素"改成按时间折算**，当天用户令
## 「转头最大速度提升1倍」把三处满速全翻了一倍：写死像素的话，速度翻倍
## 等于刹车时间减半（140 px 在 3600 px/s 下是 39 ms，在 7200 下只剩 19 ms），
## 我刚做掉的那下"撞停"会原样回来。按时间折算之后，任何速度下
## 刹车都占同样的 39 ms —— 手感跟满速定成多少无关。
##
## 折算基准就是原来那组数：140 / 3600 = 0.0389。所以 3600 px/s 那几处
## 的刹车距离**一像素都没变**，只是现在会跟着速度走。
const CUSHION_SEC := 140.0 / 3600.0
## 减速距离的下限（世界像素）。慢速的地方（可平移范围本来就小的轴）
## 按时间折出来会短到看不出是在减速，给个底。
const CUSHION_MIN_PX := 60.0
## 缓冲区里最慢也保留这个比例的速度 —— 不然是渐近线，永远差一点到不了头，
## 玩家会觉得"顶到边了还差一点"。
const CUSHION_MIN := 0.25

## 当前速度（世界像素/秒），两轴。
var vel := Vector2.ZERO
## 游戏窗口现在有没有焦点。**初值 true**，只由真的焦点事件翻转 ——
## 别在开局去问 `Window.has_focus()`：从别的程序里拉起来的窗口在
## `_ready` 那一刻可能还没拿到焦点（探针实测就是 false），问了就把相机锁死了。
var app_focused := true


## 鼠标在某一个轴上的归一化推力，-1..1。`v` 是鼠标在这个轴上的 0..1 位置。
## 中间那 60% 返回 0；两边各 EDGE 的带子里从 EDGE_FLOOR 线性升到 1，
## 越贴近屏幕边缘越接近满速（用户令 2026-08-30）。
static func ramp(v: float) -> float:
	if v > 1.0 - EDGE:
		return lerpf(EDGE_FLOOR, 1.0, clampf((v - (1.0 - EDGE)) / EDGE, 0.0, 1.0))
	if v < EDGE:
		return -lerpf(EDGE_FLOOR, 1.0, clampf((EDGE - v) / EDGE, 0.0, 1.0))
	return 0.0


## 鼠标现在往哪边推，两轴各 -1..1。失焦或鼠标不在窗口里返回零。
##
## 用视口坐标（`get_mouse_position()` / `get_visible_rect()`）判带子，比例就一直对。
## 2026-09-14 起画面比例锁死（aspect = keep，1920x1080 窗口左右各一条黑边）：
## 鼠标移进黑边时视口坐标会 < 0 或 > 宽，`ramp()` 夹到满速 —— 照样算「推到头」，不用特判。
func mouse_push(vp: Viewport) -> Vector2:
	if vp == null or not _may_push(vp):
		return Vector2.ZERO
	var vs := vp.get_visible_rect().size
	if vs.x <= 0.0 or vs.y <= 0.0:
		return Vector2.ZERO
	var m := vp.get_mouse_position()
	return Vector2(ramp(m.x / vs.x), ramp(m.y / vs.y))


## 现在该不该听鼠标的。
func _may_push(vp: Viewport) -> bool:
	if not app_focused:
		return false
	return _mouse_in_window(vp)


## 鼠标在不在游戏窗口里。**每帧按几何现算**，不记状态：
## 进出窗口的通知在某些时机会漏（开局光标已经在里面、或者已经在外面），
## 记状态就会卡在错的那一边。全屏时光标出不了屏幕，永远在里面。
##
## **拿 OS 的真光标位置比，不拿视口里那个。** `Viewport.get_mouse_position()`
## 只在收到鼠标事件时更新 —— 光标从边上划出窗口，最后一个事件就停在边上，
## 视口以为它还在带子里。`DisplayServer.mouse_get_position()` 是此刻的真位置，
## 跟 `Window.position / size` 同在屏幕像素坐标系里，直接比。
func _mouse_in_window(vp: Viewport) -> bool:
	var win := vp.get_window()
	if win == null:
		return true
	var sz: Vector2i = win.size
	if sz.x <= 0 or sz.y <= 0:
		return true                     # headless / 还没建好的窗口：不拦
	return Rect2i(win.position, sz).has_point(DisplayServer.mouse_get_position())


## 走一帧。返回新位置，速度记在 `vel` 里。
##
##   pos    现在的位置（世界像素）
##   push   推力，两轴各 -1..1（`mouse_push()` 给的，或键盘算的）
##   speed  满速，两轴各自的像素/秒
##   lim    位置的合法范围。某一轴不许动就把那一轴的 size 给 0
##   dt     这一帧多长
func step(pos: Vector2, push: Vector2, speed: Vector2, lim: Rect2, dt: float) -> Vector2:
	var rx := _axis(pos.x, push.x, speed.x, lim.position.x, lim.end.x, vel.x, dt)
	var ry := _axis(pos.y, push.y, speed.y, lim.position.y, lim.end.y, vel.y, dt)
	vel = Vector2(rx[1], ry[1])
	return Vector2(rx[0], ry[0])


## 单轴。返回 [新位置, 新速度]。
func _axis(p: float, push: float, speed: float, lo: float, hi: float,
		v: float, dt: float) -> PackedFloat64Array:
	var target := speed * clampf(push, -1.0, 1.0)
	# 同向且在提速 -> T_ACC；减速或换向 -> T_DEC
	var same_dir := v == 0.0 or signf(target) == signf(v)
	var tau := T_ACC if same_dir and absf(target) > absf(v) else T_DEC
	v += (target - v) * (1.0 - exp(-dt / maxf(tau, 0.0001)))
	# 到头缓冲：只看运动方向那一头的剩余距离。
	# **只压这一帧用来位移的那份，不改存下来的 v**：改存量的话每帧都乘一次，
	# 复利下去最后几十像素会慢成蠕动（实测 222 px/s 爬 0.2 秒），
	# 而且帧率越高乘得越多 —— 手感跟着显示器走。压位移量就只是
	# "离头越近走得越慢"这一条线性关系，跟帧率无关。
	#
	# 减速距离按**满速**折算（不按当前速度）：按当前速度算的话，缓冲区边界会
	# 随着自己减速而不停往里缩，两者互相追着跑，读起来像"快到头时又被松了一下"。
	var v_eff := v
	if v != 0.0:
		# 但**最多吃掉这条轴四分之一的行程**：全景屋上下只能转 ±152 px，
		# 不封顶的话缓冲区几乎盖满整个行程，抬头低头会全程慢吞吞的
		# —— 那不是"到头前松一下"，那是把上下看整个调慢了。
		var cushion: float = minf(maxf(CUSHION_MIN_PX, absf(speed) * CUSHION_SEC),
				maxf(hi - lo, 0.0) * 0.25)
		var dist := (hi - p) if v > 0.0 else (p - lo)
		if cushion > 0.0 and dist < cushion:
			v_eff = v * maxf(CUSHION_MIN, clampf(dist / cushion, 0.0, 1.0))
	var n := clampf(p + v_eff * dt, lo, hi)
	if n <= lo or n >= hi:
		v = 0.0                         # 到头了：把劲卸掉，反向推时不带着它
	return PackedFloat64Array([n, v])


## 把速度清零。**直接摆位置的时候要调**（`look_at_yaw()` 那种）——
## 不清的话，上一处残留的速度会在新位置上再滑半步。
func stop() -> void:
	vel = Vector2.ZERO


## 相机脚本的 `_notification()` 原样转过来。只认应用焦点那两条。
func on_notification(what: int) -> void:
	match what:
		Node.NOTIFICATION_APPLICATION_FOCUS_IN:
			app_focused = true
		Node.NOTIFICATION_APPLICATION_FOCUS_OUT:
			app_focused = false
			vel = Vector2.ZERO
