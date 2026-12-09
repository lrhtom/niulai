extends "res://code/os/os_app.gd"

## 浏览器 —— 里面装的是**幕后制作**（用户令 2026-09-07：「游览器里面是幕后制作」）
##
## 左边一列页签，右边正文，顶上一条地址栏 + 前进后退。地址是假的
## （`niulai:/making/<页>`），但前进后退是真的历史栈 —— 桌面上摆一个
## 只有一页的"浏览器"没有意义。
##
## ## 内容是**这个项目自己的幕后**，不是抄来的简介
##
## 四页文字：这是什么 / 电影本身 / 角色表 / 素材与版权。
##
## **原来还有一页「怎么做出来的」，2026-09-07 用户令删掉了** ——
## 「幕后集就类似这种作用」：那一页讲的事，现在由幕后集里那几张
## 桌面照和 Blender 截图直接给看，比五段文字管用。
## 电影那几页的事实全部出自项目根目录的 `NIULAI.md`（票房数字、主创、
## 「零 AI」那条），改文案前先去那份文档对一遍 —— **那些是真事**，
## 而游戏里"老板雇了 AI 训练师"那套是虚构，两边别写混。
##
## ## 英文文案里一个逗号都没有
##
## term5x7 一共 69 个字形：空格 ' - . / 0-9 : ? A-Z a-z。
## **没有逗号、括号、叹号、百分号**。所以英文那一档全部写成短句加句号 ——
## 这不是我懒，是整个 i18n/ui.csv 一直以来的写法（去看 SHP_D_* 那几条）。
## 加新文案之前跑一遍 `art/script/check_i18n_glyphs.py`，它会把越界的字符挑出来。
##
## 中文那一档没有这个限制（cjk.ttf 是全字库），标点照常写。
##
## ## 后三页不是文字，是**图集**（用户令 2026-09-07：「图集放浏览器」）
##
## 地图集 / 房间集 / 幕后集共用**一个** `gallery_view` 实例，挂在右半边，
## 跟前五页的正文轮流显示。共用一个是有意的：翻到哪一张、正看哪一本
## 都留着，在文字页和图集之间来回跳不会把位置弄丢。
##
## 地图上点一间屋会**直接跳到房间集里那一张**（用户令）。那一下由
## `gallery_view` 自己完成，然后发 `book_changed` 上来，这边只负责把
## 左边那一列的高亮和地址栏改成「房间集」。

const PAGE_ROOT := "niulai:/making/"
const GAL := preload("res://code/os/gallery_view.gd")
const ROLL := preload("res://code/os/credits_roll.gd")
const CASTV := preload("res://code/os/cast_view.gd")
const IMG_DIR := "res://2d/ui/os/img/"

