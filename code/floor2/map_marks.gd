extends Node2D

## 挂在 fix_room.tscn 的 `.../page_sonar/map/dot_local` 上 ——
## 把云雀地图上那 13 个**数字**换成**房间名**（用户令 2026-09-01）
##
## ## 名字是**算出来的**，不是抄一张表
##
## 场景里那 13 块 Label 叫 `01`..`13`，但它们**不是** doors.json 里的房间代号：
## 用户是照蛇的路径图编的号，跟房间号对不上（比如标记 `01` 落在
## 代号 06 的经理办公室里）。硬抄一张 `"01" -> "F2_N06"` 的表的话，
## 以后在编辑器里挪一下标记，表就悄悄错了，而且**不会报错**。
##
## 所以这里按**离哪间屋的中心最近**现算，doors.json 的 `map_px` 是唯一事实。
## 挪标记 -> 名字自动跟着变。开机会把 13 条映射连距离一起打出来，
## 距离特别大的一眼看得出来（那说明标记摆到房间外面去了）。
##
## ## 一间屋有两三个标记，但只写**一次**名字
##
## 走廊西 / 中央路口 / 走廊东 各自被切成了两三个路径节点（长走廊本来就该有
## 几个途经点）。每个都写名字的话，底下那一排会变成
## 「走廊 西 · 走廊 西 · 中央路口 · 走廊 东 · 走廊 东」—— 五个名字挤在一起、
## 互相压着、还把中间那几道竖墙全糊住，正是用户说的"挡住线条"。
##
## 所以**同一间屋只给离屋子中心最近的那个标记写名字**，其余的留空。
## 蛇照样一格一格爬过去（路径没变），地图上只是不重复念同一个地名 ——
## 真实的平面图也是这么标的。
##
## ## 字体：两种语言都用 cjk.ttf，跟 map_labels.gd 破同一个例
##
## term5x7 是位图字、只有 56 那一档清晰，而这块屏还要再乘 1.48
## （bg x2 x cam_yunque x0.74）—— 56 上屏就是 83 px，两个标记直接糊到一起。
## cjk.ttf 原生 12 px，12 / 24 都是整数倍、都清晰，还带全套 ASCII。
##
## ## 名字画在**子节点**上，锚点那块 Label 一动不动（重要）
##
## 那 13 块 Label 的中心就是蛇的落点 —— `snack.gd._mark()` 直接拿
## `position + size/2` 当节点坐标。所以**只要挪一下矩形，蛇就跟着跑偏**。
##
## 于是：锚点那块清空文字（保持 40x23 不动），名字画在它底下新建的 `nm` 上。
## 代码建节点在这个工程里是例外（同 map_labels.gd「节点全在场景里」那条），
## 破例的理由是这些字是**算出来的**不是摆出来的：名字、字号、偏移全由
## doors.json 和标记位置决定，摆进场景反而会跟数据对不上。
##
## ## 字要躲开墙线（用户令 2026-09-01）
##
## 名字比原来那两位数字宽得多，居中一放就压在房间的墙线上
## （"中央路口" 直接横跨两道竖墙）。做法是**把整块字夹进它所在那间屋的矩形里**：
##
##     房间矩形 = map_px 中心 ± size(米) x ppm / 2      （都在 doors.json 里）
##
## 字框超出哪边就往回推哪边，推完还超（屋子比名字还窄）就降一档字号；
## 再不行就居中摆着认了 —— 那种屋本来就塞不下，硬躲只会跑到隔壁屋里去。
##
## 这条同样是**算的不是摆的**：换个房间尺寸、挪个标记，字自己会重新躲。


const META := "res://2d/f2/doors.json"
const PAGES := preload("res://code/floor2/tablet_pages.gd")

## 常规字号 / 挤不下时降的那一档。都是 cjk.ttf 原生 12 的整数倍。
const SIZE := 24
const SIZE_SMALL := 12

## 名字比它所在那间屋还宽多少倍以内算"放得下"。
##
## 比 map_labels 的 1.25 严：这块屏上**墙线就在名字两边几个像素**，
## 溢出一点就是压在墙上（用户令 2026-09-01：别太挡住线条）。
## 超了先试折行，折不了才降字号 —— 见 `_apply`。
const OVERFLOW_OK := 1.05

