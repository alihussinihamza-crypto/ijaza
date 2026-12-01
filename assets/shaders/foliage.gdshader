shader_type spatial;
render_mode cull_disabled;
// النخيل والشجر: ألواح تحمل صورة السعفة أو عنقود الأوراق من أطلس واحد (assets/textures/foliage)، ولحاء الجذع منه أيضاً.
// لون الرأس يلوّن اللوح (سعفة يابسة، ورق أغمق في عمق التاج)، وألفا لون الرأس مقدار تمايله مع الهواء.

uniform sampler2D atlas : source_color, filter_linear_mipmap;

void vertex() {
	float sway = COLOR.a;
	vec3 world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float phase = TIME * 1.1 + world.x * 0.35 + world.z * 0.27;
	VERTEX.x += sin(phase) * 0.07 * sway;
	VERTEX.z += cos(phase * 0.8) * 0.06 * sway;
	VERTEX.y += sin(phase * 1.7 + world.y) * 0.035 * sway;
}

void fragment() {
	vec4 texel = texture(atlas, UV);
	ALBEDO = texel.rgb * COLOR.rgb;
	// النسخ الصغيرة من الخامة تُرقّ الخوص حتى يختفي من بعيد: تقوية الألفا تُبقي السعفة مملوءة.
	ALPHA = clamp(texel.a * 1.7, 0.0, 1.0);
	ALPHA_SCISSOR_THRESHOLD = 0.42;
	ROUGHNESS = 0.82;
	SPECULAR = 0.14;
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;
	}
}
