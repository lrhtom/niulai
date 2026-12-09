extends Sprite2D

## 挂在 `f5_player/phone/map` 上 —— 手机里那张 5F 平面图
##
## 图本身是 `2d/ui/monitor/map_5f.png`（`art/svg/gen_map_5f.py` 出的，
## **一个中文都没烤进去**）。这个脚本往上面加三样活的东西：
##
##   1. **每间屋的名字** —— 21 块 Label，走 tr()（用户令 2026-09-05）
##   2. **你在哪、朝哪看** —— 当前房间描一圈 + 一颗点 + 一个**视锥**
##      （用户令 2026-09-05：「地图里面脚色要有面向视角方向」）
##   3. **屋名那一行** —— 图下面一条大字，写当前房间叫什么
##
## ## 名字是**自动挑字号 + 自动折行**的，不是手摆的
##
## 2F 那张图 11 间屋、名字是场景里一块块手摆的 Label。5F 有 21 间，
## 最窄的晾晒间在图上只有 97 px 宽 —— 手摆必然有几块溢出去压到隔壁
## （第一版只挂了两块特殊房间的名字，就已经糊在一起了）。
##
## 所以改成算：给每间屋一块跟房间矩形一样大的 Label，开自动折行，
## 再从字号梯子上从大往小试，**挑第一个宽高都塞得进这间屋的**
## （`Font.get_multiline_string_size` 直接量得出来，不用先布局）。
## 换语言、改几何、改房名，都不用回头调版面。
##
## ## 视锥的张角是现算的，不是画死的
##
## 张角 = 相机**当前**在屏幕上看到多少度（`floor2_player.screen_fov()`）。
## 那个数由场景里 `bg` 的缩放决定：缩放 2 是 160 度、缩放 4 是 80 度。
## 画死一个角度的话，玩家把缩放一调，地图上的视锥就开始骗人。
##
## ## 朝向要过两次换算，两次都不能省（抄 2F 的 player_marker.gd）
##
##   1. **图上角度 -> 世界方位**。全景不是正对北渲的 —— 每间屋都转了个角度
##      好让接缝避开门（`build_f5.best_heading`）。所以
##          世界方位 = 图上角度 - heading
##      heading 在 rooms.json 里一间一个。漏了这一步，走廊里明明朝东，
##      地图上的扇形却指着别处。
##   2. **世界方位 -> 屏幕方向**。方位 0 = 正北 = 地图上的**上**（平面图 y 小
##      的那一侧），顺时针为正；Godot 2D 的 y 轴向下、旋转也顺时针，
##      所以方位 b 的方向向量就是 `(sin b, -cos b)`，不用再补角度。
##
## ## 坐标换算
##
## `rooms.json` 顶层的 `map` 段带着出图时的 `ppm` 和 `origin`：
##
##     图上像素 = origin + 米 * ppm
##     本节点局部 = 图上像素 - 图尺寸/2        （Sprite2D 居中）
##
## **不许自己写死 23 和 (52, 62)** —— 那两个数在 `gen_map_5f.py` 里，
## 改了图这边就得跟着改，而对不上是看不出来的（点会稳稳地偏在墙里）。

## 描当前房间用的颜色（琥珀，跟门牌同一套）、那颗点、那个扇形。
const C_HERE := Color(0.910, 0.659, 0.361)
const C_DOT := Color(1.0, 0.86, 0.55)
const C_CONE := Color(0.910, 0.659, 0.361, 0.22)
const C_CONE_EDGE := Color(0.910, 0.659, 0.361, 0.55)

