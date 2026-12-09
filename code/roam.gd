extends CharacterBody3D

## start.tscn 的漫游玩家 —— 标题屏从「一张静态构图 + 五颗 2D 按钮」
## 改成「站在活动室里走动，菜单是屋里的牌子」（2026-08-29 用户令）。
##
## 这个脚本只管**人怎么动、看着什么**；「看着的东西点下去干什么」在 start.gd。
## 两边靠两个信号接：focus_changed（准星扫到 / 离开一个热点）和
## activated（在热点上按了左键 / E / 空格）。
##
## ## 为什么不用 InputMap
##
## project.godot 里**没有 [input] 段** —— 这个工程从来没自定义过动作，
## 主场景那套也是直接读按键的。为了一个标题屏往里塞 forward/back/left/right
## 四个动作，等于给导出预设和以后的键位设置页多埋一处要同步的地方。
## 这里直接 `Input.is_key_pressed()`，WASD 和方向键都收。
##
## ## 鼠标模式是**跨场景**的全局状态
##
## `Input.mouse_mode` 挂在 DisplayServer 上，`change_scene_to_file()` 不会重置它。
## 捕获着不放就切进 main.tscn 那种屏，鼠标会直接消失
## （主场景的 cam.gd 靠 `get_local_mouse_position()` 拖视角，没有光标等于废了）。
## 所以 `_exit_tree()` 里**无条件放开**，别指望下一屏自己会设。

## 准星扫到的热点变了。参数是那个 Area3D；扫空时是 null。
signal focus_changed(hs: Node3D)
## 在热点上确认了一次。
signal activated(hs: Node3D)
## 空格切了一次「干净视野」。true = 界面回来了，false = 收起来了。
## **谁来藏归 start.gd 管** —— 这里只管按键，它才知道这一屏有哪些界面元素。
signal ui_toggled(shown: bool)

## 走路速度。**比常规 FPS 慢一档**（那些一般 5.0 上下）——
## 这间屋对角线才 13 米，5.0 的速度两秒就撞墙，读作"在飘"不是"在走"。
const SPEED := 2.45
const ACCEL := 14.0          # 起步/换向的跟随速度
const DECEL := 18.0          # 松键的刹车。比 ACCEL 大 —— 想停就停得住
const GRAVITY := 16.0

## 鼠标灵敏度（弧度 / **物理像素**）。**没有做成设置项**：设置页现在只有语言和音量，
## 加一条要连带做滑条 + 存盘 + 两种语言的文案，不在这一轮范围里。
##
## ## 2026-09-08：改读 `screen_relative`，灵敏度不再跟屏幕分辨率走
##
## 以前乘的是 `InputEventMouseMotion.relative`。**那个数被拉伸模式动过手脚**：
## 项目是 canvas_items + expand，视口 2560x1600 铺到 1440x900 的屏上要缩 0.5625，
## 引擎就把 relative 反过来放大 1/0.5625 = 1.78 倍再交给脚本。于是同一份
## SENS 在 1440x900 上转得快、在 4K 上只有它的一半慢 —— 手感看显示器脸色。
## 4.3 起有 `screen_relative`（没缩放过的原始像素位移），换成它就一视同仁。
##
## 常数按 0.0021 / 0.5625 折算 —— 这台机子（1440x900）上手感**一个数都没变**，
## 只是别的分辨率现在跟它一样了。
const SENS := 0.0021 / 0.5625
const PITCH_MAX := deg_to_rad(84.0)

## 准星能够到多远。3.4 米 = 站在过道中间刚好够到两侧桌上的牌子
## （过道到桌排中线约 1.2 米），但够不到房间另一头 —— 不然一进门
## 五块牌子全在射程内，"走过去看"这件事就没了。
const REACH := 3.4

## 射线的碰撞掩码：第 1 层（房间的碰撞盒）+ 第 2 层（热点 Area3D）。
## **两层一起打**是故意的 —— intersect_ray 返回最近的一个，
## 所以隔着桌子/墙够不到后面的牌子。只打第 2 层的话能隔墙点菜单。
const RAY_MASK := 0b11

## 走路时相机的上下微晃。**幅度只有 12 毫米**：再大就晕，
## 但完全没有的话，在这种慢速 + 窄视角下走起来像贴地滑行。
const BOB_AMP := 0.012
const BOB_RATE := 7.5

