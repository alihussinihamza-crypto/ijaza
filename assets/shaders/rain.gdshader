shader_type spatial;
// المطر: خيوط تسقط في صندوق حول الكاميرا. شبكة واحدة ونداء رسم واحد، بلا محاكاة جسيمات:
// كل خيط موضعه من بذرته (لون الرأس) ومن الوقت، ويلتف داخل الصندوق فيبقى المطر حول الكاميرا أينما ذهبت.
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, world_vertex_coords, shadows_disabled;

uniform float amount = 1.0;
uniform vec3 box = vec3(26.0, 14.0, 26.0);
uniform float fall_speed = 15.0;
uniform vec3 wind = vec3(1.6, 0.0, 0.7);
uniform vec3 tint : source_color = vec3(0.78, 0.82, 0.88);

varying float fade;

void vertex() {
	vec3 seed = COLOR.rgb;
	vec3 cam = CAMERA_POSITION_WORLD;
	float speed = fall_speed * (0.8 + 0.4 * seed.x);
	vec3 p = seed * box;
	p.y -= TIME * speed;
	p.xz += wind.xz * TIME;
	// يلتف داخل صندوق مركزه الكاميرا.
	vec3 world = cam + mod(p - cam, box) - box * 0.5;
	vec3 fall = normalize(vec3(wind.x, -speed, wind.z));
	vec3 right = normalize(cross(fall, world - cam));
	float length_m = 0.55 + 0.35 * seed.z;
	world += right * (UV.x - 0.5) * 0.022 + fall * UV.y * length_m;
	VERTEX = world;
	// الخيوط البعيدة والتي فوق الرأس مباشرة أخف، وما لا يُرسم من عددها يُطوى (amount).
	float far = length(world.xz - cam.xz) / (box.x * 0.5);
	fade = (1.0 - smoothstep(0.7, 1.0, far)) * step(seed.y * 0.999, amount);
}

void fragment() {
	ALBEDO = tint;
	ALPHA = 0.3 * fade * (1.0 - abs(UV.x - 0.5) * 1.6);
}
