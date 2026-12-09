extends CharacterBody2D

## 挂在 floor3.tscn 的 `player` 上 —— 3F 摸黑层的玩家（用户令 2026-09-03）
##
## ## 人是一颗点，但那颗点不在这儿
##
## 屏幕上那颗蓝点是 `hud/center/players_location`，**钉在视口正中不动**
## （用户令：「一直在摄像头中间」）。这个节点只负责"人在楼层的哪个位置"
## 和撞墙，本身不画任何东西。
##
## 为什么点不做成这个节点的子节点：整层被 `dark`（CanvasModulate）压黑了，
## 挂在同一个画布里的点也会被一起压成黑的。挂到 CanvasLayer 上就不受影响 ——
## 而相机又永远跟着人，所以"世界里的人"和"屏幕正中的点"本来就是同一个位置，
## 摆在正中不会错位。
##
## ## 相机为什么不夹边界
##
## 走到楼层边上时画面会露出图外的黑 —— 那正好，这层本来就是黑的，
## 露出去反而强化"外面什么都没有"。夹边界的话点就不在正中了，
## 跟用户要的「一直在摄像头中间」冲突。
##
## ## 键位是直接轮询的，没走 InputMap
##
## 这个工程一个 action 都没定义（`[input]` 段是空的），roam.gd 那边也是
## `Input.is_key_pressed()` 直接读。这里跟着来，免得只有这一层是另一套。
## 移植手机时这些都要重写，见那次移植评估。

## 走多快（像素/秒）。地图 1 米 = 23 px，所以 170 px/s ≈ 7.4 m/s ——
## 比真人快，但这层很大（78 x 46 m），照真人速度横穿要 20 秒。
@export var speed := 170.0

## 起步 / 刹车的平滑（秒）。0 = 一按就到全速。给一点点是为了让那颗点
## 看着有重量，纯线性移动在俯视图上很"滑"。
@export var accel := 0.08

@onready var cam: Camera2D = $cam

var _blockers: Array[Node] = []          ## 谁在挡着不让走（弹框、切场景…）


func _ready() -> void:
	if cam:
		cam.make_current()
	# 跟 floor2_player 一样：开局扫一次带 blocks_look() 的节点。
	# 现在这层还没有，留着是因为以后加平板 / 弹框时不用再回来改这里。
	var root := get_parent()
	if root:
		for n: Node in root.find_children("*", "", true, false):
			if n != self and n.has_method(&"blocks_look"):
				_blockers.append(n)


func _physics_process(delta: float) -> void:
	var want := Vector2.ZERO
	if not _blocked():
		# WASD 和方向键都收 —— 两套键位在这类俯视移动里没有理由二选一
		if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT):
			want.x -= 1.0
		if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT):
			want.x += 1.0
		if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP):
			want.y -= 1.0
		if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN):
			want.y += 1.0
		# **要归一化**：不归一的话斜着走是 1.41 倍速，
		# 在这种全靠走位的关卡里等于斜着穿墙缝更快，玩家一定会发现
		want = want.normalized() * speed

	if accel <= 0.0:
		velocity = want
	else:
		velocity = velocity.move_toward(want, speed / accel * delta)
	move_and_slide()


## 现在能不能动。任何带 `blocks_look()` 的节点说挡着就不动 ——
## 跟 floor2_player 同一套约定，以后这层加平板/弹框时直接就生效。
func _blocked() -> bool:
	for n: Node in _blockers:
		if is_instance_valid(n) and bool(n.call("blocks_look")):
			return true
	return false
