extends Node2D
## 升职恭喜页两版的回归探针（headless）。
##
##     Godot --headless --path <项目> art/script/promo/_probe_promo.tscn
##
## 用户令 2026-09-10「如果第 5 夜完成后转正也使用特殊胜利画面」：
##   第 5 夜打完、实习生 -> 正式员工  => promotion.tscn，演「转正」那一版
##   自定义夜全 20、正式员工 -> 经理  => promotion.tscn，演「升经理」那一版
##   别的夜 / 已经转正过               => 普通通关屏 you_win_demo.tscn
## 走真的 `Global._go_win()`（天亮那一刻调的就是它），9 号位，跑完删掉。

const MAIN := "res://main.tscn"
const PROMO := "res://promotion.tscn"
const WIN := "res://you_win_demo.tscn"
const SCRATCH := 9

var _ok := 0
var _bad := 0


func _ready() -> void:
	if name != "runner":
		var r := Node2D.new()
		r.name = "runner"
		r.set_script(get_script())
		get_tree().root.add_child.call_deferred(r)
		get_tree().create_timer(90.0).timeout.connect(func() -> void:
			print("[promo] TIMEOUT")
			get_tree().quit(2))
		return
	_run()


func _exit_tree() -> void:
	if name == "runner":
		var p := PlayersData.slot_path(SCRATCH)
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(p))


func _check(what: String, cond: bool, extra := "") -> void:
	if cond:
		_ok += 1
		print("  ok   %-40s %s" % [what, extra])
	else:
		_bad += 1
		print("  错!  %-40s %s" % [what, extra])


## 摆一局、打通，返回落到哪一屏（和那一屏的根节点）
func _clear(night: int, rank: int, custom: bool, speed: float) -> Node:
	PlayersData.slot = SCRATCH
	PlayersData.data = PlayersData.DEFAULT.duplicate(true)
	PlayersData.data["night"] = night
	PlayersData.data["rank"] = rank
	PlayersData.save_data()
	for k: String in ["toy1_speed", "cats_speed", "wolf_speed", "mama_speed",
			"snack_speed", "father_speed"]:
		Global.set(k, speed)
	Global.custom_night = custom
	Global.start_night(night)
	get_tree().change_scene_to_file(MAIN)
	await get_tree().create_timer(0.6).timeout
	Global.running = false
	Global._go_win()
	await get_tree().create_timer(0.6).timeout
	return get_tree().current_scene


## 底图是那一版的办公室、而且真的画出来了（不是退回渐变底）
func _check_bg(c: Node, path: String, what: String) -> void:
	var tex := c.get("_bg_tex") as Texture2D
	_check("底图是 2F %s" % what, tex != null and tex.resource_path == path,
			tex.resource_path if tex != null else "<null，退回了渐变底>")
	_check("底图 2560x1600", tex != null and tex.get_size() == Vector2(2560, 1600),
			str(tex.get_size()) if tex != null else "")


func _all_shown(c: Node) -> bool:
	for nm in ["title", "sub", "rank", "pay", "hint"]:
		if (c.get_node(NodePath(nm)) as Label).visible_characters != -1:
			return false
	return true


func _kinds() -> Array[String]:
	var out: Array[String] = []
	for m: Dictionary in PlayersData.mail_list():
		out.append(String(m["kind"]))
	return out


