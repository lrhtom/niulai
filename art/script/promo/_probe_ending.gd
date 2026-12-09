extends Node2D

## 探针：**证据 / 举报 / 两个结局 / 监狱** 这一整条线
##
##     Godot --headless --path <项目> art/script/promo/_probe_ending.tscn
##
## 用户令 2026-09-09（分五次给的）。这条线上有六份证据、两封信、两个结局、
## 一个不可逆的监狱状态，横跨 7 个场景和 9 个文件 —— 手点一遍要二十分钟，
## 而且**大部分错误是静默的**（下面每一节都写了它防的是哪一种）。
##
## ## ⚠ 它会真的写盘 —— 所以**换一个存档位跑**
##
## `user://` 就是玩家真实的存档目录（memory/probe-deleted-user-save：
## 2026-09-08 在这儿删掉过用户上传的头像）。
##
## 这里**不搬开、不还原**，而是把 `PlayersData.slot` 设成 `SCRATCH`(9)：
## 那是游戏里不存在的一个位，对应 `user://save_9.json`，跟玩家的三个号
## 毫无关系。搬开-还原那一套的漏洞见 `SCRATCH` 上面那段。

const DOCS := preload("res://code/os/os_docs.gd")
const END := preload("res://code/endings.gd")
const PICK := preload("res://code/evidence/pickups.gd")
const CAMPICK := preload("res://code/evidence/cam_niulai.gd")
const STARTEV := preload("res://code/evidence/start_evid.gd")

## 探针专用的存档位。**9 号是游戏里不存在的位**（`PlayersData.SLOTS = 5`），
## 所以它对应的 `user://save_9.json` 跟玩家那三个号毫无关系。
##
## 2026-09-09 之前这儿走的是「搬开玩家的存档 -> 跑 -> 搬回来」，
## 结果被咬了两次：还原完之后进程还没退干净，这期间任何一次
## `save_data()` 都会把探针数据写回刚还原好的真文件。补了一句
## `load_data()` 之后又发生了一次 —— 那条路上「谁在什么时候写盘」
## 数不清，补哪一处都不算数。**换一个位跑，从根上不碰它们。**
const SCRATCH := 9

## 三层的场景 + 它们该有的 floor_key。
const FLOORS := {
	"res://floor_scene/floor2.tscn": "f2",
	"res://floor_scene/f5/floor5.tscn": "f5",
	"res://floor_scene/f6/floor6.tscn": "f6",
}

const TIMEOUT := 180.0

var _ok := 0
var _bad := 0


func _ready() -> void:
	if name != "runner":
		var r := Node2D.new()
		r.name = "runner"
		r.set_script(get_script())
		get_tree().root.add_child.call_deferred(r)
		get_tree().create_timer(TIMEOUT).timeout.connect(func() -> void:
			print("[end] TIMEOUT")
			get_tree().quit(2))
		return
	_use_scratch()
	_run()


func _exit_tree() -> void:
	if name == "runner":
		_wipe()


# ---------------------------------------------------------------- 隔离
## 切到探针那个位。**不动玩家的任何文件**，见 `SCRATCH`。
func _use_scratch() -> void:
	_wipe()
	PlayersData.slot = SCRATCH
	PlayersData.data = PlayersData.DEFAULT.duplicate(true)
	PlayersData.save_data()
	print("%s 用 %d 号位跑：%s" % ["[end]", SCRATCH,
			PlayersData.slot_path(SCRATCH)])


## 把探针那个位删掉。**幂等**，而且删的是一个玩家永远看不到的文件，
## 所以就算漏删也只是留个垃圾。
func _wipe() -> void:
	# 正本 + .tmp/.bak/.broken 一起删（players_data.slot_files，2026-09-11）
	for p: String in PlayersData.slot_files(SCRATCH):
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(p))




# ---------------------------------------------------------------- 断言
func _check(what: String, cond: bool, extra := "") -> void:
	if cond:
		_ok += 1
		print("  ok   %-52s %s" % [what, extra])
	else:
		_bad += 1
		print("  错!  %-52s %s" % [what, extra])


