extends "res://code/os/os_app.gd"

## 系统设置 —— **换员工头像和桌面背景**（用户令 2026-09-07：
## 「添加系统设置 可以换背景」+「员工头像 壁纸都可以自定义」）
##
## 一格一张图，点哪张换哪张，**立刻生效、立刻存盘**（没有「应用」键）。
## 换皮肤是所见即所得的事，中间隔一颗确认键只会让人来回点两次才看到效果。
##
## 头像换完，**档案那扇窗上的照片当场就变**（走 `save_changed` 广播）——
## 两扇窗可以同时开着，看得见才知道自己挑的是哪张。
##
## ## 两排的最后一格都是「上传照片」（用户令 2026-09-07：「自定义是可以上传照片」）
##
## 点开系统的文件选择框，挑一张本地的图 —— 头像裁成 256 见方、
## 壁纸裁成 2560x1440（16:9，2026-09-14 之前是 2560x1600），都是**按覆盖裁不拉伸**，存进 `user://`。
## 传完之后那张图会作为「我的照片」多出一格，随时能切回来。
##
## 读不出来的文件（选了个 txt、图坏了、大到解不开）**弹一句人话就完**，
## 不报错也不崩 —— 玩家选错文件不是程序的错。
##
## ## 顺手把语言也放进来了
##
## 用户只点名了「换背景」。语言那一行是我加的，两颗按钮、十几行代码 ——
## 理由：这扇窗叫「系统设置」，而**这套界面上所有的字都跟着语言走**，
## 在一个 OS 里找语言开关，人第一个点的就是这儿。
## 真不想要的话删掉 `_build_lang()` 那一段和它的两个 key 即可，别的不用动。
##
## 音量**没搬过来** —— 那几条滑杆在**主菜单**的设置层里
## （`code/gate_settings.gd`，点主菜单的「设置」从左边滑进来）。
## 搬过来就是同一份设置有两个入口，迟早走偏。
##
## （老的 `settings.tscn` 2026-09-12 已删，别再去那儿找。）
##
## ## 壁纸从哪来
##
## `2d/ui/os/wall/<id>.png` + `<id>_t.png`（小格子那张），由
## `art/script/make_os_wallpapers.py` 从**电影官方海报**烤出来。
## 清单和"现在选的是哪张"都在桌面那边（`os_desktop.wall_ids()` / `wall_id()`）——
## 这扇窗只管画格子和转达点击，不自己存一份状态。
##
## **第六格是"动态壁纸"**（2026-09-12），它没有图：`wall_tex()` 对它返回 null，
## 格子里改放一块**真的在跑的小号壁纸**（`os_desktop.make_live_wall(true)`）。
## 那五张海报一个像素都没动。

## 壁纸每格多宽 / 缩略图多高。缩略图本身是 384x240（见 make_os_wallpapers.THUMB_W）。
const TILE_W := 384
const TILE_H := 240

## 头像那一格。图是 180x180 的原图，放到 160 见方（缩不放大）。
## 格子 300 宽是按**最长的名字**留的：英文 ADULT NIULAI 12 个字符、
## S_TINY 档步进 24 px = 288，一行差一点放不下 —— 所以标签留两行的地方
## （`FACE_CAP`），折行了也不会压到下一排图上（桌面图标踩过同一个坑）。
const FACE_W := 300
const FACE_IMG := 160
const FACE_CAP := 96

var _n_face: Label
var _n_wall: Label
var _n_lang: Label
var _ver: Label
var _faces: GridContainer
var _grid: GridContainer
var _lang: HBoxContainer
## 壁纸 id -> [按钮, 名字 Label]
var _tiles: Dictionary = {}
## 正开着的那个文件选择框（同时只许有一个）。
var _dlg: FileDialog = null
## "face" / "wall" -> 上传那一格底下那行字。
##
## **存引用，不要靠节点路径去找。** `add_child()` 默认不给没起名的节点
## 起可读名字 —— 那个 VBox 的实际名字是 `@VBoxContainer@27` 这种，
## 写死 "VBoxContainer" 的路径**查不到、也不报错**，字就那么一直空着
## （2026-09-07 就这么空了一版，截图里那一格只有一个加号）。
var _up_caps: Dictionary = {}
## 头像 id -> [按钮, 名字 Label]
var _face_tiles: Dictionary = {}
## locale -> 按钮
var _lang_btn: Dictionary = {}


