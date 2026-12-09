extends "res://code/os/os_app.gd"

## 档案 —— **人事档案**（原 `staff.tscn`；2026-09-07 重写进窗口，同日改成多人）
##
## 用户令 2026-09-07：「档案现在不止自己 还有其他人 先引入 CEO 和首席研究员」。
## 所以左边是一份**人员名单**，右边是选中那个人的档案。
##
## | 谁 | 档案里有什么 | 从哪来 |
## |---|---|---|
## | 你自己 | 姓名 / 职位 / 夜班 / 资金 | 存档；**姓名能就地改** |
## | CEO | 职位 / 办公室 / 备注 | `PEOPLE` 那张表 |
## | 首席研究员 | 同上 | 同上 |
## | 《牛来》导演 | 姓名 / 身份 / 致敬 / 版权声明 | 同上（**这一位有名字**）|
##
## ## 那两个人**没有名字**，这是有意的
##
## 游戏里从头到尾没给他们起过名 —— 开场电话里他自称"这儿的首席研究员"
## （i18n 的 `PH_D1_02`），6F 那两间办公室的门牌也只写职位。
## 所以档案上那一栏就是职位，**别替他们编名字**：这个公司里没人有名字
## 本身就是设定的一部分（memory/design-is-users-call：角色是用户的活）。
##
## 备注那一行也只写**游戏里已经成立的事**：电话是他打的、沙盘在他屋里。
## 要往下写故事，改 `STF_D_CEO` / `STF_D_CHIEF` 两条文案即可，这边不用动。
##
## ## 照片
##
## 你自己那张在**系统设置**里挑（用户令：头像可自定义），这儿只显示。
## 那两位用 `unknown.png`（问号）—— 公司给他们建了档，**照片那一栏是空的**。
## 要给他们画真肖像的话，往 `2d/ui/portrait/` 里丢图 + 这张表里填 `photo` 即可。
##
## ## 名字那一格钉死 cjk.ttf
##
## **玩家爱打什么打什么**。英文 locale 下用 term5x7 的话，一个中文名字会变成
## 一排豆腐块，而且是玩家自己刚敲进去的字。别的字段跟着 locale 走。

const PDATA := preload("res://code/players_data.gd")

## 工牌照片的框。180x180 的原图放大到这个尺寸（KEEP_ASPECT_CENTERED，不拉伸）。
const PHOTO := 300
## 左边名单那一栏多宽。
##
## 560 是按**最长的那条**留的：英文 CHIEF RESEARCHER 16 个字符、
## S_BODY 档下 480 px，扣掉行内边距要 536 —— 460 装不下
## （os_walk 量出来的；中文「首席研究员」才 300，**这次是按英文留**）。
const LIST_W := 560

## ## 名单
##
## `id` = `me` 的那条是**特殊的**：它的每一行都现读存档（名字还能改）。
## 别的都是静态的，字段全是翻译 key。
##
## 加一个人 = 这里加一条 + i18n 加职位和备注两行。`photo` 留空就是那张问号。
const PEOPLE := [
	{"id": "me", "post": "", "office": "", "bio": "", "photo": ""},
	{"id": "ceo", "post": "STF_P_CEO", "office": "6F", "bio": "STF_D_CEO",
		"photo": ""},
	# 首席研究员那张工牌照是**工作室 logo**（用户令 2026-09-08）——
	# 公司给他建了档，照片那一栏他放了个 logo 上去，很像他会干的事。
	{"id": "chief", "post": "MAIL_FROM_CHIEF", "office": "6F",
		"bio": "STF_D_CHIEF", "photo": "res://logo/logo_new.png"},
	# 《牛来》的导演（用户令 2026-09-08）。**他不是这家公司的人** ——
	# 这一条是致敬 + 同人声明，放进档案是因为这是整个 OS 里唯一"给人建档"
	# 的地方，而且玩家会去翻。
	#
	# 他跟上面两位相反：**这一条必须有名字**。上面两位没有名字是设定
	# （见文件头），而这一位是现实里的人，署名本身就是致敬的一部分。
	# 多出来的两个字段（`name` / `legal`）用 `get()` 读，别的条目不用补空值。
	{"id": "dir", "post": "STF_P_DIR", "office": "", "bio": "STF_D_DIR",
		"photo": "", "name": "STF_N_DIR", "legal": "STF_L_DIR"},
]

