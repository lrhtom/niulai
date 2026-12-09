extends Control

## promotion.tscn 的根 —— **升职**的专属恭喜页
##
## ## 什么时候会看到这一页（两种，一个存档各一次）
##
##   转正   第 5 夜打完，实习生 -> 正式员工（用户令 2026-09-10「如果第 5 夜完成后
##          转正也使用特殊胜利画面」）。判定在 global.gd 的 `_promote()`
##   升经理 **正式员工**在自定义夜把五只全调到 20 并且打通（用户令 2026-09-02）。
##          判定和发钱在 `_settle_exam()`
##
## 演哪一版由 `Global.promo_kind` 说了算（"staff" / "manager"），`_go_win()` 切过来
## 之前写好，这一页进场读完就清空。空串按升经理算 —— 那是这一页原来唯一的用法。
## 这一页连"升没升"都不判断，能被切到这儿就说明已经升了。
##
## 已经是正式员工 / 经理再打，走的是带时间的普通通关屏 you_win_demo.tscn
## （用户令）。所以每一版一个存档只会出现一次，值得多花点力气。
##
## ## 特效不在这个文件里
##
## 烟花和碎屑都在 `code/fireworks.gd`，这儿只是挂一个上去
## （通关屏 you_win_demo 也挂同一个，只是不开碎屑）。
##
## **这一页自己只画底色**，画在根节点的 `_draw()` 里 —— CanvasItem 是先画自己
## 再画孩子，所以底色天然在最下面。特效层挂上去之后要 `move_child(fx, 0)`
## 挪到所有 Label 前面，不然 `add_child` 追加到最后就把字全埋了。
##
## 反过来说：**别给这个场景加背景用的 ColorRect 子节点**，那会盖住特效。
##
## ## 底图：2F 那两间办公室（用户令 2026-09-13）
##
##     「渲染一个小员工办公室的png画面 如果玩家打过第5夜转正 那么跳转到这里 并且使用打字特效恭喜
##       如果升经理 也 渲染2楼经理办公室的图像并且使用打字特效恭喜」
##
##     转正    2d/promotion/staff.png    2F 集团员工办公室·东（offe），灯全开、人眼机位
##     升经理  2d/promotion/manager.png  2F 经理办公室（mgr）
##
## 渲染在 `art/script/build_promo_office.py`（屋子原样建、只开灯换机位），`post_promo_office.py` 搬进来。
## **画在 `_draw()` 里**（同上面「底色」那条：根节点先画自己、再画孩子，烟花和字自然在它上面）。
## 上面压一层暗幕，中间那条字最密的地方最暗 —— 不压的话青蓝的正文印在混凝土墙上读不出来。
## 图不在就退回原来的渐变底，这一页照样能用。
##
## ## 五行字一行一行打出来（用户令同上「使用打字特效恭喜」）
##
## 标题 -> 正文 -> 新头衔 -> 钱 -> 返回提示，按顺序打，带打字声（`code/type_fx.gd`，跟进值班室那页同一份）。
## **打字时点一下 = 当场打完，不离开**；打完之后再点才回主菜单 —— 同 code/ending/typer.gd 的规矩：
## 读得快的人不用干等，手快的人也不会一下把整页恭喜跳没了。每行多快、行间停多久是 [假设]。
##
## ## 文案全走 tr()
##
## 见 memory/ui-text-label-i18n。key：
##   升经理  PROMO_T / PROMO_SUB / PROMO_RANK / PROMO_PAY（奖金 = Global.EXAM_PAY）
##   转正    PROMO_STAFF_T / _SUB / _RANK / _PAY（工资 = 第 5 夜那封工资信的数）
##   两版共用 PROMO_BACK。

const I18N := preload("res://code/i18n.gd")
const FX := preload("res://code/fireworks.gd")
const TYPE_FX := preload("res://code/type_fx.gd")

## 两版底图（见文件头「底图」）。`load` 不 `preload`：图没渲出来时这一页照样得能开
const BG_PATH := {"staff": "res://2d/promotion/staff.png", "manager": "res://2d/promotion/manager.png"}
## 暗幕：上下沿多暗 / 中间那条字最密的地方多暗 [假设]
const DIM_EDGE := 0.38
const DIM_MID := 0.66

## ---- 打字（秒 / 字）[假设]。标题短、一下一下地打；正文和钱那两行长，打快一点，不然整页要等七八秒
const CH_TITLE := 0.09
const CH_BODY := 0.035
const CH_RANK := 0.05
const CH_HINT := 0.025
## 开始打之前等淡入走完多少 / 行和行之间停多久
const T_TYPE_LEAD := 0.35
const T_LINE_GAP := 0.22

