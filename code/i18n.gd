extends Node

## I18n —— 全局语言 + 界面字体单例（autoload，名字 `I18n`）
##
## 这一层只管三件事：**当前是哪门语言、这门语言该用哪个字体、下次启动还记得**。
## 翻译文本本身不在这里 —— 那是 i18n/ui.csv 导入出来的两个 .translation，
## 由引擎的 TranslationServer 装着，谁都能直接 `tr("MENU_START")`。
##
## ## 为什么要有这个单例，而不是各页面自己调 TranslationServer
##
## 1. **字体换不换，引擎不管。** `TranslationServer.set_locale()` 只换字符串；
##    界面上那套 5x7 点阵字（term5x7.fnt）里**一个汉字都没有**，切成中文之后
##    文字会变成一片豆腐块。所以每次换语言都得把 Label/Button 的
##    `theme_override_fonts/font` 一起换掉 —— 那就得有个地方统一回答
##    "现在该用哪个字体"，就是 `ui_font()`。
## 2. **持久化只该写一遍。** ConfigFile 的读写路径、键名、默认值散到各页面去，
##    迟早会出现"设置页存了 language、启动那边读的是 lang"这种事。
## 3. **换语言要广播。** 引擎自带的 NOTIFICATION_TRANSLATION_CHANGED 只会
##    自动重翻控件的 `text`，**不会碰字体**；而且本工程的页面是手动
##    `node.text = tr(KEY)` 的（见 settings.gd 的说明），也需要一个明确的
##    时机去刷新。于是这里发 `locale_changed`，谁关心谁接。
##
## ## 字体文件的现状（2026-08-29）
##
## `F_CJK` 那个 ttf **现在可能还不在盘上** —— 另一位 agent 正在下。
## 所以所有用到它的地方都要先 `ResourceLoader.exists()`，拿不到就安静退回
## 默认字体（`ui_font()` 返回 null，调用方按"不覆盖字体"处理）。
## **绝不允许因为缺字体而 push_error / 崩溃**：字体是装饰，语言切换是功能，
## 前者没到位不该把后者一起拖下水。

## 换语言时发。参数是标准化之后的 locale（"en" / "zh_CN"）。
## 页面接了它去做两件事：重设 `text = tr(KEY)`、重设字体。
signal locale_changed(code: String)

## 中文字体。Fusion Pixel Font 12px 等宽 zh_hans（**SIL OFL 1.1，不是 CC0** ——
## 用它要署名并保留字体名，别把它当成 art/lib 里那批 CC0 素材）。
## 2026-08-29 已落地，实测界面要用的那批字零缺字。
##
## `ResourceLoader.exists()` 的保护**留着不删**：文件在，但"存在性检查 + null 兜底"
## 是零成本的，将来换字体 / 做精简导出时它就是唯一挡住崩溃的一层。
const F_CJK := "res://2d/ui/font/cjk.ttf"

## 英文界面用的 5x7 点阵字。工程里已有，标题屏 / 自定义夜的 Label 用的就是它。
## **它只有 ASCII 字形**，中文 locale 下绝对不能用。
const F_TERM := "res://2d/ui/font/term5x7.fnt"

## 第一次启动用哪门语言（用户令 2026-09-08）。**不跟随系统。**
## 玩家改过一次之后就一直用 settings.cfg 里存的那门，这个数只在
## "从来没存过" 那一次生效。
const DEFAULT_LOCALE := "en"

## 第一次启动的主音量（用户令 2026-09-08：「设置里面的音量第一次进入默认 20%」）。
## 跟 `DEFAULT_LOCALE` 同一个性质：**只在"从来没存过"那一次生效**。
## 玩家拖过一次滑条就写进 settings.cfg，之后一直用存的那个 ——
## 每次进设置页都拉回 20% 那是把玩家的选择丢了，不是"默认值"。
const DEFAULT_VOLUME := 0.2

