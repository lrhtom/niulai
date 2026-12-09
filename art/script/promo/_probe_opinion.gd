extends Node

## 探针：舆论结局（`ending/opinion.tscn`，`code/ending/opinion_end.gd`）—— headless，**走 run_isolated**
## （进来那一刻记结局 = 写存档）
##
##     python art/script/run_isolated.py res://art/script/promo/_probe_opinion.tscn --headless --audio-driver Dummy
##
## 查什么（按用户令对）：
##   结局表   有舆论结局、演这一屏、演完回主菜单 gate（「不是start是start之前」）；boss 战赢了接的就是它
##   解锁     进来就记进存档（「打过boss后 解锁舆论结局」）
##   过程     过载 -> 炸（碎块真的飞了）-> 报纸转进来（跟塌交叉淡化）-> 落定摆正 -> 滚动名单 -> 感谢游玩 -> 退出
##   报纸     报头 / 大标题 / 副标题三块字 = 用户给的原话（中文），英文也有；字都在报纸那张图里
##   名单     跟 OS 那份**同一份数据**（code/credits_data.gd，用户令 2026-09-12）；每行都有 lrhtom，
##            美术 / 建模 / 动画 / 灯光四行多一个 claude opus 5（用户令）；「感谢游玩」停在正中，
##            正下方最后一句是致敬（用户令 2026-09-12）

const END := preload("res://code/endings.gd")
const FIGHT := preload("res://code/boss/boss_fight.gd")
const DATA := preload("res://code/credits_data.gd")
## 只用来查"两份名单是不是真的读同一份数据"，不读它的名单。
## **存路径不 preload**：`get_script_constant_map()` 是 Script 的实例方法，对 preload 出来的类常量调会在
## **解析期**报错 ——「Cannot call non-static function ... on the class directly」—— 探针脚本整个加载失败，
## 场景空转、不打一个字、也永远不 quit，只能等外面超时（2026-09-12 就这么挂了十几分钟）。运行时 `load()` 就行。
const ROLL_PATH := "res://code/os/credits_roll.gd"
const OPEND_PATH := "res://code/ending/opinion_end.gd"
const OPEND := preload("res://code/ending/opinion_end.gd")
## 致敬那句的原话（用户令 2026-09-12，逐字）
const TRIBUTE_ZH := "向全部给我们带来快乐的游戏作者 致敬"

const TIMEOUT := 180.0
var _ok := 0
var _bad := 0
var _ms0 := 0


func _ready() -> void:
	_ms0 = Time.get_ticks_msec()
	_run()


func _process(_dt: float) -> void:
	if Time.get_ticks_msec() - _ms0 > TIMEOUT * 1000.0:
		printerr("[opinion] 超时")
		get_tree().quit(2)


func _check(what: String, ok: bool, note := "") -> void:
	if ok:
		_ok += 1
		print("  ok   %s%s" % [what, ("  (" + note + ")") if not note.is_empty() else ""])
	else:
		_bad += 1
		print("  BAD  %s%s" % [what, ("  (" + note + ")") if not note.is_empty() else ""])


func _wait_phase(sc: Node, p: String, limit_ms := 60000) -> bool:
	var t0 := Time.get_ticks_msec()
	while String(sc.get("phase")) != p and not bool(sc.get("left")):
		if Time.get_ticks_msec() - t0 > limit_ms:
			return false
		await get_tree().process_frame
	return String(sc.get("phase")) == p or (p == "out" and bool(sc.get("left")))


