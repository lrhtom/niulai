extends Camera2D              # 挂在 Camera2D 上就写 Camera2D，补全更全

const LIMIT_X := 1086.0

## 平移手感（推力曲线 / 速度平滑 / 到头缓冲 / 失焦守门）全作共用一份，
## 见 `code/pan_feel.gd` 的文件头。EDGE / EDGE_FLOOR 那两个数也搬到那边了。
const PanFeel := preload("res://code/pan_feel.gd")
var _feel: RefCounted = PanFeel.new()

## 自定义夜的「优秀员工代打」。开关在 Global.cheat.auto_shift（custom_night.gd
## 进场前写的），开着就在 _ready 里代码建一个节点挂到自己底下，场景里没有它。
## 挂在 player 下面是因为它要碰的东西（平板、手电筒、转身）全是 player 的孩子。
const AutoShift := preload("res://code/auto_shift.gd")
## 代打那一夜这里不是 null。用户令 2026-09-10「鼠标无法交互任何物品」——
## 左右扫视也是鼠标干的事，所以 _process 里推力按"被挡住"算（跟举着平板一样滑停）。
var _ai: Node = null

## 设计基准视口。**LIMIT_X 是按这个尺寸量出来的**。项目开了全屏 +
## `stretch/aspect="expand"`，视口会跟着屏幕比例变形（短边保持基准、长边
## 撑开），所以上限必须跟着收，理由见 `_limit_x()`。
##
## 从 ProjectSettings 读而不是写死 —— 改了项目设置这边自动跟上，
## 也不会跟 `get_viewport_rect()` 那种"当前实际尺寸"搞混。
var _base := Vector2(
		float(ProjectSettings.get_setting("display/window/size/viewport_width", 2560)),
		float(ProjectSettings.get_setting("display/window/size/viewport_height", 1600)))

## 转身条（player 底下的 TextureButton，见 main.tscn）。
## **点一下翻一面**：朝前 <-> 朝后。
##
## 2026-08-28：从悬停改成点击。原来跟平板那两条横条一样是悬停触发，于是需要
## 一套「武装」机制 —— 一次翻转结束时鼠标还压在条子上就先别生效，等它
## mouse_exited 之后才算数，否则鼠标不动也会被立刻再触发一次；而且条子被藏起来
## 时 Godot 会补发一个 mouse_exited，那种"离开"还得单独排掉。
## 改成点击之后这一整套都不需要了：按一下就是一次，多按就是多次，没有状态。
## 条子上的角标文字同步改成 CLICK TO ACTIVATE（见 art/svg/gen_tabbar.py 的 HINT）。
##
## 平板那两条（tab_raise / tab_lower）**仍然是悬停**，cam.gd 里的武装机制照旧。
@onready var _turn: TextureButton = $tab_turn

## 转身那一下的盖板（code/turn_anim.gd）。代码建、不进场景 —— 同 auto_shift。
## **必须排在 perspective_fx 前面**（见 _ready 里那句 move_child）。
const TurnAnim := preload("res://code/turn_anim.gd")
var _turn_fx: ColorRect = null

## ---- 为什么只能左右看，不能抬头低头
##
## **值班室的视角只有横向一个自由度**（用户令 2026-08-30）。
##
## 这一块历史上装过两次东西，两次都拆了，别再装回来：
##   1. **扫视时的上下起伏** —— 一个挂在横向位移上的正弦颠簸。用户说 main 里
##      不要晃，拆了；那套现在只留在 3D 大厅（code/roam.gd 的 BOB / SWAY），
##      那边是真的在走路。
##   2. **跟左右同一套手感的上下扫视**（`_look_y` + `LIMIT_Y = 320`）。
##      同一天用户令取消，连同 LIMIT_Y 一起删。
##
## 现在 `position.y` **只有两个值**：朝前 0 / 朝后 2064。
##
## ## 背景图那 960 的高度别回头改矮
##
## 它是 2026-08-30 为了能上下看才从 720 加到 960 的。上下看虽然没了，
## **那些余量现在担着另一份差**：`stretch/aspect="expand"` 下竖得多的屏幕会把
## 视口撑高（4:3 是 2560x1920）。960 x 2.405 = 2309 接得住；换回 720
## （x2.405 = 1731）的话 4:3 上下各露一大条底色。

## 按当前视口收紧横向平移上限。
##
## **不收的话宽屏会露出全景图外面的底色。** `stretch/aspect="expand"`
## 让视口跟着屏幕比例变形：16:9 时视口撑成 2844x1600（比基准宽 284），
## 推到头右沿就跑到 2508，而全景图半宽只有 2463 —— 露 46 像素。
## 21:9 更狠，露 490。竖着同理：4:3 时视口 2560x1920，上下各露 126。
##
## 收的量 = **视口比基准多出来的一半**。这样任何宽高比下推到头看到的
## 都是同一条边界，跟 16:10 基准完全一致。
##
## 屏幕宽到视口本身比全景图还宽时（32:9 那种）收到 0 也不够 ——
## 那已经不是限位能解决的，图就那么宽。常见的 4:3~21:9 全覆盖。
##
## 竖着没有对应的一半 —— 上下根本不动，背景图自带的 2309 高就傅健式兼容了
## 常见的竖长比例（见上面那段）。
func _limit_x(vs: Vector2) -> float:
	return maxf(0.0, LIMIT_X - maxf(0.0, vs.x - _base.x) * 0.5)


