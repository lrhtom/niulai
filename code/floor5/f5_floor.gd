extends Node2D

## 挂在 floor_scene/f5/floor5.tscn 的根 `Floor5` 上 ——
## **第 5 夜 · 5F 员工宿舍**（用户令 2026-09-04）
##
##     点击式移动       每间屋一张 2880x960 全景，点门洞走过去
##     手机地图         按空格举起来，上面是整层平面图 + 你在哪间屋
##     506 员工影厅     **正式员工专属**，实习生刷不开那扇门
##     505 梦境测试房   牛牛妈在里面；躺上去做一轮，钱进邮箱
##
## ## 这一层是 2F 的路子，不是 4F 的
##
## 用户令：「参考 2 楼点击式漫游 + 手机显示」。于是：
##
##   跟 2F 一样  屋子是**亮的**（顶灯在天花板上，不是手电筒）；
##               看图相机直接复用 `code/floor2/floor2_player.gd`，一个字没改；
##               手机是按空格从左边滑进来的那台。
##   跟 4F 一样  门按钮**运行时按 rooms.json 生成**（f5_doors.gd），
##               不烤进 tscn —— 21 间屋 48 条门记录，烤进去改一次地图漏一处
##               就是"点不到的门"。而且 `gen_f2_arrows.py --write` 本身
##               还带着 bug（2026-09-03 踩过），不能拿来生成。
##
## ## 谁管什么
##
##   这个脚本        房间图、点门走位、过场、权限、梦境测试
##   f5_doors.gd     门按钮（运行时生成，投影到屏幕空间）
##   f5_hud.gd       底部那行提示 + 「开始测试」那颗按钮
##   f5_phone.gd     手机：整层地图 + 你在哪间屋
##   floor2_player   转头和限位（**原样复用**）
##
## ## 几何是唯一来源
##
## `2d/f5/rooms.json` 由 `art/script/export_f5_meta.py` 从 `floor5f_geom.py`
## 导出，跟出全景的 `build_f5.py`、出手机地图的 `gen_map_5f.py` 是**同一份几何**。
## 导出脚本自己会核对门和邻接对不对得上，对不上就不出文件。

signal room_changed(rid: String)
signal denied(rid: String, need: int)      ## 刷不开那扇门
signal tested(pay: int)                    ## 做完一轮梦境测试

const ROOM_ANIM := preload("res://code/room_anim.gd")
const META := "res://2d/f5/rooms.json"
const ROOM_DIR := "res://2d/f5/room/"

const BACK_SCENE := "res://start.tscn"
## 回到 start.tscn 时轿厢停哪一层。**是代号不是节点名**（elevator.CODES 那套）。
const BACK_FLOOR := "5F"

## 过场三段的时长（秒）。跟 2F 的 walk.gd / 4F 同一档 ——
## 同一栋楼里走一步该是同一个节奏。
const FADE_OUT := 0.32
const HOLD := 0.14
const FADE_IN := 0.38
## 进这一层时从黑里淡出来用多久。比换房间慢，给玩家一点"到了"的时间。
const ENTER_FADE := 0.55

## 走路的相位速度（弧度/秒）+ 脚步落在 sin 的哪两个极点。抄 walk.gd。
const WALK_RATE := 11.2
const STEP_PHASES := [PI * 0.5, PI * 1.5]
const SHAKE_Y := 8.0
const SHAKE_X := 5.0
const ZOOM_IN := 1.10

## 脚步声。**跟 2F/4F 用同一组文件** —— 同一栋楼、同一双鞋、同样的地面，
## 换一组就成了两个人在走。
const STEPS: Array[AudioStream] = [
	preload("res://audio/sfx/step_concrete_1.ogg"),
	preload("res://audio/sfx/step_concrete_2.ogg"),
	preload("res://audio/sfx/step_concrete_3.ogg"),
]
const STEP_DB := -7.0
const STEP_PITCH := 0.06

## 刷不开那扇门时的提示音：**门锁"咔"的一下，但门没开**。
##
## audio/sfx/ 里没有专门的"拒绝"音（查过了），而这一下反而更准 ——
## 读卡器认了、锁动了、门就是不开，比一声电子蜂鸣更像刷卡失败。
const S_DENY := preload("res://audio/sfx/lock_click.mp3")

## 权限等级的枚举。**preload 类、不走 autoload 名**：`PDATA.Rank.STAFF`
## 在解析期就定下来了，写错一个字母当场报错。同 shop.gd / elevator.gd。
const PDATA := preload("res://code/players_data.gd")