## 支持的语言。顺序 = 设置页里选项的顺序。
## 必须跟 i18n/ui.csv 的表头列（keys,en,zh_CN）一一对上 ——
## 这里多写一个 csv 里没有的，`tr()` 会原样吐出 KEY。
const LOCALES: PackedStringArray = ["en", "zh_CN"]

## 存盘位置。用 `user://` 而不是 `res://`：导出成 exe 之后 res:// 是只读的 pak，
## 写进去会静默失败。
const CFG_PATH := "user://settings.cfg"
const CFG_SECTION := "general"

## 界面基准字号，**填的一律是英文那一档**（term5x7 的尺度）。
## term5x7 是位图字，只能按 56 的整数倍缩放（56 / 112 / …）—— 点阵字没有抗锯齿
## 余地，非整数倍会糊。中文那一档由 `ui_font_size()` 换算，别在外面手写。
const FONT_SIZE_BODY := 56
const FONT_SIZE_TITLE := 112

## 中英字号的配对比例 —— **这是这个文件里最容易被改坏的一个数**。
##
## 两套字都是点阵字，各有各的原生像素高：term5x7 是 7px 字模、SCALE=8，
## 所以 56 = 8 屏幕像素一格、ASCII 步进 48；cjk.ttf 是 12px 原生，
## 96 / 12 = 8，**正好也落在 8 像素一格的网格上，ASCII 步进同样是 48**。
## 于是 56（英）↔ 96（中）是唯一严丝合缝的一对：同一行字换语言前后
## 基线和字宽都不跳。
##
## **只换字体不换字号会一边大一边小**：cjk 在 56 上是 56/12 ≈ 4.67 倍，
## 半像素缩放直接糊。实测要避开的坑档位：8/10/11/13/16/18/20/30/32
## （16→17、20→21、32→33 字高对不上；18=1.5x、30=2.5x 半像素）。
const CJK_SIZE_RATIO := 96.0 / 56.0

## cjk.ttf 的原生像素高。所有中文字号必须是它的整数倍。
const CJK_NATIVE_PX := 12

## **英文那一档的网格 = 7**（term5x7 的字模高就是 7px）。
##
## 降字号时必须踩在这个网格上：56 / 49 / 42 / 35 / 28 / 21 …
## 非 7 的倍数 = 位图字非整数倍缩放 = 糊。
##
## 而且它跟中文那一档天然对齐：`base * 96/56 = base * 12/7`，
## 7 的倍数换算过去正好是 12 的倍数。所以**只要英文档位踩在 7 上，
## 中文档位自动踩在 12 上** —— 两边不用各维护一张表。
const FONT_STEP := 7

## 缩到最小不能低于这个（英文档）。21 = 3 个字模，再小在 2560 的视口上
## 已经是"看得见但读不动"了 —— 那时候该改的是版面，不是字号。
const FONT_MIN := 21

## 缓存住加载好的字体。**每次切语言都 load() 一遍是没必要的**：
## Godot 的 ResourceLoader 自己有缓存不假，但每次 load 仍然要走一遍路径解析，
## 而切语言这件事会连带刷新几十个控件。
var _font_cjk: Font = null
var _font_term: Font = null

## CJK 字体缺失时只抱怨一次。**不用 push_error**（那是给"不该发生的事"用的），
## 用 print 留个痕就够 —— 字体没到位是当前已知的临时状态，不是 bug。
var _warned_cjk := false


