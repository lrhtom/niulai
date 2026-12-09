extends SceneTree

## 4F 的无头自检 —— **不开窗口，把这一夜的规则一条条按一遍**
##
##     D:/destop/Godot_v4.7.1-stable_win64.exe --headless -s res://art/script/promo/check_f4.gd
##
## 为什么要有这个：4F 的玩法几乎全是**数值和状态机**（三样消耗、两种补给、
## 平板的四个状态、幕的透明度），这些东西在截图上看不出对错 —— 截图只能
## 证明"画出来了"，证明不了"电了 5 下之后正好剩一半电"。
##
## 截图那一步还是要跑（art/script/promo/shot.tscn），两者管的是两件事：
## 这个脚本管**规则对不对**，截图管**长得对不对**。

var ok := 0
var bad: Array[String] = []


func _initialize() -> void:
	_run.call_deferred()


func t(name: String, cond: bool, note: String = "") -> void:
	if cond:
		ok += 1
	else:
		bad.append("%s%s" % [name, ("  (%s)" % note) if note != "" else ""])


func teq(name: String, got: Variant, want: Variant) -> void:
	t(name, is_same(got, want) or str(got) == str(want), "得到 %s，要 %s" % [got, want])


func tnear(name: String, got: float, want: float, eps := 0.005) -> void:
	t(name, absf(got - want) <= eps, "得到 %.4f，要 %.4f" % [got, want])


func _run() -> void:
	var scn: PackedScene = load("res://floor_scene/f4/floor4.tscn")
	t("场景加载得动", scn != null)
	if scn == null:
		return _done()
	var f := scn.instantiate()
	root.add_child(f)
	await process_frame
	await process_frame

	var tablet: Node = f.get_node_or_null(^"hud_top/tablet")
	var flash: Node = f.get_node_or_null(^"flash_light")
	var eyes: Node = f.get_node_or_null(^"eyes")
	var baozi: Node = f.get_node_or_null(^"bg/baozi")

	# 别让氧气在测试期间见底触发切场景
	f.set("o2", 1.0)

	_meta(f)
	_costs(f)
	_no_regen(f)
	_breath(f)
	_no_space_buttons(f)
	_fill_sfx(f)
	_flash(f, flash)
	await _shock(f, baozi, eyes)
	_supply(f)
	await _fill_btn(f, tablet)
	await _tablet(f, tablet)
	await _echo(f, tablet)
	await _rates(f, tablet)
	_pay(f)
	_ai(f, baozi)
	_deliver(f, tablet, baozi)
	_lift(f)              # **放最后**：它会启动一个切场景的协程，见那个函数
	_done()


# ================================================================ 元数据
func _meta(f: Node) -> void:
	var meta: Dictionary = f.get("meta")
	teq("21 间屋", (meta.get("rooms", {}) as Dictionary).size(), 21)
	# 报废笼改成了成品暂存区（用户令：「报废笼不需要」）
	t("没有报废笼了", not (meta.get("rooms", {}) as Dictionary).has("cage"))
	t("有成品暂存区", (meta.get("rooms", {}) as Dictionary).has("stage"))
	var o2: Dictionary = meta.get("o2", {})
	var pw: Dictionary = meta.get("power", {})
	# 用户令 2026-09-04 二改：半瓶点取消，两条资源各剩**一个**点
	teq("1 个补气点", o2.size(), 1)
	teq("1 个充电点", pw.size(), 1)
	t("补气点是氧气室 air", o2.has("air"), str(o2.keys()))
	t("充电点是充电室 ste", pw.has("ste"), str(pw.keys()))
	tnear("氧气室补到 100%", float(o2.get("air", 0.0)), 1.0)
	tnear("充电室充到 100%", float(pw.get("ste", 0.0)), 1.0)
	t("楼梯间不再补气", not o2.has("stw") and not o2.has("ste"))
	t("冷却段不再充电", not pw.has("cell4"))
	# **补给点必须分得开**：两条资源摆在对角线两头才有"选一次"这回事
	var ca: Array = (f.call("info", "air") as Dictionary).get("center", [0, 0])
	var cc: Array = (f.call("info", "ste") as Dictionary).get("center", [0, 0])
	var d := Vector2(float(ca[0]), float(ca[1])).distance_to(
			Vector2(float(cc[0]), float(cc[1])))
	t("氧气室和充电室隔得够远", d > 25.0, "%.1f m" % d)
	# 充电室是死胡同 —— 充电就得钻进一个没有第二出口的角落
	teq("充电室只有一扇门", (f.call("neighbours", "ste") as Array).size(), 1)


# ================================================================ 三样消耗
func _costs(f: Node) -> void:
	# 用户令 2026-09-04 二改：「云雀探测和闪光灯不需要耗电」
	tnear("闪光灯不耗电", float(f.call("cost", &"flash")), 0.0)
	tnear("云雀不耗电", float(f.call("cost", &"echo")), 0.0)
	tnear("电击 10%", float(f.call("cost", &"shock")), 0.10)
	tnear("一格 1%", float(f.call("notch")), 0.01)
	tnear("0.05 秒一格", float(f.call("tick")), 0.05)
	# 电满 10 次正好一块电池，而带回豹拉正好要电 10 次 ——
	# 一块电刚好够一夜，**前提是一下都不空放**
	tnear("电 10 次 = 一整块电池", float(f.call("cost", &"shock")) * 10.0, 1.0)


# ================================================================ 电力不自己回
func _no_regen(f: Node) -> void:
	f.set("power", 0.4)
	f.call("_drain", 5.0)          # 五秒
	tnear("电力不会自己回", float(f.get("power")), 0.4)
	f.set("power", 1.0)


