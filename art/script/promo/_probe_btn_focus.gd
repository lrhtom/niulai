extends Node

## 探针：**按钮不许被空格 / 回车按到**（用户令 2026-09-12「空格会把上次点的按钮再按一遍 修复」）
##
##     python art/script/gdlock.py -- python art/script/run_isolated.py \
##         res://art/script/promo/_probe_btn_focus.tscn --headless --audio-driver Dummy
##
## **走 run_isolated**：这里面要实例化 `gate` / `main` / 楼层那一堆场景，
## 它们开局会读存档、有的还会写（memory/probe-deleted-user-save：碰 user:// 的探针
## 一律换 APPDATA 跑沙箱）。
##
## ## 查什么
##
##   闸在不在      `BtnFocus` 这个 autoload 装上了、而且**真的改过东西**（fixed > 0）
##   扫全树        每个场景里**每一颗** BaseButton 都是 FOCUS_NONE
##   真喂键        `grab_focus()` -> 塞一下空格 / 回车 -> `pressed` 信号**不许**响
##   留口子        `set_meta("keep_focus")` 的那一颗不会被动
##   运行时生成的  楼层的门按钮是按 rooms.json 现建的，进屋之后再扫一遍
##
## ## ★ 断言**扫全树**，不列名字
##
## 列名字的断言对以后新加的按钮永远是绿的 —— 那种断言等于没有，
## 而这个坑恰恰是"下一个加按钮的人不会记得"的那一类
## （memory/button-space-focus-bug）。
##
## ## 怎么确认这个探针真的在测
##
## 把 `code/btn_focus.gd` 的 `fix()` 改成直接 `return false`（= 闸没装），
## 这里会红一大片（2026-09-12 这么验过）。

## 要走一遍的场景。**玩家会去的都在这儿**
const SCENES := [
	"res://gate.tscn",
	"res://start.tscn",
	"res://main.tscn",
	"res://floor_scene/floor2.tscn",
	"res://floor_scene/fix_room.tscn",
	"res://floor_scene/f3/floor3.tscn",
	"res://floor_scene/f3/wolf_fix.tscn",
	"res://floor_scene/f4/floor4.tscn",
	"res://floor_scene/f5/floor5.tscn",
	"res://floor_scene/f5/dream_you_are_niulai_ma.tscn",
	"res://floor_scene/f6/floor6.tscn",
	"res://floor_scene/b2.tscn",
	"res://floor_scene/b2_void.tscn",
	"res://floor_scene/boss/agent_boss.tscn",
	"res://floor_scene/boss/boss_fail.tscn",
	"res://niulai_os.tscn",
	"res://fnaf_engine.tscn",
	"res://custom_night.tscn",
	"res://help_pre.tscn",
	"res://promotion.tscn",
	"res://shift_win.tscn",
	"res://shift_fail.tscn",
	"res://shift_over.tscn",
	"res://game_over.tscn",
	"res://you_win_demo.tscn",
	"res://power_out.tscn",
	"res://ending/prison.tscn",
	"res://ending/opinion.tscn",
	"res://ending/missing.tscn",
	"res://ending/boom.tscn",
	"res://ending/you are boss.tscn",
]
## 每个场景真喂几颗键（全喂太慢，一百六十来颗要好几分钟）
const FEED_N := 3

const TIMEOUT := 480.0
var _ok := 0
var _bad := 0
var _ms0 := 0
var _total := 0


func _ready() -> void:
	_ms0 = Time.get_ticks_msec()
	_run()


func _process(_dt: float) -> void:
	if Time.get_ticks_msec() - _ms0 > TIMEOUT * 1000.0:
		printerr("[btnfocus] 超时")
		get_tree().quit(2)


func _check(what: String, ok: bool, note := "") -> void:
	if ok:
		_ok += 1
		print("  ok   %s%s" % [what, ("  (" + note + ")") if not note.is_empty() else ""])
	else:
		_bad += 1
		print("  BAD  %s%s" % [what, ("  (" + note + ")") if not note.is_empty() else ""])


