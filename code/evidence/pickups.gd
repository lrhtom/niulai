extends Control

## 楼里那几件**只能拿一次**的东西 —— 2F / 5F / 6F 共用这一个脚本
##
## 用户令 2026-09-09：
##
##     「在 2 楼的经理办公室添加考走资料按钮 里面是偷税漏税的记录
##       考走后会在文件夹添加这个 txt 文件」
##     「5 楼员工音厅添加一个看电影按钮 点击游览器会跳转到 …… 并且角色会
##       移动到 中通道 中 的位置 和一个 3d 笔记本电脑(不需要文字提示)」
##     「6 楼的首席研究员办公室里面记录了 ceo 无视风险要求修理 ai 的 log
##       创始人遗书里面说明 ceo 伪造证据推锅人工智能危害将创始人判处死刑」
##     「这些都是存档里面只能获取一次」
##
## ## 怎么挂
##
## 每层**一个节点**，挂在一层 **CanvasLayer** 底下：
##
##     [node name="pickups" type="Control" parent="hud"]      # 5F / 6F
##     script = ExtResource("...")
##     floor_key = "f5"
##
## 一层要长几件东西写在下面那张 `SPOTS` 表里，场景那边不用再加节点。
##
## **必须挂在 CanvasLayer 底下，不能挂在场景根（Node2D）上**：
## 下面算出来的是**屏幕**坐标，而挂在世界空间里的节点会跟着相机一起走 ——
## 表现是「按钮往反方向飘，越转头飘得越远」。5F/6F 借现成的 `hud`
## （layer 0，天然被 layer 2 的手机盖住）；2F 没有 CanvasLayer
## （它的手机是相机的子节点），所以那张场景里新建了一层 `pickup_layer`
## （layer 1，会盖在手机上面 —— 靠 `_clip` 在机身右边沿切掉，见下面「举着手机」）。
##
## ## 举着手机的时候**按钮还在**
##
## 第一版举起手机就把按钮整颗藏掉（当成跟走路一样的「现在别碰」）——
## 2026-09-10 用户报 bug：「2/5/6 楼证据在手机举起的时候会消失」。
## 手机只占屏幕左边那一条，右边照样看得见屋子、照样能点门走位（用户令），
## 屋里那件东西没理由跟着没。现在的规矩是**手机盖到哪儿、按钮就缺到哪儿**：
##
##     5F/6F   手机在 layer 2，本来就画在按钮上面、`input_block` 也先吃鼠标 ——
##             什么都不用做
##     2F      按钮这层（1）在手机（主画布）上面，于是按钮全装进 `_clip`
##             这个 clip_contents 的框，框的左边沿每帧对齐机身右边沿。
##             clip_contents 连点击一起切（Godot 挑控件时框外的子节点不参与），
##             所以被机身盖住的那一截既看不见也点不着
##
## 按「手机那层高不高过我这层」自动判，不按楼层写死（`_phone_on_top`）。
##
## ## 三层的"我在哪间屋"是两套接口，这里各接各的
##
##     5F / 6F   有 `room` 这个属性 + `room_changed` 信号（f5_floor / f6_floor）
##     2F        没有信号，房号存在相机的 meta 里（`players_location`，
##               见 code/floor2/player_marker.gd 那张表），只能每帧读
##
## 每帧读一个 meta 是极便宜的（一次字典查），而 2F 那边**没有**任何
## "换屋了"的信号可接 —— 加一个就要改 walk.gd，那个文件是全楼的中枢，
## 为一颗按钮去动它不划算。
##
## ## 按钮位置是**全景图上的像素**，每帧投到屏幕
##
## 抄 `code/floor6/f6_sandbox.gd`（CEO 那张沙盒桌上的牌子）那两道变换：
##
##     bg 局部 = 全景像素 - 全景尺寸/2
##     屏幕    = 画布变换 * (bg 变换 * bg 局部)
##
## 三层的 `bg` 都是一个**居中**的 Sprite2D，所以同一段代码通吃。
##
## ## 拿走 = 世界上那件东西**没了**
##
## 存档里那个 flag 一置真，按钮就不再长出来（`_refresh()` 查的就是它）。
## 用户原话：「这些东西获得后都是这个存档里面永久消失的物件」。
## 文件那边同时就有了 —— `os_docs.EVID` 那张表查的是同一个 flag。

const DOCS := preload("res://code/os/os_docs.gd")

