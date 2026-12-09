extends Node
## 自定义夜第三条特权「优秀员工代打」（`Global.cheat.auto_shift`）——
## 一个替你值班的 AI。挂在 `player` 底下，`player.gd` 在 `_ready()` 里按
## 那个开关**代码建**，场景里没有这个节点；开关关着就根本不存在。
##
## ## 规则（用户令 2026-09-10，原话，分三次给的）
##
##     「1 秒钟翻一次监控 然后 0.02 秒看完全部房间+通风管道
##       之后获得全部玩具的位置以及保安身后玩具情况
##       如果监控里面门前有玩具 或者 全部监控没有看到升级版牛来 那么就关对应的门
##       直到下一次翻监控看到门口没东西就打开
##       如果身后有玩具 那么先在中间闪一次手电筒 0.1 秒后
##       然后 0.05 秒一次的频率闪 5 次手电筒」
##     「并且鼠标无法交互任何物品 + 隐藏」
##     「0.02 秒看完全部房间+通风管道 这个是**一个房间 0.02 秒**」
##     「代打员工的速度公式是 0.4 + 0.03 * 当前 6 个玩具最大速度 倍速
##       也就是说 20 就是一倍速 1 就是 0.43 倍」
##
## 一拍 = 翻监控（`_sweep`）-> 门（`_doors_apply`）-> 身后（`_flash`），
## 两拍之间从**上一拍开始**算够 `PERIOD / 倍速` 秒；一拍要是超时了，
## 下一拍紧接着开始，不再多等。
##
## ## 倍速（`pace()`）
##
##     倍速 = 0.4 + 0.03 x 最大速度      速度 20 -> 1.00   10 -> 0.70   1 -> 0.43   0 -> 0.40
##
## 「最大速度」取这一夜**真会上场**的那几只：牛来爸没买就不算 —— 他没买时
## 自定义夜那一行是锁着的，但 Global.father_speed 里留着上一把的值，
## 算进去的话一只根本不出场的玩偶会把代打拉到一倍速。
##
## 倍速除的是**这个 AI 自己的四个时间**：拍子间隔 1 秒、每台 0.02 秒、
## 正中那下 0.1 秒、之后每下 0.05 秒。0.43 倍 = 这四个都拉长到 1/0.43 ≈ 2.33 倍。
## **平板翻上翻下的动画（0.38 / 0.30 秒）不除** —— 那是平板的速度，玩家翻也是
## 这么快；要连它一起慢，给 `cam.flip()` 加个时长参数就行。
##
## ## 计时按游戏时钟对齐，不按一串 create_timer 接力
##
## `create_timer(0.02)` 在 60 Hz 上要等两帧（33 ms）才响 —— 十五台接力下来是
## 0.5 秒，不是用户说的 0.3 秒。所以这里自己累加每帧的 delta，按**绝对时刻**
## 排：第 k 台该在 k x 0.02 秒露脸，到点就换；每帧最多换一台（不跳台，每台
## 至少真的画出来一帧）。闪灯同理：第 k 下在 0.1 + k x 0.05 秒亮，下一下开始
## 前一帧灭。累加的是 process delta，所以 time_scale / --fixed-fps 都认。
##
## ## 它「知道」什么，什么时候知道
##
## 位置全部读 `Global`（toy1_loc / cats_loc / wolf_loc / mama_cow / father_cow /
## snack_is_show），**但只在扫完最后一台那一刻读一次**（`_snapshot()`），然后按
## 那份快照行事。中间玩偶挪了它也不知道 —— 这正是它要一直翻的原因。
##
## 「全部监控没有看到升级版牛来」= 升级体这一夜（`toy1.adult`）且
## `toy1_loc` 是负数（-1 左门 / -2 右门）：它顺移到门口的那一段在任何机位都
## 看不见（见 toy1.gd 的 AT_DOOR_L/R）。**这里当它知道是哪扇门**（负号就是）。
## 想让它猜不准、两扇一起关，改 `_snapshot()` 里那两行就行。
##
## ## 门
##
## 每一拍都把两扇门**设成**快照里该有的样子：门口有东西就关，没有就开。
## 门口 = 7（西走廊尽头，左门）/ 9（东走廊尽头，右门），跟五只玩偶
## `moves()` 里"蹲到门口的时候门还开着 -> 进来抓人"用的是同两个数。
##
## ## 身后
##
## 牛妈妈 / 牛来爸在 16（`toy_radar.BEHIND_LOC`）、或者蛇冒头了
## （`Global.snack_is_show`），就是"身后有玩具"。顺序是死的：
##
##     转身 -> 等相机真的转过去 -> 正中亮 0.1 秒 -> 对准身后闪 5 下（每下 0.05 秒）
##     -> 手电筒还回去 -> 转回来
##
## 每一下"闪"= 亮 + **一次点击判定**，走的是三只自己的 `_unhandled_input`
## —— 玩家亲手点一下会走的那条路（torch_hit.gd 的圈判定、圈里几只掉几只的血，
## 一个字不改）。5 下正好是牛妈妈 / 牛来爸的一管血（HP 5）。
##
## **往哪儿照**：`torch_hit.visible_point()` —— 身上**露出来**的那一块。
## 牛妈妈 / 牛来爸窗框以下被墙挡着，照整张图的重心就是照墙（第一版就是这样，
## 离露出来的脑袋约 190 视口像素）。点击判定不管遮挡所以血照掉，但画面不对。
##
## **集中火力**：5 下全给同一只，打倒了再换下一只（`_pick()`）。致命的两只
## （牛妈妈 / 牛来爸）排在蛇前面，同是致命的按谁先被看见排。第一版是轮流照，
## 两只一起来时各掉 2~3 滴、要三拍才清完；集中照是第一拍清掉一只、第二拍清掉
## 另一只。
##
## ## 这一夜鼠标是死的
##
## 进场就把指针藏起来（`Input.MOUSE_MODE_HIDDEN`，离树还回原来的模式），
## 再盖一层满屏的 Control（`mouse_filter = STOP`，层号 `BLOCK_LAYER`）——
## 门按钮、机位按钮、翻平板 / 转身的横条、桌上的便条和炸药、身后那三只的
## 点击判定，全在它底下。鼠标扫视在 player.gd 里按"被挡住"算，
## 手电筒在 look_back.gd 里不再跟鼠标。
##
## 键盘也够不着按钮：Godot 的焦点导航（Tab / 回车）要先有一个拿着焦点的控件，
## 而按钮只有被鼠标点过才拿焦点 —— 这一夜一次都点不到。探针里按过一遍。
##
## 连带一件事：**对讲机没人接就一直响**（note.gd 的铃是循环的，只有那两颗
## 按钮能停）。所以便条一冒出来 AI 就替你按「接听」。
##
## ## 什么时候歇着
##
## `Global.running` 为假（跳杀播着、天亮了）就什么都不做，正在做的也停手。
## 每次 await 之后都判 `is_inside_tree()`：跳杀会把整棵 main.tscn 换掉，
## 协程醒来时节点已经离树 —— 跟五只玩偶 `moves()` 里那几道护栏一回事。