func _ready() -> void:
	# autoload 不受场景切换影响，语言状态跟着它一路活到退出。
	_load_font(F_TERM)
	_load_font(F_CJK)
	var saved := _read_cfg()
	# **推音量这一步必须在 `_read_cfg()` 外面。** 它读到文件才会往下走，
	# 第一次启动根本没有 settings.cfg，会在开头就 return "" ——
	# 推音量写在里面的话，全新安装那一次**一次都不会执行**。
	#
	# 这在默认值还是 1.0 的时候看不出来（1.0 = 0 dB，正好就是总线的初值），
	# 2026-09-08 默认改成 0.2 之后就是真 bug 了：设置页的滑条显示 20%，
	# 声音却是 100% ——**界面和实际不一致，而且只有全新安装才复现**。
	apply_master_volume()
	if saved.is_empty():
		# 没存过 = 第一次玩。**一律先给英语**（用户令 2026-09-08
		# 「第一次打开默认语言英语」）。
		#
		# 上一版是 `system_locale()`（跟随系统）。改掉的理由是发行面向的是
		# 所有人，而中文玩家在主菜单第一屏就能一眼看到「设置」并切回来；
		# 反过来，一个非中文玩家撞上一屏汉字就找不着设置在哪了。
		#
		# `system_locale()` **留着没删** —— 它还被用在别处/测试里，
		# 而且哪天要改回"跟随系统"只要把这一行换回去。
		saved = DEFAULT_LOCALE
	_set_locale_internal(saved, false)


# ============================================================================
#  语言
# ============================================================================
## 系统语言猜一门出来。`OS.get_locale()` 在中文 Windows 上是
## "zh_CN" / "zh_TW" / "zh_HK" 之类，**只看前缀 "zh" 就够了** ——
## 本工程只有简繁不分的一套中文，硬去区分 CN/TW 只会多出一条永远走不到的分支。
##
## **`raw` 那个参数是给测试用的**，正常调用不要填。理由：这条分支只在
## "第一次启动 + 系统是中文" 时才走到，而开发机的系统语言是英文，
## 不留个口子就永远验不到它 —— 引擎的 `--language` 只影响编辑器，
## 运行时的 `OS.get_locale()` 不吃那一套（2026-08-29 实测）。
func system_locale(raw: String = "") -> String:
	if raw.is_empty():
		raw = OS.get_locale()
	if raw.begins_with("zh"):
		return "zh_CN"
	return "en"


func current_locale() -> String:
	return TranslationServer.get_locale()


func is_cjk() -> bool:
	return current_locale().begins_with("zh")


## 切语言。**这是外面唯一该调的入口** —— 别直接调 TranslationServer.set_locale()，
## 那样存不了盘、也不会有人收到 locale_changed，字体就换不过去。
func set_locale(code: String) -> void:
	_set_locale_internal(code, true)


func _set_locale_internal(code: String, persist: bool) -> void:
	if not LOCALES.has(code):
		# 存档里是个不认识的值（手改过 / 旧版本留下的），退回默认而不是照单全收：
		# 设成一个没有翻译的 locale，整个界面会退化成一屏大写 KEY。
		code = LOCALES[0]
	TranslationServer.set_locale(code)
	# **回读一次而不是直接用 code**：TranslationServer 会把 locale 标准化
	# （大小写、分隔符），存进去的和 get_locale() 回来的必须是同一个串，
	# 否则下次启动比对 LOCALES 会莫名其妙地不相等。
	var norm := TranslationServer.get_locale()
	if persist:
		_write_cfg(norm)
	locale_changed.emit(norm)


# ============================================================================
#  字体
# ============================================================================
## 当前语言该用的界面字体。
##
## **返回 null 是合法结果，不是错误** —— 表示"没有可用的自定义字体，
## 请调用方别覆盖，让引擎用默认字体"。中文字体还没下载好的时候就是这样。
## 调用方的正确写法：
##     var f := I18n.ui_font()
##     if f: lb.add_theme_font_override("font", f)
##     else: lb.remove_theme_font_override("font")
## **那句 remove 不能省**：从中文切回英文时如果只"有字体才设"，
## 上一门语言留下的覆盖会赖着不走。
##
## **必须跟 `ui_font_size()` 成对用**：两套点阵字的原生像素高不一样
## （term5x7 = 7px、cjk = 12px），只换字体不换字号会一边大一边小。
func ui_font() -> Font:
	if is_cjk():
		return _load_font(F_CJK)
	return _load_font(F_TERM)