## `rooms.json` 里 `priv` 那个字符串 -> 枚举。
##
## **JSON 里存名字不存数字**（几何那边 `floor5f_geom.PRIV` 写的是 "STAFF"）：
## 存数字的话，哪天 Rank 中间插了一档，这份 JSON 里的 1 就悄悄变成了别的级别。
## 名字对不上会在 `_rank_need()` 里当场 push_error，不会静静地放行。
const RANK_OF := {
	"INTERN": PDATA.Rank.INTERN,
	"STAFF": PDATA.Rank.STAFF,
	"MANAGER": PDATA.Rank.MANAGER,
	"BOSS": PDATA.Rank.BOSS,
}

## 梦境测试那封信的 kind。**独一份，不跟「任务赏金」(job) 混**：
## 靠它去重（一夜只能做一轮），混在一起的话以后随便哪个任务发了封 job 信，
## 这一夜的梦境测试就被当成做过了。mail.gd 里有对应的标题/正文分支。
const DREAM_KIND := "dream"

## 按下「开始测试」之后淡黑用多久（秒）。黑屏这一下是唯一
## 「你把自己交出去了」的时间，太短读不出来，太长就成了等进度条。
##
## **黑到底就换场，不在这儿等** —— 躺上去之后发生的事在梦里
## （`DREAM_SCENE`），不是一段黑屏。
const TEST_FADE := 0.9

## 躺上去之后去哪儿。梦境测试**就是那场梦**。
const DREAM_SCENE := "res://floor_scene/f5/dream_you_are_niulai_ma.tscn"

@onready var bg: Sprite2D = $bg
## 屋里会亮的东西（指示灯 / 屏幕 / 灯管）动起来 —— 用户令 2026-09-12「全加」。
## 通用件在 code/room_anim.gd，数据是 art/script/export_room_fx.py 扫出来的
var _anim: Node2D
@onready var cam: Camera2D = get_node_or_null(^"f5_player") as Camera2D
@onready var doors: Node = get_node_or_null(^"hud/doors")

var meta: Dictionary = {}
var room := ""
var _busy := false
## **正在走路**（不等于 `_busy`）。用户令 2026-09-05：「点击梦境测试不应该
## 有走路特效和声效」——「躺上去」跟「走过去」都会把 `_busy` 拉起来，
## 但只有后者该晃镜头、该响脚步。所以晃动那一路单独一个旗子。
var _on_foot := false
var _over := false
var _fade: ColorRect
var _phase := 0.0
var _last_phase := 0.0
var _sfx: AudioStreamPlayer
var _sfx_ui: AudioStreamPlayer
var _tex_cache: Dictionary = {}


func _ready() -> void:
	# 动态图层：挂在 bg 底下（坐标 = 全景图上的像素减半幅，同 home_anim）
	_anim = ROOM_ANIM.new()
	if _anim.call(&"load_fx", "f5"):
		bg.add_child(_anim)
	else:
		_anim = null
	meta = _load_meta()
	if meta.is_empty():
		push_error("f5_floor: 读不到 %s —— 先跑 python art/script/export_f5_meta.py" % META)
		return
	_build_fade()
	_sfx = AudioStreamPlayer.new()
	_sfx.name = "step_sfx"
	_sfx.volume_db = STEP_DB
	add_child(_sfx)
	_sfx_ui = AudioStreamPlayer.new()
	_sfx_ui.name = "ui_sfx"
	add_child(_sfx_ui)
	# **一次性口信**：从梦里醒过来时 `dream_floor` 会把 505 填进
	# `Global.f5_entry`（人是躺在那儿做的梦，醒来就该在那儿）。
	# 读完立刻清掉 —— 理由见 Global.f5_entry 的注释。
	var start := String(meta.get("entry", "lobby"))
	if not Global.f5_entry.is_empty():
		if rooms().has(Global.f5_entry):
			start = Global.f5_entry
		else:
			push_warning("f5_floor: Global.f5_entry=%s 不是这一层的房间，照常走大堂"
					% Global.f5_entry)
		Global.f5_entry = ""
	enter(start)
	_fade_in_on_enter()
	# **摆在最后**：`_settle_dream()` 会 `tested.emit()`，接它的是
	# `f5_hud`（子节点，`_ready` 比这儿先跑），这时候信号已经连上了。
	_settle_dream()


# ================================================================ 数据
func _load_meta() -> Dictionary:
	if not ResourceLoader.exists(META) and not FileAccess.file_exists(META):
		return {}
	var f := FileAccess.open(META, FileAccess.READ)
	if f == null:
		return {}
	var j: Variant = JSON.parse_string(f.get_as_text())
	f.close()
	return j if j is Dictionary else {}


