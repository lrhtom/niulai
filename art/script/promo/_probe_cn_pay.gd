extends Node2D
## 自定义夜报酬 / 考核奖金 / 作弊不给钱 的无人值守回归探针 —— headless。
##
##     Godot --headless --path <项目> art/script/promo/_probe_cn_pay.tscn
##
## 用户令 2026-09-10：
##   「作弊不给钱」
##   「当完成第一次经理考核后的自定义夜给钱的算法是 蛇是一个难度一块钱
##     其他一个难度给 2 块 然后乘以随机范围 1.0-1.5」「并且底薪是 50」
##
## 走的是真的通关那条路：进 main.tscn、直接调 `Global._go_win()`
## （天亮那一刻 Global._process 调的就是它），然后读 9 号位邮箱里多了什么。
## 每一格都从一份干净的存档起步，互不串。

const MAIN := "res://main.tscn"
const SCRATCH := 9
const SETTLE := 0.6
const TIMEOUT := 200.0
const SPEED_KEYS := ["toy1_speed", "cats_speed", "wolf_speed", "mama_speed",
		"snack_speed", "father_speed"]

var _ok := 0
var _bad := 0


func _ready() -> void:
	if name != "runner":
		var r := Node2D.new()
		r.name = "runner"
		r.set_script(get_script())
		get_tree().root.add_child.call_deferred(r)
		get_tree().create_timer(TIMEOUT).timeout.connect(func() -> void:
			print("[pay] TIMEOUT")
			get_tree().quit(2))
		return
	_wipe()
	PlayersData.slot = SCRATCH
	_run()


func _exit_tree() -> void:
	if name == "runner":
		_wipe()


func _wipe() -> void:
	var p := PlayersData.slot_path(SCRATCH)
	if FileAccess.file_exists(p):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(p))


func _check(what: String, cond: bool, extra := "") -> void:
	if cond:
		_ok += 1
		print("  ok   %-44s %s" % [what, extra])
	else:
		_bad += 1
		print("  错!  %-44s %s" % [what, extra])


func _wait(secs: float) -> void:
	await get_tree().create_timer(secs).timeout


# ---------------------------------------------------------------- 摆一局、打通、看信
## opts: speeds(float 或 Dictionary) / papa / rank / passed / cheat(键名) / time(秒)
func _night(opts: Dictionary) -> Array:
	PlayersData.data = PlayersData.DEFAULT.duplicate(true)
	PlayersData.data["rank"] = int(opts.get("rank", PlayersData.Rank.BOSS))
	PlayersData.data["papa"] = bool(opts.get("papa", false))
	PlayersData.data["exam_passed"] = bool(opts.get("passed", false))
	for m: Dictionary in opts.get("mails", []):
		PlayersData.mail_list().append(m)
	PlayersData.save_data()
	var sp: Variant = opts.get("speeds", 0.0)
	for k: String in SPEED_KEYS:
		Global.set(k, float((sp as Dictionary).get(k, 0.0)) if sp is Dictionary else float(sp))
	Global.custom_night = bool(opts.get("custom", true))
	Global.start_night(1)
	# start_night 会把速度留着（自定义夜不重设）、把 cheat 清零、时间法则归位
	if opts.has("cheat"):
		Global.cheat[String(opts["cheat"])] = true
	if opts.has("time"):
		Global.hour_seconds = float(opts["time"])
	get_tree().change_scene_to_file(MAIN)
	await _wait(SETTLE)
	var before := PlayersData.mail_list().size()
	Global.running = false
	Global._go_win()
	await _wait(0.3)
	var got: Array = PlayersData.mail_list().slice(before)
	return got


func _kinds(mails: Array) -> Array[String]:
	var out: Array[String] = []
	for m: Dictionary in mails:
		out.append(String(m["kind"]))
	return out


func _amount(mails: Array, kind: String) -> int:
	for m: Dictionary in mails:
		if String(m["kind"]) == kind:
			return int(m["amount"])
	return -1