## 看完去哪儿。**跟 you_win_demo.gd 一样回标题屏** —— 升职是存档级别的变化，
## 回大厅正好能立刻看到电梯面板和商店解锁了什么。
const NEXT_SCENE := "res://start.tscn"

## 进来之后多久才认点击。烟花从升空到炸开要 ~0.9 秒，不设门槛的话
## 玩家手指还压在上一屏就会把整页跳过去（同 shift_result.gd 的处理）。
const ARM_SECS := 1.4
const FADE_IN := 0.7
const FADE_OUT := 0.6

# ---------------------------------------------------------------- 配色
const C_BG0 := Color(0.024, 0.035, 0.051)      ## 顶部
const C_BG1 := Color(0.055, 0.075, 0.098)      ## 中段稍亮
const C_TITLE := Color(1.0, 0.847, 0.451)      ## 金：恭喜
const C_SUB := Color(0.588, 0.804, 0.824)      ## 青蓝：正文
const C_RANK := Color(0.541, 0.855, 0.588)     ## 绿：新头衔
const C_PAY := Color(0.973, 0.690, 0.376)      ## 琥珀：钱
const C_DIM := Color(0.290, 0.408, 0.431)      ## 暗青：提示
## 有底图时提示那行用这个：原来的暗青是给纯色渐变底配的，压在照片上（尤其画面下沿暗幕浅的地方）读不出来
const C_DIM_ON_PHOTO := Color(0.62, 0.72, 0.74)

var _t := 0.0
## 这一次演哪一版："staff" 转正 / "manager" 升经理（进场时从 Global.promo_kind 读）
var kind := "manager"
var _armed := false
var _leaving := false
var _fade: ColorRect
var _vp := Vector2(2560, 1600)
var _bg_tex: Texture2D
## 正在打字 / 玩家点了一下要求当场打完 / 五行都打完了
var typing := false
var _skip := false
var typed_done := false
## 探针读：一共响了几下
var clicks := 0
## 探针用：放快几倍
var speed := 1.0
var _sfx: AudioStreamPlayer
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	# **不能用 get_viewport_rect()**：headless 下它永远返回 64x64
	# （见 memory/godot-verify-loop），底色会只铺左上角一小块。
	_vp = Vector2(
			float(ProjectSettings.get_setting("display/window/size/viewport_width", 2560)),
			float(ProjectSettings.get_setting("display/window/size/viewport_height", 1600)))
	# 一次性口信：读完就清，不然下一次别的路子切进来会演错版
	if String(Global.promo_kind) == "staff":
		kind = "staff"
	Global.promo_kind = ""
	var bg_path := String(BG_PATH.get(kind, ""))
	_bg_tex = load(bg_path) as Texture2D if ResourceLoader.exists(bg_path) else null
	if _bg_tex == null:
		push_warning("promotion: 底图 %s 不在，退回渐变底 —— 跑 build_promo_office + post_promo_office" % bg_path)
	queue_redraw()
	_rng.randomize()
	_sfx = TYPE_FX.make_player(self)
	var fx := Node2D.new()
	fx.name = "fx"
	fx.set_script(FX)
	fx.set("confetti", true)          # 升职这一页连纸屑一起下
	add_child(fx)
	move_child(fx, 0)                 # 排到所有 Label 前面 = 画在字下面
	_build_fade()
	# 「点哪儿都行」用一层铺满全屏的透明 TextureButton，不用 _unhandled_input ——
	# 理由见 code/shift_result.gd 里同一处的说明（以后往这一页加任何 Control，
	# 鼠标事件都不会再走到 _unhandled_input）。
	var click := get_node_or_null(^"click") as BaseButton
	if click:
		click.pressed.connect(_go_next)
	else:
		push_error("promotion: 场景里少了那层 click —— 点哪儿都出不去")
	# **MAIN MENU 按钮**（用户令 2026-09-02：考核成功页也要有主菜单）。
	# 用的就是 game_over / you_win_demo / 标题屏那颗贴图（go_menu_*.png），
	# 位置也照抄那两屏的 1000,1244 —— 三块结算屏的按钮该在同一个地方，
	# 玩家的手不用重新找。
	#
	# 它跟那层"点哪儿都行"**同时存在**，两条路都通到 `_go_next()`：
	# 按钮排在 `click` 后面 = 输入上压在它上面，所以点按钮走按钮，
	# 点别处走那一层。留着 click 是因为这一页是庆祝页，不该让人找按钮。
	var menu := get_node_or_null(^"menu") as BaseButton
	if menu:
		menu.pressed.connect(_go_next)
	else:
		push_warning("promotion: 场景里没有 menu 按钮 —— 只能靠点空白处返回")
	_apply()
	for l: Label in _lines():
		TYPE_FX.prep(l)
	I18n.locale_changed.connect(_on_locale)
	print("[promotion] 升职恭喜页：%s" % ("实习生 -> 正式员工" if kind == "staff"
			else "正式员工 -> 经理"))
	# **从黑里淡出来**（2026-09-02）。上一屏是值班室，切过来是硬切；
	# 不淡的话烟花是"啪"地出现在眼前，而不是"天亮了"。
	await _fade_from_black()
	await _type_all()