func _eq(what: String, got: Variant, want: Variant) -> void:
	_check(what, got == want, "= %s（应 %s）" % [got, want])


func _has(key: String) -> bool:
	return String(TranslationServer.translate(key)) != key


func _finish() -> void:
	print("[end] === %d 通过 / %d 失败 ===" % [_ok, _bad])
	_wipe()
	get_tree().quit(0 if _bad == 0 else 1)


# ============================================================================
## **带 await 的那几节必须 `await` 着调。**
##
## 2026-09-12 踩过：往 `_t_text()` 里加了一段要切语言、要实例化场景的检查
## （`_prison_fit`），它就变成了协程；而这儿是**裸调**的，于是 `_t_text()`
## 一挂起，`_run()` 就接着往下跑 —— `_t_jail()` 末尾那个 `reset()` 插在了
## `_prison_fit` 两次循环中间，把钱清成了 0，第二门语言的断言莫名其妙地红。
## 往任何一节里加 `await` 之前，先看这儿是不是 `await` 着调的。
func _run() -> void:
	_t_tables()
	await _t_text()
	_t_reachable()
	_t_take_and_delete()
	_t_arms()
	_t_boss()
	_t_jail()
	await _t_locked()
	await _t_scenes()
	_finish()


# ---------------------------------------------------------------- 表和表之间
## **防的是"两张表走散"**：证据在 os_docs 里有一条、存档里却没有那个键，
## 或者结局 id 在 players_data 和 endings.gd 里拼得不一样。
## 这两种都不报错 —— 表现分别是"文件永远打不开"和"结局记了但账号页不认"。
func _t_tables() -> void:
	print("[end] --- 表 ---")
	_eq("证据一共几份", DOCS.EVID.size(), 6)
	_eq("evid_ids() 跟 EVID 一样长", DOCS.evid_ids().size(), DOCS.EVID.size())
	for e: Dictionary in DOCS.EVID:
		var flag := String(e.get("flag", ""))
		_check("存档里有 %s 这个键" % flag, PlayersData.DEFAULT.has(flag))
		_check("%s 的 id 跟 flag 一致" % flag, String(e["id"]) == flag)
	# 两处结局 id **必须一字不差**（players_data 里抄了一份，见那儿的注释）
	_eq("END_BOSS 两处一致", PlayersData.END_BOSS, END.BOSS)
	_eq("END_BOOM 两处一致", PlayersData.END_BOOM, END.BOOM)
	_eq("END_MISSING 两处一致", PlayersData.END_MISSING, END.MISSING)
	_eq("END_OPINION 两处一致", PlayersData.END_OPINION, END.OPINION)
	# 互斥那张表也抄了一份（用户令 2026-09-11「如果达成舆论结局 那么无法达成失踪结局」）：
	# 走散了不报错 —— 表现是"入口挡住了、结局却还记得上"（或反过来）
	_eq("结局互斥表两处一致", str(PlayersData.END_LOCKED_BY), str(END.LOCKED_BY))
	_eq("挡住失踪结局的是舆论结局", String(END.LOCKED_BY.get(END.MISSING, "")), END.OPINION)
	for e2: Dictionary in END.ALL:
		var path := String(e2["scene"])
		_check("结局 %s 的场景在" % String(e2["id"]),
				ResourceLoader.exists(path), path)
		_check("结局 %s 的去处在" % String(e2["id"]),
				ResourceLoader.exists(String(e2["back"])), String(e2["back"]))


