extends Object

## 「文件夹」里那些文件到底是什么 —— **目录和正文只有这一份出处**
##
## 用户令 2026-09-09：「牛来 os 里面添加文件夹部分 …… 邮件添加写的部分
## 并且可以选择文件」。所以"文件"这件事有**两个消费者**：
##
##     code/os/app_doc.gd    桌面上那个「文件夹」—— 翻和读
##     code/os/app_mail.gd   写信时挑附件
##
## 两边都从这儿取。附件存进存档的是**文件 id**（`send_mail` 的 `att`），
## 不是名字也不是正文 —— 名字要跟着语言变，正文以后还会长。
##
## ## 正文是**现算的**，存档里一个字都没有
##
## 通话记录 = 把 `PH_D<n>_<i>` 那几行接起来（就是每夜开场那通电话的原文）；
## 员工信息卡和工资记录 = 现读存档拼。理由跟邮件正文一模一样：把中文存进
## 存档的话，切成英文之后那些旧文件还是中文（memory/ui-text-label-i18n）。
##
## ## 静态函数里**不能用 `tr()`**
##
## `tr()` 是 Object 的实例方法。这个文件从头到尾是 static，所以走
## `TranslationServer.translate()` —— `tr()` 底下调的本来就是它，
## 查不到 key 时同样原样吐回来，两者对这个项目是等价的
## （切语言的唯一入口仍然是 `I18n.set_locale`，见 code/i18n.gd）。
##
## ## 证据夹现在是**空的**，这是有意的
##
## 用户令 2026-09-09：「我们后面收集现任 boss 的犯罪记录然后给市场局写邮件」。
## **犯罪记录是什么、怎么拿到、集齐之后怎么变成 boss —— 全是玩法设计，
## 由用户定**（memory/design-is-users-call：我自己推演出来的剧情被整篇否掉过）。
## 这儿只把位置留好：往下面 `EVID` 里加一条 + i18n 加名字和正文两行，
## 文件夹和写信的附件列表**两边同时就有了**，别处一行都不用改。


# ============================================================================
#  目录
# ============================================================================
## 三个文件夹。`id` 进代码，`name` 是翻译 key。
##
## 加一个文件夹 = 这里加一条 + `files_in()` 里给它一条分支。
const FOLDERS := [
	{"id": "call", "name": "DOC_F_CALL"},
	{"id": "me", "name": "DOC_F_ME"},
	{"id": "evid", "name": "DOC_F_EVID"},
]

## ## 证据夹里那五份（用户令 2026-09-09）
##
## 一条长这样：
##
##     {"id": …, "name": 标题的翻译 key, "body": 正文的翻译 key **前缀**,
##      "flag": 存档里的哪个键为真才算拿到}
##
## `flag` 留空 = 一直都在。加进来之后它自动出现在文件夹里、也自动
## 出现在写信那边的附件列表里，别处一行都不用改。
##
## ## `id` 跟 `flag` 故意写成一样的
##
## 一个是文件 id（存进邮件附件），一个是存档键（世界那边拿到了没有），
## 本来是两个东西。写成同一个字符串是为了**人能对上**：
## 界面上报错说 `evid_tax` 打不开，直接去存档里搜同名的键就行。
## 代码里两者仍然分开走，改一个不影响另一个。
##
## ## 正文是**一句一行**编号的，不是一整段
##
## `body` 是**前缀**：真正的文案是 `DOC_B_TAX_01` / `_02` / … ——
## 跟通话记录（`PH_D<夜>_<行号>`）一个路子，理由也一样：
## `i18n/ui.csv` 一行是一条，跨行的正文要么塞转义要么塞引号，
## 两种写法字形体检（art/script/check_i18n_glyphs.py）都认不出来。
## 编号从 01 起连着排，**碰到第一个查不到的就停**。
const EVID: Array = [
	{"id": "evid_tax", "name": "DOC_N_TAX",
		"body": "DOC_B_TAX", "flag": "evid_tax"},
	{"id": "evid_bribe", "name": "DOC_N_BRIBE",
		"body": "DOC_B_BRIBE", "flag": "evid_bribe"},
	{"id": "evid_log", "name": "DOC_N_LOG",
		"body": "DOC_B_LOG", "flag": "evid_log"},
	{"id": "evid_will", "name": "DOC_N_WILL",
		"body": "DOC_B_WILL", "flag": "evid_will"},
	{"id": "evid_weight", "name": "DOC_N_WEIGHT",
		"body": "DOC_B_WEIGHT", "flag": "evid_weight"},
	{"id": "evid_labor", "name": "DOC_N_LABOR",
		"body": "DOC_B_LABOR", "flag": "evid_labor"},
]


