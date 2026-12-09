extends PointLight2D

## 挂在 floor4.tscn 的 `flash_light` 上 —— **闪光灯**（用户令 2026-09-04：
## 「闪光灯是点击空格就会闪一下全屏然后淡出」/「**不是手电筒**」）
##
## ## 这一层唯一的光源，而且它是一下一下的
##
## 平时**全黑**。按一下空格：整间屋被照亮一瞬，然后在 `FADE` 秒里暗回去。
## 玩家的视野就是这么一下一下拿到的 —— 看一眼、记住路、在黑里点过去。
##
## 第一版我做成了常亮的手电筒（一个跟着屏幕正中扫的光斑），被用户否掉：
## 「不是手电筒」。**差别不是亮度，是节奏**：手电筒是"我一直看得见，
## 只是看得见的范围小"；闪光灯是"我大部分时间什么都看不见，
## 只有按下去那一下能看见全部"。后者才逼得出"记路"这件事。
##
## ## 为什么爆闪的贴图几乎铺满全屏
##
## `2d/f4/flash.png`（`art/svg/gen_f4_bits.flash()` 出的）中间 52% 是**平的**，
## 只在最外圈掉下去 —— 目的是"一下子看见整间屋"，不是照一个方向。
## 手电筒那张正好相反（横椭圆、芯很实、边收得快），现在只留给
## `torch_dim` 那条低电量的支线用，主流程不再挂它。
##
## ## 全景本身还是"光在相机上"渲的，这一条没变
##
## `art/script/build_f4.py` 把光挂在相机位置、360 度都照、按平方反比衰减。
## 这对闪光灯**比对手电筒还准** —— 相机闪光灯本来就是架在镜头上的点光源，
## 越远越暗是它真实的样子。所以那 21 张全景一张都不用重渲。
##
## ## 充电
##
## 用户令 2026-09-04：「**闪光冷却 1 秒**」，之后又一条「**闪光灯不需要耗电**」。
##
## 两条合起来的后果要说清楚：淡出 0.9 秒 + 冷却 1.0 秒 = 中间只剩 **0.1 秒**
## 是全黑的，而且这一下**不要钱**。也就是说按住空格基本等于常亮 ——
## **"摸黑"现在几乎不要付任何代价了**。
##
## 中间有一版是"闪一下扣 1% 电"，那时候多看一眼要拿"少电一次"来换。
## 用户把那条去掉了，所以这一层的黑暗现在是**气氛**，不是资源。
##
## 真要把黑还回来，动的是 `fade`（能看见多久），不是 `recharge`
## （隔多久能再看）—— 前者一改，中间的全黑段立刻变长。

signal fired()
signal level_changed(v: float)

const TEX := preload("res://2d/f4/flash.png")

## 爆闪那一下的机械咔哒（用户令 2026-09-04，素材是用户给的）。
##
## **只在真闪出去时响** —— 充电中、没电都一声不出。这一条比看着重要：
## 这一层大部分时间是全黑的，没电的时候按空格**画面上什么都不会变**，
## 全靠这一声在不在告诉玩家"是没充好，还是没电了"。
## （没电时屏外那条充电条会整条变红，两条线索一起给。）
##
## 声音发在 `fire()` 里而不是 `f4_hud` 里：闪和响是同一件事，
## 分两个地方触发早晚会出现"闪了但没声"。同 `f4_eyes.shock()` 的规矩。
const S_CLICK := preload("res://audio/sfx/flash_click.mp3")

## 爆闪的峰值亮度。**要能把整间屋提到接近正常曝光** ——
## `dark` 把画布乘到 0.055，所以这个数比一般的 Light2D 大得多。
##
## **2.8 不是 4.2**：4.2 实机截图是过曝的，整间屋一片惨白。过曝还有一个
## 更要命的副作用 —— 缺氧黑幕是**乘**上去的（可见性 x 画面），
## 画面本来就顶到 1.0 以上的话，乘 0.35 之后看着还是正常亮度，
## "视野在变黑"这条就读不出来了。压回 2.8，满氧时刚好曝光正常，
## 黑幕一乘立刻见效。
@export var peak := 2.8
## 光斑铺多大。贴图 512 px，乘这个数 = 世界像素直径。
## 视口 2560x1600 的对角是 3019 —— 6.4 让亮区盖满整屏还多一圈。
@export var spread := 6.4
## 从峰值暗到全黑用多久（秒）。**这就是"能看见"的那段时间**。
@export var fade := 0.9
## 两次之间至少隔多久（秒）。见文件头「充电」那段。
@export var recharge := 1.0

## 衰减曲线的指数。1.0 是线性；2.2 让它**前面掉得快、后面拖一条尾巴** ——
## 这正是眼睛里余像消失的样子，也让"最后那半秒还勉强看得见"成立。
const CURVE := 2.2

@onready var floor4: Node = get_parent()

var level := 0.0                  ## 0..1，现在还剩多亮。门按钮跟着它走
var _cd := 0.0
var _t := 0.0
var _sfx: AudioStreamPlayer


func _ready() -> void:
	texture = TEX
	texture_scale = spread
	energy = 0.0
	# **blend_mode 必须是 ADD**：Light2D 是加上去的，所以它能在
	# CanvasModulate 压出来的黑上"割"出看得见的一块。
	blend_mode = Light2D.BLEND_MODE_ADD
	# 不投 2D 阴影：全景本身已经是带阴影渲出来的（Blender 那边），
	# 再算一遍只会跟画面里的阴影打架。
	shadow_enabled = false
	# 播放器代码建，不进场景 —— 同这一层别处的做法（f4_eyes 的 zap、
	# f4_floor 的脚步）。
	_sfx = AudioStreamPlayer.new()
	_sfx.name = "click"
	_sfx.stream = S_CLICK
	add_child(_sfx)


func _process(delta: float) -> void:
	_cd = maxf(0.0, _cd - delta)
	# 光跟着相机 = 爆闪永远从"你站的地方"发出去。相机在全景上平移时，
	# 光斑跟着走，不会出现"屋子被照亮了但亮的是别处"。
	#
	# **用 position + offset，不用 `get_screen_center_position()`**：
	# 后者返回的是相机内部缓存的那个中心点，它由 Camera2D 自己的内部通知
	# 更新，跟脚本的 `_process` 不保证同一帧的先后 —— 实测慢一帧，
	# 相机在全速转头时（3600 px/s）差出 25 px，光斑肉眼可见地拖在后面。
	# 直接读节点的两个属性没有这个问题：`floor2_player` 已经把 position
	# 夹在限位内了，所以 position + offset 就是画面正中。
	var cam := floor4.get_node_or_null(^"f4_player") as Camera2D
	if cam != null:
		global_position = cam.global_position + cam.offset
	if _t <= 0.0:
		return
	_t = maxf(0.0, _t - delta)
	level = pow(_t / fade, CURVE)
	energy = peak * level
	level_changed.emit(level)
	if _t <= 0.0:
		level = 0.0
		energy = 0.0
		level_changed.emit(0.0)


## 放一下。返回真表示**真的闪了**（充电中返回假）。
func fire() -> bool:
	if _cd > 0.0:
		return false
	_cd = recharge
	_t = fade
	level = 1.0
	energy = peak
	if is_instance_valid(_sfx):
		_sfx.play()               # 咔哒。**跟闪同一句里**，见 S_CLICK
	level_changed.emit(1.0)
	fired.emit()
	return true


## 还要等多久才能再闪（秒）。HUD 拿它画充电条。
func cooldown() -> float:
	return _cd


func ready_to_fire() -> bool:
	return _cd <= 0.0
