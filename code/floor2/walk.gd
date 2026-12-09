extends Node2D

## 挂在 floor2.tscn 的根上 —— 点箭头走到隔壁屋（用户令 2026-08-31）
##
## 一次移动 = **淡出黑 -> 换屋 -> 淡入**，全程有脚步声、相机轻微摇晃、画面往前推。
##
## ## 为什么要黑一下，不直接换图
##
## 换屋就是把 `bg.texture` 换成另一张全景。直接换等于**瞬移** —— 上一帧还在
## 走廊，下一帧人已经在办公室里了，读作画面出错，不读作"我走过去了"。
## 黑那一下不是装饰，它是"这段时间里我在走路"的唯一表达。
##
## 所以黑幕、脚步、晃动三样必须**同一段时间**：
##
##     0.00              0.32        0.46              0.84
##     |---- 淡出 ------->|-- 全黑 -->|---- 淡入 ------->|
##     |<--------------- 晃 + 脚步声 + 推镜 -------------->|
##     zoom 1 --------> 1.10 ------------------------> 1
##     ^ 锁输入                            解锁 ^
##
## 全黑那一小段（HOLD）不是等，是**给换图留时间** —— 2880x960 的全景
## `load()` 有可能卡一两帧，卡在全黑里看不出来，卡在半黑里就是一顿。
##
## ## 推镜：只往里推，**绝不往外拉**
##
## 淡出时 zoom 1 -> 1.10（画面变大 = 往门口走过去），淡入时再收回 1
## （走到了、站定）。加速进、减速出，读起来就是"迈步 - 到位"。
##
## **zoom 不许低于 1**。相机的限位（floor2_player._recalc）是按 zoom=1 的
## 视口算的：低于 1 视野变大，转到头时会直接看到全景图外面的空白，
## 而且只在贴边的时候露 —— 平时测不出来。
##
## ## 脚步和晃动是同一个相位
##
## 抄 roam.gd 的规矩：脚落地的"咚"必须跟画面沉下去那一下对上，差几十毫秒
## 就读成音画不同步。所以这里只有**一个** `_phase`，晃动直接取它的 sin，
## 脚步在 sin 的上下两个极点（0.5π / 1.5π）触发 —— 一个周期两步，
## 对应重心压到左脚 / 右脚。
##
## ## 谁管什么
##
##   · 这个脚本      点了之后干什么：过场、换 bg、改房号、切场景
##   · player_marker 那张表（房号 -> 位置/朝向/画面/门）+ 箭头组的显隐和文案
##   · room_gate     进不进得去（权限）、进去之后问不问一句（弹框）
##   · floor2_player 转头和限位
##
## ## 两条门规矩（用户令 2026-09-01）
##
## 规矩本身写在**表**里（`need_rank` / `ask`），判和画在 **room_gate.gd**，
## 这个脚本只在点箭头那一下去问它：
##
##   `need_rank`  进不去就 `deny()`，一步都不走。经理室就是这条：
##                不是经理，箭头是红的，点了只出一行红字。
##   `ask`        当场弹框，**人不动**。答"是"淡黑到全黑、换场景；
##                答"否"就留在原地。维修室就是这条 -> fix_room.tscn。
##
## **两条都在走之前判**（用户令："点击后是先弹出提示，不要进去"）。
##
## 维修室因此不是"走过去的一间全景屋"，而是一道**通往另一个场景的门** ——
## 跟点电梯是同一类动作，区别只是电梯回 start.tscn、这扇门去 fix_room.tscn。
## 表里 7 号那一行（全景 fix.png、两扇门）留着没删：以后要是想让玩家先站进
## 维修室看一眼再决定，把 `ask` 从这条路挪回 `_go` 的收尾就行。
##
## 房号一改（`f2_player` 的 `players_location`），player_marker 下一帧就会
## 自己跟上：地图上的点挪过去、箭头换成新屋那一组。这边不用管它。

## 过场三段的时长（秒）。
## 进这一层时从黑里淡出来用多久（用户令 2026-09-02）。
## 比下面换房间那套慢 —— 见 `_fade_in_on_enter()`。
const ROOM_ANIM := preload("res://code/room_anim.gd")
const ENTER_FADE := 0.55

