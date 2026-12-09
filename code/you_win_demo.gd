extends Node2D

## you_win_demo.tscn 的根 —— 撑到 6 点的通关屏
##
## 跟 game_over.gd 是**对称的两屏**：同一套安防终端语言、同样的槽位坐标、
## 同一颗 MAIN MENU 按钮贴图，只是底图换成 you_win.png（标题绿色 + 祝贺行）。
## 版面是 art/svg/gen_you_win.py 烤出来的 2560x1600 静态图，1:1 不缩放。
##
## 这里只往上填一样**动态**的：收工时间。用的就是左屏那套 seg_strip.png，
## 所以两块屏的读数长得一模一样。
##
## ## 「第 n 夜」那块牌子**已经从场景里删掉了**（用户令 2026-09-03）
##
## 上一版是留着节点、只把它 `visible = false`；现在节点本身没了，
## 所以脚本里那句 `$night` 连同藏它的那一句一起去掉 —— 留着的话
## 每次进这一屏都会报 "Node not found: night"（在 _ready 之前就抛）。
##
## 当班中止屏 game_over 那边同时也删了，两屏在这一点上仍然对称。
## 底板贴图和排版逻辑还在 code/night_badge.gd（值班台左屏还在用）。
##
## ## 通关会放烟花（用户令 2026-09-02）
##
## 特效在 code/fireworks.gd，代码建、挂在 `bg` 后面 —— 压在底图上，
## 但在时钟和 MAIN MENU 按钮**下面**，不挡读数也不挡按钮。
## 这一屏**不下碎屑**（用户只要了烟花）；升职恭喜页那边才两样都开。
##
## 时间为什么不写死 "06:00"：Global.time_text() 在 hour >= HOUR_MAX 时
## minute() 返回 0，本来就会给出 "06:00"。走同一个函数的好处是——以后把
## HOUR_MAX 改成别的（比如做个短夜的教学关），这一屏自动跟着对。
##
## ## 2026-09-12：底不再是死的（用户令「全加」动态背景）
##
## 加了两样，**跟 game_over 完全对称**（那边同一天加的同两样）：
##
##   底噪   `code/fx/terminal_fx.gd` 的 `report` 档：极淡的扫描线缓慢往下漂 +
##          一道很宽的亮带循环 + 整幅轻微的亮度起伏。压在 bg 和烟花之上、
##          读数和 MAIN MENU 按钮**之下** —— 这是玩家刚通关在看的屏，
##          底噪的职责是"这块屏是活的"，不是"看我"。
##   打字机 `code/fx/seg_type.gd`：那行 `HH:MM AM` 六格一格一格点亮，
##          打完在后面停一个方块光标一直闪。
##
## 两件都只管画面，一个规则都没碰。

const FX := preload("res://code/fireworks.gd")
const RESULT_SFX := preload("res://code/result_sfx.gd")
const SCENE_FADE := preload("res://code/scene_fade.gd")
const TERM_FX := preload("res://code/fx/terminal_fx.gd")
const SEG_TYPE := preload("res://code/fx/seg_type.gd")

## 开场淡入用多久。比别的屏（1.0）稍慢一点 —— 这是"天亮了"，
## 让烟花从黑里浮出来比一下子亮起来好看。
const FADE_IN := 1.2

## HH:MM 四个数字位，都用 ui/hud/seg_strip.png（hframes = 10，直接改 frame）
@onready var digits: Array[Sprite2D] = [$h10, $h01, $m10, $m01]
@onready var menu_btn: TextureButton = $menu


func _ready() -> void:
	var fx := Node2D.new()
	fx.name = "fx"
	fx.set_script(FX)
	add_child(fx)
	# 烟花按**屏幕**铺（它自己拿项目视口尺寸撒点）：根节点整体缩了 0.9、挪了 128
	# （画面改 16:9 那次），这里反算回去，不然烟花只落在中间那块、左右两条没有
	fx.transform = get_global_transform_with_canvas().affine_inverse()
	# **挪到 bg 后面那一格**：add_child 是追加到最后 = 画在最上面，
	# 那样烟花会盖住时钟读数和 MAIN MENU 按钮。1 号位正好压在底图上、
	# 在其余所有东西下面。
	move_child(fx, 1)
	# 终端底噪摆在 **2 号位** = 底图和烟花之上、读数和按钮之下。
	# 摆在烟花上面是故意的：扫描线连烟花一起罩住，两样才是"同一块屏上的东西"。
	TERM_FX.attach(self, "report", 2)
	# **从黑里淡出来**（用户令 2026-09-02）。原来是硬切：值班室最后一帧
	# 直接跳成这一屏，黑幕淡了半天却在这儿"啪"地亮起来，接缝很明显。
	SCENE_FADE.play(self, FADE_IN)
	# 撑到 06:00 那一声（用户令 2026-09-12「值班成功使用这个」）。**转到这一屏才播**
	RESULT_SFX.play(self, true)
	var t := Global.time_text()          # 到点时是 "06:00"
	digits[0].frame = t[0].to_int()
	digits[1].frame = t[1].to_int()
	digits[2].frame = t[3].to_int()
	digits[3].frame = t[4].to_int()
	# **填完 frame 再接打字机**：seg_type 一挂上就把六格全灭掉等着点，
	# 反过来的话会先按原样（frame 0）闪一帧再被改成真正的读数。
	# 顺序就是读的顺序，冒号和 AM 也算一格（理由见 seg_type.gd 文件头）。
	SEG_TYPE.attach(self, [$h10, $h01, $colon, $m10, $m01, $am], $m01)
	menu_btn.pressed.connect(_on_menu)


## 回主菜单。
##
## 跟 game_over.gd 一样**不在这儿调 start_night()** —— 归位是菜单上
## START NIGHT 的活（start.gd 的 _on_start 调 start_night(1)）。
## 在这儿调只会在玩家还没点菜单前就把 Global.night 改掉。
##
## 想做"过关进下一夜"的话，改这里：Global.start_night(Global.night + 1)
## 然后切回 main.tscn，而不是回菜单。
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
