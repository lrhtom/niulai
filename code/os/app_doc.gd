extends "res://code/os/os_app.gd"

## 文件夹 —— 桌面上第六个 app（用户令 2026-09-09：「牛来 os 里面添加文件夹部分」）
##
## 三栏，左到右一路收窄的选择：**文件夹 -> 文件 -> 正文**。
## Windows 的资源管理器就是这个形状，这一屏本来就是照它做的
## （memory/niulai-os-desktop）。
##
## ## 2026-09-09 第二轮：**照 Windows 的「详细信息」视图重排**
##
## 用户令：「文件夹布局模仿 windows 布局 并且每个内容目前都是 txt 文件
## 目前只有谈话记录即可」。三处照着改：
##
## | Windows 有 | 这儿原来 | 现在 |
## |---|---|---|
## | 每行左边一个图标 | 只有字 | 夹子用 `doc.svg`、文件用 `txt.svg` |
## | 文件名带后缀 | 「第 1 夜通话」 | 「第 1 夜通话**.txt**」 |
## | 名称 / 类型 / 大小 三列 + 列头 | 只有名称一列 | 三列对齐 + 一条列头 |
##
## ## 每一行是**一个按钮套一个 HBox**，不是三个并排的按钮
##
## Windows 的一行整行都能点。三个按钮并排的话点在列缝上就没反应，
## 而且选中态得三块一起换。所以行还是**一个 Button**，里面盖一层
## `HBoxContainer`（`mouse_filter = IGNORE`，点击照样落到底下的按钮上）。
##
## 里层那个 HBox 必须用 **`set_anchors_and_offsets_preset`**，
## 不能用 `set_anchors_preset` —— 后者对已经在树里的节点会保留原尺寸、
## 把 offset 反算成负数，0x0 的行就永远是 0x0（memory/fnaf-engine-sandbox
## 里记的同一个坑，制作引擎第一轮六页全缩成一条就是它）。
##
## ## 这儿只管**画**，不管里面是什么
##
## 有哪些夹子、每个夹子里有哪些文件、正文是什么，全在
## `code/os/os_docs.gd`。**写信挑附件那一格读的是同一份**，
## 所以往那边加一条，文件夹和附件列表两处同时就有了。
## 「现在开哪几夹」也在那边（`DOCS.folders()`），这儿不判。
##
## ## 拿不到的文件**照样列出来**，压暗
##
## 通话记录是一夜一份、上完那一夜才有。少几行的话玩家根本不知道
## 这儿以后会多东西；压暗 + 一句「尚未收到」比凭空少几行清楚
## （商店那几件不够职级的商品是同一个做法）。
##
## ## 地址栏那一行写的是 **id 不是名字**
##
## `niulai:/docs/call/call_1` —— 跟浏览器那条假地址一个路子。
## 用翻译过的名字拼的话，切一次语言这行字就整条变了，
## 而"路径"给人的印象恰恰是不该变的东西。

const DOCS := preload("res://code/os/os_docs.gd")

## 三栏各留多宽。
##
## **中栏从 560 加到 1000**：详细信息视图要塞下 图标 + 名称 + 类型 + 大小
## 四格，560 的时候光类型和大小就占掉 450，名称只剩八十来像素。
## 左栏仍是 420：加了文件夹图标之后，360 会把「通话记录 (5)」切成「通话记」。
const FOLD_W := 420
const FILE_W := 1000
const ROW_H := 88

## 文件行里那几格。名称是**弹性**的，剩下三个定宽。
## 类型那格按最长的英文「TEXT DOCUMENT」量：S_TINY 档下约 250 px，留 300。
const ICON_W := 52
const TYPE_W := 240
const SIZE_W := 130
## 名称那一格**实际**有多宽：中栏宽度减掉左右内边距、图标、三道缝和两个定宽格。
##
## 算出来传给 `put_fit` 当上限，长名字自己降一档字号，**不会顶进类型那一列**。
## 第一版没算这个：TYPE_W 还是 300 时名称格只剩 424 px，而「第 1 夜通话.txt」
## 九个字在 S_BODY 档下要 432 —— 差 8 px，界面上就是「第 1 夜通话.t」后面
## 紧接着「文本文档」，看着像两列糊在一起。
const SEP := 14
const NAME_W := FILE_W - 32 - ICON_W - SEP * 3 - TYPE_W - SIZE_W
## 夹子那一格同理。**减的是 ROW_H 不是 ICON_W** —— 那颗按钮用的是 Button 自带的
## `icon` + `expand_icon`，图标会撑到按钮高度（ROW_H = 88），不是 ICON_W 那 52。
## 按 52 算的话上限给宽了 36 px，中文「通话记录 (5)」就会被切成「通话记录 (」。
const FOLD_TEXT_W := FOLD_W - 32 - ROW_H - SEP

