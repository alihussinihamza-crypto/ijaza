shader_type sky;
// سماء مصوَّرة: صورة بانورامية للنصف العلوي (الصف الأول سمت الرأس، والأخير الأفق) تُدار حتى تقع شمسها
// على اتجاه ضوء المشهد. الطقس يمزجها بلونه، وما تحت الأفق لون الأرض.
// ثابتة (بلا TIME) فتُحسب إضاءتها المنعكسة مرة واحدة عند تغيير الوقت.

uniform sampler2D panorama : source_color, filter_linear, repeat_enable;
// دورة حول المحور العمودي (كسر من دورة كاملة): يحسبها Atmosphere من اتجاه الشمس.
uniform float turn = 0.0;
uniform float exposure = 1.0;
uniform vec3 tint : source_color = vec3(0.5);
uniform float tint_mix = 0.0;
uniform vec3 ground_color : source_color = vec3(0.5, 0.47, 0.4);
uniform vec3 sun_color : source_color = vec3(1.0, 0.95, 0.85);
// وهج قرص الشمس فوق الصورة (الصورة لا تحمل سطوعاً أعلى من الأبيض). صفر في الليل والغيم.
uniform float sun_glare = 1.0;

void sky() {
	vec3 dir = normalize(EYEDIR);
	float u = atan(dir.x, -dir.z) * 0.15915494 + turn;
	float height = asin(clamp(dir.y, 0.0, 1.0)) * 0.63661977;
	// textureLod: فرق الزاوية عند التفاف الصورة كان يختار أصغر نسخة فيظهر خط.
	vec3 color = textureLod(panorama, vec2(u, clamp(1.0 - height, 0.004, 0.996)), 0.0).rgb * exposure;
	if (LIGHT0_ENABLED) {
		float toward = max(dot(dir, LIGHT0_DIRECTION), 0.0);
		color += sun_color * (pow(toward, 1200.0) * 3.0 + pow(toward, 40.0) * 0.1) * sun_glare;
	}
	color = mix(color, tint, tint_mix);
	if (dir.y < 0.0) {
		color = mix(color, ground_color, clamp(-dir.y * 5.0, 0.0, 1.0));
	}
	COLOR = color;
}
