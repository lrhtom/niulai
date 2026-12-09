extends Sprite2D

## 挂在 player/cam 上 —— 监控平板：上翻 / 下翻 + 屏幕雪花
##
## ── 状态机 ────────────────────────────────────────────────────────────
##   DOWN      平板停在画面下方（y = POS_DOWN），整个 cam 隐藏，tab_raise 露出
##   RAISING   往上翻。cam 可见（看得到平板边框滑上来），但 display_screen 还
##             没亮、cam_is_use 也还是 false —— 「上翻完成后才显示监控」
##   UP        翻到位。display_screen 亮、cam_is_use = true、tab_lower 露出
##   LOWERING  往下翻。一开始就把 display_screen 灭掉、cam_is_use 置 false
##
## cam_is_use 只在 UP 期间为 true。它管的是**玩法**不是显示：耗电、锁视角、
## 玩偶要不要出现在监控画面里，全看它。翻的过程中另有 Global.cam_busy，
## 两者合起来是 Global.cam_blocking()。
##
## ── 两条横条 ──────────────────────────────────────────────────────────
## tab_raise / tab_lower / tab_turn 是 player 的子节点（排在 cam 之后 =
## 画在平板上面），高都是 98、贴着屏幕底边，**悬停触发**不是点击。
## 宽度和落位**不一样**：
##
##   tab_raise  1024  屏幕底边左半段。
##   tab_turn   1024  右半段。转身归 player.gd 触发，可见性归这里管。
##   tab_lower  2048  留满宽。平板举起来的时候整个下半屏都被它占着，
##                    玩家只想赶紧放下来，判定区越大越好，也没人跟它抢这条边。
##
## 谁该露出来见 _sync_bars —— 除了平板状态，还要看**人朝哪边**。
##
## 两条**中间那 1024 是重叠的**，所以有「武装」这一步：一次翻转结束时，
## 如果鼠标正压在刚露出来的那条上，就先不武装，等它 mouse_exited 之后才生效。
## 否则鼠标不动也会被立刻再触发一次，平板会疯狂上下抽。
## （tab_raise 收窄之后，鼠标停在两侧那段再放下平板就不会被立刻重新举起来 ——
##  重叠区变小了，但武装逻辑本身照旧管用，两边都得留着。）
##
## ── input_block ───────────────────────────────────────────────────────
## cam 底下第一个子节点是 input_block（Control，mouse_filter = STOP，4000x4000）。
## Sprite2D 不是 Control、没有 mouse_filter，所以平板底板本身挡不住鼠标 ——
## 没有这一层的话，平板举着时后面 control_display 上那四个门/灯按钮照样能点。
## 它挂在 cam 底下所以跟着 visible 一起开关。
##
## 它排在 display_screen **之前** = 画在平板内容底下 = cam01..11 先拿到点击；
## 两条横条是 cam 的兄弟且排在 cam 之后 = 画在最上面 = 翻上来了也还能悬停。
## 换句话说：动 main.tscn 里这几个的先后顺序，会直接改变谁能被点到。

enum S { DOWN, RAISING, UP, LOWERING }

## 翻到位时的 y（player 局部坐标）。
## 2026-09-14 画面从 16:10 改成 16:9（用户令「全部元素也按照 1920x1080 重置 位置和分布」），
## 视口半高 800 -> 720：原来的 107 会让屏幕玻璃下沿（中心往下 649）捅出画面 14 px，
## 抬 40 到 67 —— 玻璃整块在画面里，平板上沿离屏幕顶还露 14 px 办公室。
const POS_UP := 67.0
## 完全退到画面外的 y。平板贴图换成 3D 渲染的 1400x820 之后：
## 820 x1.885 = 高 1546，半高 773，加视口半高 720 = 1493 就看不见了（16:10 时是 1573）。
## 取 1620 留余量。
const POS_DOWN := 1620.0
const T_RAISE := 0.38
const T_LOWER := 0.30