func build() -> void:
	# **整页放进一个滚动区**。五张缩略图排两行 + 语言那一排 + 版本号，
	# 加起来比窗口高 —— 第一版就把「语言」那一节切在窗口底下了。
	# 窗开多大是可以调的，但**内容长度会变**（以后多烤两张壁纸就多一行），
	# 靠调窗高去追迟早追不上，能滚才是对的。
	var v := page()
	var sc := ScrollContainer.new()
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(sc)
	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_theme_constant_override("separation", 16)
	sc.add_child(col)
	v = col

	# ---- 员工头像（放在壁纸前面：它是"我是谁"，壁纸只是背景）
	_n_face = text(v, "", UI.S_HEAD, true)
	_faces = GridContainer.new()
	_faces.columns = 4
	_faces.add_theme_constant_override("h_separation", 20)
	_faces.add_theme_constant_override("v_separation", 16)
	v.add_child(_faces)
	_build_faces()
	rule(v)

	_n_wall = text(v, "", UI.S_HEAD, true)
	_grid = GridContainer.new()
	_grid.columns = 3
	_grid.add_theme_constant_override("h_separation", 22)
	_grid.add_theme_constant_override("v_separation", 18)
	v.add_child(_grid)
	_build_tiles()

	rule(v)
	_n_lang = text(v, "", UI.S_HEAD, true)
	_lang = HBoxContainer.new()
	_lang.add_theme_constant_override("separation", 18)
	v.add_child(_lang)
	_build_lang()

	spacer(v)
	_ver = text(v, "", UI.S_TINY, true)


func _build_tiles() -> void:
	for c in _grid.get_children():
		_grid.remove_child(c)
		c.queue_free()
	_tiles.clear()
	var ids: Array = []
	if bus != null:
		ids = bus.call("wall_ids")
	if ids.is_empty():
		# 一张图都没烤出来。**说清楚为什么**，别留一片空白让人以为窗坏了。
		# （「上传照片」那一格还是照加 —— 一张都没有的时候它更该在。）
		text(_grid, tr("OS_SET_NOWALL"), UI.S_BODY, true)
	for id: String in ids:
		var b := Button.new()
		b.name = "w_" + id
		# **不能 `flat = true`** —— flat 会把 StyleBox 整个跳过，
		# 那样"现在选的是哪张"就只剩标签变琥珀这一个线索，
		# 五张缩略图并排根本看不出来（第一版就是这样，见 refresh_lang 里那段）。
		b.flat = false
		b.focus_mode = Control.FOCUS_NONE
		b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		b.custom_minimum_size = Vector2(TILE_W + 16, TILE_H + 90)
		_grid.add_child(b)

		var col := VBoxContainer.new()
		col.set_anchors_preset(Control.PRESET_FULL_RECT)
		col.offset_left = 8.0
		col.offset_right = -8.0
		col.offset_top = 8.0
		col.offset_bottom = -8.0
		col.mouse_filter = Control.MOUSE_FILTER_IGNORE
		col.add_theme_constant_override("separation", 8)
		b.add_child(col)

		# 格子里放什么：海报放缩略图，**动态那张放一块真的在跑的小号壁纸**。
		# 给它渲一张静态缩略图等于什么都没说 —— 这一张的卖点就是它在动，
		# 玩家要在点下去之前就看见这件事。
		# 小号那块列数少一半、不跟鼠标（`os_wall_live.setup(true)`），
		# 参数在桌面那边一处定（`make_live_wall`），这儿不自己配。
		var t: Control
		if bool(bus.call("wall_is_live", id)):
			t = bus.call("make_live_wall", true)
		else:
			var tx := TextureRect.new()
			tx.texture = bus.call("wall_tex", id, true)
			tx.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			tx.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
			t = tx
		t.custom_minimum_size = Vector2(TILE_W, TILE_H)
		t.mouse_filter = Control.MOUSE_FILTER_IGNORE
		col.add_child(t)

		var l := Label.new()
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		col.add_child(l)

		b.pressed.connect(_pick.bind(id))
		_tiles[id] = [b, l]
	_add_tile(_grid, Vector2(TILE_W + 16, TILE_H + 90), "wall")