## 房名的颜色：平时是监控图那套青蓝，**当前这间**跳成琥珀，
## 电梯那间是锈红（整张图只有电梯用红，跟烤在图里的那圈红框对上）。
## ---- 鼠标碰到门按钮 -> 图上那一格亮起来（用户令 2026-09-05）----
##
## 「鼠标碰到前进什么地方的按钮后 地图会有方格亮起代表通向位置」，
## 而且「整个项目里面涉及这种点击式移动并且有地图的 全部带上这个功能」。
##
## 为什么值得做：门牌上那行字只说"那边是梦境测试房"，**它在哪儿**还得
## 先在脑子里把平面图对一遍。连起来之后悬停一下就看见"哦，是右上角那间"，
## 一夜下来玩家自己就把房名和格子对上了，之后才谈得上抄近路。
##
## 亮的框就是 `_rect_of()` —— 跟"你在这"用的是同一个矩形（json 里那间屋的
## `rect`），所以亮起来的和图上印着的必然是同一格。
##
## 锁着的门用锈红（跟门牌上那把锁、图上那把锁同色），其余用琥珀 ——
## "按钮什么色，格子就什么色"，不用再学一套。
const C_LINK := Color(0.910, 0.659, 0.361)
const C_LINK_LOCK := Color(0.816, 0.376, 0.290)
const LINK_FILL_A := 0.20
const LINK_EDGE := 2.0
const LINK_TICK := 16.0         ## 四角那截直角括号多长（图上像素）
const LINK_PULSE := 0.9         ## 呼吸周期（秒）—— 比别的都快，是"临时的"

const C_NAME := Color(0.588, 0.804, 0.824)
const C_NAME_HERE := Color(0.960, 0.780, 0.470)
const C_NAME_ELE := Color(0.816, 0.376, 0.290)

## 图下面那行屋名的字号（英文档，中文会被 I18n 换算成 96 那一档）。
const NAME_SIZE := 34

## 图上房名的字号梯子，**从大往小试**。停在 8 是因为再往下
## `I18n.ui_font_size` 也还是把中文夹到 12 px（cjk.ttf 是 12 px 的点阵字，
## 只能整数倍缩放），继续写没有意义。
const SIZE_LADDER: Array[int] = [17, 14, 12, 10, 8]
## 房间矩形四周留多少（图上像素）不给字用 —— 贴着墙线的字读不出来。
const PAD := 5.0

## 那颗点多大（图上像素）。房间最小的才 4.2 x 6.4 m ≈ 97 x 147 px，
## 5 px 的点在里面是"一个人"，再大就成了"一块地"。
const DOT_R := 5.0
## 视锥多长（图上像素）。跟 2F 的 player_marker 同一档。
const CONE_LEN := 34.0
## 视锥太宽的话画出来几乎是半个圆盘，把地图糊掉。超过这个角度就按这个画。
const CONE_MAX_DEG := 120.0

@onready var floor5: Node = get_tree().get_first_node_in_group("f5_floor")

var _here := Rect2()             ## 当前房间在**本节点局部坐标**里的矩形
var _here_c := Vector2.ZERO      ## 当前房间的中心（视锥的顶点）
var _bearing := 0.0              ## 现在朝哪个世界方位（度，0 = 北，顺时针为正）
var _fov := 90.0                 ## 屏幕一次看到多少度
var _name: Label                 ## 图下面那一行
var _tags: Dictionary = {}       ## rid -> Label，图上每间屋一块
var _cam: Node = null            ## floor2_player，问它现在朝哪儿
var _hov_seen := ""              ## 上一帧鼠标压着哪扇门，见 _process


func _ready() -> void:
	if floor5 == null:
		floor5 = _find_floor()
	if floor5 == null:
		push_warning("f5_map: 找不到 Floor5，地图上不会有标记")
		return
	_cam = _find_cam()
	if _cam == null:
		push_warning("f5_map: 找不到看图相机，地图上不会有视锥")
	# **不在这儿建字**（踩过的坑：Godot 的 `_ready` 是自底向上跑的）——
	# 这个节点比场景根 `Floor5` 先 ready，那会儿 `meta` 还是空字典，
	# 房间矩形全是 (0,0,0,0)，21 块 Label 会挤在图的左上角。
	# 改成第一次收到 `room_changed` 再建（那时候 meta 一定读好了）。
	floor5.connect(&"room_changed", _on_room)
	I18n.locale_changed.connect(_on_locale)
	_on_room(String(floor5.get("room")))


func _exit_tree() -> void:
	if I18n.locale_changed.is_connected(_on_locale):
		I18n.locale_changed.disconnect(_on_locale)


func _find_floor() -> Node:
	var n: Node = self
	while n != null:
		if n.has_method(&"info") and n.has_method(&"go"):
			return n
		n = n.get_parent()
	return null