## 翻转音效：上翻下翻共用这一个。297ms，比 T_LOWER(0.30) 短 3ms、比
## T_RAISE(0.38) 短 83ms —— 上翻时声音会先收，平板还在走最后那一小段。
## 想两头都严丝合缝就得分开两个文件（audio/sfx/cam_up.ogg 是 380ms 的那个，
## 现在没用上）。
const S_FLIP := preload("res://audio/sfx/cam_up_down.ogg")

## 屏幕雪花。img 里必须是**贴图对象**，不能是路径字符串 ——
## Sprite2D.texture 不会拿字符串去自动加载，直接赋值会报
## "Invalid assignment of property 'texture' with value of type 'String'"。
## 用 preload 而不是 load：编译期就解析，路径写错在编辑器里当场红，
## 而且不用每帧走一次 ResourceLoader 查找。
## 4 张 1280x720 RGBA，常驻显存约 15 MB。
var vide1 = {
	index = 0,
	img = [
		preload("res://2d/fx/static/heavy_00.png"),
		preload("res://2d/fx/static/heavy_01.png"),
		preload("res://2d/fx/static/heavy_02.png"),
		preload("res://2d/fx/static/heavy_03.png"),
	]
}

## ---- 丢行同步：一条横带整条往左跳（用户令 2026-09-06）----
##
## 原话：「那种条纹画面偏移(并且 y 坐标随机)」「频率和摄像机的等级有关」，
## 看了实机图之后又指定方向：「我指这种**向右**抽动」。
## 抄的是梦境那层机器视觉滤镜里的 tear 段（`2d/dream/dream_view.gdshader`）。
##
## **第一版做错过**：整块 `display_screen` 横着搡一下 —— 那是"画面被推了一把"，
## 不是"丢了一行同步"。真的丢同步是画面**只有一条横带**跑偏，其余纹丝不动。
## 现在走 `2d/fx/cam_tear.gdshader`，理由和层级见那个文件的头。
##
## **频率跟摄像头等级挂钩**（用户明说），跟雪花同一条规矩（见 `_snow_flicker`）：
## 1 级最勤，5 级五倍稀。**幅度不跟等级走** —— 真丢一次同步就是丢一次，
## 不会因为摄像头贵就跳得少一点；贵的是**多久丢一次**。
## 这不是装饰：它让"升级摄像头"这笔钱花得看得见。
const TEAR_GAP := Vector2(2.6, 6.4)   ## 两次之间隔多久（秒，1 级；等级越高越稀）
const TEAR_DUR := Vector2(0.07, 0.16) ## 一次持续多久（秒）
const TEAR_STEP := 0.030              ## 这一次里每隔多久重摇一遍带子
const TEAR_MAX := 3                   ## 最多同时几条（跟着色器里的 MAX_BAND）
const TEAR_H := Vector2(0.012, 0.055) ## 带子半高（画面高度的比例）
const TEAR_SHIFT := Vector2(0.008, 0.030)  ## 往右跳多远（SCREEN_UV 的 x）

## **切一次机位就撕一次**（用户令 2026-09-06：「每次切换监控也会有这种特效
## 并且特效频率和监控等级挂钩」）。
##
## 这一下**不是随机的，是必然的** —— 换一路信号源本来就要重新同步，
## 那一瞬间画面跳几下才对。原来切台只有 `screen_vibe_turn` 闪 0.1 秒的雪花，
## 撕裂叠上去之后"换台"这件事才有分量。
##
## 「频率跟等级挂钩」在这一路上落在**持续时间**上：一次撕裂里每
## `TEAR_STEP` 秒重摇一遍带子，所以撕得越久 = 跳的次数越多。
## 1 级 0.20 秒（约 6 跳），5 级 0.04 秒（1 跳，几乎是瞬间就锁上了）。
const TEAR_SWITCH := 0.20             ## 切台那一下撕多久（秒，1 级；按等级整除）

## 撕裂层盖在画面上的哪一块。`display_room` 是 1280x720 的居中 Sprite2D，
## 缩放 1，所以在 `display_screen` 局部坐标里就是这一块。
const TEAR_RECT := Rect2(-640.0, -360.0, 1280.0, 720.0)
## 排在第几个子节点。要在**玩偶之后、cam_map 和那 15 个按钮之前** ——
## 撕画面不撕按钮（见着色器文件头）。display_screen 的前 6 个是
## display_room + 5 只玩偶。
const TEAR_INDEX := 6

