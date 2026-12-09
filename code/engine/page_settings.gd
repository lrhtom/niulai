extends "res://code/engine/eng_page.gd"

## 页 6 —— 全局设置（用户没点名、但一局 FNAF 必须有的那些开关）
##
##     夜晚      几个小时 / 每小时多少秒
##     电量      开关 / 起始 / 各项耗电 / 断电后谁来 / 断电多久来
##     时间怎么显示  每个整点画字还是画图 + 每点的字 / 图 + 字体（用户令 2026-09-12）
##     电量怎么显示  「剩余电量」/「耗电」/ 那排格子，各自画字还是画图 + 字体
##     监控      翻板时间 / 雪花 / 自定义地图底图
##     自定义夜  解锁条件 / 背景
##     过场      每夜开场 / 6 AM / GAME OVER / 通关
##     幕后      图 + 每张一句话
##     音频      各种音效槽（不填就用运行时合成的替身）
##     AI        base_url / key / 模型（存 settings.cfg，**不进项目**）
##     语言      导出游戏的界面语言（zh / en）+ 项目名
##
## ## 中间那块：**夜班画面**摆放台 + 项目卡
##
## 用户令 2026-09-10「显示位置 旋转 大小自定义」圈了夜班画面上那几块
## （时间 / 电量 / 监控条 / 电话字幕 / 地图 / 机位名 / REC）。它们归这一步：
## 时间对着「夜晚」、电量对着「电量」、地图和机位名对着「监控」—— 右边改规则，
## 中间看它们在屏幕上摆在哪。两个画面（看办公室 / 看监控）挪的是**同一份数据**。
## 原来占满中间的那张「项目在哪儿」卡挪到了摆放台下面。

const EXPORT := preload("res://code/engine/eng_export.gd")
const ST := preload("res://code/engine/eng_stage.gd")

## ## 选中一件 = 右边换成它的属性（用户令 2026-09-10「会有地方显示这些 ui 的属性，
## 并且布局参考 godot」）
##
## 跟 Godot 一样：点画面上的一件，检查器就是它（eng_stage.Props：位置 / 大小 ……）；
## 点画面空白处或者属性面板底下「返回这一页的设置」，右边回到这一页自己的那张表。

## ## 哪几组**默认折起来**（用户令 2026-09-08「常用在外，高级折叠」）
##
## 留在外面的是「项目 / 夜晚 / 电量」——做一个游戏一定会碰的三样。
## 其余七组折起来：不是不给，是**第一眼别把人吓住**。
##
## 折叠是**建完之后再折**（`_apply_folds`），不是建的时候分叉：
## refresh() 里那一长串 `W.row(_form, ...)` 一个字都不用改，
## 以后加一行设置也不用管折叠这回事。
const FOLDED: Array[String] = ["FE_S_CLOCK", "FE_S_POWER_LOOK", "FE_S_CAMERA", "FE_S_CUSTOM",
	"FE_S_SCREENS", "FE_S_EXTRAS", "FE_S_AUDIO", "FE_S_MUSIC", "FE_S_AI", "FE_S_MAINT"]

var _form: VBoxContainer
var _info: VBoxContainer
var _hud: ST.StageEditor
## 摆放台现在画的是哪个画面：false = 看办公室，true = 看监控
var _hud_cam := false
var _hud_tabs: Array[Button] = []
var _info_pan: PanelContainer
var _info_btn: Button
## 右边现在是不是某一件的属性面板（ST.Props）；null = 这一页自己的表
var _props: Control = null

## 下面那张项目卡的高（展开时）。四行字 + 两颗按钮，多的滚。
const INFO_H := 380