# ================================================================ 喘气
## 用户令 2026-09-12：「喘气音效引入」「氧气低的时候声音慢慢放大
## （**实际上是一直在放只是音量是 0**）」。
##
## 所以这一节查的重点跟别的声音**反过来**：别的声音查"该响的时候响了没有"，
## 这一条查的是"**它有没有一直在放**"和"音量这条曲线对不对"。
## 起播那一下没人能触发，它要是没在放，整条规则就是死的，而且**不报任何错**。
func _breath(f: Node) -> void:
	var o2_was: float = float(f.get("o2"))
	var p := f.get_node_or_null(^"breath") as AudioStreamPlayer
	t("喘气播放器建出来了", p != null)
	if p == null:
		f.set("o2", o2_was)
		return
	t("喘气素材挂上了", p.stream != null,
			p.stream.resource_path if p.stream != null else "<null>")
	# 循环**必须**是真的：这条声音没有任何地方会第二次 play()，停了就永远没了。
	# 读 `p.stream.loop` 而不是读常量 —— 「常量.属性」会被折叠成 parse 时的值
	# （memory/godot-verify-loop）。
	if p.stream != null:
		t("而且是循环的（ogg 的 .import 默认 loop=false，必须设成 true）",
				bool(p.stream.get("loop")))
	t("一进场就在放（没有触发点，不放就永远不会响）", p.playing)

	# ---- 音量曲线：氧气满 = 真的 0（静音），越低越响，见底最响
	var mute: float = float(f.get("BREATH_MUTE_DB"))
	var top: float = float(f.get("BREATH_DB"))
	var from: float = float(f.get("BREATH_FROM"))
	var full: float = float(f.get("BREATH_FULL"))

	# 用户令 2026-09-12 第二版：「喘气声只由 25% 以下会发出 并且 5% 最大声」
	tnear("起点就是 25%", from, 0.25, 0.0001)
	tnear("5% 到顶", full, 0.05, 0.0001)

	f.set("o2", 1.0)
	f.call("_drain", 0.0)
	tnear("氧气满：静音（%.0f dB，不是「很小声」）" % mute, float(f.call("breath_db")), mute, 0.01)
	f.set("o2", from)
	f.call("_drain", 0.0)
	tnear("正好在起点（%.0f%%）：还是静音" % (from * 100.0),
			float(f.call("breath_db")), mute, 0.01)
	f.set("o2", from + 0.01)
	f.call("_drain", 0.0)
	tnear("比起点还高一点（%.0f%%）：也是静音" % ((from + 0.01) * 100.0),
			float(f.call("breath_db")), mute, 0.01)
	f.set("o2", full)
	f.call("_drain", 0.0)
	tnear("到 %.0f%% 就最响了（%.0f dB）" % [full * 100.0, top],
			float(f.call("breath_db")), top, 0.01)
	f.set("o2", full * 0.5)
	f.call("_drain", 0.0)
	tnear("比 %.0f%% 更低也不会更响（到顶就是到顶）" % (full * 100.0),
			float(f.call("breath_db")), top, 0.01)
	f.set("o2", 0.0)
	f.call("_drain", 0.0)
	tnear("氧气见底：还是最响（%.0f dB）" % top, float(f.call("breath_db")), top, 0.01)
	f.set("o2", (from + full) * 0.5)
	f.call("_drain", 0.0)
	tnear("爬到一半（%.0f%%）：-6 dB（振幅一半 = 听着一半响）" % ((from + full) * 50.0),
			float(f.call("breath_db")), top - 6.0206, 0.02)

	# ---- 单调：从满到空一路只会更响，不能中间回落（"慢慢放大"是单向的）
	var prev := -999.0
	var mono := true
	var steps := 40
	for i in steps + 1:
		f.set("o2", 1.0 - float(i) / float(steps))
		f.call("_drain", 0.0)
		var db: float = float(f.call("breath_db"))
		if db + 0.0001 < prev:
			mono = false
		prev = db
	t("从满到空一路只涨不跌（%d 个采样点）" % (steps + 1), mono)

	# ---- 跟黑幕的关系：**只早 3 个点**（用户令第二版把起点从 50% 压到 25% 之后）
	# 所以喘气不再是"该回去补气了"的预警，而是跟视野发黑几乎同时到的
	# "你已经不行了"。这一条留着是为了**下次有人调 O2_WARN 或 BREATH_FROM 时
	# 能看见两者的相对位置变了**。
	var warn: float = float(f.get("O2_WARN"))
	t("喘气仍然略早于黑幕（%.0f%% > %.0f%%）" % [from * 100.0, warn * 100.0], from > warn)
	tnear("到黑幕那条线时才刚起个头",
			float(f.call("breath_at", warn)), (from - warn) / (from - full), 0.01)

	# ---- 氧气见底之后（_over 立起来）音量**不会冻在前一帧**
	f.set("o2", 0.0)
	f.set("_over", true)
	f.call("_drain", 0.016)
	tnear("就算已经 _over，见底那一刻照样是最响的", float(f.call("breath_db")), top, 0.01)
	f.set("_over", false)
	f.set("o2", o2_was)
	f.call("_drain", 0.0)


# ================================================================ 按钮不许被空格触发
## 用户 2026-09-12 报的 bug：「4 楼有些按钮会被空格触发」。
##
## 根因是 Godot 的 `BaseButton.focus_mode` **默认 FOCUS_ALL**：鼠标点一下就拿到
## 键盘焦点，之后每一次空格都经 `ui_accept` 再把它按一遍。而这一层的空格另有主人
## （收着平板是闪光灯、举着是云雀）。当时中招的有 7 颗，最贵的两颗是：
##
##     hud/doors/to_ele        空格 = 不结算直接下班，这一夜白干
##     hud_top/tablet/deliver  豹拉倒下之后空格 = 提前交付、当场收工
##
## **这一条按"扫全树"写，不按名字列**：以后往这一层加按钮的人不会记得这条坑，
## 而列名字的断言对新按钮永远是绿的 —— 那种断言等于没有。
func _no_space_buttons(f: Node) -> void:
	var btns: Array[BaseButton] = []
	_all_buttons(f, btns)
	t("这一层真的有按钮（扫树没扫空）", btns.size() >= 3, "%d 颗" % btns.size())
	# **别叫 bad** —— 这个脚本有个同名的成员（失败清单），同名会遮蔽掉它
	var guilty: Array[String] = []
	for b in btns:
		if b.focus_mode != Control.FOCUS_NONE:
			guilty.append("%s(focus_mode=%d)" % [String(f.get_path_to(b)), b.focus_mode])
	t("%d 颗按钮一颗都不拿键盘焦点（拿了就会被空格按）" % btns.size(),
			guilty.is_empty(), "; ".join(guilty))


