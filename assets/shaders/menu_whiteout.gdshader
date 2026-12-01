shader_type canvas_item;
render_mode unshaded;
// 主界面「开始陪护」收尾：整页先糊掉、再泛白，白透之后再露出一周目封面。
//
// 模糊直接吃 mip（和 sleep_blur 同一条路）：这一层只出现三四秒，
// 3 级出头已经足够「看不清」，不值得为此写多重横竖采样。
//
// 必须是菜单里最上层、平时 visible = false：
// 采样 screen_texture 的节点只要可见就要付一次 backbuffer 拷贝。

uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
// 0 = 不糊，1 = 最糊
uniform float strength : hint_range(0.0, 1.0) = 0.0;
// 0 = 原色，1 = 纯白
uniform float whiteness : hint_range(0.0, 1.0) = 0.0;
// 模糊上限对应的 mip 级别
uniform float max_lod : hint_range(0.0, 6.0) = 3.2;

void fragment() {
	vec3 sharp = textureLod(screen_tex, SCREEN_UV, 0.0).rgb;
	vec3 soft = textureLod(screen_tex, SCREEN_UV, max_lod * strength).rgb;
	vec3 col = mix(sharp, soft, clamp(strength * 1.6, 0.0, 1.0));
	// 泛白偏暖一点点，跟全篇的白幕（GlobalTransition）同一种白
	col = mix(col, vec3(1.0, 1.0, 0.99), whiteness);
	COLOR = vec4(col, 1.0);
}