const FADE_OUT := 0.32
const HOLD := 0.14
const FADE_IN := 0.38

## 走路的相位速度（弧度/秒）。一个周期两步，所以每步 π/RATE = 0.28 秒，
## 合 3.6 步/秒 —— 比 roam.gd 那边（2.4 步/秒）快一档，因为这是"快步走过去"
## 不是"闲逛"，而且全程只有 0.84 秒，慢了只响得下两声。
const WALK_RATE := 11.2
## 脚步落在 sin 的上下极点。跟 roam.gd 的 STEP_PHASES 同一个道理。
const STEP_PHASES := [PI * 0.5, PI * 1.5]

## 相机晃动的幅度（屏幕像素）。**很小**：画面横向 2560 px 看 160 度，
## 也就是 16 px/度 —— 8 px 只有半度。再大就不是"走路"是"被撞"。
##
## 纵向比横向大：真人走路头是上下颠的，左右只是换重心带出来的一点摆。
const SHAKE_Y := 8.0
const SHAKE_X := 5.0
## 画面往前推到多少。**只能 >= 1**，理由见文件头。
## 1.10 是"走了一步"的量级：再大读作被拽进去，再小看不出来。
const ZOOM_IN := 1.10

## 起手和收尾的包络（秒）。**不能没有**：直接给满幅，第一帧画面会"啪"地跳一下，
## 读作卡顿。收尾留得比起手长，停下来要比迈步柔和。
const ENV_IN := 0.08
const ENV_OUT := 0.14

## 脚步声。三个变体轮着放，**不许连着放同一个** —— 同一段采样连响两声，
## 耳朵立刻听出这是在循环播放音效，不是有人在走。同 roam.gd。
const STEPS: Array[AudioStream] = [
	preload("res://audio/sfx/step_concrete_1.ogg"),
	preload("res://audio/sfx/step_concrete_2.ogg"),
	preload("res://audio/sfx/step_concrete_3.ogg"),
]
const STEP_DB := -7.0

## 电梯开门声。**跟电梯自己用的是同一个文件**（elevator.gd 的 S_DOOR）——
## 两边听起来必须是同一扇门，不然"走进电梯"这件事会断成两半。
##
## 只在去电梯那一次响：门先拉开，然后画面淡黑、人走进去。
## 时机跟电梯那边反过来（那边是先按开门、再淡黑出去），但听感一致。
const S_ELE_DOOR := preload("res://audio/sfx/elevator_door_open.mp3")
## 音高抖动。等高的脚步声听着像节拍器，抖 ±6% 就散开了。
const STEP_PITCH := 0.06

## `go_next` 里用 -1 表示电梯（它不在 self_location 里）。点它就是离开这一层。
const ELE_DEST := -1
const START_SCENE := "res://start.tscn"
## 这一层在电梯里的代号（`elevator.CODES`）。走回电梯之后显示屏停在这一层。
const THIS_FLOOR := "2F"

## 进一间新屋时朝哪儿。
##
## **0 = 全景图的正中**。不是随便挑的：每张全景的朝向都是
## `render_f2_eye.best_heading` 挑的，专门让**接缝落在没有门的那面墙**上 ——
## 也就是说图正中（yaw 0）背对接缝，正对这间屋门最多的方向。进屋就看见出口，
## 正合适。
##
## 另一种做法是"面朝刚走进来的那扇门"，好处是知道来路，坏处是每次进屋
## 都背对着房间。真要改，`go_next` 里反查一下回程箭头的 yaw 就行。
const ENTER_YAW := 0.0

@onready var bg: Sprite2D = $bg
## 屋里会亮的东西动起来（用户令 2026-09-12「全加」）。通用件 code/room_anim.gd
var _anim: Node2D
@onready var cam: Camera2D = $f2_player
@onready var phone: Node = $f2_player/phone
@onready var marker: Node = $f2_player/phone/map/players_location
@onready var groups: Node = $bg/arrow_group
## 门禁 + 弹框。**可能没有** —— 别的楼层复用这套场景结构时不一定摆了它，
## 那时候一切照旧：所有门都能进，进屋也不问。
@onready var gate: Node = $f2_player/gate