var _path: Label
var _fold_box: VBoxContainer
var _file_box: VBoxContainer
var _head: Control
var _title: Label
var _body: Label
var _empty: Label

## 右栏底下那颗删除键（用户令 2026-09-09：「文件夹文件可以删除」）。
##
## **两下确认**，跟邮箱那颗一模一样：第一下把字换成「确认删除」，
## 第二下才真删。删的是**证据**的时候这一步尤其要紧 —— 世界上
## 那件东西已经拿走了（一个存档只能拿一次），文件再删掉，
## 举报老板那条线就断死在这儿，没有任何找回途径。
var _del: Button
var _del_armed := false

var _fold_btn: Array[Button] = []
var _file_btn: Array[Button] = []
## 当前这一夹里的文件（`os_docs.files_in()` 那种字典）。
var _files: Array = []
var _fold := 0
var _sel := 0


func build() -> void:
	var v := page()
	# 地址栏。**不是可以敲的框** —— 这台机器上没有"别的路径"可以去，
	# 做成能敲的只会让人试着敲然后发现没用。
	_path = text(v, "", UI.S_TINY, true)
	rule(v, UI.C_LO)

	var a := two_cols(v, FOLD_W)
	_fold_box = scroll_well(a[0], 10)
	_fold_box.add_theme_constant_override("separation", 4)

	var b := two_cols(a[1], FILE_W)
	var mid: VBoxContainer = b[0]
	mid.add_theme_constant_override("separation", 6)
	# ---- 列头。Windows 那条「名称 / 类型 / 大小」。
	# 它**不是按钮**（这儿不做排序），只是一行对齐的字 + 一条分隔线。
	_head = _row_cells(mid, ROW_H * 0.62)
	rule(mid, UI.C_LO)
	_file_box = scroll_well(mid, 10)
	_file_box.add_theme_constant_override("separation", 4)
	_empty = text(_file_box, "", UI.S_BODY, true)

	var right: VBoxContainer = b[1]
	right.add_theme_constant_override("separation", 12)
	_title = text(right, "", UI.S_HEAD)
	UI.tint(_title, UI.C_KEY)
	rule(right, UI.C_DIM)
	# 正文自己会折行，外面套一层能滚的凹区 —— 一夜的电话原文有三十多句，
	# 窗口再高也装不下。
	var well_ := scroll_well(right, 14)
	_body = text(well_, "", UI.S_BODY)
	_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL

	# 删除键钉在右栏最底下、靠右 —— 正文上面那一片是读的地方，
	# 一颗破坏性的键摆在那儿会被手滑点到。
	var keys := HBoxContainer.new()
	keys.add_theme_constant_override("separation", 20)
	right.add_child(keys)
	spacer(keys)
	_del = key_button(keys, "")
	_del.custom_minimum_size = Vector2(360, 96)
	_del.pressed.connect(_on_del)

	for i in DOCS.folders().size():
		var fb := Button.new()
		fb.name = "f_" + String((DOCS.folders()[i] as Dictionary)["id"])
		fb.custom_minimum_size = Vector2(0, ROW_H)
		fb.clip_text = true
		fb.icon = UI.icon("doc")
		fb.expand_icon = true
		fb.add_theme_constant_override("h_separation", 14)
		UI.row(fb, false)
		fb.pressed.connect(_pick_fold.bind(i))
		_fold_box.add_child(fb)
		_fold_btn.append(fb)


