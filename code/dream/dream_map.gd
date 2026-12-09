extends Sprite2D

## 挂在 `hud_map/map` 上 —— 梦里**常驻**的那张值班室平面图
##
## 用户令 2026-09-05：「+f2-5式的地图」「**使用不需要手机**」「地图可以拖动位置」
## 「地图一开始不显示 白光结束后 在中心出现淡入+缩放特效后移动到左上角」。
## 所以跟 2F/3F/5F 不一样：**不用按空格掏手机**，图挂在左上角，而且**能拖**。
##
## 讲得通：手机是保安的东西。梦里你是那只玩偶，身上没有手机 ——
## 但这栋楼的图纸你比谁都熟，它就在你脑子里。常驻正是这个意思。
##
## 图本身是 `2d/dream/map_b1.png`（`art/svg/gen_map_b1.py` 出的，
## **一个字都没烤进去**）。这个脚本往上面加三样活的东西：
##
##   1. **你在哪、朝哪看** —— 当前机位一圈 + 一颗点 + 一个视锥
##   2. **目标** —— 值班室那一格闪一圈锈红
##   3. **屋名** —— 图上面一行大字，写当前机位叫什么（Label + tr()）
##
## ## 朝向要过三次换算，一次都不能省
##
##   1. **图上角度 -> 局部方位**：全景不是正对某个固定方向渲的，
##      每个机位都按那台 CCTV 的朝向转了一个角度（`build_b1_pano`）。
##          局部方位 = 图上角度 - heading
##      （为什么是减：`cam_pano(heading=θ)` 转的是**相机**，相机看的局部
##       方位是 -θ；所以图上角度 A = L + θ。见 export_dream_meta.door_px。）
##   2. **局部方位 -> 地图方位**：`art/script/b1_doors.py` 定了一条约定 ——
##      **每间屋的局部 +Y 就是地图的北**（那 11 间屋各自独立建、没有共同
##      坐标系，与其去猜不如规定一个）。所以这一步是恒等，什么都不用做。
##   3. **地图方位 -> 屏幕方向**：方位 0 = 正北 = 图上的**上**，顺时针为正；
##      Godot 2D 的 y 轴向下、旋转也顺时针，所以方位 b 的方向向量就是
##      `(sin b, -cos b)`，不用再补角度。（跟 2F 的 player_marker 同一条。）
##
## ## 坐标换算
##
## `rooms.json` 顶层 `map.pos` 里每个机位直接给的就是**这张图上的像素**
## （`gen_map_b1.meta()` 导的），不用再乘 ppm。
##     本节点局部 = 图上像素 - 图尺寸/2        （Sprite2D 居中）

const C_HERE := Color(0.910, 0.659, 0.361)
const C_DOT := Color(1.0, 0.86, 0.55)
const C_CONE := Color(0.910, 0.659, 0.361, 0.22)
const C_CONE_EDGE := Color(0.910, 0.659, 0.361, 0.55)
## 目标那一圈：锈红，跟图上烤好的值班室框、跟门牌上那一颗是同一个色。
const C_TARGET := Color(0.816, 0.376, 0.290)

const R_HERE := 26.0            ## 当前机位那一圈的半径（图上像素）
const R_DOT := 8.0
const R_TARGET := 34.0
const CONE_LEN := 150.0         ## 视锥多长（图上像素）
const CONE_STEPS := 16

## 目标那一圈的呼吸周期（秒）。**慢** —— 它是提醒不是警报。
const PULSE_SEC := 2.4

## ---- 拖动（用户令 2026-09-05）----
##
## 抓手做成**左上角一个直角括号**，跟平板上那张地图（`code/cam_map.gd`）
## 一模一样的做法和一模一样的符号 —— 同一栋楼里"能拖的东西"该长一个样。
##
## **不做成整张图都能拖**：这张图挂在门按钮**上面**一层，整张都吃鼠标的话，
## 图盖住的那一角里的门就点不到了。48x48 的抓手只吃这么大一块。
const GRIP := 48.0
const GRIP_PAD := 7.0
const C_GRIP := Color(0.498, 0.839, 0.776, 1.0)
const C_GRIP_ON := Color(0.914, 0.631, 0.231, 1.0)

