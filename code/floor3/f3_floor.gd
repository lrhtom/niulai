extends Node2D

## 挂在 floor_scene/f3/floor3.tscn 的根 `Floor3` 上 ——
## **3F 摸黑层**：整层是黑的，只有那颗蓝点能看见，靠回声一下一下把路照出来
## （用户令 2026-09-03）
##
## ## 这一层为什么跟 2F 完全不是一回事
##
##   2F  第一人称全景，站在一间屋里左右转头，房间之间点箭头走
##   3F  **俯视平面图**，人是地图上的一颗点，直接走；只有部分房间以后会有
##       3D 渲的全景，走进去才切第一人称（房间表里的 `view` 字段，现在全是空）
##
## 3F 有 32 间屋 —— 全渲全景是 32 张 Blender 图，先做不出来。摸黑玩法正好
## 让这一层**现在就能玩**，渲好一间接一间，不用等全部渲完。
##
## ## 黑是怎么做出来的：两个节点缺一不可
##
##   `veil`  图**外面**那片的黑底，纯粹兜底（走到楼层边上时不至于露出清屏色）。
##           它 light_mask = 0，永远是黑的。
##
##           注意"地面"不在这儿：楼层用的是 `2d/f3/floor3_lit.png`，
##           一张**不透明**的图（暗地面 + 白墙线一体）。第一版拿透明线稿 +
##           一块纯色 ColorRect 拼，结果被照亮的只有 1 px 宽的墙线，
##           音波扫过去几乎什么都看不见。地面和墙做进同一张图才照得出房间。
##   `dark`  CanvasModulate，把整个画布乘黑。**这一个才是"看不见"的原因**：
##           没有它，地图线是全亮的，整层一览无余。
##
## 光是**加**上去的，所以 Light2D 能在这块黑上"割"出看得见的区域 ——
## 这也是为什么黑幕不能盖在地图上面：盖上面就割不开了。
##
## ## 墙不是照着图片描的，是从几何生成的
##
## `2d/f3/floor3.json` 由 `art/script/export_f3_meta.py` 从 `floor3f_geom.py`
## 导出，跟 `gen_map_3f.py` 画那张图用的是**同一份几何**。所以：
##
##   图上是墙的地方一定走不过去；图上是门的地方一定走得过去。
##
## 描图片的话这个保证就没了，而"某段墙能穿过去"这种 bug 是要一格一格试才发现的。
##
## 每段墙同时生成两样东西：
##   · CollisionShape2D  —— 人撞得到
##   · LightOccluder2D   —— 音波照不过去（回声被墙挡住，这是这层的核心手感）
##
## 两者用**同一个矩形**，所以"看着被墙挡住"和"实际被墙挡住"永远一致。

## 几何 + 房间表。**用 load 不用 preload**：美术/几何没导出来时
## 场景照样能打开，只是墙是空的（会 push_error 说清楚）。
const P_META := "res://2d/f3/floor3.json"

## 墙的厚度（像素）。图上隔墙 1 px、外墙 2 px，碰撞体故意粗一档 ——
## 跟图差这一两像素看不出来，但能挡住"贴着墙斜着蹭过去"。
@export var wall_px := 5.0

## 每段墙在两头各多伸出 `corner_px/2`，把拐角那个小缺口补上。
##
## **不能按整个墙厚伸**：门最窄的只有 1.0 m = 23 px，两头各吃掉 2.5 px 之后
## 只剩 18 px，人（直径 10 px）过门要贴着边走，手感很差。伸 2 px 就够堵住
## 拐角（缺口只剩 1.5 px），门口还留 21 px。
@export var corner_px := 2.0

## 图外面那片的颜色。地面的明暗现在由 `floor3_lit.png` 自己带
##（见 art/svg/gen_map_3f.py 的 FLOOR / WALL_LIT），这儿只管兜底，所以是黑的。
@export var veil_color := Color(0.02, 0.025, 0.03)

## 屏幕左下角那块**操作提示**显示哪几行。用的就是手机帮助页的前三条 ——
## **不另写一份文案**：写两份的话改了一处忘另一处，玩家会看到两套说法。
const HINT_LINES := ["F3_HELP_1", "F3_HELP_2", "F3_HELP_3"]
const HINT_SIZE := 26
const HINT_COL := Color(0.42, 0.58, 0.62)

