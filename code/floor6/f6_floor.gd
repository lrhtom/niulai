extends Node2D

## 挂在 floor_scene/f6/floor6.tscn 的根 `Floor6` 上 ——
## **顶楼 · 6F 高层工作室**（用户令 2026-09-07）
##
##     点击式移动       每间屋一张 2880x960 全景，点门洞走过去
##     手机地图         按空格举起来，上面是整层平面图 + 你在哪间屋
##     13 间屋          CEO / 创始人 / 首席研究员 / 董事会议室 / 法务档案 ...
##
## ## 这一层**没有玩法**（用户令：「先只逛」）
##
## 没有兼职、没有会动的玩偶。CEO 房里那张**规划沙盒**
## （= 以后那台"制作引擎"）这一版**只是家具**，不可交互。
##
## 所以这个脚本是 `f5_floor.gd` **摘掉梦境那一整块之后**的样子：
## 梦境测试的报酬、发信、`Global.f5_entry` 那条一次性口信、`tested` 信号
## 全都不在了。**权限那一套（`_rank_need` / `can_enter` / `denied`）在用**：
## 用户令 2026-09-07 给 CEO 办公室上了**老板权限**（`floor6f_geom.PRIV`
## 的 `ceo: BOSS`）。这边一个字都没改 —— 加一行几何、重跑 export 就生效了，
## 这套东西当初就是照这个用法留的。
##
## **现在没有任何地方把人升到 BOSS**（只有 STAFF 和 MANAGER 有升法），
## 所以那扇门当前打不开：走得到、看得见锁、刷不开。这是有意的，
## 理由写在 `floor6f_geom.PRIV` 上面。
##
## ## 这一层是 2F 的路子，不是 4F 的
##
##   跟 2F 一样  屋子是**亮的**（顶灯在天花板上，不是手电筒）；
##               看图相机直接复用 `code/floor2/floor2_player.gd`，一个字没改；
##               手机是按空格从左边滑进来的那台。
##   跟 4F 一样  门按钮**运行时按 rooms.json 生成**（`f6_doors.gd`），
##               不烤进 tscn —— 改一次地图漏一处就是"点不到的门"。
##
## ## 谁管什么
##
##   这个脚本          房间图、点门走位、过场、权限（空跑）
##   f6_doors.gd       门按钮（运行时生成，投影到屏幕空间）
##   f6_map.gd         手机上那张整层地图 + 你在哪间屋
##   f6_phone_layer.gd 手机那一层的层序
##   floor2_player     转头和限位（**原样复用**）
##
##   **没有 HUD 脚本**：5F 那个 `f5_hud.gd` 管的是「开始测试」那颗按钮和
##   刷不开门的提示，这一层两样都没有 —— 留一个永远不显示东西的 HUD，
##   下一个人会以为它坏了。
##
## ## 几何是唯一来源
##
## `2d/f6/rooms.json` 由 `art/script/export_f6_meta.py` 从 `floor6f_geom.py`
## 导出，跟出全景的 `build_f6.py`、出手机地图的 `gen_map_6f.py` 是**同一份几何**。
## 导出脚本自己会核对门和邻接对不对得上，对不上就不出文件。

signal room_changed(rid: String)
signal denied(rid: String, need: int)      ## 刷不开那扇门

const ROOM_ANIM := preload("res://code/room_anim.gd")
const META := "res://2d/f6/rooms.json"
const ROOM_DIR := "res://2d/f6/room/"

const BACK_SCENE := "res://start.tscn"
## 回到 start.tscn 时轿厢停哪一层。**是代号不是节点名**（elevator.CODES 那套）。
const BACK_FLOOR := "6F"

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
## **JSON 里存名字不存数字**（几何那边 `floor6f_geom.PRIV` 写的是 "STAFF"）：
## 存数字的话，哪天 Rank 中间插了一档，这份 JSON 里的 1 就悄悄变成了别的级别。
## 名字对不上会在 `_rank_need()` 里当场 push_error，不会静静地放行。
const RANK_OF := {
	"INTERN": PDATA.Rank.INTERN,
	"STAFF": PDATA.Rank.STAFF,
	"MANAGER": PDATA.Rank.MANAGER,
	"BOSS": PDATA.Rank.BOSS,
}




@onready var bg: Sprite2D = $bg
## 屋里会亮的东西（指示灯 / 屏幕 / 灯管）动起来 —— 用户令 2026-09-12「全加」。
## 通用件在 code/room_anim.gd，数据是 art/script/export_room_fx.py 扫出来的
var _anim: Node2D
@onready var cam: Camera2D = get_node_or_null(^"f6_player") as Camera2D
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
	if _anim.call(&"load_fx", "f6"):
		bg.add_child(_anim)
	else:
		_anim = null
	meta = _load_meta()
	if meta.is_empty():
		push_error("f6_floor: 读不到 %s —— 先跑 python art/script/export_f6_meta.py" % META)
		return
	_build_fade()
	_sfx = AudioStreamPlayer.new()
	_sfx.name = "step_sfx"
	_sfx.volume_db = STEP_DB
	add_child(_sfx)
	_sfx_ui = AudioStreamPlayer.new()
	_sfx_ui.name = "ui_sfx"
	add_child(_sfx_ui)
	# **这一层没有"一次性入口口信"**（5F 那个是给"从梦里醒过来回到测试房"
	# 用的）。6F 的玩法是「先只逛」，每次都从前台进 —— 哪天加了会把人送去
	# 别间屋的东西，照 `Global.f5_entry` 那套**另加一个**，别复用它。
	var start := String(meta.get("entry", "lobby"))
	# 从制作引擎「返回办公室」回来：直接落在 CEO 房（`Global.f6_entry`）。
	# 读完立刻清掉 —— 理由见 Global.f5_entry 的注释。
	if not Global.f6_entry.is_empty():
		if rooms().has(Global.f6_entry):
			start = Global.f6_entry
		else:
			push_warning("f6_floor: Global.f6_entry=%s 不是这一层的房间，照常走前台"
					% Global.f6_entry)
		Global.f6_entry = ""
	enter(start)
	_fade_in_on_enter()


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
		push_warning("f6_floor: 没有 %s（这间屋还没渲）" % p)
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
		push_error("f6_floor: %s 的 priv=\"%s\" 不是已知等级（%s）"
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
		push_error("f6_floor: 没有 %s 这间屋" % rid)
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


## 点了某扇门 —— 由 f6_doors.gd 调。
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
		push_warning("f6_floor: %s 通不到 %s" % [room, dest])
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


## 这扇门是不是出口。`f6_doors.gd` 拿它决定那颗按钮长什么样。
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



# ================================================================ 离场
## 点电梯 = 下班。**不结算、不给钱** —— 这一层的钱只从梦境测试那条路来。
func leave() -> void:
	if _over:
		return
	_over = true
	# change_scene_to_file 带不了参数，所以用 Global 传一次性口信 ——
	# 到了 start.tscn 直接站进轿厢、停这一层（见 Global.board_from 的说明）。
	Global.board_from = BACK_FLOOR
	print("[f6] 回电梯 -> %s（轿厢停 %s）" % [BACK_SCENE, BACK_FLOOR])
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