# ============================================================================
func _run() -> void:
	print("[pay] 自定义夜报酬 / 考核奖金 / 作弊不给钱")
	var PAY: String = Global.CN_PAY_KIND

	# ---- 公式本身（纯函数）
	print("[pay] >>> 公式")
	PlayersData.data["papa"] = false
	for k: String in SPEED_KEYS:
		Global.set(k, 20.0)
	_check("全 20 没买牛来爸：难度钱 = 20 + 4x40 = 180", is_equal_approx(Global.custom_bonus(), 180.0),
			str(Global.custom_bonus()))
	_check("  x1.0 -> 230", Global.custom_pay(1.0) == 230, str(Global.custom_pay(1.0)))
	_check("  x1.5 -> 320", Global.custom_pay(1.5) == 320, str(Global.custom_pay(1.5)))
	PlayersData.data["papa"] = true
	_check("全 20 买了牛来爸：难度钱 = 220", is_equal_approx(Global.custom_bonus(), 220.0),
			str(Global.custom_bonus()))
	_check("  x1.5 -> 380", Global.custom_pay(1.5) == 380, str(Global.custom_pay(1.5)))
	for k: String in SPEED_KEYS:
		Global.set(k, 0.0)
	Global.snack_speed = 7.0
	Global.wolf_speed = 3.0
	_check("蛇 7 狼 3：难度钱 = 7x1 + 3x2 = 13", is_equal_approx(Global.custom_bonus(), 13.0),
			str(Global.custom_bonus()))
	for k: String in SPEED_KEYS:
		Global.set(k, 0.0)
	_check("全 0：只剩底薪 50", Global.custom_pay(1.5) == 50, str(Global.custom_pay(1.5)))

	# ---- 考过经理之后、没作弊：按公式发一封，金额在范围里
	print("[pay] >>> 考过之后的自定义夜")
	var sp := {"toy1_speed": 10.0, "cats_speed": 5.0, "wolf_speed": 5.0,
			"mama_speed": 2.0, "snack_speed": 8.0, "father_speed": 20.0}
	# 没买牛来爸：难度钱 = 8 + 2x(10+5+5+2) = 52 -> 50 + [52, 78]
	var lo := 50 + 52
	var hi := 50 + 78
	var amts: Array[int] = []
	for i in 6:
		var got := await _night({"speeds": sp, "passed": true})
		_check("第 %d 局：来了一封报酬信" % (i + 1), _kinds(got) == [PAY], str(_kinds(got)))
		amts.append(_amount(got, PAY))
	var in_range := true
	for a in amts:
		in_range = in_range and a >= lo and a <= hi
	_check("金额都在 50 + 52 x [1.0, 1.5] 里", in_range, "%s（应 %d..%d）" % [str(amts), lo, hi])
	var varied := false
	for a in amts:
		varied = varied or a != amts[0]
	_check("六局金额不全一样（真的有随机）", varied, str(amts))
	var got_p := await _night({"speeds": sp, "passed": true, "papa": true})
	var a_p := _amount(got_p, PAY)
	_check("买了牛来爸：他的 20 算进去（50 + 92 x [1, 1.5]）", a_p >= 142 and a_p <= 188, str(a_p))

	# ---- 作弊不给钱：三条特权 + 时间法则，各开一样
	print("[pay] >>> 作弊不给钱")
	for c: String in ["countless_power", "mind_with_toy", "auto_shift"]:
		var got_c := await _night({"speeds": sp, "passed": true, "cheat": c})
		_check("开着 %s：一分钱没有" % c, got_c.is_empty(), str(_kinds(got_c)))
	var got_t := await _night({"speeds": sp, "passed": true, "time": 5.0})
	_check("时间法则 5 秒：一分钱没有", got_t.is_empty(), str(_kinds(got_t)))
	var got_t60 := await _night({"speeds": sp, "passed": true, "time": 60.0})
	_check("时间法则拉回 60 秒：照常发", _kinds(got_t60) == [PAY], str(_kinds(got_t60)))

	# ---- 还没考过经理：自定义夜什么都不发
	print("[pay] >>> 还没考过")
	var got_n := await _night({"speeds": sp, "passed": false, "rank": PlayersData.Rank.STAFF})
	_check("正式员工、没考过、非全 20：什么都没有", got_n.is_empty(), str(_kinds(got_n)))

	# ---- 第一次考核：2000 一封 + 升职，不叠报酬；第二次：只有报酬
	print("[pay] >>> 考核")
	var got_e1 := await _night({"speeds": 20.0, "passed": false, "rank": PlayersData.Rank.STAFF})
	_check("第一次全 20：有 2000 那封", _amount(got_e1, "exam") == Global.EXAM_PAY, str(_kinds(got_e1)))
	_check("第一次全 20：没有叠一封报酬", not _kinds(got_e1).has(PAY), str(_kinds(got_e1)))
	_check("第一次全 20：升成经理", PlayersData.rank() == PlayersData.Rank.MANAGER, str(PlayersData.rank()))
	_check("第一次全 20：记下考过了", bool(PlayersData.get_v("exam_passed")))
	var got_e2 := await _night({"speeds": 20.0, "passed": true, "rank": PlayersData.Rank.MANAGER})
	_check("再打全 20：没有第二个 2000", _amount(got_e2, "exam") == -1, str(_kinds(got_e2)))
	var a2 := _amount(got_e2, PAY)
	_check("再打全 20：按公式发（230..320）", a2 >= 230 and a2 <= 320, str(a2))
	var got_ec := await _night({"speeds": 20.0, "passed": false, "rank": PlayersData.Rank.BOSS,
			"cheat": "auto_shift"})
	_check("代打着全 20：不给 2000", got_ec.is_empty(), str(_kinds(got_ec)))
	_check("代打着全 20：也不算考过", not PlayersData.exam_passed())

	# ---- 老存档补推：没有 exam_passed 这个键
	print("[pay] >>> 老存档")
	var got_o1 := await _night({"speeds": sp, "rank": PlayersData.Rank.MANAGER})
	_check("经理（老存档）算考过：照常发", _kinds(got_o1) == [PAY], str(_kinds(got_o1)))
	var old_exam := {"id": 999, "kind": "exam", "night": 1, "amount": 2000,
			"read": true, "claimed": true, "to": "x"}
	var got_o2 := await _night({"speeds": sp, "rank": PlayersData.Rank.BOSS, "mails": [old_exam]})
	_check("老板 + 旧考核信（老存档）算考过", _kinds(got_o2) == [PAY], str(_kinds(got_o2)))
	var got_o3 := await _night({"speeds": sp, "rank": PlayersData.Rank.BOSS})
	_check("老板、没有旧考核信：不算考过", got_o3.is_empty(), str(_kinds(got_o3)))

	# ---- 正片不受影响
	print("[pay] >>> 正片")
	var got_s := await _night({"speeds": 0.0, "custom": false, "passed": true})
	_check("正片通关：只有工资信，没有报酬信", _kinds(got_s) == ["wage"], str(_kinds(got_s)))

	print("[pay] === %d 通过 / %d 失败 ===" % [_ok, _bad])
	_wipe()
	get_tree().quit(0 if _bad == 0 else 1)