## ---- 右下角那个**等比缩放**抓手（用户令 2026-09-05）----
##
## 左上角拖位置、右下角拖大小 —— 跟任何一个窗口一样，不用教。
##
## **等比**：只用一个系数同时乘 x 和 y。非等比缩放会把平面图拉变形，
## 而这张图上"一米就是一米"（跟 2F/3F/4F/5F 同一个 PPM），拉扁了
## 上面的距离感就全错了。
##
## 拖的时候**左上角钉住不动**：这才是"缩放手柄"的含义。Sprite2D 是居中的，
## 改 scale 会往四面一起长，所以每一步都要把 position 补回去（见 `_resize_to`）。
const MIN_SCALE := 0.22         ## 再小房间圆点就糊成一片
const MAX_SCALE := 1.15         ## 再大就盖住大半个屏幕
## 拖出去之后**双击抓手**回到出厂位置。
## 拖丢了（比如拖到屏幕外）总得有个回来的办法，而且跟平板那张图同一个手势。

## ---- 登场三拍（用户令 2026-09-05）----
##
##     开场不显示 -> 白光烧完之后在**画面正中**淡入 + 放大 -> 停一下 -> 飞到左上角
##
## 为什么要这么演：这张图不是 HUD 的一部分，是**她调出来的东西**。
## 正中出现 = "现在给你看这个"，飞到角上 = "记住了，收起来"。
## 直接摆在角上淡入的话，玩家多半根本不会注意到多了一块东西。
##
## 等的是 `dream_floor` 的 `entry_done` 信号，**不是自己数秒** ——
## 入场那四拍的时长（WHITE_IN/HOLD/OUT）是那边的常量，
## 在这儿再抄一份，改一处就会错位。
## 2026-09-06 用户令，前后三条叠起来：
##   「全部图标载入后**不再有停顿然后移动**」-> `INTRO_HOLD` 归零
##   「整体速度提升一倍」               -> 两拍各砍一半（0.85/0.95 -> 0.42/0.48）
##   「**ui 原始大小几乎覆盖全屏**，然后过渡速度添加 +50%」
##                                       -> 亮相时铺满屏幕，两拍再各乘 1/1.5
## （推翻了 2026-09-05 那条「等 0.5 秒就够了」—— 那时候屏上只有这一张图，
##   现在暴露值、电力、信号三块也要挨个进场，每块再赖半秒就太拖了。）
##
## **亮相时铺满屏幕**：这张图不是"角落里多了个控件"，是**她把整栋楼的图纸
## 摊在眼前又收起来**。铺满 -> 收进角落，这一下才交代得清"角上那一小块是什么"。
## 铺到视口的百分之多少（留一点边，别顶到屏幕外沿）。
const INTRO_FILL := 0.92
## **没有"先涨大"那一拍了**（用户令 2026-09-06：「移动前的停顿完全取消」）——
## 起手就在铺满那一档上，第 0 帧开始收。留着只是为了说明它没了。
const INTRO_IN := 0.0
const INTRO_FLY := 0.30         ## **缩放 + 移动一起，0.3 秒走完**（用户令 2026-09-06）
## 在正中停多久。**0 = 不停**（用户令 2026-09-06）：铺满了立刻就收。
const INTRO_HOLD := 0.0

## 图**开始往角上飞**的那一瞬。暴露值那条进度条等这一下才进场
## （用户令 2026-09-06：「地图开始移动就进场」）—— 图让出正中，它接上。
##
## **由这儿发信号，不让别人自己数秒**：上面那三个时长是这个脚本的常量，
## 在别处再抄一份，改一处就会错位（同 `dream_floor.entry_done` 的理由）。
signal intro_moved