# ---------------------------------------------------------------- 文案
## **防的是"正文只有一行"**：证据正文是按 `<前缀>_01` 一条条接起来的
## （`os_docs._evid_body`），编号断一个就**静默截断** —— 界面上看不出
## 少了后半篇，只会觉得这份文件有点短。
func _t_text() -> void:
	print("[end] --- 文案 ---")
	for e: Dictionary in DOCS.EVID:
		var id := String(e["id"])
		_check("%s 有文件名" % id, _has(String(e["name"])))
		var n := END.lines(String(e["body"])).size()
		_check("%s 的正文有 %d 行（至少 5）" % [id, n], n >= 5)
	for e2: Dictionary in END.ALL:
		_check("结局 %s 有名字" % String(e2["id"]), _has(String(e2["name"])))
	_check("老板结局有正文", END.lines("END_BOSS").size() >= 5)
	_check("自爆结局有正文", END.lines("END_BOOM").size() >= 5)
	# 自爆结局的三件事（用户令 2026-09-09 第二版，推翻了「无人生还」）：
	# 无人伤亡 / 五体完好 / 几天后重建完毕。**按句数卡** ——
	# 逐句比对文案会在改一个字的时候误报，而句数少了就是漏写了一段。
	_check("自爆结局有十二句（无人伤亡 + 五体完好 + 重建）",
			END.lines("END_BOOM").size() >= 12,
			"实际 %d 句" % END.lines("END_BOOM").size())
	_check("牢房那一屏的字齐了",
			_has("PRISON_T") and _has("PRISON_MENU") and _has("PRISON_BRIBE")
			and END.lines("PRISON_B").size() >= 2)
	# 贿赂那颗键的字里**必须带 %d** —— 「花光你所有钱」的键不告诉人花多少就是坑。
	# 两门语言都查：`_prison_fit()` 里会切语言再各建一次，键面上真印出数来才算过
	_check("PRISON_BRIBE 里带着金额占位符", tr("PRISON_BRIBE").contains("%d"),
			tr("PRISON_BRIBE"))
	await _prison_fit()
	for k: String in ["END_NEXT", "MAIL_ARMS_T", "MAIL_ARMS_B", "MAIL_BUY_TNT",
			"MAIL_REPORT", "MAIL_REPORT_NEED", "MAIL_AMR_THX_T",
			"MAIL_AMR_THX_B", "MAIL_AMR_PAY_T", "MAIL_AMR_PAY_B",
			"ACC_ENDING", "ACC_END_NONE", "ACC_JAILED",
			"DOC_DEL", "DOC_DEL_OK", "DOC_DELETED", "TNT_ARM", "EV_GOT"]:
		_check("i18n 有 %s" % k, _has(k))


## 贿赂那颗键**装得下**吗 —— 两门语言、而且拿**最大的一笔钱**去试。
##
## 为什么拿 114514：那是举报成功继承的公司财产（`PlayersData.BOSS_PAY`），
## 全作能拿到的最大单笔。位数最多的时候不溢出，别的数就都不会。
func _prison_fit() -> void:
	var was := PlayersData.money()
	var was_jail := PlayersData.jailed()
	PlayersData.set_v("money", PlayersData.BOSS_PAY)
	for lang: String in ["zh_CN", "en"]:
		I18n.set_locale(lang)
		var sc: Node = (load("res://ending/prison.tscn") as PackedScene).instantiate()
		add_child(sc)
		await get_tree().process_frame
		await get_tree().process_frame
		var b := sc.find_child("bribe", true, false) as Button
		var scrim := sc.find_child("scrim", true, false) as ColorRect
		# 那一声（用户 2026-09-12 给的 jail_open.mp3）：装上了、不空、音量补了
		if lang == "zh_CN":
			var sp := sc.find_child("sfx_door", true, false) as AudioStreamPlayer
			_check("开门那一声装上了", sp != null and sp.stream != null)
			if sp != null and sp.stream != null:
				# **不循环** —— 一次性音效循环起来会一直响到换场景
				_check("那一声不循环", not bool(sp.stream.get("loop")) if sp.stream.has_method(&"get") else true)
				_check("那一声有长度（不是个空文件）", sp.stream.get_length() > 1.0,
						"%.2f 秒" % sp.stream.get_length())
				# 全作音效天花板是 effective 峰值 -13 dBFS（文件峰值 + volume_db）。
				# 这条素材峰值 -9.2，所以这儿必须补 -3.8；**丢了这一下它会超标**
				_check("音量补到了天花板（volume_db ≈ -3.8）",
						absf(sp.volume_db - (-3.8)) < 0.05, "%.2f dB" % sp.volume_db)
			# **键真的接上了**。这一条防的是"按下去什么也不发生" ——
			# 整条流程别处都测了，唯独"信号连没连"只有这儿看得见
			_check("贿赂键接到了 _on_bribe", b != null and b.pressed.get_connections().size() > 0)
			# 出去的那个场景得**真的存在**。写错一个字母的表现是"门开完卡在黑屏里"
			var outp := String(sc.get(&"OUT_SCENE"))
			_check("出狱去的场景存在：%s" % outp, ResourceLoader.exists(outp))
			_check("出狱去的是电梯厅、不是主菜单（用户令「之后到start场景」）",
					outp == "res://start.tscn", outp)
		if b == null or scrim == null:
			_check("牢房那一屏有 bribe 和 scrim 两个节点(%s)" % lang, false)
		else:
			# 键要整个落在那片压暗的黑底里 —— 溢出去就压在照片上读不清
			_check("贿赂键装得下(%s)：%.0f 宽，黑底 %.0f 宽"
					% [lang, b.size.x, scrim.size.x],
					b.size.x < scrim.size.x - 40.0, b.text)
			# 键面上**真印出了那笔钱**（不是把 "%d" 原样吐出来）
			_check("贿赂键印出了金额(%s)" % lang,
					b.text.contains(str(PlayersData.BOSS_PAY)), b.text)
		sc.queue_free()
		await get_tree().process_frame
	I18n.set_locale("zh_CN")
	PlayersData.set_v("money", was)
	if was_jail != PlayersData.jailed():
		PlayersData.set_v("jailed", was_jail)


