extends Sprite2D

## 挂在 `f2_player/phone/map` 上 —— 手机地图上那些字的**运行时部分**
##
## 管三件跑起来才知道的事：
##
##   1. **填翻译** —— 场景里那份中文只是预览，`tr()` 按当前语言重新填一遍
##   2. **按语言降字号** —— 同一间屋，中文放得下、英文放不下（见 `_pick_size`）
##   3. **两间屋能点** —— 经理室 / 维修室（用户令 2026-09-01），点了在地图下面
##      出这间屋的简介
##
## 节点本身、位置、大小、缩放、字体、颜色**全在 floor2.tscn 里**
## （房间名那 14 块由 `art/script/gen_f2_map_labels.py` 生成），在 Godot 编辑器
## 里打开场景就能看见成品的样子。
##
## ## 为什么不由脚本 add_child（用户令 2026-08-31）
##
## 原来这些是 `_ready` 里现建的。跑起来没问题，但**在编辑器里根本看不见** ——
## 打开 floor2.tscn 手机屏幕是空的，想挪一块牌子、想看排版对不对，
## 只能跑一遍游戏截图。现在节点是场景的一部分，所见即所得。
##
## 代价是**场景和 doors.json 得对得上**：房间改了要重跑生成器。
## 对不上这里会点名报出来（哪块牌子没有），不会安静地少一块。
##
## ## 字体为什么是 cjk.ttf（两种语言都是）
##
## 工程的界面字是「英文 term5x7@56 ↔ 中文 cjk.ttf@96」这一对（见 i18n.gd）。
## **这里破例**：term5x7 是位图字、只有 56 这一档能用（往下缩就糊），
## 而地图上最窄的一间屋只有 67 屏幕像素宽 —— 56 的字放两个就出界。
## cjk.ttf 原生 12 px，12 / 24 / 36 都是整数倍、都清晰，还带全套 ASCII。
##
## 字体本身写在场景里，这个脚本只在需要时改**字号**。

const META := "res://2d/f2/doors.json"

## 字号（= 屏幕像素：场景里每块牌子的 scale 已经把 map 的 0.805 抵消掉了）。
## **必须跟 gen_f2_map_labels.py 里的常量一致** —— 那边是照着 SIZE 排的版面。
const SIZE := 24
const SIZE_SMALL := 12

## 名字比屋子宽多少倍以内还算能看。
##
## 平面图上房间名稍微溢出小房间是常态：图是深底细线，名字压到隔壁走廊上
## 照样读得清，反倒是缩成一半看不见。
##
## **1.25 是量出来的，不是拍的**。先试过 1.8，英文那版直接糊成
## "MAINTENANCEOFFICE E" —— 维修室(89 px 宽)和东办公室(141 px)两块牌子中心
## 只隔 114 px，而 "MAINTENANCE" 一个词就 132 px，正好首尾相接。
## 收到 1.25 之后英文只有五间窄屋降到 12，其余七间保持 24；
## 中文因为字短，十二间全是 24。
const OVERFLOW_OK := 1.25

## 地图底下那两行的节点名 + 小字标题的 key。
const HERE_CAP := "here_cap"
const HERE_NAME := "here_name"
const HERE_KEY := "F2_HERE"

## ## 能点的房间（用户令 2026-09-01）
##
## key = doors.json 里的房间 id，值 = 简介的翻译 key。**加一间就加一行**，
## 场景里那块 `lbl_<id>` 会自动变成能点的（染琥珀、光标变小手、接上点击）。
##
## 为什么只有这两间：它们是 2F 唯一有**玩法**的房间 —— 维修室里有修复面板
## 能修器具，经理室里有蛇玩偶。别的屋进去就是看看，没什么可介绍的。
##
## 简介本身**不写在这儿**，写在 i18n/ui.csv（界面文字一律走 tr()，
## 见 memory/ui-text-label-i18n）。
const NOTES := {
	"mgr": "F2_NOTE_MGR",
	"fix": "F2_NOTE_FIX",
}
## 简介那两行的节点名，和"还没点任何房间"时的提示语。
const NOTE_NAME := "note_name"
const NOTE_BODY := "note_body"
const NOTE_HINT := "F2_NOTE_HINT"