## 举报老板要用的那几份 —— **就是上面全部**。
##
## 单拎出一个函数是因为写信那边要用它判「材料齐没齐」，
## 而「齐」的定义只该有一处：以后加第六份证据，举报的门槛自己跟着涨。
static func evid_ids() -> PackedStringArray:
	var out := PackedStringArray()
	for e: Dictionary in EVID:
		out.append(String(e["id"]))
	return out

## 我的文件那一夹。这两份是**现读存档拼出来的**，永远都在。
const MINE := ["me_card", "me_pay"]


# ============================================================================
#  查
# ============================================================================
## 一共有几夜有电话原文。**不写死 5** —— 以后加了第六夜的台词，
## 通话记录那一夹自己就多一条。判据是那一夜的第 01 句在不在 i18n 里。
static func call_nights() -> int:
	var n := 0
	while _has("PH_D%d_01" % (n + 1)):
		n += 1
	return n


## 第 n 夜那通电话**听过没有**。
##
## 电话是在第 n 夜**开场**放的，而这台笔记本是在家里、两班之间开的 ——
## 所以手上有的永远是"已经上完的那几夜"，判据是 `n < 当前夜`。
## 第 6 夜起 night 不再推进（players_data.DUTY_FROM），那时候五夜全都听过了。
static func call_open(n: int) -> bool:
	return n < int(PlayersData.get_v("night"))


## 一个文件夹里有哪些文件。返回的每一条：
##
##     {"id": 文件 id, "name": 已经翻好的名字,
##      "open": 拿到了没有, "why": 没拿到时给玩家看的那句话}
##
## **锁着的也返回**，界面上压暗显示 —— 让人看得见"这儿以后会有东西"
## 比凭空少几行强（商店那几件不够职级的商品是同一个做法）。
static func files_in(fid: String) -> Array:
	var out: Array = []
	match fid:
		"call":
			for n in range(1, call_nights() + 1):
				var ok := call_open(n)
				if is_deleted("call_%d" % n):
					continue
				out.append({
					"id": "call_%d" % n,
					"name": _t("DOC_N_CALL") % n,
					"open": ok,
					"why": "" if ok else _t("DOC_LOCKED"),
				})
		"me":
			for id: String in MINE:
				if is_deleted(id):
					continue
				out.append({"id": id, "name": name_of(id), "open": true, "why": ""})
		"evid":
			for e: Dictionary in EVID:
				if is_deleted(String(e["id"])):
					continue
				var flag := String(e.get("flag", ""))
				var ok: bool = flag == "" or bool(PlayersData.get_v(flag, false))
				out.append({
					"id": String(e["id"]),
					"name": _t(String(e["name"])),
					"open": ok,
					"why": "" if ok else _t("DOC_LOCKED"),
				})
	return out


# ============================================================================
#  删文件（用户令 2026-09-09：「文件夹文件可以删除」）
# ============================================================================
## 这份被玩家删掉了没有。
##
## **删掉的从每一处列表里消失**：文件夹、写信挑附件，两边都走
## `files_in()`，所以过滤只写在那一个地方。
##
## 已经寄出去的信里那个附件**不受影响** —— 信里存的是 id，
## `name_of()` 照样查得到名字。删的是「我这儿还留着一份」，
## 不是「寄出去的那封作废」。
static func is_deleted(id: String) -> bool:
	return PlayersData.doc_deleted(id)


