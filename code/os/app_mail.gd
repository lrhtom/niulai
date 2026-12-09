extends "res://code/os/os_app.gd"

## 邮箱（原 `mail.tscn` / `code/mail.gd`，2026-09-07 重写进窗口）
##
## **三页**（用户令 2026-09-09：「邮件添加写的部分 并且可以选择文件
## 联系人列表添加市场局」）：
##
##     收件箱   收到的信 —— 工资和赏金都在这儿领
##     已发送   自己寄出去的信
##     写信     联系人 + 主题 + 正文 + 附件 -> 寄出
##
## 前两页**共用同一套列表和详情**，只是筛的 `box` 不一样（`players_data.mail_in`）。
## 收件箱和已发送长得本来就该一样，做成两套界面只会有一套先过期。
##
## ## 为什么钱要"领"而不是自动到账
##
## 「有钱没领」是一个**看得见的状态**：任务栏托盘那个琥珀角标、列表里的
## 未读小方块、领取键亮着 —— 玩家一眼知道有事没办。自动加一笔数字的话，
## 通关那一下屏幕上什么都不会发生，钱是什么时候多的没人说得清。
##
## ## 文案不存在存档里，**玩家自己敲的字除外**
##
## 收到的信只存 `{id, kind, night, amount, read, claimed, to}`，
## **标题和正文是这里按 kind 查 i18n key 拼出来的** —— 把中文存进去的话，
## 切成英文那些旧信还是中文（memory/ui-text-label-i18n）。
##
## 自己写的信反过来：主题和正文是**玩家敲的**，原样存、原样显示，
## 切语言一个字都不动（跟存档里的 `name` 同理）。所以这两种信在
## `_title_of` / `_body_of` 里各走各的分支。
##
## ## 行数不再有上限
##
## 老版 `mail.tscn` 里躺着 16 行预生成的控件，第 17 封信显示不出来。
## 现在行是按存档现建的，多少封都排得下。

## 两封升职通知的 kind。**从 global.gd 取，别在这儿抄一份字面量** ——
## 抄错一个字母就变成一封标题正文都查不到 key 的信（不报错，
## 屏幕上直接印出 `MAIL_STAFF_T` 那串）。
const G := preload("res://code/global.gd")
## 附件挑哪些文件、文件叫什么名字 —— 跟「文件夹」那个 app 读的是同一份。
const DOCS := preload("res://code/os/os_docs.gd")

const ROW_H := 96
## 联系人那一行能写多宽：栏宽 560 - 凹区留白 20 - 行内边距 36。
const C_TEXT_W := 500.0

## 自己写的信的 kind。**跟收到的那几种是平级的一个值**，
## `_title_of` / `_body_of` / `_from_of` 三处都靠它分叉。
const OUT := "out"

## ## 每种信的落款（用户令 2026-09-07：邮件要有收件人和发件人名字）
##
## **三个名字全是游戏里已有的**，一个都不是我新编的：
##   · 牛来娱乐公司 —— 开场电话第一句（i18n 的 `PH_D1_01`）
##   · 首席研究员   —— 开场电话第二句（`PH_D1_02`），也是 6F 那间办公室的主人
##   · 老板         —— `RANK_BOSS`，电影让他暴富的那位（`PH_D4_12`）
##
## 谁寄什么按"谁管这件事"分：钱是公司发的；梦境测试是 5F 的研究项目，
## 首席研究员的活；转正是他亲口许的（`PH_D1_04`「连上五个夜班，
## 转正考核就算过了」）；升经理他管不着，那是老板的事。
##
## 表里没有的 kind 一律算公司寄的。
const FROM := {
	"wage": "MAIL_FROM_CO",
	"job": "MAIL_FROM_CO",
	"exam": "MAIL_FROM_CO",
	"cn_pay": "MAIL_FROM_CO",     ## 自定义夜报酬（Global.CN_PAY_KIND）
	"dream": "MAIL_FROM_CHIEF",
	"promo_staff": "MAIL_FROM_CHIEF",
	"promo_mgr": "MAIL_FROM_BOSS",
	## 军火广告是外面那家寄的；举报之后那两封是市场局寄的
	## —— 都是**别人**主动写给玩家的信，所以在这张表里，
	## 不在 CONTACTS 那张（那张是「你能回给谁」）。
	"arms": "MAIL_FROM_ARMS",
	"amr_thx": "MAIL_C_AMR",
	"amr_pay": "MAIL_C_AMR",
}

## ## 联系人（用户令 2026-09-09：「联系人列表添加市场局」）
##
## 前三条就是上面 `FROM` 那三个落款 —— **能给你写信的人，你就能回**，
## 所以这张表不另起名字，直接复用那三个翻译 key。
##
## 第四条**市场局**是这次新加的，也是这份名单存在的理由：
## 用户令 2026-09-09「我们后面收集现任 boss 的犯罪记录然后给市场局写邮件」。
## 收集到的材料放在「文件夹」的证据夹里，写信时当附件挑上（见 `DOCS`）。
## **举报寄出去之后发生什么由用户定** —— 这儿没有任何判定，
## 寄没寄过查 `PlayersData.has_sent_to()` 就知道（memory/design-is-users-call）。
const CONTACTS := [
	{"id": "co", "name": "MAIL_FROM_CO"},
	{"id": "chief", "name": "MAIL_FROM_CHIEF"},
	{"id": "boss", "name": "MAIL_FROM_BOSS"},
	{"id": "amr", "name": "MAIL_C_AMR"},
]

## 市场局那条的翻译 key。**举报判定认它**（见 `_is_amr`）——
## 认下标（3）的话，以后往 CONTACTS 中间插一条，举报就悄悄挪到
## 别人身上去了，而且不会报任何错。
const C_AMR := "MAIL_C_AMR"

## 结局表。举报成功之后要跳到哪一屏、跳完回哪儿，只有那儿一份。
const END := preload("res://code/endings.gd")