## 一件东西一条：
##
##     room   在哪间屋（5F/6F 是 room id；2F 是 player_marker 那张表的下标）
##     px     全景图上的像素（左上原点）
##     kind   "text" 一颗写着字的键 / "img" 一张图 / "movie" 看电影那颗
##     key    kind=text 时按钮上的字（翻译 key）
##     tex    kind=img 时那张图
##     flag   拿到之后往存档里写哪个键（= `os_docs.EVID` 的 flag）
##     dest   kind=movie 专用：看完之后人走到哪间屋
##     url    kind=movie 专用：拿系统浏览器打开哪个地址
const SPOTS := {
	"f2": [
		# 经理办公室：桌上那台笔记本。**「拷走资料」** —— 人是在拷贝，
		# 不是在偷一张纸，所以位置选电脑不选抽屉。
		{"room": 4, "px": Vector2(560, 730), "kind": "text",
			"key": "EV_TAX_BTN", "flag": "evid_tax"},
	],
	"f5": [
		# 员工影厅：银幕正下方那块地。
		# **`key` 不能省**（2026-09-09 用户报「跳转按钮太小了」）：
		# `_skin()` 拿 `s.get("key", "")` 当按钮文字，缺了就是 `tr("")` = 空串，
		# 按钮自动尺寸只剩左右内边距 —— 屏幕上是一个 56px 宽的空框，
		# 既看不出是什么、也几乎点不到。别的三件本来就有 key，只有这件漏了。
		{"room": "cine", "px": Vector2(1050, 640), "kind": "movie",
			"key": "EV_MOVIE_BTN", "dest": "corm_c",
			"url": "https://www.youtube.com/watch?v=CJWi7qpcuSk"},
		# 同一间屋，吧台上那台笔记本。**不给文字提示**（用户原话），
		# 所以是一张图不是一颗写着字的键。
		{"room": "cine", "px": Vector2(2300, 590), "kind": "img",
			"tex": "res://2d/ending/laptop.png", "flag": "evid_bribe"},
	],
	"f6": [
		# 首席研究员办公室：三块屏那张桌子。
		{"room": "chief", "px": Vector2(1680, 590), "kind": "text",
			"key": "EV_LOG_BTN", "flag": "evid_log"},
		# 创始人办公室：那排矮柜。遗书第一句就是「给打开这个抽屉的人」。
		{"room": "founder", "px": Vector2(1490, 600), "kind": "text",
			"key": "EV_WILL_BTN", "flag": "evid_will"},
	],
}

## 图钮多大（屏幕像素，高）。宽按原图比例算。
const IMG_H := 190.0
## 图钮平时压暗一点，鼠标压上去才恢复 —— 它没有文字，
## **亮度变化就是它唯一的"我能点"的信号**。
##
## 2026-09-09 用户令「电脑的亮度降低一点」：从 0.72/0.74/0.78 压到
## 0.54/0.56/0.60。影厅是全作最黑的一间屋（放映中只有银幕在亮），
## 一台按原亮度贴上去的 3D 笔记本会像自己在发光，读作"这儿有个光源"
## 而不是"桌上摆着台电脑"。**hover 仍然回满白** —— 压得再暗，
## 那一下亮起来的对比反而更明显，它作为"我能点"的信号没有变弱。
const IMG_DIM := Color(0.54, 0.56, 0.60, 1.0)

const SZ_BTN := 28
const C_INK := Color(0.910, 0.659, 0.361)

## 拿到之后那句话飘多久 / 飘多高。
const TOAST_SECS := 2.2
const TOAST_RISE := 64.0

@export var floor_key := ""