## ---- 鼠标碰到出口按钮 -> 图上那一格亮起来（用户令 2026-09-05）----
##
## 「鼠标碰到前进什么地方的按钮后 地图会有方格亮起代表通向位置」。
##
## 为什么这件事值得做：屏幕上那一排门牌只告诉你"那边是报告厅"，
## 但**报告厅在哪儿**得先在脑子里把平面图对一遍。把这两件事连起来之后，
## 悬停一下就直接看见"哦，是左上角那间" —— 玩家第一晚就能把 15 个名字
## 和 15 个格子对上，之后才谈得上"抄近路"。
##
## 亮的那个框是 `gen_map_b1.meta()["rects"]` 给的，也就是**图上画的那间屋
## 本身的墙心矩形**，不是另画一个方块 —— 亮起来的和图上印着的必须是同一格。
## 风管那 4 个机位在图上是一条线、没有"屋"，`meta()` 给它们配了一个 88x88
## 的方框顶上。
##
## 颜色跟门牌那三类一一对应（琥珀房间 / 蓝管子 / 锈红值班室），
## 所以"按钮什么色，格子就什么色"，不用再学一套。
## ---- 图上每间屋的名字（用户令 2026-09-06：「将房间名字放地图」）----
##
## 图本身是**一个字都没烤**的线稿（`art/svg/gen_map_b1.py`），名字全靠这一层
## 现填（Label + tr()，memory/ui-text-label-i18n）。
##
## 只给**那 11 间屋**，不给风管：管子在图上是一条线，"风管 报告厅顶"六个字
## 横在上面会把整条管子盖住；而且保安只看房间，管子那几段挂名字没人用。
##
## 字号按屋子的宽度**现缩**（见 `_fit_tag`）—— 05 厨房在图上只有 236 px 宽，
## 拿跟 02 食堂一样的字号去写会顶出墙外。
const TAG_SIZE := 26
const C_TAG := Color(0.588, 0.804, 0.824, 0.86)
## **保安接下来要看的那几间，名字变红**（用户令同日）。红是这张图上一贯的
## "别过去"（值班室那一格、保安那个监控图案），跟它们同一套。
## 谁该红由 `code/dream/dream_guard.gd` 说了算，这儿只负责画。
const C_TAG_HOT := Color(0.902, 0.310, 0.255, 1.0)

const C_LINK := Color(0.910, 0.659, 0.361)
const C_LINK_VENT := Color(0.40, 0.70, 1.00)
const C_LINK_TARGET := Color(0.816, 0.376, 0.290)
const LINK_FILL_A := 0.20       ## 填充的透明度，压得住底图但不糊掉屋名
const LINK_EDGE := 4.0          ## 边框粗细（图上像素）
const LINK_TICK := 26.0         ## 四角那截直角括号多长
const LINK_PULSE := 0.9         ## 呼吸周期（秒）—— 比目标那一圈快，是"临时的"

@onready var dream: Node = get_tree().get_first_node_in_group("dream_floor")

var _cam: Node = null            ## floor2_player，问它现在朝哪儿
var _doors: Node = null          ## hud/doors，问它鼠标压在哪个出口上
var _tags: Dictionary = {}       ## rid -> Label，图上每间屋一块
var _hot: Dictionary = {}        ## rid -> true，保安预测里的那几间（由保安脚本设）
var _name: Label = null
var _grip: Control = null
var _size_grip: Control = null
var _dragging := false
var _sizing := false
var _hover := false
var _hover_size := false
var _home_scale := Vector2.ONE
var _anchor := Vector2.ZERO      ## 按下那一刻「地图位置 - 鼠标」，见 _on_grip_input
var _home := Vector2.ZERO        ## 场景里摆的那个位置，双击回它


func _ready() -> void:
	centered = true
	if dream == null:
		dream = _find_floor()
	_cam = _find_cam()
	if dream != null:
		_doors = dream.get_node_or_null(^"hud/doors")
		dream.connect("room_changed", Callable(self, "_on_room"))
	I18n.locale_changed.connect(_on_locale)
	_build_name()
	_home_scale = scale
	# **出厂位置也过一遍夹取**：场景里那个坐标是手填的，
	# 万一填得贴边（或者以后换了分辨率），第一次抓上去就会先跳一下。
	_home = _clamp(position)
	position = _home
	_build_grip()
	# **开场先藏起来。** visible=false 而不是只把 alpha 归零：隐藏的节点
	# 连 `_process`/`_draw` 都不跑，白幕那两三秒里省下每帧一次重绘。
	visible = false
	if dream != null:
		_on_room(String(dream.get("room")))
		if dream.has_signal("entry_done"):
			dream.connect("entry_done", Callable(self, "_intro"))
		else:
			_intro()                    # 没有那个信号就别把地图弄丢了