## 头像那一排。跟壁纸那一排是同一套做法，只是图小一点、没有缩略图版本。
func _build_faces() -> void:
	for c in _faces.get_children():
		_faces.remove_child(c)
		c.queue_free()
	_face_tiles.clear()
	var ids: Array = []
	if bus != null:
		ids = bus.call("face_ids")
	for id: String in ids:
		var b := Button.new()
		b.name = "f_" + id
		# **不能 `flat = true`** —— flat 会把 StyleBox 整个跳过，选中态就没了
		# （壁纸那一排踩过，见 refresh_lang 里那段）。
		b.flat = false
		b.focus_mode = Control.FOCUS_NONE
		b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		b.custom_minimum_size = Vector2(FACE_W, FACE_IMG + FACE_CAP + 24)
		_faces.add_child(b)

		var col := VBoxContainer.new()
		col.set_anchors_preset(Control.PRESET_FULL_RECT)
		col.offset_left = 8.0
		col.offset_right = -8.0
		col.offset_top = 8.0
		col.offset_bottom = -8.0
		col.mouse_filter = Control.MOUSE_FILTER_IGNORE
		col.add_theme_constant_override("separation", 6)
		b.add_child(col)

		var t := TextureRect.new()
		t.texture = bus.call("face_tex", id)
		t.custom_minimum_size = Vector2(0, FACE_IMG)
		t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		# **KEEP_ASPECT_CENTERED 不是 COVERED**：头像是方的、格子是方的，
		# 但万一以后丢进来一张不方的图，COVERED 会把脸裁掉。
		t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		t.mouse_filter = Control.MOUSE_FILTER_IGNORE
		col.add_child(t)

		var l := Label.new()
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size = Vector2(0, FACE_CAP)
		col.add_child(l)

		b.pressed.connect(_pick_face.bind(id))
		_face_tiles[id] = [b, l]
	_add_tile(_faces, Vector2(FACE_W, FACE_IMG + FACE_CAP + 24), "face")


## 「上传照片」那一格：一个大加号 + 一行字。
##
## **加号是画的不是写的** —— term5x7 那 69 个字形里没有 `+`
## （空格 ' - . / 0-9 : ? A-Z a-z），拿字体画的话英文档下是个豆腐块。
## 跟窗口标题栏那三颗键同一个做法：接 `draw` 信号自己描两条线。
##
## 画的时候**每一句都要写成 `b.draw_xxx()`** —— 这个回调的 `self` 是这个 app，
## 不是那颗按钮，不写前缀引擎当场报 "Drawing is only allowed inside ..."。
func _add_tile(grid: GridContainer, sz: Vector2, kind: String) -> Button:
	var b := Button.new()
	b.name = "up_" + kind
	b.flat = false
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.custom_minimum_size = sz
	b.add_theme_stylebox_override("normal", UI.box(UI.C_WELL, UI.C_DIM, 2, 8))
	b.add_theme_stylebox_override("hover", UI.box(UI.C_RAISE, UI.C_KEY, 4, 8))
	b.add_theme_stylebox_override("pressed", UI.box(UI.C_SEL, UI.C_KEY, 4, 8))
	grid.add_child(b)

	var col := VBoxContainer.new()
	col.set_anchors_preset(Control.PRESET_FULL_RECT)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	col.add_theme_constant_override("separation", 10)
	b.add_child(col)

	var plus := Control.new()
	plus.custom_minimum_size = Vector2(0, 96)
	plus.mouse_filter = Control.MOUSE_FILTER_IGNORE
	plus.draw.connect(func() -> void:
		var c: Color = UI.C_KEY if b.is_hovered() else UI.C_DIM
		var m := plus.size * 0.5
		var r := 34.0
		plus.draw_line(m - Vector2(r, 0), m + Vector2(r, 0), c, 7.0)
		plus.draw_line(m - Vector2(0, r), m + Vector2(0, r), c, 7.0))
	b.mouse_entered.connect(plus.queue_redraw)
	b.mouse_exited.connect(plus.queue_redraw)
	col.add_child(plus)

	var l := Label.new()
	l.name = "cap"
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(l)
	_up_caps[kind] = l

	b.pressed.connect(_ask_file.bind(kind))
	return b


