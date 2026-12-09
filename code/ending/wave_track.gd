extends Control

## 可视化声轨 —— 一整条录音的波形，播放头从左扫到右
##
## 用户令 2026-09-09：「会播放 ai_ceo_record + **可视化声轨** + 字幕」
##
## 用法：
##
##     const TRACK := preload("res://code/ending/wave_track.gd")
##     var tr: Control = TRACK.new()
##     tr.position = ...; tr.size = ...
##     add_child(tr)
##     tr.set_pos(player.get_playback_position())
##
## ## 画的是**真波形**
##
## `code/ending/rec_wave.gd` 是 `python art/script/post_b2.py` 从
## `audio/ending/ai_ceo_record.wav` 烤出来的 480 格峰值 + 均方根。
## 所以轨上每一个尖峰都对得上录音里那一句话的位置 —— 随手画的正弦波
## 做不到这一点，而这条轨的全部意义就是"你看得见这段录音的形状"。
##
## ## 为什么不用频谱分析器
##
## `AudioEffectSpectrumAnalyzer` 只给得出**当前这一瞬**的频谱，画得出跳动的
## 柱子，画不出整条轨。而这一屏要的恰恰是「整条」：已经放过的那一段是亮的，
## 还没放到的是暗的，一眼看得出还剩多少。要那个效果就必须一开始就知道全貌。
##
## ## 已放 / 未放用**两种颜色**，不是同一颜色调透明度
##
## 调透明度的话，暗的那一半会被底板的颜色吃掉，看着像"轨还没画完"。
## 两种颜色（琥珀 / 暗青）读起来才是"这条轨有两段"。

const WAVE := preload("res://code/ending/rec_wave.gd")

## 已放过的那一段（琥珀，同全作的重点色）。
const C_PLAYED := Color(0.910, 0.659, 0.361, 1.0)
## 还没放到的（暗青，同全作的次要色）。
const C_AHEAD := Color(0.290, 0.408, 0.431, 1.0)
## 播放头那根竖线。
const C_HEAD := Color(1.0, 0.847, 0.588, 1.0)
## 中线。**很淡** —— 它只是让人知道波形是对称的，不是内容。
const C_MID := Color(0.290, 0.408, 0.431, 0.45)

## 一格柱子占多宽、柱子之间留多少。3 + 1 = 4 px 一格，480 格 = 1920 px。
const BAR_W := 3.0
const BAR_GAP := 1.0
## 最矮也要有这么高，不然静音段整段消失，轨看着断了。
const MIN_H := 2.0

var pos := 0.0                    ## 当前播放到第几秒
var _n := 0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_n = WAVE.N


func set_pos(t: float) -> void:
	# 只在**跨格**时重画。480 格 / 78.7 秒 = 一格 0.16 秒，
	# 按帧重画等于每秒白画 60 次同样的东西。
	if WAVE.idx_of(t) == WAVE.idx_of(pos) and t > 0.0:
		pos = t
		return
	pos = t
	queue_redraw()


func _draw() -> void:
	if _n <= 0:
		return
	var h := size.y
	var mid := h * 0.5
	var half := h * 0.5 - 2.0
	var head := WAVE.idx_of(pos)
	draw_line(Vector2(0.0, mid), Vector2(size.x, mid), C_MID, 1.0)
	for i in _n:
		var x := float(i) * (BAR_W + BAR_GAP)
		if x > size.x:
			break
		# **柱高用峰值、亮度用均方根**：只用峰值的话整条轨是一堵墙
		# （说话的地方峰值几乎都顶格），加上 RMS 才分得出"在喊"和"在念"。
		var pk: float = WAVE.PEAKS[i]
		var rm: float = WAVE.RMS[i]
		var bh: float = maxf(MIN_H, pk * half)
		var c := C_PLAYED if i <= head else C_AHEAD
		c.a = clampf(0.45 + rm * 3.2, 0.45, 1.0)
		draw_rect(Rect2(x, mid - bh, BAR_W, bh * 2.0), c, true)
	# 播放头。**画在最后** —— 它要压在柱子上面。
	var hx := float(head) * (BAR_W + BAR_GAP) + BAR_W * 0.5
	draw_line(Vector2(hx, 0.0), Vector2(hx, h), C_HEAD, 2.0)
