extends RefCounted

## 打字机特效 + 打字声 —— **唯一一份**，两页共用
##
##     code/night_card.gd   进值班室前那一页（「第 N 夜 / 00:00 AM」，打完停 2 秒再退格）
##     code/promotion.gd    升职恭喜页（转正 / 升经理，一行一行打出来）
##
## 用户令 2026-09-13：「用打字机特效打出…」「并且有打字的声音」「…并且使用打字特效恭喜」。
## 抽出来是因为第二页一来就是两份：打字的节奏、声音挑哪几颗、音高怎么抖，写两遍迟早一边改了另一边没改
## （制作名单那两份就是这么分头长歪的，memory/niulai-os-desktop）。
##
## ## 用法
##
##     const TYPE_FX := preload("res://code/type_fx.gd")
##     TYPE_FX.prep(label)                                   # 先藏起来、整行按全文排好
##     var sfx := TYPE_FX.make_player(self)
##     await TYPE_FX.type_in(self, label, 0.09, func(): TYPE_FX.click(sfx, rng, false))
##     await TYPE_FX.erase(self, label, 0.045, func(): TYPE_FX.click(sfx, rng, true))
##
## `on_char` 每露出 / 退掉一个**非空格**字调一次（宿主拿去响声、记数）；`skip` 返回真就当场打完这一行
## （玩家点一下 = 立刻打完，不跳过内容 —— 同 code/ending/typer.gd 的规矩）。
##
## ## ★ 居中的字必须 VC_CHARS_AFTER_SHAPING
##
## 默认那档是"露几个字就按几个字重新排版"：居中的一行打字时整行往左滑、退格时往右滑，
## 自动换行的段落还会**打到一半突然换行**（前面几个字排在第一行、字多了挤到第二行）。
## `prep()` 里设成先按全文排好、再逐字露出 —— 每个字从出现那一刻起就在它最终的位置上。

const S_TYPE: Array[AudioStream] = [
	preload("res://audio/ui/type_1.ogg"),
	preload("res://audio/ui/type_2.ogg"),
	preload("res://audio/ui/type_3.ogg"),
]
## 打字声多响。三颗文件都压到了 -13 dBFS（Kenney ui-audio click2/4/5）[假设]
const TYPE_DB := -2.0
## 每个字音高随机抖多少（±）—— 同一颗连着响十几下是机关枪，不是打字
const PITCH_JITTER := 0.07
## 退格那几下的音高（压低一档，跟打字分得开）[假设]
const ERASE_PITCH := 0.84


## 打字前：藏起来、整行按全文排好（见文件头 ★）
static func prep(l: Label) -> void:
	l.visible_characters_behavior = TextServer.VC_CHARS_AFTER_SHAPING
	l.visible_characters = 0


## 挂一个打字声播放器到 host 上。**给复音**：退格 0.045 秒一下、素材最长 0.06 秒，
## 不给的话后一下会把前一下的尾巴掐掉
static func make_player(host: Node) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.name = "type_sfx"
	p.max_polyphony = 3
	p.volume_db = TYPE_DB
	host.add_child(p)
	return p


## 响一下。随机挑一颗、音高抖一点；退格压低一档
static func click(sfx: AudioStreamPlayer, rng: RandomNumberGenerator, erasing: bool) -> void:
	if not is_instance_valid(sfx):
		return
	sfx.stream = S_TYPE[rng.randi() % S_TYPE.size()]
	var base := ERASE_PITCH if erasing else 1.0
	sfx.pitch_scale = base * (1.0 + rng.randf_range(-PITCH_JITTER, PITCH_JITTER))
	sfx.play()


## 一个字一个字打出来。`char_sec` 是**实际**每字秒数（要放快就调用方先除好）
static func type_in(host: Node, l: Label, char_sec: float, on_char := Callable(),
		skip := Callable()) -> void:
	var n := l.text.length()
	for i in n:
		if not is_instance_valid(host) or not host.is_inside_tree():
			return
		if skip.is_valid() and bool(skip.call()):
			l.visible_characters = n
			return
		l.visible_characters = i + 1
		if l.text[i] != " " and on_char.is_valid():
			on_char.call()
		await host.get_tree().create_timer(char_sec).timeout


## 从最后一个字往回退到空
static func erase(host: Node, l: Label, char_sec: float, on_char := Callable()) -> void:
	var n := l.text.length()
	for i in range(n, 0, -1):
		if not is_instance_valid(host) or not host.is_inside_tree():
			return
		var gone := l.text[i - 1]
		l.visible_characters = i - 1
		if gone != " " and on_char.is_valid():
			on_char.call()
		await host.get_tree().create_timer(char_sec).timeout


## 这一行现在露出来的那一截（探针读）
static func shown(l: Label) -> String:
	return l.text.substr(0, maxi(l.visible_characters, 0)) if l.visible_characters >= 0 else l.text