## 鼠标现在压在哪个箭头上 -> 那间屋在手机地图上印的**编号**（"03" 之类），
## 没压着就是空串。手机上那张平面图靠它决定亮哪一格
## （用户令 2026-09-05：「鼠标碰到前进什么地方的按钮后 地图会有方格亮起
## 代表通向位置」「整个项目里面涉及这种点击式移动并且有地图的
## 全部带上这个功能」）。
##
## **报编号不报房号**：手机地图那边认的是 doors.json 里的房间（带 `code`），
## 而这一层的箭头认的是 `player_marker.self_location` 的房号 —— 两套编号
## 不是一回事（电梯就不在后者里）。`_dest_code()` 是现成的桥。
var _hover_code := ""

var _busy := false
## 弹框开着。**跟 `_busy` 分开记**：`_busy` 是"正在走"，会被 `_stop_walk()`
## 一把清掉，而框是走完才弹的。合成一个的话，弹框那一刻 `_busy` 刚被清成 false，
## 待机的 8 字会重新开始飘，画面在玩家读字的时候晃 —— 很难看。
var _modal := false
var _fade: ColorRect
var _sfx: AudioStreamPlayer          ## 脚步
var _sfx_door: AudioStreamPlayer     ## 电梯门，**跟脚步分开**：两者是叠着响的，
                                     ## 共用一个播放器的话开门声会被第一步踩掉
var _step_last := -1
var _phase := 0.0            ## 走路相位；<0 表示没在走
var _phase_prev := 0.0
var _walk_t := 0.0           ## 这次走了多久，算包络用
var _walk_total := 0.0


func _ready() -> void:
	# 动态图层：挂在 bg 底下（坐标 = 全景图上的像素减半幅，同 home_anim）
	_anim = ROOM_ANIM.new()
	if _anim.call(&"load_fx", "f2"):
		bg.add_child(_anim)
		# **开局这一下也要同步**：`_enter_from_global()` 只在从别处走进来时才改 bg，
		# 直接开这个场景（或者探针实例化）的话谁也没叫过 show_room，
		# 于是第一间屋是死的 —— 而第一间屋恰恰是玩家看到的第一眼
		if bg.texture != null:
			_sync_anim(bg.texture.resource_path)
	else:
		_anim = null
	_build_fade()
	_sfx = AudioStreamPlayer.new()
	_sfx.name = "sfx_step"
	_sfx.volume_db = STEP_DB
	add_child(_sfx)
	_sfx_door = AudioStreamPlayer.new()
	_sfx_door.name = "sfx_door"
	_sfx_door.stream = S_ELE_DOOR
	add_child(_sfx_door)
	_wire()
	_enter_from_global()
	set_process(false)
	_fade_in_on_enter()


## 开场从黑里淡出来（用户令 2026-09-02）。
##
## **复用换房间那块 `_fade`，不另挂一层** —— 它已经在相机底下、已经比视口大
## 一圈、已经是最后一个子节点（画在最上面），条件全齐。
## （所以这一屏没用 code/scene_fade.gd，那个是给身上没有黑幕的场景准备的。）
##
## 放在 `_enter_from_global()` **后面**：那个函数会把人挪到指定的屋、
## 换掉全景图、复位视角。先淡开的话，玩家会看见画面在眼前跳一下才定住。
##
## 用 ENTER_FADE（0.55）不用换房间那套的 FADE_IN（0.38）：换房是"眨个眼"，
## 进楼层是"到了"，慢一点才像一回事。
func _fade_in_on_enter() -> void:
	if _fade == null:
		return
	_fade.color = Color(0, 0, 0, 1)
	# 淡的这半秒里把鼠标吃掉：画面还黑着，点中了箭头纯属意外。
	# 淡完必须放回 IGNORE —— 常驻 STOP 的话手机那两条竖条和所有箭头
	# 就永远点不着了（见 _build_fade 里那段）。
	_fade.mouse_filter = Control.MOUSE_FILTER_STOP
	var tw := create_tween()
	tw.tween_property(_fade, "color:a", 0.0, ENTER_FADE).set_trans(Tween.TRANS_SINE)
	await tw.finished
	if not is_instance_valid(_fade):
		return
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE


## 从别的场景回到这一层时，**直接站到指定的那间屋**（用户令 2026-09-01：
## 兼职结算完回走廊东）。`Global.f2_entry` < 0 就是"照常开场"，什么都不做。
##
## 做的三件事跟 `_go()` 换屋那三件完全一样（换画面 / 改房号 / 视角复位），
## 只是不用淡黑 —— 场景是刚加载出来的，屏幕本来就是新的。
##
## **读完立刻置回 -1**：不清的话，以后任何一次正常进 2F 都会被扔到
## 上一次结算时的那间屋，而那时候谁都想不到是几十分钟前留下的
## （同 Global.board_from 的规矩）。
func _enter_from_global() -> void:
	var dest: int = Global.f2_entry
	Global.f2_entry = -1
	if dest < 0:
		return
	var tbl: Dictionary = marker.get("self_location")
	if not tbl.has(dest):
		push_error("walk: Global.f2_entry = %d 不在房间表里，按场景里存的那间开场" % dest)
		return
	var r: Dictionary = tbl[dest]
	bg.texture = load(String(r["anime"]))
	_sync_anim(String(r["anime"]))
	cam.set_meta(&"players_location", dest)
	cam.call("look_at_yaw", ENTER_YAW)
	print("[walk] 从别处回来，直接站到 %d 号（%s）" % [dest, String(r["anime"]).get_file()])


## 黑幕。**代码建，不进场景** —— 同 cam.gd 建播放器的理由：场景是手摆的，
## 能不碰就不碰。
##
## 挂在**相机底下、最后一个** = 画在所有东西上面（手机、两条竖条都盖住）。
## 挂在根节点下不行：那样它会跟着全景一起被相机平移，转个头就露边。
func _build_fade() -> void:
	_fade = ColorRect.new()
	_fade.name = "fade"
	_fade.color = Color(0, 0, 0, 0)
	# 平时**必须 IGNORE**：一个盖满屏幕的 Control 要是常驻 STOP，
	# 手机那两条竖条和所有箭头就永远点不着了。过场时才临时改成 STOP。
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# 比视口大一圈，免得某些分辨率下边上露出一条没盖住的缝
	var vp := Vector2(
			float(ProjectSettings.get_setting("display/window/size/viewport_width", 2560)),
			float(ProjectSettings.get_setting("display/window/size/viewport_height", 1600)))
	_fade.offset_left = -vp.x
	_fade.offset_top = -vp.y
	_fade.offset_right = vp.x
	_fade.offset_bottom = vp.y
	cam.add_child(_fade)


## 把每一个箭头按钮接上。
##
## **遍历场景、不遍历表**：表里写错一个名字，`player_marker._audit_graph()`
## 已经会报了；这边按场景里真实存在的按钮接，接不上的按钮不会静默变成死键。
func _wire() -> void:
	if groups == null:
		push_error("walk: 没有 bg/arrow_group，走不了")
		return
	var n := 0
	for g: Node in groups.get_children():
		for b: Node in g.get_children():
			if b is BaseButton:
				(b as BaseButton).pressed.connect(_on_arrow.bind(String(g.name), String(b.name)))
				# 悬停也接上 —— 手机地图要照这个亮一格（见 `_hover_code`）。
				# **走信号不轮询**：这个脚本的 `_process` 只在走路那 0.84 秒
				# 开着（`set_process(false)`），轮询根本轮不到。
				(b as BaseButton).mouse_entered.connect(
						_on_arrow_hover.bind(String(g.name), String(b.name), true))
				(b as BaseButton).mouse_exited.connect(
						_on_arrow_hover.bind(String(g.name), String(b.name), false))
				n += 1
	print("[walk] 接上 %d 个箭头按钮" % n)


## 鼠标压上 / 离开某个箭头。理由见 `_hover_code`。
func _on_arrow_hover(grp: String, btn: String, on: bool) -> void:
	if not on:
		_hover_code = ""
		return
	if _busy:
		return                      # 过场里箭头是收起来的，不该亮
	_hover_code = _code_of(grp, btn)