const CAM := preload("res://code/cam.gd")
const TORCH := preload("res://code/torch_hit.gd")

## 倍速公式的两个数（用户令）。
const PACE_BASE := 0.4
const PACE_PER_SPEED := 0.03
## 参与"最大速度"的六个属性（Global 里的名字）。牛来爸那个没买不算。
const SPEED_KEYS := ["toy1_speed", "cats_speed", "wolf_speed", "mama_speed",
		"snack_speed", "father_speed"]

## 一倍速下的四个时间（用户令），实际用的时候都除以倍速。
const PERIOD := 1.0             ## 两拍之间（从上一拍**开始**算）
const SWEEP_PER_CAM := 0.02     ## 每台看多久
const FLASH_CENTER := 0.10      ## 正中那一下
const FLASH_N := 5
const FLASH_EACH := 0.05        ## 之后每一下（亮 + 最后一帧灭）
## 平板翻到位最多等多久。翻一趟 0.38 秒；等不到（被跳杀锁住之类）就放弃这一拍。
const FLIP_WAIT := 1.0

## 门口那两间（跟 toy1 / cats / wolf / mama_caw 的 moves() 同一对数字）。
const DOOR_L_ROOM := 7
const DOOR_R_ROOM := 9
## 升级体顺移到门口时 toy1_loc 的值（toy1.gd 的 AT_DOOR_L / AT_DOOR_R）。
const AT_DOOR_L := -1
const AT_DOOR_R := -2
## 「爬到你身后」那一格（toy_radar.BEHIND_LOC）。
const BEHIND := 16
## 挡鼠标那一层的层号。要压过跳杀（那层在 player 里、主画布）和便条，
## 但没必要跟 scene_fade / 换场黑幕（30）争 —— 黑幕本来就不接鼠标。
const BLOCK_LAYER := 25