func _ready() -> void:
	self.position = Vector2(0, 0)
	$black_in_out.black_out(1)
	# pressed 是**信号**不是方法，得 .connect(可调用对象)；而且 GDScript
	# 里赋值是**语句**不是表达式，塞不进参数里。
	#     $tab_turn.pressed(Global.player_look = !Global.player_look)
	# 这一行编译就过不去；就算过得去，它也只会在 _ready 里执行一次
	# （开局立刻把人转过去），而不是每次点击时执行。
	_turn.pressed.connect(_on_turn_pressed)
	# 转身盖板。**插到 0 号位**：perspective_fx 是读屏的柱面重投影，排在它前面
	# 画出来的东西才会跟背景走同一道投影，转身开头结尾才接得上实景。
	_turn_fx = ColorRect.new()
	_turn_fx.name = "turn_fx"
	_turn_fx.set_script(TurnAnim)
	add_child(_turn_fx)
	move_child(_turn_fx, 0)
	# 孩子们（cam / touch）这时已经 _ready 过了，AI 一进来就能拿到它们。
	if bool(Global.cheat.get("auto_shift", false)):
		_ai = Node.new()
		_ai.name = "auto_shift"
		_ai.set_script(AutoShift)
		add_child(_ai)


## 应用焦点进出要告诉手感模块（alt-tab 出去了就别再听鼠标的）。
func _notification(what: int) -> void:
	if _feel != null:
		_feel.on_notification(what)


func _process(delta: float) -> void:
	# 判断鼠标在屏幕哪一侧
	var vs := get_viewport().get_visible_rect().size
	var mp := get_viewport().get_mouse_position()
	var px := mp.x / vs.x
	var blocked := Global.cam_blocking() or _ai != null
	if not blocked:
		if px > 1.0 - PanFeel.EDGE:
			Global.state = Global.States.LOOK_RIGHT
		elif px < PanFeel.EDGE:
			Global.state = Global.States.LOOK_LEFT
		else:
			Global.state = Global.States.LOOK_NOTHING

	# 平移。**只有左右**（用户令 2026-08-30 取消上下看），而且**越靠边越快**。
	#
	# 举着平板 / 正在翻 / 跳杀锁着的时候推力给 0：速度会在 T_DEC 内滑停，
	# 不是当帧冻住 —— 平板举起来那 0.38 秒机身已经盖住画面，这点滑停看不见，
	# 但放下来的一瞬不会有"画面被人按住了"那一顿。
	var push: Vector2 = Vector2.ZERO if blocked else _feel.mouse_push(get_viewport())
	push.y = 0.0
	var lim := _limit_x(vs)
	# 纵向 size 给 0 = 那一轴锁死，跟 y 只有两个值那条规矩不冲突
	var p: Vector2 = _feel.step(Vector2(position.x, 0.0), push,
			Vector2(Global.speed, 0.0), Rect2(-lim, 0.0, lim * 2.0, 0.0), delta)
	position.x = p.x

	# 朝前 y=0，朝后 y=2064（background_look_back 停在 2076）。
	# **直接赋值，不再叠任何偏移** —— 上下看已取消。
	position.y = 0.0 if Global.player_look else 2064.0

	# **挪完立刻把画布变换刷进视口。** 不刷的话，这一帧里排在后面的节点
	# （`touch` 那块黑布用 `get_global_mouse_position()` 时、以及任何按
	# `get_canvas_transform()` 投影的东西）读到的还是上一帧的位置 ——
	# look_back.gd 量到的"光斑拖后 ~11px"就是它。理由见 pan_feel.gd 文件头第 5 条。
	force_update_scroll()


# ------------------------------------------------------------------ 转身
## TextureButton 的 pressed 默认是**松手才算**（ACTION_MODE_BUTTON_RELEASE），
## 而且要松在条子上才发。按下去发现按错了、拖出去再松，就不会转 —— 这是想要的。
func _on_turn_pressed() -> void:
	if Global.cam_blocking():
		return                      # 举着平板 / 正在翻 / 跳杀锁着视角 / 正在转身时不许转身
	# 2026-09-12 起中间隔着 0.36 秒的甩头（用户令）：`player_look` 由它在走到一半时翻，
	# 不再在这儿当帧翻。盖板不在（场景被改过？）就退回原来的硬切。
	if _turn_fx != null and is_instance_valid(_turn_fx):
		_turn_fx.call("play", Global.player_look)
	else:
		Global.player_look = not Global.player_look