func _exit_tree() -> void:
	if I18n.locale_changed.is_connected(_on_locale):
		I18n.locale_changed.disconnect(_on_locale)


func _find_floor() -> Node:
	return get_tree().get_first_node_in_group("dream_floor")


## 找那台全景相机。**按能力找不按路径找** —— 这个节点挂在 CanvasLayer 底下，
## 跟相机不在同一棵子树里，写死相对路径迟早断（同 f5_map 的做法）。
## 找那台全景相机。**从 `dream_floor` 那个节点往下找，不要用
## `get_tree().current_scene`。**
##
## 这个场景可以被别人当子场景挂起来跑（宣传图探针 `art/script/promo/shot.gd`
## 就是把它实例化进一个 SubViewport），那时候 `current_scene` 是**探针那一屏**，
## 底下根本没有相机 —— 表现是水平仪整条不画，而且一声不吭。
## 认能力不认路径（`current_yaw`），这样相机改名也不会断。
func _find_cam() -> Node:
	var root := get_tree().get_first_node_in_group("dream_floor")
	if root == null:
		root = owner if owner != null else get_tree().current_scene
	if root == null:
		return null
	for c in root.get_children():
		if c.has_method(&"current_yaw"):
			return c
	return null


func _build_name() -> void:
	_name = Label.new()
	_name.name = "room_name"
	_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_name.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_name)
	_apply_font()


func _apply_font() -> void:
	if _name == null:
		return
	I18n.apply_font(_name, 30)
	_name.add_theme_color_override("font_color", C_DOT)


func _on_locale(_code: String) -> void:
	_apply_font()
	_skin_tags()
	if dream != null:
		_on_room(String(dream.get("room")))


func _on_room(rid: String) -> void:
	if _name == null or dream == null:
		return
	# **不在 `_ready` 里建**：这个节点比场景根先 ready（子节点先跑），
	# 那会儿 `meta` 还是空字典，11 块牌子会全挤在图的左上角。
	# 第一次收到 `room_changed` 时 meta 一定读好了。（同 f5_map 那条。）
	_build_tags()
	var key := String((dream.call("info", rid) as Dictionary).get("name_key", ""))
	var txt := tr(key) if not key.is_empty() else rid
	if txt == key:
		txt = rid                       # 还没翻译 -> 退回 id，别显示 key
	_name.text = txt
	_relayout_name()
	queue_redraw()


# ================================================================ 图上的屋名
## 11 块牌子，一间一块。**幂等**，随便调。
func _build_tags() -> void:
	if not _tags.is_empty() or dream == null:
		return
	var m := (dream.get("meta") as Dictionary).get("map", {}) as Dictionary
	var rects := m.get("rects", {}) as Dictionary
	if rects.is_empty():
		return
	var half := _map_size() * 0.5
	for rid_any in rects:
		var rid := String(rid_any)
		if bool(dream.call("is_vent", rid)):
			continue                       # 管子不挂名字，见 TAG_SIZE 那段
		var q: Array = rects[rid]
		if q.size() < 4:
			continue
		var a0 := Vector2(float(q[0]), float(q[1])) - half
		var b0 := Vector2(float(q[2]), float(q[3])) - half
		var l := Label.new()
		l.name = "tag_" + rid
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		l.size = Vector2(b0.x - a0.x, 40.0)
		# **摆在屋心偏下**：屋心那一块留给"你在这"那颗点和保安那个监控图案
		# （`dream_guard` 把图案摆在屋心上方 34 px）。
		l.position = Vector2(a0.x, (a0.y + b0.y) * 0.5 + 6.0)
		add_child(l)
		_tags[rid] = l
	_skin_tags()


## 填字 + 按屋子宽度缩字号 + 上色。换语言、换保安预测都走这一条。
func _skin_tags() -> void:
	var f := I18n.ui_font()
	for rid_any in _tags:
		var rid := String(rid_any)
		var l := _tags[rid] as Label
		if l == null:
			continue
		var key := String((dream.call("info", rid) as Dictionary).get("name_key", ""))
		var txt := tr(key) if not key.is_empty() else rid
		l.text = rid if txt == key else txt
		if f == null:
			l.remove_theme_font_override("font")
		else:
			l.add_theme_font_override("font", f)
		_fit_tag(l, f)
		l.add_theme_color_override("font_color",
				C_TAG_HOT if _hot.has(rid) else C_TAG)