var state: S = S.DOWN
var _tear: ColorRect                 ## 代码建的撕裂层，场景里没有
var _tear_mat: ShaderMaterial
var _tear_left := 0.0                ## 这一次还要撕多久
var _tear_next := 1.5                ## 还有多久撕下一次
var _tear_step := 0.0                ## 这一次里离下次重摇还有多久
var _sfx: AudioStreamPlayer         ## 代码建的，场景里没有
var _tw: Tween
var _armed := {}                    ## TextureButton -> 是否已武装

@onready var screen: Node2D = $display_screen
@onready var vibe: Sprite2D = $display_screen/screen_vibe
@onready var vibe_turn: Sprite2D = $display_screen/screen_vibe_turn
@onready var vibe_move_turn: Sprite2D = $display_screen/screen_vibe_toy_move
@onready var bar_raise: TextureButton = get_parent().get_node("tab_raise")
@onready var bar_lower: TextureButton = get_parent().get_node("tab_lower")
## 转身条。**触发**在 player.gd（悬停翻 Global.player_look），
## **可见性**在这里：这几条横条都排在 cam 后面 = 画在平板上面，不跟着收的话
## 平板举起来时 "TURN AROUND" 会浮在监控画面上。而且举着平板也不该能转身。
@onready var bar_turn: TextureButton = get_parent().get_node_or_null("tab_turn")


func _ready() -> void:
	for b: TextureButton in [bar_raise, bar_lower]:
		_armed[b] = true
		b.mouse_exited.connect(func() -> void: _armed[b] = true)
	bar_raise.mouse_entered.connect(_on_hover.bind(true))
	bar_lower.mouse_entered.connect(_on_hover.bind(false))

	# 播放器代码建，不进场景 —— 跟走廊灯叠加层、跳杀的 input_block 一个路子，
	# 省得再去 main.tscn 里摆一个节点（编辑器回写过一次场景，能不碰就不碰）。
	# 这里用普通 AudioStreamPlayer 不用 AudioStreamPolyphonic：上翻和下翻在
	# 状态机上互斥，本来就不会重叠；万一中途反向，play() 把上一声掐掉正是想要的。
	_sfx = AudioStreamPlayer.new()
	_sfx.name = "sfx"
	add_child(_sfx)

	_build_tear()
	_wire_cam_switch()
	_enter(S.DOWN)
	_snow_flicker()                 # 里面是 while true，必须放最后


func _process(delta: float) -> void:
	# **必须在下面那个 return 前面。** 平板收起来时 self.visible 是 false，
	# 但横条的可见性恰恰是那个时候才要管。
	_sync_bars()
	if not visible:
		_tear_off()                  # 收起来之前把带子撤掉
		return                       # 收起来的时候没必要空转
	_tear_step_fn(delta)
	vibe.texture = vide1.img[vide1.index]
	vibe_turn.texture = vide1.img[vide1.index]
	vibe_move_turn.texture = vide1.img[vide1.index]
	vide1.index = (vide1.index + 1) % vide1.img.size()
	


## 雪花每隔几秒闪一下。循环永不主动返回，所以只能是 _ready 的最后一句。
##
## 每次 await 醒来都要确认自己还在场景树里：跳杀结束会切到结算屏，整棵主场景
## 被换掉，这个节点脱离了树但还没 free，协程照样会被唤醒 —— 这时 get_tree()
## 是 null，下一句 create_timer 就报 "Cannot call method on a null value"。
func _snow_flicker() -> void:
	while is_inside_tree():
		# **每圈重新读一次，别提到循环外面。** 这个协程一辈子只跑一次
		# （_ready 的最后一句），提到外面等于把等级冻在进场那一瞬。
		#
		# **走 PlayersData.level()，不读 Global.equipment** —— 后者是缓存，
		# 唯一一次刷新跑在 PlayersData 读档之前，读出来永远是出厂的 1。
		# 理由同 look_back.gd / snack.gd。
		var lv := PlayersData.level("cam_lv")
		# **10.0 不能写 10。** lv 是 int，int / int 在 GDScript 里是**整除**，
		# 1..5 除以 10 全是 0 —— 雪花透明度就永远钉在 0.6，跟等级毫无关系。
		# 现在：1 级 0.5（5 级 0.1，越高级雪花越淡。
		$display_screen/screen_vibe.modulate.a = 0.6 - lv / 10.0
		await get_tree().create_timer(randf_range(3.0, 5.0) * lv).timeout
		if not is_inside_tree():
			return
		vibe.visible = true
		await get_tree().create_timer(randf_range(0.5, 1.0) / lv).timeout
		if not is_inside_tree():
			return
		vibe.visible = false