## 造一行「图标 | 名称 | 类型 | 大小」的格子。
##
## 返回那个 HBox，四个格子按加入顺序是它的 0..3 号孩子：
## `[0]` TextureRect（列头那行是空的）、`[1]` 名称、`[2]` 类型、`[3]` 大小。
##
## `host` 给 Button 时，HBox 会**盖满整个按钮**并且让开鼠标 ——
## 整行都能点，跟 Windows 一样。
func _row_cells(host: Control, h: float) -> HBoxContainer:
	var box := HBoxContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_theme_constant_override("separation", SEP)
	host.add_child(box)
	if host is Button:
		# **必须是 and_offsets 那个** —— 见文件头。
		box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		box.offset_left = 16.0
		box.offset_right = -16.0
	else:
		box.custom_minimum_size = Vector2(0, h)

	var ic := TextureRect.new()
	ic.custom_minimum_size = Vector2(ICON_W, 0)
	ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(ic)

	for w in [0, TYPE_W, SIZE_W]:
		var l := Label.new()
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		l.clip_text = true
		if w == 0:
			l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		else:
			l.custom_minimum_size = Vector2(w, 0)
		box.add_child(l)
	return box


## 一行里那三个 Label（名称 / 类型 / 大小）。
func _cell(box: Control, i: int) -> Label:
	return box.get_child(i + 1) as Label


func _pick_fold(i: int) -> void:
	if i == _fold:
		return
	_fold = i
	_sel = 0
	_del_armed = false
	refresh_lang()


## 换选一份文件。**上一份「举着的」确认必须收回来** —— 不收的话
## 在 A 上点一下删除、改点 B，再点一下就把 B 删了（邮箱那颗踩过）。
func _pick_file(i: int) -> void:
	if i != _sel:
		_del_armed = false
	_sel = i
	refresh_lang()


## 删。第一下举起确认，第二下真删。
##
## 删完 `_sel` 不动 —— 那一行整个没了，后面的往上顶一格，
## 于是选中的自然落到「下一份」上，跟资源管理器一个手感。
## `refresh_lang()` 里会把它夹回合法范围（删的是最后一份时）。
func _on_del() -> void:
	if _sel >= _files.size():
		return
	var id := String((_files[_sel] as Dictionary)["id"])
	if not DOCS.can_delete(id):
		return
	if not _del_armed:
		_del_armed = true
		refresh_lang()
		return
	_del_armed = false
	if PlayersData.delete_doc(id):
		say(tr("DOC_DELETED"))
		# **响在真删掉这一下**，不响在上面那次「举起确认」——
		# 那一下只是把键变成「确认删除」，文件还在（同邮箱）。
		sfx(S_DEL, DEL_DB)
	refresh_lang()
	# 写信那边挑附件的列表读的是同一份数据，得跟着少一行。
	changed()


func _fold_id() -> String:
	var fs: Array = DOCS.folders()
	return String((fs[clampi(_fold, 0, fs.size() - 1)] as Dictionary)["id"])