var _block: CanvasLayer            ## 挡鼠标的那一层
var _mouse_was: Input.MouseMode    ## 进场时的指针模式，离树还回去
var _note: Node                    ## background_front/note（对讲机便条）

var _player: Camera2D
var _cam: Node                     ## player/cam（cam.gd）
var _map: Node                     ## player/cam/display_screen/cam_map（cam_map.gd）
var _doors: Node                   ## background_front（cam_doors_and_light_contorl.gd）
var _touch: Node                   ## player/touch（look_back.gd）
var _toy1: Node                    ## player/cam/display_screen/toy1（读 adult 用）
var _behind_nodes := {}            ## "mama" / "father" / "snake" -> 节点

## 本拍的游戏时钟（process delta 累加，见文件头"计时"那段）。
var _clock := 0.0
## AI 活了多久（游戏时间）。"谁先被看见"按它记。
var _now := 0.0
## 身后那几只第一次被看见的时刻：节点 -> _now。走了就删。
var _since := {}

## 统计，给探针看的（代打自己不读）。
var ticks := 0
var flashes := 0
var last_pace := 1.0
var last_sweep := 0.0              ## 上一拍从第一台露脸到拍快照用了多久
var last_gap := 0.0                ## 上两拍开始之间隔了多久
var aims: Array = []               ## 上一轮闪灯：[{"at": 视口坐标, "who": 节点名 / "center"}]
var _last_start := -1.0


func _ready() -> void:
	_player = get_parent() as Camera2D
	_cam = _player.get_node_or_null(^"cam")
	_map = _player.get_node_or_null(^"cam/display_screen/cam_map")
	_toy1 = _player.get_node_or_null(^"cam/display_screen/toy1")
	_touch = _player.get_node_or_null(^"touch")
	_doors = _player.get_node_or_null(^"../background_front")
	_behind_nodes = {
		"mama": _player.get_node_or_null(^"cam/display_screen/mama_caw"),
		"father": _player.get_node_or_null(^"cam/display_screen/cow_father"),
		"snake": _player.get_node_or_null(^"../background_look_back/snack"),
	}
	_note = _player.get_node_or_null(^"../background_front/note")
	_prewarm()
	_block_mouse()
	_loop()                         # while 循环，必须是最后一句


func _process(delta: float) -> void:
	_now += delta


func _exit_tree() -> void:
	# 跳杀 / 天亮会把整棵 main.tscn 换掉，这时把指针还回去 ——
	# 结算屏上那颗 MAIN MENU 是要用鼠标点的。
	Input.mouse_mode = _mouse_was


## 遮罩第一次做要解码整张图（墙那张 2048x960），放在进场这一下，
## 别等到第一次闪灯时顿一下。
func _prewarm() -> void:
	var back := _player.get_node_or_null(^"../background_look_back")
	if back == null:
		return
	for c in back.get_children():
		var s := c as Sprite2D
		if s != null and s.texture != null:
			TORCH.mask(s.texture)


## 藏指针 + 盖一层吃掉全部鼠标事件的 Control。
func _block_mouse() -> void:
	_mouse_was = Input.mouse_mode
	Input.mouse_mode = Input.MOUSE_MODE_HIDDEN
	_block = CanvasLayer.new()
	_block.name = "mouse_block"
	_block.layer = BLOCK_LAYER
	var c := Control.new()
	c.name = "shield"
	c.set_anchors_preset(Control.PRESET_FULL_RECT)
	c.mouse_filter = Control.MOUSE_FILTER_STOP
	_block.add_child(c)
	add_child(_block)


## 对讲机便条冒出来了就替你接（理由见文件头）。
func _answer_intercom() -> void:
	if _note != null and _note.visible and _note.has_method("_on_read"):
		_note.call("_on_read")


# ================================================================ 倍速
## 这一夜真会上场的几只里最快的那个速度。
static func max_speed() -> float:
	var m := 0.0
	for k: String in SPEED_KEYS:
		if k == "father_speed" and not bool(PlayersData.get_v("papa")):
			continue
		m = maxf(m, float(Global.get(k)))
	return m


static func pace_for(speed: float) -> float:
	return PACE_BASE + PACE_PER_SPEED * maxf(0.0, speed)


static func pace() -> float:
	return pace_for(max_speed())


