extends Node2D

## 挂在 floor3.tscn 的 `wolf` 上 —— 3F 巡逻的狼（用户令 2026-09-03）
##
## ## 长什么样
##
##   dot   红点，**跟玩家那颗一样大**
##   ring  红圆环，**点的 3 倍**；玩家碰到这个环就跳杀
##
## 两个都在**主画布**里，所以被 `dark` 压成黑的 —— **只有音波扫到才看得见**
## （用户令）。玩家那颗蓝点在 CanvasLayer 上、永远亮着，两者是有意反过来的：
## 你永远知道自己在哪，永远不知道它在哪。
##
## 尺寸跟相机 zoom 绑死（见场景生成器的 WOLF_SCALE = 1/ZOOM）：贴图是按
## **屏幕像素**画的，放进世界要除掉 zoom 才不会跟着放大。
##
## ## 巡逻 = 吃豆人幽灵那套，搬到房间图上
##
## 幽灵是在格子迷宫里走：**只在路口选方向，而且不许掉头**。
## 这层没有格子，但有等价物：
##
##     格子迷宫          这一层
##     ----------------  --------------------
##     路口              房间中心
##     通道              门
##     在路口选方向      走到房间中心时选下一间屋
##     不许掉头          不选"刚才来的那间"（除非死胡同）
##
## 「不许掉头」是幽灵手感的关键：没有这条，随机游走会在两间屋之间反复横跳，
## 看着像卡住了而不是在巡逻。有了这条，它会一路穿下去，偶尔在岔口拐弯。
##
## 巡逻图（`floor3.json` 的 `patrol`）里**没有禁行的房间** —— 狼和玩家一样
## 进不去（用户令 2026-09-03）。出度为 0 的屋子也被剔掉了，
## 不然狼一旦进去就再也出不来。
##
## ## 撞上之后
##
##   跳杀（wolf.png 16 格）-> shift_fail.tscn -> 玩家点一下 -> start.tscn 电梯停 3F
##
## 用的是**楼层兼职**那套结算（shift_*），不是值班室那套（game_over）——
## 见 code/shift_result.gd 的说明：值班死了回主菜单，兼职死了回楼层。

const JS_SHEET := preload("res://2d/fx/jumpscare/wolf.png")
const JS_COLS := 4
const JS_ROWS := 4
const JS_FRAMES := 16
const JS_FPS := 24.0
const JS_HOLD := 0.55

## 死了之后回哪。**这三样一起决定"跳杀 -> 失败页 -> 回电梯"这条链**：
##   shift_report.back_scene  失败页上点一下之后去哪
##   Global.board_from        到了 start.tscn 直接站进轿厢、停这一层
const FAIL_SCENE := "res://shift_fail.tscn"
const BACK_SCENE := "res://start.tscn"
const BACK_FLOOR := "3F"

## 走多快（像素/秒）。**必须明显慢于玩家**（f3_player.speed = 170）——
## 一样快就没得跑，比玩家快就成了必死。110 大约是玩家的 2/3。
@export var speed := 110.0

## 在房间中心停多久再选下一间（秒）。0 = 不停。
## 停一下是给玩家反应时间：你探测到它停在某间屋，才来得及绕开。
@export var pause := 0.35

## 碰到多近算被抓。**默认 0 = 用圆环的实际半径**（ring 的贴图半径 x 缩放），
## 这样"看到的环"和"判定的范围"永远是同一个东西 —— 写死一个数迟早会跟美术脱节。
@export var kill_r := 0.0

@onready var dot: Sprite2D = $dot
@onready var ring: Sprite2D = $ring

var _nodes: Dictionary = {}      ## rid -> Vector2 房间中心
var _links: Dictionary = {}      ## rid -> [[rid2, doorx, doory], ...]
var _room := ""                  ## 现在在哪间屋
var _prev := ""                  ## 从哪间屋来的（不许掉头）
var _leg: Array[Vector2] = []    ## 还要依次走到的点：门 -> 下一间的中心
var _wait := 0.0
var _dead := false               ## 已经抓到人了，别再触发第二次
var _player: Node2D


## **`_ready` 里不读巡逻图** —— Godot 的 _ready 是自底向上跑的，
## 这个节点比 `Floor3` 早，那时候 json 还没读。楼层读完之后会调 `begin()`。
## 跟手机那页房间清单是同一个坑（f3_phone.refresh_rooms）。
func _ready() -> void:
	set_process(false)
	_player = get_parent().get_node_or_null(^"player") as Node2D


## 由 `f3_floor._ready` 在读完 json 之后调。
func begin() -> void:
	var floor3 := get_parent()
	var meta: Dictionary = {}
	if floor3.has_method(&"patrol_graph"):
		meta = floor3.call("patrol_graph")
	if meta.is_empty():
		push_error("f3_wolf: 拿不到巡逻图 —— 跑 python art/script/export_f3_meta.py")
		set_process(false)
		return
	_nodes = meta.get("nodes", {})
	_links = meta.get("links", {})
	_room = String(meta.get("start", ""))
	if not _nodes.has(_room):
		push_error("f3_wolf: 出生点 %s 不在巡逻图里" % _room)
		return
	global_position = _at(_room)
	var from := _room
	_pick()                          # 注意：这一步会把 _room 推到**下一间**
	set_process(true)
	print("[f3_wolf] 巡逻图 %d 间屋，从 %s 出发（先去 %s），判定半径 %.0f px"
			% [_nodes.size(), from, _room, _kill_r()])