const NO_PHOTO := "res://2d/ui/portrait/unknown.png"

var _photo: TextureRect
var _rows: VBoxContainer
var _grid: GridContainer
var _notes: VBoxContainer
var _name: LineEdit
var _hint: Label
var _list: Array[Button] = []
var _sel := 0


func build() -> void:
	# **窗口里不再印一遍 app 名字**（标题栏已经写着「员工档案」了）。
	var v := page()
	var cols := two_cols(v, LIST_W)

	# ---- 左：人员名单
	_rows = scroll_well(cols[0], 10)
	_rows.add_theme_constant_override("separation", 4)
	for i in PEOPLE.size():
		var b := Button.new()
		b.name = "p_" + String(PEOPLE[i]["id"])
		b.custom_minimum_size = Vector2(0, 96)
		b.clip_text = true
		UI.row(b, false)
		b.pressed.connect(_select.bind(i))
		_rows.add_child(b)
		_list.append(b)

	# ---- 右：照片 + 几行数据
	# **右半边是能滚的**：导演那一条有两段长文字（致敬 + 版权声明），
	# 中文那档一段就有四五行，窗口再高也早晚装不下。横向滚动关掉，
	# 不然 autowrap 的 Label 会被撑成一条不折行的长龙。
	var scr := ScrollContainer.new()
	scr.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scr.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scr.size_flags_vertical = Control.SIZE_EXPAND_FILL
	cols[1].add_child(scr)

	var right := HBoxContainer.new()
	right.add_theme_constant_override("separation", 30)
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scr.add_child(right)

	var frame := PanelContainer.new()
	frame.custom_minimum_size = Vector2(PHOTO, PHOTO)
	frame.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	UI.well(frame, 6)
	right.add_child(frame)
	_photo = TextureRect.new()
	_photo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_photo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_photo.custom_minimum_size = Vector2(PHOTO - 20, PHOTO - 20)
	frame.add_child(_photo)

	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_theme_constant_override("separation", 16)
	right.add_child(col)
	_grid = GridContainer.new()
	_grid.columns = 2
	_grid.add_theme_constant_override("h_separation", 30)
	_grid.add_theme_constant_override("v_separation", 20)
	_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_child(_grid)
	# 备注和声明**不进那张两列表格**：表格左列钉了 300 px 给字段名，
	# 一段中文正文塞进右列只剩 490 px，会被折成一条八个字宽的长龙
	# （导演那条声明实测折了 20 行）。摆在表格底下就能吃满整个右半边。
	_notes = VBoxContainer.new()
	_notes.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_notes.add_theme_constant_override("separation", 14)
	col.add_child(_notes)
	spacer(col)

	# 改名那个框**建一次就一直留着**（不跟着 `_grid` 重建）——
	# 它带着焦点和光标，重建一次玩家正在敲的字就没了。
	# 不看它的时候 `visible = false`，看自己的时候挂回 `_grid` 里。
	_name = LineEdit.new()
	_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_name.add_theme_stylebox_override("normal", UI.box(UI.C_WELL, UI.C_DIM, 3, 0, 18))
	_name.add_theme_stylebox_override("focus", UI.box(UI.C_RAISE, UI.C_KEY, 3, 0, 18))
	UI.tint(_name, UI.C_KEY)
	_name.add_theme_color_override("caret_color", UI.C_KEY)
	# 长度上限**只有存档那一处是权威**，别在这儿再写一个数。
	_name.max_length = PDATA.NAME_MAX
	# 回车 = 改完了；点到别处 = 也算改完了。**两条都要接** ——
	# 只接回车的话，玩家敲完直接去点别的窗，名字就丢了。
	_name.text_submitted.connect(_on_submit)
	_name.focus_exited.connect(_commit)
	_hint = Label.new()
	_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE


func _select(i: int) -> void:
	if i == _sel:
		return
	# 换人之前先把可能改了一半的名字存下来。
	_commit()
	_sel = i
	refresh_lang()