func _all_buttons(n: Node, out: Array[BaseButton]) -> void:
	var b := n as BaseButton
	if b != null:
		out.append(b)
	for c in n.get_children():
		_all_buttons(c, out)


# ================================================================ 补给的声音
## 用户令 2026-09-12：「吸氧添加气球吹动音效」「充电添加 wire_link.mp3」。
##
## 直接按 `f4_fill._sound()` 来测，不走鼠标：鼠标压按钮那一整套（转头锁、
## HOLD_GROW）已经由 `_fill_btn()` 管了，这儿要验的是**声音的结构** ——
## 吸氧是一条循环、充电是一记一记的点。
func _fill_sfx(f: Node) -> void:
	var fl: Node = f.get_node_or_null(^"hud/fill")
	t("补给按钮那个节点在", fl != null)
	if fl == null:
		return
	var kind_was: String = String(fl.get("_kind"))

	# ---- 吸氧：压着 = 一条循环；松开 = 停
	fl.set("_kind", "o2")
	fl.set("filling", true)
	fl.call("_sound", 0.016)
	t("吸氧：压着就响", bool(fl.call("sfx_playing")))
	teq("吸氧放的是气球那条", String(fl.call("sfx_file")), "balloon_fill.ogg")
	var st: AudioStream = (fl.get("_sfx") as AudioStreamPlayer).stream
	# 循环必须是真的：ogg 的 .import 默认 loop=false，不设死的话响 3 秒就没了，
	# 而吸氧最长要压 5 秒 —— **后两秒会是静的，且不报任何错**
	t("而且是循环的（.import 的 loop 设了没有）", bool(st.get("loop")))
	fl.set("filling", false)
	fl.call("_sound", 0.016)
	t("松开就停", not bool(fl.call("sfx_playing")))

	# ---- 越满越紧：气球撑大了音高往上走
	var lo: float = float(fl.get("O2_PITCH_LO"))
	var hi: float = float(fl.get("O2_PITCH_HI"))
	var o2_was: float = float(f.get("o2"))
	var p := fl.get("_sfx") as AudioStreamPlayer
	fl.set("filling", true)
	f.set("o2", 0.0)
	fl.call("_sound", 0.016)
	var pitch_empty := p.pitch_scale
	f.set("o2", 1.0)
	fl.call("_sound", 0.016)
	var pitch_full := p.pitch_scale
	t("越满音越高（空 %.2f -> 满 %.2f）" % [pitch_empty, pitch_full],
			pitch_full > pitch_empty)
	tnear("满的时候到顶", pitch_full, hi, 0.01)
	tnear("空的时候在底", pitch_empty, lo, 0.01)
	f.set("o2", o2_was)
	fl.set("filling", false)
	fl.call("_sound", 0.016)

	# ---- 充电：一记一记，不是一条循环
	var tick: float = float(fl.get("PW_TICK"))
	fl.set("_kind", "power")
	fl.set("_pw_t", 0.0)
	fl.set("filling", true)
	fl.call("_sound", 0.016)
	teq("充电放的是 wire_link", String(fl.call("sfx_file")), "wire_link.mp3")
	t("压上去当场就响第一记（不等半拍）", bool(fl.call("sfx_playing")))
	# 一记响完之后，PW_TICK 之内不许再响。**按计时器读，不按 playing 读** ——
	# wire_link 只有 96 毫秒，headless 一帧过去它自己就播完了
	var t0: float = float(fl.get("_pw_t"))
	tnear("响完之后开始等下一记", t0, tick, 0.001)
	fl.call("_sound", tick * 0.4)
	t("没到点不响（还剩 %.2f 秒）" % float(fl.get("_pw_t")), float(fl.get("_pw_t")) > 0.0)
	fl.call("_sound", tick * 0.7)
	tnear("到点了就重新开始计时", float(fl.get("_pw_t")), tick, 0.001)
	# 松开要把计时清零，这样下次压上是当场响，不是接着上次的余数等半拍
	fl.call("_sound", tick * 0.5)
	fl.set("filling", false)
	fl.call("_sound", 0.016)
	tnear("松开就把计时清零", float(fl.get("_pw_t")), 0.0, 0.001)

	# ---- 一秒二十格，但不该一秒响二十下
	var per_sec := 1.0 / tick
	t("充电一秒响 %.0f 记（不是按格的 20 记）" % per_sec, per_sec <= 8.0)

	fl.set("_kind", kind_was)
	fl.set("filling", false)
	fl.call("_sound", 0.016)


# ================================================================ 闪光灯
func _flash(f: Node, fl: Node) -> void:
	f.set("power", 1.0)
	var hud: Node = f.get_node_or_null(^"hud_top/panel")
	t("找得到 HUD", hud != null)
	hud.call("_do_flash")
	tnear("闪一下不扣电", float(f.get("power")), 1.0)
	tnear("闪光灯亮起来了", float(fl.get("level")), 1.0)
	# 咔哒声（用户令 2026-09-04 给的素材）
	var clk: AudioStreamPlayer = fl.get("_sfx")
	t("闪光灯有咔哒声", clk != null and clk.stream != null)
	# **电池空了照样闪得出去** —— 看路不要钱
	f.set("power", 0.0)
	fl.call("_process", 99.0)      # 把冷却跑完
	hud.call("_do_flash")
	tnear("没电也闪得出去", float(fl.get("level")), 1.0)
	tnear("没电闪完还是没电", float(f.get("power")), 0.0)
	f.set("power", 1.0)