## 找那台看图相机（`code/floor2/floor2_player.gd`）。
##
## **不能只往上走**（2026-09-05 改）：手机为了盖住门按钮，整个搬到了
## 自己那一层 CanvasLayer（见 f5_phone_layer.gd），已经不是相机的子节点了 ——
## 往上走只会走到 Floor5，拿不到相机，视锥就永远不动。
##
## 所以先往上走（万一哪层还是老结构），走不到就从楼层根往下找。
## **认方法不认节点名**：这个脚本要能在别的楼层复用，那边的相机
## 不一定叫 `f5_player`。
func _find_cam() -> Node:
	var n: Node = get_parent()
	while n != null:
		if n.has_method(&"current_yaw") and n.has_method(&"screen_fov"):
			return n
		n = n.get_parent()
	if floor5 != null:
		for c: Node in floor5.find_children("*", "Camera2D", true, false):
			if c.has_method(&"current_yaw") and c.has_method(&"screen_fov"):
				return c
	return null


# ================================================================ 换算
func _map_meta() -> Dictionary:
	var m: Variant = (floor5.get("meta") as Dictionary).get("map")
	return m as Dictionary if m is Dictionary else {}


## 米 -> 本节点局部坐标。
func _to_local(mx: float, my: float) -> Vector2:
	var m := _map_meta()
	var ppm := float(m.get("ppm", 23.0))
	var o: Array = m.get("origin", [52, 62])
	var half := Vector2(float(m.get("w", 960)), float(m.get("h", 760))) * 0.5
	return Vector2(float(o[0]) + mx * ppm, float(o[1]) + my * ppm) - half


func _rect_of(rid: String) -> Rect2:
	var q: Array = floor5.call("info", rid).get("rect", [])
	if q.size() < 4:
		return Rect2()
	var a := _to_local(float(q[0]), float(q[1]))
	var b := _to_local(float(q[2]), float(q[3]))
	return Rect2(a, b - a)


# ================================================================ 文字
## 第一次真正拿到 `meta` 的时候把 21 块房名 + 底下那行建出来。**幂等**。
func _ensure_built() -> void:
	if _name != null:
		return
	if _map_meta().is_empty():
		return
	_build_name()
	_build_tags()


## 图下面那一行：当前房间叫什么。**大字**，是唯一一处不用眯着眼看的读数。
func _build_name() -> void:
	_name = Label.new()
	_name.name = "here_name"
	_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_name.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var h := float(_map_meta().get("h", 760))
	var w := float(_map_meta().get("w", 960))
	_name.position = Vector2(-w * 0.5, h * 0.5 + 6.0)
	_name.size = Vector2(w, 60.0)
	add_child(_name)


## 每间屋一块名字（用户令 2026-09-05：「地图要标记每个房间的名字」）。
##
## Label 的框**就是房间的矩形**（四边各收 PAD），居中 + 自动折行，
## 所以字永远在自己屋里，不会跑到隔壁去。字号是 `_fit()` 挑的。
func _build_tags() -> void:
	var all: Dictionary = (floor5.get("meta") as Dictionary).get("rooms", {})
	for rid: String in all:
		var r := _rect_of(rid)
		if r.size.x <= 0.0:
			continue
		var l := Label.new()
		l.name = "tag_" + rid
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		# **靠底边，不居中**：屋子正中要留给"你在这"那颗点和视锥
		# （标记永远画在屋心）。居中的话，你站的那间屋的名字会被扇形糊住 ——
		# 实测过。顺带也让开了影厅/梦境室烤在正中的那两个符号。
		l.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
		# WORD_SMART：英文按词断、中文按字断。只开 WORD_BOUND 的话
		# 「公共盥洗室」这种没空格的整串断不开，会直接溢出框。
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.clip_text = true
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		l.position = r.position + Vector2(PAD, PAD)
		l.size = r.size - Vector2(PAD, PAD) * 2.0
		add_child(l)
		_tags[rid] = l
	_sync_text()


