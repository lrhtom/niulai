shader_type canvas_item;

// 启动页那张 logo 的「在动」：一道斜着扫过去的光 + 很轻的呼吸。
// 只提亮**线条本身**（按像素亮度乘），黑底永远是黑的 —— 跟 boot splash 那张静图
// 摆在一起时，除了光扫过的那一条，别的地方一个像素都不差。

uniform float t = 0.0;
// 扫一趟多久（秒）
uniform float period = 2.4;
// 整体亮度（呼吸），1 = 原图
uniform float glow = 1.0;

void fragment() {
	// **COLOR 进来的时候已经是「贴图 x modulate」了**（Godot 4 canvas_item 的规矩）。
	// 第一版又 texture() 了一遍再乘 COLOR，等于贴图色平方：青色 (0,193,252) 画成了 (0,146,250)，
	// logo 整个偏蓝发暗，跟 splash 那张对不上
	vec4 c = COLOR;
	float lum = max(c.r, max(c.g, c.b));
	// 光带沿 (u + 0.35 * (1 - v)) 走，从左下往右上斜；两头各留 0.4 的空档，扫出去停一下再来
	float p = fract(t / period) * 1.8 - 0.4;
	float d = (UV.x + (1.0 - UV.y) * 0.35) / 1.35 - p;
	float band = exp(-d * d / 0.0035);
	vec3 col = c.rgb * glow + vec3(0.55, 0.88, 1.0) * band * lum * 0.85;
	COLOR = vec4(col, c.a);
}