## 字框离墙线至少留这么多。
const PAD := 4.0

var _rooms: Dictionary = {}


func _ready() -> void:
	_apply()
	I18n.locale_changed.connect(_on_locale)


func _exit_tree() -> void:
	# I18n 是 autoload，活得比场景久；不断开的话下一次切语言就是一次
	# "Attempt to call function on a previously freed instance"。
	if I18n.locale_changed.is_connected(_on_locale):
		I18n.locale_changed.disconnect(_on_locale)


func _on_locale(_code: String) -> void:
	_apply()


func _apply() -> void:
	if _rooms.is_empty():
		_rooms = _read()
	if _rooms.is_empty():
		return
	var map := get_parent() as Node2D
	if map == null:
		push_error("map_marks: 父节点不是 map，算不出坐标")
		return

	# 先把每块标记配到一间屋，同一间屋只留**离屋子中心最近**的那一个写名字。
	var mine: Dictionary = {}        # Label -> [房间 id, 中心, 距离]
	var champ: Dictionary = {}       # 房间 id -> 目前最近的那块 Label
	for c in get_children():
		var lb := c as Label
		if lb == null:
			continue
		# 锚点的中心 = 蛇的落点。**只读不写**（见文件头）。
		var here: Vector2 = map.to_local(lb.get_global_transform() * (lb.size * 0.5))
		var rid := _nearest(here)
		if rid.is_empty():
			continue
		var d: float = _room_pos(_rooms[rid]).distance_to(here)
		mine[lb] = [rid, here, d]
		var cur: Label = champ.get(rid)
		if cur == null or d < float(mine[cur][2]):
			champ[rid] = lb

	var lines: Array[String] = []
	var shrunk: Array[String] = []
	var dup: Array[String] = []
	for lb: Label in mine:
		var rid: String = mine[lb][0]
		var here: Vector2 = mine[lb][1]
		lb.text = ""
		if champ[rid] != lb:
			# 同一间屋已经有人写了名字，这一块留空
			_put(lb, "", SIZE, Vector2.ZERO, 0.0, 0.0, false)
			dup.append(String(lb.name))
			continue
		var room: Dictionary = _rooms[rid]
		var txt := tr(String(room.get("name_key", "")))

		# 放不下的时候**先试折行、再考虑降字号**。
		#
		# 中央路口那种屋子只有 80 px 宽、却有 216 px 高：「中央路口」横着写
		# 96 px 必然压两道竖墙，折成「中央 / 路口」48 px 就宽宽松松。
		# 降字号是最后一招 —— 这块屏还要再缩 1.48 倍，12 px 已经很吃力了。
		var box := _room_rect(room)
		var fs := SIZE
		var w := _text_w(txt, fs)
		var h := float(fs)
		var wrap := false
		if w > box.size.x * OVERFLOW_OK:
			var avail := box.size.x - PAD * 2.0
			# **按行数把宽度均分**，不是直接用屋子那么宽。
			# 「中央路口」96 px 塞进 72 px 的路口，直接按 72 折是「中央路 / 口」
			# —— 三个字一行、一个字一行，很难看。先算要折几行（2 行），
			# 再把宽度收到 96/2 = 48，就折成「中央 / 路口」。
			var rows := ceilf(w / maxf(avail, 1.0))
			var ww := minf(avail, ceilf(w / rows))
			var hh := _text_h(txt, fs, ww)
			if ww > float(fs) * 1.5 and hh <= box.size.y - PAD * 2.0:
				wrap = true
				w = ww
				h = hh
			else:
				fs = SIZE_SMALL
				w = _text_w(txt, fs)
				h = float(fs)
				shrunk.append(String(lb.name))

		# 把字框夹进房间矩形：超出哪边往回推哪边
		var half := Vector2(w, h) * 0.5 + Vector2(PAD, PAD)
		var lim := Rect2(box.position + half, box.size - half * 2.0)
		var mid := here
		if lim.size.x > 0.0:
			mid.x = clampf(mid.x, lim.position.x, lim.end.x)
		if lim.size.y > 0.0:
			mid.y = clampf(mid.y, lim.position.y, lim.end.y)

		_put(lb, txt, fs, mid - here, w, h, wrap)
		lines.append("  %s -> %-6s %-10s 躲开墙线偏移 (%.0f, %.0f)"
				% [lb.name, rid, txt, mid.x - here.x, mid.y - here.y])
	print("[map_marks] %d 块标记写了名字%s%s"
			% [lines.size(),
			   "" if dup.is_empty() else "；同屋重名留空的：%s" % " ".join(dup),
			   "" if shrunk.is_empty()
			   else "；屋子太窄降到 %d 的：%s" % [SIZE_SMALL, " ".join(shrunk)]])
	for l in lines:
		print(l)


