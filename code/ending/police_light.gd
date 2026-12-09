extends RefCounted

## 警灯的**节奏** —— 红蓝各自这一刻亮几成（用户令 2026-09-09，2026-09-10 改）
##
##     「这个场景有警车的声音和警车的打光」
##
## ## 这个文件原来是一层"黑底上扫来扫去的两团渐变光"
##
## 2026-09-10 用户要「警车停在楼下 + 警戒条 + 踱步的警察」之后，老板结局门口
## 那一场改成了 Blender 渲的真楼（`art/script/build_boss_end.py`）：警灯的红、蓝
## **各渲一张"只有这一盏灯照出来的光"**，Godot 当加法图层叠在楼上。
## 光团那一层就没有了 —— 楼面上是真的红蓝在闪，再贴两团渐变是画蛇添足。
##
## 留下来的只有**节奏**，这是那一版里唯一值钱、而且被截图量过的东西：
##
##   1. **闪**   每一色都是**双闪**：亮 0.06 秒、灭 0.06 秒、再亮 0.06 秒，
##               然后整个周期剩下的时间灭着。真警灯就是这个节奏，
##               匀速呼吸的假警灯一眼就看得出来。
##   2. **错开** 蓝的比红的晚半个周期 —— 红闪完蓝才闪。同时闪就是紫色的舞台灯。
##   3. **底**   每一色都有一层常亮的底（`BASE`）。第一版只有闪，一个周期里
##               三分之二的时间屏幕上什么都没有，截图两张全黑、看着像卡住了。
##               底 = 灯排一直亮着、光洒在墙上；闪 = 灯转过来正对这边的那一下。
##
## 用法（`code/ending/boss_end.gd`）：
##
##     const LIGHT := preload("res://code/ending/police_light.gd")
##     var r := LIGHT.level(t, 0.0)      # 红
##     var b := LIGHT.level(t, 0.5)      # 蓝，错开半个周期

## 一个闪烁周期多长（秒）。红蓝各闪一次算一个周期。
const PERIOD := 0.78
## 常亮的底占几成（见文件头第 3 条）。
const BASE := 0.30
## 双闪：亮多久 / 灭多久 / 再亮多久。加起来 0.18 秒，剩下的时间灭着。
const BLINK := [0.06, 0.06, 0.06]
## 灭下去不是硬切：真灯泡有余辉。40 毫秒的拖尾，够看出来又不拖泥带水。
const AFTERGLOW := 0.04
## 蓝相对红错开多少个周期。
const BLUE_PHASE := 0.5


## 这一色在 `t` 秒时"闪"的那一部分（0..1）。`phase` 是它在周期里的偏移。
static func blink(t: float, phase: float) -> float:
	var u := fposmod(t / PERIOD + phase, 1.0) * PERIOD
	var a := float(BLINK[0])
	var b := a + float(BLINK[1])
	var c := b + float(BLINK[2])
	if u < a or (u >= b and u < c):
		return 1.0
	var since := u - c if u >= c else u - a
	return maxf(0.0, 1.0 - since / AFTERGLOW)


## 这一色在 `t` 秒时的**总**亮度：常亮的底 + 闪的那一下。
static func level(t: float, phase: float) -> float:
	return BASE + (1.0 - BASE) * blink(t, phase)


## 红 / 蓝一起给：`Vector2(红, 蓝)`。
static func pair(t: float) -> Vector2:
	return Vector2(level(t, 0.0), level(t, BLUE_PHASE))