func build() -> void:
	# 开关全进右边检查器；中间那块：上面夜班画面摆放台，下面「这个项目在哪儿」
	_form = insp_box()
	var col := VBoxContainer.new()
	col.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	col.add_theme_constant_override("separation", 10)
	add_child(col)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 10)
	col.add_child(top)
	var h := W.head(top, "FE_HUD")
	h.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for i in 2:
		var b := W.button(top, "FE_HUD_VIEW_CAM" if i == 1 else "FE_HUD_VIEW_OFFICE", false)
		b.focus_mode = Control.FOCUS_NONE
		b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		b.pressed.connect(func(): _hud_cam = i == 1; _sync_hud())
		_hud_tabs.append(b)
	W.note(col, "FE_HUD_NOTE")
	# 说明上面那句已经讲了怎么拖，摆放台就不再挂自己那句（两句说同一件事）
	_hud = ST.StageEditor.new("")
	_hud.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_hud.edited.connect(dirty)
	_hud.stage.selected.connect(func(_id: String): _inspect())
	_hud.stage.moving.connect(func(_id: String): _sync_props())
	_hud.edited.connect(_sync_props)
	col.add_child(_hud)
	# 项目卡：原来是 form(self) 占满中间；现在**折在摆放台下面**，点开才占地方
	# （它是「东西存在哪儿」，做游戏的时候用不着一直看着）。
	_info_btn = Button.new()
	_info_btn.focus_mode = Control.FOCUS_NONE
	_info_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_info_btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	_info_btn.custom_minimum_size = Vector2(0, W.ROW_H - 8)
	UI.row(_info_btn, false)
	_info_btn.pressed.connect(func():
		_info_pan.visible = not _info_pan.visible
		_info_label())
	col.add_child(_info_btn)
	var pan := PanelContainer.new()
	pan.custom_minimum_size = Vector2(0, INFO_H)
	pan.visible = false
	UI.well(pan, 20)
	col.add_child(pan)
	_info_pan = pan
	_info_label()
	var sc := ScrollContainer.new()
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	pan.add_child(sc)
	_info = VBoxContainer.new()
	_info.add_theme_constant_override("separation", 12)
	_info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.add_child(_info)


## 折叠按钮上那行字：跟右边那几组一样用 + / - 当记号
func _info_label() -> void:
	var open_now := _info_pan != null and _info_pan.visible
	UI.put_fit(_info_btn, ("-  " if open_now else "+  ") + tr("FE_S_PATHS"), UI.S_TINY)
	UI.tint(_info_btn, UI.C_KEY if open_now else UI.C_INK)


func refresh_lang() -> void:
	super.refresh_lang()
	if _info_btn != null:
		_info_label()
	# 「%d 点」那几行：refresh_tree 只会把 key 原样翻出来，数字得自己补回去
	for n in W._walk(self):
		if n is Label and n.has_meta(&"num_key"):
			UI.put(n, _num_text(String(n.get_meta(&"num_key")), int(n.get_meta(&"num_n"))), UI.S_TINY)
			UI.tint(n, UI.C_DIM)


## 夜班画面摆放台：按现在选的画面换底图 / 参考物 / 能拖的那几块
func _sync_hud() -> void:
	var P := p()
	if P.is_empty():
		return
	for i in _hud_tabs.size():
		var on := (i == 1) == _hud_cam
		UI.row(_hud_tabs[i], on)
		UI.tint(_hud_tabs[i], UI.C_KEY if on else UI.C_INK)
	var st := _hud.stage
	if _hud_cam:
		var rid := ST.first_cam(P)
		st.bg = ST.first_tex(P, P["rooms"][rid]) if not rid.is_empty() else null
		st.bg_mode = "contain"
	else:
		# 门按钮现在是能选的东西（ST.button_items），不再画成参考物
		st.bg = ST.first_tex(P, P["office"])
		st.bg_mode = "height"
	st.decor = Callable()
	_hud.set_items(ST.hud_items(P, _hud_cam))


func views() -> PackedStringArray:
	return PackedStringArray(["FE_VIEW_PROJECT"])


func selected_object() -> String:
	return ""


