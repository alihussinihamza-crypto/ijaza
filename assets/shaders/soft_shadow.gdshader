shader_type spatial;
render_mode unshaded, blend_mul, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
// ظل ناعم تحت مركبة واقفة: أرخص كثيراً من ظل حي، ويثبّتها على الأرض.

global uniform float night_amount;

void fragment() {
	vec2 c = abs(UV * 2.0 - 1.0);
	float cover = (1.0 - smoothstep(0.45, 1.0, c.x)) * (1.0 - smoothstep(0.45, 1.0, c.y));
	ALBEDO = mix(vec3(1.0), vec3(0.3), cover * mix(0.85, 0.35, night_amount));
}
