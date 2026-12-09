extends Object

## 「第 n 夜」那块琥珀色小牌子 —— 三块屏共用（用户令 2026-08-30）
##
## 用在：
##   · `left_screen_display.gd`  值班台左屏的 HUD
##   · `game_over.gd`            当班中止屏
##   · `you_win_demo.gd`         天亮结算屏
##
## 三处以前各写一句 `load("res://2d/ui/hud/night_%d.png" % clampi(n, 1, 7))`，
## 拿的是 **7 张烤好字的贴图**。2026-08-30 全换成「空牌子 + Label」，两个原因：
##
## 1. **夜数不再封顶。** 难度封顶在第 6 夜，但夜数会一直往上数（第 13 夜、
##    第 40 夜…），而贴图只到 7 —— 第 13 夜会显示"NIGHT 7"，
##    正好把用户要的那件事（只有数字在变）给按死了。
## 2. **那 7 张贴图里的 "NIGHT" 是英文烤进去的。** 中文档下面整块牌子还是
##    英文，违反「界面文字一律 Label + 双语，绝不烤进贴图」那条死命令。
##
## 牌子本身（圆角 + 琥珀描边）还是贴图：`night_plate.png` 就是 night_1.svg
## 去掉全部字形 rect 之后的那两条 rect，所以底板跟原来**一模一样**。
##
## ## 为什么统一用 EL_NIGHT，不跟着人事档案说「正式值班」
##
## 电梯面板和员工档案第 6 夜起改口叫「正式值班 n」（见 players_data.DUTY_FROM），
## 这块牌子**故意不跟**：牌子只有 300x110，字区从 x=24 到 264。
## "REGULAR DUTY 13" 十五个字符按这张牌子的字号要 540 px，塞不下。
## 而且这里是夜班中的 HUD，"现在是第几夜"比"你的编制身份"更该占这块地方。

const PLATE := preload("res://2d/ui/hud/night_plate.png")

## 字号。**7 的倍数**（term5x7 是位图字，非整数倍缩放会糊）；
## 中文档由 `I18n.ui_font_size()` 换算成 48。理由见 note.gd 的 FONT_SIZE。
const FONT_SIZE := 28

## 跟 night_1.svg 里那些字形 rect 同一个色（#d8ad4a）。
const COL := Color(0.8471, 0.6784, 0.2902)


## 把 `sprite` 变成「第 n 夜」的牌子。**可以反复调**（切语言、换夜数都调它）——
## Label 只在第一次建，后面几次只改文字和字体。
##
## ## `custom = true`：只印「夜班」，不印第几夜（用户令 2026-09-02）
##
## 自定义夜的"第 n 夜"是个假数字 —— custom_night.gd 固定用 `start_night(1)` 开局，
## 难度是玩家自己在那一屏调的，跟第几夜没有任何关系。印出来只会误导：
## 玩家会以为自己在打第 1 夜，或者以为这一把算进了进度（它不算，
## `_advance_night()` 开头就 `if custom_night: return`）。
##
## **这一档由调用方传，不在这儿读 Global.custom_night。** 读全局的话三块屏
## 会一起改口，而用户要的只是值班台那台电脑；结算屏要不要跟着改是另一个决定，
## 留给调用方，别让这个工具函数替它们做主。
##
## `sprite` 保持它在场景里的 position / scale 不动：Label 是它的子节点，
## 用的是贴图的局部尺寸，所以 game_over 那边 1.35 倍、左屏那边 0.58 倍
## 都自动跟着走，三处不用各写一套坐标。
static func apply(sprite: Sprite2D, n: int, custom := false) -> void:
	if sprite == null:
		return
	sprite.texture = PLATE
	var lb := sprite.get_node_or_null(^"txt") as Label
	if lb == null:
		lb = Label.new()
		lb.name = "txt"
		# 文案由这里手动 tr()，别让引擎再自动翻一遍 —— 否则切语言那一下引擎会
		# 拿**已经翻好的中文**再去查一次表，查不到就原样留着。同 note.gd。
		lb.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		lb.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lb.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		# 牌子是纯显示，别去抢鼠标 —— 左屏那几个 tab 按钮就在旁边。
		lb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		sprite.add_child(lb)
	# **Sprite2D 默认 centered = true**，贴图中心在原点，所以 Label 要往
	# 左上挪半张图。写死 -150/-55 是不行的：以后换张别的尺寸的底板就错位了。
	var t := Vector2(PLATE.get_size())
	lb.position = -t * 0.5
	lb.size = t
	lb.add_theme_color_override("font_color", COL)
	# **null 要走 remove 而不是 override(null)**：I18n.ui_font() 返回 null
	# 表示"该用引擎默认字体"，override 一个 null 会被当成"没有字体"。同 staff.gd。
	var f := I18n.ui_font()
	if f:
		lb.add_theme_font_override("font", f)
	else:
		lb.remove_theme_font_override("font")
	lb.add_theme_font_size_override("font_size", I18n.ui_font_size(FONT_SIZE))
	# tr() 是 Node 的方法，静态函数里没有 —— 借 sprite 的。
	#
	# 自定义夜那一档**不带 `%`**：EL_NIGHT 里的 `%d` 要靠 `% n` 填掉，
	# 而 HUD_NIGHT_SHIFT 里一个占位符都没有，再 `% n` 会当场报
	# "not all arguments converted"。所以两条路分开写，别想着合成一句。
	#
	# 英文那一档是 `NIGHT` 不是 `NIGHT SHIFT`：牌子字区只有 240 局部像素，
	# term5x7 @28 下 "NIGHT SHIFT" 要 264，会顶破。取 `NIGHT` 正好跟中文
	# 「夜班」对上 —— 平时印 "NIGHT 4"，自定义夜就只剩 "NIGHT"，
	# 差别恰好是那个数字，一眼就懂。
	lb.text = sprite.tr("HUD_NIGHT_SHIFT") if custom else sprite.tr("EL_NIGHT") % n