# ================================================================ 电击
func _shock(f: Node, b: Node, eyes: Node) -> void:
	f.set("power", 1.0)
	f.set("_shock_cd", 0.0)
	var hud: Node = f.get_node_or_null(^"hud_top/panel")
	# ---- 豹拉不在这间屋：**照样放得出去**，只是打不着
	#      （用户令 2026-09-04：「豹子不在玩家位置也可以电击，只不过是浪费电」）
	b.set("visible", false)
	b.set("room", "cell2")
	var hp0: int = int(b.get("hp"))
	hud.call("_do_shock")
	tnear("空放照样扣 10%", float(f.get("power")), 0.90)
	t("空放照样闪白幕", float(eyes.get("_shock").color.a) > 0.5)
	teq("空放打不掉 HP", int(b.get("hp")), hp0)
	# 冷却起来了：紧接着再按不该扣电
	hud.call("_do_shock")
	tnear("空放之后也有冷却", float(f.get("power")), 0.90)
	tnear("电击棒冷却 0.9 秒", float(f.call("shock_cd")), 0.9, 0.02)

	# ---- 豹拉在这间屋：掉 HP
	f.set("_shock_cd", 0.0)
	b.set("room", String(f.get("room")))
	b.set("visible", true)
	b.set("_cd", 0.0)
	b.set("_hold", 0.0)
	hud.call("_do_shock")
	teq("打着了 HP -1", int(b.get("hp")), hp0 - 1)
	tnear("打着了也是扣 10%", float(f.get("power")), 0.80)

	# ---- 满电正好放 10 下（打不打得着都一样）
	f.set("power", 1.0)
	b.set("hp", 99)                # 借用一下，别让它在中途通关
	var n := 0
	for i in 20:
		f.set("_shock_cd", 0.0)
		b.set("_cd", 0.0)
		b.set("_hold", 0.0)
		var before: float = float(f.get("power"))
		hud.call("_do_shock")
		if float(f.get("power")) < before:
			n += 1
	teq("满电正好放 10 下", n, 10)
	tnear("放完正好空", float(f.get("power")), 0.0)
	# 没电了就放不出去（白幕也不该闪）
	f.set("_shock_cd", 0.0)
	eyes.get("_shock").color.a = 0.0
	hud.call("_do_shock")
	t("没电时白幕不闪", float(eyes.get("_shock").color.a) < 0.01)
	b.set("hp", 10)
	f.set("power", 1.0)
	f.set("_shock_cd", 0.0)
	await process_frame


# ================================================================ 补给
func _supply(f: Node) -> void:
	# ---- 不在补给点：一格都不该回
	f.call("enter", "corn_c")
	f.set("o2", 0.5)
	f.set("power", 0.5)
	t("走廊里吸不到氧", not bool(f.call("breathe", 1.0)))
	t("走廊里充不了电", not bool(f.call("charge", 1.0)))
	tnear("走廊里氧气没变", float(f.get("o2")), 0.5)
	tnear("走廊里电力没变", float(f.get("power")), 0.5)
	t("走廊不是补给点", not bool(f.call("is_supply")))

	# ---- 氧气室：0.05 秒回一格
	f.call("enter", "air")
	f.set("o2", 0.50)
	t("氧气室是补给点", bool(f.call("is_supply")))
	t("氧气室吸得到氧", bool(f.call("breathe", 0.05)))
	tnear("0.05 秒 = 回 1 格", float(f.get("o2")), 0.51)
	f.call("breathe", 0.50)        # 十格
	tnear("0.5 秒 = 回 10 格", float(f.get("o2")), 0.61)
	f.call("breathe", 60.0)
	tnear("氧气室能补满", float(f.get("o2")), 1.0)
	t("已经满了就吸不动", not bool(f.call("breathe", 1.0)))
	# 氧气室不能充电（用户令：氧气室就是氧气室）
	t("氧气室充不了电", not bool(f.call("charge", 1.0)))

	# ---- 楼梯间：半瓶点取消之后，西楼梯间什么都没有
	f.call("enter", "stw")
	f.set("o2", 0.20)
	t("西楼梯间吸不到氧", not bool(f.call("breathe", 1.0)))
	t("西楼梯间不是补给点", not bool(f.call("is_supply")))
	tnear("西楼梯间数值不变", float(f.get("o2")), 0.20)

	# ---- 充电室
	f.call("enter", "ste")
	f.set("power", 0.30)
	t("充电室是补给点", bool(f.call("is_supply")))
	t("充电室充得了电", bool(f.call("charge", 0.05)))
	tnear("0.05 秒 = 回 1 格电", float(f.get("power")), 0.31)
	f.call("charge", 60.0)
	tnear("充电室能充满", float(f.get("power")), 1.0)
	t("充电室吸不到氧", not bool(f.call("breathe", 1.0)))
	tnear("空到满 5 秒", 1.0 / (float(f.call("notch")) / float(f.call("tick"))), 5.0)
	f.call("enter", "lobby")
	f.set("o2", 1.0)


# ================================================================ 屋里的补给按钮
## 用户令 2026-09-10：「当玩家到达氧气室的时候场景会出现补充氧气的按钮
## 鼠标移动上去就可以补充 并且按钮上面会显示补充氧气 充电也一样」。
##
## 鼠标是**合成的**：Input.parse_input_event 一条 MouseMotion 到按钮正中。
## headless 下 DisplayServer 没有鼠标，`get_mouse_position()` 退回读 Input 那份，
## 所以这条路在无头下也走得通（f4_fill 每帧量的就是它）。
##
## **事件坐标是窗口坐标，不是画布坐标**：项目按 2560x1600 拉伸，而 headless 的
## 窗口只有 64x64 —— 直接把按钮的画布坐标塞进去，视口会再放大 40 倍，
## 鼠标落到几万像素外（第一版就这么一格都没回）。先过一遍 final transform。
func _mouse_to(p: Vector2) -> void:
	var w: Vector2 = root.get_final_transform() * p
	var e := InputEventMouseMotion.new()
	e.position = w
	e.global_position = w
	Input.parse_input_event(e)


