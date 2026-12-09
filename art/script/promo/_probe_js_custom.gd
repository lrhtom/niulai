extends Node2D

## 探针：**自定义夜里每一只跳杀会不会崩**
##
##     Godot --headless --path <项目> art/script/promo/_probe_js_custom.tscn
##
## 用户令 2026-09-09：「检测玩具在自定义夜跳杀会不会导致崩溃」「全部都检测一遍」。
##
## ## 为什么自定义夜要单独测一遍
##
## 正片那条路 `start_night(n)` 会**按夜数表**把六只的速度摆好；自定义夜把
## `Global.custom_night` 打成 true，`set_toy_speed()` 直接 return ——
## 于是速度是**玩家在那一屏写进 Global 的**，而且：
##
##   · 六只可以**同时**全开到 20（正片里第 1 夜只有两只在动）；
##   · 牛来可以是**成年体**（`niulai_up()`，换一整套贴图 + 另一条走位）；
##   · 牛牛爸可以**没买**（那一行在自定义夜是锁着的，但 `Global.father_speed`
##     是上一把留下来的值，不会自己归零）。
##
## 这三件事在正片里都碰不到，所以正片跑通不代表自定义夜跑通。
##
## ## 怎么算「崩」
##
## GDScript 的运行时错误**不会让进程退出**，只往 stderr 打一行 `SCRIPT ERROR`。
## 所以这个探针分两层：
##
##   1. **这儿**只验行为：跳杀播完没有、有没有落到 `game_over.tscn`、
##      钟停没停。行为不对说明那条路断了。
##   2. **外面那层**（跑它的命令）把 stderr 里的 `SCRIPT ERROR` / `Cannot call
##      method` 抓出来，按下面打的 `>>> case` 标记归到某一格上。
##      这一层才抓得到"能跑完但一路在报错"那种。
##
## 两层都要，缺一层就会漏：只看行为的话，`Cannot call method 'xxx' on a null
## value` 那类错误照样能走到 game_over（协程 return 掉而已）。
##
## ## 探针**自己不能是 current_scene**
##
## 跳杀最后一句是 `change_scene_to_file("res://game_over.tscn")`，它会把
## `current_scene` 整个换掉。探针要是 current_scene，第一格跑完自己就没了。
## 所以照老规矩：`_ready` 里把自己复制一份挂到 `get_tree().root` 底下当
## `runner`，那一份是 current_scene 的**兄弟**，换场景动不到它。
##
## ## 不碰玩家的存档
##
## `PlayersData.slot = SCRATCH`(9)，写的是 `user://save_9.json` ——
## 游戏里不存在的位（memory/probe-deleted-user-save）。
## 这一格尤其要紧：下面要往存档里写「买了牛牛爸」「开了牛来升级系统」。

const MAIN := "res://main.tscn"
const OVER := "res://game_over.tscn"
const POWER_OUT := "res://power_out.tscn"

## 探针专用存档位，见文件头。
const SCRATCH := 9

## 一段跳杀有多长：16 帧 / 24 fps + 0.4 秒定格 ≈ 1.07 秒。
## **各家的 JS_* 常量都一样**，但这里不去读它们 —— 读了就等于假设
## 六个文件永远同步。给一个够宽的上限，超时算失败。
const JS_SECS := 3.0
## 场景换完 + 各家 `_ready` 跑完要等多久。
const SETTLE := 1.0
const TIMEOUT := 520.0

## 六只在场景里叫什么名字（`find_child` 找）。
##
## **按节点名找，不按路径**：值班室那几个节点被挪过两次层级
## （各家 `_jumpscare_node()` 的注释里记着这件事）。
const TOYS := {
	"toy1": "toy1",
	"cats": "cats",
	"wolf": "wolf",
	"mama_caw": "mama_caw",
	"cow_father": "cow_father",
}

var _ok := 0
var _bad := 0
var _case := ""


func _ready() -> void:
	if name != "runner":
		var r := Node2D.new()
		r.name = "runner"
		r.set_script(get_script())
		get_tree().root.add_child.call_deferred(r)
		get_tree().create_timer(TIMEOUT).timeout.connect(func() -> void:
			print("[js] TIMEOUT")
			get_tree().quit(2))
		return
	_use_scratch()
	_run()


func _exit_tree() -> void:
	if name == "runner":
		_wipe()


