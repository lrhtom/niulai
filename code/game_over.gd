extends Node2D

## game_over.tscn 的根 —— 死亡结算屏
##
## 版面是 art/svg/gen_gameover.py 烤出来的一张 2560x1600 静态图（视口原尺寸，
## 1:1 不缩放）。做成安防系统开的一张事故单，跟右屏 PERIMETER CONTROL、
## 左屏 HOW TO PLAY 是同一套视觉语言，不是通用的血字 GAME OVER。
##
## 这里只往上填一样**动态**的：几点死的。用的就是左屏那套 seg_strip.png，
## 所以两块屏的读数长得一模一样。
##
## 数值从 Global 读 —— 它是 autoload，切场景不会丢。前提是死的那一刻有人把
## Global.running 置成 false 把钟停住（toy1.gd 的 jumpscares() 干的），
## 否则等你看到这一屏，时间已经又往前跑了一两秒。

## ## 「第 n 夜」那块牌子**已经从场景里删掉了**（用户令 2026-09-03）
##
## 通关屏 you_win_demo 那边同时也删了，两屏在这一点上仍然对称。
## 想恢复：场景里加一个叫 `night` 的 Sprite2D，再把
## `NIGHT_BADGE.apply(night_badge, Global.night)` 加回 _ready 即可 ——
## 底板贴图和整套排版逻辑都还留在 code/night_badge.gd（值班台左屏还在用）。
##
## **别只删场景节点、留着脚本里的 `$night`**：那样每次进这一屏都会报一条
## "Node not found: night"，而且它在 _ready 之前就抛，会盖住真正的报错。
##
## ## 2026-09-12：底不再是死的（用户令「全加」动态背景）
##
## 加了两样，**跟 you_win_demo 完全对称**（那边同一天加的同两样）：
##
##   底噪   `code/fx/terminal_fx.gd` 的 `report` 档：极淡的扫描线缓慢往下漂 +
##          一道很宽的亮带循环 + 整幅轻微的亮度起伏。压在 bg 之上、
##          读数和 MAIN MENU 按钮**之下** —— 这是玩家刚死在看的屏，
##          要的是"这块屏是活的"，**不是恐怖效果**，所以压得极淡。
##   打字机 `code/fx/seg_type.gd`：那行 `HH:MM AM` 六格一格一格点亮，
##          打完在后面停一个方块光标一直闪 ——
##          事故单打完了，机器还连着，只是没有下一行可打了。
##
## 两件都只管画面，一个规则都没碰。

const SCENE_FADE := preload("res://code/scene_fade.gd")
const RESULT_SFX := preload("res://code/result_sfx.gd")
const TERM_FX := preload("res://code/fx/terminal_fx.gd")
const SEG_TYPE := preload("res://code/fx/seg_type.gd")

## HH:MM 四个数字位，都用 ui/hud/seg_strip.png（hframes = 10，直接改 frame）
@onready var digits: Array[Sprite2D] = [$h10, $h01, $m10, $m01]
@onready var menu_btn: TextureButton = $menu


func _ready() -> void:
	# 这一班没撑住那一声（用户令 2026-09-12「兼职/值班失败 使用我们已经有的音效 thud.wav」）。
	# 跳杀那一嗓子在上一屏就放完了，这儿是事故单落下来的一记闷响
	RESULT_SFX.play(self, false)
	# 终端底噪摆在 **1 号位** = 底图之上、读数和按钮之下。
	# （通关屏那边是 2 号位 —— 它 1 号位排着烟花。两屏的相对次序是一样的。）
	TERM_FX.attach(self, "report", 1)
	var t := Global.time_text()          # "00:00" / "03:47"
	digits[0].frame = t[0].to_int()
	digits[1].frame = t[1].to_int()
	digits[2].frame = t[3].to_int()
	digits[3].frame = t[4].to_int()
	# **填完 frame 再接打字机**：seg_type 一挂上就把六格全灭掉等着点，
	# 反过来的话会先按原样（frame 0）闪一帧再被改成真正的读数。
	SEG_TYPE.attach(self, [$h10, $h01, $colon, $m10, $m01, $am], $m01)
	menu_btn.pressed.connect(_on_menu)


## 回主菜单。
##
## **这里不调 start_night()** —— 归位交给菜单上的 START NIGHT
## （start.gd 的 _on_start 会调 start_night(1)）。在这儿再调一次是多余的，
## 而且会把 Global.night 悄悄重置掉，菜单还没点就已经改了状态。
## 死亡时 toy1/cats/wolf 把 Global.running 置成了 false，钟停着；
## start_night() 会重新打开，所以不用在这儿收尾。
var _leaving := false


func _on_menu() -> void:
	if _leaving:
		return
	_leaving = true
	# **淡黑再走**（用户令 2026-09-02 补的）。原来是硬切：这一屏还亮着，
	# 下一帧突然变成标题屏、然后标题屏再花 3 秒从黑里淡出来 ——
	# 等于"亮 -> 黑 -> 亮"闪了一下。现在这 3 秒和标题屏那 3 秒接成一段。
	#
	# 这一屏身上没有 black_in_out 节点（那是标题屏 / 商店那几块才有的），
	# 所以用 code/scene_fade.gd 现建一层；它挂在场景根底下，
	# 换场景时跟着一起释放，不用手动收。
	await SCENE_FADE.play_out(self)
	if not is_inside_tree():
		return
	get_tree().change_scene_to_file("res://start.tscn")