# ================================================================ 时钟
## 等一帧，把这一帧的 delta 记进本拍时钟。离树了返回 false。
func _frame() -> bool:
	await get_tree().process_frame
	if not is_inside_tree():
		return false
	_clock += get_process_delta_time()
	return true


## 等到本拍时钟走到 t。
func _until(t: float) -> bool:
	while _clock < t:
		if not await _frame():
			return false
	return true


# ================================================================ 主循环
func _loop() -> void:
	while is_inside_tree():
		var p := pace()
		last_pace = p
		if _last_start >= 0.0:
			last_gap = _now - _last_start
		_last_start = _now
		# 拍子闸门按游戏时间走（create_timer 默认认 time_scale）
		var gate := get_tree().create_timer(PERIOD / p)
		await _tick(p)
		if not is_inside_tree():
			return
		if gate.time_left > 0.0:
			await gate.timeout
		else:
			await get_tree().process_frame   # 超时的拍子也让一帧，别把循环跑死
		if not is_inside_tree():
			return


func _tick(p: float) -> void:
	if not Global.running:
		return
	_answer_intercom()
	var seen: Dictionary = await _sweep(p)
	if not is_inside_tree() or seen.is_empty() or not Global.running:
		return
	ticks += 1
	_doors_apply(seen)
	var behind: Array = seen["behind"]
	if not behind.is_empty():
		await _flash(behind, p)


# ================================================================ 翻监控
## 翻上来 -> 一台一台扫完 -> 读一份快照 -> 翻下去。
## 返回空字典 = 这一拍没翻成（平板卡在半路 / 视角扳不回来 / 夜班停了）。
func _sweep(p: float) -> Dictionary:
	if _cam == null or _map == null:
		return {}
	# 翻平板要人朝前（cam.flip 里那道判断）。朝后的话先转回来。
	if not Global.player_look and not Global.cam_blocking():
		Global.player_look = true
	if not await _settle():
		return {}
	var was_up: bool = _cam.state == CAM.S.UP
	if not was_up:
		_cam.flip(true)
		if not await _settle():
			return {}
	if _cam.state != CAM.S.UP or not Global.running:
		return {}
	var prev: int = Global.player_view_cam
	# 一台 SWEEP_PER_CAM / 倍速。第 k 台（0 起）在 k x per 露脸，每帧最多换一台。
	var per := SWEEP_PER_CAM / p
	var n: int = _map.cam_count()
	_clock = 0.0
	var shown := 1
	_map.show_cam(1)
	while shown < n:
		if not await _frame():
			return {}
		if not Global.running:
			return {}
		if int(_clock / per) + 1 > shown:
			shown += 1
			_map.show_cam(shown)
	# 最后一台也要看满 per 秒，而且至少真的画出来一帧
	var t_last := _clock
	if not await _frame():
		return {}
	if not await _until(maxf(float(n) * per, t_last)):
		return {}
	last_sweep = _clock
	var seen := _snapshot()
	_map.show_cam(prev)              # 还回翻之前那一台
	if not was_up:
		_cam.flip(false)
		await _settle()
	return seen


## 等平板停在 UP 或 DOWN 上。等不到返回 false。
func _settle() -> bool:
	var left := FLIP_WAIT
	while _cam.state == CAM.S.RAISING or _cam.state == CAM.S.LOWERING:
		await get_tree().process_frame
		if not is_inside_tree():
			return false
		left -= get_process_delta_time()
		if left <= 0.0:
			return false
	return true


## 扫完那一刻它知道的一切。
func _snapshot() -> Dictionary:
	var adult: bool = _toy1 != null and bool(_toy1.get("adult"))
	var l := false
	var r := false
	for loc: int in [Global.toy1_loc, Global.cats_loc, Global.wolf_loc, Global.mama_cow]:
		l = l or loc == DOOR_L_ROOM
		r = r or loc == DOOR_R_ROOM
	if adult:
		# 升级体：机位里一个都没看到 = 它在门口。toy1_loc 的负号说的就是哪扇门。
		l = l or Global.toy1_loc == AT_DOOR_L
		r = r or Global.toy1_loc == AT_DOOR_R
	var behind: Array = []
	if Global.mama_cow == BEHIND and _behind_nodes["mama"] != null:
		behind.append(_behind_nodes["mama"])
	if Global.father_cow == BEHIND and _behind_nodes["father"] != null \
			and bool(PlayersData.get_v("papa")):
		behind.append(_behind_nodes["father"])
	if Global.snack_is_show and _behind_nodes["snake"] != null:
		behind.append(_behind_nodes["snake"])
	# 记"谁先被看见"：新来的记下时刻，走了的删掉
	for k in _since.keys():
		if not behind.has(k):
			_since.erase(k)
	for t in behind:
		if not _since.has(t):
			_since[t] = _now
	return {"left": l, "right": r, "behind": behind}