func _exit_tree() -> void:
	# I18n 是 autoload，活得比场景久；不断开的话下一次切语言就是一次
	# "Attempt to call function on a previously freed instance"。
	if I18n.locale_changed.is_connected(_on_locale):
		I18n.locale_changed.disconnect(_on_locale)


func _on_locale(_code: String) -> void:
	_apply()


## 只管"多久之后才认点击"。特效自己在 fireworks.gd 里跑。
func _process(dt: float) -> void:
	if _armed:
		return
	_t += dt
	if _t >= ARM_SECS:
		_armed = true


## 键盘。鼠标不走这儿 —— 见 `click` 那一层的说明。
func _unhandled_input(e: InputEvent) -> void:
	if _leaving:
		return
	if e.is_action_pressed("ui_accept") or e.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_go_next()


func _go_next() -> void:
	if _leaving:
		return
	# 还在打字：这一下只是"当场打完"，不走（见文件头「五行字一行一行打出来」）
	if not typed_done:
		_skip = true
		return
	if not _armed:
		return
	_leaving = true
	var tw := create_tween()
	tw.tween_property(_fade, "color:a", 1.0, FADE_OUT).set_trans(Tween.TRANS_SINE)
	await tw.finished
	# **全黑之后才切**：不等的话这个场景连同黑幕一起被释放，看到的是闪一下。
	get_tree().change_scene_to_file(NEXT_SCENE)


# ============================================================ 画
func _draw() -> void:
	var area := _area()
	var bands := 32
	var bh := area.y / float(bands)
	if _bg_tex != null:
		# 底图按 cover 铺满（窗口比 16:10 宽 / 窄都不露边），居中裁
		var ts := Vector2(_bg_tex.get_size())
		var k := maxf(area.x / ts.x, area.y / ts.y)
		var sz := ts * k
		draw_texture_rect(_bg_tex, Rect2((area - sz) * 0.5, sz), false)
		# 暗幕：上下沿淡、中间那条字最密的地方最深。
		#
		# **按整像素切、一条都不许跟下一条重叠**：下面那个不透明渐变底是每条多画 1 像素防缝的，
		# 照抄到半透明暗幕上，重叠那一行被压两遍，满屏一道道细横线（截图放大当场看出来的）。
		# 条数也多一倍，免得一格一格的台阶看得出来。
		var n := 96
		for i in n:
			var y0 := floorf(area.y * float(i) / float(n))
			var y1 := floorf(area.y * float(i + 1) / float(n))
			var t := (float(i) + 0.5) / float(n)
			draw_rect(Rect2(0.0, y0, area.x, y1 - y0),
					Color(0, 0, 0, lerpf(DIM_EDGE, DIM_MID, sin(t * PI))))
		return
	# 没图：原来的渐变底。竖向渐变用一排横条铺 —— draw_rect 不吃渐变，
	# 而为这一层单独做一张 2560x1600 的贴图不值得。
	for i in bands:
		var k := float(i) / float(bands - 1)
		draw_rect(Rect2(0.0, i * bh, area.x, bh + 1.0), C_BG0.lerp(C_BG1, sin(k * PI)))


## 要铺满多大。**窗口比 16:10 宽时画布会比 2560 宽**（stretch aspect = expand），按项目尺寸铺会露边；
## headless 下 size 是 64x64，按项目尺寸兜底
func _area() -> Vector2:
	return Vector2(maxf(size.x, _vp.x), maxf(size.y, _vp.y)) if size.x > 200.0 else _vp


