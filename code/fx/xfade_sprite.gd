extends Sprite2D

## 播逐帧序列用的精灵：**一个节点画两帧**，靠 `seq_xfade.gdshader` 在里面混。
##
## 用户 2026-09-12「牢房的打开门有异常 一闪一闪的」——原来是两个精灵各画一遍，
## 帧中间底板会漏出 25%，18 帧 1.6 秒就是每秒 11 下的闪。算式和实测数字写在
## shader 文件头，这儿只说怎么用：
##
##     var sp := XFADE.new()
##     sp.position = 左上角                      # centered 已经关了
##     parent.add_child(sp)
##     sp.show_pair(tex[i], tex[i + 1], frac)    # 末帧的话第二个传 null
##     sp.hide_pair()                            # 这一趟放完了
##
## **别再往它身上设 `self_modulate.a` 当淡入淡出用** —— 那是上一版的做法，
## 现在混合比例只认 `mixf`。整体淡入淡出照常用 `modulate`（shader 认 MODULATE）。

const SH := preload("res://code/fx/seq_xfade.gdshader")


func _init() -> void:
	centered = false
	visible = false
	var m := ShaderMaterial.new()
	m.shader = SH
	material = m


## 画第 a 帧、往第 b 帧淡 f 成。b 传 null = 就画 a（序列的最后一帧）
func show_pair(a: Texture2D, b: Texture2D, f: float) -> void:
	texture = a
	var m := material as ShaderMaterial
	# **b 为空时也得给 tex_b 一张图**：采样一张没绑的 sampler2D 在有些驱动上
	# 取到的是白，混合比例虽然是 0，但省得留个雷。
	m.set_shader_parameter(&"tex_b", b if b != null else a)
	m.set_shader_parameter(&"mixf", clampf(f, 0.0, 1.0) if b != null else 0.0)
	visible = true


func hide_pair() -> void:
	visible = false