var _floor: Node = null
var _bg: Sprite2D = null
var _cam: Camera2D = null                ## 只有 2F 用得上（房号在它的 meta 里）
## 手机（2F 在 `f2_player/phone`，5F/6F 在 `phone_layer/phone`）。
## 举起来的时候按钮**不收**，只切掉被机身盖住的那一截（见文件头「举着手机」）。
var _phone: Sprite2D = null
## 手机是不是本来就画在按钮上面（它那层比我这层高）。是的话不用切。
var _phone_on_top := true
## 机身贴图右边那圈透明边有多宽（贴图像素，820 宽的图是 20）。
## 切在**看得见的**机身边上、不切在贴图框上 —— 按框切的话按钮会在机身外面
## 空出一条缝（2026-09-10 截图看出来的）。2F 按钮那层在上面，缝里点得到按钮，
## 所以看到的和点到的仍然是同一条线。
##
## **按中间那一行量，别用 `get_used_rect()`**：机身右边有侧键，那几行往外凸 7 px，
## used_rect 量到的是侧键尖，切出来还是一条缝（第二版就这样）。读不到图就当 0。
var _phone_pad := 0.0
## 按钮都装在这个框里。`clip_contents` = 框外的部分不画、也不收点击；
## 手机举着的时候框的左边沿 = 机身右边沿，平时 = 屏幕左边沿。
var _clip: Control = null
var _pano := Vector2(2880, 960)
var _btns: Array[Control] = []           ## 跟 `_spots` 一一对应
var _spots: Array = []
var _room := ""                          ## 5F/6F 的 room id；2F 存房号的字符串
var _busy := false                       ## 正在开浏览器 / 正在走路，别连点


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_spots = SPOTS.get(floor_key, [])
	if _spots.is_empty():
		# **不静默**：floor_key 拼错的表现是"那一层什么都不长"，
		# 而那看起来跟"东西已经拿走了"一模一样，最难查。
		push_warning("pickups: floor_key=%s 没有登记任何东西" % floor_key)
	_floor = _find_floor()
	if _floor == null:
		push_error("pickups: 找不到这一层的根（挂错父节点了？）")
		return
	_bg = _floor.get_node_or_null(^"bg") as Sprite2D
	_cam = _find_cam()
	_phone = _find_named(_floor, &"phone") as Sprite2D
	_phone_on_top = _phone == null or _layer_of(_phone) > _layer_of(self)
	if not _phone_on_top and _phone.texture != null:
		var img := _phone.texture.get_image()
		if img != null and not img.is_empty():
			if img.is_compressed():
				img.decompress()
			var y := img.get_height() / 2
			var x := img.get_width() - 1
			while x > 0 and img.get_pixel(x, y).a < 0.5:
				x -= 1
			_phone_pad = float(img.get_width() - 1 - x)
	_clip = Control.new()
	_clip.name = "clip"
	_clip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_clip.clip_contents = true
	_clip.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_clip)
	if _floor.has_signal("room_changed"):
		_floor.connect("room_changed", _on_room)
	var m: Variant = _floor.get("meta")
	if m is Dictionary:
		var p: Variant = (m as Dictionary).get("pano")
		if p is Dictionary:
			_pano = Vector2(float(p.get("w", 2880)), float(p.get("h", 960)))
	for s: Dictionary in _spots:
		_btns.append(_make(s))
	I18n.locale_changed.connect(_on_locale)
	_room = _room_now()
	_refresh()


func _exit_tree() -> void:
	if I18n.locale_changed.is_connected(_on_locale):
		I18n.locale_changed.disconnect(_on_locale)


## 这一层的根。**往上找**，不写死路径 —— 三层的场景树长得不一样。
func _find_floor() -> Node:
	var n: Node = get_parent()
	while n != null:
		if n.has_method(&"is_walking") and n.get_node_or_null(^"bg") != null:
			return n
		n = n.get_parent()
	return null


## 整棵树里叫这个名字、而且**身上有 `is_busy`** 的那个节点。
## 光按名字找不够 —— 2F 的 `phone` 底下还挂着一个也叫 map 的东西，
## 而且以后别的层可能出现同名的装饰节点。
func _find_named(n: Node, nm: StringName) -> Node:
	if n.name == nm and n.has_method(&"is_busy"):
		return n
	for c in n.get_children():
		var r := _find_named(c, nm)
		if r != null:
			return r
	return null


## 画在第几层画布上。不在任何 CanvasLayer 底下 = 主画布 = 0。
func _layer_of(ci: CanvasItem) -> int:
	var cl := ci.get_canvas_layer_node()
	return cl.layer if cl != null else 0


## 机身右边沿在屏幕上的 x。手机收着 / 盖得住按钮的时候返回 0（= 不切）。
##
## `get_global_transform_with_canvas()` 两种挂法通吃：2F 在主画布（画布变换 x
## 相机 x 手机），5F/6F 在 phone_layer（层变换 x 手机）。减掉右边那圈透明边
## （`_phone_pad`），落在看得见的机身边上。
func _phone_edge() -> float:
	if _phone_on_top or _phone == null or not _phone.is_visible_in_tree():
		return 0.0
	var xf := _phone.get_global_transform_with_canvas()
	var r: Rect2 = xf * _phone.get_rect()
	return maxf(0.0, r.end.x - _phone_pad * absf(xf.get_scale().x))