func _run() -> void:
	print("[opinion] ---- 结局表")
	var e := {}
	for it: Dictionary in END.ALL:
		if String(it["id"]) == END.OPINION:
			e = it
	_check("结局表里有舆论结局、演这一屏、演完回主菜单 gate（不是 start）", not e.is_empty()
			and String(e["scene"]) == "res://ending/opinion.tscn" and String(e["back"]) == END.MENU_SCENE
			and END.MENU_SCENE == "res://gate.tscn" and ResourceLoader.exists(String(e["scene"])))
	_check("boss 战赢了接的就是它", FIGHT.WIN_SCENE == String(e.get("scene", "")))
	var zh_ok := true
	I18n.call("_set_locale_internal", "zh_CN", false)
	for k in ["END_OPINION", "END_OP_MAST", "END_OP_HEAD", "END_OP_SUB", "CR_THANKS", "CR_TRIBUTE"]:
		if tr(k) == k:
			zh_ok = false
	_check("报纸上的字是用户给的原话", tr("END_OP_HEAD") == "牛来首席AI训练师被指控人工智能伦理罪"
			and tr("END_OP_SUB") == "牛来有限公司陷入大范围与永久的舆论" and tr("CR_THANKS") == "感谢游玩"
			and tr("END_OPINION") == "舆论结局" and zh_ok)

	print("[opinion] ---- 两份名单是同一份数据（用户令 2026-09-12）")
	var cm_roll: Dictionary = (load(ROLL_PATH) as Script).get_script_constant_map()
	var cm_end: Dictionary = (load(OPEND_PATH) as Script).get_script_constant_map()
	_check("OS 那份和结局那份 preload 的是同一个数据文件",
			cm_roll.get("DATA") == DATA and cm_end.get("DATA") == DATA)
	# 两边都不许再留**自己的**一份名单 —— 上次就是结局那份自己多了一张 EXTRA 表、分头长歪的
	var own: PackedStringArray = []
	for nm in ["CREW", "NAME", "EXTRA"]:
		if cm_roll.has(nm):
			own.append("credits_roll." + nm)
		if cm_end.has(nm):
			own.append("opinion_end." + nm)
	_check("两边都没有自己私藏的名单表", own.is_empty(), ", ".join(own))
	_check("收尾那句统一成「感谢游玩」（原来 OS 那份是「感谢观看」）", tr(DATA.THANKS) == "感谢游玩")
	_check("最后一句致敬是用户原话", tr(DATA.TRIBUTE) == TRIBUTE_ZH, tr(DATA.TRIBUTE))
	I18n.call("_set_locale_internal", "en", false)
	_check("致敬那句有英文、不是 key 本身", tr(DATA.TRIBUTE) != DATA.TRIBUTE and not tr(DATA.TRIBUTE).is_empty(),
			tr(DATA.TRIBUTE))
	I18n.call("_set_locale_internal", "zh_CN", false)

	print("[opinion] ---- 演一遍（8 倍速，中文）")
	# 先把这条从（沙箱里的）存档抹掉，才测得出"进来就记上"
	var lst: Array = PlayersData.endings().duplicate()
	lst.erase(END.OPINION)
	PlayersData.data["endings"] = lst
	var had := bool(PlayersData.has_ending(END.OPINION))
	var sc: Node = (load("res://ending/opinion.tscn") as PackedScene).instantiate()
	sc.set("test_mode", true)
	sc.set("speed", 8.0)
	add_child(sc)
	await get_tree().process_frame
	_check("进来就解锁舆论结局（存档里记上了）", bool(PlayersData.has_ending(END.OPINION)), "之前 %s" % str(had))
	_check("先是过载", String(sc.get("phase")) == "overload")
	var ok_blast: bool = await _wait_phase(sc, "blast")
	await get_tree().create_timer(0.12).timeout
	var st: Dictionary = sc.call("state")
	_check("炸了、碎块真的在飞", ok_blast and int(st["moving"]) > 100, "%d 块在飞" % int(st["moving"]))
	var ok_news: bool = await _wait_phase(sc, "news")
	var world: Control = sc.get("_world")
	var news: Control = sc.get("_news")
	await get_tree().process_frame
	_check("报纸转着进来，跟塌的那层交叉淡化（两层同时半透明）", ok_news and news.modulate.a > 0.0 and news.modulate.a < 1.0
			and world.modulate.a > 0.0 and world.modulate.a < 1.0,
			"塌 %.2f / 报纸 %.2f" % [world.modulate.a, news.modulate.a])
	var ok_read: bool = await _wait_phase(sc, "read")
	await get_tree().create_timer(0.1).timeout
	st = sc.call("state")
	_check("落定、摆正（转角 0，点阵字不糊）", ok_read and is_zero_approx(float(st["rot"])))
	_check("报纸上三块字", String(st["mast"]) == tr("END_OP_MAST") and String(st["head"]) == tr("END_OP_HEAD")
			and String(st["sub"]) == tr("END_OP_SUB"))
	var paper: Control = sc.get("_paper")
	var inside := true
	var lbls: Dictionary = sc.get("_lbl")
	var rects: Dictionary = sc.get("_rect")
	var box_note := ""
	for k in lbls:
		var l: Label = lbls[k]
		var r: Rect2 = rects[k]
		var f := l.get_theme_font(&"font")
		var ms := f.get_multiline_string_size(l.text, HORIZONTAL_ALIGNMENT_CENTER, l.size.x, l.get_theme_font_size(&"font_size"))
		# 字的框必须**就是**留白那一块：框被撑高的话竖直居中会把字整体往下推（第一版副标题压在照片上）
		if ms.y > r.size.y + 1.0 or absf(l.size.y - r.size.y) > 1.0 or l.position.distance_to(r.position) > 1.0:
			inside = false
			box_note += "%s 框 %s 该是 %s；" % [k, str(Rect2(l.position, l.size)), str(r)]
	_check("三块字都装在报纸上留白的那三块里（换行之后也装得下、框没被撑大）", inside, box_note)
	# 切英文：字跟着换
	I18n.call("_set_locale_internal", "en", false)
	await get_tree().process_frame
	st = sc.call("state")
	var inside_en := true
	for k in lbls:
		var l: Label = lbls[k]
		var f := l.get_theme_font(&"font")
		var ms := f.get_multiline_string_size(l.text, HORIZONTAL_ALIGNMENT_CENTER, l.size.x, l.get_theme_font_size(&"font_size"))
		if ms.y > l.size.y + 1.0 or absf(l.size.y - (rects[k] as Rect2).size.y) > 1.0:
			inside_en = false
	_check("换英文：报纸上的字跟着换、也装得下", String(st["head"]) == tr("END_OP_HEAD") and not String(st["head"]).is_empty()
			and inside_en, String(st["head"]))
	I18n.call("_set_locale_internal", "zh_CN", false)
	await get_tree().process_frame
	var ok_roll: bool = await _wait_phase(sc, "roll")
	var roll: VBoxContainer = sc.get("_roll")
	var names := 0
	var extra := 0
	var rows: Array = sc.get("_roll_rows")
	for i in rows.size():
		var row: Array = rows[i]
		if not String(row[1]).is_empty():
			continue
		var txt := String((row[0] as Label).text)
		if txt.begins_with(DATA.NAME):
			names += 1
		# 上一行就是这一行的职位（_row_crew 里先塞职位再塞名字）
		var key := String((rows[i - 1] as Array)[1])
		if DATA.EXTRA.has(key) and txt == DATA.names_of(key):
			extra += 1
	_check("滚动名单开始了；跟 OS 那份同一份数据、每行都有 lrhtom", ok_roll and names == DATA.CREW.size(),
			"%d 行 lrhtom" % names)
	_check("美术 / 建模 / 动画 / 灯光四行多署一个 claude opus 5（用户令）", extra == 4, "%d 行" % extra)
	var ok_thx: bool = await _wait_phase(sc, "thanks")
	st = sc.call("state")
	var thx: Label = sc.get("_thanks")
	var cy := roll.position.y + thx.position.y + thx.size.y * 0.5
	_check("「感谢游玩」停在正中", ok_thx and String(st["thanks"]) == "感谢游玩" and absf(cy - float(ProjectSettings.get_setting("display/window/size/viewport_height", 1440)) * 0.5) < 2.0,
			"中线 %.1f" % cy)
	# ---- 致敬：「感谢游玩」正下方、是整份名单最后一行、停住的时候整句在画面里
	var trb: Label = sc.get("_tribute")
	await get_tree().process_frame
	var thx_bottom := roll.position.y + thx.position.y + thx.size.y
	var trb_top := roll.position.y + trb.position.y
	var trb_bottom := trb_top + trb.size.y
	_check("致敬那句是用户原话", String(st["tribute"]) == TRIBUTE_ZH, String(st["tribute"]))
	_check("在「感谢游玩」正下方（中间只隔一小段）", trb_top > thx_bottom and trb_top - thx_bottom < 120.0,
			"间隔 %.0f px" % (trb_top - thx_bottom))
	_check("是整份名单的最后一行", trb.get_index() == roll.get_child_count() - 1,
			"第 %d / 共 %d" % [trb.get_index() + 1, roll.get_child_count()])
	_check("停住的时候整句都在画面里（没掉出下沿）", trb_bottom <= 1600.0 and trb_top >= 0.0,
			"%.0f..%.0f" % [trb_top, trb_bottom])
	var tf := trb.get_theme_font(&"font")
	var tw := tf.get_string_size(trb.text, HORIZONTAL_ALIGNMENT_LEFT, -1, trb.get_theme_font_size(&"font_size")).x
	_check("中文那句一行排得下、没超出画面宽", tw <= 2560.0 - 80.0, "%.0f px" % tw)
	I18n.call("_set_locale_internal", "en", false)
	await get_tree().process_frame
	await get_tree().process_frame
	tf = trb.get_theme_font(&"font")
	tw = tf.get_string_size(trb.text, HORIZONTAL_ALIGNMENT_LEFT, -1, trb.get_theme_font_size(&"font_size")).x
	_check("换英文：致敬那句也排得下（52 个字符，限宽自动缩）", tw <= float(OPEND.TRIBUTE_MAX_W) + 1.0 and not trb.text.is_empty(),
			"%.0f px / 字号 %d / %s" % [tw, trb.get_theme_font_size(&"font_size"), trb.text])
	I18n.call("_set_locale_internal", "zh_CN", false)
	await get_tree().process_frame
	var ok_out: bool = await _wait_phase(sc, "out")
	st = sc.call("state")
	var want: PackedStringArray = ["overload", "blast", "news", "read", "roll", "thanks", "out"]
	_check("演完退出（test_mode 只记 left）；顺序 过载 -> 炸 -> 报纸 -> 落定 -> 名单 -> 感谢游玩 -> 退出",
			ok_out and bool(st["left"]) and (st["phases"] as PackedStringArray) == want, str(st["phases"]))
	sc.queue_free()
	await get_tree().process_frame

	print("[opinion] ==== %d ok / %d bad" % [_ok, _bad])
	get_tree().quit(0 if _bad == 0 else 1)