## 走路的**左右摇摆**（用户令 2026-08-30）。跟上下颠簸共用同一个相位，
## 但**频率减半** —— 真人走路是左脚一下、右脚一下、两次上下颠簸才走完一个
## 左右周期。同频的话头会画出一个斜的 8 字，看着像在打摆子。
##
## 幅度只有 1.8 厘米，外加 0.5 度的侧倾。**侧倾比平移管用得多**：
## 纯平移在第一人称里几乎看不出来（整幅画面一起挪），而画面微微倾一下，
## 脑子会自动读成「身体在换重心」。
const SWAY_AMP := 0.018
const SWAY_ROLL := 0.5

## 走路的脚步声（用户令 2026-08-30）。
##
## **步点跟头部颠簸同一个相位**，不是另起一个计时器：脚落地的"咚"必须
## 跟画面沉下去的那一下对上，差几十毫秒就会读成"音画不同步"。
##
## **一个 _bob 周期两步**，落在 sin 的上下两个极点（0.5π 和 1.5π）。
## 一周期一步是错的 —— BOB_RATE=7.5 时一周期 0.84 秒，满速 2.45 m/s
## 算下来是每秒 1.19 步、**步幅 2.05 米**，听着像在飘。两步就是
## 2.39 步/秒、步幅 1.03 米，落回快走的正常区间（真人 1.8~2.0 步/秒）。
## 两个极点分别对应重心压到左脚 / 右脚，物理上也说得通。
const STEP_PHASES := [PI * 0.5, PI * 1.5]

## 三个变体轮着放，**不许连着放同一个** —— 同一段采样连响两声，
## 耳朵立刻听出这是在循环播放音效，不是有人在走。
const STEPS: Array[AudioStream] = [
	preload("res://audio/sfx/step_concrete_1.ogg"),
	preload("res://audio/sfx/step_concrete_2.ogg"),
	preload("res://audio/sfx/step_concrete_3.ogg"),
]
const STEP_DB := -9.0
## 音高抖动。等高的脚步声听着像节拍器，抖 ±6% 就散开了。
const STEP_PITCH := 0.06
## 慢过这个速度不算在走 —— 贴着墙蹭、以及松键之后那段滑行尾巴，
## 速度还没归零但人已经不迈步了，不挡住的话会在停下瞬间多响一声。
const STEP_MIN_SPEED := 0.35

@onready var head: Node3D = $head
@onready var cam: Camera3D = $head/cam

var _yaw := 0.0
var _pitch := 0.0
var _focus: Node3D = null

## 被上层接管时置 false（帮助浮层打开、正在淡出切场景）。
## 置 false 会顺手放开鼠标、清掉当前热点 —— 不清的话浮层关掉之前
## 准星还亮着一块牌子，看着像浮层背后还能点。
var _active := true

var _bob := 0.0
var _bob_prev := 0.0                 ## 上一帧的相位，用来判有没有迈过步点
var _head_y := 0.0
var _sfx_step: AudioStreamPlayer
var _step_last := -1                 ## 上一次放的是第几个变体

## 外部叠加的抖动幅度（米）。电梯运行时由 elevator.gd 打开。
##
## **抖相机而不是抖车厢**：人站在关着门的车厢里，看不到外面，
## 抖墙抖地都不如抖视点直接 —— 而且抖车厢的话人和车会相对滑动，
## 反而露馅。
var _shake := 0.0

## 2D 界面在不在（空格切）。**只记状态、不影响任何操作** ——
## 用户令 2026-08-29：空格只收 2D 那层（准星 / 提示 / 字标），
## **屋里那六块牌子不收**。所以走路、转视角、准星扫描、点击确认，
## 收起来之后全部照常；只是屏幕上那层浮层没了，看屋子干净些。
var _ui_shown := true


func _ready() -> void:
	# 出场朝向写在 .tscn 的 transform 里（略微偏向电梯那一侧），
	# 这里只是把它读进来当作转视角的起点 —— 不读的话第一次动鼠标
	# 会从 0 开始，画面"啪"地跳一下。
	_yaw = rotation.y
	_pitch = head.rotation.x
	_head_y = head.position.y
	# 脚步声：代码里建播放器，场景里没有。**用非定位的
	# AudioStreamPlayer** —— 玩家自己就是听者，自己的脚步不该有方位感。
	_sfx_step = AudioStreamPlayer.new()
	_sfx_step.name = "sfx_step"
	_sfx_step.volume_db = STEP_DB
	add_child(_sfx_step)
	_bob_prev = _bob
	_set_mouse(true)


## **无条件放开鼠标**（理由见文件头）。这一句不能加 `if _active` 之类的条件：
## 切场景时 start.gd 会先把 _active 置 false，条件写错就永远走不到这里。
func _exit_tree() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


