extends "res://code/os/os_app.gd"

## 制作名单 —— **像电影结尾那样从下往上滚，滚完接着从头来**
##
## 用户令 2026-09-07：「添加制作人员的感谢名单 全部是 lrhtom
## 像放过电影结尾的播放幕后一样 循环播放」+「在游览器里面」。
##
## 所以它跟三本图集一样，是浏览器右半边的一块内容，不是独立的 app。
##
## ## 署名是**内容**不是占位
##
## 主署名每一项都是 `lrhtom`。这不是"还没填"—— 用户明说了全部是他。
## 而且这件事跟本作改编的那部电影是一个梗：《牛来》两个人手工做了五年
## （见 `NIULAI.md`），这边一个人把一整个 FNAF 同人从建模做到本地化。
## 美术 / 建模 / 动画 / 灯光四行**另外**署了 claude opus 5（用户令 2026-09-11）。
## **别"帮忙"往里补别人的名字。** 名单在 `code/credits_data.gd`，结局片尾共用那一份。
##
## ## 怎么做到无缝循环
##
## 名单**建两份摞在一起**，然后整块往上挪；挪过一份的高度就把偏移减掉
## 一份的高度 —— 那一刻第二份正好落在第一份原来的位置上，画面完全没变。
##
## 只挪一份、滚出去再瞬移回来的话，接缝那一帧会"跳"一下；
## 靠 `_process` 里判断"某一行到顶了就把它搬到底下"那种做法要维护一个
## 行队列，行数一改就容易错。摞两份是最笨也最不会错的一种。
##
## 代价是控件数量翻倍 —— 一共三十几行 Label，无所谓。
##
## ## 不在视野里就不动
##
## 浏览器翻到别的页时这一块 `visible = false`，`_process` 直接退出；
## 而且**每次重新露面都从头放**（`_y = 0.0`）—— 隔了十分钟回来接着上次
## 滚到一半的位置，看着像卡住了。

## 每秒往上滚多少像素（2560x1600 那个坐标系里）。
## 88 是照电影片尾的手感定的：一行 90 px 高，大约一秒一行。
const SPEED := 88.0
## 行距 / 段落之间空多少。
const LINE_GAP := 18
const BLOCK_GAP := 90
## 名单末尾留多长的空白再接下一遍。**不留的话最后一行和开头挨在一起**，
## 循环就看得出来了。
const TAIL := 420

## **名单本身不在这儿** —— 职位、署名、收尾那两句全在 `code/credits_data.gd`
## （用户令 2026-09-12「os里面的制作名单和结局那份名单使用同一份数据」）。
## 舆论结局片尾读的是同一个文件；这个脚本只管**循环滚**这一种摆法。
const DATA := preload("res://code/credits_data.gd")
## 致敬那一句跟「感谢游玩」之间空多少
const TRIBUTE_GAP := 36
## 致敬那一句最宽多宽，超了就自动缩字号（英文那句 52 个字符，按正文档排会比名单宽得多）。
## **定宽，不读 `_view.size.x`**：`refresh_lang()` 第一次调的时候视野还没排版、是 0 宽，
## 按那个缩的话英文会被压到很小，而且视野长大之后也不会再放大回来。
## 1800 = 浏览器里这一块实际约 2006 宽，左右各留一点。
const TRIBUTE_MAX_W := 1800.0

var _view: Control
var _roll: VBoxContainer
## 滚了多远。**只在 [0, 一份的高度) 里打转**，见文件头。
var _y := 0.0
## 一份名单多高。布局跑完才知道，所以每帧现取（`_roll.size.y * 0.5`）。
var _rows: Array[Array] = []


func build() -> void:
	var v := page()
	_view = Control.new()
	_view.name = "view"
	# **必须夹**：名单是从视野下面滚进来的，不夹的话它在窗口外面也画着。
	_view.clip_contents = true
	_view.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(_view)

	_roll = VBoxContainer.new()
	_roll.name = "roll"
	# **不要用锚点撑宽度。** 建这块的时候 `_view` 还是 0 宽，
	# 锚点 0..1 算出来的宽是 0、但控件不能窄过自己的最小宽（一行 960），
	# 于是引擎把 `offset_right` 写成了 +960；等 `_view` 长到 2006 宽之后，
	# 这块就变成 2006+960 = 2966 宽 —— 名单在这 2966 里居中，
	# 而你只看得见左边 2006，**整份名单看着偏右一大截**（截图里当场看出来的）。
	#
	# 所以宽度**每帧自己跟着 `_view` 设**（在 `_process` 里），锚点只留左上角。
	_roll.set_anchors_preset(Control.PRESET_TOP_LEFT)
	_roll.add_theme_constant_override("separation", LINE_GAP)
	_roll.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_view.add_child(_roll)
	# **两份**，摞在一起。
	_build_one()
	_build_one()
	visibility_changed.connect(_on_show)