## 三页的页签文案，顺序就是页码。
const TABS := ["MAIL_TAB_IN", "MAIL_TAB_OUT", "MAIL_TAB_NEW"]
const T_IN := 0
const T_OUT := 1
const T_NEW := 2


# ---- 页签
var _tab := T_IN
var _tab_btn: Array[Button] = []

# ---- 收件箱 / 已发送（共用）
var _box_root: VBoxContainer
var _list: VBoxContainer
var _empty: Label
var _d_name: Label
var _d_sub: Label
var _d_desc: Label
var _d_amount: Label
var _n_to: Label
var _v_to: Label
var _n_from: Label
var _v_from: Label
var _n_att: Label
var _v_att: Label
var _claim: Button
var _del: Button
## 军火广告那封信上的「购买炸药」。**只在那一封上出现** ——
## 一颗常驻的灰键挂在工资单上，读起来像哪儿坏了。
var _buy: Button

# ---- 写信
var _new_root: VBoxContainer
var _c_head: Label
var _c_box: VBoxContainer
var _c_btn: Array[Button] = []
var _nn_to: Label
var _nv_to: Label
var _l_subj: Label
var _l_body: Label
var _l_att: Label
var _e_subj: LineEdit
var _e_body: TextEdit
var _v_att2: Label
var _b_pick: Button
var _b_clear: Button
var _b_send: Button
## 收件人是市场局、但材料还不齐时，附件下面那一行小字。
## **齐了就不印** —— 印一句「6/6」没有信息量，反而像在催。
var _rep_note: Label
## 写到一半的那封：收件人是 `CONTACTS` 的下标（-1 = 还没选），
## 附件是一串**文件 id**。**不进存档** —— 关掉窗就没了，跟真的邮件客户端
## 存草稿不一样；要存草稿得再加一个存档键，用户没提，先不加。
var _to := -1
var _att: Array[String] = []

# ---- 挑附件那一层
var _pick: Control
var _pick_list: VBoxContainer
var _pick_head: Label
var _pick_ok: Button

## 当前列表（**新的在前**）。存的是存档里那些字典**本身**，
## 改 read/claimed 就是改存档（`mail_in()` 只新建了外面那个数组）。
var _mail: Array = []
var _sel := 0
var _rows: Array[Button] = []

## 删除键的**二次确认**（用户令 2026-08-30「已经阅读的邮件可以删除」）。
##
## 删信改的是存档、没有撤销，所以按一下不直接删：第一下把键上的字换成
## 「确认删除」，第二下才真删。**不另开弹窗** —— 这里要防的只是"手滑点到"，
## 同一颗键上换个字就够了。换选别的信、删完、重读列表都会把它复位。
var _del_armed := false
## 正在重读收件箱。**`_on_save_changed` 看到它就退出** ——
## `_reload()` 中途会把某封标已读并广播一次，广播又打回自己身上，
## 于是一次重读会把行建两遍。不是错，是白干。
var _loading := false


func build() -> void:
	# 标题栏已经写着「邮箱」了，窗口里不再印一遍（见 os_app.gd 的 `head()` 那段）。
	var v := page()
	_build_tabs(v)

	_box_root = VBoxContainer.new()
	_box_root.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_box_root.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(_box_root)
	_build_box(_box_root)

	_new_root = VBoxContainer.new()
	_new_root.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_new_root.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_new_root.visible = false
	v.add_child(_new_root)
	_build_new(_new_root)

	# 挑附件那一层浮在**整个 app 上面**，所以挂在根上、`page()` 之后 ——
	# 这一套界面靠子节点顺序决定谁在上面，没有 z_index（同 os_desktop 的窗口）。
	_build_pick()

	_reload()


## 三颗页签。
func _build_tabs(parent: Control) -> void:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 6)
	parent.add_child(h)
	for i in TABS.size():
		var b := Button.new()
		b.name = "tab%d" % i
		b.custom_minimum_size = Vector2(320, 84)
		b.clip_text = true
		UI.row(b, false)
		b.pressed.connect(_go_tab.bind(i))
		h.add_child(b)
		_tab_btn.append(b)
	spacer(h)
	rule(parent, UI.C_LO)


# ============================================================================
#  收件箱 / 已发送
# ============================================================================
func _build_box(root: VBoxContainer) -> void:
	# 左栏 760 是按**最长的标题**留的：英文 PROMOTED TO MANAGER 加未读那两格
	# 前缀，S_BODY 档下排出来 630 px，扣掉行内边距要 694 —— 640 装不下
	# （2026-09-07 os_walk 量出来的）。中文那边最长才 240，**按英文留**
	# 正好跟别处相反，所以两门语言都要跑一遍量。
	var cols := two_cols(root, 760)
	_list = scroll_well(cols[0], 10)
	_list.add_theme_constant_override("separation", 4)
	_empty = text(_list, "", UI.S_BODY, true)

	var d := cols[1]
	d.add_theme_constant_override("separation", 14)
	_d_name = text(d, "", UI.S_HEAD)
	UI.tint(_d_name, UI.C_KEY)
	_d_sub = text(d, "", UI.S_TINY, true)

	# 收件人 / 发件人 / 附件。**放在标题下面、正文上面** —— 纸质公函就是这个位置。
	var head := GridContainer.new()
	head.columns = 2
	head.add_theme_constant_override("h_separation", 24)
	head.add_theme_constant_override("v_separation", 6)
	d.add_child(head)
	_n_to = text(head, "", UI.S_TINY, true)
	_n_to.custom_minimum_size = Vector2(180, 0)
	_v_to = text(head, "", UI.S_TINY)
	_n_from = text(head, "", UI.S_TINY, true)
	_n_from.custom_minimum_size = Vector2(180, 0)
	_v_from = text(head, "", UI.S_TINY)
	_n_att = text(head, "", UI.S_TINY, true)
	_n_att.custom_minimum_size = Vector2(180, 0)
	_v_att = text(head, "", UI.S_TINY)

	rule(d, UI.C_DIM)
	_d_desc = text(d, "", UI.S_BODY)
	_d_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	spacer(d)
	_d_amount = text(d, "", UI.S_HEAD)
	UI.tint(_d_amount, UI.C_KEY)

	var keys := HBoxContainer.new()
	keys.add_theme_constant_override("separation", 20)
	d.add_child(keys)
	_claim = key_button(keys, "", true)
	_claim.custom_minimum_size = Vector2(420, 96)
	_claim.pressed.connect(_on_claim)
	_del = key_button(keys, "")
	_del.custom_minimum_size = Vector2(360, 96)
	_del.pressed.connect(_on_del)
	_buy = key_button(keys, "", true)
	_buy.custom_minimum_size = Vector2(420, 96)
	_buy.pressed.connect(_on_buy)