## 能点的房间用**琥珀**，跟"当前位置"那行同色 —— 整张图上青蓝是墙、锈红是电梯，
## 琥珀是留给"跟玩家有关系的东西"的。悬停再提亮一档。
const COL_HOT := Color(0.910, 0.659, 0.361)
const COL_HOT_HI := Color(1.0, 0.878, 0.706)
## 简介正文：有内容时用青，没点东西时那句提示用暗青（跟 here_cap 同色）。
const COL_BODY := Color(0.588, 0.804, 0.824)
const COL_DIM := Color(0.290, 0.408, 0.431)

## ---- 鼠标碰到箭头 -> 图上那一格亮起来（用户令 2026-09-05）----
##
## 「鼠标碰到前进什么地方的按钮后 地图会有方格亮起代表通向位置」，
## 而且「整个项目里面涉及这种点击式移动并且有地图的 全部带上这个功能」。
##
## 2F 的箭头上**没有房名**（它就是一个箭头），所以这一层比别处更需要：
## 不亮格子的话，玩家只知道"往那边走"，不知道往那边是哪儿。
##
## 亮的框来自 doors.json 的 `map_px` + `map_size`（渲染时实测导出的），
## 跟场景里那 14 块房名牌是同一份数据，所以框和名字必然对齐。
## 颜色用琥珀 —— 跟地图上"能点的那两间"（COL_HOT）同色。
const COL_LINK := Color(0.910, 0.659, 0.361)
const LINK_FILL_A := 0.20
const LINK_EDGE := 2.0
const LINK_TICK := 12.0
const LINK_PULSE := 0.9
## 地图贴图的一半尺寸（本节点是居中的 Sprite2D）。
## **不写死 (460, 280)**：`texture.get_size()` 是同一个事实的唯一来源，
## 以后换一张更大的平面图也不用改这儿。

var _here_key := ""
## 现在点开的是哪一间（doors.json 的房间 id）；空 = 还没点。
var _picked := ""
## 能点的那几块牌子，id -> Label。切语言要重新染色，所以留着引用。
var _hot: Dictionary = {}
## doors.json 里的 rooms 段，`_apply()` 读一次留着 —— 简介那行要拿它查房间名。
var _rooms: Dictionary = {}
var _walk: Node = null           ## floor2 的根（walk.gd），问它鼠标压在哪个箭头上
var _hov_seen := ""              ## 上一帧压着哪一格，见 _process


func _ready() -> void:
	_apply()
	_apply_here()
	_apply_note()
	_walk = _find_walk()
	I18n.locale_changed.connect(_on_locale)


## 找 2F 的根（`walk.gd`）。**认能力不认路径**：这块地图挂在手机上、
## 手机挂在相机上，路径长而且以后还会挪（5F 那张就因为要盖住门按钮搬过家）。
func _find_walk() -> Node:
	var n: Node = get_parent()
	while n != null:
		if n.has_method(&"hovered_code"):
			return n
		n = n.get_parent()
	return null


func _on_locale(_code: String) -> void:
	_apply()
	_apply_here()
	_apply_note()


## 玩家现在在哪间屋（传翻译 key）。由 player_marker 在换屋时调。
##
## **可能在 _ready 之前就被调到** —— player_marker 是本节点的子节点，
## 子节点先 ready。所以这里只记下来，`_ready` 再补一次。
func set_here(key: String) -> void:
	_here_key = key
	if is_node_ready():
		_apply_here()


## 十二块房间名：填翻译 + 该降的降一档 + 能点的接上点击。
func _apply() -> void:
	var meta := _read()
	if meta.is_empty():
		return
	_rooms = meta.get("rooms", {})
	var miss: Array[String] = []
	var shrunk: Array[String] = []
	for rid: String in _rooms:
		var lb := get_node_or_null(NodePath("lbl_" + rid)) as Label
		if lb == null:
			miss.append(rid)
			continue
		var r: Dictionary = _rooms[rid]
		lb.text = tr(String(r.get("name_key", "")))
		var fs := _pick_size(lb)
		lb.add_theme_font_size_override("font_size", fs)
		if fs != SIZE:
			shrunk.append(rid)
		if NOTES.has(rid):
			_wire_note(rid, lb)
	if not miss.is_empty():
		push_error("map_labels: 场景里缺这几块名字牌：%s —— 跑 art/script/gen_f2_map_labels.py --write"
				% " ".join(miss))
	var no_hot: Array[String] = []
	for rid2: String in NOTES:
		if not _hot.has(rid2):
			no_hot.append(rid2)
	if not no_hot.is_empty():
		push_error("map_labels: NOTES 里有 %s，可地图上没有对应的牌子 —— 点不着"
				% " ".join(no_hot))
	print("[map_labels] %d 块名字牌（场景里摆好的）%s  能点的：%s"
			% [_rooms.size() - miss.size(),
			   "" if shrunk.is_empty()
			   else "  窄屋降到 %d：%s" % [SIZE_SMALL, " ".join(shrunk)],
			   " ".join(_hot.keys())])