## 交给 start.gd 用：浮层开着 / 正在淡出黑幕时停手。
## 给电梯用：运行中抖一抖。0 = 停。
func set_shake(v: float) -> void:
	_shake = maxf(0.0, v)


## 把人直接放到某处、面朝某个方向（弧度，0 = -Z，跟 Node3D 的 rotation.y 一致）。
##
## **必须同时改 `_yaw`**：这个脚本每帧都用 `_yaw` 去写 `rotation.y`
## （见 _unhandled_input / _process），只改 rotation 的话下一帧就被 _yaw 覆盖回去了 ——
## 表现是"人瞬间转回原来的朝向"，看着像转身逻辑坏了。
##
## `velocity` 一并清零：带着上一处的速度落地会往前滑一小段。
func place(pos: Vector3, yaw: float) -> void:
	global_position = pos
	_yaw = wrapf(yaw, -PI, PI)
	rotation.y = _yaw
	velocity = Vector3.ZERO


func set_active(v: bool) -> void:
	if _active == v:
		return
	_active = v
	_set_mouse(v)
	if not v:
		velocity.x = 0.0
		velocity.z = 0.0
		_set_focus(null)


func _set_mouse(capture: bool) -> void:
	Input.mouse_mode = (Input.MOUSE_MODE_CAPTURED if capture
			else Input.MOUSE_MODE_VISIBLE)


## 转视角走 **`_input()` 而不是 `_unhandled_input()`**。
##
## 黑幕（black_in_out.gd）淡的时候会铺一层 MOUSE_FILTER_STOP 的 Control
## 把鼠标全吃掉 —— 那是为了防止淡出的三秒里再点一次菜单。但它连鼠标**移动**
## 一起吃，写在 _unhandled_input 里的话，进场那三秒淡出期间转不了视角，
## 表现是"刚进来卡住了"。移动放 _input（GUI 之前），点击放 _unhandled_input
## （GUI 之后，黑幕挡得住），两件事各归各。
func _input(e: InputEvent) -> void:
	if not _active or Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		return
	var mm := e as InputEventMouseMotion
	if mm == null:
		return
	# **screen_relative 不是 relative**：后者被拉伸模式按分辨率放大过，见 SENS 那段
	_yaw = wrapf(_yaw - mm.screen_relative.x * SENS, -PI, PI)
	_pitch = clampf(_pitch - mm.screen_relative.y * SENS, -PITCH_MAX, PITCH_MAX)
	rotation.y = _yaw
	head.rotation.x = _pitch
	get_viewport().set_input_as_handled()


func _unhandled_input(e: InputEvent) -> void:
	if e.is_action_pressed(&"ui_cancel"):
		# ESC = 放开鼠标去点别的窗口；再点一下画面收回来。
		# **不做成"ESC 退出游戏"**：这一屏的退出在后墙那块牌子上，
		# 两个出口会让人以为按错了。
		_set_mouse(Input.mouse_mode != Input.MOUSE_MODE_CAPTURED)
		if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
			_set_focus(null)
		get_viewport().set_input_as_handled()
		return
	if not _active:
		return

	# 空格 = 收起 / 放回所有界面。**放在 _active 判断之后**：
	# 帮助浮层开着的时候按空格不该把浮层背后的东西藏掉。
	var kk := e as InputEventKey
	if kk != null and kk.pressed and not kk.echo and kk.keycode == KEY_SPACE:
		_ui_shown = not _ui_shown
		ui_toggled.emit(_ui_shown)
		get_viewport().set_input_as_handled()
		return

	var mb := e as InputEventMouseButton
	var click := mb != null and mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT
	var key := kk != null and kk.pressed and not kk.echo and (
			kk.keycode == KEY_E or kk.keycode == KEY_ENTER
			or kk.keycode == KEY_KP_ENTER)
	if not (click or key):
		return
	if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		# 放开鼠标之后第一下点击**只用来收回准星**，不触发热点 ——
		# 否则玩家点回窗口的那一下会顺手把菜单点了。
		_set_mouse(true)
	elif _focus != null:
		activated.emit(_focus)
	get_viewport().set_input_as_handled()