## 建撕裂层。**代码建不进场景** —— 跟 `_sfx` 一个理由：它是一块盖满画面的
## 纯色矩形，摆进 main.tscn 只会在编辑器里挡住整块屏幕。
##
## 位置见 TEAR_RECT / TEAR_INDEX 两个常量。
func _build_tear() -> void:
	if screen == null:
		return
	# 主画面的透视层已经读过一次 hint_screen_texture。Godot 只会为第一个
	# 读屏 Shader 自动拷贝；这里不补一份的话，撕裂会读到平板出现之前的旧画面。
	#
	# **必须整屏拷，不能只拷 TEAR_RECT。**（2026-09-07 用户报「监控条纹显示有问题」）
	#
	# 撕裂 shader 是按 `SCREEN_UV` 取的 —— 也就是**整块屏幕**的坐标系；
	# 而 TEAR_RECT 换算到屏幕上只有 1280x720 x1.885 ≈ 2413x1357，盖不满
	# 2560x1600。落在这个矩形外面的那一圈，后备缓冲里留的还是"平板升起来之前"
	# 的那一帧 —— 装了透视层之后，那一帧就是**扭过的办公室**。
	# 于是监控画面上下会各串进一条办公室的横带（桌子、纸、值班台那两块屏）。
	#
	# 整屏拷一次的代价：只在平板举起来的时候发生一次，换来的是这条带子彻底消失。
	# 真要省的话得改成让撕裂只在 TEAR_RECT 内部采样并夹住边界，
	# 那是 shader 那边的事，不是这里少拷一点能解决的。
	var tear_copy := BackBufferCopy.new()
	tear_copy.name = "tear_copy"
	tear_copy.copy_mode = BackBufferCopy.COPY_MODE_VIEWPORT
	screen.add_child(tear_copy)
	screen.move_child(tear_copy, mini(TEAR_INDEX, screen.get_child_count() - 1))

	_tear_mat = ShaderMaterial.new()
	_tear_mat.shader = load("res://2d/fx/cam_tear.gdshader")
	_tear = ColorRect.new()
	_tear.name = "tear"
	# **不吃鼠标**：它盖在那 15 个机位按钮的地盘上，STOP 的话一个都点不着。
	_tear.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tear.position = TEAR_RECT.position
	_tear.size = TEAR_RECT.size
	_tear.material = _tear_mat
	screen.add_child(_tear)
	# 紧跟在 tear_copy 后面；再后面才是机位按钮和地图。
	screen.move_child(_tear, mini(TEAR_INDEX + 1, screen.get_child_count() - 1))
	_tear_mat.set_shader_parameter("band_n", 0)


## 接上"切机位"那一下。信号由 `cam_map._apply()` 发（`cam_selected`）——
## **接信号不接按钮**：切台有三条路（点那 15 个按钮、键盘 next_cam/prev_cam、
## 别处直接调 `_apply`），三条都汇到这一个信号上，接按钮会漏掉后两条。
##
## `cam_map._ready()` 里那次初始化 `_apply` 跑在这之前（子节点先 ready），
## 所以开局不会平白撕一下。
func _wire_cam_switch() -> void:
	if screen == null:
		return
	var m := screen.get_node_or_null(^"cam_map")
	if m == null or not m.has_signal(&"cam_selected"):
		push_warning("cam: 找不到 cam_map.cam_selected，切台不会撕裂")
		return
	m.connect(&"cam_selected", Callable(self, "_on_cam_switched"))


