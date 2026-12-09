extends Node

## 探针：**进存档那一下响 os_close.mp3**
##
##     python art/script/run_isolated.py res://art/script/promo/_probe_enter_sfx.tscn --headless
##
## 用户令 2026-09-11：「当玩家进入存档的时候 使用音频 os_close.mp3」。
##
## **只在单独的 user 目录里跑**（run_isolated.py 换了 APPDATA）：按「继续游戏」会
## `use_slot`（写 account.cfg）、还会真的进大厅 / 牢房。路径里没有 `/niulai_probe/`
## 这一段就拒绝跑 —— 那就是玩家的真存档目录。
##
## 走的是玩家那条路：`gate.tscn` -> 开账号页 -> 按卡片上那颗「继续游戏」
## （emit `pressed`，不直接调 `_on_account_picked`）。查：
##
##   · 开账号页、点卡片切选中 **都不响**（范围：只有「进存档」这一下）
##   · 按下去 Global 底下多**一个**一次性播放器，装的是 os_close.mp3，音量 = gate.ENTER_DB
##   · 同一帧连按两下只响一声
##   · 播放器挂在 Global 上、不在 gate 这棵树里 —— 换场景掐不掉它
##   · 真的换到了 start.tscn；那时候那一声要么还在，要么是自己放完的（按真实时间判）
##   · 蹲监狱的号也响，去的是牢房
##
## ## 探针不能是 current_scene
##
## `_fade_to()` 最后一句是 `change_scene_to_file()`，会把当前场景释放掉。
## 所以正事在挂到 root 底下的 `runner` 里做，gate 作为它的**子节点**实例化
## （同 _probe_os_sfx）。超时用真实时间盯：`--fixed-fps` 下 create_timer 走的是游戏时间。

const GUARD := "niulai_probe"
const GATE := "res://gate.tscn"
const WANT := "os_close.mp3"
## os_close.mp3 的长度（秒）。换完场景那一声没了的话，拿它判是放完了还是被掐了
const CLIP_LEN := 3.34
const TIMEOUT_MS := 120000

var _ok := 0
var _bad := 0
var _t0 := 0


func _ready() -> void:
	if name != "runner":
		var dir := OS.get_user_data_dir().replace("\\", "/")
		if not dir.contains("/" + GUARD + "/"):
			printerr("[enter] 拒绝跑：user 目录是 %s，不在 %s 里面。走 art/script/run_isolated.py" % [dir, GUARD])
			get_tree().quit(2)
			return
		var r := Node.new()
		r.name = "runner"
		r.set_script(get_script())
		get_tree().root.add_child.call_deferred(r)
		return
	_t0 = Time.get_ticks_msec()
	_run()


func _process(_d: float) -> void:
	if name == "runner" and Time.get_ticks_msec() - _t0 > TIMEOUT_MS:
		print("[enter] TIMEOUT")
		get_tree().quit(3)


func _check(label: String, cond: bool) -> void:
	if cond:
		_ok += 1
		print("[enter] 对    ", label)
	else:
		_bad += 1
		print("[enter] 错!   ", label)


func _run() -> void:
	_seed()

	# ================================================ 1. 普通号 -> 大厅
	var n0 := _oneshots().size()
	var gate := await _spawn_gate()
	var acc: Node = gate.get("_acc")
	_check("账号页开出来了", acc != null)
	if acc == null:
		_finish()
		return
	_check("开账号页不响（一次性播放器 %d -> %d）" % [n0, _oneshots().size()], _oneshots().size() == n0)
	# 点卡片 = 只切选中，不进游戏，也不该响
	acc.call("_on_card", 3)
	await get_tree().process_frame
	acc.call("_on_card", 1)
	await get_tree().process_frame
	_check("点卡片切选中不响（%d -> %d）" % [n0, _oneshots().size()], _oneshots().size() == n0)

	var pb := _play_btn(acc, 1)
	_check("1 号卡上找得到「继续游戏」", pb != null)
	if pb == null:
		_finish()
		return
	var before := _oneshots()
	var t_press := Time.get_ticks_msec()
	pb.emit_signal("pressed")
	pb.emit_signal("pressed")            # 同一帧第二下
	await get_tree().process_frame
	var fresh := _new_oneshots(before)
	_check("按「继续游戏」-> Global 底下多了一个一次性播放器（多了 %d 个，连按两下也只该 1 个）"
			% fresh.size(), fresh.size() == 1)
	var p: AudioStreamPlayer = fresh[0] if fresh.size() > 0 else null
	_expect(p, gate, "普通号")
	_check("在淡黑（_trans 可见）", bool((gate.get("_trans") as ColorRect).visible))

	var arrived := await _wait_scene("res://start.tscn")
	_check("换到了 start.tscn（现在是 %s）" % _cur(), arrived)
	var gone_s := (Time.get_ticks_msec() - t_press) / 1000.0
	if is_instance_valid(p):
		_check("换完场景那一声还在响（按下后 %.2f 秒）" % gone_s, p.is_inside_tree())
	else:
		# 没了只可能是自己放完了（finished -> queue_free）。按下到现在不到一整条的长度 = 被掐了
		_check("换完场景那一声没了，但已经过了 %.2f 秒 ≥ %.2f（是放完的，不是被掐的）"
				% [gone_s, CLIP_LEN], gone_s >= CLIP_LEN - 0.1)

	# ================================================ 2. 蹲监狱的号 -> 牢房
	gate.queue_free()
	await get_tree().process_frame
	gate = await _spawn_gate()
	acc = gate.get("_acc")
	var jb := _play_btn(acc, 2) if acc != null else null
	_check("2 号（服刑中）卡上找得到「继续游戏」", jb != null)
	if jb != null:
		before = _oneshots()
		jb.emit_signal("pressed")
		await get_tree().process_frame
		fresh = _new_oneshots(before)
		_check("服刑中的号按下去也响（多了 %d 个）" % fresh.size(), fresh.size() == 1)
		_expect(fresh[0] if fresh.size() > 0 else null, gate, "服刑中")
		var to_jail := await _wait_scene("res://ending/prison.tscn")
		_check("去的是牢房（现在是 %s）" % _cur(), to_jail)
	_finish()


