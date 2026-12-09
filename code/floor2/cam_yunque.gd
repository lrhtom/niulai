extends Sprite2D

## 挂在 fix_room.tscn 的 `bg/cam_yunque` 上 ——
## 维修室那台**云雀**监控平板：从左往右滑进来 / 滑出去（用户令 2026-09-01）
##
## ## 跟前两台是同一套逻辑，只是方向不同
##
##   值班室平板 code/cam.gd     悬停两条横条，从**下面**翻上来
##   牛来手机   code/phone.gd   按空格，从**左边**滑进来（竖着）
##   这一台                     悬停两条竖条，从**左边**滑进来（横着）
##
## 状态机、音效、"翻到位才亮屏"、那套「武装」防抽搐，全部照抄 cam.gd ——
## 三台设备的手感该是一样的。
##
## ── 状态机 ────────────────────────────────────────────────────────────
##   OUT        停在屏幕左边外头（x = _pos_out），整个节点隐藏，开条露出
##   SLIDE_IN   往右滑进来。节点可见（看得见机身滑进来），但 display_screen
##              还没亮 —— 「滑到位之后才显示监控」，跟平板一个规矩
##   IN         到位。display_screen 亮，关条露出
##   SLIDE_OUT  往左滑出去。一开始就把 display_screen 灭掉
##
## ## 为什么要「武装」
##
## **悬停触发才需要防抽搐**：一次滑动结束时，如果鼠标正压在刚露出来的那条上，
## 不等它 mouse_exited 就认的话，鼠标一动不动也会被立刻再触发一次，
## 平板会疯狂进出。手机那台改成按键之后就不需要这一套了（按键是离散事件），
## 这台是悬停，所以得留着。
##
## 而且条子重新露出来时**必须重算武装状态**：条子被藏起来时 Godot 会补发一个
## mouse_exited（把它武装上了），可鼠标其实一动没动。
##
## ## 这一整套挂在 `bg` 底下，不是挂在相机底下（用户令 2026-09-01）
##
## 值班室那三条横条挂在 `player`（相机）底下 = 钉在屏幕上；**这一台不一样**，
## 平板和两条按钮都挂在背景 `bg` 底下 = 钉在**屋子**里。这是有意的：
##
##   · 开条在 bg 局部 x=-1014，只有相机推到最左（-752 附近）才进得了画面 ——
##     也就是"得走到那面墙跟前才够得着这台平板"。它是屋里的一个热点，
##     不是屏幕上的 UI。
##   · 举起来之后视角就锁死了（`blocks_look`），所以背景不会再平移，
##     平板不会因此跑位。
##
## 连带的一个后果：**收起位置得每次现算**（见 `_out_x()`）——
## "屏幕左沿"在 bg 的局部坐标里是随相机变的，不像挂在相机底下那样是个常数。
##
## ## 两条按钮重叠在同一个点上
##
## 用户把开条和关条摆在完全相同的位置（都是 -1014..-1006 x 0..8）。
## 这不是失误，是**一个热点管开也管关**：一次只露一条（见 `_enter`），
## 所以那个点当下是"举起"还是"收起"由状态决定。
##
## 关条被机身盖住也照样能悬停 —— 机身是 Sprite2D（不吃鼠标），
## 屏幕上那些 Label 的 mouse_filter 默认是 IGNORE。所以这儿**不需要**
## cam.gd / phone.gd 那种 input_block 层。
##
## ## 举着的时候不许转头
##
## `blocks_look()` 返回 true，`floor2_player` 每帧问一次（用户令 2026-09-01）。
## 平板是钉在相机上的，背景一动就成了"平板浮在会漂的画上"。
##
## ## 位置是**读**场景的，不是写死的
##
## `_pos_in` 直接取节点在编辑器里被摆到的 x —— 那个数是用眼睛定的，
## 属于作品内容，脚本没资格覆盖（同 memory/dont-fix-user-placed-transforms，
## 也同 phone.gd）。收起位置反过来是**算**的（`_out_x()`）：往左退到整机
## 完全出画，写死的话换一张更宽的贴图就会露出一条边，而且只在某些分辨率下露。