func _physics_process(dt: float) -> void:
	# 地面在 y=0，头顶有天花板盒 —— 重力只是为了贴地，不会真的掉下去。
	velocity.y = 0.0 if is_on_floor() else velocity.y - GRAVITY * dt

	var wish := Vector3.ZERO
	if _active and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP):
			wish.z -= 1.0
		if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN):
			wish.z += 1.0
		if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT):
			wish.x -= 1.0
		if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT):
			wish.x += 1.0

	# **只按 yaw 转，不按 head 的 pitch**：抬头往上看的时候按 W
	# 不该往天上飞。所以用 self 的 basis（只有 yaw），不用 cam 的。
	var dir := (transform.basis * wish).normalized() if wish != Vector3.ZERO else Vector3.ZERO
	var flat := Vector2(velocity.x, velocity.z)
	var goal := Vector2(dir.x, dir.z) * SPEED
	flat = flat.move_toward(goal, (ACCEL if dir != Vector3.ZERO else DECEL) * dt * SPEED)
	velocity.x = flat.x
	velocity.z = flat.y
	move_and_slide()

	# 走路微晃。用**实际水平速度**驱动而不是"有没有按键" ——
	# 撞在墙上按着 W 不动的时候，速度是 0，头就不会白晃。
	var spd := Vector2(velocity.x, velocity.z).length()
	_bob = wrapf(_bob + dt * BOB_RATE * spd / SPEED, 0.0, TAU)
	var amp := BOB_AMP * clampf(spd / SPEED, 0.0, 1.0)
	head.position.y = _head_y + sin(_bob) * amp
	# 迈过步点就响一声。**必须判"跨过"而不是"约等于"**：_bob 每帧走多少
	# 跟帧率和速度都有关，用 abs(_bob - STEP_PHASE) < eps 的话，
	# 帧率低时会整个跨过去一声不响，帧率高时又会连响好几声。
	if is_on_floor() and spd > STEP_MIN_SPEED:
		for ph in STEP_PHASES:
			if _crossed(_bob_prev, _bob, ph):
				_play_step()
				break            # 一帧最多一声，帧率再低也不叠两下
	_bob_prev = _bob
	# 左右摇摆：半频，跟上下颠簸差 90 度相位 —— 颠到最低点那一下
	# 正好是重心切到一侧的时候。
	var k := clampf(spd / SPEED, 0.0, 1.0)
	var sway := sin(_bob * 0.5) * k
	head.position.x = sway * SWAY_AMP
	# 侧倾**反着来**：身体往左压，视线跟着往左倒才对；同号看着像在甩头。
	head.rotation.z = deg_to_rad(-SWAY_ROLL) * sway
	if _shake > 0.0:
		# 电梯抖动**叠在摇摆上面**而不是覆盖掉 —— 在电梯里也可能一边走一边抖。
		head.position.x += randf_range(-_shake, _shake)
		head.position.y += randf_range(-_shake, _shake)

	_scan()


## 相位 prev -> now 这一步有没有跨过 mark。_bob 是 wrapf 到 [0, TAU) 的，
## 所以"绕回 0"那一帧 now < prev，得单独判，否则每圈会漏掉一步。
func _crossed(prev: float, now: float, mark: float) -> bool:
	if now >= prev:
		return prev < mark and now >= mark
	return prev < mark or now >= mark


func _play_step() -> void:
	# 从**除了上一个之外**的变体里等概率挑一个。
	# 先 randi()%3 再"撞了就换下一个"是有偏的 —— 那样 (last+1) 会被挑中两倍。
	var i := randi() % STEPS.size() if _step_last < 0 			else randi() % (STEPS.size() - 1)
	if _step_last >= 0 and i >= _step_last:
		i += 1
	_step_last = i
	_sfx_step.stream = STEPS[i]
	_sfx_step.pitch_scale = randf_range(1.0 - STEP_PITCH, 1.0 + STEP_PITCH)
	_sfx_step.play()


## 从准星射一条线出去，找最近的那个热点。
func _scan() -> void:
	if not _active or Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		return
	var from := cam.global_position
	var to := from - cam.global_basis.z * REACH
	var q := PhysicsRayQueryParameters3D.create(from, to, RAY_MASK, [get_rid()])
	# 热点是 Area3D，默认的射线查询**不看 Area** —— 不开这一项永远扫不到。
	q.collide_with_areas = true
	q.collide_with_bodies = true
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	var got: Node3D = null
	if not hit.is_empty():
		# 打到墙 / 桌子（StaticBody3D）时 collider 不是 Area3D，
		# 于是 got 保持 null —— 这正是"隔着桌子够不到"要的结果。
		got = hit["collider"] as Area3D
	_set_focus(got)


func _set_focus(hs: Node3D) -> void:
	if hs == _focus:
		return
	_focus = hs
	focus_changed.emit(hs)