# ---------------------------------------------------------------- 存档隔离
func _use_scratch() -> void:
	_wipe()
	PlayersData.slot = SCRATCH
	PlayersData.data = PlayersData.DEFAULT.duplicate(true)
	PlayersData.save_data()
	print("[js] 用 %d 号位跑：%s" % [SCRATCH, PlayersData.slot_path(SCRATCH)])


## 幂等；删的是玩家永远看不到的文件。
func _wipe() -> void:
	# 正本 + .tmp/.bak/.broken 一起删（players_data.slot_files，2026-09-11）
	for p: String in PlayersData.slot_files(SCRATCH):
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(p))


# ---------------------------------------------------------------- 断言
func _check(what: String, cond: bool, extra := "") -> void:
	if cond:
		_ok += 1
		print("  ok   %-46s %s" % [what, extra])
	else:
		_bad += 1
		print("  错!  %-46s %s" % [what, extra])


## 打一个分格标记。**外面那层按它把 stderr 的报错归位**，见文件头。
func _mark(nm: String) -> void:
	_case = nm
	print("[js] >>> case %s" % nm)


func _wait(secs: float) -> void:
	await get_tree().create_timer(secs).timeout


func _scene() -> String:
	var cur := get_tree().current_scene
	return cur.scene_file_path if cur != null else ""


# ============================================================================
#  摆场：一夜自定义、六只全开到 20
# ============================================================================
## `opts` 里认三个键：`adult`（牛来升级系统开着）、`papa`（买了牛牛爸）、
## `power`（把电量摆到快没）。
##
## **顺序照抄 `custom_night.gd::_on_start()`**：先写六个速度、再打
## `custom_night` 标记、再 `start_night(1)`、最后写挂。
## 顺序换了就不是玩家实际走的那条路了 —— 尤其 `start_night()` 开头会把
## `cheat` 全清零，写挂必须在它后面。
func _setup(opts: Dictionary) -> void:
	PlayersData.data = PlayersData.DEFAULT.duplicate(true)
	PlayersData.data["night"] = 1
	# 牛来升级系统要**买了 + 开着**才算数（`Global.niulai_up()`）。
	PlayersData.data["niulai"] = bool(opts.get("adult", false))
	PlayersData.data["niulai_on"] = bool(opts.get("adult", false))
	PlayersData.data["papa"] = bool(opts.get("papa", false))
	PlayersData.save_data()

	# ---- custom_night.gd 的 _apply()：六个速度全拉满
	var v: float = float(Global.MAX_SPEED)
	Global.toy1_speed = v
	Global.cats_speed = v
	Global.wolf_speed = v
	Global.mama_speed = v
	Global.snack_speed = v
	Global.father_speed = v
	Global.custom_night = true
	Global.start_night(1)
	# start_night() 会把六个速度**留着不动**（custom_night 为真时
	# `set_toy_speed()` 直接 return），这一条正是这个探针要覆盖的分支。
	Global.cheat["countless_power"] = false


## 换到值班室，等它站稳。
func _enter_main() -> void:
	get_tree().change_scene_to_file(MAIN)
	await _wait(SETTLE)


# ============================================================================
func _run() -> void:
	print("[js] 自定义夜 · 六只全开 %d · 逐只跳杀" % int(Global.MAX_SPEED))

	await _one("niulai", "toy1", {})
	await _one("niulai_adult", "toy1", {"adult": true})
	await _one("cats", "cats", {})
	await _one("wolf", "wolf", {})
	await _one("mama_caw", "mama_caw", {})
	await _one("cow_father_bought", "cow_father", {"papa": true})
	# **没买牛牛爸但速度是满的** —— 自定义夜那一行是锁着的，可 Global 里
	# 那个值是上一把留下来的，不会自己归零。正片里碰不到这个组合。
	await _one("cow_father_unbought", "cow_father", {"papa": false})
	await _two()
	await _no_sound()
	await _soak()
	await _adult_door()
	await _auto_kill()
	await _power_out()

	print("[js] === %d 通过 / %d 失败 ===" % [_ok, _bad])
	_wipe()
	get_tree().quit(0 if _bad == 0 else 1)