# ============================================================================
#  写信
# ============================================================================
func _build_new(root: VBoxContainer) -> void:
	# 左栏 560：最长的一条是英文 NIULAI ENTERTAINMENT 20 个字符，
	# S_BODY 档下 600 px —— **装不下**，所以名字后面那句「已寄出」
	# 走的是 `put` 的 max_w 自适应（os_ui.put）。这一栏再宽的话
	# 右边写信那半边就不够摆输入框了。
	var cols := two_cols(root, 560)
	_c_head = text(cols[0], "", UI.S_TINY, true)
	_c_box = scroll_well(cols[0], 10)
	_c_box.add_theme_constant_override("separation", 4)
	for i in CONTACTS.size():
		var b := Button.new()
		b.name = "c_" + String((CONTACTS[i] as Dictionary)["id"])
		b.custom_minimum_size = Vector2(0, ROW_H)
		b.clip_text = true
		UI.row(b, false)
		b.pressed.connect(_pick_to.bind(i))
		_c_box.add_child(b)
		_c_btn.append(b)

	var f: VBoxContainer = cols[1]
	f.add_theme_constant_override("separation", 12)

	var head := GridContainer.new()
	head.columns = 2
	head.add_theme_constant_override("h_separation", 24)
	head.add_theme_constant_override("v_separation", 6)
	f.add_child(head)
	_nn_to = text(head, "", UI.S_TINY, true)
	_nn_to.custom_minimum_size = Vector2(180, 0)
	_nv_to = text(head, "", UI.S_TINY)

	_l_subj = text(f, "", UI.S_TINY, true)
	_e_subj = LineEdit.new()
	_e_subj.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_e_subj.custom_minimum_size = Vector2(0, 84)
	_style_edit(_e_subj)
	f.add_child(_e_subj)

	_l_body = text(f, "", UI.S_TINY, true)
	_e_body = TextEdit.new()
	_e_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_e_body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_e_body.custom_minimum_size = Vector2(0, 300)
	# 折行**按边界折**，不横向滚 —— 一封信横着拉出去看不见的话，
	# 玩家根本不知道自己写了什么。
	_e_body.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	_style_edit(_e_body)
	_e_body.add_theme_stylebox_override("read_only",
			UI.box(UI.C_WELL, UI.C_LO, 3, 0, 14))
	f.add_child(_e_body)

	_l_att = text(f, "", UI.S_TINY, true)
	_v_att2 = text(f, "", UI.S_TINY)
	_v_att2.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_rep_note = text(f, "", UI.S_TINY, true)
	UI.tint(_rep_note, UI.C_BAD)

	var keys := HBoxContainer.new()
	keys.add_theme_constant_override("separation", 20)
	f.add_child(keys)
	_b_pick = key_button(keys, "")
	_b_pick.custom_minimum_size = Vector2(360, 96)
	_b_pick.pressed.connect(_open_pick)
	_b_clear = key_button(keys, "")
	_b_clear.custom_minimum_size = Vector2(260, 96)
	_b_clear.pressed.connect(_clear_att)
	spacer(keys)
	_b_send = key_button(keys, "", true)
	_b_send.custom_minimum_size = Vector2(360, 96)
	_b_send.pressed.connect(_on_send)


## 输入框的皮。**字体钉死 cjk**（`pin_cjk`）—— 框里是**玩家自己敲的字**，
## 爱打什么打什么；英文 locale 下拿 term5x7 渲一句中文就是一排豆腐块
## （同 app_file 那个改名框）。字体和字号是成对钉的，别只钉一半。
func _style_edit(c: Control) -> void:
	UI.face(c, UI.S_BODY, true)
	UI.tint(c, UI.C_KEY)
	c.add_theme_color_override("caret_color", UI.C_KEY)
	c.add_theme_stylebox_override("normal", UI.box(UI.C_WELL, UI.C_DIM, 3, 0, 14))
	c.add_theme_stylebox_override("focus", UI.box(UI.C_RAISE, UI.C_KEY, 3, 0, 14))