## 中间那张卡：项目文件夹 / 导出到哪儿 / 有多少东西
func _refresh_info() -> void:
	clear(_info)
	var P := p()
	# 小标题就是上面那颗折叠按钮，卡里不再重复一遍
	W.note(_info, "FE_S_PATHS_NOTE")
	# 路径**掐中间不掐结尾**：分得清两个项目靠的是最后那一两截
	# （跟项目列表同一个规矩，见 engine.gd 的 _short_path）。全长在 tooltip 里。
	for pair in [["FE_S_PROJECT_DIR", String(P["id"]), true],
			["FE_S_EXPORT_PATH", STORE.globalize(EXPORT.target_dir(P)), true],
			["FE_S_COUNTS", tr("FE_ROOMS_TOYS") % [(P["room_order"] as Array).size(),
				(P["toy_order"] as Array).size()], false],
			# **不能复用顶条那颗按钮的 key**：那颗写的是「素材管理与默认素材 / ASSETS AND STARTER KIT」
			# （2026-09-11 前是「图和声音」），当字段名太长，英文档下超过 420 会被切掉（engine_walk 量出来的）。
			["FE_S_N_ASSETS", str((P["assets"] as Dictionary).size()), false]]:
		var full := String(pair[1])
		var l := Label.new()
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		l.clip_text = true
		l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		UI.put_fit(l, ctx._short_path(full) if bool(pair[2]) else full, UI.S_TINY)
		UI.tint(l, UI.C_INK)
		var row := W.row(_info, String(pair[0]), l)
		if bool(pair[2]):
			row.tooltip_text = full
	gap(_info)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 12)
	_info.add_child(h)
	var b1 := W.button(h, "FE_OPEN_PROJECT_FOLDER", false)
	b1.pressed.connect(func(): OS.shell_open(STORE.globalize(String(p()["id"]))))
	var b2 := W.button(h, "FE_OPEN_LAST", false)
	b2.pressed.connect(func(): ctx._open_last_export())


func refresh() -> void:
	_refresh_info()
	_sync_hud()
	_inspect()


## 右边：选中了摆放台上的一件就是它的属性，没选中就是规则那张表
func _inspect() -> void:
	clear(_form)
	_props = null
	var it: Dictionary = _hud.stage.item(_hud.stage.sel)
	if not it.is_empty():
		var pp := ST.Props.new(_hud, it, p(), ctx)
		pp.back.connect(func(): _hud.stage.select(""))
		_form.add_child(pp)
		_props = pp
		return
	_page_form()


func _sync_props() -> void:
	if _props != null and is_instance_valid(_props):
		_props.call("sync")