## 切了一路机位。理由见 TEAR_SWITCH。
func _on_cam_switched(_n: int) -> void:
	if state != S.UP or _tear_mat == null:
		return                      # 平板没举起来的时候切台（读档、脚本）不该撕
	var lv := maxi(1, PlayersData.level("cam_lv"))
	_tear_left = TEAR_SWITCH / float(lv)
	_tear_step = 0.0                # 立刻摇第一组，不等步长
	_roll_bands()


## 丢行同步。理由和参数见 TEAR_GAP 那段常量。
##
## **等级现场读**（`PlayersData.level`），不读 `Global.equipment` ——
## 后者是缓存，唯一一次刷新跑在读档之前，读出来永远是出厂的 1。
## 理由同 `_snow_flicker` / look_back.gd / snack.gd。
func _tear_step_fn(delta: float) -> void:
	if _tear_mat == null:
		return
	# 只在**翻到位**的时候撕。上翻下翻那 0.3 秒平板整块在动，
	# 屏幕内容还没亮，撕了也看不出是两件事。
	if state != S.UP:
		_tear_off()
		return
	var lv := maxi(1, PlayersData.level("cam_lv"))
	if _tear_left > 0.0:
		_tear_left -= delta
		if _tear_left <= 0.0:
			_tear_off()
			return
		# **一次里要重摇几遍**：一条带子从头到尾停在同一个 y 上读作
		# "画面被裁了一条"，每三十毫秒换一次位置才读作"信号在跳"。
		_tear_step -= delta
		if _tear_step <= 0.0:
			_tear_step = TEAR_STEP
			_roll_bands()
		return
	_tear_next -= delta
	if _tear_next <= 0.0:
		# **频率跟等级挂钩**（用户令）：1 级 2.6~6.4 秒一次，5 级 13~32 秒一次。
		_tear_next = randf_range(TEAR_GAP.x, TEAR_GAP.y) * float(lv)
		_tear_left = randf_range(TEAR_DUR.x, TEAR_DUR.y)
		_tear_step = TEAR_STEP
		_roll_bands()


## 摇一组带子灌给着色器。y 随机、半高随机、**一律往右跳**（用户令 2026-09-06
## 看图之后指定的方向）。
##
## **往右跳 = 从左边取像素 = `shift` 取负。** 这个负号是整段里最容易写错的
## 一处：正负颠倒之后画面照样在撕，只是方向反了 —— 不报错、不崩，
## 而且截图上不并排比对根本看不出来。
func _roll_bands() -> void:
	var n := 1 + (randi() % TEAR_MAX)
	# **整个数组一次性灌进去。** 着色器里的 `uniform vec3 band[3]` 是**一个**
	# 参数，名字就叫 `band`；`set_shader_parameter("band/0", ...)` 这种
	# "名字/下标" 的写法 Godot **不认**，而且**一声不吭**地丢掉 ——
	# 表现是屏幕从来不撕，日志里一个字都没有。踩过一次。
	var arr := PackedVector3Array()
	arr.resize(TEAR_MAX)
	for i in TEAR_MAX:
		if i < n:
			arr[i] = Vector3(
					randf(),                                    # y 随机
					randf_range(TEAR_H.x, TEAR_H.y),            # 半高
					-randf_range(TEAR_SHIFT.x, TEAR_SHIFT.y))   # 负 = 往右跳
		else:
			arr[i] = Vector3(-1.0, 0.0, 0.0)   # 用不上的推到画面外
	_tear_mat.set_shader_parameter("band", arr)
	_tear_mat.set_shader_parameter("band_n", n)


## 把带子全撤掉。**幂等**，随便调。
func _tear_off() -> void:
	if _tear_mat == null or _tear_left <= 0.0 and _tear_step <= 0.0:
		if _tear_mat != null:
			_tear_mat.set_shader_parameter("band_n", 0)
		return
	_tear_left = 0.0
	_tear_step = 0.0
	_tear_mat.set_shader_parameter("band_n", 0)