enum S { OUT, SLIDE_IN, IN, SLIDE_OUT }

## 完全退出画面之后再多留一点余量。
const MARGIN := 60.0
const T_IN := 0.40          ## 滑进来
const T_OUT := 0.32         ## 滑出去，稍快 —— 收起来的动作不该让人等

## 翻转音效：**跟值班室平板、牛来手机共用同一个文件**。
## 三台设备手感一致不是偷懒，是想让玩家觉得「举起东西看」在这个游戏里
## 就是这一个动作。
const S_FLIP := preload("res://audio/sfx/cam_up_down.ogg")

## 屏幕效果那一层。跟狼维修台那块监控用**同一个**着色器和同一套默认值 ——
## 「屏幕」在这个作品里该是同一种东西（理由见 2d/fx/screen_crt.gdshader）。
const CRT := preload("res://code/screen_crt.gd")

## 玻璃在 `display_screen` 局部坐标里的矩形。**是量出来的**：
## 机身贴图 2d/f2/tablet.png 是 1480x820、居中摆（局部原点在正中），
## 沿中心行/列扫亮度跳变，玻璃内沿在 x 106..1376、y 50..766；
## 减掉半张图 (740, 410) 就是下面这个数。
## `display_screen` 自己没有缩放，所以不用再乘什么。
const CRT_RECT := Rect2(-634.0, -360.0, 1270.0, 716.0)

var state: S = S.OUT
var _pos_in := 0.0
var _sfx: AudioStreamPlayer      ## 代码建的，场景里没有
var _tw: Tween
var _armed := {}                 ## Button -> 是否已武装

@onready var screen: Node2D = $display_screen
## 两条悬停条。**是兄弟节点**（都挂在相机底下），所以跟着屏幕走、不跟着背景漂。
@onready var bar_in: BaseButton = get_parent().get_node_or_null(^"cam_open_button")
@onready var bar_out: BaseButton = get_parent().get_node_or_null(^"cam_close_button")


func _ready() -> void:
	_pos_in = position.x                     # 编辑器里摆的那个位置就是「到位」
	if _out_x() >= _pos_in:
		# 机身比屏幕还宽之类的怪情况：退出去的位置反而在里面，滑了等于没滑
		push_warning("cam_yunque: 算出来的收起位置 %.0f 不在举起位置 %.0f 左边，滑动会看不出来"
				% [_out_x(), _pos_in])

	for b: BaseButton in [bar_in, bar_out]:
		if b == null:
			push_warning("cam_yunque: 相机底下缺 cam_open_button / cam_close_button，那一半悬停条不生效")
			continue
		_armed[b] = true
		b.mouse_exited.connect(func() -> void: _armed[b] = true)
	if bar_in:
		bar_in.mouse_entered.connect(_on_hover.bind(true))
	if bar_out:
		bar_out.mouse_entered.connect(_on_hover.bind(false))

	# 播放器代码建、不进场景 —— 同 cam.gd / phone.gd 的理由：场景是手摆的，
	# 能不碰就不碰。普通 AudioStreamPlayer 就够：滑进和滑出在状态机上互斥，
	# 本来不会重叠；万一中途反向，play() 把上一声掐掉正是想要的。
	_sfx = AudioStreamPlayer.new()
	_sfx.name = "sfx"
	add_child(_sfx)

	CRT.attach(screen, CRT_RECT)

	_enter(S.OUT)
	print("[cam_yunque] 悬停滑动  举起 x=%.0f  收起 x=%.0f（屏宽 %.0f，机身 %.0f，挂在 %s 底下）"
			% [_pos_in, _out_x(), _screen_half_x() * 2.0,
			   texture.get_width() * absf(scale.x), get_parent().name])


# ------------------------------------------------------------------ 状态机
func _on_hover(want_in: bool) -> void:
	var b: BaseButton = bar_in if want_in else bar_out
	if b == null or not _armed.get(b, false):
		return                       # 还没武装：鼠标从上次滑动结束起就没离开过
	if want_in and state == S.OUT:
		_move(S.SLIDE_IN, _pos_in, T_IN, Tween.TRANS_BACK, Tween.EASE_OUT, S.IN)
	elif not want_in and state == S.IN:
		_move(S.SLIDE_OUT, _out_x(), T_OUT, Tween.TRANS_CUBIC, Tween.EASE_IN,
				S.OUT)