## **不看当前语言，永远给 CJK 字体。** 给"两种语言下都要显示同一串汉字"的控件用 ——
## 目前只有设置页那颗写着"中文"的语言按钮：它在英文界面里也必须是"中文"
## （让人在一屏看不懂的英文里也能认出自己的母语），
## 而 term5x7 里**一个汉字都没有**，跟着 locale 走就是两个豆腐块。
##
## 更一般地：**只要控件的文字里有 term5x7 画不出的字符（首先是汉字），
## 就该改用这个而不是 `ui_font()`。**
##
## **别把字形表写死在注释或判断里 —— 它会变。** 2026-09-08 那套点阵字
## 就从 69 个字形扩到了 83 个（补上了 `% , ! ( ) [ ] & < >`）。
## 要用某个特殊字符之前，跑一次 `python art/script/check_i18n_glyphs.py`，
## 那才是现场的事实。汉字是唯一永远不在里面的那一类。
##
## 返回 null 的含义跟 `ui_font()` 一样：字体不可用，调用方别覆盖。
## 调用方拿到 null 时应当退回 `ui_font()`，**而不是把控件晾在引擎默认字体上** ——
## 引擎默认字体虽然有汉字，但尺度跟这一屏差得远，一个控件突然变个样比缺字还显眼。
func cjk_font() -> Font:
	return _load_font(F_CJK)


## 当前语言该用的字号。**参数填英文那一档**（56 / 112），中文的由这里换算。
##
## 用法跟 `ui_font()` 成对出现，**两个必须一起改**：
##     var f := I18n.ui_font()
##     if f: lb.add_theme_font_override("font", f)
##     else: lb.remove_theme_font_override("font")
##     lb.add_theme_font_size_override("font_size", I18n.ui_font_size(56))
##
## 换算之后**吸附到 CJK_NATIVE_PX 的整数倍**：cjk.ttf 是 12px 原生的点阵字，
## 非整数倍缩放会糊成一片（56*96/56=96 → 96/12=8 整；112 → 192 → 16 整，
## 两个基准档位本来就是整的，吸附这一步是给以后新加的档位兜底的）。
func ui_font_size(base: int) -> int:
	if not is_cjk():
		return base
	return cjk_font_size(base)


## 无条件把"英文那一档"换算成"中文那一档"（56→96、112→192），**不看当前语言**。
## 跟 `cjk_font()` 成对用：字体钉死成 CJK，字号也必须跟着钉死，
## 否则英文界面下会拿 cjk.ttf 去画 56 —— 56/12 ≈ 4.67 倍，半像素缩放糊成一片。
func cjk_font_size(base: int) -> int:
	var px := int(round(float(base) * CJK_SIZE_RATIO / float(CJK_NATIVE_PX)))
	return maxi(px, 1) * CJK_NATIVE_PX


