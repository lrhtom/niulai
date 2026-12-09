shader_type canvas_item;
render_mode blend_premul_alpha;
// 逐帧序列的**两帧交叉淡化**。一个节点、一次绘制。
//
// ## 为什么非要 shader（用户 2026-09-12「牢房的打开门有异常 一闪一闪的」）
//
// 原来是**两个精灵各画一遍**：下面那个画第 i 帧、alpha 给 1-f，上面那个画第 i+1 帧、
// alpha 给 f。看着像交叉淡化，其实不是 —— 正常混合是**依次盖**的，两次盖完
// 底板剩下的权重是 `(1-α(1-f))(1-αf)`，而不是 `1-α`。α=1 的地方 f=0.5 时
// 底板还漏出 **25%**：
//
//     一次盖：1 - 1 = 0（底板一点不漏，对）
//     两次盖：(1-0.5)(1-0.5) = 0.25（底板漏四分之一，错）
//
// 于是每过一帧，画面就在「帧边界不漏」和「帧中间漏 25%」之间来回一趟。
// 牢门那 18 帧撑 1.6 秒 = **每秒 11 个来回**，而底板正是**关着门**的样子 ——
// 实测整幅平均亮度 64.8→64.0→65.9→64.7→66.6→65.2 这么锯齿走，
// 局部差到 60 个色阶、27 万个像素。那就是用户看见的「一闪一闪」。
//
// 走廊过人、B2 那只牛来转身也是同一套画法，只是补丁小、对比低，看不太出来。
//
// ## 这儿怎么算
//
// 先把两帧各自**预乘**（rgb x alpha），按 f 混成一张，再用预乘混合盖上去：
//
//     盖上去的结果 = 底板 x (1 - A) + C，  A = αa(1-f) + αb f
//
// 这正好是「先把两帧混成一帧、再盖一次」——底板的权重永远是 1-A，不会多漏。
//
// 节点的 modulate x self_modulate 从 vertex 里带下来：**fragment 的 `COLOR`
// 进来时已经乘过贴图了**，拿它当调制会把贴图乘两遍；而 `MODULATE` 这个内建
// 在 4.7.1 的 canvas_item fragment 里不认（实测 "Unknown identifier"）。
// vertex 的 `COLOR` 正好就是纯调制色，捎一个 varying 下来最稳。
// 预乘之后调制要连 rgb 带 a 一起乘。
uniform sampler2D tex_b : filter_linear, repeat_disable;
uniform float mixf : hint_range(0.0, 1.0) = 0.0;

varying vec4 mod_col;

void vertex() {
	mod_col = COLOR;
}

void fragment() {
	vec4 a = texture(TEXTURE, UV);
	vec4 b = texture(tex_b, UV);
	vec4 c = mix(vec4(a.rgb * a.a, a.a), vec4(b.rgb * b.a, b.a), mixf);
	COLOR = vec4(c.rgb * mod_col.rgb, c.a) * mod_col.a;
}