## 某个箭头通向的那间屋在地图上印的编号。查不到就空串。
##
## 三道防线跟 `_on_arrow` 里那三条一样（房号在表里 / 箭头属于当前这间屋 /
## 这个箭头写了去哪）—— 少一条就会在读档、调试跳房间那一帧亮错格子。
func _code_of(grp: String, btn: String) -> String:
	if marker == null or cam == null:
		return ""
	var tbl: Dictionary = marker.get("self_location")
	var here := int(cam.get_meta(&"players_location", 0))
	if not tbl.has(here):
		return ""
	var r: Dictionary = tbl[here]
	if String(r.get("arrows", "")) != grp:
		return ""
	var gn: Dictionary = r.get("go_next", {})
	if not gn.has(btn):
		return ""
	return String(marker.call("_dest_code", int(gn[btn])))


## 鼠标压着的那间屋的地图编号（空串 = 没压着）。手机地图问这个。
func hovered_code() -> String:
	return _hover_code


func _on_arrow(grp: String, btn: String) -> void:
	if _busy:
		return
	# **举着手机照样能走**（用户令 2026-08-31，推翻了上一版"举着就不许走"）。
	#
	# 手机只占画面左边三分之一，右边大半屏还是房间，那儿的箭头本来就该能点。
	# 被手机盖住的那几个由 `phone.gd` 的 input_block 挡（一层 MOUSE_FILTER_STOP
	# 的 Control）——**挡在几何上，不是挡在标志位上**：标志位一刀切会把
	# 没被盖住的箭头一起废掉。
	#
	# 所以这里**不查 `phone.is_busy()`**。查了就等于把上一版的规矩又加回来。
	var tbl: Dictionary = marker.get("self_location")
	var here := int(cam.get_meta(&"players_location", 0))
	if not tbl.has(here):
		push_error("walk: 现在这个房号 %d 表里没有" % here)
		return
	var r: Dictionary = tbl[here]
	# 点到的箭头必须属于**当前这间屋**。正常玩不会出现，但房号被外面改过
	# （读档、调试跳房间）而箭头组还没重画的那一帧就会 —— 那时候点下去
	# 会走到一间跟画面完全无关的屋里，最难查。
	if String(r.get("arrows", "")) != grp:
		return
	var gn: Dictionary = r.get("go_next", {})
	if not gn.has(btn):
		push_error("walk: %d 号的 %s 没写去哪（player_marker.go_next）" % [here, btn])
		return
	var dest := int(gn[btn])
	# 门禁和问话都**拦在这儿，不拦在 _go 里** —— _go 一进去就锁输入、开始淡出，
	# 拦晚一步玩家会看到画面黑了一下又弹回来，读作卡了一帧。
	# 电梯（-1）不在表里，这两条都不适用，直接放行。
	if dest != ELE_DEST and gate != null and tbl.has(dest):
		var dr: Dictionary = tbl[dest]
		if not bool(gate.call("can_enter", dr)):
			gate.call("deny", dr)
			return
		if dr.has("ask"):
			_ask(dest, dr["ask"])                  # 人不动，框自己会处理后续
			return
	_go(here, dest)


