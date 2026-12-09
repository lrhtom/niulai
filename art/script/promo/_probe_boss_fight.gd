extends Node

## 探针：agent 牛来 boss 战的规则（`code/boss/boss_fight.gd`）—— 全部 headless，不开窗
##
##     python art/script/run_isolated.py res://art/script/promo/_probe_boss_fight.tscn --headless --audio-driver Dummy
##
## 走 run_isolated 只是习惯（这一屏本来一个字节都不写盘）；切语言那段用 `_set_locale_internal(.., false)`
## 也不落盘。boss_fight 开 `test_mode`：输了赢了不换场景，只记 `result`。
##
## 查什么（按用户令一条一条对）：
##   世界   随机生成：每张 10~12 间、全连通、每间都到得了三个口子、出口屋是它那一列最低的；
##          同一个种子两次一样、换种子就变；120 张屋图都在；每张 16~20 间、横竖都跨 3 格以上；
##          5 点大图 50~55 间、全连通、出口 / 核心同一套规矩、屋图全在且不重样，重长一次换一张、人格图不动
##          （用户令 2026-09-11 深夜「改为5点之间每10秒变化50-55房间的地图 而不是全部合体」）
##   瞬移   你入侵到手的**留在原地**（用户令「如果是玩家控制 不会瞬移」）；瞬移只剩 agent 黑掉的墙（落点不是口子、不是原来那间）
##   墙     三个口子上的墙站满 hold_sec() 就被 agent 黑掉、瞬移进屋；最后一只自由的黑不掉
##   切换   整点不换；0 点 30..40 秒、每点两头少 2 -> 4 点 22..32，5 点固定 10 秒（用户令「切换场景和哪个点没关系」
##          「只是速度有关」「5点之间每10秒变化」）；换的那一下玩偶按同一间号搬家、你手里的全部脱手（墙不动）；
##          5 点换上大图（也算一次切换）；之后 10 秒到点大图整张重长、玩偶都搬进新图、照样脱手；6 点天亮算赢
##   坏机位 隔 [10,9,8,7,6,5][点] x rand(1,2) 秒坏一台；只坏活着的、好着的、不是核心那间；坏了一直坏（换人格也不好）；
##          修复当场好（用户令 2026-09-11「摄像头碰坏改为直接永久碰坏 … 修复是瞬间修复」）
##   hack   休眠（中立）的一按就到手（用户令「如果是中立 入侵不需要时间」）；agent 的 0.5 秒（「入侵时间0.5秒即可」）；
##          你的不能再 hack；
##          那一台中途坏了 / 切到别的机位都照样到手，放下监控才断（用户令「入侵的时候切换监控也可以继续入侵」）
##   云雀   平时只看得到你派出去的；放一发记下那一刻六只的位置、亮 2.6 秒；**冷却一共 1 秒**（用户令）
##   走路   你手下的 0.5 秒一间（用户令「玩具指挥移动时间改为0.5秒」，原来 1 秒）；agent 的不受影响
##   进攻   走最短路到核心、只有打的时候钟才走（血量 = 钟；用户令「只要不打boss 时间就不会动」）、打满 10 秒必被策反
##   保护   最后一只非 agent 的永远转不了（进攻打满不转、agent 自己也挑不到）
##   堵口子 派去的到了变中立 + BLOCK；中立永远不动
##   门     走门的：门关着敲 3 秒退走；门开着 4 秒进屋 = 输，输的口信写进 boss_fail.last
##   走廊   走走廊的：关门没用；有中立墙才挡得住
##   电     两扇门都关 60 秒掉 50；掉光 = 断电 + 门全开；举着监控不耗电（用户令，只这一屏）；电 / 用电在平板里
##   代码控制 每 10 秒一波，0..5 点 25/28/32/35/38/40% 的屋，必带核心那间；提前 3 秒红；屋里你的 + 休眠的全策反；
##          三个口子每一波必定一起感染（墙黑掉、瞬移进屋）；预警中换图红的跟着搬（用户令 2026-09-11 夜）
##   血量   翻倍 = 一个钟头 120 秒（用户令「boss的hp提升一倍」）
##   屏蔽   数码屏蔽隔 0 点 20..30 秒、每点两头少 2、5 点 10..20；封上断 hack、封着不计时；
##          空格 0..5 点 1/1/2/3/4/5 下解开（按住连发不算）；封着整屏吃鼠标；门键不拿键盘焦点（用户令 2026-09-11）
##   文案   BOSS_* 全部键中英都有
##   失败屏 一行一行打出来、玩家名在第一行、大字闪、闪够 4 秒自己走（不用点，用户令）

const W := preload("res://code/boss/boss_world.gd")
const FIGHT := preload("res://code/boss/boss_fight.gd")
const FAIL := preload("res://code/boss/boss_fail.gd")

const TIMEOUT := 150.0
var _ok := 0
var _bad := 0
var _ms0 := 0
var _done := false


func _ready() -> void:
	_ms0 = Time.get_ticks_msec()
	_run()


func _process(_dt: float) -> void:
	if not _done and Time.get_ticks_msec() - _ms0 > TIMEOUT * 1000.0:
		printerr("[boss] 超时")
		get_tree().quit(2)


func _check(what: String, ok: bool, note := "") -> void:
	if ok:
		_ok += 1
		print("  ok   %s%s" % [what, ("  (" + note + ")") if not note.is_empty() else ""])
	else:
		_bad += 1
		print("  BAD  %s%s" % [what, ("  (" + note + ")") if not note.is_empty() else ""])


## 一份新的 boss 战（test_mode，不建界面）。地图种子 = rng 种子，定死，跑几次都一样。
func _mk(seed_v := 1234) -> Node:
	var f := FIGHT.new()
	f.set("test_mode", true)
	f.set("world_seed", seed_v)
	add_child(f)
	(f.get("rng") as RandomNumberGenerator).seed = seed_v
	# 数码屏蔽 / 换图各有一段专门查；别的段落里别让它们半路发作（封上、或者换图把你手里的玩偶弄脱手）
	f.set("shield_t", 1e9)
	f.set("switch_t", 1e9)
	f.set("infect_t", 1e9)
	return f


func _pin_all(f: Node) -> void:
	for i in 6:
		_toy(f, i)["side"] = 2
		_toy(f, i)["task"] = 0
	f.set("infect_t", 1e9)


## 按真实时间等（headless 一帧可能只有几毫秒，场景里的补间按帧时间走）
func _real_wait(sec: float) -> void:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < int(sec * 1000.0):
		await get_tree().process_frame


## 往主视口塞一个键（走 _input -> 界面 -> unhandled 那条路，跟真按一样；headless 下 Input.parse_input_event 不一定派得到）
func _key(code: Key, down: bool, echo := false) -> void:
	var e := InputEventKey.new()
	e.keycode = code
	e.physical_keycode = code
	e.pressed = down
	e.echo = echo
	get_tree().root.push_input(e)
	await get_tree().process_frame


func _sim(f: Node, secs: float, step := 0.1) -> void:
	var t := 0.0
	while t < secs - 0.0001:
		f.call("_sim", step)
		t += step


func _toy(f: Node, i: int) -> Dictionary:
	return (f.get("toys") as Array)[i]


func _to_hour(f: Node, h: int) -> void:
	while int(f.get("hour")) < h and not bool(f.get("over")):
		# 钟自己不走了（用户令「只要不打boss 时间就不会动」），直接把这一小时拨满
		f.set("hour_t", float(f.get("hour_sec")))
		f.call("_sim", 0.01)