# ---------------------------------------------------------------- 每份都拿得到
## **这一条是这个探针最值钱的一节。**
##
## 六份证据散在四个脚本里（楼里那张 SPOTS 表、监控里双击、标题屋那道条纹）。
## 少接一处的表现是：文件夹里那一份**永远是锁着的**，而举报又要求六份齐全
## —— 于是老板结局**永远打不出来**，并且没有任何报错。
##
## 所以这里把四处能拿到的 flag 收成一个集合，跟 EVID 那张表**双向**对：
## 少了报"拿不到"，多了报"没有这份文件"。
func _t_reachable() -> void:
	print("[end] --- 每份都拿得到 ---")
	var got := {}
	for k in PICK.SPOTS:
		for s: Dictionary in PICK.SPOTS[k]:
			var f := String(s.get("flag", ""))
			if f != "":
				got[f] = "floor " + String(k)
	got[CAMPICK.FLAG] = "cam01 双击"
	got[STARTEV.FLAG] = "标题屋横幅"
	for e: Dictionary in DOCS.EVID:
		var flag := String(e["flag"])
		_check("%s 有地方拿" % flag, got.has(flag), String(got.get(flag, "")))
	for f2 in got:
		var known := false
		for e2: Dictionary in DOCS.EVID:
			if String(e2["flag"]) == f2:
				known = true
		_check("世界上那件 %s 在 EVID 里有对应文件" % f2, known)
	# 看电影那颗：没有 flag，但必须有 url 和去处
	var movie := 0
	for s2: Dictionary in PICK.SPOTS["f5"]:
		if String(s2.get("kind", "")) == "movie":
			movie += 1
			_check("看电影那颗有 url", String(s2.get("url", "")) != "")
			_eq("看电影之后走到哪间屋", String(s2.get("dest", "")), "corm_c")
	_eq("看电影那颗只有一个", movie, 1)