## 进屋之后相机摆正（朝全景正中）、速度清零。**相机的转角会从上一间屋带过来**
## （floor2_player 进屋只重算限位不归位）—— 上一段测试把画面转到了头，
## 这一间的设备就在画外，滑过去等于追一个画外的点。玩家进门是朝前看的，照那个来。
func _face_front(f: Node) -> void:
	var cam := f.get_node_or_null(^"f4_player") as Camera2D
	if cam == null:
		return
	cam.position = Vector2(0.0, cam.position.y)
	var feel: Object = cam.get("_feel")
	if feel != null:
		feel.set("vel", Vector2.ZERO)
	cam.force_update_scroll()
	# **等两帧再读按钮位置**：process_frame 叫醒这个协程是在各节点 _process 之前，
	# 只等一帧的话 f4_fill 还没按新相机重摆按钮，读到的是上一帧（相机转走时）的位置，
	# 鼠标就滑向一个已经不在那儿的按钮 —— 第一版就这么扑空的
	await process_frame
	await process_frame


## 像人手那样滑过去：从当前位置分几步挪到 p，每步一帧。
## 一下子瞬移过去的话相机来不及转，测不到「滑进右边转头带」那种情况。
func _glide_to(from: Vector2, p: Vector2, steps := 10) -> void:
	for i in range(1, steps + 1):
		_mouse_to(from.lerp(p, float(i) / float(steps)))
		await process_frame
		await create_timer(0.02).timeout


func _fill_btn(f: Node, tb: Node) -> void:
	# **先把鼠标停在画面正中**：headless 下鼠标默认在 (0, 0) = 左边转头带里，
	# 相机会一路往左转，右边那两台设备就转出画外了
	var mid := root.get_visible_rect().size * 0.5
	_mouse_to(mid)
	await create_timer(0.3).timeout
	var fb: Node = f.get_node_or_null(^"hud/fill")
	t("hud 底下有补给按钮那一层", fb != null)
	if fb == null:
		return
	var btn: Button = fb.get_node_or_null(^"fill_btn") as Button
	t("那一层里有一颗按钮", btn != null)
	if btn == null:
		return
	# ---- 走廊：没有按钮
	f.call("enter", "corn_c")
	await process_frame
	t("走廊里没有补给按钮", not btn.visible)
	# ---- 氧气室：有「补充氧气」，挂在控制台上
	f.call("enter", "air")
	f.set("o2", 0.50)
	await process_frame
	await process_frame
	t("氧气室里有补给按钮", btn.visible)
	teq("是氧气那一种", String(fb.get("_kind")), "o2")
	teq("按钮上写的是「补充氧气」", btn.text, tr("F4_BTN_O2"))
	t("文案翻译出来了（不是 key）", btn.text != "" and not btn.text.begins_with("F4_"), btn.text)
	# 鼠标**不在**按钮上：一格都不回
	_mouse_to(btn.get_global_rect().position - Vector2(40, 40))
	await create_timer(0.3).timeout
	tnear("鼠标不在按钮上：氧气不回", float(f.get("o2")), 0.50)
	# 鼠标滑上去（从画面正中过去，会经过右边那条转头带）：0.05 秒一格
	_mouse_to(mid)
	await create_timer(0.2).timeout
	await _face_front(f)
	await _glide_to(mid, btn.get_global_rect().get_center())
	await create_timer(0.5).timeout
	var got := float(f.get("o2"))
	t("鼠标移上去就回氧（0.5 秒约 10 格）", got > 0.56 and got < 0.63, "%.2f" % got)
	t("正在回的时候 filling 是真的", bool(fb.get("filling")))
	t("压在按钮上时锁住转头（按钮不会从鼠标底下滑走）", bool(fb.call("blocks_look")))
	# 平板举起来：按钮收起来、不再回
	tb.call("raise")
	await create_timer(0.6).timeout
	var before := float(f.get("o2"))
	await create_timer(0.3).timeout
	t("平板举着：按钮收起来了", not btn.visible)
	tnear("平板举着：鼠标还在那儿也不回", float(f.get("o2")), before)
	# **先把鼠标挪开再放下平板** —— 反过来的话按钮一露出来又在鼠标底下，接着补
	_mouse_to(Vector2(-100, -100))
	tb.call("lower")
	await create_timer(0.5).timeout
	before = float(f.get("o2"))
	t("鼠标挪开之后不再锁转头", not bool(fb.call("blocks_look")))
	# ---- 充电室：「充电」
	f.call("enter", "ste")
	f.set("power", 0.30)
	await process_frame
	await process_frame
	t("充电室里有补给按钮", btn.visible)
	teq("是充电那一种", String(fb.get("_kind")), "power")
	teq("按钮上写的是「充电」", btn.text, tr("F4_BTN_PW"))
	_mouse_to(mid)
	await create_timer(0.2).timeout
	await _face_front(f)
	await _glide_to(mid, btn.get_global_rect().get_center())
	await create_timer(0.5).timeout
	var cam4 := f.get_node_or_null(^"f4_player") as Camera2D
	t("充电：滑进转头带之后按钮没从鼠标底下溜走", bool(fb.get("_hot")),
			"btn=%s mouse=%s cam=%s vis=%s" % [btn.get_global_rect(),
			btn.get_global_mouse_position(), cam4.position if cam4 else Vector2.ZERO, btn.visible])
	var pw := float(f.get("power"))
	t("鼠标移上去就充电", pw > 0.36 and pw < 0.43, "%.2f" % pw)
	# 氧气自己会一直掉（背着瓶子），这里只查它**没涨**
	t("充电室里氧气不涨", float(f.get("o2")) <= before + 0.0001,
			"%.3f <= %.3f" % [float(f.get("o2")), before])
	_mouse_to(Vector2(-100, -100))
	await process_frame
	f.set("power", 1.0)
	f.set("o2", 1.0)
	f.call("enter", "lobby")
	await process_frame