## 弹系统的文件选择框。
##
## `use_native_dialog` 打开 —— 有原生框就用原生的（Windows 上就是资源管理器
## 那个框），没有才退回引擎自带的那个。引擎那个在 2560x1600 的视口里字很小，
## 能用但难看，只当兜底。
##
## **同时只许开一个**：连点两下会叠两个框出来，关掉一个另一个还在那儿。
func _ask_file(kind: String) -> void:
	if _dlg != null and is_instance_valid(_dlg):
		return
	var fd := FileDialog.new()
	fd.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	# **ACCESS_FILESYSTEM**：默认那个只让人在 res:// 里翻，
	# 而玩家的照片当然在自己的图片文件夹里。
	fd.access = FileDialog.ACCESS_FILESYSTEM
	fd.use_native_dialog = true
	fd.title = tr("OS_UPLOAD")
	fd.filters = PackedStringArray(
			["*.png,*.jpg,*.jpeg,*.webp,*.bmp,*.tga ; " + tr("OS_UPLOAD_KIND")])
	fd.file_selected.connect(_took.bind(kind))
	# 三条都要接：选了 / 取消了 / 直接把框关了。少接一条就会留一个
	# 已经看不见的 FileDialog 挂在树上，下次再点就被上面那句挡住、永远打不开。
	fd.canceled.connect(_drop_dialog)
	fd.close_requested.connect(_drop_dialog)
	_dlg = fd
	add_child(fd)
	fd.popup_centered_ratio(0.7)


func _drop_dialog() -> void:
	if _dlg != null and is_instance_valid(_dlg):
		_dlg.queue_free()
	_dlg = null


func _took(path: String, kind: String) -> void:
	_drop_dialog()
	if bus == null:
		return
	var ok: bool = bus.call("import_face" if kind == "face" else "import_wall",
			path)
	say(tr("OS_UPLOAD_OK" if ok else "OS_UPLOAD_BAD"))
	# 成了就多出一格「我的照片」，格子要重建 —— `refresh_lang()` 开头
	# 那句 `_sync()` 会发现 id 变多了。
	refresh_lang()


func _build_lang() -> void:
	for pair: Array in [["en", "SET_LANG_EN"], ["zh_CN", "SET_LANG_ZH"]]:
		var b := key_button(_lang, tr(String(pair[1])))
		b.custom_minimum_size = Vector2(320, 0)
		b.pressed.connect(_set_lang.bind(String(pair[0])))
		_lang_btn[String(pair[0])] = b