# ---------------------------------------------------------------- 拿 + 删
func _t_take_and_delete() -> void:
	print("[end] --- 拿走 / 删掉 ---")
	var id := String((DOCS.EVID[0] as Dictionary)["id"])
	var flag := String((DOCS.EVID[0] as Dictionary)["flag"])
	_check("一开始拿不到 %s" % id, not DOCS.is_open(id))
	_check("拿不到的时候正文是那句「还没收到」",
			DOCS.body_of(id) == tr("DOC_B_LOCKED"))
	PlayersData.set_v(flag, true)
	_check("拿了之后打得开", DOCS.is_open(id))
	var body := DOCS.body_of(id)
	_check("正文是**多行**接起来的（不是只有第一句）",
			body.contains("\n"), "%d 字" % body.length())
	_check("大小算得出来", DOCS.bytes_of(id) > 100,
			"%d 字节 / %s" % [DOCS.bytes_of(id), DOCS.size_text(id)])

	# ---- 证据夹现在列得出来
	var in_evid := func() -> int:
		var n := 0
		for d: Dictionary in DOCS.files_in("evid"):
			if String(d["id"]) == id:
				n += 1
		return n
	_eq("证据夹里列得出这一份", in_evid.call(), 1)
	_check("证据夹在显示名单里", DOCS.SHOW.has("evid"))

	# ---- 删了之后**从每一处都消失**（文件夹和写信附件读的是同一份）
	_check("删之前允许删", DOCS.can_delete(id))
	_check("delete_doc 返回真", PlayersData.delete_doc(id))
	_eq("证据夹里没有了", in_evid.call(), 0)
	_check("再删一次返回假（幂等）", not PlayersData.delete_doc(id))
	var seen := false
	for g: Dictionary in DOCS.all_grouped():
		for d2: Dictionary in (g["files"] as Array):
			if String(d2["id"]) == id:
				seen = true
	_check("写信挑附件那边也没有了", not seen)
	# 存档里那个 flag **不该被删掉** —— 世界上那件东西已经拿走了，
	# 删的只是"我这儿还留着一份"。删了 flag 的话按钮会重新长出来。
	_check("世界上那件东西仍然算拿过了", bool(PlayersData.get_v(flag)))


# ---------------------------------------------------------------- 军火广告
func _t_arms() -> void:
	print("[end] --- 军火广告 / 炸药 ---")
	var n0 := PlayersData.mail_list().size()
	_check("第一次调发一封", PlayersData.ensure_arms_mail())
	_eq("信多了一封", PlayersData.mail_list().size(), n0 + 1)
	_check("第二次调不发（一个存档只有一封）",
			not PlayersData.ensure_arms_mail())
	var arms: Dictionary = {}
	for m in PlayersData.mail_list():
		if String((m as Dictionary).get("kind", "")) == PlayersData.ARMS_KIND:
			arms = m
	_check("找得到那封广告", not arms.is_empty())
	_eq("广告不带赏金", int(arms.get("amount", -1)), 0)

	# ---- 买
	PlayersData.set_v("money", 0)
	_check("没钱买不了", not PlayersData.buy_tnt())
	_check("买不成的时候一分钱没动", PlayersData.money() == 0)
	PlayersData.set_v("money", PlayersData.TNT_COST)
	_check("钱够就买得到", PlayersData.buy_tnt())
	_eq("钱扣干净了", PlayersData.money(), 0)
	_check("手上有炸药了", PlayersData.has_tnt())
	_check("买第二件不给买", not PlayersData.buy_tnt())

	# 删掉那封信之后**不会补发**（判据是 arms_sent 不是"信在不在"）
	PlayersData.mark_read(int(arms.get("id", -1)))
	_check("删掉那封广告", PlayersData.delete_mail(int(arms.get("id", -1))))
	_check("删了也不补发", not PlayersData.ensure_arms_mail())


# ---------------------------------------------------------------- 举报成功
func _t_boss() -> void:
	print("[end] --- 举报成功 ---")
	PlayersData.set_v("money", 0)
	var n0 := PlayersData.mail_list().size()
	_check("win_boss 第一次返回真", PlayersData.win_boss())
	_eq("职级变成老板", int(PlayersData.rank()), int(PlayersData.Rank.BOSS))
	_eq("市场局寄来两封", PlayersData.mail_list().size(), n0 + 2)
	var thx := 0
	var pay := 0
	for m in PlayersData.mail_list():
		var d: Dictionary = m
		if String(d.get("kind", "")) == PlayersData.AMR_THX_KIND:
			thx += 1
			_eq("感谢信不带钱", int(d.get("amount", -1)), 0)
		if String(d.get("kind", "")) == PlayersData.AMR_PAY_KIND:
			pay += 1
			_eq("继承款是 114514", int(d.get("amount", -1)),
					PlayersData.BOSS_PAY)
	_eq("感谢信一封", thx, 1)
	_eq("继承款一封", pay, 1)
	_check("记下了老板结局", PlayersData.has_ending(END.BOSS))
	_check("再调一次不重复发钱", not PlayersData.win_boss())
	_eq("信没有变多", PlayersData.mail_list().size(), n0 + 2)
	# 钱**要领了才到账**（同工资信），所以现在还是 0
	_eq("钱还没到账（要自己领）", PlayersData.money(), 0)
	var got := 0
	for m2 in PlayersData.mail_list():
		var d2: Dictionary = m2
		if String(d2.get("kind", "")) == PlayersData.AMR_PAY_KIND:
			got = PlayersData.claim_mail(int(d2.get("id", -1)))
	_eq("领了之后到账", got, PlayersData.BOSS_PAY)
	_eq("钱数对得上", PlayersData.money(), PlayersData.BOSS_PAY)