# ================================================================ 平板
func _tablet(f: Node, tb: Node) -> void:
	t("找得到平板", tb != null)
	if tb == null:
		return
	var host: Node = tb.get_parent()
	var up: Control = host.get_node_or_null(^"tab_raise") as Control
	var dn: Control = host.get_node_or_null(^"tab_lower") as Control
	t("底边有「举起」那条", up != null)
	t("底边有「收起」那条", dn != null)
	if up == null or dn == null:
		return
	t("收着时只露「举起」", up.visible and not dn.visible)
	# 两条**在同一个位置** —— 鼠标不用挪地方
	teq("两条横条位置一样", up.position, dn.position)
	# 贴底 = 离视口底边不到 200（16:10 时是 1600、2026-09-14 起 16:9 是 1440，按项目设置现读）
	var vh := float(ProjectSettings.get_setting("display/window/size/viewport_height", 1440))
	t("横条贴在屏幕底边", up.position.y > vh - 200.0, str(up.position.y))

	# ---- 碰一下就升起来（用户令：鼠标碰触触发）
	var y_out: float = float(tb.get("position").y)
	tb.call("_on_bar", true, up)
	await process_frame
	await create_timer(0.6).timeout
	teq("碰一下就举起来了", int(tb.get("state")), 2)   # S.IN
	var y_in: float = float(tb.get("position").y)
	t("是**上下**滑：从 y=%d 升到 y=%d" % [y_out, y_in], y_in < y_out - 500.0)
	t("举着的时候不许转头", bool(tb.call("blocks_look")))
	t("举着时只露「收起」", dn.visible and not up.visible)

	# ---- 刚露出来的那条要先武装：没武装碰它不该有反应
	var armed: Dictionary = tb.get("_armed")
	armed[dn] = false
	tb.call("_on_bar", false, dn)
	teq("没武装的横条碰不动", int(tb.get("state")), 2)
	armed[dn] = true
	tb.call("_on_bar", false, dn)
	await create_timer(0.5).timeout
	teq("武装之后碰一下就收下去", int(tb.get("state")), 0)   # S.OUT

	# ---- 3 个 tab（2026-09-10 用户令「补给页面按钮删掉」：补给 tab 拆了）
	var tabs: Array = tb.get("_tabs")
	teq("3 个 tab（帮助 / 数据 / 交付）", tabs.size(), 3)
	teq("默认停在「数据」", int(tb.get("tab")), 1)
	tb.call("_pick", 0)
	teq("切得到「帮助」", int(tb.get("tab")), 0)
	tb.call("_pick", 2)
	teq("切得到「交付」", int(tb.get("tab")), 2)
	t("平板上没有补给板了", tb.get("_fill_o2") == null and tb.get("_fill_pw") == null)
	tb.call("_pick", 1)

	# ---- tab 文案不是空的（memory/ui-text-label-i18n：界面文字都走 Label+tr）
	for i in tabs.size():
		var b: Button = tabs[i]
		t("tab %d 有字" % i, b.text != "" and not b.text.begins_with("F4_"),
				b.text)
	var cap: Label = up.get_node_or_null(^"cap") as Label
	t("「举起」那条有字", cap != null and cap.text != ""
			and not cap.text.begins_with("F4_"), cap.text if cap else "<null>")
	# ---- TAB 收放平板（用户令 2026-09-12「4楼的收起放下平板保留tab」）。
	# 横条上那行字写着「举起平板 / TAB」—— 字和键必须对得上，2026-09-04 删了键之后这儿曾经对不上。
	t("横条上那行字里写着 TAB", cap != null and cap.text.contains("TAB"), cap.text if cap else "<null>")
	tb.call("lower")
	await create_timer(0.5).timeout
	await _tab_key()
	await create_timer(0.6).timeout
	var up_ok := int(tb.get("state")) == 2                    # S.IN
	await _tab_key()
	await create_timer(0.6).timeout
	t("按 TAB 举起来、再按一下收回去", up_ok and int(tb.get("state")) == 0, "state %d" % int(tb.get("state")))


## 往视口塞一下 TAB（走 _input 那条路，跟真按一样）
func _tab_key() -> void:
	# 这个脚本本身就是 SceneTree（`-s` 跑的），所以是 `root` / `process_frame`，不是 get_tree() 那一套
	for down in [true, false]:
		var e := InputEventKey.new()
		e.keycode = KEY_TAB
		e.physical_keycode = KEY_TAB
		e.pressed = down
		root.push_input(e)
		await process_frame


# ================================================================ 云雀
func _echo(f: Node, tb: Node) -> void:
	f.set("power", 1.0)
	tb.set("_cd", 0.0)
	# 收着的时候放不出去
	t("平板收着放不了云雀", not bool(tb.call("ping")))
	tnear("放不出去就不扣电", float(f.get("power")), 1.0)
	# 举起来
	tb.call("raise")
	await create_timer(0.6).timeout
	tb.set("_cd", 0.0)
	t("举着能放云雀", bool(tb.call("ping")))
	tnear("云雀不扣电", float(f.get("power")), 1.0)
	t("放完在冷却", not bool(tb.call("ping")))
	# **电池空了照样放得出去** —— 找它也不要钱
	tb.set("_cd", 0.0)
	f.set("power", 0.0)
	t("没电也放得了云雀", bool(tb.call("ping")))
	f.set("power", 1.0)
	tb.call("lower")
	await create_timer(0.5).timeout