func rooms() -> Dictionary:
	return meta.get("rooms", {}) as Dictionary


func info(rid: String) -> Dictionary:
	var r: Variant = rooms().get(rid)
	return r as Dictionary if r is Dictionary else {}


func neighbours(rid: String) -> Array:
	return (info(rid).get("neighbours", []) as Array)


func order() -> Array:
	return (meta.get("order", []) as Array)


## 这间屋的全景。**用 load 不用 preload**：21 张 2880x960 全预载是 240 MB，
## 而玩家一次只站在一间屋里。加载那一下藏在过场的全黑段里（HOLD），看不出来。
func room_texture(rid: String) -> Texture2D:
	if _tex_cache.has(rid):
		return _tex_cache[rid]
	var p := ROOM_DIR + rid + ".png"
	var t: Texture2D = null
	if ResourceLoader.exists(p):
		t = load(p) as Texture2D
	else:
		push_warning("f5_floor: 没有 %s（这间屋还没渲）" % p)
	# 只缓存最近几张：全缓存等于全预载，一张不缓存又会让来回走每次都重读盘。
	if _tex_cache.size() > 3:
		_tex_cache.clear()
	if t != null:
		_tex_cache[rid] = t
	return t


# ================================================================ 权限
## 这间屋要几级。返回 -1 = 谁都能进。
func _rank_need(rid: String) -> int:
	var key := String(info(rid).get("priv", ""))
	if key.is_empty():
		return -1
	if not RANK_OF.has(key):
		# **报错而不是放行**：几何那边写错一个字母（"Staff" / "STAFT"）的话，
		# 静静放行等于这扇门的权限凭空没了，玩到那儿才发现。
		push_error("f5_floor: %s 的 priv=\"%s\" 不是已知等级（%s）"
				% [rid, key, str(RANK_OF.keys())])
		return PDATA.Rank.BOSS          # 认不出就当最高级，宁可锁死不许误开
	return int(RANK_OF[key])


## 现在这个存档进不进得去这间屋。
func can_enter(rid: String) -> bool:
	var need := _rank_need(rid)
	return need < 0 or PlayersData.has_rank(need as PDATA.Rank)


## 这扇门要不要刷卡（不管现在够不够级）。门按钮拿它决定画不画那把锁。
func is_locked_room(rid: String) -> bool:
	return _rank_need(rid) >= 0


# ================================================================ 进屋
func enter(rid: String) -> void:
	if not rooms().has(rid):
		push_error("f5_floor: 没有 %s 这间屋" % rid)
		return
	room = rid
	var t := room_texture(rid)
	if t != null:
		bg.texture = t
	if _anim != null:
		_anim.call(&"show_room", rid)
	if cam != null and cam.has_method("_recalc"):
		cam.call("_recalc")
	if doors != null and doors.has_method("rebuild"):
		doors.call("rebuild", rid)
	room_changed.emit(rid)


## 点了某扇门 —— 由 f5_doors.gd 调。
##
## 三道闸，顺序不能换：
##   1. 正在走路 / 点的是自己这间   -> 什么都不做
##   2. 这两间根本不通             -> 警告（数据不一致，不该发生）
##   3. 点的是电梯                 -> **那是出口不是门**，直接下班
##   4. 刷不开                     -> 发 `denied`，人不动
func go(dest: String) -> void:
	if _busy or dest == room:
		return
	if not neighbours(room).has(dest):
		push_warning("f5_floor: %s 通不到 %s" % [room, dest])
		return
	if is_exit(dest):
		leave()
		return
	if not can_enter(dest):
		if _sfx_ui != null:
			_sfx_ui.stream = S_DENY
			_sfx_ui.play()
		denied.emit(dest, _rank_need(dest))
		return
	_busy = true
	_walk_to(dest)


## 这扇门是不是出口。`f5_doors.gd` 拿它决定那颗按钮长什么样。
func is_exit(rid: String) -> bool:
	return rid == String(meta.get("exit", "ele"))


func is_walking() -> bool:
	return _busy