# ============================================================================
#  挑附件
# ============================================================================
## 浮一层出来挑文件。**不用 FileDialog** —— 这些"文件"根本不在硬盘上，
## 它们是 `os_docs` 现算出来的（通话记录 / 员工信息卡 / 以后的证据）。
## 系统的文件框在这儿只会让人去翻真的磁盘。
func _build_pick() -> void:
	_pick = Control.new()
	_pick.name = "pickfiles"
	_pick.set_anchors_preset(Control.PRESET_FULL_RECT)
	_pick.visible = false
	add_child(_pick)

	# 挡住底下那一层。**必须 STOP** —— 不挡的话点在"弹窗外面"会点到
	# 底下的联系人和发送键，弹窗看着是模态的、其实不是。
	var scrim := ColorRect.new()
	scrim.color = Color(0.0, 0.0, 0.0, 0.55)
	scrim.set_anchors_preset(Control.PRESET_FULL_RECT)
	scrim.mouse_filter = Control.MOUSE_FILTER_STOP
	# 点在弹窗外面 = 收起来（同所有桌面系统的模态框）。
	scrim.gui_input.connect(_on_scrim)
	_pick.add_child(scrim)

	var panel := PanelContainer.new()
	panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	panel.offset_left = 120.0
	panel.offset_top = 70.0
	panel.offset_right = -120.0
	panel.offset_bottom = -70.0
	panel.add_theme_stylebox_override("panel",
			UI.box(UI.C_FACE, UI.C_HI, 3, 0, 24))
	_pick.add_child(panel)

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	panel.add_child(v)
	_pick_head = text(v, "", UI.S_HEAD)
	UI.tint(_pick_head, UI.C_KEY)
	rule(v, UI.C_DIM)
	_pick_list = scroll_well(v, 12)
	_pick_list.add_theme_constant_override("separation", 4)
	var keys := HBoxContainer.new()
	v.add_child(keys)
	spacer(keys)
	_pick_ok = key_button(keys, "", true)
	_pick_ok.custom_minimum_size = Vector2(360, 96)
	_pick_ok.pressed.connect(func() -> void: _pick.visible = false)


## 重建挑文件那一列。**按文件夹分组**，每组一行小标题 ——
## 平铺一列的话通话记录五份和以后的证据混在一起，分不出哪是哪。
func _fill_pick() -> void:
	for c in _pick_list.get_children():
		c.queue_free()
	for g: Dictionary in DOCS.all_grouped():
		var h := Label.new()
		h.mouse_filter = Control.MOUSE_FILTER_IGNORE
		UI.put(h, String(g["folder"]), UI.S_TINY)
		UI.tint(h, UI.C_DIM)
		_pick_list.add_child(h)
		var files: Array = g["files"]
		if files.is_empty():
			var e := Label.new()
			e.mouse_filter = Control.MOUSE_FILTER_IGNORE
			UI.put(e, tr("DOC_EMPTY"), UI.S_TINY)
			UI.tint(e, UI.C_DIM)
			_pick_list.add_child(e)
		for d: Dictionary in files:
			var id := String(d["id"])
			var got: bool = bool(d["open"])
			var on: bool = id in _att
			var b := Button.new()
			b.name = "pk_" + id
			b.custom_minimum_size = Vector2(0, ROW_H)
			b.clip_text = true
			UI.row(b, on)
			# 勾是画出来的，不是图标：`[X]` / `[ ]` 两个字形 term5x7 里都有
			# （2026-09-08 补标点那一轮加的方括号，见 memory/i18n-glyph-check）。
			UI.put(b, ("[X] " if on else "[ ] ") + String(d["name"])
					+ ("" if got else "   " + String(d["why"])), UI.S_BODY)
			b.disabled = not got
			UI.tint(b, UI.C_DIM if not got else (UI.C_KEY if on else UI.C_INK))
			if got:
				b.pressed.connect(_toggle_att.bind(id))
			_pick_list.add_child(b)


func _on_scrim(e: InputEvent) -> void:
	var mb := e as InputEventMouseButton
	if mb != null and mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
		_pick.visible = false


func _open_pick() -> void:
	_fill_pick()
	_pick.visible = true


func _toggle_att(id: String) -> void:
	if id in _att:
		_att.erase(id)
	else:
		_att.append(id)
	_fill_pick()
	_new_face()


func _clear_att() -> void:
	_att.clear()
	_new_face()


# ============================================================================
#  数据
# ============================================================================
## 当前看的是哪个箱子。
func _box_name() -> String:
	return "out" if _tab == T_OUT else "in"


## 重读存档并刷新整屏。**新信在最上面** —— 存档里是按发信顺序追加的，
## 这里倒过来。玩家关心的永远是最近那一封。
func _reload() -> void:
	_loading = true
	# 军火广告：**一开邮箱就发，一个存档一封**（用户令 2026-09-09）。
	# 挂在通关或者进楼那种时点上会漏 —— 玩家完全可能一直不打那些关。
	# 已经发过就一个字节都不动，见 `PlayersData.ensure_arms_mail`。
	PlayersData.ensure_arms_mail()
	_del_armed = false
	# `mail_in()` 新建的只是**外面那个数组**，里面每一条仍是存档里那个字典本身
	# —— 所以下面标已读、领赏金改的都是真存档。
	_mail = PlayersData.mail_in(_box_name())
	_mail.reverse()
	_sel = clampi(_sel, 0, maxi(0, _mail.size() - 1))
	# 一进来就把选中那封标已读 —— 详情本来就已经显示在右边了，
	# 不标的话托盘那个角标会赖着不走。
	var marked := _read_current()
	_rebuild_rows()
	refresh_lang()
	_loading = false
	# **广播放在最后**：托盘的未读角标要跟着变，但得等这边彻底刷完，
	# 不然广播会打回自己身上、在半建好的列表上再刷一遍。
	if marked:
		changed()


## 把选中那封标成已读。返回**这一下是不是真改了什么** ——
## 已经读过的信不该再写一次盘、也不该再广播一次。
func _read_current() -> bool:
	if _sel >= _mail.size():
		return false
	var m: Dictionary = _mail[_sel]
	if bool(m.get("read", false)):
		return false
	PlayersData.mark_read(int(m.get("id", -1)))
	m["read"] = true
	return true


## 这封是不是自己寄出去的。
func _is_out(m: Dictionary) -> bool:
	return String(m.get("kind", "")) == OUT