## 一只：进值班室 -> 调它的 `jumpscares()` -> 等 -> 看落到哪一屏。
func _one(nm: String, node_name: String, opts: Dictionary) -> void:
	_mark(nm)
	_setup(opts)
	await _enter_main()
	var cur := get_tree().current_scene
	_check("%s：进得了值班室" % nm, _scene() == MAIN, _scene())
	if cur == null:
		return
	var toy := cur.find_child(node_name, true, false)
	_check("%s：场景里找得到 %s" % [nm, node_name], toy != null)
	if toy == null:
		return
	_check("%s：身上有 jumpscares()" % nm, toy.has_method("jumpscares"))
	if not toy.has_method("jumpscares"):
		return
	# 成年体那一格顺手确认这一夜真的算升级体 —— 不然测的还是童体那条路。
	if bool(opts.get("adult", false)):
		_check("%s：这一夜算升级体" % nm, Global.niulai_up())
		_check("%s：toy1.adult 也跟上了" % nm, bool(toy.get("adult")))

	toy.call("jumpscares")
	await _wait(JS_SECS)
	_check("%s：落到结算屏" % nm, _scene() == OVER, _scene())
	# 跳杀里把钟停了 —— 不停的话结算屏上那个"几点死的"会自己往前走。
	_check("%s：钟停了" % nm, not Global.running)


## **两只在同一帧一起跳杀。**
##
## 这是这条线上唯一一个真的崩过的形状（2026-09-06 各家注释里记着）：
## 先跑完的那只 `change_scene_to_file` 把整棵主场景拆掉，另一只正好在
## "已摘出场景树、还没真正 free" 那个窗口里醒来，最后一句就是对着 null 调，
## 报 `Cannot call method 'change_scene_to_file' on a null value`。
##
## 自定义夜把六只全开到 20，撞在同一帧的概率比正片高得多 ——
## 所以这一格必须有。
func _two() -> void:
	_mark("two_at_once")
	_setup({})
	await _enter_main()
	var cur := get_tree().current_scene
	if cur == null:
		_check("两只同时：进得了值班室", false)
		return
	var a := cur.find_child("toy1", true, false)
	var b := cur.find_child("wolf", true, false)
	_check("两只同时：两个节点都在", a != null and b != null)
	if a == null or b == null:
		return
	# **同一帧调两次**，中间不 await —— 这才是那个形状。
	a.call("jumpscares")
	b.call("jumpscares")
	await _wait(JS_SECS)
	_check("两只同时：落到结算屏", _scene() == OVER, _scene())
	_check("两只同时：钟停了", not Global.running)


## **关掉跳杀音效**那一档（存档里的 `js_sound`）。
##
## `Global.play_jumpscare_sfx()` 在这个开关关着的时候走的是另一条分支，
## 而那条分支正片里几乎没人走 —— 默认是开的，要关得自己去 OS 里点。
func _no_sound() -> void:
	_mark("js_sound_off")
	_setup({})
	PlayersData.data["js_sound"] = false
	PlayersData.save_data()
	await _enter_main()
	var cur := get_tree().current_scene
	if cur == null:
		_check("关音效：进得了值班室", false)
		return
	var toy := cur.find_child("toy1", true, false)
	_check("关音效：找得到 toy1", toy != null)
	if toy == null:
		return
	toy.call("jumpscares")
	await _wait(JS_SECS)
	_check("关音效：照样落到结算屏", _scene() == OVER, _scene())


## **六只全开 20，什么都不碰，让它自己跑一段。**
##
## 上面每一格都是**手动**调 `jumpscares()` —— 那只测了跳杀那一段。
## 真正只在自定义夜出现的形状是：六只的走位协程**同时**以最高速度在跑，
## 互相踩 `player/jumpscare` 那一个共用节点、踩门口那两张贴图、
## 踩 `Global.cam_busy`。这一格不断言任何行为，只让它跑 —— 
## **错误由外面那层从 stderr 里抓**（见文件头）。
func _soak() -> void:
	_mark("soak_all_20")
	_setup({"papa": true, "adult": true})
	await _enter_main()
	_check("放养：进得了值班室", _scene() == MAIN, _scene())
	# 12 秒：够六只各走好几步、够成年体顺移到门口一次。
	# 中途要是有谁真抓到人，场景会变成结算屏 —— 那不算失败，
	# 说明它按设计工作。所以下面只报一句现状，不断言。
	await _wait(12.0)
	print("[js] 放养 12 秒之后停在：%s" % _scene())


