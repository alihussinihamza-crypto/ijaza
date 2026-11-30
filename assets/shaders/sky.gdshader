shader_type sky;
// سماء بتدرّج، قرص شمس وهالته، ونجوم في الليل. ثابتة (بلا TIME) فتُحسب إضاءتها المنعكسة مرة واحدة.
// الغيوم المتحركة في clouds.gdshader على قبة فوق العالم.

uniform vec3 top_color : source_color = vec3(0.2, 0.4, 0.75);
uniform vec3 horizon_color : source_color = vec3(0.8, 0.85, 0.88);
uniform vec3 ground_color : source_color = vec3(0.5, 0.47, 0.4);
uniform vec3 sun_color : source_color = vec3(1.0, 0.95, 0.85);
uniform float sun_size = 1.0;
uniform float stars = 0.0;

float hash(vec3 p) {
	return fract(sin(dot(p, vec3(12.9898, 78.233, 37.719))) * 43758.5453);
}

void sky() {
	vec3 dir = normalize(EYEDIR);
	float up = clamp(dir.y, 0.0, 1.0);
	vec3 color = mix(horizon_color, top_color, pow(up, 0.5));
	float toward = max(dot(dir, LIGHT0_DIRECTION), 0.0);
	if (LIGHT0_ENABLED) {
		// الأفق جهة الشمس أدفأ وألمع.
		color += sun_color * pow(toward, 5.0) * 0.22 * (1.0 - up * 0.6);
		color += sun_color * pow(toward, 64.0) * 0.3;
		color += sun_color * smoothstep(0.9994 - 0.0006 * sun_size, 0.9998, toward) * 5.0;
	}
	if (stars > 0.01 && dir.y > 0.0) {
		vec3 p = dir * 330.0;
		vec3 cell = floor(p);
		float dot_size = 1.0 - smoothstep(0.0, 0.42, length(fract(p) - 0.5));
		float star = step(0.994, hash(cell)) * (0.35 + 0.65 * hash(cell + 7.0)) * dot_size;
		color += vec3(0.9, 0.93, 1.0) * star * stars * 1.6 * smoothstep(0.02, 0.3, dir.y);
	}
	if (dir.y < 0.0) {
		color = mix(horizon_color, ground_color, clamp(-dir.y * 7.0, 0.0, 1.0));
	}
	COLOR = color;
}