## 名字那块子 Label。没有就建一块，位置按 `off`（相对锚点中心的偏移）摆。
func _put(anchor: Label, txt: String, fs: int, off: Vector2, w: float,
		h: float, wrap: bool) -> void:
	var nm := anchor.get_node_or_null(^"nm") as Label
	if nm == null:
		nm = Label.new()
		nm.name = "nm"
		# **不吃鼠标**：地图上还有别的能点的东西，这一层纯装饰。
		nm.mouse_filter = Control.MOUSE_FILTER_IGNORE
		anchor.add_child(nm)
	nm.text = txt
	nm.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	nm.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	if wrap:
		nm.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	else:
		nm.autowrap_mode = TextServer.AUTOWRAP_OFF
	var size := Vector2(w + PAD * 2.0, h + PAD * 2.0)
	# 锚点中心在它自己的局部坐标里是 size/2；子节点从那儿量起。
	nm.position = anchor.size * 0.5 + off - size * 0.5
	nm.size = size
	PAGES.skin(nm, fs, PAGES.C_BODY)


## 离哪间屋的中心最近。
func _nearest(here: Vector2) -> String:
	var best := ""
	var best_d := INF
	for rid: String in _rooms:
		if rid == "__map":
			continue                       # 那是整张图的尺寸，不是房间
		var d: float = _room_pos(_rooms[rid]).distance_to(here)
		if d < best_d:
			best_d = d
			best = rid
	return best


## 一间屋在**地图局部坐标**里的矩形。doors.json 存的是贴图像素 + 米，
## 而地图那张 Sprite2D 是居中摆的，所以要减掉半张图。
func _room_rect(r: Dictionary) -> Rect2:
	var sz: Array = r.get("size", [1.0, 1.0])
	var m: Dictionary = _rooms.get("__map", {})
	var ppm := float(m.get("ppm", 23.0))
	var wh := Vector2(float(sz[0]), float(sz[1])) * ppm
	return Rect2(_room_pos(r) - wh * 0.5, wh)


func _room_pos(r: Dictionary) -> Vector2:
	var px: Array = r.get("map_px", [0, 0])
	return Vector2(float(px[0]), float(px[1])) - _half()


func _half() -> Vector2:
	var m: Dictionary = _rooms.get("__map", {})
	return Vector2(float(m.get("w", 920)), float(m.get("h", 560))) * 0.5


## 折到 `w` 宽之后有多高。折行判断要用它。
func _text_h(txt: String, fs: int, w: float) -> float:
	var f := I18n.cjk_font()
	if f == null:
		return float(fs)
	return f.get_multiline_string_size(txt, HORIZONTAL_ALIGNMENT_CENTER, w, fs).y


func _text_w(txt: String, fs: int) -> float:
	var f := I18n.cjk_font()
	if f == null:
		return float(txt.length() * fs)
	return f.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x


func _read() -> Dictionary:
	if not FileAccess.file_exists(META):
		push_error("map_marks: 没有 %s，标记上还是数字 —— 先跑 art/script/export_f2_meta.py" % META)
		return {}
	var fa := FileAccess.open(META, FileAccess.READ)
	var j := JSON.new()
	if fa == null or j.parse(fa.get_as_text()) != OK or not (j.data is Dictionary):
		push_error("map_marks: %s 读不出来" % META)
		return {}
	var d: Dictionary = j.data
	var out: Dictionary = d.get("rooms", {}).duplicate()
	# 半张图的尺寸也塞进同一个字典，省得再存一个成员变量；
	# key 用 `__map` —— doors.json 里的房间 id 都是字母，撞不上。
	out["__map"] = d.get("map", {})
	return out
