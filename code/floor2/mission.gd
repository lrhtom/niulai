extends Node

## 挂在 fix_room.tscn 的根（FixRoom）上 —— 这一班的**任务数据**
##
## ## `fix_ps` 是六条维护进度，0..100
##
## 谁读谁写：
##   写  code/floor2/fix_panel.gd   灯开着 + 鼠标压在扳手上，每 0.3 秒 +1%
##   读  code/floor2/snack.gd       移动间隔 `(2400 - sum(fix_ps)*2)/10` 格
##                                  —— **修得越多，蛇爬得越快**
##   读  code/floor2/days_off.gd    六条全满才算这一班干成了
##
## **裸数组，不加 setter**：三处都直接读写它。加了 setter 就等于给
## "谁都能改这个数组"这件事加了前提，而现在它就是块公共黑板
## （同 fix_room_light.gd 的 `lights_open` / `cam_open`）。
##
## 长度 6 是**约定**：fix_panel 的 N、场景里 row0..row5、
## ui.csv 里 F2_FIX_S1..S6 都得跟着改。要加第七条子系统就四处一起改。
## 开场黑幕。见 code/scene_fade.gd —— 走廊那边 `walk.gd._leave_to()` 是
## 先淡到全黑再换场景的，这屋不淡入的话玩家看到的是"黑完突然一闪"。
const SCENE_FADE := preload("res://code/scene_fade.gd")

var fix_ps = [0,0,0,0,0,0]
#[100,100,100,100,100,100]
## 一条修满算多少。
const FULL := 100


func _ready() -> void:
	SCENE_FADE.play(self)


## 六条是不是都满了 = 这一班干成了没有。
##
## 单独开一个函数而不是让调用方自己 `fix_ps.all(...)`：判定条件
## （满分线、要不要允许"六条平均 95 就算过"之类的宽容）以后大概率会调，
## 而调用方现在有两处、以后还会更多。
func all_done() -> bool:
	for i in fix_ps.size():
		if int(fix_ps[i]) < FULL:
			return false
	return not fix_ps.is_empty()


## 六条的总和。`snack.gd` 要它算移动间隔 —— GDScript 没有 sum()。
func fix_sum() -> int:
	var s := 0
	for i in fix_ps.size():
		s += int(fix_ps[i])
	return s


## 平均完成度，0.0..1.0。结算页拿它显示"这一班干到什么程度"。
func progress() -> float:
	if fix_ps.is_empty():
		return 0.0
	return float(fix_sum()) / float(fix_ps.size() * FULL)