@onready var map: Sprite2D = $map
@onready var veil: ColorRect = $veil
@onready var dark: CanvasModulate = $dark
@onready var walls: Node2D = $walls
@onready var player: Node2D = $player
@onready var hint: Label = get_node_or_null(^"hud/hint")
@onready var phone: Node = get_node_or_null(^"hud/phone")

var meta: Dictionary = {}
var rooms: Array = []            ## 房间表，元素是 Dictionary（见 floor3.json）


func _ready() -> void:
	meta = _load_meta()
	if meta.is_empty():
		return
	_fit_map()
	_build_walls()
	# 出生点：JSON 里写的是前厅形心 —— 从电梯出来就该站在那儿。
	# 场景里手摆过 player 的话**不覆盖**（同 memory/dont-fix-user-placed-transforms）：
	# 摆在原点才认为是"没摆过"。
	if player != null and player.position == Vector2.ZERO:
		var sp: Array = meta.get("spawn", [0, 0])
		player.position = Vector2(float(sp[0]), float(sp[1]))
	_fill_hint()
	I18n.locale_changed.connect(_on_locale)
	# **子节点的 _ready 比这里早**（Godot 是自底向上跑的），所以手机第一次填
	# 「可进入的房间」那页时 `rooms` 还是空的，会显示"还没有"。
	# 这里读完 JSON 之后主动推一次 —— 数据在楼层这边，就由楼层去通知，
	# 别让手机去猜"楼层准备好了没有"。
	if phone != null and phone.has_method(&"refresh_rooms"):
		phone.call("refresh_rooms")
	var wolf := get_node_or_null(^"wolf")
	if wolf != null and wolf.has_method(&"begin"):
		wolf.call("begin")
	print("[f3] %d 间屋 / %d 段墙   图 %s   出生 %s"
			% [rooms.size(), walls.get_child_count(), str(meta.get("image")),
			   str(player.position if player else Vector2.ZERO)])


func _exit_tree() -> void:
	# autoload 活得比场景久，不断开下次切语言就是一次
	# "call on a previously freed instance"
	if I18n.locale_changed.is_connected(_on_locale):
		I18n.locale_changed.disconnect(_on_locale)


func _on_locale(_code: String) -> void:
	_fill_hint()


## 左下角那块操作提示（用户令 2026-09-03「在屏幕上提示如何打开手机和基础操作」）。
## 文字走 tr() + I18n 字体，**一个字都不烤进贴图**（memory/ui-text-label-i18n）。
func _fill_hint() -> void:
	if hint == null:
		return
	var lines: PackedStringArray = []
	for k: String in HINT_LINES:
		lines.append(tr(k))
	hint.text = "\n".join(lines)
	I18n.apply_font(hint, HINT_SIZE)
	hint.add_theme_color_override("font_color", HINT_COL)


## 举着手机时把提示收掉 —— 手机盖住屏幕左边，两层字叠在一起谁都看不清。
func _process(_delta: float) -> void:
	if hint == null:
		return
	var up := false
	if phone != null and phone.has_method(&"blocks_look"):
		up = bool(phone.call("blocks_look"))
	if hint.visible == up:
		hint.visible = not up


func _load_meta() -> Dictionary:
	if not FileAccess.file_exists(P_META):
		push_error("f3: 没有 %s —— 跑 python art/script/export_f3_meta.py" % P_META)
		return {}
	var f := FileAccess.open(P_META, FileAccess.READ)
	var j := JSON.new()
	if f == null or j.parse(f.get_as_text()) != OK or not (j.data is Dictionary):
		push_error("f3: %s 读不出来" % P_META)
		return {}
	var d: Dictionary = j.data
	rooms = d.get("rooms", [])
	return d


## 地图和黑幕都摆成**左上角对齐世界原点**。
##
## 这样 JSON 里的像素坐标 == 世界坐标，中间不用换算 —— 少一层换算就少一类
## "差半张图"的 bug。Sprite2D 默认是居中的，所以要关掉 centered。
func _fit_map() -> void:
	var img: Array = meta.get("image", [0, 0])
	var sz := Vector2(float(img[0]), float(img[1]))
	if map != null:
		map.centered = false
		map.position = Vector2.ZERO
	if veil != null:
		veil.position = Vector2.ZERO
		veil.size = sz
		veil.color = veil_color
		# 不吃光：它只是图外面那片的黑底，被照亮反而会露出"地图有多大"
		veil.light_mask = 0
	if dark != null:
		dark.color = Color(0, 0, 0)