## 一档一档往下缩，直到写得进这间屋的宽度。**缩四档就不缩了** ——
## 再小就成了看不清的一坨，宁可让最长那个名字压到墙线上。
func _fit_tag(l: Label, f: Font) -> void:
	for step in 4:
		var px := I18n.ui_font_size(maxi(8, TAG_SIZE - step * 4))
		l.add_theme_font_size_override("font_size", px)
		if f == null:
			return
		if f.get_string_size(l.text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, px).x 				<= l.size.x - 8.0:
			return


## 哪几间屋的名字要变红。**由 `code/dream/dream_guard.gd` 调** ——
## 决定权在保安那边（他知道自己接下来要看哪儿），这儿只管画。
func set_tags_hot(list: Array) -> void:
	var next: Dictionary = {}
	for rid_any in list:
		next[String(rid_any)] = true
	if next.size() == _hot.size():
		var same := true
		for k in next:
			if not _hot.has(k):
				same = false
				break
		if same:
			return                          # 没变就别每帧重设 theme override
	_hot = next
	for rid_any2 in _tags:
		var rid := String(rid_any2)
		(_tags[rid] as Label).add_theme_color_override("font_color",
				C_TAG_HOT if _hot.has(rid) else C_TAG)


## 名字摆在图的**上沿外面**：压在图上会挡住最上面那两间屋。
## 缩放之后也要重摆 —— 它是子节点，局部坐标不变的话，图一缩它就贴到图上了。
func _relayout_name() -> void:
	if _name == null:
		return
	var sz := _map_size()
	var k := maxf(scale.x, 0.01)
	_name.size = Vector2(sz.x, 48.0 / k)
	_name.position = Vector2(-sz.x * 0.5, -sz.y * 0.5 - 52.0 / k)
	_name.add_theme_font_size_override("font_size",
			int(I18n.ui_font_size(30) / k))


## 登场：正中淡入 + 放大 -> 停一下 -> 飞到左上角。理由见 INTRO_SCALE 那段。
func _intro() -> void:
	var vp := get_viewport()
	var c := (vp.get_visible_rect().size * 0.5) if vp != null else _home
	var s0 := scale
	var big := _fill_scale()
	position = c
	scale = big
	modulate.a = 0.0
	visible = true
	# **一上来就在动，中间没有任何停顿**（用户令 2026-09-06：
	# 「移动前的停顿完全取消」）。没有「先涨大再飞」那一拍了 ——
	# 直接从铺满屏幕那一档开始收，缩放、位移、透明度三条一起走完 0.3 秒。
	#
	# 透明度 0 -> 1 跨的就是这同一段（用户令：「一开始透明度百分之百，
	# 缩小到正常大小之后透明度为 0」—— 说的是**透明度**）：铺满那一瞬只是
	# 一层影子，越往角落收越实，落位那一刻正好实到底。
	intro_moved.emit()      # **开始移动就是现在** —— 别的界面等这一下接力
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(self, "modulate:a", 1.0, INTRO_FLY).set_trans(Tween.TRANS_SINE)
	tw.tween_property(self, "position", _home, INTRO_FLY) \
			.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	tw.tween_property(self, "scale", s0, INTRO_FLY) \
			.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)


# ================================================================ 拖动
func _build_grip() -> void:
	_grip = Control.new()
	_grip.name = "drag_grip"
	_grip.mouse_filter = Control.MOUSE_FILTER_STOP
	_grip.mouse_default_cursor_shape = Control.CURSOR_MOVE
	_grip.gui_input.connect(_on_grip_input)
	_grip.mouse_entered.connect(_set_hover.bind(true))
	_grip.mouse_exited.connect(_set_hover.bind(false))
	add_child(_grip)

	_size_grip = Control.new()
	_size_grip.name = "size_grip"
	_size_grip.mouse_filter = Control.MOUSE_FILTER_STOP
	_size_grip.mouse_default_cursor_shape = Control.CURSOR_FDIAGSIZE
	_size_grip.gui_input.connect(_on_size_input)
	_size_grip.mouse_entered.connect(_set_hover_size.bind(true))
	_size_grip.mouse_exited.connect(_set_hover_size.bind(false))
	add_child(_size_grip)
	_sync_grips()