## ## 五页
##
## `nav` = 左边那一列的名字，`title` = 正文顶上那行大字，
## `body` = 正文段落（**一段一个 key**，不要在一个 key 里塞换行 ——
## 换行在 csv 里存不住，而且中英两档的断句位置本来就不该一样）。
## `img` = 正文里配的图（`2d/ui/os/img/` 下，没有就留空）。
## `cast` = 这一页要不要画角色头像那一排。
## `gal` = 这一页是**图集**，值就是册子的键（`maps` / `rooms` / `back`）；
##        非空的话正文那一块整个换成看图器，`title` / `body` / `img` 都不用。
## `roll` = 这一页是**滚动的制作名单**，同样把正文那一块整个换掉。
const PAGES := [
	{"id": "home", "nav": "OS_W_NAV_HOME", "title": "OS_W_T_HOME",
		"body": ["OS_W_HOME_1", "OS_W_HOME_2", "OS_W_HOME_3"],
		"img": "", "cast": false},
	{"id": "film", "nav": "OS_W_NAV_FILM", "title": "OS_W_T_FILM",
		"body": ["OS_W_FILM_1", "OS_W_FILM_2", "OS_W_FILM_3", "OS_W_FILM_4",
			"OS_W_FILM_5", "OS_W_FILM_6"],
		"img": "poster.png", "cast": false},
	# 角色表**整块换成了一页一只的看板**（用户令 2026-09-08）：全身立绘 +
	# 名字 + 帮助手册那四段（威胁 / 看哪 / 怎么防 / 失手）+ 跳杀演示。
	# 原来这一页是"一排小头像 + 一段话"，`cast: true` 那条路已经删了。
	{"id": "cast", "nav": "OS_W_NAV_CAST", "title": "OS_W_T_CAST",
		"body": [], "img": "", "cast": false, "castv": true},
	{"id": "legal", "nav": "OS_W_NAV_LEGAL", "title": "OS_W_T_LEGAL",
		"body": ["OS_W_LEGAL_1", "OS_W_LEGAL_2", "OS_W_LEGAL_3",
			"OS_W_LEGAL_4", "OS_W_LEGAL_5"],
		"img": "", "cast": false},
	{"id": "maps", "nav": "OS_G_MAP", "title": "OS_G_MAP", "body": [],
		"img": "", "cast": false, "gal": "maps"},
	{"id": "rooms", "nav": "OS_G_ROOM", "title": "OS_G_ROOM", "body": [],
		"img": "", "cast": false, "gal": "rooms"},
	{"id": "back", "nav": "OS_G_BACK", "title": "OS_G_BACK", "body": [],
		"img": "", "cast": false, "gal": "back"},
	{"id": "crew", "nav": "CR_NAV", "title": "CR_NAV", "body": [],
		"img": "", "cast": false, "roll": true},
]

## 角色那一排：[头像文件名, 名字 key, 一句话 key]。
## 对应关系出自 `NIULAI.md` 的「角色表 ↔ 游戏对应」，**别凭印象改** ——
## 比如 `cats.gd` 演的是**豹拉**不是猫，`snack.gd` 演的是**蛇**不是零食。
const CAST := [
	["niulai", "CN_NIULAI", "OS_W_C_NIULAI"],
	["cow", "CN_LIULAI_MA", "OS_W_C_MAMA"],
	["cats", "CN_LEOPARD", "OS_W_C_LEOPARD"],
	["wolf", "CN_WOLF", "OS_W_C_WOLF"],
	["snack", "CN_SNAKE", "OS_W_C_SNAKE"],
	["papa", "CN_PAPA", "OS_W_C_PAPA"],
]

var _url: Label
var _side: VBoxContainer
var _doc: VBoxContainer
var _back: Button
var _fwd: Button
## 页 id -> 左边那颗按钮
var _navs: Dictionary = {}
var _text_box: Control
var _gal: Control
var _roll: Control
var _castv: Control
## 正在按当前页去同步看图器 —— 挡住 `book_changed` 打回来那一下。
var _syncing := false
## 历史栈（页 id）+ 现在停在第几个
var _hist: PackedStringArray = PackedStringArray()
var _at := -1