# ================================================================ 工钱
## 豹拉的 AI（用户令 2026-09-04：「每 2+0.4*hp 秒移动到自己身边的随机房间
## 或者走廊；如果和玩家是一个房间那么显示豹子在那个房间的动画；
## 被电后直接走到除了电梯外的任意节点」）。
func _ai(f: Node, b: Node) -> void:
	var hunt: Node = f.get_node_or_null(^"hunt")
	t("找得到 hunt", hunt != null)
	if hunt == null or b == null:
		return
	# ---- 底数 = 3 + 0.4 x HP（用户令 2026-09-04 二改）
	for hp in [10, 5, 1]:
		b.set("hp", hp)
		tnear("HP %d -> 底数 %.1f 秒" % [hp, 3.0 + 0.4 * hp],
				float(hunt.call("base_time")), 3.0 + 0.4 * float(hp))
	# ---- 再乘一个 [1.0, 2.0] 的**浮点**随机数，每走一格重摇
	b.set("hp", 10)
	var base: float = float(hunt.call("base_time"))
	var lo := 9e9
	var hi := -9e9
	var frac := {}
	for i in 400:
		hunt.call("_roll")
		var v: float = float(hunt.call("step_time"))
		lo = minf(lo, v)
		hi = maxf(hi, v)
		frac[snappedf(v / base, 0.1)] = true
	t("摇出来的间隔不低于底数", lo >= base - 0.001, "%.3f < %.3f" % [lo, base])
	t("摇出来的间隔不超过两倍", hi <= base * 2.0 + 0.001,
			"%.3f > %.3f" % [hi, base * 2.0])
	# 真的散得开：400 次至少要摸到 1.0x 和 2.0x 两头附近
	t("摇得到接近 1 倍", lo < base * 1.05, "最小 %.2f 倍" % (lo / base))
	t("摇得到接近 2 倍", hi > base * 1.95, "最大 %.2f 倍" % (hi / base))
	# **是浮点不是整数**：只有 1 和 2 的话倍数只会有 2 档
	t("是 rand(1.0,2.0) 不是 1 或 2（400 次落了 %d 档）" % frac.size(),
			frac.size() > 5, str(frac.size()))
	# ---- 走的是**邻屋**，而且不去电梯
	f.call("enter", "lobby")
	for i in 30:
		var here := String(b.get("room"))
		hunt.call("_step")
		var to := String(b.get("room"))
		if not (f.call("neighbours", here) as Array).has(to):
			t("第 %d 步走到了不相邻的屋" % i, false, "%s -> %s" % [here, to])
			return
		if to == "ele":
			t("第 %d 步走进了电梯间" % i, false)
			return
	t("30 步全是走到相邻的屋", true)
	t("30 步一次都没进电梯间", true)
	# ---- 同屋才现身（用户令那一句）
	f.call("enter", "corn_c")
	b.call("move_to", "corn_c", Vector2(0.0, 2.4), 0.0)
	t("跟你同屋就现身", b.visible)
	b.call("move_to", "rack1", Vector2(0.0, 2.4), 0.0)
	t("不同屋就藏起来", not b.visible)
	# ---- 被电之后：**落到任意一间屋**，不是走一格
	var seen := {}
	for i in 40:
		b.call("move_to", "corn_c", Vector2(0.0, 2.4), 0.0)
		hunt.call("_teleport")
		var to := String(b.get("room"))
		if to == "ele":
			t("被电之后落进了电梯间", false)
			return
		seen[to] = true
	t("被电之后不会落进电梯间", true)
	# 40 次落点应该散得开 —— 只走一格的话最多 4 间
	t("被电之后是落到任意节点（40 次落了 %d 间屋）" % seen.size(),
			seen.size() > 8, str(seen.size()))
	f.call("enter", "lobby")


## 交付（用户令 2026-09-04：「添加一个 tab 交付按钮，页面只有交付两个字，
## 点击后如果豹子 hp = 0 那么就直接切换场景到胜利打钱画面」）。
##
## **不能真按下去** —— 按成了会切场景，后面的检查全没了。所以这儿查的是
## `can_deliver()` 这道闸门本身，以及那颗键跟着它灰不灰。
func _deliver(f: Node, tb: Node, b: Node) -> void:
	var btn: Button = tb.get("_btn_deliver")
	t("平板上有「交付」键", btn != null)
	if btn != null:
		t("「交付」键上只有那两个字",
				btn.text != "" and not btn.text.begins_with("F4_"), btn.text)
	# ---- 豹拉还没倒：交不了
	b.set("hp", 3)
	t("HP 还剩就交不了", not bool(f.call("can_deliver")))
	t("HP 还剩时 deliver() 什么都不做", not bool(f.call("deliver")))
	# ---- 电倒了：交得了
	b.set("hp", 0)
	t("HP 归零就能交", bool(f.call("can_deliver")))
	# 电倒之后它不该还在满层跑
	var hunt: Node = f.get_node_or_null(^"hunt")
	if hunt != null:
		var where := String(b.get("room"))
		hunt.call("_process", 99.0)
		teq("电倒之后它不动了", String(b.get("room")), where)
	# ---- 瘫痪之后：**从画面上消失 + 云雀探不到**（用户令 2026-09-04）
	b.set("hp", 0)
	b.call("move_to", String(f.get("room")), Vector2(0.0, 2.4), 0.0)
	t("瘫痪之后同屋也看不见它", not b.visible)
	# 抽搐放完那一下也得藏起来（走的是另一条路）
	b.set("visible", true)
	b.call("_after_shock")
	t("抽搐放完就消失", not b.visible)
	# 云雀：放得出去，但回来是空的
	var tb2: Node = f.get_node_or_null(^"hud_top/tablet")
	tb2.call("raise")
	tb2.set("state", 2)               # S.IN，别等 tween
	tb2.set("_cd", 0.0)
	t("瘫痪之后云雀照样放得出去", bool(tb2.call("ping")))
	teq("但什么都探不到", String(tb2.get("_found")), "")
	# 没瘫的时候照样探得到
	b.set("hp", 5)
	b.set("room", "cell2")
	tb2.set("_cd", 0.0)
	tb2.call("ping")
	teq("没瘫的时候探得到", String(tb2.get("_found")), "cell2")
	tb2.set("state", 0)
	b.set("hp", 0)
	# ---- 电满 10 次**不再**自动通关（上一版是当场跳胜利页）
	t("电倒不会自己跳胜利页", not bool(f.get("_over")))
	# ---- 交付那一下要有电击的画面和声音（用户令：「交付电击功能和音效」）
	var eyes: Node = f.get_node_or_null(^"eyes")
	t("交付会走电击那套", f.has_method(&"_finish_deliver") and eyes != null
			and eyes.has_method(&"shock"))
	t("电击声挂在幕上", eyes != null and eyes.get("_sfx") != null
			and (eyes.get("_sfx") as AudioStreamPlayer).stream != null)
	b.set("hp", 10)
	b.set("visible", false)