## 两个抓手的位置和大小。**要跟着 scale 走**：它们是这张图的子节点，
## 图缩小一半，抓手在屏幕上也会小一半 —— 所以局部尺寸要除以 scale，
## 屏幕上才恒定是 GRIP 那么大（缩到 0.22 时抓手仍然点得中）。
func _sync_grips() -> void:
	var half := _map_size() * 0.5
	var k := maxf(scale.x, 0.01)
	var g := Vector2(GRIP, GRIP) / k
	if _grip != null:
		_grip.position = -half
		_grip.size = g
	if _size_grip != null:
		_size_grip.position = half - g
		_size_grip.size = g


func _set_hover(on: bool) -> void:
	_hover = on
	queue_redraw()


func _set_hover_size(on: bool) -> void:
	_hover_size = on
	queue_redraw()


## 右下角抓手：等比缩放，**左上角钉住**。
##
## 双击复位到出厂大小 —— 跟左上角那个抓手的双击是同一个手势。
func _on_size_input(e: InputEvent) -> void:
	var mb := e as InputEventMouseButton
	if mb != null:
		if mb.button_index != MOUSE_BUTTON_LEFT:
			return
		if mb.double_click:
			_sizing = false
			_resize_to(_home_scale.x)
		else:
			_sizing = mb.pressed
		queue_redraw()
		_size_grip.accept_event()
	elif _sizing and e is InputEventMouseMotion:
		# 鼠标现在在屏幕上的位置 = 新的右下角。左上角是固定的那一点，
		# 两者之差除以贴图原始尺寸就是新的倍数；x/y 两个比值取平均 = 等比。
		var br := _size_grip.get_global_transform() * (e as InputEventMouse).position
		var tl := position - _map_size() * scale * 0.5
		var d := br - tl
		var ms := _map_size()
		_resize_to((d.x / ms.x + d.y / ms.y) * 0.5)
		_size_grip.accept_event()


## 把整张图缩放到 `k` 倍，**左上角不动**。
func _resize_to(k: float) -> void:
	k = clampf(k, MIN_SCALE, MAX_SCALE)
	var ms := _map_size()
	var tl := position - ms * scale * 0.5      # 缩放前的左上角
	scale = Vector2(k, k)
	position = _clamp(tl + ms * scale * 0.5)   # 补回去，左上角落回原处
	_sync_grips()
	_relayout_name()
	queue_redraw()


## 抓手上的鼠标事件。
##
## 记的是「地图位置 - 鼠标」而不是每帧的位移量：中途丢一两个移动事件、
## 或者位置被 `_clamp` 夹住，都不会累积出偏移（同 cam_map 的做法）。
func _on_grip_input(e: InputEvent) -> void:
	var mb := e as InputEventMouseButton
	if mb != null:
		if mb.button_index != MOUSE_BUTTON_LEFT:
			return
		if mb.double_click:
			_dragging = false
			position = _home
			_resize_to(_home_scale.x)
		else:
			_dragging = mb.pressed
			if _dragging:
				_anchor = position - _at(mb)
		queue_redraw()
		_grip.accept_event()
	elif _dragging and e is InputEventMouseMotion:
		position = _clamp(_anchor + _at(e as InputEventMouse))
		_grip.accept_event()


## 事件自带的坐标 -> 跟 `position` 同一个坐标系（CanvasLayer 的屏幕空间）。
##
## 用 `e.position` 而不是 `get_global_mouse_position()`：gui_input 收到的是
## 抓手的局部坐标，顺着 `get_global_transform()` 换回去是精确的，
## 也不用管这张图被缩到了多少。
func _at(e: InputEventMouse) -> Vector2:
	return _grip.get_global_transform() * e.position


