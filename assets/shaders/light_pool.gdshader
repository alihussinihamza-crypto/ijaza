shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
// بقعة ضوء على الأرض تحت عمود إنارة أو أمام مصابيح سيارة. تظهر في الليل فقط.
// UV2.x: 0 دائرة تخفت نحو حافتها، 1 حزمة مصابيح تتسع وتخفت مع البعد (UV.y من السيارة إلى الأمام).

global uniform float night_amount;

void fragment() {
	vec2 c = UV * 2.0 - 1.0;
	float strength;
	if (UV2.x > 0.5) {
		float far = UV.y;
		float width = mix(0.28, 1.0, far);
		float side = 1.0 - smoothstep(width * 0.55, width, abs(c.x));
		strength = side * smoothstep(0.0, 0.08, far) * (1.0 - far) * (1.0 - far) * 1.6;
	} else {
		float d = clamp(1.0 - length(c), 0.0, 1.0);
		strength = d * d;
	}
	ALBEDO = COLOR.rgb * COLOR.a * strength * night_amount;
}