## 这份能不能删。**现在全部都能** —— 但留着这个函数，
## 是因为界面那颗键要问它，以后要护住某一份（比如员工信息卡）
## 只改这儿一处，不用去翻界面代码。
static func can_delete(id: String) -> bool:
	return not id.is_empty() and not is_deleted(id)

# ============================================================================
#  Windows 那一套：后缀 / 类型 / 大小 / 现在开哪几夹
# ============================================================================
## 用户令 2026-09-09：「每个内容目前都是 txt 文件」。所以界面上一律带后缀。
## **只加在显示名上，`id` 一个字不动** —— id 是存进存档的东西
## （邮件附件存的就是 id），给它加后缀等于把旧存档里的附件全指瞎。
const EXT := ".txt"


## 界面上那个带后缀的名字。
static func txt_name(id: String) -> String:
	return name_of(id) + EXT


## 这一份有多大（字节）。**按 UTF-8 真实字节算**，不是字符数 ——
## 一个汉字 3 字节，按字符算的话中英文两版同一份文件大小会差三倍，
## 而「这份文件多大」不该跟界面语言有关。
static func bytes_of(id: String) -> int:
	return body_of(id).to_utf8_buffer().size()


## 「几 KB」。Windows 就是这么显示的：**不足 1 KB 也写 1 KB**，不写 0。
static func size_text(id: String) -> String:
	return "%d KB" % maxi(1, int(ceil(bytes_of(id) / 1024.0)))


## 现在**只开通话记录**这一夹（用户令 2026-09-09：「目前只有谈话记录即可」）。
##
## 另外两夹（我的文件 / 证据）的定义和取数**原样留着，一行都没删** ——
## 要放出来只需把 id 加回这张表。删掉的话，证据夹那套「往 EVID 里加一条，
## 文件夹和写信附件两处同时就有」的接线也跟着没了，将来要重写。
## 2026-09-09 晚：证据夹跟着五份材料一起放出来。
## 「我的文件」那一夹仍然收着 —— 用户当时说的是「目前只有谈话记录即可」，
## 这一轮只要求了证据，没要求那一夹。
const SHOW := ["call", "evid"]


## 现在该显示的那几夹。**界面和写信附件都走这一个** —— 分两处的话
## 迟早出现「文件夹里看不见、写信却能挑到」。
static func folders() -> Array:
	var out: Array = []
	for f: Dictionary in FOLDERS:
		if SHOW.has(String(f["id"])):
			out.append(f)
	return out


## 全部文件夹里的全部文件，按文件夹分组：`[{"folder": 已翻好的名字,
## "files": files_in() 那种数组}, …]`。写信挑附件那一格用的就是它。
static func all_grouped() -> Array:
	var out: Array = []
	for f: Dictionary in folders():
		out.append({
			"folder": _t(String(f["name"])),
			"files": files_in(String(f["id"])),
		})
	return out


## 一个文件的名字（已翻好）。**id 认不出来就原样吐回去** ——
## 老存档里的附件指向一个后来改了名的文件时，界面上至少还看得见个 id，
## 比空着强。
static func name_of(id: String) -> String:
	if id.begins_with("call_"):
		return _t("DOC_N_CALL") % int(id.substr(5))
	if id == "me_card":
		return _t("DOC_N_CARD")
	if id == "me_pay":
		return _t("DOC_N_PAY")
	for e: Dictionary in EVID:
		if String(e["id"]) == id:
			return _t(String(e["name"]))
	return id


## 这个文件现在拿到了没有。
static func is_open(id: String) -> bool:
	if id.begins_with("call_"):
		return call_open(int(id.substr(5)))
	if id in MINE:
		return true
	for e: Dictionary in EVID:
		if String(e["id"]) == id:
			var flag := String(e.get("flag", ""))
			return flag == "" or bool(PlayersData.get_v(flag, false))
	return false