## 把一块房间名牌变成能点的。
##
## **只接一次**：`_apply()` 每次切语言都会跑一遍，重复 connect 会让一次点击
## 触发两回。用一个 meta 当标记 —— 不能拿 `is_connected` 判，因为绑了参数的
## Callable 每次 `bind()` 出来都是新对象，`is_connected` 永远返回 false。
##
## `mouse_filter` / 小手光标写在场景里（那是"这块牌子的性质"，属于版面），
## 颜色在这儿管，因为悬停要来回换。
func _wire_note(rid: String, lb: Label) -> void:
	_hot[rid] = lb
	_tint(rid)
	if lb.has_meta(&"wired"):
		return
	lb.set_meta(&"wired", true)
	if lb.mouse_filter == Control.MOUSE_FILTER_IGNORE:
		push_warning("map_labels: lbl_%s 的 mouse_filter 是 IGNORE，点不着 —— 场景里改成 STOP" % rid)
	lb.gui_input.connect(_on_note_input.bind(rid))
	lb.mouse_entered.connect(_tint.bind(rid, true))
	lb.mouse_exited.connect(_tint.bind(rid, false))


func _tint(rid: String, hover := false) -> void:
	var lb: Label = _hot.get(rid)
	if lb == null:
		return
	# 点开的那一间**一直亮着**，不只在悬停时亮 —— 简介写着哪间屋，
	# 地图上就该有一处对得上，否则读完简介找不回是哪间。
	lb.add_theme_color_override("font_color",
			COL_HOT_HI if (hover or rid == _picked) else COL_HOT)


## 只认左键按下。**`accept_event` 走 viewport** —— 这个脚本挂在 Sprite2D 上，
## 没有 Control 的 accept_event()。不吃掉的话点击会继续往下传，
## 底下正好是手机的 input_block，虽然它什么都不做，但白跑一趟。
func _on_note_input(ev: InputEvent, rid: String) -> void:
	var mb := ev as InputEventMouseButton
	if mb == null or not mb.pressed or mb.button_index != MOUSE_BUTTON_LEFT:
		return
	var was := _picked
	# 再点一次同一间 = 收起来。地图很小，简介占着下半屏，得给条退路。
	_picked = "" if rid == was else rid
	_apply_note()
	for k: String in _hot:
		_tint(k)
	get_viewport().set_input_as_handled()
	print("[map_labels] 点了 %s -> %s" % [rid, "收起" if _picked.is_empty() else "展开"])


## 地图**底下**那两行「当前位置」。
##
## 地图上每间屋的名字牌很小（24 px），十二块挤在一张 740 px 宽的图上，
## 扫一眼看不出自己在哪 —— 点和视锥指得出位置，但读不出**名字**。
## 所以在图下面单独写一行大的。
func _apply_here() -> void:
	var cap := get_node_or_null(NodePath(HERE_CAP)) as Label
	var nm := get_node_or_null(NodePath(HERE_NAME)) as Label
	if cap == null or nm == null:
		push_error("map_labels: 场景里没有 %s / %s —— 跑 art/script/gen_f2_map_labels.py --write"
				% [HERE_CAP, HERE_NAME])
		return
	cap.text = tr(HERE_KEY)
	if not _here_key.is_empty():
		nm.text = tr(_here_key)


