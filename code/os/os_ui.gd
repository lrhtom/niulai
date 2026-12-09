extends Object

## 「牛来 OS」的皮 —— 调色板 / 字体 / 控件样式，**全作只有这一份**
##
## 用户令 2026-09-07：「将相关页面全部重写为类似 windows 系统布局」。
## 桌面、任务栏、五个窗口、窗口里的每一颗按钮，样式全部从这里取。
##
## ## 为什么这一套界面是**代码搭的**，不是 .tscn 摆的
##
## 老的三屏（staff / shop / mail）是 `scratchpad/gen_*_tscn.py` 生成的
## .tscn，行是预生成的一池，脚本只填字 —— 那是对的，**因为那三屏的版面是
## 固定的**。这一版不是：窗口是运行时开出来的，开几个、多大、摞在哪儿，
## 全看玩家点了什么。.tscn 里摆不出来。
##
## 那份 .tscn 做法当时的理由是「样式不能有两个出处」。这里靠**这个文件**
## 满足同一条：调色板、字号、StyleBox 全在这儿，各个 app 一行样式都不许自己写。
##
## ## 字号一律填**英文那一档**，而且必须是 7 的倍数
##
## term5x7 是 7px 字模、cjk.ttf 是 12px 原生，换算比 12/7 ——
## 填 7 的倍数才保证换到中文还落在 12 的倍数上（i18n.gd 的 CJK_SIZE_RATIO）。
## 中文那一档由 `I18n.ui_font_size()` 换算，**别在外面手写**。
##
## ## term5x7 只有 69 个字形，写英文文案前先看这一行
##
##     空格 ' - . / 0-9 : ? A-Z a-z
##
## **没有逗号、括号、叹号、百分号、美元号**。所以：
##   · 界面上的短句（按钮、字段名）照老规矩写全大写无标点的英文；
##   · 浏览器里那几页**正文**走 `pin_cjk`（cjk.ttf 的 ASCII 是半角、标点齐全），
##     理由写在 app_browser.gd 的文件头。

const I18N := preload("res://code/i18n.gd")

# ============================================================================
#  颜色
# ============================================================================
## 这四色跟 custom_night.tscn / 老商店页 / 主菜单设置层（`gate_settings.gd`）
## **是同一套值**。换皮要连那几屏一起换，别只改这儿。
## （原来这行还列着 `settings.tscn`，那个场景 2026-09-12 删了。）
const C_KEY := Color(0.9098, 0.6588, 0.3608, 1.0)   ## 琥珀：重点 / 激活 / 选中
const C_INK := Color(0.5882, 0.8039, 0.8235, 1.0)   ## 青蓝：正文
const C_DIM := Color(0.2902, 0.4078, 0.4314, 1.0)   ## 暗青：次要 / 禁用
const C_BAD := Color(0.8500, 0.2800, 0.2600, 1.0)   ## 红：买不起 / 权限不够
## 激活窗口标题栏的**边框和字**（用户令 2026-09-08：
## 「窗口上面的颜色 和字体一样的蓝色边框 + 中间颜色黑色 不要改其他」）。
##
## 所以激活的标题栏是**黑底 + 蓝边 + 蓝字**，不是蓝底。
## 界面别处的琥珀（选中 / 重点）**一点没动** —— 那是另一件事。
## 这个蓝要压在近黑的底上当字用，所以比"当底色"时该有的亮度高一档。
const C_TITLE := Color(0.3608, 0.6392, 0.9490, 1.0)

## 窗体那几档灰。**从暗到亮**：内容区 < 窗体面 < 亮边。
## 值取自老 .tscn 里那几个 StyleBoxFlat（sb_row / sb_edit / sb_row_press），
## 这样新旧两套界面摆在一起是同一个色温。
const C_WELL := Color(0.0275, 0.0392, 0.0471, 1.0)  ## 列表 / 正文区（凹）
const C_FACE := Color(0.0431, 0.0627, 0.0745, 1.0)  ## 窗体面（平）
const C_RAISE := Color(0.0863, 0.1255, 0.1373, 1.0) ## 按钮 / 悬停（凸）
const C_BAR := Color(0.1255, 0.1725, 0.1843, 1.0)   ## 未激活的标题栏
const C_HI := Color(0.2196, 0.2941, 0.3137, 1.0)    ## 亮边（左上）
const C_LO := Color(0.0118, 0.0157, 0.0196, 1.0)    ## 暗边（右下）

