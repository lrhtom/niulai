extends Label

## 玩具心灵感应（用户令 2026-08-29）—— 老板视察模式里的一挂。
##
## 挂在 main.tscn 的 `radar/list`（一个 CanvasLayer 底下的 Label）。
## 每帧列出五只现在在几号机位；**牛来妈在窗外、蛇冒头的时候写「在身后」**。
##
## ## 为什么要用 CanvasLayer 而不是直接挂在 player 底下
##
## 用户令是「场景摄像头**上方**实时显示」。监控平板（`player/cam`）是挂在
## Camera2D 底下的 Sprite2D，跟着镜头一起平移、还带着 1.885 的缩放；
## 把这个 Label 挂进那棵树的话：
##
##   · 字号会被那串 scale 乘一遍（56 变成 105），版面全靠猜；
##   · 平板放下去的时候它跟着一起沉下画面。
##
## CanvasLayer 不吃 Camera2D 的变换，坐标就是屏幕坐标，字号 1:1，
## 而且 layer > 0 会画在整个默认层**上面** —— 也就是平板举起来的时候
## 这一块仍然浮在监控画面之上，正是「摄像头上方」要的效果。
##
## ## 但因此必须自己躲开跳杀和黑幕
##
## 跳杀（`player/jumpscare`）和黑幕（`player/black_in_out`）都在默认层 0，
## 而这一层在 0 上面 —— 不管的话，被抓的那一下这几行字会浮在跳杀脸上。
## 所以可见性除了看开关，还要 `and Global.running`：跳杀会把 running 置 false，
## 天亮和断电也一样，一句话把三种场合全躲开了。

const I18N := preload("res://code/i18n.gd")

## 每一行：[名字的翻译 key, Global 里存位置的那个变量名]。
## 名字**复用自定义夜晚那五个 key**（CN_*），不另起一套 —— 同一个角色名
## 在三屏出现，多一份译文就多一处会走偏的地方。
const ROWS := [
	["CN_NIULAI", "toy1_loc"],
	["CN_LEOPARD", "cats_loc"],
	["CN_WOLF", "wolf_loc"],
	["CN_LIULAI_MA", "mama_cow"],
	# 牛来爸**只在买了他之后才列**（见 _build）。没买的话他根本不上场
	# （cow_father.gd 的 _ready 直接 return），列一行 "CAM 03" 是在骗人。
	["CN_PAPA", "father_cow"],
]

## 上面这几行里，哪些要先在商店买了才显示。键 = Global 里的位置变量名，
## 值 = PlayersData 里的旗标名。跟 custom_night.gd 的 LOCKED 是同一个路子。
const NEEDS_BUY := {"father_cow": "papa"}

## 第 16 档**不是机位，是「已经到你身后了」**
## （mama_caw.gd / cow_father.gd 的 toy_data[16]，texture = null，
## 靠 background_look_back 底下那张雪碧图显示）。牛来妈和牛来爸共用这个约定。
## 1..15 才是真机位（12..15 是风管）。
const BEHIND_LOC := 16

## 负数**不是机位，是「已经堵在值班室门口了」** —— 只有牛来的升级体
## （成年牛来）会走到这两个值，见 `code/toy1.gd` 的 AT_DOOR_L / AT_DOOR_R。
##
## **这张表不能不加。** `_where()` 原来是无脑 `"CAM %02d" % loc`，
## 升级体一堵门这一行就会写成「牛来 CAM -1」—— 不报错、不崩，
## 只是屏幕上出现一个不存在的机位号。
const DOOR_LOC := {-1: "RADAR_DOOR_L", -2: "RADAR_DOOR_R"}

## 蛇没有机位 —— 它只有「冒头了 / 没冒头」两态（`Global.snack_is_show`），
## 冒头就在你身后。所以它单独一行，不走上面那张表。
const SNAKE_KEY := "CN_SNAKE"

var _last := ""


func _ready() -> void:
	# 这一屏自己 tr()，别让引擎拿翻好的中文再查一次表。
	auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	I18n.locale_changed.connect(_on_locale)
	_apply_font()


func _exit_tree() -> void:
	# autoload 活得比场景久；不断开的话，下一次有人切语言就是一次
	# "Attempt to call function on a previously freed instance"。
	if I18n.locale_changed.is_connected(_on_locale):
		I18n.locale_changed.disconnect(_on_locale)


func _on_locale(_code: String) -> void:
	_apply_font()
	_last = ""              # 逼下一帧重建文本（名字要换语言）


## 字体和字号**成对换**：term5x7 是 7px 字模、cjk.ttf 是 12px 原生，
## 同一个字号下实际字高差 1.7 倍，只换字体不换字号，切到中文这一块会突然缩水。
##
## **只在 _ready 和切语言时调**，不放 _process —— add_theme_font_override
## 每帧调一次会让 Label 每帧重排一次版面，白烧性能。
func _apply_font() -> void:
	var f := I18n.ui_font()
	if f:
		add_theme_font_override("font", f)
	else:
		# 这句 remove 不能省：ui_font() 返回 null 表示"该用引擎默认字体"，
		# 只在有字体时 add 的话，上一门语言留下的覆盖会赖着不走。
		remove_theme_font_override("font")
	add_theme_font_size_override("font_size",
			I18n.ui_font_size(I18N.FONT_SIZE_BODY))


func _process(_dt: float) -> void:
	# 开关关着就整块不显示（用户令：开了才显示，不开不显示）。
	# `Global.running` 那一半是为了躲跳杀 / 黑幕，理由见文件头。
	var on: bool = bool(Global.cheat.get("mind_with_toy", false)) and Global.running
	if visible != on:
		visible = on
	if not on:
		return
	var txt := _build()
	# **只在内容变了才写 text**。每帧赋同一个字符串，Label 也会把版面重排一遍；
	# 五只玩偶几秒才动一次，绝大多数帧这里是原地不动的。
	if txt != _last:
		_last = txt
		text = txt


func _build() -> String:
	var lines: Array[String] = []
	for r in ROWS:
		var flag: String = String(NEEDS_BUY.get(String(r[1]), ""))
		if flag != "" and not bool(PlayersData.get_v(flag)):
			continue
		var loc := int(Global.get(String(r[1])))
		lines.append("%s  %s" % [tr(String(r[0])), _where(loc)])
	# 蛇：冒头 = 在身后，没冒头 = 没出现。
	lines.append("%s  %s" % [tr(SNAKE_KEY),
			tr("RADAR_BEHIND") if Global.snack_is_show else tr("RADAR_AWAY")])
	return "\n".join(lines)


## 一个位置编号怎么写。
##
## **机位号不走 tr()** —— "CAM 03" 两种语言一模一样，塞进翻译表等于多两条
## 永远相同的条目；而且 C / A / M / 数字 / 空格 全在 term5x7 那 69 个字形里，
## 英文档也画得出来。
func _where(loc: int) -> String:
	if loc == BEHIND_LOC:
		return tr("RADAR_BEHIND")
	if DOOR_LOC.has(loc):
		return tr(String(DOOR_LOC[loc]))
	return "CAM %02d" % loc
