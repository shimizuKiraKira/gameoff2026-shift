shader_type canvas_item;
// 全屏「梦境滤镜」：失焦 + 冷白冲淡 + 褪色 + 暗角 + 纸颗粒。
// 开场 00:00-00:06 靠它做「冷白 / 失焦」，之后淡出成正常暖色画面。

uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;

uniform float blur : hint_range(0.0, 5.0) = 0.0;      // 0 = 清晰，越大越虚
uniform float white : hint_range(0.0, 1.0) = 0.0;     // 冷白覆盖强度
uniform float desat : hint_range(0.0, 1.0) = 0.0;     // 去饱和
uniform float vignette : hint_range(0.0, 1.0) = 0.45; // 暗角
uniform float grain : hint_range(0.0, 0.2) = 0.035;   // 纸颗粒
uniform vec3 white_tint = vec3(0.94, 0.965, 0.985);   // 偏冷的白

void fragment() {
	vec2 uv = SCREEN_UV;

	// 轻微桶形偏移，让失焦更像镜头而不是磨砂玻璃
	vec2 dir = uv - vec2(0.5);
	vec2 uv2 = uv + dir * blur * 0.004;

	vec3 c = textureLod(screen_tex, uv2, clamp(blur, 0.0, 5.0)).rgb;

	float l = dot(c, vec3(0.299, 0.587, 0.114));
	c = mix(c, vec3(l), desat);
	c = mix(c, white_tint, white);

	// 暖调暗角
	float d = distance(uv, vec2(0.5, 0.47));
	float v = smoothstep(0.32, 0.98, d);
	c = mix(c, c * vec3(0.87, 0.78, 0.70), v * vignette);

	// 颗粒
	float n = fract(sin(dot(uv * vec2(1024.0, 768.0) + vec2(TIME * 11.0, TIME * 7.0),
			vec2(12.9898, 78.233))) * 43758.5453);
	c += (n - 0.5) * grain;

	COLOR = vec4(c, 1.0);
}