## 一封信的标题。工资信按夜数分两档：考核期印夜数，正式值班印固定标题。
func _title_of(m: Dictionary) -> String:
	var kind := String(m.get("kind", ""))
	var n := int(m.get("night", 0))
	# 自己写的那封：标题就是玩家敲的主题，没敲就印「无主题」。
	if kind == OUT:
		var s := String(m.get("subj", "")).strip_edges()
		return s if s != "" else tr("MAIL_NO_SUBJ")
	if kind == "wage":
		if PlayersData.is_duty(n):
			return tr("MAIL_DUTY_T")
		# **格式化之后才上屏**：key 里那个百分号 d 在 term5x7 里没有字形，
		# 原样显示就是个豆腐块（elevator.gd 的 EL_NIGHT 同一个坑）。
		return tr("MAIL_WAGE_T") % n
	if kind == "exam":
		return tr("MAIL_EXAM_T")
	if kind == G.CN_PAY_KIND:
		return tr("MAIL_CN_PAY_T")
	# 5F 梦境测试房那一封。**独一份的 kind**（f5_floor.DREAM_KIND）——
	# 一夜只能做一轮就是靠它去重的。
	if kind == "dream":
		return tr("MAIL_DREAM_T")
	if kind == PlayersData.ARMS_KIND:
		return tr("MAIL_ARMS_T")
	if kind == PlayersData.AMR_THX_KIND:
		return tr("MAIL_AMR_THX_T")
	if kind == PlayersData.AMR_PAY_KIND:
		return tr("MAIL_AMR_PAY_T")
	if kind == G.MAIL_PROMO_STAFF:
		return tr("MAIL_STAFF_T")
	if kind == G.MAIL_PROMO_MGR:
		return tr("MAIL_MGR_T")
	return tr("MAIL_JOB_T")


func _body_of(m: Dictionary) -> String:
	var kind := String(m.get("kind", ""))
	if kind == OUT:
		return String(m.get("body", ""))
	if kind == "wage":
		return tr("MAIL_DUTY_B") if PlayersData.is_duty(int(m.get("night", 0))) \
				else tr("MAIL_WAGE_B")
	if kind == "exam":
		return tr("MAIL_EXAM_B")
	if kind == G.CN_PAY_KIND:
		return tr("MAIL_CN_PAY_B")
	if kind == "dream":
		return tr("MAIL_DREAM_B")
	if kind == PlayersData.ARMS_KIND:
		return tr("MAIL_ARMS_B")
	# 市场局那两封**正文里带名字**，同两封升职通知：用信里存着的
	# 那个抬头，不是当前名字（玩家以后改名不该改掉旧信的抬头）。
	if kind == PlayersData.AMR_THX_KIND:
		return tr("MAIL_AMR_THX_B") % _to_of(m)
	if kind == PlayersData.AMR_PAY_KIND:
		return tr("MAIL_AMR_PAY_B") % _to_of(m)
	# 两封升职通知**正文里带名字**（用户令 2026-09-07「要附带角色的名字」）。
	# 用信里存着的那个抬头，不是当前名字 —— 见 players_data.post_mail。
	if kind == G.MAIL_PROMO_STAFF:
		return tr("MAIL_STAFF_B") % _to_of(m)
	if kind == G.MAIL_PROMO_MGR:
		return tr("MAIL_MGR_B") % _to_of(m)
	return tr("MAIL_JOB_B")


## 这封信的抬头。自己寄的那封收件人是**联系人**（翻译 key）；
## 收到的信抬头是玩家名字，老存档里没有 `to` 字段就退回当前名字。
func _to_of(m: Dictionary) -> String:
	if _is_out(m):
		return tr(String(m.get("to_key", "")))
	return String(m.get("to", PlayersData.player_name()))


## 这封信谁寄的（已经 tr 过）。自己寄的那封落款是**寄出那一刻**存下来的
## 玩家名字；别的按 kind 查表，表里没有的算公司寄的。
func _from_of(m: Dictionary) -> String:
	if _is_out(m):
		return String(m.get("from", PlayersData.player_name()))
	return tr(String(FROM.get(String(m.get("kind", "")), "MAIL_FROM_CO")))


## 附件那一行（已翻好的文件名，空的话返回空串）。
func _att_of(m: Dictionary) -> String:
	var a: Array = m.get("att", [])
	if a.is_empty():
		return ""
	var names := PackedStringArray()
	for id in a:
		names.append(DOCS.name_of(String(id)))
	return "   ".join(names)


# ============================================================================
#  界面
# ============================================================================
## 收件箱行数会变（收新信 / 删信 / 换箱子），所以整列重建。
func _rebuild_rows() -> void:
	for b in _rows:
		b.queue_free()
	_rows.clear()
	for i in _mail.size():
		var b := Button.new()
		b.name = "m%d" % i
		b.custom_minimum_size = Vector2(0, ROW_H)
		b.clip_text = true
		UI.row(b, false)
		b.pressed.connect(_select.bind(i))
		_list.add_child(b)
		_rows.append(b)
	_empty.visible = _mail.is_empty()


func _go_tab(i: int) -> void:
	if i == _tab:
		return
	_tab = i
	# 挑文件那一层是浮在最上面的，换页之前先收掉 ——
	# 不收的话它会盖在收件箱上，而那时候屏幕上已经没有"写信"了。
	_pick.visible = false
	_box_root.visible = i != T_NEW
	_new_root.visible = i == T_NEW
	if i == T_NEW:
		refresh_lang()
		return
	# 换箱子：选中位置归零。夹回去（clamp）的话选中的会是另一封不相干的信。
	_sel = 0
	_reload()


