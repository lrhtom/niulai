extends Node

var speed := Global.snack_speed
var loc := [
	Vector2(-459.46,229.106),
	Vector2(-348.857,199.168),
	Vector2(-271.933,190.437),
	Vector2(-185.863,179.626),
	Vector2(430.769,264.033),
	Vector2(229.106,185.863),
	]
var HP := 0
# Called when the node enters the scene tree for the first time.
## **每次 await 醒来都要先确认自己还在树上**（2026-09-06 补，跟 cow_father.gd
## 同一套）。协程是被 SceneTreeTimer 唤醒的，而那个定时器归 SceneTree 管、
## 不归这个节点管 —— 节点被摘出场景树之后它照样会响，这时 `get_tree()` 是 null，
## 下一句 `get_tree().create_timer()` 当场报
## "Cannot call method 'create_timer' on a null value"。
## （节点被真正 free 掉那条路 Godot 会自己把协程取消，不会报错；出事的是
## "摘了树但还没 free" 那个窗口。）
##
## 这里三层 `while true` 一层都不会主动退出，所以护栏就是唯一的收尾方式。
func move():
	var last := Time.get_ticks_usec()
	while true:
		await get_tree().create_timer(0.1).timeout
		if not is_inside_tree():
			return
		self.position = loc.pick_random()
		await get_tree().create_timer(randf_range(10,20)).timeout
		if not is_inside_tree():
			return
		var bd=20-speed
		var ct=0
		while true:
			if randi_range(1,20)<=speed and ct>=bd:
				break;
			ct+=1
			await get_tree().create_timer(randf_range(1.0,1.5)/(1+Global.hour/10.0)).timeout
			if not is_inside_tree():
				return
		Global.snack_is_show=true
		HP = randi_range(3,5)
		last = Time.get_ticks_usec()
		while true:
			await get_tree().create_timer(0.01).timeout
			if not is_inside_tree():
				# **走之前把冒头标志放下。** 留着 true 的话，下一夜一进场
				# 左屏 warning 就亮着、身后画着蛇，而新节点的 HP 是 0，
				# 状态对不上（start_night() 也在复位它，这里是第二道）。
				Global.snack_is_show = false
				return
			# **跟 global.gd 的 power_reduce() 用同一把尺子。** 原来这里是
			# 每 tick 固定掉 `1/360`，而 tick 数 = 帧数（0.01 秒的定时器一帧
			# 最多响一次），于是蛇吸电的速度也跟着刷新率变。
			# 换成按真实时间算之后，60 Hz 下的结果跟原来**逐位相同**。
			var now := Time.get_ticks_usec()
			var dt := minf(float(now - last) / 1_000_000.0, 0.25)
			last = now
			Global.power -= dt * Global.DRAIN_TICKS_PER_SEC / 360.0
			if HP<=0:
				break
		Global.snack_is_show=false
## 点一下扣多少血 = **手电筒等级**（1 级 1 点，5 级 5 点）。
## HP 是 randi_range(3,5)，所以满级一下就把蛇赶走，1 级要点 3~5 下。
##
## **等级走 PlayersData.level()，不读 Global.equipment**（理由同
## look_back.gd）。那个字典只是缓存，而且实测是个**永远不会对**
## 的缓存：唤醒它的只有 Global._ready() 里那一发 get_player_equipment()，
## 而那时候 PlayersData 还没读档，灌进去的全是出厂值。
## 存档 torch_lv=5，这里照样按 1 扣 —— 手电筒升级完全白升。
##
## 不在场时扣 0：命中判定那边已经挡过一道，这里是第二道保险 ——
## 不挡的话，蛇还没冒头就把 HP 扣成负数，下一次冒头 while 立刻就破了。
func on_click():
	HP -= PlayersData.level("torch_lv") if Global.snack_is_show else 0


# ============================================================ 摇摆动画
## 贴图不是一张静帧，是 **5x4 的雪碧图**（单格 362x358，20 帧循环摇摆），
## art/script/build_look_back_char.py 渲的，post_look_back.sheet() 拼的。
##
## **这只 glb 里一根骨头都没有**（snake-v3.glb，skins=0），所以摆不出蛇形蠕动。
## 动画是把整只当刚体：绕相机主轴左右倾倒（支点在尾巴那一坨）+ 小幅扭头 +
## 上下起伏，三条正弦都以 2pi*i/20 为自变量，所以**第 20 帧接回第 0 帧**，
## 循环处不跳。20 帧全部裁在同一个矩形里（各帧包围盒的并集），
## 所以播起来只有蛇在动、贴图本身不会抖。
##
## 这四个数必须跟 post_look_back.py 跑完打印出来的那一行一致。
const ANIM_COLS := 5
const ANIM_ROWS := 4
const ANIM_FRAMES := 20
const ANIM_FPS := 10.0