## 把地图夹回屏幕里。**整张图必须留在屏幕内，一个角都不许拖出去**
## （用户令 2026-09-05）。
##
## 第一版只保证"至少留一个抓手在屏幕里"，于是可以把图拖得只剩一条边 ——
## 那时候它既看不清也用不上，等于把这块 UI 弄丢了。
##
## 上边还要多留一条：屋名那行 Label 挂在图的**上沿外面**
## （`_relayout_name`），只按图的包围盒夹的话，名字会被顶出屏幕。
##
## 图比屏幕还大的那个轴（缩放拉到 MAX_SCALE 时可能发生）：lo 会大于 hi，
## clampf 的下限大于上限是未定义的，所以那种情况退化成**居中**。
func _clamp(p: Vector2) -> Vector2:
	var vp := get_viewport()
	if vp == null:
		return p
	var s := vp.get_visible_rect().size
	var half := _map_size() * scale * 0.5
	var name_pad := 56.0            # 屋名那行占的高度（跟 _relayout_name 对齐）
	var lo := Vector2(half.x, half.y + name_pad)
	var hi := Vector2(s.x - half.x, s.y - half.y)
	return Vector2(
		(s.x * 0.5) if lo.x > hi.x else clampf(p.x, lo.x, hi.x),
		(s.y * 0.5) if lo.y > hi.y else clampf(p.y, lo.y, hi.y))


## 铺满屏幕那一档的 scale。取宽高两个比值里**小的那个** ——
## 大的那个会让另一边顶出屏幕外面。
func _fill_scale() -> Vector2:
	var vp := get_viewport()
	var v := vp.get_visible_rect().size if vp != null else Vector2(2560, 1600)
	var sz := _map_size()
	var k := minf(v.x * INTRO_FILL / maxf(sz.x, 1.0),
			v.y * INTRO_FILL / maxf(sz.y, 1.0))
	return Vector2(k, k)


func _map_size() -> Vector2:
	return texture.get_size() if texture != null else Vector2(920, 1120)


## 上一帧的 scale，用来发现"scale 被别人改了"（登场那段 tween 就在改）。
var _scale_seen := Vector2.ZERO


func _process(_dt: float) -> void:
	# 登场那两段 tween 直接写 `scale`，绕过了 `_resize_to` —— 所以这儿要盯着，
	# 一变就把两个抓手和那行名字重新摆一遍。比在 tween 上挂 step 回调省事。
	if not scale.is_equal_approx(_scale_seen):
		_scale_seen = scale
		_sync_grips()
		_relayout_name()
	queue_redraw()                      # 视锥每帧都在转


func _draw() -> void:
	if dream == null or texture == null:
		return
	var meta := dream.get("meta") as Dictionary
	var m := meta.get("map", {}) as Dictionary
	var pos := m.get("pos", {}) as Dictionary
	var half := _map_size() * 0.5
	var rid := String(dream.get("room"))

	# ---- 鼠标压着哪个出口，就把那一格点亮（画在最底下，别盖住"你在这"）
	_draw_link(m, half)

	# ---- 目标：值班室，一圈会呼吸的锈红
	var tgt: Variant = m.get("office")
	if tgt is Array and (tgt as Array).size() == 2:
		var tp := Vector2(float(tgt[0]), float(tgt[1])) - half
		var k := 0.55 + 0.45 * (0.5 + 0.5 * sin(
				Time.get_ticks_msec() / 1000.0 * TAU / PULSE_SEC))
		draw_arc(tp, R_TARGET, 0.0, TAU, 40,
				Color(C_TARGET.r, C_TARGET.g, C_TARGET.b, k), 3.0, true)

	var p: Variant = pos.get(rid)
	if not (p is Array and (p as Array).size() == 2):
		return
	var here := Vector2(float(p[0]), float(p[1])) - half

	# ---- 视锥：先算地图方位，再画。三次换算见文件头。
	if _cam != null:
		var r: Dictionary = dream.call("info", rid)
		var head := float(r.get("heading", 0.0))
		# 局部 +Y = 地图北（见文件头第 2 步），所以局部方位就是地图方位。
		var b := deg_to_rad(float(_cam.call("current_yaw")) - head)
		var fov := deg_to_rad(float(_cam.call("screen_fov")))
		var pts := PackedVector2Array([here])
		for i in CONE_STEPS + 1:
			var a := b - fov * 0.5 + fov * float(i) / float(CONE_STEPS)
			pts.append(here + Vector2(sin(a), -cos(a)) * CONE_LEN)
		draw_colored_polygon(pts, C_CONE)
		draw_line(pts[0], pts[1], C_CONE_EDGE, 2.0, true)
		draw_line(pts[0], pts[pts.size() - 1], C_CONE_EDGE, 2.0, true)

	# ---- 你在这
	draw_arc(here, R_HERE, 0.0, TAU, 32, C_HERE, 3.0, true)
	draw_circle(here, R_DOT, C_DOT)
	_draw_grip()