## 任务栏。**带 alpha** —— 底下是海报，全不透明会把海报的下沿整条切掉。
const C_TASK := Color(0.0353, 0.0471, 0.0549, 0.94)
## 桌面图标选中时那块底。
const C_SEL := Color(0.9098, 0.6588, 0.3608, 0.22)
## 桌面图标文字底下那块小垫片。**必须有** ——
## 壁纸是可换的，换到浅色那张时琥珀字在上面几乎看不见。
const C_CHIP := Color(0.043, 0.055, 0.062, 0.78)

# ============================================================================
#  字号（英文档；中文档由 I18n 换算）
# ============================================================================
const S_TINY := 28      ## 托盘时间 / 角标 / 表格里的小字（中文 48）
const S_BODY := 35      ## 正文、列表行、按钮、标题栏（中文 60）
const S_HEAD := 42      ## 窗口内容里的小标题（中文 72）
const S_BIG := 49       ## 每个 app 顶上那行大字（中文 84）

# ============================================================================
#  尺寸（视口 2560x1600）
# ============================================================================
const TASK_H := 96      ## 任务栏高
const BAR_H := 72       ## 窗口标题栏高
const EDGE := 5         ## 窗框厚
const PAD := 24         ## 窗口内容四周留白
const ICON := 128       ## 桌面图标图的边长


# ============================================================================
#  字体
# ============================================================================
## 当前该用哪个字体。`pin_cjk` = 不管什么语言都用 cjk.ttf。
##
## **返回 null 是合法的**，意思是"用引擎默认字体"（cjk.ttf 没导入成功时）。
## 调用方必须按 `put()` 里那样处理：null 要 `remove_theme_font_override`，
## 不能只在非 null 时 add —— 上一门语言留下的覆盖会赖着不走。
static func font(pin_cjk := false) -> Font:
	var f := I18n.cjk_font() if pin_cjk else I18n.ui_font()
	# 钉死的控件也要有退路：cjk.ttf 万一没导入，退回当前语言的常规字体，
	# 总比掉到引擎默认字体上强（那样这一个控件会突然变成另一种字体尺度）。
	if f == null and pin_cjk:
		return I18n.ui_font()
	return f


## `base`（英文档）换算成当前该用的字号。**跟 font() 必须成对调** ——
## 只换字体不换字号是 4.67 倍非整数缩放，点阵字直接糊（i18n.gd 有实测表）。
static func fsize(base: int, pin_cjk := false) -> int:
	if pin_cjk and I18n.cjk_font() != null:
		return I18n.cjk_font_size(base)
	return I18n.ui_font_size(base)


## 给一个控件设**已经翻好的**文字 + 当前语言的字体和字号。
##
## `auto_translate_mode` 必须关：文字是调用方自己 `tr()` 过的，
## 让引擎再翻一手的话，`tr()` 的结果会被当成 key 再查一次表
## （查不到就原样吐出来，看着没事，但格式化过的字符串会被打回原形）。
## `max_w > 0` 时**字号会按这个宽度往下缩**（用户令 2026-09-08：
## 全项目 2D 字体自适应文本框大小）。这一屏尤其需要 —— 邮件标题、文件名、
## 玩家自己敲的名字，长度全都不受我们控制。
## 不给就是老行为，一个像素都不变。
static func put(c: Control, txt: String, base := S_BODY,
		pin_cjk := false, max_w := 0.0) -> void:
	if c == null:
		return
	c.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	# Label / Button / LineEdit 都有 text 但没有共同的带 text 的基类，
	# 走 set() 比写三个分支干净。
	c.set("text", txt)
	var f := font(pin_cjk)
	if f != null:
		c.add_theme_font_override("font", f)
	else:
		c.remove_theme_font_override("font")
	var b := base
	if max_w > 0.0:
		b = I18n.fit_size(txt, base, max_w, f, pin_cjk)
	c.add_theme_font_size_override("font_size", fsize(b, pin_cjk))


