// ما يعكسه سطح لامع: سماء المشهد نفسها بغيومها (نسخة صغيرة يجهّزها Atmosphere: مُدارة وملوّنة بالوقت والطقس)،
// والأرض تحت الأفق. قراءة واحدة من خامة صغيرة، بلا مرور رسم. يستعمله العالم والمركبات.
global uniform sampler2D sky_view : source_color, filter_linear, repeat_enable;

vec3 sky_reflection(vec3 n, vec3 view, float night) {
	vec3 bounce = reflect(-view, n);
	float u = atan(bounce.x, -bounce.z) * 0.15915494;
	float height = asin(clamp(bounce.y, 0.0, 1.0)) * 0.63661977;
	vec3 sky = textureLod(sky_view, vec2(u, clamp(1.0 - height, 0.03, 0.97)), 0.0).rgb;
	vec3 ground = sky * mix(0.16, 0.3, night) * vec3(1.0, 0.94, 0.86);
	return mix(ground, sky, smoothstep(-0.12, 0.08, bounce.y));
}