# ============================================================================
#  自适应字号（用户令 2026-09-08：「这个项目全部 2d 字体应该是自适应文本框大小」）
# ============================================================================
## 让一段文字塞进 `max_w` 宽，返回**英文那一档**的字号。
##
## ## 为什么必须有这个东西
##
## 这一屏的每个框都是按**中文**那一档留的宽（memory/ui-text-label-i18n），
## 但**英文经常更宽**：「确定删除这个玩家？」9 个汉字，换成
## "DELETE THIS PLAYER FOR GOOD?" 是 28 个字符 —— term5x7 的 ASCII 步进是
## 字号的 6/7，28 x 30 = 840，比 9 x 60 = 540 宽出一半。
## 于是中文下排得好好的框，英文下字直接冲出框外（2026-09-08 用户截图）。
##
## 反过来也有：玩家自己起的名字长度完全不可控。
##
## 所以**凡是宽度有上限的文字，都该走这里**，而不是挑一个"应该够用"的字号。
##
## ## 降档踩网格，不做连续缩放
##
## 两套字都是点阵字：term5x7 只能按 7 的整数倍、cjk.ttf 只能按 12 的整数倍
## （见 FONT_STEP / CJK_NATIVE_PX）。连续缩放（比如按宽度比例乘一下）
## 会落在半像素上，糊得比溢出还难看。所以一档一档往下试，
## 每档都是合法档位，缩完仍然锐利。
##
## `f` 不给就用当前语言那套字（`ui_font()`）。**字体和字号必须同源** ——
## 拿 cjk 的字去量 term 的宽，量出来的数没有意义。
## `f` 不给就用当前语言那套字。**`pin_cjk` 是单独一个参数，不从 `f` 推**：
## "调用方传了字体"和"这个控件钉死 CJK"是两件事 —— `os_ui.font()` 在英文下
## 传进来的是 term5x7，要是按"传了字体就当钉死 CJK"来算字号，
## 量宽用的就是 cjk 那一档（96 而不是 56），缩出来的结果整体偏小一半。
##
## **多行按最宽那行算**：`get_string_size()` 不认换行符，整串塞进去会被
## 当成一行、算出三倍宽，于是白白缩掉两档。
func fit_size(txt: String, base: int, max_w: float, f: Font = null,
		pin_cjk: bool = false, min_base: int = FONT_MIN) -> int:
	if txt.is_empty() or max_w <= 0.0:
		return base
	var font := f if f != null else (cjk_font() if pin_cjk else ui_font())
	if font == null:
		return base                     # 没字体就别猜，交给引擎默认
	# 起点先吸附到网格上：调用方可能传了 35 之外的怪数
	var b := maxi(min_base, int(round(float(base) / FONT_STEP)) * FONT_STEP)
	while b > min_base:
		if _text_w(txt, b, font, pin_cjk) <= max_w:
			return b
		b -= FONT_STEP
	return min_base


## 一段文字在某个档位下有多宽（屏幕像素）。多行取**最宽那一行**。
## `pinned` = 这个控件钉死 CJK 字体，那么字号也要走 `cjk_font_size()`。
func _text_w(txt: String, base: int, font: Font, pinned: bool) -> float:
	var px := cjk_font_size(base) if pinned else ui_font_size(base)
	var w := 0.0
	for line: String in txt.split("\n"):
		w = maxf(w, font.get_string_size(
				line, HORIZONTAL_ALIGNMENT_LEFT, -1.0, px).x)
	return w


## 把字体 + **按宽度缩过的字号**一起设到一个控件上，返回实际用的英文档位。
##
## `max_w <= 0` 就是不限宽，退化成普通的"设字体设字号"。
## `pin_cjk` = 这个控件的文字里可能有汉字（玩家名字、语言选择器…），
## 字体钉死 cjk.ttf，别跟着 locale 走 —— 否则英文界面下是一串豆腐。
##
## **这是全项目设界面字体的唯一入口**，别再各处手写
## `add_theme_font_override` + `add_theme_font_size_override` 那两句：
## 那样写的地方一定会漏掉"英文比中文宽"这件事。
func apply_font(c: Control, base: int, max_w: float = 0.0,
		pin_cjk: bool = false) -> int:
	if c == null:
		return base
	var f := cjk_font() if pin_cjk else ui_font()
	if f == null and pin_cjk:
		f = ui_font()
		pin_cjk = false
	var txt := ""
	if c is Label:
		txt = (c as Label).text
	elif c is Button:
		txt = (c as Button).text
	elif c is LineEdit:
		txt = (c as LineEdit).text
	# 量宽用**这个控件真正会用的那套字**（`f`）和**它自己的档位规则**
	# （`pin_cjk`）。两个都要传对，缺一个量出来的宽就没有意义。
	var b := fit_size(txt, base, max_w, f, pin_cjk) if max_w > 0.0 else base
	if f == null:
		c.remove_theme_font_override("font")
	else:
		c.add_theme_font_override("font", f)
	c.add_theme_font_size_override("font_size",
			cjk_font_size(b) if pin_cjk else ui_font_size(b))
	return b