func _walk_to(dest: String) -> void:
	# 过场 = 淡出黑 -> 换图 -> 淡入。**黑那一下不是装饰**，
	# 它是"这段时间我在走路"的唯一表达（同 walk.gd 的那段注释）。
	_on_foot = true
	_phase = 0.0
	_last_phase = 0.0
	var z0 := cam.zoom if cam != null else Vector2.ONE
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(_fade, "color:a", 1.0, FADE_OUT).set_trans(Tween.TRANS_SINE)
	if cam != null:
		tw.tween_property(cam, "zoom", z0 * ZOOM_IN, FADE_OUT)\
				.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	await tw.finished
	if not is_inside_tree():
		return
	await get_tree().create_timer(HOLD).timeout
	if not is_inside_tree():
		return
	enter(dest)
	var tw2 := create_tween()
	tw2.set_parallel(true)
	tw2.tween_property(_fade, "color:a", 0.0, FADE_IN).set_trans(Tween.TRANS_SINE)
	if cam != null:
		tw2.tween_property(cam, "zoom", z0, FADE_IN)\
				.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	await tw2.finished
	_on_foot = false
	if cam != null:
		cam.offset = Vector2.ZERO      # 停下来就站直，别把最后半步的偏移留着
	_busy = false


func _build_fade() -> void:
	# 黑幕**代码建**：它盖满整屏、只在过场里活 0.84 秒，摆进场景只会碍事
	# （编辑器里永远挡着一整块）。同 walk.gd / f4_floor.gd 的做法。
	var lay := CanvasLayer.new()
	lay.name = "fade"
	lay.layer = 120
	_fade = ColorRect.new()
	_fade.color = Color(0, 0, 0, 0)
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fade.set_anchors_preset(Control.PRESET_FULL_RECT)
	lay.add_child(_fade)
	add_child(lay)


func _fade_in_on_enter() -> void:
	_fade.color.a = 1.0
	_fade.mouse_filter = Control.MOUSE_FILTER_STOP
	var tw := create_tween()
	tw.tween_property(_fade, "color:a", 0.0, ENTER_FADE).set_trans(Tween.TRANS_SINE)
	await tw.finished
	if is_instance_valid(_fade):
		_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE


# ================================================================ 梦境测试
## 梦境测试房是哪一间 / 做一轮给多少。
func dream_room() -> String:
	return String((meta.get("dream", {}) as Dictionary).get("room", "dream"))


## 报酬**区间**（用户令 2026-09-05：「薪资:100-200元」）。
## 按钮上写的是这两个数，真给多少由 `run_test()` 现摇 —— 见 `_roll_pay()`。
func dream_pay_min() -> int:
	return int((meta.get("dream", {}) as Dictionary).get("pay_min", 0))


func dream_pay_max() -> int:
	return int((meta.get("dream", {}) as Dictionary).get("pay_max", 0))


## 摇一次这一轮值多少钱。
##
## **每次按下去现摇，不预先算好**：预先算的话得存在哪儿，
## 而存在内存里就活不过一次退出、存进档里又多一个字段 ——
## 而摇出来的数马上就写进邮箱那封信了，那封信本身就是记录。
##
## `maxi` 那一下是**防呆**：万一 json 里 min > max（手改几何时打反了），
## `randi_range` 在 from > to 时的行为不该拿来赌，直接夹住。
func _roll_pay() -> int:
	var lo := dream_pay_min()
	var hi := maxi(lo, dream_pay_max())
	return randi_range(lo, hi)


## 现在算"第几夜"。
##
## **读存档不读 `Global.night`**：5F 是从 start.tscn 的电梯上来的，
## 不是在值班中 —— 那会儿 `Global.night` 停在上一把的值，甚至可能是
## 刚从标题屏进来的默认 1。存档里那个 `night` 才是玩家的真实进度
## （同 elevator.gd 判楼层解锁时的取法）。
func _night() -> int:
	return int(PlayersData.get_v("night"))


## 这一夜做过没有。**查邮箱，不查内存变量**：
##
## 内存变量活不过一次退出游戏 —— 那等于"关掉重开就能再领一次钱"。
## 邮箱是写进存档的，而且这封信本身就是钱的凭证，用它去重最省事也最难作弊。
## kind 用独一份的 `dream`，不跟别的赏金信混（见 DREAM_KIND）。
func dream_done() -> bool:
	var n := _night()
	for m in PlayersData.mail_list():
		if String((m as Dictionary).get("kind", "")) == DREAM_KIND \
				and int((m as Dictionary).get("night", 0)) == n:
			return true
	return false


## 现在能不能按那颗「开始测试」。
##
## **一晚上按几次都行**（用户令 2026-09-05：「梦境测试是无数次的 不需要限制
## 次数」）。所以这儿**不查** `dream_done()` —— 那个函数留着给别处认信用，
## 不再当门槛。剩下两条只是"现在正忙 / 已经下班了"。
func can_test() -> bool:
	return not _busy and not _over and room == dream_room()