func _page_form() -> void:
	var P := p()
	# ---- 项目
	W.head(_form, "FE_S_GENERAL")
	var name := W.TextBox.new(String(P["name"]))
	name.changed.connect(func(t: String):
		if not t.strip_edges().is_empty():
			P["name"] = t.strip_edges()
			dirty()
			ctx.refresh_title())
	W.row(_form, "FE_S_NAME", name)
	var lang := W.Cycler.new(MODEL.LANGS, String(P["lang"]), MODEL.FX_KEY)
	lang.changed.connect(func(v: String): P["lang"] = v; dirty(); _hud.stage.queue_redraw())
	W.row(_form, "FE_S_LANG", lang, "FE_S_LANG_HELP")
	# ---- 导出路径（留空 = 项目文件夹里的 export/，占位符里写着那条路）
	#
	# **两颗按钮另起一行**：字段名 420 + 路径框 300 + 两颗按钮挤一行是 1100 宽，
	# 检查器只有 900 出头，右半截就够不着了（走查探针 _measure_insp 会报）。
	var xpath := W.TextBox.new(String(P.get("export_path", "")), STORE.export_dir(String(P["id"])))
	xpath.changed.connect(func(t: String): P["export_path"] = t.strip_edges(); dirty())
	W.row(_form, "FE_S_EXPORT_PATH", xpath, "FE_S_EXPORT_PATH_HELP")
	var xrow := HBoxContainer.new()
	xrow.add_theme_constant_override("separation", 10)
	xrow.alignment = BoxContainer.ALIGNMENT_END
	_form.add_child(xrow)
	var xpick := W.button(xrow, "FE_BROWSE", false)
	xpick.pressed.connect(func():
		ctx.pick_folder("FE_PICK_EXPORT_FOLDER", func(d: String):
			xpath.text = d
			P["export_path"] = d
			dirty(), EXPORT.target_dir(P)))
	var xdef := W.button(xrow, "FE_S_EXPORT_DEFAULT", false)
	xdef.pressed.connect(func():
		xpath.text = ""
		P["export_path"] = ""
		dirty())
	W.note(_form, "FE_S_EXPORT_PATH_HELP")
	gap(_form)

	# ---- 夜晚
	W.head(_form, "FE_S_NIGHT")
	var N: Dictionary = P["night"]
	var hours := W.Stepper.new(float(N["hours"]), 1, 12, 1, 0)
	# 改了小时数，下面「时间怎么显示」里每个整点一行要跟着增减 -> 整张表重建一次
	# （deferred：这会儿正在这颗 Stepper 自己的信号里，当场 clear(_form) 等于抽自己脚下的地板）
	hours.changed.connect(func(v: float):
		N["hours"] = int(v)
		MODEL.pad_hud(P)
		dirty()
		_hud.stage.queue_redraw()
		_inspect.call_deferred())
	W.row(_form, "FE_S_HOURS", hours)
	var hs := W.Stepper.new(float(N["hour_seconds"]), 5.0, 600.0, 5.0, 0)
	hs.changed.connect(func(v: float): N["hour_seconds"] = v; dirty())
	W.row(_form, "FE_S_HOUR_SECONDS", hs, "FE_S_HOUR_SECONDS_HELP")
	gap(_form)

	# ---- 时间怎么显示（用户令 2026-09-12「时间可以设置 0 1 2 3 4 5 6 点图片或者文字模式
	# 并且可以设置字体」）
	MODEL.pad_hud(P)
	var HS: Dictionary = P["hud_style"]
	W.head(_form, "FE_S_CLOCK")
	W.note(_form, "FE_S_CLOCK_NOTE")
	var CK: Dictionary = HS["clock"]
	_style_rows(CK, MODEL.FX_KEY)
	var labels: Array = N["hour_labels"]
	var cpics: Array = CK["pics"]
	for h in MODEL.hours_of(P) + 1:
		var tb := W.TextBox.new(String(labels[h]))
		tb.changed.connect(func(t: String): labels[h] = t; dirty(); _hud.stage.queue_redraw())
		_num_row("FE_S_HOUR_N", h, tb)
		var sl := W.ImageSlot.new(ctx, cpics[h], "icon", "FE_S_HOUR_PIC")
		sl.label_arg = h
		sl.changed.connect(func(): dirty(); _hud.stage.queue_redraw())
		sl.refresh_lang()
		_form.add_child(sl)
	gap(_form)

	# ---- 电量怎么显示（同一条用户令：「剩余电量 耗电 和耗电的图标都一样」）
	W.head(_form, "FE_S_POWER_LOOK")
	W.note(_form, "FE_S_POWER_LOOK_NOTE")
	for key in ["power", "usage"]:
		var st2: Dictionary = HS[key]
		W.head(_form, "FE_S_LOOK_" + key.to_upper())
		_style_rows(st2, MODEL.FX_KEY)
		var one := W.ImageSlot.new(ctx, st2, "icon", "FE_S_LOOK_PIC")
		one.changed.connect(func(): dirty(); _hud.stage.queue_redraw())
		_form.add_child(one)
	var UI2: Dictionary = HS["usage_icon"]
	W.head(_form, "FE_S_LOOK_USAGE_ICON")
	var um := W.Cycler.new(MODEL.HUD_MODES, String(UI2["mode"]), MODEL.USAGE_MODE_KEY)
	um.changed.connect(func(v: String): UI2["mode"] = v; dirty(); _hud.stage.queue_redraw())
	W.row(_form, "FE_S_LOOK_MODE", um)
	var upics: Array = UI2["pics"]
	for i in MODEL.USAGE_MAX:
		var sl2 := W.ImageSlot.new(ctx, upics[i], "icon", "FE_S_LOOK_BAR_N")
		sl2.label_arg = i + 1
		sl2.changed.connect(func(): dirty(); _hud.stage.queue_redraw())
		sl2.refresh_lang()
		_form.add_child(sl2)
	gap(_form)

	# ---- 电量
	W.head(_form, "FE_S_POWER")
	var PW: Dictionary = P["power"]
	var en := W.Toggle.new(bool(PW["enabled"]))
	en.changed.connect(func(v: bool): PW["enabled"] = v; dirty())
	W.row(_form, "FE_S_POWER_ON", en)
	var st := W.Stepper.new(float(PW["start"]), 1.0, 100.0, 1.0, 0)
	st.changed.connect(func(v: float): PW["start"] = v; dirty(); _hud.stage.queue_redraw())
	W.row(_form, "FE_S_POWER_START", st)
	var D: Dictionary = PW["drain"]
	# 没有「每盏开着的灯」了（用户令 2026-09-11「删除灯按钮 不需要灯」）
	for k in ["base", "door", "cam"]:
		var s := W.Stepper.new(float(D[k]), 0.0, 5.0, 0.01, 2)
		s.changed.connect(func(v: float): D[k] = v; dirty())
		W.row(_form, "FE_S_DRAIN_" + k.to_upper(), s, "FE_S_DRAIN_HELP")
	var toy_opts: Array = [""]
	for tid in P["toy_order"]:
		toy_opts.append(tid)
	var bt := W.Cycler.new(toy_opts, String(PW["blackout_toy"]), _toy_key_map({"": "FE_NONE"}))
	bt.changed.connect(func(v: String): PW["blackout_toy"] = v; dirty())
	W.row(_form, "FE_S_BLACKOUT_TOY", bt, "FE_S_BLACKOUT_TOY_HELP")
	var bs: Array = PW["blackout_seconds"]
	var lo := W.Stepper.new(float(bs[0]), 1.0, 300.0, 1.0, 0)
	lo.changed.connect(func(v: float): bs[0] = v; dirty())
	W.row(_form, "FE_S_BLACKOUT_LO", lo)
	var hi := W.Stepper.new(float(bs[1]), 1.0, 300.0, 1.0, 0)
	hi.changed.connect(func(v: float): bs[1] = v; dirty())
	W.row(_form, "FE_S_BLACKOUT_HI", hi)
	gap(_form)

	# ---- 监控
	W.head(_form, "FE_S_CAMERA")
	var C: Dictionary = P["camera"]
	var flip := W.Stepper.new(float(C["flip_seconds"]), 0.05, 2.0, 0.05, 2)
	flip.changed.connect(func(v: float): C["flip_seconds"] = v; dirty())
	W.row(_form, "FE_S_FLIP", flip)
	# 用户令 2026-09-12「添加监控上下翻动触发条件」：怎么翻 + 键盘能不能翻
	var fb := W.Cycler.new(MODEL.FLIP_BYS, String(C["flip_by"]), MODEL.FX_KEY)
	fb.changed.connect(func(v: String): C["flip_by"] = v; dirty())
	W.row(_form, "FE_S_FLIP_BY", fb, "FE_S_FLIP_BY_HELP")
	var fk := W.Toggle.new(bool(C["flip_key"]))
	fk.changed.connect(func(v: bool): C["flip_key"] = v; dirty())
	W.row(_form, "FE_S_FLIP_KEY", fk, "FE_S_FLIP_KEY_HELP")
	var stat := W.Toggle.new(bool(C["static"]))
	stat.changed.connect(func(v: bool): C["static"] = v; dirty())
	W.row(_form, "FE_S_STATIC", stat)
	var mi := W.ImageSlot.new(ctx, C, "map_image", "FE_S_MAP_IMAGE")
	mi.changed.connect(dirty)
	_form.add_child(mi)
	W.note(_form, "FE_S_MAP_IMAGE_NOTE")
	gap(_form)

	# ---- 自定义夜
	W.head(_form, "FE_S_CUSTOM")
	var CN: Dictionary = P["custom_night"]
	var unlock := W.Cycler.new(MODEL.UNLOCKS, String(CN["unlock"]), MODEL.FX_KEY)
	unlock.changed.connect(func(v: String): CN["unlock"] = v; dirty())
	W.row(_form, "FE_S_UNLOCK", unlock)
	var cbg := W.ImageSetBox.new(ctx, CN["bg"], true, "dark menu background")
	cbg.changed.connect(dirty)
	_form.add_child(cbg)
	gap(_form)

	# ---- 过场
	W.head(_form, "FE_S_SCREENS")
	var SC: Dictionary = P["screens"]
	_screen(SC["intro"], "FE_SCR_INTRO", true, false, "black screen with the words night 1 and 12 AM")
	_screen(SC["six_am"], "FE_SCR_SIX_AM", true, true, "sunrise seen through a window, 6 AM, relief")
	_screen(SC["game_over"], "FE_SCR_GAME_OVER", false, true, "dark game over screen, static noise")
	_screen(SC["ending"], "FE_SCR_ENDING", false, true, "peaceful morning outside the building, the end")

	# ---- 幕后
	W.head(_form, "FE_S_EXTRAS")
	W.note(_form, "FE_S_EXTRAS_NOTE")
	var E: Dictionary = P["extras"]
	var et := W.TextBox.new(String(E["title"]))
	et.changed.connect(func(t: String): E["title"] = t; dirty())
	W.row(_form, "FE_S_EXTRAS_TITLE", et)
	var eb := W.ImageSetBox.new(ctx, E, false, "behind the scenes concept art")
	eb.changed.connect(dirty)
	_form.add_child(eb)
	var texts := W.MultiText.new("\n".join((E["texts"] as Array).map(func(t): return String(t))))
	texts.custom_minimum_size = Vector2(0, 220)
	texts.changed.connect(func(t: String):
		var arr: Array = []
		for l in t.split("\n"):
			arr.append(l)
		E["texts"] = arr
		dirty())
	W.row(_form, "FE_S_EXTRAS_TEXTS", texts)
	gap(_form)

	# ---- 音频
	W.head(_form, "FE_S_AUDIO")
	W.note(_form, "FE_S_AUDIO_NOTE")
	for slot in MODEL.AUDIO_SLOTS:
		var a := W.AudioSlot.new(ctx, P["audio"], slot, "FE_AUDIO_" + slot.to_upper())
		a.changed.connect(dirty)
		_form.add_child(a)
	gap(_form)

	# ---- 背景音乐（用户令 2026-09-12「fnaf引擎可以自定义点击或者交互效果音效 以及背景音乐」）
	# 主菜单那首跟第 2 步是**同一个槽**（menu.music），两边改哪边都一样 —— 放这里是为了
	# 「一个游戏的音乐一眼看全」，不是另存一份
	W.head(_form, "FE_S_MUSIC")
	W.note(_form, "FE_S_MUSIC_NOTE")
	var mm := W.AudioSlot.new(ctx, P["menu"], "music", "FE_MENU_MUSIC")
	mm.changed.connect(dirty)
	_form.add_child(mm)
	for slot2 in MODEL.BGM_SLOTS:
		var night := slot2.begins_with("night_")
		var b := W.AudioSlot.new(ctx, P["bgm"], slot2,
				"FE_BGM_NIGHT_N" if night else "FE_BGM_" + slot2.to_upper())
		if night:
			b.label_arg = int(slot2.trim_prefix("night_"))     # 「第 %d 夜」
			b.refresh_lang()
		b.changed.connect(dirty)
		_form.add_child(b)
	gap(_form)

	# ---- AI
	W.head(_form, "FE_S_AI")
	W.note(_form, "FE_S_AI_NOTE")
	var S := STORE.settings_load()
	var url := W.TextBox.new(String(S["base_url"]), "https://api.openai.com/v1")
	url.changed.connect(func(t: String): S["base_url"] = t.strip_edges(); STORE.settings_save(S))
	W.row(_form, "FE_S_AI_URL", url)
	var key := W.TextBox.new(String(S["key"]), "sk-...")
	key.secret = true
	key.changed.connect(func(t: String): S["key"] = t.strip_edges(); STORE.settings_save(S))
	W.row(_form, "FE_S_AI_KEY", key)
	var tm := W.TextBox.new(String(S["text_model"]), "gpt-4o-mini")
	tm.changed.connect(func(t: String): S["text_model"] = t.strip_edges(); STORE.settings_save(S))
	W.row(_form, "FE_S_AI_TEXT_MODEL", tm)
	var im := W.TextBox.new(String(S["image_model"]), "gpt-image-1")
	im.changed.connect(func(t: String): S["image_model"] = t.strip_edges(); STORE.settings_save(S))
	W.row(_form, "FE_S_AI_IMAGE_MODEL", im)
	var sz := W.Cycler.new(["1024x1024", "1536x1024", "1024x1536", "1792x1024", "1024x1792"],
			String(S["image_size"]))
	sz.changed.connect(func(v: String): S["image_size"] = v; STORE.settings_save(S))
	W.row(_form, "FE_S_AI_IMAGE_SIZE", sz)
	var test := W.button(_form, "FE_S_AI_TEST", false)
	test.pressed.connect(func(): ctx.ai_text("Reply with the single word OK.", func(t: String):
			ctx.say(tr("FE_AI_TEST_OK") if not t.strip_edges().is_empty() else tr("FE_AI_TEST_FAIL"))))
	gap(_form)

	# ---- 维护
	W.head(_form, "FE_S_MAINT")
	var gc := W.button(_form, "FE_S_GC", false)
	gc.pressed.connect(func():
		var n: int = STORE.gc_assets(p())
		STORE.forget_textures()
		dirty()
		ctx.say(tr("FE_S_GC_DONE") % n))
	W.note(_form, "FE_S_PATHS_NOTE")
	var paths := Label.new()
	paths.mouse_filter = Control.MOUSE_FILTER_IGNORE
	paths.autowrap_mode = TextServer.AUTOWRAP_ARBITRARY
	paths.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UI.put(paths, STORE.globalize(STORE.ROOT), UI.S_TINY, true)
	UI.tint(paths, UI.C_DIM)
	_form.add_child(paths)
	var open := W.button(_form, "FE_OPEN_FOLDER", false)
	open.pressed.connect(func(): OS.shell_open(STORE.globalize(STORE.ROOT)))
	_apply_folds()


