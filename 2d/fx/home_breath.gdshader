shader_type canvas_item;

// 家里那间屋的「灯光微微呼吸」（用户令 2026-09-10，code/home_anim.gd 驱动）。
//
// lamp_l 是 post_home_anim.py 算出来的「灯的贡献」= 底板 - 关灯版（逐像素）。
// 呼吸 = 底板往关灯版挪一点点：屋里被那两盏灯照到的地方跟着暗一下亮一下，
// 窗外的路灯、对面楼的窗、笔记本屏幕这些**不归这两盏灯管的地方纹丝不动**。
// 整张图一起调亮度的话，窗外那栋楼也跟着「呼吸」，读成屏幕在闪。
//
// region：这张贴图在整幅全景里占哪一块（归一化 x, y, w, h）。
// 底板是 (0, 0, 1, 1)；窗帘那一块的逐帧图各自传它的矩形，
// 这样那一块跟底板呼吸得一模一样，接缝那圈羽化不会一明一暗地露出来。

uniform sampler2D lamp_l : filter_linear, repeat_disable;
uniform vec4 region = vec4(0.0, 0.0, 1.0, 1.0);
uniform float breath = 0.0;

void fragment() {
	vec4 c = texture(TEXTURE, UV) * COLOR;
	vec3 l = texture(lamp_l, region.xy + UV * region.zw).rgb;
	COLOR = vec4(max(c.rgb - breath * l, vec3(0.0)), c.a);
}