func _move(during: S, to_x: float, dur: float, trans: Tween.TransitionType,
		eas: Tween.EaseType, done: S) -> void:
	if _tw and _tw.is_valid():
		_tw.kill()
	_enter(during)
	# 放在 _move 里而不是 _enter 里：_enter 还会被 _ready 的初始化和 tween
	# 结束时各调一次，搁那儿会在开局和每次滑完再响一遍。
	_sfx.stream = S_FLIP
	_sfx.play()
	_tw = create_tween()
	_tw.tween_property(self, "position:x", to_x, dur).set_trans(trans).set_ease(eas)
	_tw.finished.connect(_enter.bind(done))


## 进入某个状态：显示、屏幕亮不亮、两条条子的可见性与武装，一处全定。
func _enter(s: S) -> void:
	state = s
	visible = s != S.OUT
	if screen:
		screen.visible = s == S.IN

	# 停下来的两个状态把位置钉死，免得 tween 被中途 kill 之后停在半路
	if s == S.OUT:
		position.x = _out_x()
	elif s == S.IN:
		position.x = _pos_in

	# 开条只在收着时露出、关条只在举着时露出。**滑动中两条都收起来** ——
	# 滑到一半鼠标扫过某条又触发一次，会打断这一次滑动。
	_show(bar_in, s == S.OUT)
	_show(bar_out, s == S.IN)


func _show(b: BaseButton, want: bool) -> void:
	if b == null or b.visible == want:
		return
	b.visible = want
	if want:
		_arm(b)


## 武装一条刚露出来的条子：鼠标已经压在上面就先不认，等它 mouse_exited 再说。
## 理由见文件头。
func _arm(b: BaseButton) -> void:
	_armed[b] = not b.get_global_rect().has_point(b.get_global_mouse_position())


# ------------------------------------------------------------------ 给别人读
## 举着（或者正在滑）的时候锁住转头。`floor2_player._blocked()` 每帧问一次。
func blocks_look() -> bool:
	return state != S.OUT


## 平板是不是正占着屏幕。跟 `blocks_look()` 现在是同一件事，分成两个名字是因为
## 一个是给相机看的（能不能转头），一个是给玩法看的（耗不耗电、玩偶动不动）——
## 以后两者会分岔，比如"滑动中不锁视角但也不算在用"。
func is_busy() -> bool:
	return state != S.OUT


## 收起时停在哪（本节点的父坐标系）。**每次现算，不缓存**。
##
## 这台挂在 `bg` 底下，而 bg 是跟着相机平移的 —— 所以"屏幕左沿"在 bg 的局部
## 坐标里不是个常数，相机往右走一点它就跟着变。缓存下来的话，玩家换个位置
## 再收平板，机身会停在画面里露出一条边（而且只在某些站位下露，最难查）。
##
## 算法：屏幕左沿的世界坐标 -> 换到父坐标系 -> 再往左退整个机身的一半 + 余量。
##
## **相机缩放当成 1**：这屋的 `fix_room_player` 没缩放。真要支持缩放的话，
## 半宽要除以 zoom.x。
func _out_x() -> float:
	var half_body: float = texture.get_width() * absf(scale.x) * 0.5
	var cam := get_viewport().get_camera_2d() if get_viewport() else null
	var world_left: float = (cam.global_position.x if cam else 0.0) - _screen_half_x()
	var p := get_parent() as Node2D
	var local_left: float = p.to_local(Vector2(world_left, 0.0)).x if p else world_left
	return local_left - half_body - MARGIN


## 基准视口的半宽。**不能用 get_viewport_rect()** —— 那在 headless 下永远返回
## 64x64（见 memory/godot-verify-loop），算出来的收起位置会在屏幕里头。
## 走 ProjectSettings，跟 phone.gd / floor2_player.gd 一个路子。
func _screen_half_x() -> float:
	return float(ProjectSettings.get_setting(
			"display/window/size/viewport_width", 2560)) * 0.5