## 在第 s 张图里，离 `to` 最远的一间（走过去步数最多）
func _far_room(s: int, to: int) -> int:
	var best := W.nid(s, 0)
	var bl := -1
	for i in W.room_count(s):
		var n := W.nid(s, i)
		var l := W.path(n, to, false, s).size()
		if l > bl:
			bl = l
			best = n
	return best


func _run() -> void:
	print("[boss] ---- 世界")
	W.generate(1234)
	var total := 0
	for s in W.SHARDS:
		var n := W.room_count(s)
		total += n
		var all_ok := true
		for i in n:
			for ap in W.APPROACHES:
				if W.path(W.nid(s, i), ap, false, s).is_empty():
					all_ok = false
		var ex := [W.exit_room(s, W.AP_L), W.exit_room(s, W.AP_R), W.exit_room(s, W.AP_M)]
		var distinct_ex: bool = ex[0] != ex[1] and ex[1] != ex[2] and ex[0] != ex[2]
		var lowest := true
		for e in ex:
			var pe := W.room_pos(int(e))
			for i in n:
				var q := W.room_pos(W.nid(s, i))
				if q.x == pe.x and q.y > pe.y:
					lowest = false
		var core_ok := not ex.has(W.boss_home(s))
		var span := Vector2i.ZERO
		var lo_c := Vector2i(99, 99)
		var hi_c := Vector2i(-1, -1)
		for i in n:
			var q := W.room_pos(W.nid(s, i))
			lo_c = Vector2i(mini(lo_c.x, q.x), mini(lo_c.y, q.y))
			hi_c = Vector2i(maxi(hi_c.x, q.x), maxi(hi_c.y, q.y))
		span = hi_c - lo_c + Vector2i.ONE
		_check("人格 %d：%d 间（16..20）、横竖跨 %dx%d（都 >= 3）、每间都到得了三个口子、三个出口不同且各是那一列最低、核心不在出口"
				% [s + 1, n, span.x, span.y],
				n >= 16 and n <= 20 and span.x >= 3 and span.y >= 3 and all_ok and distinct_ex and lowest and core_ok)
	# ---- 5 点那张大图（替掉了原来的六张合体）
	var big := W.active_rooms(true, 0)
	var big_n := W.room_count(W.BIG)
	_check("5 点活着的只有大图那 %d 间（50..55），不是六张合体（%d 间）" % [big.size(), total],
			big.size() == big_n and big_n >= W.BIG_MIN and big_n <= W.BIG_MAX and W.shard_of(big[0]) == W.BIG)
	var b_reach := 0
	for n in big:
		var ok_all := true
		for ap in W.APPROACHES:
			if W.path(n, ap, true, 0).is_empty():
				ok_all = false
		if ok_all:
			b_reach += 1
	var bex := [W.exit_room(W.BIG, W.AP_L), W.exit_room(W.BIG, W.AP_R), W.exit_room(W.BIG, W.AP_M)]
	_check("大图每间都到得了三个口子、三个出口不同、核心不在出口（%d/%d）" % [b_reach, big_n],
			b_reach == big_n and bex[0] != bex[1] and bex[1] != bex[2] and bex[0] != bex[2]
			and not bex.has(W.boss_home(W.BIG)))
	var b_imgs := {}
	var b_missing := []
	for n in big:
		var ip := W.room_img(n)
		b_imgs[ip] = true
		if not ResourceLoader.exists(ip):
			b_missing.append(ip)
	_check("大图每间一张屋图、全在、不重样（%d 张）" % b_imgs.size(), b_missing.is_empty() and b_imgs.size() == big_n,
			str(b_missing))
	_check("大图印的房间名只有间号（不带人格号）", W.room_label(big[0]) == "1" and W.room_label(big[big_n - 1]) == str(big_n))
	var b_pos := {}
	for n in big:
		var q := W.room_pos(n)
		b_pos[q] = true
		if q.x < 0 or q.y < 0 or q.x >= W.BIG_GRID or q.y >= W.BIG_GRID:
			b_pos[Vector2i(-99, -99)] = true
	_check("大图摆在 8x8 里、一格一间不重叠", b_pos.size() == big_n and not b_pos.has(Vector2i(-99, -99)))
	var persona_sig := str(W.maps.slice(0, W.SHARDS))
	var big_sig := str(W.maps[W.BIG])
	var gid := W.gen_id
	var big_rng := RandomNumberGenerator.new()
	big_rng.seed = 77
	W.regen_big(big_rng)
	_check("大图重长一次：换了一张、gen_id 变了、六张人格图一点没动", str(W.maps[W.BIG]) != big_sig
			and W.gen_id == gid + 1 and str(W.maps.slice(0, W.SHARDS)) == persona_sig)
	var b_sizes := {}
	for k in 60:
		W.regen_big(big_rng)
		b_sizes[W.room_count(W.BIG)] = true
	_check("重长 60 次：50..55 间都出现过", b_sizes.has(50) and b_sizes.has(55) and b_sizes.size() == 6, str(b_sizes.keys()))
	W.generate(1234)
	var sig_a := str(W.maps)
	W.generate(1234)
	var sig_b := str(W.maps)
	W.generate(99)
	var sig_c := str(W.maps)
	_check("同一个种子两次生成一样、换个种子就变", sig_a == sig_b and sig_a != sig_c)
	var sizes := {}
	for sd in 40:
		W.generate(5000 + sd)
		for s in W.SHARDS:
			sizes[W.room_count(s)] = true
	_check("40 局 x 6 张：16..20 间都出现过", sizes.has(16) and sizes.has(17) and sizes.has(18) and sizes.has(19)
			and sizes.has(20), str(sizes.keys()))
	var missing := []
	for k in W.SHARDS:
		for i in W.ROOMS_MAX:
			var pth := W.ROOM_IMG % [k + 1, i + 1]
			if not ResourceLoader.exists(pth):
				missing.append(pth)
	_check("120 张屋图都在（一间一张）", missing.is_empty(), str(missing))
	_check("6 只玩偶：3 走门 3 走走廊", W.TOYS.size() == 6
			and W.TOYS.filter(func(d): return int(d["kind"]) == W.Kind.DOOR).size() == 3)

	print("[boss] ---- 开局 / 整点 / 融合 / 天亮")
	var f := _mk()
	var st: Dictionary = f.call("state")
	_check("开局 00:00、人格 1、agent 核心在它的老家", int(st["hour"]) == 0 and int(st["shard"]) == 0
			and int(st["boss_room"]) == W.boss_home(0))
	_check("boss 血量翻倍：一个钟头 120 秒（6 个钟头 = 12 分钟）", is_equal_approx(float(f.get("hour_sec")), 120.0),
			"%.0f 秒" % float(f.get("hour_sec")))
	var n_boss := 0
	var n_neu := 0
	var in_shard0 := true
	for i in 6:
		var t := _toy(f, i)
		if int(t["side"]) == 0:
			n_boss += 1
		elif int(t["side"]) == 2:
			n_neu += 1
		if W.shard_of(int(t["node"])) != 0:
			in_shard0 = false
	_check("开局 3 只归 agent、3 只休眠，都在人格 1 的屋里", n_boss == 3 and n_neu == 3 and in_shard0)
	var spots := {}
	var bad_spot := false
	var avoid := [W.exit_room(0, W.AP_L), W.exit_room(0, W.AP_R), W.exit_room(0, W.AP_M), W.boss_home(0)]
	for i in 6:
		var n := int(_toy(f, i)["node"])
		spots[n] = true
		if avoid.has(n):
			bad_spot = true
	_check("开局六只各站一间、没有一只在出口屋或核心那间", spots.size() == 6 and not bad_spot)
	var bt0 := float(f.get("break_t"))
	_check("开局没有坏的机位，第一台在 10..20 秒后坏", (f.get("broken") as Dictionary).is_empty()
			and bt0 >= 10.0 and bt0 <= 20.0, "%.1f 秒" % bt0)
	# 把三只 agent 的先钉住，免得它们在 0 点就摸到门口把这一段打断
	for i in 3:
		var t := _toy(f, i)
		t["side"] = 2
		t["task"] = 0
	_to_hour(f, 1)
	st = f.call("state")
	_check("整点不换图（01:00 还是人格 1）", int(st["hour"]) == 1 and int(st["shard"]) == 0)
	# 到点就换：你手里的一只正在进攻、一只中立墙堵着走廊
	var mine_t := _toy(f, 3)
	mine_t["side"] = 1
	mine_t["task"] = 4
	mine_t["path"] = [W.boss_home(0)] as Array[int]
	var wall_m := _toy(f, 5)
	wall_m["node"] = W.AP_M
	wall_m["side"] = 2
	wall_m["task"] = 7
	var idx_before := {}
	for i in 6:
		var n := int(_toy(f, i)["node"])
		if W.is_room(n):
			idx_before[i] = W.idx_of(n)
	f.set("switch_t", 0.01)
	f.call("_sim", 0.02)
	st = f.call("state")
	var sh1 := int(st["shard"])
	_check("到点就换图（换成别的人格）", sh1 != 0, "-> 人格 %d" % (sh1 + 1))
	var moved_same := true
	for i in idx_before:
		var n := int(_toy(f, i)["node"])
		if W.shard_of(n) != sh1 or W.idx_of(n) != int(idx_before[i]) % W.room_count(sh1):
			moved_same = false
	_check("玩偶按同一间号搬进新图（新图小就绕回来）", moved_same)
	_check("核心搬到新图的老家", int(st["boss_room"]) == W.boss_home(sh1))
	_check("切换那一下你手里的玩偶脱手（变回休眠、路清空）", int(mine_t["side"]) == 2 and int(mine_t["task"]) == 0
			and (mine_t["path"] as Array).is_empty())
	_check("堵口子的墙不受影响", int(wall_m["node"]) == W.AP_M and int(wall_m["side"]) == 2 and int(wall_m["task"]) == 7)
	var sw1 := float(f.get("switch_t"))
	_check("下一次按现在的钟点重摇（1 点 28..38 秒）", sw1 >= 28.0 and sw1 <= 38.0, "%.1f 秒" % sw1)
	var sw_in := true
	var sw_spread := true
	var sw_note := ""
	var h_now := int(f.get("hour"))
	for h in 6:
		f.set("hour", h)
		var want_s := Vector2(30.0 - 2.0 * h, 40.0 - 2.0 * h) if h < 5 else Vector2(10.0, 10.0)
		if not (f.call("switch_range") as Vector2).is_equal_approx(want_s):
			sw_in = false
		var lo := 1e9
		var hi := -1e9
		for k in 400:
			var v := float(f.call("_switch_every"))
			lo = minf(lo, v)
			hi = maxf(hi, v)
		if lo < want_s.x - 1e-4 or hi > want_s.y + 1e-4:
			sw_in = false
		if lo > want_s.x + 1.0 or hi < want_s.y - 1.0:
			sw_spread = false
		sw_note += "%d点 %.1f..%.1f " % [h, lo, hi]
	f.set("hour", h_now)
	_check("间隔只看钟点快慢：0 点 30..40、每点两头各少 2 秒、4 点 22..32、5 点固定 10 秒（每点摇 400 次）", sw_in and sw_spread, sw_note)
	mine_t["side"] = 1
	mine_t["task"] = 0
	_to_hour(f, 5)
	st = f.call("state")
	var act5: Array = f.call("active_rooms")
	_check("05:00 换上大图：活着的是 %d 间（50..55）、全在大图上，不是六张合体" % act5.size(), bool(st["fused"])
			and act5.size() >= W.BIG_MIN and act5.size() <= W.BIG_MAX and W.shard_of(int(act5[0])) == W.BIG)
	var sw5 := float(f.get("switch_t"))
	# 5 点那一下发生在这一跳的开头（_clock），同一跳后面 _switch_tick 已经扣掉了这一跳的 dt，所以是 10 减一点点
	_check("换上大图那一下也算切换：你手里的脱手、下一次 10 秒（%.2f）" % sw5,
			int(mine_t["side"]) == 2 and sw5 > 9.5 and sw5 <= 10.0)
	var toys_in := true
	for t in (f.get("toys") as Array):
		var tn := int(t["node"])
		if not (W.is_approach(tn) or act5.has(tn)):
			toys_in = false
	_check("六只都搬进了大图（或站在口子上）", toys_in)
	_check("核心在大图上（%d）" % int(st["boss_room"]), act5.has(int(st["boss_room"])))
	var gid5 := W.gen_id
	var big5 := str(W.maps[W.BIG])
	mine_t["side"] = 1
	mine_t["task"] = 0
	(f.get("broken") as Dictionary)[int(act5[0])] = true
	f.set("switch_t", 0.01)
	f.call("_sim", 0.02)
	var act6: Array = f.call("active_rooms")
	var toys_in2 := true
	for t in (f.get("toys") as Array):
		var tn := int(t["node"])
		if not (W.is_approach(tn) or act6.has(tn)):
			toys_in2 = false
	_check("10 秒到点：大图整张重长（gen_id %d -> %d）、你手里的照样脱手、下一次还是 10 秒" % [gid5, W.gen_id],
			W.gen_id == gid5 + 1 and str(W.maps[W.BIG]) != big5 and int(mine_t["side"]) == 2
			and is_equal_approx(float(f.get("switch_t")), 10.0))
	_check("重长之后六只都在新图里（或口子上）、核心在新图、上一张的坏机位没带过来",
			toys_in2 and act6.has(int((f.call("state"))["boss_room"])) and not bool(f.call("is_broken", int(act5[0]))))
	_to_hour(f, 6)
	st = f.call("state")
	_check("06:00 agent 被抑制住 = 赢、血量归零", bool(st["over"]) and String(st["kind"]) == "dawn"
			and is_zero_approx(float(st["hp"])))
	f.queue_free()

	print("[boss] ---- 摄像头坏 / 修复")
	f = _mk(7)
	var brk_rng := true
	var brk_note := ""
	for h in 6:
		f.set("hour", h)
		var base := [10.0, 9.0, 8.0, 7.0, 6.0, 5.0][h] as float
		var lo := 1e9
		var hi := -1e9
		for k in 400:
			var v := float(f.call("_break_every"))
			lo = minf(lo, v)
			hi = maxf(hi, v)
		if not is_equal_approx(float(f.call("break_base")), base) or lo < base - 1e-4 or hi > base * 2.0 + 1e-4 \
				or lo > base + 0.5 or hi < base * 2.0 - 0.5:
			brk_rng = false
		brk_note += "%d点 %.1f..%.1f " % [h, lo, hi]
	_check("隔多久：0..5 点 10/9/8/7/6/5 秒 x rand(1,2)（每点摇 400 次，落在区间里、铺满）", brk_rng, brk_note)
	f.set("hour", 0)
	var br0 := int(f.get("boss_room"))
	var act0: Array = f.call("active_rooms")
	var brk_bad := false
	var got := []
	for k in act0.size() + 3:
		var n := int(f.call("_break_one"))
		if n >= 0:
			if got.has(n) or n == br0 or not act0.has(n):
				brk_bad = true
			got.append(n)
	_check("一台一台坏：只坏活着的、好着的、不是核心那间，坏光了就不坏", not brk_bad and got.size() == act0.size() - 1,
			"%d/%d 台" % [got.size(), act0.size()])
	var keep := int(got[0])
	f.call("switch_persona", 2)
	f.call("switch_persona", 0)
	_check("坏了一直坏着（换人格再换回来还是坏的）", bool(f.call("is_broken", keep)))
	f.call("repair", keep)
	_check("修复当场就好", not bool(f.call("is_broken", keep)))
	(f.get("broken") as Dictionary).clear()
	f.set("break_t", 0.05)
	_sim(f, 0.1)
	var bt1 := float(f.get("break_t"))
	_check("到点坏一台，下一次按现在的钟点重摇", (f.get("broken") as Dictionary).size() == 1 and bt1 >= 9.8 and bt1 <= 20.0,
			"%.1f 秒" % bt1)
	f.queue_free()

	print("[boss] ---- hack")
	f = _mk(3)
	(f.get("broken") as Dictionary).clear()
	f.set("break_t", 1e9)
	f.set("infect_t", 1e9)
	for i in 3:
		_toy(f, i)["side"] = 2
		_toy(f, i)["task"] = 0
	_check("休眠的能 hack", bool(f.call("can_hack", 3)))
	var dn := int(_toy(f, 3)["node"])
	f.call("hack_start", 3)
	_check("休眠（中立）的入侵不要时间：一按就到手、不瞬移", int(_toy(f, 3)["side"]) == 1 and int(f.get("hacking")) == -1
			and int(_toy(f, 3)["node"]) == dn)
	# agent 的：0.5 秒（钉在屋里别让它走）
	var ag_t := _toy(f, 4)
	ag_t["side"] = 0
	ag_t["task"] = 3
	ag_t["stun"] = 1e9
	f.call("hack_start", 4)
	_sim(f, 0.3)
	_check("agent 的：hack 0.3 秒还没到手", int(ag_t["side"]) == 0 and float(f.call("hack_progress")) > 0.5)
	var before_hack := int(ag_t["node"])
	(f.get("broken") as Dictionary)[before_hack] = true
	_sim(f, 0.3)
	_check("hack 0.5 秒 -> 归你（中途那一台坏了也不断）", int(ag_t["side"]) == 1)
	(f.get("broken") as Dictionary).clear()
	var after_hack := int(ag_t["node"])
	_check("到手不瞬移：还在原来那间", after_hack == before_hack, "%s -> %s" % [W.room_label(before_hack), W.room_label(after_hack)])
	_check("你的不能再 hack", not bool(f.call("can_hack", 3)) and not bool(f.call("can_hack", 4)))
	# 核心那间抢不到（用户令 2026-09-11「设定玩家无法在boss所在地控制玩偶」）：
	# 起头不给起（can_hack 假），**正在算的那一下核心跳到它头上也当场掐掉**
	var core_t := _toy(f, 5)
	core_t["side"] = 0
	core_t["task"] = 3
	core_t["stun"] = 1e9
	core_t["node"] = int(f.get("boss_room"))
	_check("核心那间里的：can_hack 假、hack_start 不起头", not bool(f.call("can_hack", 5))
			and not (func() -> bool:
				f.call("hack_start", 5)
				return int(f.get("hacking")) == 5).call())
	var away := W.nid(0, 0)
	for i in W.room_count(0):
		if W.nid(0, i) != int(f.get("boss_room")):
			away = W.nid(0, i)
			break
	core_t["node"] = away
	f.call("hack_start", 5)
	_sim(f, 0.2)
	var hacking_ok := int(f.get("hacking")) == 5
	f.set("boss_room", away)                 # 核心跳到它头上
	_sim(f, 0.1)
	_check("正在算的时候核心跳到它那间：当场断（还是 agent 的）", hacking_ok
			and int(f.get("hacking")) == -1 and int(core_t["side"]) == 0)
	f.set("boss_room", W.boss_home(0))
	core_t["side"] = 2
	core_t["task"] = 0
	var stay_bad := 0
	for k in 30:
		var tw := _toy(f, 5)
		tw["side"] = 0                    # agent 的：走 0.5 秒那条路
		tw["task"] = 3
		tw["stun"] = 1e9
		# 核心那间抢不到（用户令 2026-09-11「设定玩家无法在boss所在地控制玩偶」），这一段测的是别的，绕开它
		var rn := W.nid(0, k % W.room_count(0))
		if rn == int(f.get("boss_room")):
			rn = W.nid(0, (k + 1) % W.room_count(0))
		tw["node"] = rn
		var from_w := int(tw["node"])
		f.call("hack_start", 5)
		_sim(f, 0.6)
		if int(tw["side"]) != 1 or int(tw["node"]) != from_w:
			stay_bad += 1
	_check("30 次入侵：每次都到手、都留在原地", stay_bad == 0, "%d 次不对" % stay_bad)
	var warp_bad := 0
	for k in 60:
		var from_w := W.nid(0, k % W.room_count(0))
		var to_w := int(f.call("_warp_target", from_w))
		if not W.is_room(to_w) or W.is_approach(to_w) or to_w == from_w:
			warp_bad += 1
	_check("墙被黑掉瞬移的落点：60 次都是别的屋，从不落在口子上", warp_bad == 0, "%d 次不对" % warp_bad)

	print("[boss] ---- 进攻 -> 剩余时间掉 -> 必被策反")
	# 进攻会让钟走得快（血量 = 钟）：这一段要打十几秒，一小时拉长，免得打着打着跨整点换人格、进攻被刷掉
	f.set("hour_sec", 1000.0)
	f.set("hour_t", 0.0)
	var toy3 := _toy(f, 3)
	toy3["node"] = _far_room(0, int((f.call("state"))["boss_room"]))
	f.call("cmd_attack", 3)
	var p: Array = toy3["path"]
	_check("进攻走最短路，终点是核心那间", not p.is_empty() and int(p[p.size() - 1]) == int((f.call("state"))["boss_room"]),
			"%s" % [p])
	# 0.5 秒一间：0.4 秒还在原地、0.6 秒走了一步、(步数 x 0.5 + 0.1) 秒到
	var from_n := int(toy3["node"])
	var step1 := int(p[0])
	var steps := p.size()
	_sim(f, 0.4)
	_check("你的玩偶 0.4 秒还在原地", int(toy3["node"]) == from_n)
	_sim(f, 0.2)
	_check("0.5 秒走完第一间", int(toy3["node"]) == step1, "%d" % int(toy3["node"]))
	_sim(f, float(steps - 1) * 0.5)
	_check("%d 步的路 %.1f 秒到核心" % [steps, steps * 0.5], int(toy3["node"]) == int((f.call("state"))["boss_room"]))
	var hp0 := float(f.call("hp_frac"))
	var got_there := false
	for k in 400:
		f.call("_sim", 0.1)
		if int(toy3["node"]) == int((f.call("state"))["boss_room"]) and bool(toy3["attacking"]):
			got_there = true
			break
	_check("走到了、在打", got_there)
	var clk0 := float(f.get("hour")) * float(f.get("hour_sec")) + float(f.get("hour_t"))
	_sim(f, 3.0)
	var clk1 := float(f.get("hour")) * float(f.get("hour_sec")) + float(f.get("hour_t"))
	var want := 3.0 * FIGHT.ATTACK_TIME
	_check("一只在打：钟 3 秒走了 %.0f 秒（血量 = 钟；钟只在打的时候走）" % want,
			absf((clk1 - clk0) - want) < 0.5 and float(f.call("hp_frac")) < hp0,
			"走了 %.1f 秒  血量 %.3f -> %.3f" % [clk1 - clk0, hp0, float(f.call("hp_frac"))])
	_sim(f, 8.0)
	_check("打满 10 秒被策反（场上还有别的自由玩偶）", int(toy3["side"]) == 0 and int(toy3["task"]) == 1)
	f.queue_free()

	print("[boss] ---- agent 的玩偶走路不受影响")
	f = _mk(21)
	f.set("break_t", 1e9)
	f.set("infect_t", 1e9)
	var ag := _toy(f, 1)                     # 豹拉，开局归 agent；把开局那 12 秒蒙劲去掉
	ag["task"] = 1
	ag["stun"] = 0.0
	var ag_n0 := int(ag["node"])
	_sim(f, 2.0)
	_check("agent 的豹拉 2 秒还没挪（0 点一步 6/1.25 = 4.8 秒）", int(ag["node"]) == ag_n0)
	_sim(f, 3.0)
	_check("5 秒挪了一步", int(ag["node"]) != ag_n0)
	f.queue_free()

	print("[boss] ---- 最后一只自由的永远转不了")
	f = _mk(5)
	f.set("break_t", 1e9)
	for i in 5:
		_toy(f, i)["side"] = 0
		_toy(f, i)["task"] = 3                # RETREAT + 很长的蒙劲 = 钉死在原地
		_toy(f, i)["stun"] = 1e9
		_toy(f, i)["node"] = W.nid(0, 0)
	var t5 := _toy(f, 5)
	t5["side"] = 1
	t5["task"] = 4
	t5["node"] = int((f.call("state"))["boss_room"])
	t5["path"] = [] as Array[int]
	f.set("hour_sec", 1000.0)                # 同上：打 14 秒别跨整点
	f.set("infect_t", 0.01)
	(f.get("infect_next") as Array).append(int(t5["node"]))
	_sim(f, 14.0)
	_check("进攻打满也不转、暴露值钉在 10", int(t5["side"]) == 1 and is_equal_approx(float(t5["expo"]), 10.0), "expo %.1f" % float(t5["expo"]))
	_check("它那间被代码控制了也不转", int(t5["side"]) == 1)
	f.queue_free()

	print("[boss] ---- 代码控制（每 10 秒一波）")
	f = _mk(9)
	f.set("break_t", 1e9)
	_pin_all(f)
	var fr_ok := true
	for h in 6:
		f.set("hour", h)
		if not is_equal_approx(float(f.call("infect_frac")), [0.25, 0.28, 0.32, 0.35, 0.38, 0.40][h]):
			fr_ok = false
	f.set("hour", 0)
	var nact := (f.call("active_rooms") as Array).size()
	var want_n := clampi(roundi(float(nact) * 0.25), 1, nact)
	_check("几成屋：0..5 点 25/28/32/35/38/40%%（这张图 %d 间 -> 这一波 %d 间）" % [nact, want_n],
			fr_ok and int(f.call("infect_count")) == want_n)
	f.set("infect_t", 3.5)
	_sim(f, 0.3)
	var early_none := (f.get("infect_next") as Array).is_empty()
	_sim(f, 0.3)
	var warned: Array = (f.get("infect_next") as Array).duplicate()
	var act_now: Array = f.call("active_rooms")
	var warn_ok := warned.size() == want_n
	for n in warned:
		if not act_now.has(int(n)) or W.is_approach(int(n)):
			warn_ok = false
	_check("离这一波 3 秒才红起来（早了不红）；红的都是活着的屋、不含口子、间数对", early_none and warn_ok, str(warned))
	_check("每一波必定带上 agent 核心那间", warned.has(int(f.get("boss_room"))))
	_check("预警时三个口子也算要被感染（但不在随机挑的屋里）", bool(f.call("is_infect_warned", W.AP_L))
			and bool(f.call("is_infect_warned", W.AP_R)) and bool(f.call("is_infect_warned", W.AP_M)))
	var hit := int(warned[0])
	var y_t := _toy(f, 1)
	y_t["side"] = 1
	y_t["task"] = 0
	y_t["node"] = hit
	var d_t := _toy(f, 2)
	d_t["side"] = 2
	d_t["task"] = 0
	d_t["node"] = hit
	var w_t := _toy(f, 4)
	w_t["side"] = 2
	w_t["task"] = 7
	w_t["node"] = W.AP_L
	var o_t := _toy(f, 3)
	o_t["side"] = 1
	o_t["task"] = 0
	for n in act_now:
		if not warned.has(int(n)):
			o_t["node"] = int(n)
			break
	_sim(f, 3.0)
	_check("到点：红的那间里你的、休眠的全部策反", int(y_t["side"]) == 0 and int(d_t["side"]) == 0)
	_check("不在红的那几间的不动", int(o_t["side"]) == 1)
	_check("口子每一波必定一起感染：左门上的墙归 agent、瞬移进屋", int(w_t["side"]) == 0 and W.is_room(int(w_t["node"])))
	_check("感染完红的撤掉、下一波 10 秒后", (f.get("infect_next") as Array).is_empty()
			and absf(float(f.get("infect_t")) - 10.0) < 0.5, "%.1f 秒" % float(f.get("infect_t")))
	f.set("infect_t", 2.0)
	_sim(f, 0.1)
	var before_w: Array = (f.get("infect_next") as Array).duplicate()
	var to_sh := (int(f.get("shard")) + 1) % W.SHARDS
	f.call("switch_persona", to_sh)
	var after_w: Array = f.get("infect_next")
	var follow_ok := not before_w.is_empty() and after_w.size() >= before_w.size()
	for k in before_w.size():
		if follow_ok and (int(after_w[k]) != W.same_slot(int(before_w[k]), to_sh) or W.shard_of(int(after_w[k])) != to_sh):
			follow_ok = false
	_check("预警那 3 秒里换图：红的跟着玩偶按同一间号搬过去、新图的核心那间补进来", follow_ok
			and after_w.has(int(f.get("boss_room"))))
	f.queue_free()

	print("[boss] ---- 堵口子 = 变中立、不动")
	f = _mk(11)
	f.set("break_t", 1e9)
	f.set("infect_t", 1e9)
	for i in 3:
		_toy(f, i)["side"] = 2
		_toy(f, i)["task"] = 0
	var t4 := _toy(f, 4)
	t4["side"] = 1
	f.call("cmd_deploy", 4, W.AP_M)
	p = t4["path"]
	_check("堵走廊：路的终点是走廊口", not p.is_empty() and int(p[p.size() - 1]) == W.AP_M)
	for k in 200:
		f.call("_sim", 0.1)
		if int(t4["node"]) == W.AP_M:
			break
	_check("到了走廊 -> 中立 + BLOCK", int(t4["node"]) == W.AP_M and int(t4["side"]) == 2 and int(t4["task"]) == 7)
	_check("blocker_at / approach_blocked 都认它", int(f.call("blocker_at", W.AP_M)) == 4 and bool(f.call("approach_blocked", W.AP_M)))
	_sim(f, 20.0)
	_check("中立就是直接不动", int(t4["node"]) == W.AP_M)
	f.call("cmd_deploy", 5, W.AP_M)
	_check("同一个口子不许再派第二只", int(_toy(f, 5)["task"]) != 6)
	f.queue_free()

	print("[boss] ---- 墙站久了被 agent 黑掉（左门 / 右门 / 走廊都一样）")
	for ap in [W.AP_L, W.AP_R, W.AP_M]:
		f = _mk(31)
		f.set("break_t", 1e9)
		f.set("infect_t", 1e9)
		for i in 6:
			_toy(f, i)["side"] = 2
			_toy(f, i)["task"] = 0
		var wall := _toy(f, 4)
		wall["task"] = 7
		wall["node"] = ap
		wall["hold"] = 0.0
		var hs := float(f.call("hold_sec"))
		_sim(f, hs - 1.0)
		var still := int(f.call("blocker_at", ap)) == 4 and float(f.call("hold_progress", ap)) > 0.9
		_sim(f, 1.3)
		var to_n := int(wall["node"])
		_check("%s：站 %d 秒还在、满 %d 秒被黑掉 -> 归 agent、瞬移进屋、口子空了" % [tr(W.ap_key(ap)), int(hs) - 1, int(hs)],
				still and int(wall["side"]) == 0 and W.is_room(to_n) and int(f.call("blocker_at", ap)) == -1
				and int(f.get("warp_node")) == to_n)
		f.queue_free()
	f = _mk(33)
	f.set("break_t", 1e9)
	f.set("infect_t", 1e9)
	for i in 5:
		_toy(f, i)["side"] = 0
		_toy(f, i)["task"] = 3
		_toy(f, i)["stun"] = 1e9
	var last := _toy(f, 5)
	last["side"] = 2
	last["task"] = 7
	last["node"] = W.AP_M
	last["hold"] = 0.0
	_sim(f, float(f.call("hold_sec")) + 10.0)
	_check("最后一只自由的墙黑不掉（一直站着）", int(f.call("blocker_at", W.AP_M)) == 5 and int(last["side"]) == 2)
	f.queue_free()

	print("[boss] ---- 走门的：门挡得住")
	f = _mk(13)
	f.set("break_t", 1e9)
	f.set("infect_t", 1e9)
	for i in [0, 2, 3, 4, 5]:
		_toy(f, i)["side"] = 2
		_toy(f, i)["task"] = 0
	var cat := _toy(f, 1)
	cat["node"] = W.AP_L
	cat["task"] = 2
	cat["knock_t"] = 0.0
	f.call("toggle_door", W.AP_L)
	_check("左门关上了", bool(f.call("is_door_closed", W.AP_L)))
	_sim(f, 3.3)
	_check("门关着敲 3 秒 -> 退回屋里、没输", W.is_room(int(cat["node"])) and int(cat["task"]) == 3 and not bool(f.get("over")))
	f.call("toggle_door", W.AP_L)
	cat["node"] = W.AP_L
	cat["task"] = 2
	cat["knock_t"] = 0.0
	_sim(f, 4.2)
	var r: Dictionary = f.get("result")
	_check("门开着 4 秒 -> 输，记的是豹拉从左门进来", bool(f.get("over")) and String(r.get("kind", "")) == "fail"
			and String(r.get("toy", "")) == "cats" and int(r.get("ap", -1)) == W.AP_L)
	_check("失败屏的口信写好了", String(FAIL.last.get("toy", "")) == "cats" and String(FAIL.last.get("ap", "")) == "BOSS_DOOR_L")
	f.queue_free()

	print("[boss] ---- 走走廊的：门没用，要玩偶挡")
	f = _mk(17)
	f.set("break_t", 1e9)
	f.set("infect_t", 1e9)
	for i in [0, 1, 2, 4, 5]:
		_toy(f, i)["side"] = 2
		_toy(f, i)["task"] = 0
	var mama := _toy(f, 3)
	mama["side"] = 0
	mama["node"] = W.AP_M
	mama["task"] = 2
	mama["knock_t"] = 0.0
	f.call("toggle_door", W.AP_L)
	f.call("toggle_door", W.AP_R)
	_check("两扇门关着，走廊照样不算挡住", not bool(f.call("approach_blocked", W.AP_M)))
	var wall := _toy(f, 4)
	wall["side"] = 2
	wall["task"] = 7
	wall["node"] = W.AP_M
	_sim(f, 3.3)
	_check("走廊有中立墙 -> 牛来妈退走、没输", W.is_room(int(mama["node"])) and not bool(f.get("over")))
	wall["node"] = W.nid(0, 2)
	wall["task"] = 0
	mama["node"] = W.AP_M
	mama["task"] = 2
	mama["knock_t"] = 0.0
	_sim(f, 4.2)
	r = f.get("result")
	_check("走廊没人堵 -> 输，记的是牛来妈从走廊进来", bool(f.get("over")) and String(r.get("toy", "")) == "mama" and int(r.get("ap", -1)) == W.AP_M)
	f.queue_free()

	print("[boss] ---- 电")
	f = _mk(19)
	f.set("break_t", 1e9)
	f.set("infect_t", 1e9)
	for i in 6:
		_toy(f, i)["side"] = 2
		_toy(f, i)["task"] = 0
	f.call("toggle_door", W.AP_L)
	f.call("toggle_door", W.AP_R)
	_check("两扇门都关：用电 5 格", int(f.call("usage")) == 5)
	# 只量掉了多少、不管从几开始：开局电量是可调的（2026-09-11 已被改成 1000）
	var pw0 := float(f.get("power"))
	_sim(f, 60.0)
	var drop := pw0 - float(f.get("power"))
	_check("60 秒掉 50", absf(drop - 50.0) < 1.0, "%.1f -> %.1f" % [pw0, float(f.get("power"))])
	f.set("power", 0.4)
	_sim(f, 1.0)
	_check("电掉光 -> 断电、门全开", bool(f.get("blackout")) and not bool(f.call("is_door_closed", W.AP_L)))
	_check("断电了不能 hack", not bool(f.call("can_hack", 3)))
	f.queue_free()

	print("[boss] ---- 数码屏蔽")
	f = _mk(23)
	var in_rng := true
	var spread := true
	var rng_note := ""
	for h in 6:
		f.set("hour", h)
		var want_r := Vector2(20.0 - 2.0 * h, 30.0 - 2.0 * h)
		var rr: Vector2 = f.call("shield_range")
		if not rr.is_equal_approx(want_r):
			in_rng = false
		var lo := 1e9
		var hi := -1e9
		for k in 400:
			var v := float(f.call("_shield_every"))
			lo = minf(lo, v)
			hi = maxf(hi, v)
		if lo < want_r.x - 1e-4 or hi > want_r.y + 1e-4:
			in_rng = false
		if lo > want_r.x + 1.0 or hi < want_r.y - 1.0:
			spread = false
		rng_note += "%d点 %.1f..%.1f " % [h, lo, hi]
	_check("隔多久：0 点 20..30、每点两头各少 2 秒、5 点 10..20（每点摇 400 次都落在区间里）", in_rng, rng_note)
	_check("摇出来的数铺满区间", spread)
	f.queue_free()

	# 不走 _mk：要看开局自己摇的那一下
	f = FIGHT.new()
	f.set("test_mode", true)
	f.set("world_seed", 24)
	add_child(f)
	f.set("hour_sec", 1000.0)
	f.set("switch_t", 1e9)
	f.set("break_t", 1e9)
	_pin_all(f)
	var st0 := float(f.get("shield_t"))
	_check("开局第一次在 20..30 秒之间", st0 >= 20.0 and st0 <= 30.0, "%.1f 秒" % st0)
	_sim(f, st0 - 0.3)
	var early := bool(f.get("shielded"))
	_sim(f, 0.5)
	_check("到点才封（早 0.3 秒还没封，到点封上）", not early and bool(f.get("shielded")) and int(f.get("shield_hits")) == 0)
	for k in 5:
		f.call("shield_tap")
	f.set("shield_t", 0.25)
	_toy(f, 3)["side"] = 0                  # agent 的（中立的一按就到手，测不出"正在算"）
	_toy(f, 3)["task"] = 3
	_toy(f, 3)["stun"] = 1e9
	f.call("hack_start", 3)
	_sim(f, 0.1)
	var was_hacking := int(f.get("hacking")) == 3
	_sim(f, 0.2)
	_check("封上不断正在进行的 hack（hack 不用盯着）", was_hacking and bool(f.get("shielded")) and int(f.get("hacking")) == 3)
	f.call("hack_start", 4)
	_check("封着的时候起不了新的 hack", not bool(f.call("can_hack", 4)) and int(f.get("hacking")) == 3)
	_sim(f, 0.3)
	_check("封着的时候那一下照样到手", int(_toy(f, 3)["side"]) == 1)
	var sht := float(f.get("shield_t"))
	var ht0 := float(f.get("hour_t"))
	_sim(f, 5.0)
	_check("封着的时候不计时；没人打 boss 钟也不走", bool(f.get("shielded")) and is_equal_approx(float(f.get("shield_t")), sht)
			and is_equal_approx(float(f.get("hour_t")), ht0))
	_check("0 点封上只要按 1 下", int(f.call("shield_need")) == 1)
	f.call("shield_tap")
	var st1 := float(f.get("shield_t"))
	_check("按 1 下就解开，下一次按现在的钟点重摇（0 点 20..30）", not bool(f.get("shielded")) and int(f.get("shield_hits")) == 0
			and st1 >= 20.0 and st1 <= 30.0, "%.1f 秒" % st1)
	f.call("shield_tap")
	_check("没封着的时候按空格什么都不发生", not bool(f.get("shielded")) and int(f.get("shield_hits")) == 0)
	var taps_ok := true
	for h in 6:
		if int(f.call("shield_taps_at", h)) != [1, 1, 2, 3, 4, 5][h]:
			taps_ok = false
	_check("要按几下：0..5 点 1/1/2/3/4/5", taps_ok)
	_to_hour(f, 5)
	f.set("shield_t", 0.05)
	_sim(f, 0.1)
	_check("5 点封上要按 5 下", bool(f.get("shielded")) and int(f.call("shield_need")) == 5)
	for k in 4:
		f.call("shield_tap")
	_check("按 4 下还封着", bool(f.get("shielded")) and int(f.get("shield_hits")) == 4)
	f.call("shield_tap")
	var st5 := float(f.get("shield_t"))
	_check("第 5 下解开，下一次在 10..20 秒", bool(f.get("fused")) and not bool(f.get("shielded")) and st5 >= 10.0 and st5 <= 20.0,
			"%.1f 秒" % st5)
	f.queue_free()

	print("[boss] ---- 云雀回声")
	f = _mk(26)
	f.set("break_t", 1e9)
	_pin_all(f)
	_toy(f, 0)["side"] = 0
	_toy(f, 1)["side"] = 1
	_toy(f, 2)["task"] = 7
	_check("平时看得到的：你的、你派去堵口子的；agent 的、休眠的看不到",
			not bool(f.call("always_seen", 0)) and bool(f.call("always_seen", 1)) and bool(f.call("always_seen", 2))
			and not bool(f.call("always_seen", 3)))
	_check("放一发", bool(f.call("echo_ping")))
	var snap_ok := (f.get("echo_snap") as Dictionary).size() == 6
	for i in 6:
		if int((f.get("echo_snap") as Dictionary).get(i, -1)) != int(_toy(f, i)["node"]):
			snap_ok = false
	_check("放出去那一刻六只的位置全记下", snap_ok)
	var n_old := int(_toy(f, 3)["node"])
	_toy(f, 3)["node"] = W.nid(0, (W.idx_of(n_old) + 1) % W.room_count(0))
	_check("快照不跟着走（挪了一只，照到的还是原来那间）", int((f.get("echo_snap") as Dictionary)[3]) == n_old)
	_check("冷却一共 1 秒：刚放完放不了", not bool(f.call("echo_ping")))
	_sim(f, 0.9)
	_check("0.9 秒还在冷却", not bool(f.call("echo_ping")))
	_sim(f, 0.2)
	_check("1 秒之后就能再放（那会儿上一发还亮着）", float(f.call("echo_frac")) > 0.0 and bool(f.call("echo_ping")))
	_sim(f, 1.3)
	var e_mid := float(f.call("echo_frac"))
	_sim(f, 1.4)
	_check("亮 2.6 秒淡掉", e_mid > 0.4 and e_mid < 0.6 and is_zero_approx(float(f.call("echo_frac"))), "中途 %.2f" % e_mid)
	f.call("_win", "dawn")
	_check("局完了放不了", not bool(f.call("echo_ping")))
	f.queue_free()

	print("[boss] ---- 数码屏蔽 / 监控：界面（整个场景，真按空格）")
	var sc: Node = (load("res://floor_scene/boss/agent_boss.tscn") as PackedScene).instantiate()
	sc.set("world_seed", 25)
	add_child(sc)
	await get_tree().process_frame
	_pin_all(sc)
	sc.set("hour_sec", 1000.0)
	sc.set("shield_t", 1e9)
	sc.set("break_t", 1e9)
	sc.set("switch_t", 1e9)
	await get_tree().process_frame
	var shl: Control = sc.get("shield")
	_check("没封的时候：屏蔽层不显示、不吃鼠标", not shl.visible and shl.mouse_filter == Control.MOUSE_FILTER_IGNORE)
	sc.set("hour", 5)                        # 5 点那一档：要按 5 下
	sc.set("shield_t", 0.0)
	await get_tree().process_frame
	await get_tree().process_frame
	_check("5 点封上：进度条 5 格、提示写 5 下", int(shl.get("_need")) == 5
			and (shl.get_node("fg/hint") as Label).text == tr("BOSS_SHIELD_HINT") % 5)
	_check("封上：整屏盖住、吃鼠标", bool(sc.get("shielded")) and shl.visible and shl.mouse_filter == Control.MOUSE_FILTER_STOP)
	await _key(KEY_SPACE, true)
	await _key(KEY_SPACE, false)
	await _key(KEY_SPACE, true)
	await _key(KEY_SPACE, true, true)
	await _key(KEY_SPACE, true, true)
	await _key(KEY_SPACE, false)
	_check("空格按两下（第二下按住连发了两次）= 2 下", int(sc.get("shield_hits")) == 2, str(sc.get("shield_hits")))
	for k in 3:
		await _key(KEY_SPACE, true)
		await _key(KEY_SPACE, false)
	_check("再按三下解开、马上不吃鼠标", not bool(sc.get("shielded")) and shl.mouse_filter == Control.MOUSE_FILTER_IGNORE)
	sc.set("hour", 0)
	var tw0 := Time.get_ticks_msec()
	while shl.visible and Time.get_ticks_msec() - tw0 < 2000:
		await get_tree().process_frame
	_check("解开之后淡掉", not shl.visible)
	var door: BaseButton = (sc.get("office") as Node).get_node("door_%d" % W.AP_L)
	_check("值班室的门键不拿键盘焦点（狂按空格不会误按到门）", door.focus_mode == Control.FOCUS_NONE)

	var mon: Node = sc.get("monitor")
	mon.call("flip", true)
	await _real_wait(0.7)
	_check("监控举起来了", bool(mon.call("is_up")))
	var hk := _toy(sc, 3)
	hk["side"] = 0                          # agent 的（中立的一按就到手）
	hk["task"] = 3
	hk["stun"] = 1e9
	var hn := int(hk["node"])
	mon.call("set_view", hn)
	sc.call("hack_start", 3)
	await get_tree().process_frame
	var other := hn
	for n in (sc.call("active_rooms") as Array):
		if int(n) != hn:
			other = int(n)
			break
	mon.call("set_view", other)
	await _real_wait(0.9)
	_check("hack 起头之后切到别的机位，照样到手", int(hk["side"]) == 1 and int(mon.call("view_node")) == other)
	var hk2 := _toy(sc, 4)
	hk2["side"] = 0
	hk2["task"] = 3
	hk2["stun"] = 1e9
	sc.call("hack_start", 4)
	mon.call("flip", false)
	await get_tree().process_frame
	await get_tree().process_frame
	_check("放下监控 hack 就断", int(sc.get("hacking")) == -1 and int(hk2["side"]) != 1)
	await _real_wait(0.5)
	mon.call("flip", true)
	await _real_wait(0.7)
	var bn := -1
	for n in (sc.call("active_rooms") as Array):
		if int(n) != int(sc.get("boss_room")):
			bn = int(n)
			break
	(sc.get("broken") as Dictionary)[bn] = true
	mon.call("set_view", bn)
	await get_tree().process_frame
	await get_tree().process_frame
	var blk_r: Control = mon.get_node("tablet/screen/black")
	var rep_b: Button = mon.get_node("tablet/screen/repair")
	var nsl: Label = mon.get_node("tablet/screen/no_signal")
	_check("坏掉的机位：整个画面黑、正中无信号、底下有修复键", blk_r.visible and nsl.visible and rep_b.visible
			and nsl.text == tr("BOSS_NO_SIGNAL"))
	var rbs: Dictionary = mon.get("_room_btns")
	_check("地图上坏掉的机位按钮照样点得动", rbs.has(bn) and not (rbs[bn] as Button).disabled)
	rep_b.emit_signal("pressed")
	await get_tree().process_frame
	await get_tree().process_frame
	_check("点修复当场就好、黑屏撤掉", not bool(sc.call("is_broken", bn)) and not blk_r.visible and not rep_b.visible)
	var eb: Button = mon.get_node("tablet/screen/echo")
	_check("平板上有云雀键、能按", eb.visible and not eb.disabled)
	eb.emit_signal("pressed")
	await get_tree().process_frame
	await get_tree().process_frame
	_check("按了云雀：位置亮起来、这 1 秒里键灰着", float(sc.get("echo_left")) > 0.0 and eb.disabled)
	_check("云雀键上写着 [S]", eb.text.contains("[S]"), eb.text)
	sc.set("echo_cd", 0.0)
	sc.set("echo_left", 0.0)
	await _key(KEY_S, true)
	await _key(KEY_S, false)
	_check("举着平板按 S 也能放云雀（用户令「云雀探测可以使用s键」）", float(sc.get("echo_left")) > 0.0)
	# 核心那间：脚下那五颗指挥键不出（用户令「boss所在位置直接不显示玩偶操作按钮」）
	var br_now := int(sc.get("boss_room"))
	var my_toy := _toy(sc, 1)
	my_toy["side"] = 1
	my_toy["task"] = 0
	my_toy["node"] = br_now
	mon.call("set_view", br_now)
	await _real_wait(0.5)
	var cmd_box: Control = mon.get_node("tablet/screen/panel/cmd")
	var at_boss_hidden := not cmd_box.visible
	var other_room := br_now
	for n in (sc.call("active_rooms") as Array):
		if int(n) != br_now:
			other_room = int(n)
			break
	my_toy["node"] = other_room
	mon.call("set_view", other_room)
	await _real_wait(0.5)
	_check("核心那间不出玩偶的指挥键、别的屋照出", at_boss_hidden and cmd_box.visible)
	var hud: Node = sc.get("hud")
	_check("抬头没有「人格 N」那行了", hud.get_node_or_null("persona") == null)
	var pl: Label = mon.get_node("tablet/screen/power")
	_check("电 / 用电在平板里、抬头那条没了", pl.visible and pl.text == tr("BOSS_POWER") % int(ceil(float(sc.get("power"))))
			and (mon.get_node("tablet/screen/usage") as Label).text == tr("BOSS_USAGE") and hud.get_node_or_null("power") == null)
	_check("举着监控不耗电（门都开着：用电只有底耗 1 格）", bool(mon.call("is_up")) and int(sc.call("usage")) == 1)
	var vw := int(mon.call("view_node"))
	(sc.get("infect_next") as Array).append(vw)
	await get_tree().process_frame
	await get_tree().process_frame
	_check("这一间马上要被代码控制：整个画面泛红", (mon.get_node("tablet/screen/infect_warn") as ColorRect).visible)
	(sc.get("infect_next") as Array).clear()
	# 赢了：牌子亮 2.5 秒自己走，接舆论结局（test_mode 打开：真换场景会把探针自己换掉）
	sc.set("test_mode", true)
	sc.call("_win", "dawn")
	await _real_wait(2.9)
	var hud_over: Control = hud.get_node("over")
	_check("赢了那块牌子亮 2.5 秒自己走、接的是舆论结局", hud_over.visible
			and hud_over.mouse_filter == Control.MOUSE_FILTER_IGNORE and FIGHT.WIN_SCENE == "res://ending/opinion.tscn")
	sc.queue_free()
	await get_tree().process_frame

	print("[boss] ---- 文案")
	var keys := PackedStringArray()
	var csv := FileAccess.open("res://i18n/ui.csv", FileAccess.READ)
	while csv != null and not csv.eof_reached():
		var line := csv.get_line()
		if line.begins_with("BOSS_"):
			keys.append(line.get_slice(",", 0))
	var miss := []
	for loc in ["en", "zh_CN"]:
		I18n.call("_set_locale_internal", loc, false)
		for k in keys:
			if tr(k) == k:
				miss.append("%s/%s" % [loc, k])
	I18n.call("_set_locale_internal", "en", false)
	_check("BOSS_* 共 %d 个键中英都有" % keys.size(), keys.size() >= 20 and miss.is_empty(), str(miss))

	print("[boss] ---- 失败屏")
	FAIL.last = {"toy": "cats", "name": "CN_LEOPARD", "ap": "BOSS_DOOR_L", "time": "03:12"}
	var fs: Node = (load("res://floor_scene/boss/boss_fail.tscn") as PackedScene).instantiate()
	fs.set("test_mode", true)
	add_child(fs)
	var fst: Dictionary = fs.call("state")
	var texts: PackedStringArray = fst["texts"]
	_check("第一行印着玩家名", texts[0].contains(PlayersData.player_name()), texts[0])
	_check("第二行说的是豹拉从左门进来", texts[1].contains(tr("CN_LEOPARD")) and texts[1].contains(tr("BOSS_DOOR_L")), texts[1])
	_check("口信读完就清", FAIL.last.is_empty())
	var frames := 0
	while not bool((fs.call("state"))["done"]) and frames < 900:
		await get_tree().process_frame
		frames += 1
	fst = fs.call("state")
	_check("三行打完（%d 帧）" % frames, bool(fst["done"]))
	var blink_on := 0
	var blink_off := 0
	for k in 60:
		await get_tree().process_frame
		if bool((fs.call("state"))["big"]):
			blink_on += 1
		else:
			blink_off += 1
	_check("大字在闪（有亮有灭）", blink_on > 5 and blink_off > 5, "%d/%d" % [blink_on, blink_off])
	_check("闪的时候还没走", not bool((fs.call("state"))["leaving"]))
	# 4 秒是按帧时间累加的；headless 一帧可能只有几毫秒，按**真实时间**兜底等
	var t0 := Time.get_ticks_msec()
	while not bool((fs.call("state"))["left"]) and Time.get_ticks_msec() - t0 < 12000:
		await get_tree().process_frame
	fst = fs.call("state")
	_check("闪够 4 秒自己回游戏（不用点）", bool(fst["left"]) and float(fst["hold"]) >= 4.0,
			"hold %.1f" % float(fst["hold"]))
	fs.queue_free()

	print("[boss] ==== %d ok / %d bad" % [_ok, _bad])
	_done = true
	get_tree().quit(0 if _bad == 0 else 1)