func _sync_text() -> void:
	var f := I18n.ui_font()
	var here := String(floor5.get("room")) if floor5 != null else ""
	var exit_id := String((floor5.get("meta") as Dictionary).get("exit", "ele"))
	for rid: String in _tags:
		var l: Label = _tags[rid]
		l.text = _room_name(rid)
		_fit(l, f)
		var col := C_NAME
		if rid == here:
			col = C_NAME_HERE
		elif rid == exit_id:
			col = C_NAME_ELE
		l.add_theme_color_override("font_color", col)
	if _name != null and floor5 != null:
		_name.text = _room_name(here)
		_name.add_theme_color_override("font_color", C_HERE)
		_put_font(_name, f, I18n.ui_font_size(NAME_SIZE))


## 从字号梯子上从大往小试，挑第一个**折行之后宽高都塞得进这块框**的。
##
## `get_multiline_string_size` 直接算折行之后的尺寸，不用先让 Label 布局一次 ——
## 布局是下一帧才发生的，那时候再回头调字号就晚了（画面会闪一下）。
##
## 断行标志要跟 Label 的 `AUTOWRAP_WORD_SMART` **对齐**，否则量出来的行数
## 跟真画出来的不是一回事：量的时候断不开、画的时候断开了（或者反过来）。
func _fit(l: Label, f: Font) -> void:
	var fnt := f if f != null else ThemeDB.fallback_font
	var brk := TextServer.BREAK_MANDATORY | TextServer.BREAK_WORD_BOUND \
			| TextServer.BREAK_GRAPHEME_BOUND
	var box := l.size
	var pick := I18n.ui_font_size(SIZE_LADDER[SIZE_LADDER.size() - 1])
	for base: int in SIZE_LADDER:
		var px := I18n.ui_font_size(base)
		var s := fnt.get_multiline_string_size(l.text,
				HORIZONTAL_ALIGNMENT_CENTER, box.x, px, -1, brk)
		if s.x <= box.x and s.y <= box.y:
			pick = px
			break
	_put_font(l, f, pick)


func _put_font(l: Label, f: Font, px: int) -> void:
	# **null 要走 remove 而不是 override(null)**：I18n.ui_font() 返回 null
	# 表示"该用引擎默认字体"，override 一个 null 会被当成"没有字体"。同 phone.gd。
	if f == null:
		l.remove_theme_font_override("font")
	else:
		l.add_theme_font_override("font", f)
	l.add_theme_font_size_override("font_size", px)


## 房名走 `F5_R_<ID>` + tr()（memory/ui-text-label-i18n）。
## 没翻译就退回 JSON 里的中文名，**别把 key 显示出来**。
func _room_name(rid: String) -> String:
	if rid.is_empty():
		return ""
	var key := "F5_R_" + rid.to_upper()
	var txt := tr(key)
	if txt == key:
		txt = String(floor5.call("info", rid).get("name_cn", rid))
	return txt


# ================================================================ 事件
func _on_room(rid: String) -> void:
	_ensure_built()
	_here = _rect_of(rid)
	_here_c = _here.get_center()
	_sync_text()
	queue_redraw()


func _on_locale(_code: String) -> void:
	_sync_text()


## 每帧问一次相机朝哪儿。
##
## **只在地图看得见的时候算**：手机收着的时候 `visible` 是 false
## （phone.gd 的状态机管的），那会儿重画纯属浪费。
##
## 角度没变就不重画 —— 玩家不转头的时候这个节点一帧都不该动。
func _process(_delta: float) -> void:
	if not visible or _cam == null or floor5 == null:
		return
	# 悬停那一格：**换了要重画，亮着的时候每帧都要重画**（它在呼吸）。
	# 这一段必须在下面那个提前 return 之前 —— 站着不动不转头时
	# `_bearing`/`_fov` 都不变，早退的话高亮永远不会出现。
	var hov := _hovered()
	var need: bool = hov != _hov_seen or not hov.is_empty()
	_hov_seen = hov
	var head := float(floor5.call("info", String(floor5.get("room")))
			.get("heading", 0.0))
	# 图上角度 - heading = 世界方位（见文件头那两步换算）
	var b: float = float(_cam.call("current_yaw")) - head
	var fov: float = float(_cam.call("screen_fov"))
	if not need and is_equal_approx(b, _bearing) and is_equal_approx(fov, _fov):
		return
	_bearing = b
	_fov = fov
	queue_redraw()


