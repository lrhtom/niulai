extends Node

## 挂在 floor4.tscn 的 `hunt` 上 —— **豹拉在这一层怎么跑**
##
## 它自己不画东西（画在 `f4_baozi.gd`），只决定两件事：它现在在哪间屋、
## 下一步往哪儿走。
##
## ## 规则就是用户 2026-09-04 给的那三句，一个字没加
##
##     每 (3 + 0.4 x HP) x rand(1.0, 2.0) 秒，移动到**自己身边**的
##     随机房间或者走廊
##     跟玩家同屋就在那间屋里显示它的动画
##     被电之后**直接走到除了电梯外的任意节点**
##
## 三句话拆开是三个机制：
##
## **一、走的是随机游走，不是躲你**
##
## 上一版它会挑"离你最远"的邻屋 —— 那是为"把它往烘道赶"设计的。
## 现在它纯随机挑一间邻屋，所以**赶不动了**：你没法把它逼进那条直筒。
## 这一夜因此从"引它进死路"变成"找到它、然后跟着它电"。
## 云雀（一发 5% 电）也从锦上添花变成了主要工具 —— 不放云雀，
## 你根本不知道它在 21 间屋的哪一间。
##
## **二、HP 越低它越快，而且每一格都不一样长**
##
##     底数 = 3 + 0.4 x HP，再乘一个 [1.0, 2.0] 的随机数：
##
##     HP 10 -> 底数 7.0 秒 -> 实际  7.0 ~ 14.0 秒
##     HP  5 -> 底数 5.0 秒 -> 实际  5.0 ~ 10.0 秒
##     HP  1 -> 底数 3.4 秒 -> 实际  3.4 ~  6.8 秒
##
## 玩家自己走一格是 0.84 秒过场 + 看一眼，大概 3 秒 —— 所以**全程你都比它快**，
## 只是 HP 越低差距越小。这一夜因此不是"追得上追不上"，是"猜不猜得到它去哪儿"。
##
## **那个随机倍数是这条式子的重点**：固定间隔的话，玩家几秒钟就能数出节拍，
## 云雀探到一次就能推算它后面每一步在哪儿。乘上 [1,2] 之后同一个 HP 下
## 最快和最慢差一倍，节拍数不出来 —— 云雀那一发因此永远只能告诉你
## "刚才在哪儿"，不能告诉你"待会在哪儿"。
##
## **每走一格重摇一次**（`_roll()`），不是每帧摇：每帧摇的话
## 期望值会被拉平成固定间隔，随机就白加了。
##
## **三、被电就整个换地方，不是跑三格**
##
## 上一版被电之后是"往离你最远的方向连窜 3 格"。现在直接落到全层任意一间屋
## （除了电梯 —— 那间屋玩家进不去，见 `_closed`）。**包括你现在这间**：
## 用户说的是"任意节点"，那就是任意；偶尔它就地又冒出来，
## 而电击冷却只有 0.9 秒，这时候能连电两下 —— 那是运气，不是 bug。
##
## 这一条把"电 10 次"从一串连击拆成了 **10 次独立的搜捕**：
## 每电一下就得重新找它，而找它要花云雀，云雀要花电。
##
## ## 它不会瞬移（除了被电那一下）
##
## 平时**沿着门**走一格。玩家用云雀探到的位置因此永远是"几秒钟之前"的 ——
## 这正是 `f4_tablet.gd` 里那个红点要淡出的原因。

## 走一格要多久（秒）= `(BASE + PER_HP * HP) * rand(RAND_LO, RAND_HI)`。
## 用户令 2026-09-04 给的式子（`rand` 是**浮点**的 1.0~2.0，不是 1 或 2）。
const BASE := 3.0
const PER_HP := 0.4
const RAND_LO := 1.0
const RAND_HI := 2.0

## 被电之后愣多久才换地方（秒）。跟 `f4_baozi.SHOCK_HOLD` 对齐 ——
## 抽搐那 4 帧放完它才动。
##
## 用户说的是"被电后**直接**走到任意节点"，这 0.7 秒不是在打折扣：
## 抽搐那段动画是专门为这一下渲的（`build_f4_char.py` 的 `shock` 4 帧），
## 立刻搬走的话它会在你眼前抽到一半凭空消失。
## **"直接"说的是没有中间路径（不再连窜 3 格），不是没有那一下反应。**
const STUN := 0.7

@onready var floor4: Node = get_parent()
@onready var baozi: Node = get_parent().get_node_or_null(^"bg/baozi")

var _t := 0.0
var _next := 0.0                  ## 这一格摇出来要走多久（秒）
var _stun := 0.0
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.randomize()
	if floor4 == null or baozi == null:
		push_warning("f4_hunt: 找不到 Floor4 / baozi，豹拉不会动")
		set_process(false)
		return
	if baozi.has_signal(&"shocked"):
		baozi.connect(&"shocked", _on_shocked)
	# 开局把它放在**离玩家最远**的屋子里。放在隔壁的话，第一次转身就撞上，
	# 这一夜的第一分钟就没了。
	await get_tree().process_frame
	_place(_farthest_from(String(floor4.get("room"))))
	_roll()


# ================================================================ 走
## 这个 HP 下的**底数**（秒）：`3 + 0.4 x HP`。随机倍数还没乘上去。
## 开出去是为了自检能对着算 —— 摇出来的那个数是随机的，对不了。
func base_time() -> float:
	var hp: int = int(baozi.get("hp")) if baozi != null else 10
	return BASE + PER_HP * float(maxi(0, hp))


## 摇下一格要走多久。**每走一格摇一次**，见文件头。
func _roll() -> void:
	_next = base_time() * _rng.randf_range(RAND_LO, RAND_HI)