func build() -> void:
	var v := page()

	# ---- 地址栏那一行
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 12)
	v.add_child(top)
	_back = _arrow(top, -1)
	_fwd = _arrow(top, 1)
	var bar := PanelContainer.new()
	bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UI.well(bar, 16)
	top.add_child(bar)
	_url = Label.new()
	_url.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_url.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	bar.add_child(_url)

	# ---- 左页签 + 右正文
	var cols := two_cols(v, 400)
	var side_box := PanelContainer.new()
	side_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	UI.well(side_box, 10)
	cols[0].add_child(side_box)
	_side = VBoxContainer.new()
	_side.add_theme_constant_override("separation", 6)
	side_box.add_child(_side)
	for p: Dictionary in PAGES:
		var b := Button.new()
		b.name = "nav_" + String(p["id"])
		UI.row(b, false)
		b.pressed.connect(go.bind(String(p["id"]), true))
		_side.add_child(b)
		_navs[String(p["id"])] = b

	# 右半边两块东西轮流出现：文字那一摞、图集那一块。
	# **两块都常驻**，靠 `visible` 换 —— 每次翻页 new 一个看图器的话，
	# 翻到哪一张、正看哪一本全都会丢。
	var right := VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.size_flags_vertical = Control.SIZE_EXPAND_FILL
	cols[1].add_child(right)
	_doc = scroll_well(right, 30)
	_doc.add_theme_constant_override("separation", 22)
	_text_box = _doc.get_parent().get_parent() as Control

	_gal = GAL.new()
	_gal.name = "gallery"
	_gal.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_gal.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right.add_child(_gal)
	# 看图器**不走 `boot()`**（那是给真正的 app 用的）——
	# 手动把 bus 递下去、手动 build，见 gallery_view.gd 的文件头。
	_gal.bus = bus
	_gal.call("build")
	_gal.book_changed.connect(_on_book)

	# 制作名单那一页。跟看图器一样是常驻的一块，靠 `visible` 换 ——
	# 每次翻过来 new 一份的话，两份名单要重建三十几个 Label。
	_roll = ROLL.new()
	_roll.name = "credits"
	_roll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_roll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right.add_child(_roll)
	_roll.bus = bus
	_roll.call("build")

	_castv = CASTV.new()
	_castv.name = "cast"
	_castv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_castv.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right.add_child(_castv)
	_castv.bus = bus
	_castv.call("build")

	go(String(PAGES[0]["id"]), true)


## 看图器换了一本（多半是地图上点了一间屋跳到房间集）。
## **这边只改左边那一列的高亮和地址栏**，图那边已经自己跳完了。
func _on_book(key: String) -> void:
	if _syncing:
		return
	for p: Dictionary in PAGES:
		if String(p.get("gal", "")) == key and String(_cur()["id"]) != key:
			go(key, true)
			return


## 前进 / 后退那两颗。**符号是画的不是写的** ——
## term5x7 里没有 `<` `>`（那 69 个字形只有空格 ' - . / 0-9 : ? A-Z a-z），
## 用字体画的话英文档下是两个豆腐块。
func _arrow(parent: Control, dir: int) -> Button:
	var b := Button.new()
	b.custom_minimum_size = Vector2(96, 84)
	UI.button(b, false, 0)
	b.draw.connect(func() -> void:
		var c: Color = UI.C_INK if not b.disabled else UI.C_DIM
		if b.is_hovered() and not b.disabled:
			c = UI.C_KEY
		var m := b.size * 0.5
		var w := 15.0
		var pts := PackedVector2Array([
			m + Vector2(-w * dir, -w), m + Vector2(-w * dir, w),
			m + Vector2(w * dir, 0.0)])
		b.draw_colored_polygon(pts, c))
	b.pressed.connect(_step.bind(dir))
	parent.add_child(b)
	return b


# ============================================================================
#  翻页
# ============================================================================
## 去某一页。`push` = 记进历史（点左边的页签算，前进后退不算）。
func go(id: String, push: bool) -> void:
	if push:
		# 走了新的一步就把"前进"那一支砍掉 —— 所有浏览器都是这个行为。
		if _at >= 0 and _at < _hist.size() - 1:
			_hist = _hist.slice(0, _at + 1)
		if _at < 0 or _hist[_at] != id:
			_hist.append(id)
			_at = _hist.size() - 1
	refresh_lang()


func _step(dir: int) -> void:
	var n := _at + dir
	if n < 0 or n >= _hist.size():
		return
	_at = n
	refresh_lang()


func _cur() -> Dictionary:
	var id := _hist[_at] if _at >= 0 and _at < _hist.size() else ""
	for p: Dictionary in PAGES:
		if String(p["id"]) == id:
			return p
	return PAGES[0]