## 2F 的房号存在相机的 meta 里。5F/6F 找不到也没关系（它们不用）。
func _find_cam() -> Camera2D:
	if _floor == null:
		return null
	for c in _floor.get_children():
		var cam := c as Camera2D
		if cam != null and cam.has_meta(&"players_location"):
			return cam
	return null


func _on_locale(_code: String) -> void:
	_refresh()


func _on_room(rid: String) -> void:
	_room = rid
	_refresh()


## 现在在哪间屋。5F/6F 读 `room`，2F 读相机 meta 里的房号。
func _room_now() -> String:
	if _cam != null:
		return str(int(_cam.get_meta(&"players_location", -1)))
	if _floor != null:
		return String(_floor.get("room"))
	return ""


## 这件东西已经拿走了没有。`flag` 空着（比如看电影那颗）永远算没拿走。
func _taken(s: Dictionary) -> bool:
	var flag := String(s.get("flag", ""))
	return flag != "" and bool(PlayersData.get_v(flag, false))


func _make(s: Dictionary) -> Control:
	var kind := String(s["kind"])
	if kind == "img":
		var b := TextureButton.new()
		b.name = "pk_" + String(s.get("flag", "img"))
		b.texture_normal = load(String(s["tex"])) as Texture2D
		b.ignore_texture_size = true
		b.stretch_mode = TextureButton.STRETCH_KEEP_ASPECT_CENTERED
		b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		b.modulate = IMG_DIM
		var tex := b.texture_normal
		var w := IMG_H
		if tex != null and tex.get_height() > 0:
			w = IMG_H * float(tex.get_width()) / float(tex.get_height())
		b.custom_minimum_size = Vector2(w, IMG_H)
		b.size = Vector2(w, IMG_H)
		b.mouse_entered.connect(func() -> void: b.modulate = Color.WHITE)
		b.mouse_exited.connect(func() -> void: b.modulate = IMG_DIM)
		b.pressed.connect(_on_take.bind(s))
		_clip.add_child(b)
		return b

	var t := Button.new()
	t.name = "pk_" + String(s.get("flag", kind))
	t.focus_mode = Control.FOCUS_NONE
	t.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	if kind == "movie":
		t.pressed.connect(_on_movie.bind(s))
	else:
		t.pressed.connect(_on_take.bind(s))
	_clip.add_child(t)
	_skin(t, String(s.get("key", "")))
	return t


## 文字键的皮。**跟 f6_sandbox 那块牌子一模一样** —— 同一栋楼里
## 「屋里可以点的东西」应该长一个样，玩家学一次就够。
func _skin(b: Button, key: String) -> void:
	b.text = tr(key)
	var f := I18n.ui_font()
	if f != null:
		b.add_theme_font_override("font", f)
	else:
		b.remove_theme_font_override("font")
	b.add_theme_font_size_override("font_size", I18n.ui_font_size(SZ_BTN))
	for n: String in ["font_color", "font_hover_color", "font_pressed_color",
			"font_focus_color"]:
		b.add_theme_color_override(n, C_INK)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.02, 0.03, 0.035, 0.86)
	sb.border_color = C_INK
	sb.set_border_width_all(3)
	sb.content_margin_left = 28
	sb.content_margin_right = 28
	sb.content_margin_top = 14
	sb.content_margin_bottom = 14
	b.add_theme_stylebox_override("normal", sb)
	var hv := sb.duplicate() as StyleBoxFlat
	hv.bg_color = Color(0.09, 0.13, 0.14, 0.95)
	b.add_theme_stylebox_override("hover", hv)
	b.add_theme_stylebox_override("pressed", hv)
	b.add_theme_stylebox_override("focus", sb)
	b.reset_size()


## 哪几颗该出现。**每次换屋、每次拿走、每次切语言都重算一遍** ——
## 增量改法（只开这颗、只关那颗）一定会在某条路径上漏。
func _refresh() -> void:
	for i in _btns.size():
		var s: Dictionary = _spots[i]
		var here: bool = String(s["room"] if s["room"] is String
				else str(int(s["room"]))) == _room
		_btns[i].visible = here and not _taken(s)
		if _btns[i] is Button and String(s.get("kind", "")) != "img":
			_skin(_btns[i] as Button, String(s.get("key", "")))