## 鼠标压着哪扇门（空串 = 没压着）。问 `f5_doors`，不自己判 ——
## 那批按钮的屏幕位置是它每帧算的。
func _hovered() -> String:
	if floor5 == null:
		return ""
	var doors: Variant = floor5.get("doors")
	if not (doors is Node) or not (doors as Node).has_method(&"hovered_to"):
		return ""
	return String((doors as Node).call("hovered_to"))


## 当前房间：描一圈 + 一个视锥 + 中心一颗点。
##
## **用 `_draw()` 不用贴图**：形状是从 json 的矩形和相机的实时角度算出来的，
## 一间屋一个尺寸、每帧一个角度，做成贴图既出不完也跟不上。
func _draw() -> void:
	# **先画悬停那一格**：它比"你在这"低一级，压在下面
	_draw_link()
	if _here.size == Vector2.ZERO:
		return
	draw_rect(_here, Color(C_HERE.r, C_HERE.g, C_HERE.b, 0.14), true)
	draw_rect(_here, C_HERE, false, 2.0)
	# ---- 视锥：从屋心朝当前视线方向摊开，张角 = 屏幕现在看到多少度
	var half := deg_to_rad(minf(_fov, CONE_MAX_DEG) * 0.5)
	var b := deg_to_rad(_bearing)
	var pts := PackedVector2Array([_here_c])
	for i in 12:
		var a := b - half + half * 2.0 * i / 11.0
		# 方位 0 朝上（地图的北）：(sin, -cos)
		pts.append(_here_c + Vector2(sin(a), -cos(a)) * CONE_LEN)
	draw_colored_polygon(pts, C_CONE)
	# 两条边缘线 + 一段弧，把扇形的边界描出来 —— 纯半透明色块在深色地图上
	# 边界很糊，描一下才看得出"视野到这儿为止"（同 2F 的 player_marker）
	draw_polyline(pts.slice(1), C_CONE_EDGE, 1.5)
	draw_line(_here_c, pts[1], C_CONE_EDGE, 1.5)
	draw_line(_here_c, pts[pts.size() - 1], C_CONE_EDGE, 1.5)
	# 点画在最后，盖在扇形顶上
	draw_circle(_here_c, DOT_R, C_DOT)


## 鼠标压着的那扇门，在图上对应的一格。理由见 C_LINK 那段。
##
## 画**填充 + 边框 + 四角括号**三样：这张图底色很暗，单画一条框在手机屏上
## 基本看不见；填充负责"这一块变了"，四角括号负责"这是被选中的一格"
## （跟屏幕上门标那个方框是同一个视觉语言）。
func _draw_link() -> void:
	if floor5 == null:
		return
	var to := _hovered()
	if to.is_empty():
		return
	var box := _rect_of(to)
	if box.size == Vector2.ZERO:
		return
	var locked: bool = bool(floor5.call("is_locked_room", to)) 			and not bool(floor5.call("can_enter", to))
	var c := C_LINK_LOCK if locked else C_LINK
	var k := 0.62 + 0.38 * (0.5 + 0.5 * sin(
			Time.get_ticks_msec() / 1000.0 * TAU / LINK_PULSE))
	draw_rect(box, Color(c.r, c.g, c.b, LINK_FILL_A * k), true)
	draw_rect(box, Color(c.r, c.g, c.b, k), false, LINK_EDGE)
	var t := minf(LINK_TICK, minf(box.size.x, box.size.y) * 0.4)
	var cc := Color(c.r, c.g, c.b, minf(1.0, k + 0.2))
	for sx in [-1.0, 1.0]:
		for sy in [-1.0, 1.0]:
			var o := box.get_center() + Vector2(
					sx * box.size.x * 0.5, sy * box.size.y * 0.5)
			draw_line(o, o - Vector2(sx * t, 0.0), cc, LINK_EDGE + 1.5)
			draw_line(o, o - Vector2(0.0, sy * t), cc, LINK_EDGE + 1.5)