func _run() -> void:
	print("[btnfocus] ---- 闸本身")
	var gate: Node = get_node_or_null(^"/root/BtnFocus")
	_check("BtnFocus 这个 autoload 装上了", gate != null)
	if gate == null:
		printerr("!! project.godot 的 [autoload] 里没有 BtnFocus，后面没法查")
		get_tree().quit(1)
		return
	_check("只翻「还是默认值」的：显式设过 FOCUS_CLICK 的不动", _keeps_click(gate))
	_check("留了口子：set_meta(\"keep_focus\") 的不动", _keeps_meta(gate))
	# **阳性对照**：先证明"喂键"这套真的测得出来，再谈别的按钮喂不动。
	# 没有这一条的话，后面那一堆"没被按到"可能只是因为我这儿根本没把键喂进去
	# （2026-09-12 就是这样：把闸关掉之后结构断言红了一片，喂键那几条却全绿）。
	await _control()

	print("[btnfocus] ---- 一个场景一个场景扫")
	for path: String in SCENES:
		await _scene(gate, path)

	print("[btnfocus] ---- 运行时生成的门按钮")
	await _doors(gate)

	print("")
	print("一共扫了 %d 颗按钮" % _total)
	_check("这道闸真的在干活（改过的颗数 > 0）", int(gate.get(&"fixed")) > 0,
			"改过 %d 颗" % int(gate.get(&"fixed")))
	if _bad == 0:
		print("通过 %d 项" % _ok)
		print("全部通过")
		get_tree().quit(0)
	else:
		printerr("通过 %d 项，**%d 项没过**" % [_ok, _bad])
		get_tree().quit(1)


## 显式设过 FOCUS_CLICK 的按钮不许被改成 NONE ——
## 引擎沙盒里那几处文本输入框靠的就是这个（虽然它们不是 BaseButton，规矩要对）
func _keeps_click(gate: Node) -> bool:
	var b := Button.new()
	b.focus_mode = Control.FOCUS_CLICK
	add_child(b)
	var keep := b.focus_mode == Control.FOCUS_CLICK
	b.queue_free()
	return keep


func _keeps_meta(gate: Node) -> bool:
	var b := Button.new()
	b.set_meta(&"keep_focus", true)
	add_child(b)
	var keep := b.focus_mode == Control.FOCUS_ALL
	b.queue_free()
	return keep


## 阳性对照：造一颗**留着焦点**的按钮，抢焦点、喂空格，它**必须**被按到。
## 这一条绿了，后面"真按钮喂不动"才说明问题。
func _control() -> void:
	var b := Button.new()
	b.set_meta(&"keep_focus", true)     # 绕开那道闸，留着 FOCUS_ALL
	b.text = "probe"
	b.size = Vector2(120, 40)
	var lay := CanvasLayer.new()
	add_child(lay)
	lay.add_child(b)
	await get_tree().process_frame
	await get_tree().process_frame
	var hit := await _feed(b)
	_check("阳性对照：留着焦点的按钮**确实**会被空格按到", not hit.is_empty(),
			("被%s按到了" % hit) if not hit.is_empty() else "**一点反应都没有 —— 说明这套喂键根本没喂进去，下面那些「没被按到」不算数**")
	lay.queue_free()
	await get_tree().process_frame


func _all(n: Node, out: Array[BaseButton]) -> void:
	if n is BaseButton:
		out.append(n as BaseButton)
	for c in n.get_children():
		_all(c, out)