func _process(_delta: float) -> void:
	# 2F 没有换屋信号，只能每帧看一眼房号（见文件头）。
	var now := _room_now()
	if now != _room:
		_room = now
		_refresh()
	if _bg == null:
		return
	# 只有过场里算「现在别碰」。**举着手机不算**（见文件头「举着手机」）——
	# 被机身盖住的那一截由 `_clip` 切掉。
	var walking: bool = _floor != null and bool(_floor.call("is_walking"))
	_clip.offset_left = _phone_edge()
	for i in _btns.size():
		var b: Control = _btns[i]
		if not b.visible:
			continue
		var s: Dictionary = _spots[i]
		var local: Vector2 = (s["px"] as Vector2) - _pano * 0.5
		var world: Vector2 = _bg.get_global_transform() * local
		var sp: Vector2 = get_viewport().get_canvas_transform() * world
		var top_left := sp - Vector2(b.size.x * 0.5, b.size.y)
		# **贴底的收回画面里**：2026-09-14 画面从 16:10 改成 16:9，视口矮了 160，
		# 2F 经理桌上那份税单的按钮底边落到画面外 19 px，点不全。按钮本来就是
		# 「立在物件上面」的，往上抬一点仍然读得出是它的
		top_left.y = minf(top_left.y, size.y - b.size.y - 8.0)
		# 按钮挂在 `_clip` 底下，坐标要减掉框自己往右挪的那一截
		b.position = top_left - _clip.position
		# 走路那半秒画面在淡黑 + 推镜，按钮跟着飘会很难看，而且那时候
		# 点中了等于隔着黑幕操作。**藏起来 + 不收点击**，同 f6_sandbox。
		b.modulate.a = 0.0 if walking else 1.0
		b.mouse_filter = (Control.MOUSE_FILTER_IGNORE if walking
				else Control.MOUSE_FILTER_STOP)


## 拿走一件。
func _on_take(s: Dictionary) -> void:
	var flag := String(s.get("flag", ""))
	if flag == "" or _taken(s):
		return
	PlayersData.set_v(flag, true)
	# 名字从 `os_docs` 查，不在这儿再写一遍 —— 那张表才是文件名的出处。
	var nm := ""
	for e: Dictionary in DOCS.EVID:
		if String(e.get("flag", "")) == flag:
			nm = DOCS.txt_name(String(e["id"]))
	_toast("%s   %s" % [tr("EV_GOT"), nm])
	_refresh()


## 看电影：开浏览器 + 人走到中通道中（用户令 2026-09-09）。
##
## **先开浏览器再走** —— 反过来的话，`go()` 那半秒过场里玩家的注意力
## 还在游戏窗口上，浏览器在背后弹出来，回来时不知道发生了什么。
func _on_movie(s: Dictionary) -> void:
	if _busy or _floor == null:
		return
	_busy = true
	var url := String(s.get("url", ""))
	if url != "":
		OS.shell_open(url)
	var dest := String(s.get("dest", ""))
	if dest != "" and _floor.has_method(&"go"):
		_floor.call("go", dest)
	# 过场跑完之前不再收第二次点击。`is_walking()` 会在 `_process` 里
	# 把按钮藏掉，但玩家可能在同一帧连点两下。
	await get_tree().create_timer(1.2).timeout
	_busy = false


## 拿到东西之后飘一句话。
##
## **自己做一个，不借别处的** —— 2F 有 `gate.toast`，5F/6F 没有；
## 借的话这三层的反馈会长得不一样，而且 2F 那个是给"门禁不让进"用的。
func _toast(msg: String) -> void:
	var l := Label.new()
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.text = msg
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_color_override("font_color", C_INK)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	l.add_theme_constant_override("outline_size", 8)
	# **put_fit 那一套用不了**（那是 os_ui 的，属于 OS 那一套皮）。
	# 这儿直接走 I18n，跟屋里那几颗牌子同一个入口。
	I18n.apply_font(l, SZ_BTN)
	add_child(l)
	l.reset_size()
	var vp := Vector2(get_viewport().get_visible_rect().size)
	l.position = Vector2((vp.x - l.size.x) * 0.5, vp.y * 0.72)
	var tw := create_tween().set_parallel()
	tw.tween_property(l, "position:y", l.position.y - TOAST_RISE, TOAST_SECS)
	tw.tween_property(l, "modulate:a", 0.0, TOAST_SECS) \
			.set_ease(Tween.EASE_IN)
	await tw.finished
	if is_instance_valid(l):
		l.queue_free()