func _who() -> Dictionary:
	return PEOPLE[clampi(_sel, 0, PEOPLE.size() - 1)]


func refresh_lang() -> void:
	for i in _list.size():
		var b := _list[i]
		var on: bool = i == _sel
		UI.row(b, on)
		# 你自己那一条印**你的名字**（玩家敲的字，可能是中文 -> put_fit）；
		# 别人印职位。
		if String(PEOPLE[i]["id"]) == "me":
			UI.put_fit(b, PlayersData.player_name(), UI.S_BODY)
		else:
			UI.put(b, tr(String(PEOPLE[i]["post"])), UI.S_BODY)
		UI.tint(b, UI.C_KEY if on else UI.C_INK)
	_detail()


## 右半边整块重建：**每个人的字段不一样**（你自己有夜班和资金，
## 别人有办公室和备注），复用控件要先算清楚多退少补，重建十来个节点更省心。
func _detail() -> void:
	var p := _who()
	# 改名框是常驻的（见 `build()`），重建前先摘出来，免得跟着一起被删。
	if _name.get_parent() != null:
		_name.get_parent().remove_child(_name)
	if _hint.get_parent() != null:
		_hint.get_parent().remove_child(_hint)
	for c in _grid.get_children():
		c.queue_free()
	for c2 in _notes.get_children():
		c2.queue_free()

	if String(p["id"]) == "me":
		_me()
	else:
		_npc(p)

	# 照片：自己那张跟着系统设置走，别人是那张问号。
	var tex: Texture2D = null
	if String(p["id"]) == "me" and bus != null:
		tex = bus.call("face_tex", bus.call("face_id"))
	else:
		var pp := String(p["photo"])
		if pp == "":
			pp = NO_PHOTO
		if ResourceLoader.exists(pp):
			tex = load(pp)
	_photo.texture = tex


## 自己这一张：姓名（能改）/ 职位 / 夜班 / 资金。
func _me() -> void:
	_field("STF_NAME")
	_grid.add_child(_name)
	# 名字**正在输入的时候不许覆盖**：这个函数在切语言和别的窗改存档时都会被调到，
	# 那一下按存档重置的话，玩家敲了一半的名字就没了。
	if not _name.has_focus():
		# 名字钉死 cjk（见文件头），字体和字号**成对钉** ——
		# 只钉一半就是 4.67 倍非整数缩放，点阵糊成一片。
		UI.put(_name, PlayersData.player_name(), UI.S_BODY, true)
		UI.tint(_name, UI.C_KEY)
	_name.visible = true

	var pad := Control.new()
	pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_grid.add_child(pad)
	_grid.add_child(_hint)
	UI.put(_hint, tr("STF_RENAME"), UI.S_TINY)
	UI.tint(_hint, UI.C_DIM)

	# 职位是**已经 tr() 过的**（RANK_INTERN -> INTERN / 实习生）。
	_row("STF_RANK", PlayersData.rank_text())

	# 夜班：考核期印数字，第 6 夜起印「正式值班 n」（用户令 2026-08-30）。
	# **`% n` 不能漏** —— EL_DUTY 里那个 `%d` 不填的话屏幕上会真的出现一串
	# "%d"（tr 不会因为你没填就把它拿掉），而且 term5x7 没有 `%` 字形。
	var n := int(PlayersData.get_v("night"))
	var night := tr(PlayersData.night_key(n)) % n if PlayersData.is_duty(n) else str(n)
	_row("STF_NIGHT", night)

	# 钱**只印数字，不带货币符号**：term5x7 那 69 个字形里没有 `$` `¥` `,`。
	# **要 int() 包一下**：JSON 读回来的数字全是 float，直接 str() 会印 "500.0"。
	_row("STF_MONEY", str(int(PlayersData.get_v("money"))), UI.C_KEY)