## 建一份名单。两份一模一样 —— 循环就是靠这一点。
func _build_one() -> void:
	_title(_roll, "@name", UI.S_BIG, UI.C_KEY)
	_title(_roll, "@version", UI.S_TINY, UI.C_DIM)
	_gap(_roll, BLOCK_GAP)
	for key: String in DATA.CREW:
		_line(_roll, key)
	_gap(_roll, BLOCK_GAP)
	_title(_roll, "@thanks", UI.S_HEAD, UI.C_KEY)
	# 最后一句（用户令 2026-09-12「鸣谢字幕最后加一句 向全部给我们带来快乐的游戏作者 致敬」）
	_gap(_roll, TRIBUTE_GAP)
	_title(_roll, "@tribute", UI.S_BODY, UI.C_KEY)
	_gap(_roll, TAIL)


## `tag` 是这一行的身份（`@name` / `@version` / `@thanks` / `@tribute`），填字时按它认。
## **原来一律记成 "title"、填字时按"第几个标题"轮着猜（`t % 3`）** —— 收尾加了一句致敬之后
## 一份名单变成四个标题，轮着猜就整体错位一格：片名的位置印出版本号。按名字认就不会。
func _title(parent: Control, tag: String, base: int, col: Color) -> void:
	var l := Label.new()
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.autowrap_mode = TextServer.AUTOWRAP_OFF
	UI.put(l, "", base)
	UI.tint(l, col)
	parent.add_child(l)
	_rows.append([l, tag, base])


## 一行：**左边职位右对齐、右边名字左对齐**，两栏都贴着中线 ——
## 电影片尾就是这个版式，扫下来两列各自成一条竖直的边。
func _line(parent: Control, key: String) -> void:
	var h := HBoxContainer.new()
	h.alignment = BoxContainer.ALIGNMENT_CENTER
	h.add_theme_constant_override("separation", 40)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(h)

	var role := Label.new()
	role.custom_minimum_size = Vector2(DATA.COL_W, 0)
	role.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	# 两个名字那几行（美术 / 建模 / 动画 / 灯光）：职位对齐第一个名字，同结局那份
	role.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	role.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(role)

	var who := Label.new()
	who.custom_minimum_size = Vector2(DATA.COL_W, 0)
	who.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	who.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	who.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# 名字**不翻译、不换字体档**：人名两门语言下都是这几个字母。
	UI.put(who, DATA.names_of(key), UI.S_BODY)
	UI.tint(who, UI.C_KEY)
	h.add_child(who)
	_rows.append([role, key, UI.S_BODY])


func _gap(parent: Control, px: int) -> void:
	var c := Control.new()
	c.custom_minimum_size = Vector2(0, px)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(c)


# ============================================================================
#  滚
# ============================================================================
func _process(delta: float) -> void:
	# 翻到别的页就不动了 —— 那时候这一块是 `visible = false`。
	if not is_visible_in_tree() or _roll == null:
		return
	var half := _roll.size.y * 0.5
	if half <= 1.0:
		return                      # 布局还没跑完
	_y += SPEED * delta
	if _y >= half:
		_y -= half                  # 第二份正好接上第一份，画面不变
	# 宽度跟着视野走，见 `build()` 里那段。
	_roll.size.x = _view.size.x
	# 名单从视野**下沿**开始往上走。
	_roll.position = Vector2(0.0, _view.size.y - _y)


## 每次重新露面都从头放（见文件头）。
func _on_show() -> void:
	if is_visible_in_tree():
		_y = 0.0
		if _roll != null:
			_roll.size.x = _view.size.x
			_roll.position = Vector2(0.0, _view.size.y)


func refresh_lang() -> void:
	# **片名走 `GATE_TITLE`，不走 `application/config/name`。**
	#
	# 那个设置项只有一份、而且是英文（`Five night's at NIULAI`，也是
	# `user://` 目录名，改它会把存档挪走），中文界面下滚出来一行英文片名，
	# 跟主菜单上那行「牛来的五夜后宫」对不上。`GATE_TITLE` 本来就是
	# 主菜单顶上那行字，两处同一个 key = 永远一致。
	var nm := tr("GATE_TITLE")
	var ver := String(ProjectSettings.get_setting("application/config/version", ""))
	for row: Array in _rows:
		var l: Label = row[0]
		var key: String = row[1]
		var base: int = row[2]
		match key:
			"@name":
				UI.put(l, nm, base)
			"@version":
				UI.put(l, ver, base)
			"@thanks":
				UI.put(l, tr(DATA.THANKS), base)
			"@tribute":
				UI.put(l, tr(DATA.TRIBUTE), base, false, TRIBUTE_MAX_W)
			_:
				UI.put(l, tr(key), base)
				UI.tint(l, UI.C_INK)