## 这一格摇出来是多久（秒）。HUD / 自检用。
func step_time() -> float:
	return _next


func _process(delta: float) -> void:
	# **电倒了就不动了**（HP = 0）。通关拆成了两步（电满 10 次 + 平板上按交付），
	# 这中间的几秒里，一只 0 HP 还在满层跑的豹拉说不通 ——
	# 它躺在你电倒它的那间屋。
	if int(baozi.get("hp")) <= 0:
		return
	if _stun > 0.0:
		_stun -= delta
		if _stun <= 0.0:
			_teleport()               # 抽搐放完了，换个地方
		return
	_t += delta
	if _next <= 0.0:
		_roll()
	if _t < _next:
		return
	_t = 0.0
	_roll()                           # 下一格重摇 —— 节拍数不出来
	_step()


## 平时：**随机挑一间邻屋**（用户令：「移动到自己身边的随机房间或者走廊」）。
##
## 不挑"离你远的"、也不避开死胡同 —— 就是均匀随机。唯一不去的是电梯。
func _step() -> void:
	var ns := _open(String(baozi.get("room")))
	if ns.is_empty():
		return
	_place(String(ns[_rng.randi_range(0, ns.size() - 1)]))


## 被电之后：**直接落到除电梯外的任意一间屋**（用户令）。
func _teleport() -> void:
	var pool: Array = []
	for k_any in (floor4.call("rooms") as Dictionary).keys():
		var k := String(k_any)
		if not _closed(k):
			pool.append(k)
	if pool.is_empty():
		return
	_place(String(pool[_rng.randi_range(0, pool.size() - 1)]))
	baozi.call("set_clip", "walk")


func _on_shocked(_n: int) -> void:
	_stun = STUN
	_t = 0.0
	# HP 刚掉了一点，底数跟着变小 —— 换地方之后按**新的** HP 重摇
	_roll()


# ================================================================ 哪儿不能去
## 豹拉**不许进的屋**：电梯间。
##
## 用户令 2026-09-04 之后，点电梯那扇门 = 直接下班，玩家**永远进不去**
## 那间屋。让它藏在那儿的话，云雀会报出一个你走不到的位置 —— 那不是难，
## 是骗人：你会一直往电梯跑，然后每次都直接下班了。
##
## 走一张表不写死一句 `!= "ele"`：出口是 `f4_floor.EXIT_ROOM` 定的，
## 这儿只是"凡是出口都不去"。
func _closed(rid: String) -> bool:
	return floor4 != null and bool(floor4.call("is_exit", rid))


## 这间屋通向哪几间**它能去的**屋。
func _open(rid: String) -> Array:
	var out: Array = []
	for n_any in (floor4.call("neighbours", rid) as Array):
		if not _closed(String(n_any)):
			out.append(String(n_any))
	return out


# ================================================================ 摆位
## 把它放进某间屋，并在屋里挑一个**看得见的**站位。
##
## 站位不是随便挑的：太靠墙会被家具挡住（全景是渲死的，挡了就是挡了），
## 站正中又永远正对着你。所以取"离相机 2.0~4.2 m、别贴脸"的一个点。
##
## `move_to` 里会 `_sync()`：**跟玩家同屋就现身、不同屋就藏起来**
## （用户令：「如果和玩家是一个房间那么显示豹子在那个房间的动画」）。
func _place(rid: String) -> void:
	var r: Dictionary = floor4.call("info", rid)
	if r.is_empty():
		return
	var size: Array = r.get("size", [6.0, 6.0, 3.0])
	var w := float(size[0]) * 0.5 - 1.0
	var d := float(size[1]) * 0.5 - 1.0
	var ang := _rng.randf_range(0.0, TAU)
	var rad: float = _rng.randf_range(2.0, 4.2)
	var at := Vector2(cos(ang) * rad, sin(ang) * rad)
	at.x = clampf(at.x, -w, w)
	at.y = clampf(at.y, -d, d)
	if at.length() < 1.4:                     # 别贴着相机的脸
		at = at.normalized() * 1.8
	# 它面朝哪儿：多数时候**看着你**（这才吓人），偶尔侧身或背对，
	# 让"你照到的时候它已经在看你了"不至于变成每次都一样。
	var face := 0.0
	var roll := _rng.randf()
	if roll > 0.72:
		face = _rng.randf_range(-135.0, 135.0)
	elif roll > 0.55:
		face = 45.0 * (1.0 if _rng.randf() < 0.5 else -1.0)
	baozi.call("move_to", rid, at, face)
	if baozi.get("clip") == "shock":
		return
	baozi.call("set_clip", "idle")


# ================================================================ 图上的距离
## 两间屋之间隔几扇门。**只在开局用一次**（把它放到离你最远的地方）——
## 平时的随机游走用不着距离。
func _dist(a: String, b: String) -> int:
	if a == b:
		return 0
	var seen := {a: 0}
	var q: Array[String] = [a]
	while not q.is_empty():
		var cur: String = q.pop_front()
		var dcur: int = seen[cur]
		for n_any in (floor4.call("neighbours", cur) as Array):
			var n := String(n_any)
			if seen.has(n):
				continue
			seen[n] = dcur + 1
			if n == b:
				return dcur + 1
			q.append(n)
	return 99


func _farthest_from(rid: String) -> String:
	var best := rid
	var bd := -1
	for k_any in (floor4.call("rooms") as Dictionary).keys():
		var k := String(k_any)
		if _closed(k):                 # 电梯间不算 —— 开局也不能藏那儿
			continue
		var d := _dist(rid, k)
		if d > bd and d < 90:
			bd = d
			best = k
	return best