func _go(from: int, dest: int) -> void:
	_busy = true
	# 过场期间把黑幕改成挡鼠标的：这时候点什么都不该有反应，包括手机那两条竖条。
	_fade.mouse_filter = Control.MOUSE_FILTER_STOP
	_walk_total = FADE_OUT + HOLD + FADE_IN
	_walk_t = 0.0
	_phase = 0.0
	_phase_prev = 0.0
	_hover_code = ""      # 过场里不该有格子亮着
	set_process(true)
	# 去电梯：门先响。**放在淡出之前**，让"门开了"这件事发生在画面还看得见
	# 的时候 —— 全黑之后才响会读成"到了那边才开门"，可那边的门是已经开着的。
	if dest == ELE_DEST:
		_sfx_door.play()

	# 黑幕和推镜是**同一条 tween 的两路**（set_parallel）：分成两条的话
	# 两边各自计时，帧率一抖就会错开，读作"黑完了画面还在动"。
	var tw := create_tween().set_parallel()
	tw.tween_property(_fade, "color:a", 1.0, FADE_OUT).set_trans(Tween.TRANS_SINE)
	tw.tween_property(cam, "zoom", Vector2.ONE * ZOOM_IN, FADE_OUT) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	await tw.finished
	if not is_inside_tree():
		return

	if dest == ELE_DEST:
		# 回电梯 = 离开这一层。**黑幕已经全黑了才切**，不然这个场景连同黑幕
		# 一起被释放，看到的就是"突然闪一下"。同 start.gd/_leave 的处理。
		#
		# **直接站进车厢、显示 2F**（用户令）：人刚才是走进电梯的，不该被扔回
		# 活动室再自己走一遍。交接靠 Global 那个一次性变量 ——
		# change_scene_to_file 带不了参数，见 Global.board_from 的说明。
		Global.board_from = THIS_FLOOR
		print("[walk] %d 号 -> 电梯，回 %s（停在 %s）" % [from, START_SCENE, THIS_FLOOR])
		get_tree().change_scene_to_file(START_SCENE)
		return

	var tbl: Dictionary = marker.get("self_location")
	var r: Dictionary = tbl[dest]
	# 换屋三件事：换画面、改房号、视角复位。**顺序无所谓，但必须都在全黑里做** ——
	# 房号一改 player_marker 下一帧就会把地图上的点和箭头组换掉，
	# 那一下要是被看见，就是"人还在原地但箭头全变了"。
	bg.texture = load(String(r["anime"]))
	_sync_anim(String(r["anime"]))
	cam.set_meta(&"players_location", dest)
	cam.call("look_at_yaw", ENTER_YAW)
	print("[walk] %d 号 -> %d 号  %s" % [from, dest, String(r["anime"]).get_file()])

	await get_tree().create_timer(HOLD).timeout
	if not is_inside_tree():
		return
	var tw2 := create_tween().set_parallel()
	tw2.tween_property(_fade, "color:a", 0.0, FADE_IN).set_trans(Tween.TRANS_SINE)
	tw2.tween_property(cam, "zoom", Vector2.ONE, FADE_IN) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	await tw2.finished
	if not is_inside_tree():
		return
	_stop_walk()


## 正在过场吗。**floor2_player 每帧问一次** —— 过场期间 `cam.offset` 归这边用
## （走路的晃动），待机那个 8 字得让开，不然两边每帧互相覆盖，
## 画面会抖成高频噪声。
func is_walking() -> bool:
	return _busy or _modal


func _stop_walk() -> void:
	set_process(false)
	_phase = -1.0
	cam.offset = Vector2.ZERO
	# **钉死 zoom**，不指望 tween 停在正好 1。中途被 kill（比如场景被换掉
	# 又回来）会留下 1.07 之类的残值，画面就一直微微放大着，
	# 看着像"这一间屋渲得比别间大"，极难往推镜上想。
	cam.zoom = Vector2.ONE
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_busy = false


## 点了一扇"要问一句"的门。**人一步都不动**：框弹在原地那间屋的画面上。
##
## 答"是" -> 淡黑到全黑 -> 换场景（`_leave_to`）。
## 答"否" -> 什么都不做，玩家还站在刚才那儿，箭头照旧能点。
##
## 框是**模态**的（room_gate 里那层铺满屏幕的 dim 吃掉所有点击），所以框开着的
## 时候箭头点不动。但空格还是能翻手机 —— `_unhandled_key_input` 不看鼠标层级，
## 所以这儿手动把手机的按键处理关掉，答完再开。
##
## `_modal` 顺带让 `is_walking()` 返回 true，于是转头和待机那个 8 字都停了：
## 玩家在读框上的字，画面不该在飘。
func _ask(dest: int, a: Dictionary) -> void:
	if gate == null:
		return
	_modal = true
	if phone != null:
		phone.set_process_unhandled_key_input(false)
	var yes: bool = await gate.call("ask", a)
	if not is_inside_tree():
		return
	if phone != null:
		phone.set_process_unhandled_key_input(true)
	_modal = false
	print("[walk] %d 号那扇门问了一句，玩家答 %s" % [dest, "是" if yes else "否"])
	if not yes:
		return
	var sc := String(a.get("scene", ""))
	if sc.is_empty() or not ResourceLoader.exists(sc):
		# 开局 `player_marker._audit_rules()` 已经报过一次了，这儿是第二道 ——
		# 报了就**留在原地**，别去 change_scene_to_file 一个不存在的路径：
		# 那会把当前场景卸掉换成空的，表现是黑屏死机。
		push_error("walk: %d 号 ask.scene = %s，换不过去" % [dest, sc])
		return
	_leave_to(sc)