## **成年牛来堵门**那条（用户令 2026-09-07 的走位：随机走 3~5 次之后
## 直接顺移到值班室左门或右门）。
##
## 它跟上面那格调的是同一个 `jumpscares()`，但**进来之前的状态不一样**：
## `Global.toy1_loc` 是 `AT_DOOR_L`(-1) / `AT_DOOR_R`(-2)，那两个值
## **不在 `toy_data` 那张表里** —— `_process` 里任何一处忘了判就会
## 「字典里没有这个键」当场报错。正片第 1 夜碰不到这个组合。
func _adult_door() -> void:
	for side in [-1, -2]:
		_mark("adult_at_door_%d" % -side)
		_setup({"adult": true})
		await _enter_main()
		var cur := get_tree().current_scene
		if cur == null:
			_check("成年体堵门 %d：进得了值班室" % -side, false)
			continue
		var toy := cur.find_child("toy1", true, false)
		if toy == null:
			_check("成年体堵门 %d：找得到 toy1" % -side, false)
			continue
		# 直接把它摆到门口那个状态，再跑几帧让 `_process` 画一遍。
		Global.toy1_loc = side
		await _wait(0.5)
		_check("成年体堵门 %d：画得出来（没崩）" % -side,
				is_instance_valid(toy))
		toy.call("jumpscares")
		await _wait(JS_SECS)
		_check("成年体堵门 %d：落到结算屏" % -side, _scene() == OVER, _scene())


## **一次都不碰，让它自己把人抓走。**
##
## 上面每一格都是直接调 `jumpscares()`，测的是跳杀**那一段**。
## 真正的入口在各家 `move()` 里（门开着 / 没防住 / 计时到），
## 那条路上还牵着门的开关、`Global.cam_busy`、`power_used` 一堆状态。
##
## 六只全开 20 + 两扇门都开着，60 秒之内该有人进来。
## **抓不到也不算失败** —— 那说明的是难度不是崩溃；这一格要抓的是
## 「自动那条路上有没有报错」，报错由外面那层从 stderr 捞。
func _auto_kill() -> void:
	_mark("auto_kill")
	_setup({"papa": true})
	await _enter_main()
	_check("自动抓人：进得了值班室", _scene() == MAIN, _scene())
	if _scene() != MAIN:
		return
	# 两扇门都开着（`power_used` 里那两项为假 = 门开着）——
	# 关着的话谁都进不来，这一格就白跑了。
	for k in Global.power_used:
		Global.power_used[k].is_use = false
	# 电量拉满，免得先被断电屏截胡（那条上面单独测）。
	Global.cheat["countless_power"] = true
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 60000:
		await _wait(1.0)
		if _scene() != MAIN:
			break
	print("[js] 放着不管 %.0f 秒之后停在：%s"
			% [(Time.get_ticks_msec() - t0) / 1000.0, _scene()])
	# 落到哪一屏都行，**但不能是空的**（空 = 场景被拆了没接上）。
	_check("自动抓人：还在某一屏上（没有把树跑空）", _scene() != "")


## 电量归零那条：断电屏自己会演一段牛来的跳杀，再进结算屏。
##
## **不去手动把 `power` 设成 0 再等** —— 掉电是 `power_reduce()` 那个
## 死循环干的，而它每 0.01 秒才醒一次。直接把电设到 0 然后等它下一次醒来，
## 走的正是玩家那条路（`usage` 要大于 0 它才会往下掉，所以这里也给一档）。
func _power_out() -> void:
	_mark("power_out")
	_setup({})
	await _enter_main()
	if _scene() != MAIN:
		_check("断电：进得了值班室", false, _scene())
		return
	# **只设 `power`，别设 `usage`。**
	#
	# `usage` 在 `Global._process` 里**每帧按开着的开关重算**，探针写进去的
	# 值下一帧就被抹成 0 —— 电永远掉不下去，这一格会假报失败（第一版就是）。
	# 直接把电设成 0：掉电循环下一次醒来时 `power <= 0.0` 当场成立，
	# 走的还是玩家那条路（`_po_fired` + `_in_main()` 两道闸都过一遍）。
	Global.power = 0.0
	await _wait(1.0)
	_check("断电：切到断电屏", _scene() == POWER_OUT, _scene())
	# **断电屏黑着干等 5~10 秒才放跳杀**（`power_out.WAIT`，那段静默是
	# 设计的一部分）。按上限 10 秒 + 一段跳杀 + 富余来等 —— 第一版只等了
	# 4.5 秒，报的是「还停在断电屏」，那是探针太急不是游戏坏了。
	await _wait(10.0 + JS_SECS + 1.5)
	_check("断电：最后落到结算屏", _scene() == OVER, _scene())