## 播放头，单位是"帧"。用累加时间而不是每个 _process 加一帧 ——
## 后者的播放速度会跟着游戏帧率走，60fps 和 30fps 下快一倍。
var _anim_t := 0.0


# ============================================================ 鼠标点击判定
## 判定用的 alpha 阈值。单格 362x358，实心部分只占约 14% ——
## 拿外接矩形判的话，离它一大截点在空气上也算打中。
## 手电筒的命中判定（**三只共用**，圈的大小跟手电等级走）。
const TORCH := preload("res://code/torch_hit.gd")

## 判定用的 alpha 阈值和圈的大小都在 `code/torch_hit.gd` 里。
## **这里不再留副本** —— 留了就是一份迟早跟真相不同步的数。


## 鼠标点在自己身上才算，然后交给 on_click()。
##
## 用 _unhandled_input 不用 _input：底边那几条横条（tab_raise / tab_lower /
## tab_turn）都是 TextureButton，gui 事件先过它们。走 _input 的话，
## 点"转身"那一下会顺手把 snack 也打一下。
##
## 不用判是不是正回头看：朝前时相机在 y=0，而 snack 挂在 y=2076 的
## background_look_back 底下，屏幕坐标反算回去落在贴图外面，_hit 自然是 false。
## 举着平板时也不用管：player/cam/input_block 那层 Control 把点击全吃了，
## 根本轮不到这里。
##
## 跟手电筒不打架：look_back.gd 是每帧轮询 Input.is_mouse_button_pressed，
## 不吃事件；所以按下这一下**既**点亮手电筒**又**打中 snack，正是想要的。
func _unhandled_input(e: InputEvent) -> void:
	if not Global.snack_is_show:
		return
	var mb := e as InputEventMouseButton
	if mb == null or not mb.pressed or mb.button_index != MOUSE_BUTTON_LEFT:
		return
	if not _hit(mb.position):
		return
	on_click()
	# **不吃这个事件。** 用户令 2026-09-07：「点击后手电筒范围 px 内**都**会有
	# 反应」—— 手电筒照过去是一片光，圈里有几只就该掉几只的血。
	#
	# 原来这儿是 `get_viewport().set_input_as_handled()`，那是个**既有的 bug**：
	# `_unhandled_input` 是按场景树倒序传的（牛妈妈 -> 牛来爸 -> 蛇），
	# 谁先命中谁就把事件吃掉，后面的根本收不到。判定还是"一个点"的时候
	# 几乎碰不上，圈放大到 60 px 之后两只叠在一起是常事。
	#
	# 不吃也没有副作用：main.tscn 里只有这三只在听 `_unhandled_input`，
	# 手电筒是每帧轮询按键状态（look_back.gd）、不走事件。


## 拿到自己这个 Sprite2D。
##
## 这个脚本写的是 extends Node，可它挂在一个 Sprite2D 上
## （main.tscn 里的 background_look_back/snack）。**直接向下转 self 编译不过** ——
## 静态分析里 self 的类型就是 snack.gd 本身，而 snack.gd 不是 Sprite2D 的子类，
## 编译期当场报 "Invalid cast"，整个脚本都加载不了（实测 4.7 就是这么炸的）。
## 先经 get_node_or_null(".") 退回 Node 再向下转就合法；转不动返回 null，下面有兜底。
## （把开头改成 extends Sprite2D 也行，那样这个函数就能删掉。）
func _sprite() -> Sprite2D:
	return get_node_or_null(^".") as Sprite2D


## 屏幕坐标 pos 是不是落在自己**不透明**的那部分像素上。
func _hit(pos: Vector2) -> bool:
	var spr := _sprite()
	return TORCH.hit(spr, pos, ANIM_COLS)


func _ready() -> void:
	# **网格以脚本为准**，场景里那两个值只是给编辑器预览用的 ——
	# 跟 look_back.gd 的贴图/缩放、cam.gd 的门雪碧图一个路子。
	var spr := _sprite()
	if spr != null:
		spr.hframes = ANIM_COLS
		spr.vframes = ANIM_ROWS
		spr.frame = 0
	if speed>0:
		move()


# Called every frame. 'delta' is the elapsed time since the previous frame.
func _process(delta: float) -> void:
	var showing := Global.snack_is_show
	self.visible = showing
	if not showing:
		return
	# **显示期间一直播、循环不停**（2026-08-28 用户令）。
	# 不在这儿重置 _anim_t：下次现身时接着上次的相位继续摆，
	# 每次都从第 0 帧开始反而会看出"它是刚被打开的"。
	_anim_t = fmod(_anim_t + delta * ANIM_FPS, float(ANIM_FRAMES))
	var spr := _sprite()
	if spr != null:
		spr.frame = int(_anim_t)