## 跟 `put()` 一样，但**发现当前字体画不出某个字符就自动换 cjk**。
##
## 给**玩家自己敲进去的字**用：名字、以及任何把名字拼进去的句子
## （邮件抬头、转正通知的正文）。玩家爱打什么打什么 —— 英文 locale 下
## term5x7 只有 69 个字形，一个中文名字会变成一排豆腐块，
## 而且是玩家刚敲进去的字，最难看的那种。
##
## **不要拿它当万能 put。** 界面文案是我们自己写的、能保证在字形表里
## （写完跑 `art/script/check_i18n_glyphs.py` 就知道）；那种情况下走 `put()`，
## 英文档就该是 term5x7 的样子。这个函数只负责兜住"内容不受我们控制"的那几处。
static func put_fit(c: Control, txt: String, base := S_BODY,
		max_w := 0.0) -> void:
	put(c, txt, base, not drawable(txt), max_w)


## 当前 ui 字体画得出这一串字吗。
##
## `null` = 该用引擎默认字体（cjk.ttf 没导入成功时），那是全字库，一律算画得出。
static func drawable(txt: String) -> bool:
	var f := I18n.ui_font()
	if f == null:
		return true
	for i in txt.length():
		if not f.has_char(txt.unicode_at(i)):
			return false
	return true


## 只换字体字号、不动文字（给内容会自己变的控件用，比如时钟）。
## `max_w > 0` 时按控件**当前的** text 缩字号 —— 注意这个函数不改文字，
## 所以内容变了要再调一次，不然缩的是上一句话的宽度。
static func face(c: Control, base := S_BODY, pin_cjk := false,
		max_w := 0.0) -> void:
	if c == null:
		return
	var f := font(pin_cjk)
	if f != null:
		c.add_theme_font_override("font", f)
	else:
		c.remove_theme_font_override("font")
	var b := base
	if max_w > 0.0:
		b = I18n.fit_size(String(c.get("text")), base, max_w, f, pin_cjk)
	c.add_theme_font_size_override("font_size", fsize(b, pin_cjk))


## 一次把 Label / Button 的四种字色全设成同一个色。
##
## Button 的悬停 / 按下 / 焦点各有各的 `font_*_color`，**只设 `font_color`
## 的话鼠标一扫就跳回主题默认的白**（老几屏都是一条一条写的，这里收成一句）。
static func tint(c: Control, col: Color) -> void:
	if c == null:
		return
	for n: String in ["font_color", "font_hover_color", "font_pressed_color",
			"font_focus_color", "font_disabled_color", "font_uneditable_color"]:
		c.add_theme_color_override(n, col)


# ============================================================================
#  样式
# ============================================================================
## 一块平底 + 一圈边。这一套界面里所有面板 / 按钮的底都是它拼的。
static func box(bg: Color, border: Color, bw := 3, radius := 0,
		pad := 0) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(bw)
	sb.set_corner_radius_all(radius)
	if pad > 0:
		sb.content_margin_left = float(pad)
		sb.content_margin_right = float(pad)
		sb.content_margin_top = float(pad) * 0.45
		sb.content_margin_bottom = float(pad) * 0.45
	return sb