## 别人那一张：姓名 / 职位 / 办公室 / 备注 / 声明。
##
## **每一行都是可选的**：CEO 和首席研究员没有名字（设定，见文件头），
## 导演不在这栋楼里上班所以没有办公室。空着就整行不印 ——
## 印一行"办公室 ——"比不印更像是漏了数据。
func _npc(p: Dictionary) -> void:
	var nm := String(p.get("name", ""))
	if nm != "":
		_row("STF_NAME", tr(nm), UI.C_KEY)
	_row("STF_RANK", tr(String(p["post"])), UI.C_KEY)
	var off := String(p["office"])
	if off != "":
		_row("STF_OFFICE", off)
	_note("STF_NOTE", tr(String(p["bio"])), UI.C_INK)
	var lg := String(p.get("legal", ""))
	if lg != "":
		_note("STF_LEGAL", tr(lg), UI.C_DIM)


## 一整段会折行的长文字（备注 / 声明）。
##
## **高度不写死**：原来钉了 160，够备注那两句，不够导演那段版权声明。
## 交给 autowrap 自己算，外面那层 ScrollContainer 兜底。
func _note(key: String, txt: String, col: Color) -> void:
	var t := Label.new()
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	UI.put(t, tr(key), UI.S_BODY)
	UI.tint(t, UI.C_DIM)
	_notes.add_child(t)
	var l := Label.new()
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	UI.put(l, txt, UI.S_TINY)
	UI.tint(l, col)
	_notes.add_child(l)


## 左边那一列的字段名。
func _field(key: String) -> Label:
	var l := Label.new()
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.custom_minimum_size = Vector2(300, 0)
	UI.put(l, tr(key), UI.S_BODY)
	UI.tint(l, UI.C_DIM)
	_grid.add_child(l)
	return l


## 一整行：字段名 + 值。
func _row(key: String, val: String, col := UI.C_INK) -> void:
	_field(key)
	var l := Label.new()
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	UI.put(l, val, UI.S_BODY)
	UI.tint(l, col)
	_grid.add_child(l)


# ============================================================================
#  改名
# ============================================================================
## 回车：先存，再把焦点丢掉 —— 让人看得出"这下确实改完了"。
## **`release_focus()` 会触发 focus_exited**，也就是再走一遍 `_commit()`；
## 那边有"没变就一个字节都不写"的短路，所以重复调是安全的。
func _on_submit(_t: String) -> void:
	_commit()
	_name.release_focus()


## 把框里的名字落到存档。
##
## **没改就直接返回**：`focus_exited` 在每次焦点离开时都会响，
## 不短路的话光是点两下就写两遍盘。
func _commit() -> void:
	if _name == null or _name.text == PlayersData.player_name():
		return
	# **改成别的号在用的名字会被拒**（用户令 2026-09-09「存档玩家不可以同名」）。
	# 被拒的时候名字会自己弹回去 —— 光弹回去玩家会以为输入框坏了，
	# 所以把下面那行「点这里改名」的提示换成红字说清楚原因。
	var ok := PlayersData.set_player_name(_name.text)
	# **回写**：名字可能被规整过（首尾空格被吃掉、清空之后退回 Anonymous、
	# 超长被截断），被拒的时候则是整个弹回原名。
	# 不写回去的话框里显示的和存下来的是两个东西。
	UI.put(_name, PlayersData.player_name(), UI.S_BODY, true)
	UI.tint(_name, UI.C_KEY)
	if _hint != null:
		UI.put(_hint, tr("STF_NAME_TAKEN" if not ok else "STF_RENAME"), UI.S_TINY)
		UI.tint(_hint, UI.C_BAD if not ok else UI.C_DIM)
	if ok:
		changed()


## 这扇窗被关掉时也要存 —— 玩家敲完名字直接点右上角那个叉，
## `focus_exited` 在窗被 `queue_free()` 的路上不一定还轮得到。
func _exit_tree() -> void:
	# **先断线再存**：`_commit()` 末尾会广播 `save_changed`，
	# 而这一刻这个 app 自己还连着那条信号。
	super._exit_tree()
	_commit()
	# 改名框是从树上摘下来又挂回去的，可能正好不在树上 —— 自己收掉。
	if _name != null and _name.get_parent() == null:
		_name.queue_free()
	if _hint != null and _hint.get_parent() == null:
		_hint.queue_free()