func refresh_lang() -> void:
	for i in _tab_btn.size():
		var on: bool = i == _tab
		UI.row(_tab_btn[i], on)
		UI.put(_tab_btn[i], tr(String(TABS[i])), UI.S_BODY)
		UI.tint(_tab_btn[i], UI.C_KEY if on else UI.C_INK)

	UI.put(_empty, tr("MAIL_OUT_EMPTY") if _tab == T_OUT else tr("MAIL_EMPTY"),
			UI.S_BODY)
	UI.tint(_empty, UI.C_DIM)

	for i in _rows.size():
		if i >= _mail.size():
			break
		var b := _rows[i]
		var m: Dictionary = _mail[i]
		var on2: bool = i == _sel
		var unread: bool = not bool(m.get("read", false))
		UI.row(b, on2)
		# 未读在标题前面挂一颗琥珀点。**用 `.` 不用 `!`** ——
		# term5x7 那几十个字形里没有叹号，英文档下会是个豆腐块。
		# 标题可能是**玩家自己敲的主题**，所以走 put_fit。
		UI.put_fit(b, ("- " if unread else "  ") + _title_of(m), UI.S_BODY)
		UI.tint(b, UI.C_KEY if (unread or on2) else UI.C_INK)
	_detail()
	_new_face()
	if _pick.visible:
		_fill_pick()
	UI.put(_pick_head, tr("MAIL_ATT_PICK"), UI.S_HEAD)
	UI.tint(_pick_head, UI.C_KEY)
	UI.put(_pick_ok, tr("MAIL_PICK_OK"), UI.S_BODY)


func _detail() -> void:
	var has: bool = _sel < _mail.size()
	_claim.visible = has
	_del.visible = has
	if not has:
		for l: Label in [_d_name, _d_sub, _d_desc, _d_amount,
				_n_to, _v_to, _n_from, _v_from, _n_att, _v_att]:
			UI.put(l, "", UI.S_BODY)
		_buy.visible = false
		# 附件那一行是**整行藏起来**的（见下面），清空文字不够 ——
		# 留着两个空 Label 会在那张两列表格里撑出一条空行。
		_n_att.visible = false
		_v_att.visible = false
		return

	var m: Dictionary = _mail[_sel]
	var amt := int(m.get("amount", 0))
	var claimed := bool(m.get("claimed", false))
	var out: bool = _is_out(m)
	# 标题可能是玩家敲的字 -> put_fit（理由同下面那句正文）。
	UI.put_fit(_d_name, _title_of(m), UI.S_HEAD)
	UI.tint(_d_name, UI.C_KEY)
	# 正文和抬头里可能有**玩家自己敲的名字** —— 英文 locale 下 term5x7
	# 画不出中文，`put_fit` 会当场换成 cjk（见 os_ui.put_fit）。
	UI.put_fit(_d_desc, _body_of(m), UI.S_BODY)
	UI.tint(_d_desc, UI.C_INK)

	UI.put(_n_to, tr("MAIL_TO"), UI.S_TINY)
	UI.put(_n_from, tr("MAIL_FROM"), UI.S_TINY)
	UI.tint(_n_to, UI.C_DIM)
	UI.tint(_n_from, UI.C_DIM)
	UI.put_fit(_v_to, _to_of(m), UI.S_TINY)
	UI.put_fit(_v_from, _from_of(m), UI.S_TINY)
	UI.tint(_v_to, UI.C_INK)
	UI.tint(_v_from, UI.C_INK)

	# 附件那一行**没附件就整行不印** —— 印一行「附件 ——」比不印更像漏了数据
	# （同 app_file 里 NPC 那几个可选字段）。
	var att := _att_of(m)
	_n_att.visible = att != ""
	_v_att.visible = att != ""
	UI.put(_n_att, tr("MAIL_ATT"), UI.S_TINY)
	UI.tint(_n_att, UI.C_DIM)
	UI.put(_v_att, att, UI.S_TINY)
	UI.tint(_v_att, UI.C_KEY)

	# 副标题：这封信是哪一夜的。**正式值班那一档也照印** ——
	# 那一档的标题全是同一句 MAIL_DUTY_T，不印夜数的话收件箱里一排信
	# 长得一模一样、分不出哪封是哪天的。
	UI.put(_d_sub, tr("EL_NIGHT") % int(m.get("night", 0)), UI.S_TINY)
	UI.tint(_d_sub, UI.C_DIM)

	# 金额那一行**只印数字**，货币符号交给左边那个词 —— term5x7 里
	# 没有 `$` `¥` `,` 这几个字形。
	UI.put(_d_amount, ("%s  %d" % [tr("MAIL_AMOUNT"), amt]) if amt > 0 else "",
			UI.S_HEAD)
	UI.tint(_d_amount, UI.C_KEY)

	# 自己寄出去的信**没有领取这回事**，那颗键整个不出现 ——
	# 挂一颗写着「没有赏金」的灰键在自己写的信上，只会让人以为哪儿出错了。
	#
	# 军火广告那封同理，而且还多一条理由：它右边有「购买炸药」那颗，
	# 三颗键并排 1240 像素，把窗口顶破了（2026-09-09 截图量出来的）。
	_claim.visible = not out and String(m.get("kind", "")) != PlayersData.ARMS_KIND
	if amt <= 0:
		UI.put(_claim, tr("MAIL_NONE"), UI.S_BODY)
		_claim.disabled = true
	elif claimed:
		UI.put(_claim, tr("MAIL_CLAIMED"), UI.S_BODY)
		_claim.disabled = true
	else:
		UI.put(_claim, tr("MAIL_CLAIM"), UI.S_BODY)
		_claim.disabled = false
	UI.button(_claim, not _claim.disabled)

	# 删除键。**赏金没领的信删不得** —— 删了等于把玩家挣到的钱静悄悄销毁，
	# 而且连补发都补不了（信没了，has_wage_for 就查不到那一夜发过工资）。
	# 所以这种信上键是灰的，并直接写明「先领赏金」，不让人去猜为什么按不动。
	var can: bool = PlayersData.can_delete(m)
	_del.disabled = not can
	UI.put(_del, (tr("MAIL_DEL_OK") if _del_armed else tr("MAIL_DEL")) if can
			else tr("MAIL_DEL_LOCK"), UI.S_BODY)
	UI.button(_del, _del_armed)
	UI.tint(_del, UI.C_BAD if _del_armed else UI.C_INK)

	# ---- 军火广告那封上的「购买炸药」（用户令 2026-09-09）
	#
	# 三种字：**已送达**（买过了）/ **购买 2000**（钱够）/ **资金不足**。
	# 最后那种键是灰的但**照样把价钱那行留在正文里** —— 让人知道
	# 还差多少，比一颗按不动的键强（同商店那几件不够钱的货）。
	var arms: bool = String(m.get("kind", "")) == PlayersData.ARMS_KIND
	_buy.visible = arms
	if arms:
		var owned := PlayersData.has_tnt()
		var afford: bool = PlayersData.money() >= PlayersData.TNT_COST
		var ok: bool = not owned and afford
		UI.put(_buy, tr("MAIL_TNT_OWNED") if owned
				else (tr("MAIL_BUY_TNT") if afford else tr("MAIL_TNT_POOR")),
				UI.S_BODY)
		_buy.disabled = not ok
		UI.button(_buy, ok)