## 「怎么显示」+「字体」两行 —— 时间 / 剩余电量 / 耗电 三处一样（用户令：「都一样」）
func _style_rows(st: Dictionary, key_map: Dictionary) -> void:
	var md := W.Cycler.new(MODEL.HUD_MODES, String(st["mode"]), key_map)
	md.changed.connect(func(v: String): st["mode"] = v; dirty(); _hud.stage.queue_redraw())
	W.row(_form, "FE_S_LOOK_MODE", md, "FE_S_LOOK_MODE_HELP")
	var fs := W.FontSlot.new(ctx, st, "font", "FE_S_LOOK_FONT")
	fs.changed.connect(func(): dirty(); _hud.stage.queue_redraw())
	_form.add_child(fs)


## 字段名里带数字的一行（「3 点」）。**换语言时 refresh_lang 要把数字填回去**，
## 所以数字记在标签的 meta 上（同玩偶页的「第 N 夜」）
## 带数字的字段名。**没 `%` 就别套**：ui.csv 加了行没重新导入的时候 tr() 原样吐回 key
## 本身（里面没有占位符），硬套一句 %d 会满屏 "not all arguments converted"
static func _num_text(key: String, n: int) -> String:
	var t := String(TranslationServer.translate(key))
	return (t % n) if t.contains("%") else ("%s %d" % [t, n])