# ---------------------------------------------------------------- 进监狱
func _t_jail() -> void:
	print("[end] --- 自爆 / 监狱 ---")
	_check("一开始没蹲监狱", not PlayersData.jailed())
	# 炸楼之前先让他手里有一件炸药 —— 下面要查它被用掉了
	PlayersData.set_v("tnt", true)
	_check("炸之前手里有炸药", PlayersData.has_tnt())
	_check("go_to_jail 第一次返回真", PlayersData.go_to_jail())
	# **炸药用掉了**（用户令 2026-09-12「办公室里面也不要出现炸药 炸药用完了毕竟」）。
	# 原来是故意留着 true 的，理由是"这个号再也不回值班室"——贿赂出狱把那个前提废了
	_check("炸完炸药就没了（桌上不该再摆一件）", not PlayersData.has_tnt())
	_check("蹲上了", PlayersData.jailed())
	_check("记下了自爆结局", PlayersData.has_ending(END.BOOM))
	_check("再调一次返回假（幂等）", not PlayersData.go_to_jail())
	_eq("结局只记了两个", PlayersData.endings().size(), 2)

	# 账号页那张卡读的是 slot_info，**它得能读到这两样**
	var info := PlayersData.slot_info(PlayersData.slot)
	_check("slot_info 带结局", (info["endings"] as Array).size() == 2,
			str(info["endings"]))
	_check("slot_info 带监狱标记", bool(info["jailed"]))
	var names := END.names_of(info["endings"] as Array)
	_check("结局名字翻得出来（不是原样吐 id）",
			not names.contains(END.BOSS) and names.length() > 2, names)

	# ---- 贿赂出狱（用户令 2026-09-12）
	PlayersData.set_v("money", 777)
	PlayersData.set_v("tnt", true)                 # 老存档那种：蹲着监狱还带着炸药
	var paid := PlayersData.bribe_out()
	_eq("贿赂交出去的正好是全部的钱", paid, 777)
	_eq("钱清零了", PlayersData.money(), 0)
	_check("不蹲了", not PlayersData.jailed())
	_check("顺手把老存档里那件炸药也清了", not PlayersData.has_tnt())
	# **结局记录要留着** —— 放出来不等于没炸过
	_check("自爆结局还记着（放出来 ≠ 没炸过）", PlayersData.has_ending(END.BOOM))
	_check("没蹲监狱时再贿赂返回 -1", PlayersData.bribe_out() < 0)
	# **没钱也得放人**：蹲着监狱挣不到钱，要求有钱就等于永远卡死
	PlayersData.go_to_jail()
	PlayersData.set_v("money", 0)
	_eq("身上 0 块也放得出来（交出去 0）", PlayersData.bribe_out(), 0)
	_check("0 块贿赂之后也真的不蹲了", not PlayersData.jailed())

	# 记忆消除器要能把人放出来 —— 不然那个号永远是死的
	PlayersData.go_to_jail()
	_check("为下一条断言重新关进去", PlayersData.jailed())
	PlayersData.reset()
	_check("记忆消除器之后不再蹲监狱", not PlayersData.jailed())
	_eq("结局也一起清了", PlayersData.endings().size(), 0)