## 单独目录里先清场，再摆两个号：1 号普通、2 号服刑中、3 号普通（给「点卡片」用）
func _seed() -> void:
	for i in range(1, PlayersData.SLOTS + 1):
		for f: String in PlayersData.slot_files(i):
			if FileAccess.file_exists(f):
				DirAccess.remove_absolute(ProjectSettings.globalize_path(f))
	PlayersData.create_slot(1, "Tom")
	PlayersData.set_v("night", 2)
	PlayersData.save_data()
	PlayersData.create_slot(2, "Jail")
	PlayersData.set_v("jailed", true)
	PlayersData.save_data()
	PlayersData.create_slot(3, "Ann")
	PlayersData.save_data()
	PlayersData.use_slot(1)


func _spawn_gate() -> Node:
	var g: Node = (load(GATE) as PackedScene).instantiate()
	add_child(g)
	for i in 6:
		await get_tree().process_frame
	g.call("_open_accounts")
	for i in 20:                          # 账号页淡入 0.22 秒 + 排版
		await get_tree().process_frame
	return g


func _play_btn(acc: Node, slot: int) -> Button:
	var cards: Array = acc.get("_cards")
	if slot < 1 or slot > cards.size():
		return null
	for c in (cards[slot - 1] as Node).get_children():
		if c is Button and String(c.get_meta(&"role", "")) == "play":
			return c
	return null


func _expect(p: AudioStreamPlayer, gate: Node, who: String) -> void:
	if p == null:
		_check("%s：没有播放器可查" % who, false)
		return
	var file := p.stream.resource_path.get_file() if p.stream != null else "没有流"
	_check("%s：放的是 %s（实际 %s）" % [who, WANT, file], file == WANT)
	var want_db: float = gate.get("ENTER_DB")
	_check("%s：音量 %.1f dB（应 %.1f）" % [who, p.volume_db, want_db], is_equal_approx(p.volume_db, want_db))
	_check("%s：播放器挂在 Global 上、不在 gate 那棵树里（换场景掐不掉）" % who,
			p.get_parent() == Global and not gate.is_ancestor_of(p))


## 等 current_scene 换成 path。最多等 10 秒游戏时间（淡黑只要 0.6 秒）
func _wait_scene(path: String) -> bool:
	for i in 600:
		if _cur() == path:
			return true
		await get_tree().process_frame
	return _cur() == path


func _cur() -> String:
	var s := get_tree().current_scene
	return s.scene_file_path if s != null else "（没有）"


## Global 底下所有播放器。**不按名字 "oneshot" 认**：`play_oneshot()` 每个都叫 oneshot，
## 上一声还没放完时再来一个，Godot 会把新来的整个改名成 `@AudioStreamPlayer@N`
## （不是在后面加数字）—— 按名字认就漏掉了第二声。只按「前后多出来哪几个」认。
func _oneshots() -> Array[AudioStreamPlayer]:
	var out: Array[AudioStreamPlayer] = []
	for c in Global.get_children():
		if c is AudioStreamPlayer:
			out.append(c)
	return out


func _new_oneshots(before: Array[AudioStreamPlayer]) -> Array[AudioStreamPlayer]:
	var out: Array[AudioStreamPlayer] = []
	for p in _oneshots():
		if not before.has(p):
			out.append(p)
	return out


func _finish() -> void:
	print("[enter] === %d 通过 / %d 失败 ===" % [_ok, _bad])
	get_tree().quit(0 if _bad == 0 else 1)
