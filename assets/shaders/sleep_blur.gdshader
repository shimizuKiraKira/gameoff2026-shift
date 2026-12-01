shader_type canvas_item;
render_mode unshaded;
// 全屏「视线模糊」：3.5 吃完药之后从变白过渡到看不清的那一层。
//
// 只用 mip 采样，不做多次横竖模糊 —— 这一层只出现两三秒，
// 3~4 级 mip 已经够糊，多花的那点 GPU 换不来观感。
//
// 必须挂在「景与交互之上」（layer 7），且平时整层 visible = false：
// 采样 screen_texture 的节点只要可见就要付一次 backbuffer 拷贝。

uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
// 0 = 不糊，1 = 最糊
uniform float strength : hint_range(0.0, 1.0) = 0.0;
// 最大 mip 级别；4 左右已经只留色块
uniform float max_lod : hint_range(0.0, 6.0) = 3.6;
// 顺带压一点饱和与亮度，像高烧时那种发灰的视线
uniform float desat : hint_range(0.0, 1.0) = 0.28;
uniform float dim : hint_range(0.0, 0.6) = 0.06;

void fragment() {
	vec3 sharp = textureLod(screen_tex, SCREEN_UV, 0.0).rgb;
	vec3 soft = textureLod(screen_tex, SCREEN_UV, max_lod * strength).rgb;
	vec3 col = mix(sharp, soft, clamp(strength * 1.6, 0.0, 1.0));

	float g = dot(col, vec3(0.299, 0.587, 0.114));
	col = mix(col, vec3(g), desat * strength);
	col *= 1.0 - dim * strength;

	COLOR = vec4(col, 1.0);
}