## 把一颗按钮做成「凸起的键」—— 这一套界面里的普通按钮长这样。
##
## `key = true` 是重点键（购买 / 领取 / 应用），平时就描琥珀边。
static func button(b: Button, key := false, pad := 20) -> void:
	if b == null:
		return
	var line := C_KEY if key else C_DIM
	b.add_theme_stylebox_override("normal", box(C_FACE, line, 3, 0, pad))
	b.add_theme_stylebox_override("hover", box(C_RAISE, C_KEY, 3, 0, pad))
	b.add_theme_stylebox_override("pressed", box(C_BAR, C_KEY, 3, 0, pad))
	b.add_theme_stylebox_override("focus", box(Color(0, 0, 0, 0), C_KEY, 3, 0,
			pad))
	b.add_theme_stylebox_override("disabled", box(C_WELL, C_LO, 3, 0, pad))
	tint(b, C_INK if not key else C_KEY)
	b.add_theme_color_override("font_disabled_color", C_DIM)
	b.add_theme_color_override("font_hover_color", C_KEY)
	# 自绘光标里那只手（memory/custom-mouse-cursor：五个形状是一起换的，
	# 换形状不会跳回系统白手形）。不设的话按钮跟空白处一个光标。
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	# 焦点框在这套界面里没用 —— 全靠鼠标点，留着只会在按过的键上挂一圈残影。
	b.focus_mode = Control.FOCUS_NONE


## 列表里的一行。**没有外框**，靠底色和左边那条竖杠区分选中，
## 跟老商店 / 邮箱两屏的行是同一个观感。
static func row(b: Button, on: bool) -> void:
	if b == null:
		return
	b.add_theme_stylebox_override("normal",
			box(C_RAISE if on else C_WELL, C_KEY if on else C_LO, 0, 0, 18))
	b.add_theme_stylebox_override("hover", box(C_RAISE, C_KEY, 0, 0, 18))
	b.add_theme_stylebox_override("pressed", box(C_BAR, C_KEY, 0, 0, 18))
	b.add_theme_stylebox_override("focus", box(Color(0, 0, 0, 0),
			Color(0, 0, 0, 0), 0, 0, 18))
	b.add_theme_stylebox_override("disabled", box(C_WELL, C_LO, 0, 0, 18))
	tint(b, C_KEY if on else C_INK)
	b.add_theme_color_override("font_hover_color", C_KEY)
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.focus_mode = Control.FOCUS_NONE


## 凹下去的内容区（列表框 / 正文框 / 输入框的底）。
static func well(p: PanelContainer, pad := 0) -> void:
	if p == null:
		return
	p.add_theme_stylebox_override("panel", box(C_WELL, C_LO, 3, 0, pad))


## 画一圈 Win 味的斜角：左上亮、右下暗。
##
## StyleBoxFlat 的 `border_color` **只有一个颜色**，画不出两色斜角；
## 而两色斜角正是"这是个窗口"的全部视觉线索。所以窗框由 `_draw()` 自己画，
## 这个函数是那一段的公用实现（窗口、任务栏按钮、开始菜单都调它）。
##
## `depth > 0` = 凸起（左上亮），`< 0` = 凹陷（左上暗）。
static func bevel(ci: CanvasItem, r: Rect2, depth := 1, w := 3.0) -> void:
	var a := C_HI if depth >= 0 else C_LO
	var b := C_LO if depth >= 0 else C_HI
	ci.draw_rect(Rect2(r.position, Vector2(r.size.x, w)), a)
	ci.draw_rect(Rect2(r.position, Vector2(w, r.size.y)), a)
	ci.draw_rect(Rect2(Vector2(r.position.x, r.end.y - w),
			Vector2(r.size.x, w)), b)
	ci.draw_rect(Rect2(Vector2(r.end.x - w, r.position.y),
			Vector2(w, r.size.y)), b)


## 载一张 `2d/ui/os/icon/<name>.svg`。
##
## **找不到就返回 null，不报错** —— 图标是装饰，缺一张不该把整个桌面拖垮
## （同 i18n.gd 对字体的处理）。调用方把 TextureRect 留空即可。
static func icon(name: String) -> Texture2D:
	var p := "res://2d/ui/os/icon/%s.svg" % name
	if not ResourceLoader.exists(p):
		return null
	return load(p) as Texture2D
