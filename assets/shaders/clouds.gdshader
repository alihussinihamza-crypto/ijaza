shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, fog_disabled, depth_draw_never, blend_mix;
// غيوم تتحرك ببطء على سطح عالٍ فوق العالم: نداء رسم واحد، وقراءتان من خامة ضجيج.

uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform vec3 cloud_color : source_color = vec3(1.0);
uniform vec3 cloud_shade : source_color = vec3(0.7, 0.72, 0.78);
uniform float cover = 0.4;
uniform float opacity = 0.9;

varying vec3 world_pos;
varying vec3 local_pos;

void vertex() {
	local_pos = VERTEX;
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 uv = world_pos.xz * 0.00022;
	vec2 wind = vec2(TIME * 0.0016, TIME * 0.0006);
	float big = texture(noise_tex, uv + wind).r;
	float fine = texture(noise_tex, uv * 3.1 + wind * 1.7).r;
	float density = big * 0.72 + fine * 0.28;
	float shape = smoothstep(1.0 - cover - 0.04, 1.0 - cover + 0.2, density);
	float lit = clamp((density - (1.0 - cover)) * 3.2, 0.0, 1.0);
	// تذوب نحو الأفق.
	float far = length(local_pos.xz);
	float fade = 1.0 - smoothstep(0.35, 1.0, far);
	ALBEDO = mix(cloud_color, cloud_shade, lit * 0.75);
	ALPHA = shape * fade * opacity;
}
