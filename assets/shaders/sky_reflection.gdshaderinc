// ما يعكسه سطح لامع: تدرّج السماء فوق والأرض تحت، بحسب مقدار الليل.
// حساب من اتجاه النظر، بلا خامة ولا مرور رسم. يستعمله العالم والمركبات.
vec3 sky_reflection(vec3 n, vec3 view, float night) {
	vec3 bounce = reflect(-view, n);
	float up = clamp(bounce.y, 0.0, 1.0);
	vec3 sky = mix(mix(vec3(0.5, 0.62, 0.76), vec3(0.09, 0.2, 0.5), up), mix(vec3(0.02, 0.03, 0.06), vec3(0.003, 0.005, 0.016), up), night);
	vec3 ground = mix(vec3(0.035, 0.034, 0.032), vec3(0.004), night);
	return mix(ground, sky, smoothstep(-0.12, 0.08, bounce.y));
}