func _scene(gate: Node, path: String) -> void:
	var ps := load(path) as PackedScene
	if ps == null:
		_check("%s 加载得了" % path.get_file(), false)
		return
	var sc: Node = ps.instantiate()
	add_child(sc)
	await get_tree().process_frame
	await get_tree().process_frame
	var btns: Array[BaseButton] = []
	_all(sc, btns)
	_total += btns.size()
	var bad: Array[String] = []
	for b: BaseButton in btns:
		if b.focus_mode != Control.FOCUS_NONE:
			bad.append(String(b.name))
	_check("%-34s %3d 颗，一颗都拿不到焦点" % [path.get_file(), btns.size()],
			bad.is_empty(), ", ".join(bad.slice(0, 6)))
	# 真喂一下键：挑前几颗能用的
	var fed := 0
	for b: BaseButton in btns:
		if fed >= FEED_N:
			break
		if b.disabled or not b.is_visible_in_tree():
			continue
		fed += 1
		var hit := await _feed(b)
		if not hit.is_empty():
			_check("%s / %s 被%s按到了" % [path.get_file(), b.name, hit], false)
	sc.queue_free()
	await get_tree().process_frame


## 抢焦点 -> 塞空格 / 回车 -> 看 `pressed` 响没响。返回被哪个键按到了（空 = 没事）
func _feed(b: BaseButton) -> String:
	# **`hit` 必须是个数组**：GDScript 的 lambda 捕获局部变量是**按值**的，
	# 写成 `var hit := ""` + `func(): hit = "?"` 的话，闭包改的是它自己那一份副本，
	# 外面永远读到空 —— 于是"所有按钮都喂不动"，阳性对照也绿不了。
	# 2026-09-12 在这儿卡了三轮：先怀疑 headless 的显示驱动、又怀疑 push_input
	# 的入口，最后是拿一个独立的小脚本（那边用的是数组）对出来的。
	var hit: Array[String] = [""]
	var f := func() -> void: hit[0] = "?"
	b.pressed.connect(f)
	b.grab_focus()
	# **抢完焦点要等一帧**。不等的话 `has_focus()` 还是假，键喂进去没人接 ——
	# 表现是"所有按钮都喂不动"，连阳性对照都绿不了（2026-09-12 就卡在这儿）。
	await get_tree().process_frame
	for spec: Array in [[KEY_SPACE, "空格"], [KEY_ENTER, "回车"]]:
		hit[0] = ""
		for down in [true, false]:
			var e := InputEventKey.new()
			e.keycode = int(spec[0])
			e.physical_keycode = int(spec[0])
			e.pressed = down
			get_viewport().push_input(e)
			await get_tree().process_frame
		if not hit[0].is_empty():
			b.pressed.disconnect(f)
			return String(spec[1])
	b.pressed.disconnect(f)
	return ""


## 楼层的门按钮是**进屋之后按 rooms.json 现建的**，`.tscn` 里一颗都没有。
## 所以要真的走进去几间屋再扫 —— 这条正是"改 .tscn 盖不住"的那一半。
func _doors(gate: Node) -> void:
	for spec: Array in [
			["res://floor_scene/f5/floor5.tscn", 4],
			["res://floor_scene/f6/floor6.tscn", 3],
			["res://floor_scene/f5/dream_you_are_niulai_ma.tscn", 3]]:
		var path := String(spec[0])
		var sc: Node = (load(path) as PackedScene).instantiate()
		add_child(sc)
		await get_tree().process_frame
		await get_tree().process_frame
		var made := 0
		var bad: Array[String] = []
		if sc.has_method(&"rooms") and sc.has_method(&"enter"):
			var ids: Array = (sc.call(&"rooms") as Dictionary).keys()
			for i in mini(int(spec[1]), ids.size()):
				sc.call(&"enter", String(ids[i]))
				await get_tree().process_frame
				await get_tree().process_frame
				var btns: Array[BaseButton] = []
				_all(sc, btns)
				made += btns.size()
				for b: BaseButton in btns:
					if b.focus_mode != Control.FOCUS_NONE:
						bad.append(String(b.name))
		_total += made
		_check("%-34s 走 %d 间屋，现建的 %d 颗也都拿不到焦点"
				% [path.get_file(), int(spec[1]), made],
				bad.is_empty() and made > 0, ", ".join(bad.slice(0, 6)))
		sc.queue_free()
		await get_tree().process_frame