## 从 JSON 的墙段生成碰撞体 + 光遮挡。
##
## ## 正常情况下这个函数什么都不做
##
## 墙是 `art/script/gen_f3_scene.py` **写进 .tscn 的**（用户令 2026-09-03
## 「碰撞要在引擎里面看得到」）—— 79 个 StaticBody2D 在编辑器里能选、能量、
## 能看见形状。所以 `walls` 底下已经有东西时这里直接返回，绝不动它。
##
## 留着这条代码路径是给两种情况兜底：
##   · 有人手动清空了 walls
##   · 改了几何、重导了 json，但还没重跑 gen_f3_scene.py
## 两种情况下场景照样能玩，只是编辑器里看不见墙 —— 会打一行提示说清楚。
##
## **算法必须跟 gen_f3_scene.py 的 wall_boxes() 一致**，
## 不一致的话"编辑器里看到的"和"跑起来的"就是两回事了。
func _build_walls() -> void:
	if walls.get_child_count() > 0:
		return                        # 场景里已经摆好了（正常路径）
	push_warning("f3: walls 是空的，改成运行时生成 —— "
			+ "编辑器里看不见碰撞体，跑 python art/script/gen_f3_scene.py 补上")
	var segs: Array = meta.get("walls", [])
	var t := wall_px
	for i in segs.size():
		var s: Array = segs[i]
		var a := Vector2(float(s[0]), float(s[1]))
		var b := Vector2(float(s[2]), float(s[3]))
		# 两头各多伸一点点把拐角补严（见 corner_px 的说明）。
		# 短边是墙厚，长边是段长 + corner_px。
		var size := Vector2(absf(b.x - a.x), absf(b.y - a.y))
		if size.x >= size.y:
			size = Vector2(size.x + corner_px, t)
		else:
			size = Vector2(t, size.y + corner_px)
		var mid := (a + b) * 0.5

		var body := StaticBody2D.new()
		body.name = "w%02d" % i
		body.position = mid
		var shp := CollisionShape2D.new()
		var rect := RectangleShape2D.new()
		rect.size = size
		shp.shape = rect
		body.add_child(shp)

		# 遮挡用**同一个矩形** —— 看着挡住和实际挡住必须是同一件事
		var occ := LightOccluder2D.new()
		var poly := OccluderPolygon2D.new()
		var h := size * 0.5
		poly.polygon = PackedVector2Array([
			Vector2(-h.x, -h.y), Vector2(h.x, -h.y),
			Vector2(h.x, h.y), Vector2(-h.x, h.y)])
		poly.closed = true
		occ.occluder = poly
		body.add_child(occ)

		walls.add_child(body)


# ------------------------------------------------------------------ 给别人读
## 某个世界坐标落在哪间屋。回声、剧情、以后的"走进有全景的房间就切第一人称"
## 都要用它。找不到返回空字典（走廊之间的墙缝里就是找不到）。
func room_at(p: Vector2) -> Dictionary:
	for r: Dictionary in rooms:
		var q: Array = r.get("rect", [0, 0, 0, 0])
		if p.x >= float(q[0]) and p.x <= float(q[0]) + float(q[2]) \
				and p.y >= float(q[1]) and p.y <= float(q[1]) + float(q[3]):
			return r
	return {}


## 这间屋有没有渲好的全景（`view` 非空）。现在一间都没有，
## 渲好一间就在 export_f3_meta.py 里把那间的 `view` 填上。
func has_view(r: Dictionary) -> bool:
	return not String(r.get("view", "")).is_empty()


## 狼要的巡逻图（floor3.json 的 `patrol`）。**由这儿转发**，
## 不让狼自己再读一遍 json —— 读两遍就有两份可能不同步的数据。
func patrol_graph() -> Dictionary:
	return meta.get("patrol", {})


## 现在进得去哪些屋 —— 手机「房间」那页直接列这个。
##
## **现算不缓存**：以后渲好一间就填一次 `view` 重导 JSON，
## 缓存的话得记着在某处刷新，而忘了刷新的表现是"渲好了却不在清单里"。
func open_rooms() -> Array:
	var out: Array = []
	for r: Dictionary in rooms:
		if has_view(r):
			out.append(r)
	return out