## 写信那一页的字。**输入框里的字一个都不碰** —— 那是玩家敲的，
## 切一次语言就被重置的话，正在写的信当场没了（同 app_file 的改名框）。
func _new_face() -> void:
	UI.put(_c_head, tr("MAIL_CONTACTS"), UI.S_TINY)
	UI.tint(_c_head, UI.C_DIM)
	for i in _c_btn.size():
		var c: Dictionary = CONTACTS[i]
		var on: bool = i == _to
		var sent: bool = PlayersData.has_sent_to(String(c["name"]))
		UI.row(_c_btn[i], on)
		# 寄过信的人后面挂一句「已寄出」—— 这份名单以后会长，
		# 一眼看得出哪些已经联系过。
		# **给 max_w**：名字 + 那句话在英文档下比这一栏宽，让字号自己往下掉
		# 一档（os_ui.put -> I18n.fit_size），比把整栏拉宽划算。
		UI.put(_c_btn[i], tr(String(c["name"]))
				+ ("   " + tr("MAIL_C_SENT") if sent else ""), UI.S_BODY,
				false, C_TEXT_W)
		UI.tint(_c_btn[i], UI.C_KEY if on else UI.C_INK)

	UI.put(_nn_to, tr("MAIL_TO"), UI.S_TINY)
	UI.tint(_nn_to, UI.C_DIM)
	UI.put(_nv_to, tr(String((CONTACTS[_to] as Dictionary)["name"])) if _to >= 0
			else tr("MAIL_TO_NONE"), UI.S_TINY)
	UI.tint(_nv_to, UI.C_KEY if _to >= 0 else UI.C_DIM)

	UI.put(_l_subj, tr("MAIL_SUBJ"), UI.S_TINY)
	UI.tint(_l_subj, UI.C_DIM)
	UI.put(_l_body, tr("MAIL_BODY"), UI.S_TINY)
	UI.tint(_l_body, UI.C_DIM)
	UI.put(_l_att, tr("MAIL_ATT"), UI.S_TINY)
	UI.tint(_l_att, UI.C_DIM)
	# 只换字体不动内容 —— 框里是玩家敲的字。
	UI.face(_e_subj, UI.S_BODY, true)
	UI.face(_e_body, UI.S_BODY, true)

	var names := PackedStringArray()
	for id in _att:
		names.append(DOCS.name_of(String(id)))
	UI.put(_v_att2, "   ".join(names) if not names.is_empty()
			else tr("MAIL_ATT_NONE"), UI.S_TINY)
	UI.tint(_v_att2, UI.C_KEY if not names.is_empty() else UI.C_DIM)

	UI.put(_b_pick, tr("MAIL_ATT_PICK"), UI.S_BODY)
	UI.put(_b_clear, tr("MAIL_ATT_CLEAR"), UI.S_BODY)
	_b_clear.disabled = _att.is_empty()
	UI.button(_b_clear, false)
	# 收件人是市场局的时候，这颗键叫**举报**（用户令 2026-09-09：
	# 「点击举报后会跳转一个场景」）。同一颗键换个字 —— 再加一颗
	# 只在某个收件人下出现的键，写信这一页会长出一个只用一次的角落。
	var amr := _is_amr()
	UI.put(_b_send, tr("MAIL_REPORT") if amr else tr("MAIL_SEND"), UI.S_BODY)
	UI.button(_b_send, true)

	# 材料不齐时在附件下面挂一行红字，写清楚**齐了几份**。
	# 齐了就不印（印「6/6」没有信息量）。
	var need := DOCS.evid_ids().size()
	var got := _evid_att()
	_rep_note.visible = amr and not _report_ok()
	UI.put(_rep_note, tr("MAIL_REPORT_NEED") % [got, need], UI.S_TINY)
	UI.tint(_rep_note, UI.C_BAD)


# ============================================================================
#  交互
# ============================================================================
func _select(i: int) -> void:
	if i >= _mail.size():
		return
	# 换了一封信，上一封"举着的"确认必须收回来 ——
	# 不收的话在 A 上点一下删除、改点 B，再点一下就把 B 删了。
	_del_armed = false
	_sel = i
	var marked := _read_current()
	refresh_lang()
	if marked:
		changed()


## 收件人是不是市场局。**按翻译 key 认，不按下标**，见 `C_AMR`。
func _is_amr() -> bool:
	return _to >= 0 and String((CONTACTS[_to] as Dictionary)["name"]) == C_AMR


## 附件里有几份是**真证据**。
func _evid_att() -> int:
	var ids := DOCS.evid_ids()
	var n := 0
	for id in _att:
		if ids.has(String(id)):
			n += 1
	return n


## 这封举报够不够格：**六份证据一份都不能少**，多附别的文件不碍事。
##
## 用户令 2026-09-09：「如果给市场局的证据不足 或者错误 都会返还证据不足」。
## 第一版把「错误」读成了「附件里不能有别的东西」，要求附件**正好**是那六份
## （真证据数 == 附件总数）—— 2026-09-10 用户报 bug：「勾选了全部证据文件
## 勾选其他文件但是无法提交」。所以只查六份齐不齐；「错误」落在
## 「附的不是证据」上，那种情况真证据数本来就不够。
func _report_ok() -> bool:
	return _evid_att() >= DOCS.evid_ids().size()