func _run() -> void:
	print("[promo] 升职恭喜页：转正 / 升经理 / 普通通关")

	print("[promo] >>> 第 5 夜打完，实习生")
	var c := await _clear(5, PlayersData.Rank.INTERN, false, 0.0)
	_check("落到升职恭喜页", c != null and c.scene_file_path == PROMO,
			c.scene_file_path if c else "")
	if c != null and c.scene_file_path == PROMO:
		_check("演的是「转正」那一版", String(c.get("kind")) == "staff", String(c.get("kind")))
		_check("标题是转正那句", (c.get_node(^"title") as Label).text == tr("PROMO_STAFF_T"),
				(c.get_node(^"title") as Label).text)
		_check("头衔那行：实习生 -> 正式员工", (c.get_node(^"rank") as Label).text == tr("PROMO_STAFF_RANK"),
				(c.get_node(^"rank") as Label).text)
		var pay := (c.get_node(^"pay") as Label).text
		_check("钱那行写的是第 5 夜工资 %d" % PlayersData.wage_for(5),
				pay.contains(str(PlayersData.wage_for(5))) and not pay.contains(str(Global.EXAM_PAY)), pay)
		# ---- 2026-09-13：底图 + 打字机（用户令「渲染一个小员工办公室…使用打字特效恭喜」）
		await _check_bg(c, "res://2d/promotion/staff.png", "员工办公室")
		# 打字的时候点一下：当场打完、**不离开**
		var t_title := c.get_node(^"title") as Label
		_check("落地时字还没打全（打字机）", t_title.visible_characters >= 0
				and t_title.visible_characters < t_title.text.length(), "title 露 %d / %d" % [t_title.visible_characters,
				t_title.text.length()])
		c.call("_go_next")
		# 点的时候淡入可能还没走完（这一页落地 0.6 秒、淡入 0.7 秒），打完要等淡入收尾 —— 给 1.5 秒上限，
		# 但**不许按"打字自然打完"的节奏来**（那要三秒多），所以同时查用了多久
		var t_skip := Time.get_ticks_msec()
		while not bool(c.get("typed_done")) and Time.get_ticks_msec() - t_skip < 1500:
			await get_tree().process_frame
		_check("打字时点一下：当场打完（%.2f 秒，自然打完要三秒多）" % ((Time.get_ticks_msec() - t_skip) / 1000.0),
				bool(c.get("typed_done")) and _all_shown(c) and Time.get_ticks_msec() - t_skip < 1000)
		_check("打字时点一下：不离开（还在恭喜页）", not bool(c.get("_leaving"))
				and get_tree().current_scene == c)
	_check("口信读完清空了", String(Global.promo_kind) == "")
	_check("存档升成正式员工", PlayersData.rank() == PlayersData.Rank.STAFF)
	_check("邮箱：工资 + 转正通知", _kinds().has("wage") and _kinds().has(Global.MAIL_PROMO_STAFF),
			str(_kinds()))

	print("[promo] >>> 第 4 夜打完，实习生")
	c = await _clear(4, PlayersData.Rank.INTERN, false, 0.0)
	_check("普通通关屏", c != null and c.scene_file_path == WIN, c.scene_file_path if c else "")
	_check("还是实习生", PlayersData.rank() == PlayersData.Rank.INTERN)

	print("[promo] >>> 第 6 夜打完，已经是正式员工")
	c = await _clear(6, PlayersData.Rank.STAFF, false, 0.0)
	_check("普通通关屏（转正只有一次）", c != null and c.scene_file_path == WIN,
			c.scene_file_path if c else "")

	print("[promo] >>> 自定义夜全 20，正式员工（经理考核）")
	c = await _clear(1, PlayersData.Rank.STAFF, true, 20.0)
	_check("落到升职恭喜页", c != null and c.scene_file_path == PROMO,
			c.scene_file_path if c else "")
	if c != null and c.scene_file_path == PROMO:
		_check("演的是「升经理」那一版", String(c.get("kind")) == "manager", String(c.get("kind")))
		_check("标题是升职那句", (c.get_node(^"title") as Label).text == tr("PROMO_T"),
				(c.get_node(^"title") as Label).text)
		_check("钱那行写的是考核奖金 %d" % Global.EXAM_PAY,
				(c.get_node(^"pay") as Label).text.contains(str(Global.EXAM_PAY)))
		await _check_bg(c, "res://2d/promotion/manager.png", "经理办公室")
		# 不点：等它自己一行一行打完
		var t0 := Time.get_ticks_msec()
		while not bool(c.get("typed_done")) and Time.get_ticks_msec() - t0 < 15000:
			await get_tree().process_frame
		var want := 0
		for nm in ["title", "sub", "rank", "pay", "hint"]:
			want += (c.get_node(NodePath(nm)) as Label).text.replace(" ", "").length()
		_check("不点也会自己打完（%.1f 秒）" % ((Time.get_ticks_msec() - t0) / 1000.0),
				bool(c.get("typed_done")) and _all_shown(c))
		_check("每打一个字响一下（五行 %d 个字）" % want, int(c.get("clicks")) == want,
				"%d 下" % int(c.get("clicks")))
		# 打完之后再点才走
		await get_tree().create_timer(1.5).timeout          # 过了 ARM_SECS
		c.call("_go_next")
		_check("打完之后点一下：回主菜单", bool(c.get("_leaving")))
	_check("存档升成经理", PlayersData.rank() == PlayersData.Rank.MANAGER)

	print("[promo] === %d 通过 / %d 失败 ===" % [_ok, _bad])
	get_tree().quit(0 if _bad == 0 else 1)
