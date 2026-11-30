shader_type spatial;
// مادة العالم المشتركة: اللون من الرؤوس، ونوع السطح في قناة ألفا من لون الرأس.
// النوافذ والأبواب وبلاط الرصيف وحبيبات الإسفلت تُرسم هنا بالحساب، فلا تكلّف مضلعاً واحداً.
// الأنواع: 1.0 عادي، 0.9 إسفلت، 0.8 واجهة بيت، 0.7 رصيف، 0.6 واجهة محل، 0.5 أرض ترابية، 0.4 دهان طريق، 0.3 سور بيت،
// 0.2 زجاج سيارة، 0.1 طلاء سيارة لامع.

uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;

varying vec3 world_pos;
varying vec3 world_normal;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

float rect(vec2 p, vec2 lo, vec2 hi) {
	return step(lo.x, p.x) * step(p.x, hi.x) * step(lo.y, p.y) * step(p.y, hi.y);
}

void fragment() {
	// ألوان الرؤوس مكتوبة بقيم sRGB، والإضاءة تُحسب خطياً.
	vec3 base = pow(COLOR.rgb, vec3(2.2));
	float kind = COLOR.a;
	float rough = 0.82;
	float spec = 0.25;
	vec3 glow = vec3(0.0);
	if (kind > 0.95) {
		// سطح عادي: مركبات ومجسّمات.
		rough = 0.7;
		spec = 0.3;
	} else if (kind > 0.85) {
		float grain = texture(noise_tex, world_pos.xz * 0.83).r;
		float blotch = texture(noise_tex, world_pos.xz * 0.041).r;
		base *= 0.78 + grain * 0.3 + (blotch - 0.5) * 0.3;
		rough = 0.95;
		spec = 0.1;
	} else if (kind > 0.55) {
		bool shop = kind < 0.7;
		float plaster = texture(noise_tex, vec2(world_pos.x + world_pos.z, world_pos.y) * 0.31).r;
		base *= 0.88 + plaster * 0.2;
		if (abs(world_normal.y) < 0.5) {
			vec2 wall = max(UV2, vec2(0.5));
			float columns = max(1.0, floor(wall.x / 2.7));
			float floors = max(1.0, floor(wall.y / 3.0));
			vec2 cell = vec2(UV.x / wall.x * columns, UV.y / wall.y * floors);
			vec2 id = floor(cell);
			vec2 f = fract(cell);
			// اتساخ قرب الأرض وخط فاصل بين الطوابق.
			base *= mix(0.8, 1.0, smoothstep(0.0, 1.0, UV.y));
			base *= 1.0 - 0.1 * step(f.y, 0.03) * step(0.5, id.y);
			float variety = texture(noise_tex, (id + floor(world_pos.xz * 0.21)) * 0.173).r;
			vec3 glass = mix(vec3(0.03, 0.05, 0.08), vec3(0.2, 0.3, 0.42), f.y) * (0.7 + variety * 0.6);
			vec3 frame = vec3(0.78, 0.77, 0.72);
			bool ground = id.y < 0.5;
			if (shop && ground) {
				// واجهة محل: زجاج عريض، وفوقه لوحة بلون المبنى الداكن.
				float front = rect(f, vec2(0.07, 0.04), vec2(0.93, 0.74));
				float pane = rect(f, vec2(0.1, 0.07), vec2(0.9, 0.71));
				base = mix(base, vec3(0.12, 0.13, 0.15), front);
				base = mix(base, glass * 0.8, pane * step(0.012, abs(f.x - 0.5)));
				base = mix(base, base * 0.55 + vec3(0.02), rect(f, vec2(0.05, 0.78), vec2(0.95, 0.96)));
			} else if (ground && abs(id.x - floor(columns * 0.5)) < 0.5) {
				// باب خشبي بإطار.
				float opening = rect(f, vec2(0.3, 0.0), vec2(0.7, 0.74));
				float leaf = rect(f, vec2(0.33, 0.0), vec2(0.67, 0.71));
				vec3 wood = vec3(0.2, 0.11, 0.05) * (0.8 + 0.4 * step(0.5, fract(f.x * 14.0)));
				base = mix(base, frame * 0.8, opening);
				base = mix(base, wood, leaf);
			} else {
				float opening = rect(f, vec2(0.26, 0.3), vec2(0.74, 0.8));
				float pane = rect(f, vec2(0.29, 0.34), vec2(0.71, 0.77));
				float bars = step(0.012, abs(f.x - 0.5)) * step(0.012, abs(f.y - 0.55));
				base = mix(base, frame, opening);
				base = mix(base, glass, pane * bars);
				// عتبة تحت النافذة.
				base = mix(base, base * 0.7, rect(f, vec2(0.23, 0.26), vec2(0.77, 0.3)));
				if (pane * bars > 0.5) {
					rough = 0.15;
					spec = 0.7;
				}
			}
		}
	} else if (kind > 0.45) {
		if (kind > 0.65) {
			// رصيف مبلّط.
			vec2 tile = fract(world_pos.xz / 0.6);
			float joint = clamp(step(tile.x, 0.05) + step(tile.y, 0.05), 0.0, 1.0);
			float tone = texture(noise_tex, floor(world_pos.xz / 0.6) * 0.37).r;
			base *= (0.9 + tone * 0.16) * (1.0 - joint * 0.22);
		} else {
			float sand = texture(noise_tex, world_pos.xz * 0.11).r;
			float fine = texture(noise_tex, world_pos.xz * 1.3).r;
			base *= 0.82 + sand * 0.24 + fine * 0.1;
		}
		rough = 0.95;
		spec = 0.1;
	} else if (kind < 0.25) {
		// طلاء السيارة وزجاجها يعكسان السماء: انعكاس محسوب من اتجاه النظر، بلا خامة ولا مرور رسم إضافي.
		vec3 normal = normalize(world_normal);
		vec3 view = normalize(CAMERA_POSITION_WORLD - world_pos);
		vec3 bounce = reflect(-view, normal);
		float edge = pow(1.0 - clamp(dot(view, normal), 0.0, 1.0), 3.0);
		vec3 sky = mix(vec3(0.5, 0.62, 0.76), vec3(0.09, 0.2, 0.5), clamp(bounce.y, 0.0, 1.0));
		sky = mix(vec3(0.035, 0.034, 0.032), sky, smoothstep(-0.12, 0.08, bounce.y));
		if (kind > 0.15) {
			rough = 0.06;
			spec = 0.85;
			glow = sky * (0.2 + 0.65 * edge);
		} else {
			// لمعان معتدل: الجانب يحتفظ بلون السيارة ولا يصير مرآة للأرض.
			rough = 0.42;
			spec = 0.4;
			glow = sky * (0.04 + 0.26 * edge);
		}
	} else if (kind < 0.35) {
		// سور بيت: لبخ، غطاء علوي أفتح، وباب حديدي كل بضعة أمتار.
		float plaster = texture(noise_tex, vec2(world_pos.x + world_pos.z, world_pos.y) * 0.31).r;
		base *= 0.86 + plaster * 0.22;
		if (abs(world_normal.y) < 0.5) {
			vec2 wall = max(UV2, vec2(0.5));
			base *= mix(0.78, 1.0, smoothstep(0.0, 0.7, UV.y));
			base = mix(base, base * 1.18, step(wall.y - 0.16, UV.y));
			float bays = max(1.0, floor(wall.x / 9.0));
			float along = fract(UV.x / wall.x * bays) * (wall.x / bays);
			float centre = wall.x / bays * 0.5;
			float gate = step(abs(along - centre), 1.5) * step(UV.y, wall.y - 0.22);
			float seam = step(abs(along - centre), 0.03);
			float ribs = 0.82 + 0.18 * step(0.5, fract(along * 4.0));
			vec3 metal = vec3(0.1, 0.16, 0.14) * ribs;
			base = mix(base, metal, gate * (1.0 - seam));
			base = mix(base, vec3(0.03), gate * seam);
			// عمودان على جانبَي الباب.
			float post = step(abs(abs(along - centre) - 1.62), 0.12);
			base = mix(base, base * 1.2, post * (1.0 - gate));
		}
	} else {
		// دهان الطريق: يبهت ويتآكل.
		float wear = texture(noise_tex, world_pos.xz * 0.37).r;
		float fine = texture(noise_tex, world_pos.xz * 2.1).r;
		vec3 asphalt = vec3(0.1, 0.105, 0.115);
		base = mix(asphalt, base * 0.86, smoothstep(0.22, 0.5, wear * 0.75 + fine * 0.45));
		rough = 0.7;
	}
	ALBEDO = base;
	ROUGHNESS = rough;
	EMISSION = glow;
	SPECULAR = spec;
}