## 加载 + 缓存。**存在性检查在前**：直接 load() 一个不存在的路径，
## Godot 会往控制台喷一行红字（"No loader found"），
## 而字体缺失在当前阶段是预期内的，不该看着像出了事。
func _load_font(path: String) -> Font:
	if path == F_CJK and _font_cjk != null:
		return _font_cjk
	if path == F_TERM and _font_term != null:
		return _font_term
	if not ResourceLoader.exists(path):
		if path == F_CJK and not _warned_cjk:
			_warned_cjk = true
			print("[I18n] CJK font not present yet (%s) -> falling back to engine default." % path)
		return null
	var f := ResourceLoader.load(path) as Font
	# exists() 为真也可能 load 失败：文件在盘上但**还没被引擎导入**
	# （没有 .import，运行时就取不到资源）。所以 null 检查不能省。
	if f == null:
		if path == F_CJK and not _warned_cjk:
			_warned_cjk = true
			print("[I18n] CJK font exists but failed to load (%s) -> engine default." % path)
		return null
	if path == F_CJK:
		_font_cjk = f
	else:
		_font_term = f
	return f


## 中文字体到底能不能用。设置页拿它给"中文"那个选项加提示，
## 也方便探针脚本一眼看出当前是哪种状态。
func has_cjk_font() -> bool:
	return _load_font(F_CJK) != null


# ============================================================================
#  持久化（user://settings.cfg）
# ============================================================================
## 主音量，0.0…1.0 的线性值。存这里而不是各自去读 AudioServer：
## AudioServer 存的是 dB，来回换算两边取整会飘。
var master_volume := DEFAULT_VOLUME


## 读设置。返回存着的 locale；**没存过就返回空串**（区别于"存了个空的"）。
## 顺便把音量一并读回来 —— 一个 ConfigFile 两件事，别开两个文件。
func _read_cfg() -> String:
	var cfg := ConfigFile.new()
	# load() 返回 Error，**文件不存在也走这条**（ERR_FILE_NOT_FOUND），
	# 不是异常情况，第一次启动本来就没有。
	if cfg.load(CFG_PATH) != OK:
		return ""
	master_volume = clampf(
			float(cfg.get_value(CFG_SECTION, "master_volume", DEFAULT_VOLUME)), 0.0, 1.0)
	return str(cfg.get_value(CFG_SECTION, "locale", ""))


## 写设置。**每次都整份重写**：先 load 再 set 再 save，
## 这样别的键（音量）不会被语言这一次写盘擦掉。
func _write_cfg(locale: String) -> void:
	var cfg := ConfigFile.new()
	cfg.load(CFG_PATH)  # 失败也无所谓，那就是从空的开始
	cfg.set_value(CFG_SECTION, "locale", locale)
	cfg.set_value(CFG_SECTION, "master_volume", master_volume)
	var err := cfg.save(CFG_PATH)
	if err != OK:
		print("[I18n] settings save failed: %d (%s)" % [err, CFG_PATH])


## 存音量。设置页拖完滑条调它。
func set_master_volume(v: float) -> void:
	master_volume = clampf(v, 0.0, 1.0)
	apply_master_volume()
	_write_cfg(current_locale())


## 把线性音量推给 Master 总线。
##
## **0 要特判成静音**：`linear_to_db(0)` 是 -inf，某些平台上把 -inf 塞进
## AudioServer 会得到 nan。而且这里用 bus 0 而不是按名字找 ——
## 本工程没有自定义 bus layout，只有引擎默认的那条 Master。
func apply_master_volume() -> void:
	if master_volume <= 0.0:
		AudioServer.set_bus_mute(0, true)
		return
	AudioServer.set_bus_mute(0, false)
	AudioServer.set_bus_volume_db(0, linear_to_db(master_volume))