## 鼠标压着的那个出口，在图上对应的一格。
##
## 画**填充 + 边框 + 四角括号**三样：暗底图上单画一条框在缩到 0.22 倍时
## 基本看不见，填充负责"这一块变了"，四角括号负责"这是被选中的一格"
## （跟屏幕上门标那个方框是同一个视觉语言）。
func _draw_link(m: Dictionary, half: Vector2) -> void:
	if _doors == null or not _doors.has_method(&"hovered_to"):
		return
	var to := String(_doors.call("hovered_to"))
	if to.is_empty():
		return
	var is_target: bool = bool(dream.call("is_target", to))
	var r: Variant = (m.get("office_rect") if is_target
			else (m.get("rects", {}) as Dictionary).get(to))
	if not (r is Array and (r as Array).size() == 4):
		return
	var a := Vector2(float(r[0]), float(r[1])) - half
	var b := Vector2(float(r[2]), float(r[3])) - half
	var box := Rect2(a, b - a)

	var c := C_LINK_TARGET if is_target else (C_LINK_VENT
			if bool(dream.call("is_vent", to)) else C_LINK)
	var k := 0.62 + 0.38 * (0.5 + 0.5 * sin(
			Time.get_ticks_msec() / 1000.0 * TAU / LINK_PULSE))
	draw_rect(box, Color(c.r, c.g, c.b, LINK_FILL_A * k), true)
	draw_rect(box, Color(c.r, c.g, c.b, k), false, LINK_EDGE)
	# 四角括号：每个角两道，往框里画
	var t := minf(LINK_TICK, minf(box.size.x, box.size.y) * 0.4)
	var cc := Color(c.r, c.g, c.b, minf(1.0, k + 0.2))
	for sx in [-1.0, 1.0]:
		for sy in [-1.0, 1.0]:
			var o := box.get_center() + Vector2(
					sx * box.size.x * 0.5, sy * box.size.y * 0.5)
			draw_line(o, o - Vector2(sx * t, 0.0), cc, LINK_EDGE + 2.0)
			draw_line(o, o - Vector2(0.0, sy * t), cc, LINK_EDGE + 2.0)


## 左上角那个直角括号 —— "这儿能拖"。跟平板上那张地图同一个符号。
## Sprite2D 先把贴图画完才轮到 `_draw()`，所以这里画的东西叠在地图上面。
func _draw_grip() -> void:
	var o := -_map_size() * 0.5 + Vector2(GRIP_PAD, GRIP_PAD)
	var l := (GRIP - GRIP_PAD * 2.0) / maxf(scale.x, 0.01)
	var live := _dragging or _hover
	var c := C_GRIP_ON if live else C_GRIP
	var w := 5.0 if live else 3.0
	draw_line(o + Vector2(0.0, l), o, c, w)
	draw_line(o, o + Vector2(l, 0.0), c, w)
	# 右下角那个**反过来的**括号 = 缩放手柄。再补两道斜杠，
	# 跟"移动"那个角区分开 —— 光靠位置分辨，第一次上手会点错。
	var o2 := _map_size() * 0.5 - Vector2(GRIP_PAD, GRIP_PAD) / maxf(scale.x, 0.01)
	var live2 := _sizing or _hover_size
	var c2 := C_GRIP_ON if live2 else C_GRIP
	var w2 := 5.0 if live2 else 3.0
	draw_line(o2 - Vector2(0.0, l), o2, c2, w2)
	draw_line(o2, o2 - Vector2(l, 0.0), c2, w2)
	for i in 2:
		var d := (14.0 + i * 9.0) / maxf(scale.x, 0.01)
		draw_line(o2 - Vector2(d, 0.0), o2 - Vector2(0.0, d), c2, w2 * 0.6)