## 圆环的**实际**半径（世界像素）。看得见的环和判定范围是同一个数 ——
## 分开写的话美术一改缩放，玩家就会在"环外面"被抓，而这种事没法用眼睛复现。
func _kill_r() -> float:
	if kill_r > 0.0:
		return kill_r
	if ring == null or ring.texture == null:
		return 32.0
	return ring.texture.get_width() * 0.5 * absf(ring.scale.x) * absf(scale.x)


func _at(rid: String) -> Vector2:
	var a: Array = _nodes.get(rid, [0, 0])
	return Vector2(float(a[0]), float(a[1]))


# ------------------------------------------------------------------ 巡逻
## 选下一间屋。**吃豆人幽灵规则：不许掉头**（除非死胡同）。
func _pick() -> void:
	var exits: Array = _links.get(_room, [])
	if exits.is_empty():
		set_process(false)           # 理论上不会发生：导出时剔过出度 0 的节点
		push_warning("f3_wolf: %s 没有出口，站住了" % _room)
		return
	var pool: Array = []
	for e: Array in exits:
		if String(e[0]) != _prev:
			pool.append(e)
	if pool.is_empty():
		pool = exits                 # 死胡同：只能原路退回
	var e: Array = pool[randi() % pool.size()]
	_prev = _room
	_room = String(e[0])
	# 先走到门、再走到下一间的中心 —— 直接朝中心走会穿墙
	_leg = [Vector2(float(e[1]), float(e[2])), _at(_room)]


func _process(delta: float) -> void:
	if _dead:
		return
	_check_catch()
	if _wait > 0.0:
		_wait -= delta
		return
	if _leg.is_empty():
		_wait = pause
		_pick()
		return
	var tgt: Vector2 = _leg[0]
	var step: float = speed * delta
	var d: float = global_position.distance_to(tgt)
	if d <= step:
		global_position = tgt
		_leg.remove_at(0)
	else:
		global_position += (tgt - global_position) / d * step


# ------------------------------------------------------------------ 抓人
func _check_catch() -> void:
	if _player == null:
		return
	if global_position.distance_to(_player.global_position) <= _kill_r():
		_catch()


func _catch() -> void:
	if _dead:
		return
	_dead = true
	set_process(false)
	_play_jumpscare()


## 覆盖层挂哪。见 `_play_jumpscare` 上面那段：**不能挂 root**。
func _overlay_parent() -> Node:
	var cs := get_tree().current_scene
	return cs if cs != null else get_parent()


## 跳杀。**代码建节点**：它盖满整屏、只活一秒多，摆进场景只会在编辑器里碍事
## （同 f3_ele 的黑幕、cats.gd 的跳杀）。
##
## **覆盖层要挂在 current_scene 上，不能挂 root。**
##
## `change_scene_to_file()` 只释放 `current_scene`，root 底下别的子节点它一概不管。
## 挂在 root 上的话，切完场景这一层还盖在最上面 —— 玩家看到的是定格的画面
## 压着新场景，读起来就是"点了没反应 / 跳杀完没跳转"（实测就是这么翻的车）。
##
## 挂到 current_scene 上，它就跟旧场景一起消失，时机正好是画面切换那一刻。
## walk.gd 那个淡出黑幕本来就在场景里，是同一个道理。
func _play_jumpscare() -> void:
	var lay := CanvasLayer.new()
	lay.layer = 200                   # 压在所有东西上面，包括手机和淡入黑幕
	_overlay_parent().add_child(lay)

	var bg := ColorRect.new()         # 垫黑，不然透明处会露出楼层
	bg.color = Color(0, 0, 0)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_STOP
	lay.add_child(bg)

	var js := Sprite2D.new()
	js.texture = JS_SHEET
	js.hframes = JS_COLS
	js.vframes = JS_ROWS
	js.centered = true
	var vw: float = float(ProjectSettings.get_setting(
			"display/window/size/viewport_width", 2560))
	var vh: float = float(ProjectSettings.get_setting(
			"display/window/size/viewport_height", 1600))
	js.position = Vector2(vw, vh) * 0.5
	# 一格 1280x800，铺满 2560x1600 正好是 2 倍
	# **等比盖满，不拉伸**：帧是 1280x800（16:10），画面 2026-09-14 起是 16:9 ——
	# 宽高各除各的会把狼压扁一成。取大的那个，上下各裁掉一点
	var jk := maxf(vw / (JS_SHEET.get_width() / float(JS_COLS)),
			vh / (JS_SHEET.get_height() / float(JS_ROWS)))
	js.scale = Vector2(jk, jk)
	lay.add_child(js)
	Global.play_jumpscare_sfx("wolf")

	# **一帧一个 create_timer，不按游戏帧走** —— 跳杀必须是固定时长
	# （同 cats.gd 的说明）：1/24 = 41.7 ms 比任何正常刷新率的一帧都长，
	# 所以不会被压帧；真掉到 24fps 以下整段变慢，不跳帧。
	for i in JS_FRAMES:
		js.frame = i
		await get_tree().create_timer(1.0 / JS_FPS).timeout
	await get_tree().create_timer(JS_HOLD).timeout
	if not is_inside_tree():
		return

	# 走**楼层兼职**那套结算（不是值班室的 game_over）。
	# 三项都填上，shift_result.gd 才知道点完之后回哪。
	Global.shift_report = {
		"pay": 0,
		"back_scene": BACK_SCENE,
		"back_room": -1,
	}
	Global.board_from = BACK_FLOOR    # 回到 start.tscn 时直接站进轿厢
	print("[f3_wolf] 抓到了 -> %s -> %s（电梯停 %s）"
			% [FAIL_SCENE, BACK_SCENE, BACK_FLOOR])
	get_tree().change_scene_to_file(FAIL_SCENE)