## 电梯 = 出口（用户令 2026-09-04 二改：「电梯房这个地方不再需要，
## 点击直接回 start 4 楼」）。
##
## **必须放在最后一项**：`leave()` 会先淡黑 0.32 秒再 `change_scene_to_file`。
## 这儿只查它**同步**做了什么（立旗、写 Global.board_from、没走进那间屋），
## 查完 `_done()` 立刻 `quit()` —— 那个 await 永远等不到，场景不会真被切掉。
func _lift(f: Node) -> void:
	t("电梯是出口", bool(f.call("is_exit", "ele")))
	t("别的屋不是出口", not bool(f.call("is_exit", "lobby"))
			and not bool(f.call("is_exit", "ste")))
	# 豹拉不许藏进电梯间 —— 那是个玩家走不到的位置
	var hunt: Node = f.get_node_or_null(^"hunt")
	t("找得到 hunt", hunt != null)
	if hunt != null:
		t("豹拉不进电梯间", bool(hunt.call("_closed", "ele")))
		t("豹拉照常进别的屋", not bool(hunt.call("_closed", "cell2")))
		var open: Array = hunt.call("_open", "lobby")
		t("交接班室的可去邻屋里没有电梯", not open.has("ele"), str(open))
		t("交接班室还通北通道 中", open.has("corn_c"), str(open))
	# 出口那颗门按钮永远全亮
	f.call("enter", "lobby")
	var doors: Node = f.get_node_or_null(^"hud/doors")
	var btn: Node = doors.get_node_or_null(^"to_ele") if doors else null
	t("交接班室里有通电梯的那颗按钮", btn != null)
	if btn != null:
		t("那颗按钮记着自己是出口", bool(btn.get_meta(&"exit", false)))
	# 屏外那颗「下班」键删掉了（现在是点门）
	var hud: Node = f.get_node_or_null(^"hud_top/panel")
	t("屏外不再有「下班」键", hud.get_node_or_null(^"leave") == null)
	# 点电梯：**不走进那间屋**，直接置好回程标记
	#
	# **autoload 要走节点路径拿，不能直接写 `Global`**：这个脚本是
	# `--script` 起的 SceneTree，编译时机比 autoload 注册早，
	# 直接写标识符会 "Compile Error: Identifier not found: Global"。
	# （场景里的脚本没这个问题 —— 它们是场景加载时才编译的。）
	var g: Node = root.get_node_or_null(^"/root/Global")
	t("拿得到 Global", g != null)
	if g == null:
		return
	g.set("board_from", "")
	f.call("go", "ele")
	teq("点电梯不会走进电梯间", String(f.get("room")), "lobby")
	# 空手回电梯要先问一句「确定下班？」（2026-09-0x 加的 ask_leave），
	# 按「直接下班」才真的走、才标轿厢。这条原来直接查 board_from，
	# 那一步加进来之后就过期了（2026-09-09 扫描时记下的那一项）。
	var ask: Node = f.get_node_or_null(^"hud_top/panel/ask")
	t("点电梯先弹「确定下班？」", ask != null)
	teq("还没确认：轿厢不标", String(g.get("board_from")), "")
	var hudp: Node = f.get_node_or_null(^"hud_top/panel")
	if hudp != null:
		hudp.call("_on_ask", true)
	teq("按「直接下班」之后把轿厢标到 4F", String(g.get("board_from")), "4F")


## 两个冷却（用户令 2026-09-04：「云雀冷却 3 秒足以，闪光冷却 1 秒」）。
##
## **不读常量读实测值**：`CD` 是 const，而 `Object.get()` 读不到 const
## （只读得到 var）—— 读了会拿到 null、转成 0.0，测试假过。
## 所以真放一发再量剩余冷却。
func _rates(f: Node, tb: Node) -> void:
	var fl: Node = f.get_node_or_null(^"flash_light")
	tnear("闪光灯冷却 1 秒", float(fl.get("recharge")), 1.0)
	f.set("power", 1.0)
	tb.call("raise")
	await create_timer(0.6).timeout
	tb.set("_cd", 0.0)
	t("放得出云雀", bool(tb.call("ping")))
	tnear("云雀冷却 3 秒", float(tb.get("_cd")), 3.0, 0.1)
	tb.call("lower")
	await create_timer(0.5).timeout


func _pay(f: Node) -> void:
	teq("工钱下限 100", int(f.get("PAY_MIN")), 100)
	teq("工钱上限 200", int(f.get("PAY_MAX")), 200)
	t("胜利页接着", ResourceLoader.exists(String(f.get("WIN_SCENE"))))
	t("失败页接着", ResourceLoader.exists(String(f.get("FAIL_SCENE"))))


func _done() -> void:
	print("")
	print("================ 4F 自检 ================")
	print("通过 %d 项" % ok)
	if bad.is_empty():
		print("全部通过")
	else:
		print("!! 挂了 %d 项：" % bad.size())
		for b in bad:
			print("   - " + b)
	quit(0 if bad.is_empty() else 1)