func _num_row(key: String, n: int, ctrl: Control) -> void:
	var row := W.row(_form, key, ctrl)
	var lab := row.get_node(^"lab") as Label
	UI.put(lab, _num_text(key, n), UI.S_TINY)
	UI.tint(lab, UI.C_DIM)
	row.remove_meta(&"i18n_key")
	lab.set_meta(&"num_key", key)
	lab.set_meta(&"num_n", n)


func _screen(S: Dictionary, key: String, with_seconds: bool, with_text: bool, hint: String) -> void:
	var lab := Label.new()
	lab.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lab.set_meta(&"i18n_key", key)
	UI.put(lab, tr(key), UI.S_TINY)
	UI.tint(lab, UI.C_INK)
	_form.add_child(lab)
	var box := W.ImageSetBox.new(ctx, S, true, hint)
	box.changed.connect(dirty)
	_form.add_child(box)
	if with_text:
		var t := W.TextBox.new(String(S.get("text", "")))
		t.changed.connect(func(v: String): S["text"] = v; dirty())
		W.row(_form, "FE_SCR_TEXT", t)
	if with_seconds:
		var s := W.Stepper.new(float(S.get("seconds", 3.0)), 0.5, 30.0, 0.5, 1)
		s.changed.connect(func(v: float): S["seconds"] = v; dirty())
		W.row(_form, "FE_SCR_SECONDS", s)
	gap(_form, 8)