# ================================================================ 门
func _doors_apply(seen: Dictionary) -> void:
	if _doors == null:
		return
	_doors.set_shut(true, bool(seen["left"]))
	_doors.set_shut(false, bool(seen["right"]))


# ================================================================ 身后
## 转身、正中一下、再对准身后闪 FLASH_N 下，每一下都是一次点击判定。
func _flash(targets: Array, p: float) -> void:
	if _touch == null or Global.cam_blocking() or not Global.running:
		return
	var was_front: bool = Global.player_look
	Global.player_look = false
	# 相机是 player._process 里按 player_look 挪的，而这个协程是被上一拍的
	# 定时器 / 帧信号叫醒的。让两帧，保证转身真的发生过、画布变换也刷过。
	for _i in 2:
		if not await _frame():
			return
	aims = []
	var vs := get_viewport().get_visible_rect().size
	var center := vs * 0.5
	var t_center := FLASH_CENTER / p
	var t_each := FLASH_EACH / p
	var last_at := center
	_clock = 0.0
	for i in FLASH_N + 1:
		var start := 0.0 if i == 0 else t_center + float(i - 1) * t_each
		var stop := t_center if i == 0 else start + t_each
		if not await _until(start) or not Global.running:
			break
		var at := center
		var who := "center"
		if i > 0:
			var t := _pick(targets)
			if t != null:
				at = _target_pos(t)
				who = String(t.name)
			if at == Vector2.INF:
				at = last_at
		last_at = at
		_light(targets, at)
		aims.append({"at": at, "who": who})
		# 亮着，直到下一帧就要越过这一下的结束时刻 —— 那一帧灭（至少亮一帧）
		if not await _frame():
			return
		while _clock + get_process_delta_time() < stop:
			if not await _frame():
				return
		_touch.set_torch(false)
	# 灭的那一帧画出来，再把手电筒和视角还回去
	if not await _frame():
		return
	_touch.set_torch(false)
	_touch.ai_release()
	Global.player_look = was_front


## 这一下照谁：还站着的里面，致命的（牛妈妈 / 牛来爸）先于蛇，
## 同一档里谁先被看见照谁。都倒了返回 null（照在上一下的位置）。
func _pick(targets: Array) -> Node:
	var best: Node = null
	var best_rank := 99
	var best_t := INF
	for t: Node in targets:
		if not is_instance_valid(t) or int(t.get("HP")) <= 0:
			continue
		if _target_pos(t) == Vector2.INF:
			continue
		var rank := 0 if t.has_method("_window_cow") else 1
		var since: float = float(_since.get(t, _now))
		if rank < best_rank or (rank == best_rank and since < best_t):
			best = t
			best_rank = rank
			best_t = since
	return best


## 亮一下，并给 targets 里每一只送一次「左键按下」（玩家亲手点的那条路）。
func _light(targets: Array, at: Vector2) -> void:
	_touch.ai_aim(at)
	_touch.set_torch(true)
	flashes += 1
	var mb := InputEventMouseButton.new()
	mb.button_index = MOUSE_BUTTON_LEFT
	mb.pressed = true
	mb.position = at
	mb.global_position = at
	for t: Node in targets:
		if is_instance_valid(t) and t.has_method("_unhandled_input"):
			t.call("_unhandled_input", mb)


## 身后那只**露出来的那一块**在视口里的位置（见文件头"往哪儿照"）。
## 牛妈妈 / 牛来爸各自的脚本挂在监控画面里的 Sprite2D 上，
## 窗口里那张图是另一个节点（`_window_cow()`）；蛇是同一个节点。
## 看不见（藏着 / 没贴图）返回 INF。
func _target_pos(t: Node) -> Vector2:
	var spr: Sprite2D = null
	if t.has_method("_window_cow"):
		spr = t.call("_window_cow") as Sprite2D
	elif t is Sprite2D:
		spr = t as Sprite2D
	if spr == null or spr.texture == null or not spr.is_visible_in_tree():
		return Vector2.INF
	return TORCH.visible_point(spr, maxi(1, spr.hframes), TORCH.occluders_of(spr))