# ============================================================ 版面
func _apply() -> void:
	var f := I18n.ui_font()
	# 两版同一套版面，只换 key 前缀和那一个钱数
	var pre := "PROMO_STAFF_" if kind == "staff" else "PROMO_"
	_put($title, pre + "T", f, I18n.ui_font_size(I18N.FONT_SIZE_TITLE), C_TITLE)
	_put($sub, pre + "SUB", f, I18n.ui_font_size(I18N.FONT_SIZE_BODY), C_SUB)
	_put($rank, pre + "RANK", f, I18n.ui_font_size(I18N.FONT_SIZE_BODY), C_RANK)
	# **先 tr 再 %**：key 里的 `%d` 在 term5x7 里没有字形，原样上屏就是个豆腐块
	# （同 mail.gd 的 MAIL_WAGE_T、shift_result.gd 的 SHIFT_PAY）。
	# 转正那一版写的是第 5 夜的工资（_pay_night 刚发的那封），**不是奖金** ——
	# 转正本身不带钱（global.gd _promote() 那封通知 amount = 0）。
	var amount: int = (PlayersData.wage_for(Global.NIGHT_MAX) if kind == "staff"
			else Global.EXAM_PAY)
	$pay.text = tr(pre + "PAY") % amount
	_font($pay, f, I18n.ui_font_size(I18N.FONT_SIZE_BODY))
	$pay.add_theme_color_override("font_color", C_PAY)
	_put($hint, "PROMO_BACK", f, I18n.ui_font_size(I18N.FONT_SIZE_BODY),
			C_DIM_ON_PHOTO if _bg_tex != null else C_DIM)
	for l: Label in _lines():
		_shadow(l)
		# 打完之后切语言：新那句可能比旧的长，不放开的话会被截在旧长度上
		if typed_done:
			l.visible_characters = -1


func _put(c: Label, key: String, f: Font, fs: int, col: Color) -> void:
	c.text = tr(key)
	_font(c, f, fs)
	c.add_theme_color_override("font_color", col)


## 字底下垫一层投影。**点阵字描边不生效**（没有轮廓可以扩），只有投影两种字体都吃（同 gate.gd）。
## 底图换成真屋子之后必须有 —— 暗幕压得再深，青蓝的字印在亮一点的墙面上边缘还是会吃掉
func _shadow(c: Label) -> void:
	c.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.85))
	c.add_theme_constant_override("shadow_offset_x", 4)
	c.add_theme_constant_override("shadow_offset_y", 4)
	c.add_theme_constant_override("shadow_outline_size", 8)


func _font(c: Control, f: Font, fs: int) -> void:
	if f:
		c.add_theme_font_override("font", f)
	else:
		# 这句 remove 不能省：ui_font() 返回 null 表示"该用引擎默认字体"，
		# 只在有字体时 add 的话，上一门语言留下的覆盖会赖着不走。
		c.remove_theme_font_override("font")
	c.add_theme_font_size_override("font_size", fs)


## 黑幕。代码建、不进场景 —— 场景是手摆的版面，能不碰就不碰
## （同 shift_result.gd/_build_fade 的理由）。
func _build_fade() -> void:
	_fade = ColorRect.new()
	_fade.name = "fade"
	_fade.color = Color(0, 0, 0, 1)          # 一开始全黑，_ready 末尾淡开
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fade.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_fade)                          # 最后一个子节点 = 画在最上面


func _fade_from_black() -> void:
	var tw := create_tween()
	tw.tween_property(_fade, "color:a", 0.0, FADE_IN).set_trans(Tween.TRANS_SINE)
	await tw.finished


# ============================================================ 打字
## 五行，**顺序就是打的顺序**
func _lines() -> Array[Label]:
	return [$title, $sub, $rank, $pay, $hint]


func _type_all() -> void:
	typing = true
	# 淡入的时候就点过了（手指还压在上一屏）：开头那段停顿也不等了，淡入一走完就整页出来
	if not _skip:
		await get_tree().create_timer(T_TYPE_LEAD / maxf(speed, 0.01)).timeout
	var per := [CH_TITLE, CH_BODY, CH_RANK, CH_BODY, CH_HINT]
	var ls := _lines()
	for i in ls.size():
		if not is_inside_tree() or _leaving:
			return
		await TYPE_FX.type_in(self, ls[i], float(per[i]) / maxf(speed, 0.01), _on_char, func(): return _skip)
		if i < ls.size() - 1 and not _skip:
			await get_tree().create_timer(T_LINE_GAP / maxf(speed, 0.01)).timeout
	for l: Label in ls:
		l.visible_characters = -1
	typing = false
	typed_done = true


func _on_char() -> void:
	clicks += 1
	TYPE_FX.click(_sfx, _rng, false)