# ============================================================================
#  画
# ============================================================================
## 整页重画。**切语言和翻页走同一个入口** —— 分成两个函数的话
## 迟早有一条路忘了刷（老几屏都栽过）。
func refresh_lang() -> void:
	var p := _cur()
	UI.put(_url, PAGE_ROOT + String(p["id"]), UI.S_BODY)
	UI.tint(_url, UI.C_DIM)
	for id: String in _navs:
		var b: Button = _navs[id]
		var on: bool = id == String(p["id"])
		UI.row(b, on)
		var nav := ""
		for q: Dictionary in PAGES:
			if String(q["id"]) == id:
				nav = String(q["nav"])
		UI.put(b, tr(nav), UI.S_BODY)
		UI.tint(b, UI.C_KEY if on else UI.C_INK)
	_back.disabled = _at <= 0
	_fwd.disabled = _at >= _hist.size() - 1
	_back.queue_redraw()
	_fwd.queue_redraw()

	# ---- 右半边三块东西轮流出现：正文那一摞 / 看图器 / 制作名单
	var gal := String(p.get("gal", ""))
	var roll: bool = bool(p.get("roll", false))
	var cv: bool = bool(p.get("castv", false))
	_text_box.visible = gal == "" and not roll and not cv
	_gal.visible = gal != ""
	_roll.visible = roll
	_castv.visible = cv
	if cv:
		_castv.call("refresh_lang")
		return
	if roll:
		_roll.call("refresh_lang")
		return
	if gal != "":
		_syncing = true
		_gal.call("open_book", gal)
		_syncing = false
		_gal.call("refresh_lang")
		return

	# 正文整块重建。段落数、有没有图、要不要画角色排，每页都不一样 ——
	# 复用控件要先算清楚多退少补，重建一遍才十几个节点，不值得省。
	for c in _doc.get_children():
		c.queue_free()
	var t := text(_doc, tr(String(p["title"])), UI.S_HEAD)
	UI.tint(t, UI.C_KEY)
	rule(_doc, UI.C_DIM)
	if bool(p["cast"]):
		_draw_cast()
	for k: String in p["body"]:
		var l := text(_doc, tr(k), UI.S_BODY)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if String(p["img"]) != "":
		_draw_img(String(p["img"]))


func _draw_img(file: String) -> void:
	var path := IMG_DIR + file
	if not ResourceLoader.exists(path):
		return          # 图没烤出来就不画。缺一张图不该把整页拖垮。
	var t := TextureRect.new()
	t.texture = load(path)
	t.expand_mode = TextureRect.EXPAND_FIT_WIDTH_PROPORTIONAL
	t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	t.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_doc.add_child(t)


## 角色那一排：头像 + 名字 + 一句话。**两行三列**，不是横着排六个 ——
## 正文栏才 1400 宽，六个并排每个只剩 230，那句话会挤成一条竖着的字。
func _draw_cast() -> void:
	var g := GridContainer.new()
	g.columns = 3
	g.add_theme_constant_override("h_separation", 26)
	g.add_theme_constant_override("v_separation", 24)
	_doc.add_child(g)
	for c: Array in CAST:
		var cell := PanelContainer.new()
		cell.custom_minimum_size = Vector2(400, 0)
		UI.well(cell, 14)
		g.add_child(cell)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 16)
		cell.add_child(row)

		var pic := TextureRect.new()
		pic.custom_minimum_size = Vector2(130, 130)
		pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var pp := "res://2d/ui/portrait/%s.png" % String(c[0])
		if ResourceLoader.exists(pp):
			pic.texture = load(pp)
		row.add_child(pic)

		var col := VBoxContainer.new()
		col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		col.add_theme_constant_override("separation", 6)
		row.add_child(col)
		var nm := text(col, tr(String(c[1])), UI.S_BODY)
		UI.tint(nm, UI.C_KEY)
		var one := text(col, tr(String(c[2])), UI.S_TINY, true)
		one.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