## 淡黑之后换场景。
##
## **必须等全黑了才切**：当前场景连同黑幕一起被释放，没黑透就切，
## 看到的是"突然闪一下"。同 `_go` 里去电梯那一支、也同 start.gd/_leave。
func _leave_to(path: String) -> void:
	_busy = true
	_fade.mouse_filter = Control.MOUSE_FILTER_STOP
	var tw := create_tween()
	tw.tween_property(_fade, "color:a", 1.0, FADE_OUT).set_trans(Tween.TRANS_SINE)
	await tw.finished
	if not is_inside_tree():
		return
	# **兼职进门前先过一页帮助**（用户令 2026-09-06）。查不到的场景原样返回，
	# 所以这一层十几扇门里只有维修室那扇会改道。见 Global.HELP_PRE。
	var to := Global.help_pre_for(path)
	print("[walk] 换到 %s" % to)
	get_tree().change_scene_to_file(to)


## 走路的晃动 + 脚步。两样共用 `_phase`，所以"咚"和画面沉下去必然对齐。
func _process(delta: float) -> void:
	_walk_t += delta
	_phase_prev = _phase
	_phase += delta * WALK_RATE

	# 包络：起手 ENV_IN 秒淡入、收尾 ENV_OUT 秒淡出。
	# **两头都要**：不淡入第一帧会"啪"地跳一下；不淡出停下来是硬切。
	var env := clampf(minf(_walk_t / ENV_IN,
			(_walk_total - _walk_t) / ENV_OUT), 0.0, 1.0)
	# 纵向取 _phase，横向取一半频率 —— 真人走路是左脚一下右脚一下，
	# **两次上下颠簸才走完一个左右周期**。同频的话头会画出一个斜的 8 字。
	cam.offset = Vector2(sin(_phase * 0.5) * SHAKE_X, sin(_phase) * SHAKE_Y) * env

	# 相位跨过 0.5π / 1.5π 就是落一步
	for p: float in STEP_PHASES:
		if _crossed(p):
			_step()


## 这一帧有没有跨过 `target`（相位在 2π 上循环）。
func _crossed(target: float) -> bool:
	var a := fmod(_phase_prev, TAU)
	var b := fmod(_phase, TAU)
	if b < a:                        # 绕过 0 了
		return target > a or target <= b
	return target > a and target <= b


func _step() -> void:
	# 不许连着放同一个变体
	var i := randi() % STEPS.size()
	if i == _step_last:
		i = (i + 1) % STEPS.size()
	_step_last = i
	_sfx.stream = STEPS[i]
	_sfx.pitch_scale = randf_range(1.0 - STEP_PITCH, 1.0 + STEP_PITCH)
	_sfx.play()


## 换屋之后告诉动态图层现在是哪间。
##
## **2F 的房号是数字，全景图的文件名才是房间 id**（`lobby` / `mgr` / `corw` ...），
## 而 `export_room_fx.py` 那份清单是按 id 存的。`self_location` 表里那条
## `anime` 路径正好是 `res://2d/f2/<id>.png`，所以从文件名里取。
##
## 别改成"再维护一张 数字->id 的表" —— 那张表跟 doors.json 迟早对不上，
## 而对不上的表现是"某间屋不动了"，没人会注意到。
func _sync_anim(pano_path: String) -> void:
	if _anim == null:
		return
	_anim.call(&"show_room", pano_path.get_file().get_basename())