## Cycler 的 keys 表：值 -> i18n key；玩偶名不是 key，所以给 Cycler 的 keys 里
## 放的是「已经翻好的名字」—— Cycler 会对 keys 里的值再 tr() 一次，tr 不认识的
## 字符串原样返回，正好。
func _toy_key_map(base: Dictionary) -> Dictionary:
	var m := base.duplicate()
	for tid in p()["toy_order"]:
		m[tid] = MODEL.toy_name(p(), tid)
	return m


## 把 FOLDED 里那几组收起来：小标题换成一颗能点的按钮，
## 那一组的控件搬进一个默认藏起来的盒子。
##
## **从后往前扫**：一边改一边用的是同一份 children 下标，从前往后处理的话
## 第一组一搬家，后面所有下标就全错位了。
func _apply_folds() -> void:
	var kids := _form.get_children()
	var heads: Array = []
	for i in kids.size():
		var n: Node = kids[i]
		if n is Label and n.has_meta(&"head"):
			heads.append([i, String(n.get_meta(&"i18n_key"))])
	for hi in range(heads.size() - 1, -1, -1):
		var at: int = int(heads[hi][0])
		var key: String = String(heads[hi][1])
		if not FOLDED.has(key):
			continue
		var to: int = kids.size()
		if hi + 1 < heads.size():
			to = int(heads[hi + 1][0])
		var box := VBoxContainer.new()
		box.add_theme_constant_override("separation", 12)
		box.visible = false
		var btn := Button.new()
		btn.set_meta(&"i18n_key", key)
		btn.set_meta(&"fold", true)
		btn.focus_mode = Control.FOCUS_NONE
		btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		btn.custom_minimum_size = Vector2(0, W.ROW_H - 8)
		UI.row(btn, false)
		btn.pressed.connect(func():
			box.visible = not box.visible
			_fold_label(btn, box.visible))
		_fold_label(btn, false)
		# 先把这一组的控件摘出来（**当场 remove，不是 queue_free**：
		# 它们要接着用，只是换个爹）
		var moved: Array[Node] = []
		for i in range(at + 1, to):
			var n: Node = kids[i]
			_form.remove_child(n)
			moved.append(n)
		for n in moved:
			box.add_child(n)
		# 小标题那个 Label 换成按钮
		var head_node: Node = kids[at]
		_form.remove_child(head_node)
		head_node.queue_free()
		_form.add_child(btn)
		_form.move_child(btn, at)
		_form.add_child(box)
		_form.move_child(box, at + 1)


## 折叠按钮上那行字：**用 + 和 - 当记号**，不用三角箭头。
## 两个字符 term5x7 里都有（2026-09-08 补的标点），中英文都画得出来。
func _fold_label(b: Button, open_now: bool) -> void:
	UI.put_fit(b, ("-  " if open_now else "+  ") + tr(String(b.get_meta(&"i18n_key"))), UI.S_TINY)
	UI.tint(b, UI.C_KEY if open_now else UI.C_INK)