# ---------------------------------------------------------------- 三层真的挂上了
## **防的是"挂错父节点"**：`pickups` 算的是屏幕坐标，挂在场景根（Node2D）
## 底下的话相机一平移它就跟着跑，而且**不报错**。
## 所以这里真的把三层实例化出来，看它有没有找到楼层、有没有建出按钮。
func _t_scenes() -> void:
	print("[end] --- 三层挂上了没有 ---")
	for path in FLOORS:
		var ps := load(path) as PackedScene
		if ps == null:
			_check("加载 %s" % path, false)
			continue
		var sc := ps.instantiate()
		add_child(sc)
		for i in 6:
			await get_tree().process_frame
		var node := _find_pick(sc)
		_check("%s 里有 pickups" % path.get_file(), node != null)
		if node != null:
			_eq("  floor_key", String(node.get("floor_key")), String(FLOORS[path]))
			_check("  找到了这一层的根", node.get("_floor") != null)
			_check("  在 CanvasLayer 底下（不是世界空间）",
					_in_canvas_layer(node))
			var btns: Array = node.get("_btns")
			_eq("  建出来几颗", btns.size(),
					(PICK.SPOTS[String(FLOORS[path])] as Array).size())
		sc.queue_free()
		await get_tree().process_frame


func _find_pick(n: Node) -> Node:
	if n.get_script() == PICK:
		return n
	for c in n.get_children():
		var r := _find_pick(c)
		if r != null:
			return r
	return null


func _in_canvas_layer(n: Node) -> bool:
	var p := n.get_parent()
	while p != null:
		if p is CanvasLayer:
			return true
		if p is Node2D:
			return false          # 先撞上 Node2D = 在世界空间里，错了
		p = p.get_parent()
	return false


# ---------------------------------------------------------------- 舆论结局挡掉失踪结局
## 用户令 2026-09-11：「如果达成舆论结局 那么无法达成失踪结局」。
##
## **防的是"只挡了一头"**：入口（B2 那台录音机的热区）和记录（`add_ending`）是两处，
## 少挡一处的表现分别是"点得到、演完了却不记"和"记得上、只是没入口"，两种都不报错。
## 顺带查一条**不许回头改老记录**：先有失踪、后打赢 boss，那条老记录得留着。
func _t_locked() -> void:
	print("[end] --- 舆论结局挡掉失踪结局 ---")
	_use_scratch()
	_check("干净存档：失踪结局记得上", PlayersData.add_ending(END.MISSING)
			and PlayersData.has_ending(END.MISSING))
	PlayersData.add_ending(END.OPINION)
	_check("先失踪、后舆论：老记录留着（%s）" % str(PlayersData.endings()),
			PlayersData.has_ending(END.MISSING) and PlayersData.has_ending(END.OPINION))
	_use_scratch()
	PlayersData.add_ending(END.OPINION)
	_check("有舆论结局之后：add_ending 不记失踪（%s）" % str(PlayersData.endings()),
			not PlayersData.add_ending(END.MISSING) and not PlayersData.has_ending(END.MISSING))
	_check("别的结局照记（老板 / 自爆没被挡）", PlayersData.add_ending(END.BOSS)
			and PlayersData.add_ending(END.BOOM))
	# ---- 入口：B2 那台录音机的热区
	_use_scratch()
	var b2: Node = (load("res://floor_scene/b2.tscn") as PackedScene).instantiate()
	add_child(b2)
	await get_tree().process_frame
	await get_tree().process_frame
	_check("没舆论结局：录音机有热区、那行提示在", b2.get("_hot") != null
			and (b2.get("_hint") as Label).visible)
	b2.queue_free()
	await get_tree().process_frame
	PlayersData.add_ending(END.OPINION)
	b2 = (load("res://floor_scene/b2.tscn") as PackedScene).instantiate()
	add_child(b2)
	await get_tree().process_frame
	await get_tree().process_frame
	_check("有舆论结局：录音机没热区、那行提示也收了", b2.get("_hot") == null
			and not (b2.get("_hint") as Label).visible)
	_check("场景照样排得开（标题 / 回电梯都在，没被 _layout 的提前 return 卡住）",
			(b2.get("_title") as Label).visible and (b2.get("_back") as Button).size.x > 0.0)
	b2.queue_free()
	await get_tree().process_frame
	_use_scratch()