## 再底下那两行「房间简介」。没点任何房间时只留一句提示。
func _apply_note() -> void:
	var nm := get_node_or_null(NodePath(NOTE_NAME)) as Label
	var bd := get_node_or_null(NodePath(NOTE_BODY)) as Label
	if nm == null or bd == null:
		push_error("map_labels: 场景里没有 %s / %s，房间简介出不来" % [NOTE_NAME, NOTE_BODY])
		return
	if _picked.is_empty() or not NOTES.has(_picked):
		nm.text = ""
		bd.text = tr(NOTE_HINT)
		bd.add_theme_color_override("font_color", COL_DIM)
		return
	var r: Dictionary = _rooms.get(_picked, {})
	nm.text = tr(String(r.get("name_key", "")))
	bd.text = tr(String(NOTES[_picked]))
	bd.add_theme_color_override("font_color", COL_BODY)


## 这块牌子放不放得下 SIZE 那一档。
##
## **量的是「按屋子宽度折行之后有多宽」**，不是整行宽、也不是最长那个词。
##
## · 整行宽不对：能折行的名字（"BREAK ROOM"）折完就窄了，按整行判会白降一档。
## · 最长的词也不对：中文没有空格，整串会被当成一个词 —— "中央路口" 会被判成
##   96 px 放不下，可 TextServer 明明能在汉字之间断成两行 48 px。
##   第一版就是这么写的，中文那版跟着英文一起降档，白缩了一半。
##
## 屋子有多宽 = Label 自己的宽（场景里就是按屋宽给的）。
## 字体也从场景里取，这个脚本不认路径 —— 换字体只要在编辑器里换，不用改代码。
func _pick_size(lb: Label) -> int:
	var f := lb.get_theme_font(&"font")
	if f == null:
		return SIZE
	var avail: float = lb.size.x
	var w: float = f.get_multiline_string_size(
			lb.text, HORIZONTAL_ALIGNMENT_CENTER, avail, SIZE).x
	return SIZE if w <= avail * OVERFLOW_OK else SIZE_SMALL


func _read() -> Dictionary:
	if not FileAccess.file_exists(META):
		push_error("map_labels: 没有 %s，先跑 art/script/export_f2_meta.py" % META)
		return {}
	var fa := FileAccess.open(META, FileAccess.READ)
	var j := JSON.new()
	if fa == null or j.parse(fa.get_as_text()) != OK or not (j.data is Dictionary):
		push_error("map_labels: %s 读不出来" % META)
		return {}
	return j.data


# ================================================================ 通向哪一格
## 鼠标压着的箭头通向哪间屋（doors.json 的房间 id，空串 = 没压着）。
##
## `walk.gd` 报回来的是**地图编号**（"03"），这儿翻成房间 id ——
## 两套编号的桥在 doors.json 自己的 `code` 字段上，不用另写一张表。
func _hovered_rid() -> String:
	if _walk == null:
		return ""
	var code := String(_walk.call("hovered_code"))
	if code.is_empty():
		return ""
	for rid: String in _rooms:
		if String((_rooms[rid] as Dictionary).get("code", "")) == code:
			return rid
	return ""


## 一间屋在这块地图上占的方框（本节点局部坐标）。
## 本节点是居中的 Sprite2D，所以要减掉半张图 —— 跟 `player_marker`
## 那张表里 `locations` 的算法是同一条。
func _rect_of(rid: String) -> Rect2:
	var r: Dictionary = _rooms.get(rid, {})
	var p: Array = r.get("map_px", [])
	var sz: Array = r.get("map_size", [])
	if p.size() < 2 or sz.size() < 2:
		return Rect2()
	var half := (texture.get_size() * 0.5) if texture != null else Vector2(460, 280)
	var c := Vector2(float(p[0]), float(p[1])) - half
	var s := Vector2(float(sz[0]), float(sz[1]))
	return Rect2(c - s * 0.5, s)


func _process(_dt: float) -> void:
	if not visible:
		return
	# 亮着的时候每帧重画（它在呼吸），换了也要重画。
	var hov := _hovered_rid()
	if hov.is_empty() and _hov_seen.is_empty():
		return
	_hov_seen = hov
	queue_redraw()


## Sprite2D 先把地图画完才轮到 `_draw()`，所以这一格叠在图上、
## 又在那 14 块房名牌（子节点）之下 —— 正是它该在的层。
func _draw() -> void:
	var rid := _hovered_rid()
	if rid.is_empty():
		return
	var box := _rect_of(rid)
	if box.size == Vector2.ZERO:
		return
	var k := 0.62 + 0.38 * (0.5 + 0.5 * sin(
			Time.get_ticks_msec() / 1000.0 * TAU / LINK_PULSE))
	var c := COL_LINK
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