## 做一轮。黑屏几秒 -> 醒来 -> 钱进邮箱。
##
## **钱不直接进余额，走邮箱**：这栋楼里所有的钱都是这么给的
## （工资、赏金、考核奖金，见 PlayersData.post_mail）—— 直接加钱的话，
## 玩家甚至不知道自己拿了多少，而邮箱那封信是能回头翻的凭证。
func run_test() -> void:
	if not can_test():
		return
	_busy = true
	# 两句一次性口信，**在换场之前写**（`change_scene_to_file` 带不了参数）：
	#   f5_entry     —— 醒来站回这间测试房，不是大堂
	#   dream_result —— 先清空；这一趟怎么结束由梦那边填
	Global.f5_entry = dream_room()
	Global.dream_result = ""
	var tw := create_tween()
	tw.tween_property(_fade, "color:a", 1.0, TEST_FADE).set_trans(Tween.TRANS_SINE)
	await tw.finished
	if not is_inside_tree():
		_busy = false
		return
	# 兼职进门前先过一页帮助（用户令 2026-09-06）。见 Global.HELP_PRE。
	var to := Global.help_pre_for(DREAM_SCENE)
	print("[f5] 躺上去 -> %s" % to)
	get_tree().change_scene_to_file(to)


## 从梦里回来那一下的结算。**只有走到值班室才给钱**
## （用户令 2026-09-05：「如果是强制唤醒没有钱拿」「也就是什么都不会发生」）。
##
## 钱走邮箱不直接进余额 —— 这栋楼里所有的钱都是这么给的
## （工资、赏金、考核奖金，见 PlayersData.post_mail）。直接加钱的话玩家
## 甚至不知道自己拿了多少，而邮箱那封信是能回头翻的凭证。
##
## 一晚上可以做无数轮，所以**每完成一轮就发一封**，不去重。
func _settle_dream() -> void:
	var res := Global.dream_result
	Global.dream_result = ""            # 一次性口信，读完立刻清
	if res != "done":
		if res == "wake":
			print("[f5] 强制唤醒 —— 不发钱、不发信")
		return
	# **梦里摇过了就照着发**（见 Global.dream_pay）：胜利页上写的数
	# 和这封信里的数必须是同一个。
	var pay := Global.dream_pay if Global.dream_pay > 0 else _roll_pay()
	Global.dream_pay = 0
	PlayersData.post_mail(DREAM_KIND, _night(), pay)
	tested.emit(pay)
	print("[f5] 梦境测试完成，%d 元已进邮箱（第 %d 夜）" % [pay, _night()])



# ================================================================ 离场
## 点电梯 = 下班。**不结算、不给钱** —— 这一层的钱只从梦境测试那条路来。
func leave() -> void:
	if _over:
		return
	_over = true
	# change_scene_to_file 带不了参数，所以用 Global 传一次性口信 ——
	# 到了 start.tscn 直接站进轿厢、停这一层（见 Global.board_from 的说明）。
	Global.board_from = BACK_FLOOR
	print("[f5] 回电梯 -> %s（轿厢停 %s）" % [BACK_SCENE, BACK_FLOOR])
	var tw := create_tween()
	tw.tween_property(_fade, "color:a", 1.0, FADE_OUT).set_trans(Tween.TRANS_SINE)
	await tw.finished
	if is_inside_tree():
		get_tree().change_scene_to_file(BACK_SCENE)


# ================================================================ 每帧
func _process(delta: float) -> void:
	# **看 `_on_foot` 不看 `_busy`**：躺上去做梦境测试时 `_busy` 也是真的，
	# 但那时候人躺着，不该晃镜头也不该响脚步（用户令 2026-09-05）。
	if _on_foot:
		_walk_shake(delta)


## 走路时画面上下颠 + 左右摆，两步一个周期。抄 walk.gd —— 同一栋楼同一个人。
func _walk_shake(delta: float) -> void:
	if cam == null:
		return
	_last_phase = _phase
	_phase += delta * WALK_RATE
	cam.offset = Vector2(sin(_phase * 0.5) * SHAKE_X, absf(sin(_phase)) * -SHAKE_Y)
	for p in STEP_PHASES:
		if _crossed(p):
			_step()
			break


## 这一帧有没有跨过某个相位（对 TAU 取模之后的比较）。
func _crossed(target: float) -> bool:
	var a := fmod(_last_phase, TAU)
	var b := fmod(_phase, TAU)
	if b < a:                       # 绕过了一圈
		return target >= a or target < b
	return target >= a and target < b


func _step() -> void:
	if _sfx == null or STEPS.is_empty():
		return
	_sfx.stream = STEPS[randi() % STEPS.size()]
	_sfx.pitch_scale = 1.0 + randf_range(-STEP_PITCH, STEP_PITCH)
	_sfx.play()