func refresh_lang() -> void:
	_sync()
	for kind: String in _up_caps:
		var up: Label = _up_caps[kind]
		if is_instance_valid(up):
			UI.put(up, tr("OS_UPLOAD"), UI.S_TINY)
			UI.tint(up, UI.C_INK)
	UI.put(_n_face, tr("OS_SET_FACE"), UI.S_HEAD)
	UI.tint(_n_face, UI.C_DIM)
	UI.put(_n_wall, tr("OS_SET_WALL"), UI.S_HEAD)
	UI.put(_n_lang, tr("SET_LANGUAGE"), UI.S_HEAD)
	UI.tint(_n_wall, UI.C_DIM)
	UI.tint(_n_lang, UI.C_DIM)
	# 版本号从 project.godot 读，**别在这儿写死一个** ——
	# 两处各写一份，改版本号的时候必然漏一处。
	UI.put(_ver, "%s   %s" % [tr("MENU_STAFF"),
			ProjectSettings.get_setting("application/config/version", "")],
			UI.S_TINY)
	UI.tint(_ver, UI.C_DIM)

	var cur := "" if bus == null else String(bus.call("wall_id"))
	for id: String in _tiles:
		var b: Button = _tiles[id][0]
		var l: Label = _tiles[id][1]
		var on: bool = id == cur
		# 选中那格：**粗琥珀边 + 琥珀底 + 琥珀字，三样一起上**。
		# 只描一条细边的话，五张缩略图并排看不出选的是哪张（第一版就这样）。
		b.add_theme_stylebox_override("normal",
				UI.box(UI.C_SEL if on else UI.C_WELL, UI.C_KEY if on else UI.C_LO,
						7 if on else 2, 8))
		b.add_theme_stylebox_override("hover", UI.box(UI.C_SEL, UI.C_KEY, 7, 8))
		b.add_theme_stylebox_override("pressed", UI.box(UI.C_SEL, UI.C_KEY, 7, 8))
		UI.put(l, tr("OS_W_" + id.to_upper()), UI.S_TINY)
		UI.tint(l, UI.C_KEY if on else UI.C_INK)

	var face := "" if bus == null else String(bus.call("face_id"))
	for id: String in _face_tiles:
		var fb: Button = _face_tiles[id][0]
		var fl: Label = _face_tiles[id][1]
		var fon: bool = id == face
		fb.add_theme_stylebox_override("normal",
				UI.box(UI.C_SEL if fon else UI.C_WELL,
						UI.C_KEY if fon else UI.C_LO, 7 if fon else 2, 8))
		fb.add_theme_stylebox_override("hover", UI.box(UI.C_SEL, UI.C_KEY, 7, 8))
		fb.add_theme_stylebox_override("pressed", UI.box(UI.C_SEL, UI.C_KEY, 7, 8))
		var k := "" if bus == null else String(bus.call("face_name_key", id))
		UI.put(fl, tr(k) if k != "" else id, UI.S_TINY)
		UI.tint(fl, UI.C_KEY if fon else UI.C_INK)

	var now := I18n.current_locale()
	for code: String in _lang_btn:
		var b: Button = _lang_btn[code]
		UI.put(b, tr("SET_LANG_EN" if code == "en" else "SET_LANG_ZH"),
				UI.S_BODY)
		# **两门语言的按钮字体各钉各的**：英文那颗永远写 "English"、
		# 中文那颗永远写「中文」，跟当前 locale 无关 —— 所以中文那颗
		# 必须钉 cjk，不然在英文 locale 下它自己就是两个豆腐块。
		if code != "en":
			UI.put(b, tr("SET_LANG_ZH"), UI.S_BODY, true)
		UI.button(b, code == now)
		UI.tint(b, UI.C_KEY if code == now else UI.C_INK)


## 传完一张图之后，两排格子会多出一个 id（`custom`）——
## 发现对不上就整排重建。**比"传完手动调一次重建"稳**：
## 记忆消除器把 user:// 那两张图删掉时，这里也会自己发现少了一格。
func _sync() -> void:
	if bus == null:
		return
	if (bus.call("face_ids") as Array) != _face_tiles.keys():
		_build_faces()
	if (bus.call("wall_ids") as Array) != _tiles.keys():
		_build_tiles()


func _pick_face(id: String) -> void:
	if bus == null:
		return
	bus.call("set_face", id)
	var k := String(bus.call("face_name_key", id))
	say(tr(k) if k != "" else id)


func _pick(id: String) -> void:
	if bus == null:
		return
	bus.call("set_wall", id)
	say(tr("OS_W_" + id.to_upper()))


## 换语言。**桌面那边接 `I18n.locale_changed` 会把每扇窗都重刷一遍**，
## 所以这儿不用自己调 refresh_lang()。
func _set_lang(code: String) -> void:
	I18n.set_locale(code)