## 草稿里的附件还拿不拿得到，拿不到的剔掉。返回**这一下是不是真剔了**。
##
## 附件是一串文件 id，挑完不寄、转头去「文件夹」把其中一份删了，
## 草稿里那个 id 还在 —— 附件栏照样印着它，证据还算 6/6，寄得出去
## （2026-09-10 用户报 bug：「选择完文件后但是不发送 然后玩家删除文件
## 会导致证据计数没有及时数据更新」）。删文件那边会广播 `save_changed`，
## 这边在 `_on_save_changed()` 里剔；`_on_send()` 寄之前再剔一次兜底。
## 判据跟挑附件那一列同源：`files_in()` 列不出来的，这儿也不留。
func _prune_att() -> bool:
	var keep: Array[String] = []
	for id in _att:
		if DOCS.is_open(id) and not DOCS.is_deleted(id):
			keep.append(id)
	if keep.size() == _att.size():
		return false
	_att = keep
	return true


func _pick_to(i: int) -> void:
	_to = i
	_new_face()


## 寄出去。三道门槛：**得有收件人**、**信不能是空的**（正文和附件至少有一样）。
## 挡下来的时候弹一句人话说清楚缺什么 —— 按了没反应是最难受的那种。
func _on_send() -> void:
	if _to < 0:
		say(tr("MAIL_NEED_TO"))
		return
	if _prune_att():
		_new_face()
	if _e_body.text.strip_edges() == "" and _att.is_empty():
		say(tr("MAIL_NEED_BODY"))
		return
	# ---- 举报（用户令 2026-09-09）
	#
	# 六份没附齐：**信不寄出去**，只回一句「证据不足」（多附别的文件不算错）。
	# 寄出去再说不合格的话，那封废信会永远留在已发送里，而且
	# 联系人那边会挂上「已寄出」—— 读起来像举报过了但没用。
	if _is_amr() and not _report_ok():
		say(tr("MAIL_REPORT_NEED") % [_evid_att(), DOCS.evid_ids().size()])
		_new_face()
		return
	var amr := _is_amr()
	PlayersData.send_mail(String((CONTACTS[_to] as Dictionary)["name"]),
			_e_subj.text, _e_body.text, _att)
	# 材料齐的举报寄出去 = 老板结局。**先落盘再切场景**：
	# `win_boss()` 里升职、发两封信、记结局都写了盘，切场景之后
	# 这个 app 连同整棵 OS 场景就没了，补不了。
	if amr:
		PlayersData.win_boss()
		changed()
		# **不淡黑**：结局那一屏本来就是黑底，从这儿硬切过去
		# 看见的就是一屏黑，再淡一次反而多一次闪。
		get_tree().change_scene_to_file(
				String((END.of(END.BOSS) as Dictionary)["scene"]))
		return
	say(tr("MAIL_SENT"))
	# 寄完把草稿清干净 + 跳到「已发送」：信寄走了，那一页还留着原文的话，
	# 分不出到底寄没寄出去（而且再按一下发送就是第二封）。
	_e_subj.text = ""
	_e_body.text = ""
	_att.clear()
	_to = -1
	_go_tab(T_OUT)
	changed()


## 删信。第一下举起确认，第二下真删。
func _on_del() -> void:
	if _sel >= _mail.size():
		return
	var m: Dictionary = _mail[_sel]
	if not PlayersData.can_delete(m):
		return
	if not _del_armed:
		_del_armed = true
		refresh_lang()
		return
	_del_armed = false
	if PlayersData.delete_mail(int(m.get("id", -1))):
		say(tr("MAIL_DELETED"))
		# **响在真删掉这一下**，不响在上面那次「按第一下武装」——
		# 那一下只是把键变成「确定删」，信还在。
		sfx(S_DEL, DEL_DB)
	_reload()
	changed()


## 买那件炸药（用户令 2026-09-09：「有一个购买炸药按钮 2000块」）。
##
## **不做二次确认**：2000 块买一件东西跟商店里买手电是一回事，
## 真正不可逆的是**按下去引爆**那一下，确认加在那儿（值班室桌上）。
func _on_buy() -> void:
	if not PlayersData.buy_tnt():
		return
	say(tr("MAIL_TNT_GOT"))
	sfx(S_BUY, BUY_DB)
	refresh_lang()
	changed()


func _on_claim() -> void:
	if _sel >= _mail.size():
		return
	var got := PlayersData.claim_mail(
			int((_mail[_sel] as Dictionary).get("id", -1)))
	if got <= 0:
		return
	say(tr("MAIL_GOT") % got)
	# 领到钱了才响；`got <= 0`（没赏金 / 已经领过）上面就 return 了。
	sfx(S_BUY, BUY_DB)
	# **重读而不是就地改**：claim_mail 动的是存档里那个字典，
	# `_mail` 里存的是同一批引用，但 money 变了 —— 重读一遍最省心，
	# 也顺手把别处（比如刚打完一夜）发生的改动一起吸收进来。
	_reload()
	changed()


## 别的窗改了存档（比如商店买了东西）。**这儿要重读收件箱** ——
## 通关发工资那条路也会往里加信。
func _on_save_changed() -> void:
	if _loading:
		return
	# 「文件夹」那扇窗删了文件：草稿附件里的那一份跟着没（见 `_prune_att`）。
	# 下面的 `refresh_lang()` 会重画附件栏 / 证据计数，挑文件那层开着也会重建。
	_prune_att()
	_mail = PlayersData.mail_in(_box_name())
	_mail.reverse()
	_sel = clampi(_sel, 0, maxi(0, _mail.size() - 1))
	if _rows.size() != _mail.size():
		_rebuild_rows()
	refresh_lang()