func refresh_lang() -> void:
	var folds: Array = DOCS.folders()
	# ---- 左：夹子 + 里面几份
	for i in _fold_btn.size():
		var f: Dictionary = folds[i]
		var on: bool = i == _fold
		var n: int = (DOCS.files_in(String(f["id"])) as Array).size()
		UI.row(_fold_btn[i], on)
		UI.put_fit(_fold_btn[i], "%s  (%d)" % [tr(String(f["name"])), n], UI.S_BODY, FOLD_TEXT_W)
		UI.tint(_fold_btn[i], UI.C_KEY if on else UI.C_INK)

	# ---- 列头
	UI.put_fit(_cell(_head, 0), tr("DOC_C_NAME"), UI.S_TINY, NAME_W)
	UI.put_fit(_cell(_head, 1), tr("DOC_C_TYPE"), UI.S_TINY, TYPE_W)
	UI.put_fit(_cell(_head, 2), tr("DOC_C_SIZE"), UI.S_TINY, SIZE_W)
	for i in 3:
		UI.tint(_cell(_head, i), UI.C_DIM)

	# ---- 中：这一夹里的文件。**整列重建** —— 换一夹行数就变了，
	# 而且通话记录会随着夜数解锁，复用控件要算的比重建多。
	_files = DOCS.files_in(_fold_id())
	for b in _file_btn:
		b.queue_free()
	_file_btn.clear()
	_sel = clampi(_sel, 0, maxi(0, _files.size() - 1))
	for i in _files.size():
		var d: Dictionary = _files[i]
		var id0 := String(d["id"])
		var fb := Button.new()
		fb.name = "d_" + id0
		fb.custom_minimum_size = Vector2(0, ROW_H)
		var on: bool = i == _sel
		var got: bool = bool(d["open"])
		UI.row(fb, on)
		fb.pressed.connect(_pick_file.bind(i))
		_file_box.add_child(fb)

		var box := _row_cells(fb, ROW_H)
		(box.get_child(0) as TextureRect).texture = UI.icon("txt")
		# 拿不到的那几份**图标一起压暗**，不然一行里字是灰的、图标是亮的，
		# 看着像图标没跟上。
		(box.get_child(0) as TextureRect).modulate = (
				Color(1, 1, 1, 1) if got else Color(1, 1, 1, 0.35))
		# **走 put_fit**：员工信息卡那类文件名里印的是玩家自己敲的名字，
		# 英文 locale 下 term5x7 画不出中文（memory/ui-text-label-i18n）。
		UI.put_fit(_cell(box, 0), DOCS.txt_name(id0), UI.S_BODY, NAME_W)
		# **这两列也走 put_fit** —— 英文 TEXT DOCUMENT 13 个字符，比中文
		# 「文本文档」宽一半，定宽 240 装不下，第一版切成了「TEXT DOCUM」。
		UI.put_fit(_cell(box, 1), tr("DOC_T_TXT"), UI.S_TINY, TYPE_W)
		# 拿不到的不写大小 —— 还没收到的东西说它多大是假的。
		# 没拿到的不写大小。**用 ASCII 的 `-` 不用 `—`** —— term5x7 里没有破折号，
		# 英文档下画出来是个豆腐块（memory/i18n-glyph-check）。
		UI.put_fit(_cell(box, 2), DOCS.size_text(id0) if got else "-", UI.S_TINY, SIZE_W)
		var col: Color = UI.C_DIM if not got else (UI.C_KEY if on else UI.C_INK)
		UI.tint(_cell(box, 0), col)
		for k in [1, 2]:
			UI.tint(_cell(box, k), UI.C_DIM)
		_file_btn.append(fb)
	_empty.visible = _files.is_empty()
	UI.put(_empty, tr("DOC_EMPTY"), UI.S_BODY)
	UI.tint(_empty, UI.C_DIM)

	# ---- 右：正文
	var id := ""
	# 空夹子右边不写「挑一个文件」—— 那儿根本没有东西可挑，
	# 照写等于让人以为自己漏点了什么。
	var nm := tr("DOC_EMPTY") if _files.is_empty() else tr("DOC_PICK")
	var body := ""
	if _sel < _files.size():
		var d2: Dictionary = _files[_sel]
		id = String(d2["id"])
		nm = DOCS.txt_name(id)
		body = DOCS.body_of(id)
	UI.put_fit(_title, nm, UI.S_HEAD)
	UI.tint(_title, UI.C_KEY)
	UI.put_fit(_body, body, UI.S_BODY)
	UI.tint(_body, UI.C_INK)

	# **下划线换成短横**：文件 id 是 `call_1` 这种，而 term5x7 里**没有 `_`**
	# （83 个字形，实测码位 95 不在表里），英文档下这一行会画成 `CALL▯1`。
	# 换字形不如换字符 —— 这一行是装饰性的假路径，`-` 一样读得通，
	# 而 id 本身（存档里那个）一个字都没动。
	# ---- 删除键。**没选中文件就整颗不出现**（空夹子那种情况）。
	_del.visible = id != "" and DOCS.can_delete(id)
	UI.put(_del, tr("DOC_DEL_OK") if _del_armed else tr("DOC_DEL"), UI.S_BODY)
	UI.button(_del, _del_armed)
	UI.tint(_del, UI.C_BAD if _del_armed else UI.C_INK)

	UI.put(_path, ("niulai:/docs/%s%s" % [_fold_id(),
			("/" + id) if id != "" else ""]).replace("_", "-"), UI.S_TINY)
	UI.tint(_path, UI.C_DIM)