# ============================================================================
#  正文
# ============================================================================
## 一个文件的正文（已翻好，带换行）。拿不到的文件给一句"还没收到"。
static func body_of(id: String) -> String:
	if not is_open(id):
		return _t("DOC_B_LOCKED")
	if id.begins_with("call_"):
		return _call_body(int(id.substr(5)))
	if id == "me_card":
		return _card_body()
	if id == "me_pay":
		return _pay_body()
	for e: Dictionary in EVID:
		if String(e["id"]) == id:
			return _evid_body(String(e["body"]))
	return ""


## 一份证据的正文。**一句一行地接 i18n**，同 `_call_body()`。
##
## `pre` 是前缀：接 `<pre>_01`、`<pre>_02`… **碰到第一个查不到的就停**。
## 各份长短不一样（税务那份最长），写死行数一定会漏。
##
## 前缀本身要是就有一条翻译（`DOC_B_TAX`），那就是它 —— 给以后
## 「只有一句话的证据」留的口子，不用为一句话编个 `_01`。
static func _evid_body(pre: String) -> String:
	if _has(pre):
		return _t(pre)
	var lines := PackedStringArray()
	var i := 1
	while true:
		var k := "%s_%02d" % [pre, i]
		if not _has(k):
			break
		lines.append(_t(k))
		i += 1
	return "\n".join(lines)

## 第 n 夜那通电话的原文。**一句一行地照抄 i18n**，不改写、不摘要 ——
## 这份文件的意义就是"电话里到底怎么说的"，玩家可以回头对着查。
##
## 句子从 01 开始连着编号，**碰到第一个查不到的就停** ——
## 各夜句数不一样（36 / 12 / 12 / 21 / 18），写死会漏。
static func _call_body(n: int) -> String:
	var lines := PackedStringArray()
	var i := 1
	while true:
		var k := "PH_D%d_%02d" % [n, i]
		if not _has(k):
			break
		lines.append(_t(k))
		i += 1
	return "\n".join(lines)


## 员工信息卡：跟档案那扇窗上印的是同一批数（姓名 / 职位 / 夜班 / 资金），
## **字段名共用 `STF_*`** —— 同一个东西在两个窗口里叫两个名字最莫名其妙。
static func _card_body() -> String:
	var n := int(PlayersData.get_v("night"))
	var night := _t(PlayersData.night_key(n)) % n if PlayersData.is_duty(n) else str(n)
	var lines := PackedStringArray()
	lines.append("%s  %s" % [_t("STF_NAME"), PlayersData.player_name()])
	lines.append("%s  %s" % [_t("STF_RANK"), PlayersData.rank_text()])
	lines.append("%s  %s" % [_t("STF_NIGHT"), night])
	lines.append("%s  %d" % [_t("STF_MONEY"), int(PlayersData.get_v("money"))])
	return "\n".join(lines)


## 工资记录：把收件箱里**带钱的那些信**列成一张流水。
##
## 数据源就是存档里的 `mail`，不另存一份 —— 删掉一封信，这张单子上
## 那一行也跟着没了，这是对的：它本来就是"你手上还留着哪些凭据"。
static func _pay_body() -> String:
	var lines := PackedStringArray()
	var sum := 0
	for m: Dictionary in PlayersData.mail_list():
		var amt := int(m.get("amount", 0))
		if amt <= 0:
			continue
		var got := bool(m.get("claimed", false))
		lines.append("%s  %d  %s" % [
			_t("EL_NIGHT") % int(m.get("night", 0)), amt,
			_t("MAIL_CLAIMED") if got else _t("DOC_PAY_NO")])
		if got:
			sum += amt
	if lines.is_empty():
		return _t("DOC_PAY_NONE")
	lines.append("")
	lines.append("%s  %d" % [_t("DOC_PAY_SUM"), sum])
	return "\n".join(lines)


# ============================================================================
#  小工具
# ============================================================================
static func _t(key: String) -> String:
	return String(TranslationServer.translate(key))


## i18n 里有没有这一条。**查不到时 translate() 原样吐回 key**，
## 所以"翻出来还是自己"就等于没有这一条。
static func _has(key: String) -> bool:
	return _t(key) != key