# ------------------------------------------------------------------ 状态机
func _on_hover(up: bool) -> void:
	
	var b: TextureButton = bar_raise if up else bar_lower
	if not _armed.get(b, false):
		return                       # 还没武装：鼠标从上次翻转结束起就没离开过
	flip(up)


## 翻上去 / 放下来。**状态规矩在这儿，武装规矩在 _on_hover** ——
## 鼠标碰横条走 _on_hover（要先武装），代打 AI（auto_shift.gd）直接叫这个：
## 它没有鼠标，也不该被"鼠标还压在条上"那条挡住。
## 朝后的时候不许翻上来（理由见 _sync_bars）；不在能翻的状态就什么都不做。
func flip(up: bool) -> void:
	if up and state == S.DOWN and Global.player_look:
		_move(S.RAISING, POS_UP, T_RAISE, Tween.TRANS_BACK, Tween.EASE_OUT, S.UP)
	elif not up and state == S.UP:
		_move(S.LOWERING, POS_DOWN, T_LOWER, Tween.TRANS_CUBIC, Tween.EASE_IN, S.DOWN)


func _move(during: S, to_y: float, dur: float, trans: Tween.TransitionType,
		eas: Tween.EaseType, done: S) -> void:
	if _tw and _tw.is_valid():
		_tw.kill()
	_enter(during)
	# 放在 _move 里而不是 _enter 里：_enter 还会被 _ready 的初始化和 tween
	# 结束时各调一次，搁那儿会在开局和每次翻完再响一遍。
	_sfx.stream = S_FLIP
	_sfx.play()
	_tw = create_tween()
	_tw.tween_property(self, "position:y", to_y, dur).set_trans(trans).set_ease(eas)
	_tw.finished.connect(_enter.bind(done))


## 进入某个状态：显示、玩法标志、底边几条横条的可见性与武装，一处全定。
func _enter(s: S) -> void:
	state = s
	visible = s != S.DOWN
	screen.visible = s == S.UP
	Global.power_used.cam_is_use.is_use = (s == S.UP)
	Global.cam_busy = (s == S.RAISING or s == S.LOWERING)

	# 停下来的两个状态把位置钉死，免得 tween 被中途 kill 之后停在半路
	if s == S.DOWN:
		position.y = POS_DOWN
	elif s == S.UP:
		position.y = POS_UP

	_sync_bars()

	# 刚露出来的那条：鼠标已经压在上面就先别武装，等它移开再说
	if s == S.DOWN:
		_arm(bar_raise)
	elif s == S.UP:
		_arm(bar_lower)


## 底边那几条横条谁该露出来。
##
## **除了平板状态，还要看人朝哪边**：面朝后（回头看堆物间）的时候不该还能
## 把平板举起来 —— 举起来了背景还是身后那间屋子，监控画面浮在上面，很怪。
## 转身条本身当然留着，不然转不回来。
##
## 每帧都算而不是只在 _enter 里算：player_look 是 player.gd 那边翻的，
## 翻的那一下平板状态没变，_enter 根本不会被调用。
func _sync_bars() -> void:
	# **只在真变了的时候写。** 这是每帧跑的，无脑赋值等于每帧碰一次
	# Control 的可见性，鼠标悬停状态会被反复打断。
	_show(bar_raise, state == S.DOWN and Global.player_look, true)
	_show(bar_lower, state == S.UP, true)
	_show(bar_turn, state == S.DOWN, false)


func _show(b: TextureButton, want: bool, rearm: bool) -> void:
	if b == null or b.visible == want:
		return
	b.visible = want
	if want and rearm:
		_arm(b)


## 武装一条刚露出来的横条：鼠标已经压在上面就先不认，等它 mouse_exited 再说。
##
## 重新露出来时**必须重算**。条子被藏起来的时候 Godot 会补发一个 mouse_exited
## （把它武装上了），可鼠标其实一动没动；不重算的话，转身回来之后玩家随便
## 挪一下鼠标就会莫名其妙把平板举起来。
func _arm(b: TextureButton) -> void:
	_armed[b] = not b.get_global_rect().has_point(b.get_global_mouse_position())
