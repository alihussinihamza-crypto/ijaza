shader_type spatial;
// مادة العالم المشتركة: اللون من الرؤوس، ونوع السطح في قناة ألفا من لون الرأس (مضاعفات 0.05).
// كل تفصيل يُرسم هنا بالحساب وبخامات مصوَّرة تتكرر (tools/make_photo_assets.py): الطابوق واللبخ والمقرنص
// والإسفلت والتراب، وأبواب المحلات،
// النوافذ بستائرها وشبابيك حمايتها ومكيفاتها، الأبواب، واجهات المحلات وبضاعتها، خطوط الرصيف.
// في الليل (night_amount) تضيء النوافذ والمحلات والمصابيح وحدها. الخريطة كلها تبقى نداء رسم واحداً.
//
// الأنواع (MeshBuilder.KIND_*): 20 عادي، 19 مصباح، 18 إسفلت، 17 بيت ملبوخ، 16 بيت طابوق، 15 محل، 14 رصيف،
// 13 جزرة وسطية، 11 جذع، 10 أرض ترابية، 9 ورق شجر، 8 دهان طريق، 7 مظلة مخططة، 6 سور بيت، 5 خرسانة،
// 4 زجاج سيارة، 2 طلاء سيارة، 12 خشب الشناشيل، 3 ذهب (قبة الحرم ومآذنه)، 1 قاشاني (جدران الحرم)،
// 0 حاجز مخطط عاكس (نهايات الخريطة).

#include "res://assets/shaders/sky_reflection.gdshaderinc"

global uniform float night_amount;
// بلل الطريق 0..1 (المطر): يقرؤه الإسفلت. يضبطه Atmosphere.
global uniform float wetness;

uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform sampler2D asphalt_tex : filter_linear_mipmap, repeat_enable;
uniform sampler2D brick_tex : filter_linear_mipmap, repeat_enable;
uniform sampler2D plaster_tex : filter_linear_mipmap, repeat_enable;
uniform sampler2D paver_tex : filter_linear_mipmap, repeat_enable;
uniform sampler2D shutter_tex : filter_linear_mipmap, repeat_enable;
uniform sampler2D ground_tex : filter_linear_mipmap, repeat_enable;
// لون الطابوق المصوَّر نسبةً إلى متوسطه (0.5 = لون البيت كما هو): طابوقة أغمق وأخرى أفتح، وملاط باهت.
uniform sampler2D brick_color_tex : filter_linear_mipmap, repeat_enable;

// دوران عجلات المركبة المتحركة: رؤوس العجلة تحمل UV.x = 9 ومركز محورها في UV2 (ارتفاع، موضع على الطول).
// متغير عادي: المركبة المبنية بالكود تأخذ نسخة من المادة (TrafficView). لا «instance uniform» (القرار 104).
uniform float wheel_turn = 0.0;

varying vec3 world_pos;
varying vec3 world_normal;

void vertex() {
	if (UV.x > 8.5 && UV.x < 9.5) {
		float c = cos(wheel_turn);
		float s = sin(wheel_turn);
		vec2 arm = vec2(VERTEX.y - UV2.x, VERTEX.z - UV2.y);
		VERTEX.y = UV2.x + arm.x * c - arm.y * s;
		VERTEX.z = UV2.y + arm.x * s + arm.y * c;
		vec2 tilt = NORMAL.yz;
		NORMAL.y = tilt.x * c - tilt.y * s;
		NORMAL.z = tilt.x * s + tilt.y * c;
	}
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

// 1 داخل مستطيل مركزه c ونصف مقاسه h.
float box(vec2 p, vec2 c, vec2 h) {
	return step(abs(p.x - c.x), h.x) * step(abs(p.y - c.y), h.y);
}

// قوس مدبَّب (متساوي الأضلاع) فوق فتحة عرضها w تبدأ قوسها على ارتفاع spring. q بالمتر من منتصف أسفل الفتحة.
float pointed_arch(vec2 q, float w, float spring) {
	float half_w = w * 0.5;
	if (abs(q.x) > half_w || q.y < 0.0) {
		return 0.0;
	}
	if (q.y < spring) {
		return 1.0;
	}
	return step(length(q - vec2(half_w, spring)), w) * step(length(q - vec2(-half_w, spring)), w);
}

// قاشاني: نجوم ثمانية من مربعين متقاطعين، فيروزي على لازوردي بخطوط كريمية. p بالمتر.
vec3 kashi(vec2 p, float scale) {
	vec2 f = fract(p * scale) - 0.5;
	vec2 r = vec2(f.x + f.y, f.x - f.y) * 0.7071;
	float d = min(max(abs(f.x), abs(f.y)), max(abs(r.x), abs(r.y)));
	vec3 cobalt = vec3(0.018, 0.06, 0.26);
	vec3 turquoise = vec3(0.04, 0.34, 0.38);
	vec3 cream = vec3(0.72, 0.64, 0.46);
	vec3 col = mix(turquoise, cobalt, step(0.3, d));
	col = mix(col, cream, step(abs(d - 0.3), 0.03));
	col = mix(col, vec3(0.7, 0.46, 0.08), step(length(f), 0.065));
	return col;
}

// ميل الخامة (قناتا G و B) يُضاف إلى العمودي على محورَي السطح: تضاريس بلا مماسات في الشبكة.
vec3 bumped(vec3 n, vec3 t, vec3 b, vec2 slope, float strength) {
	return normalize(n + (t * (slope.x - 0.5) + b * (slope.y - 0.5)) * strength * 2.0);
}

void fragment() {
	// ألوان الرؤوس مكتوبة بقيم sRGB، والإضاءة تُحسب خطياً.
	vec3 base = pow(COLOR.rgb, vec3(2.2));
	int kind = int(floor(COLOR.a * 20.0 + 0.5));
	float rough = 0.85;
	float spec = 0.2;
	float metal = 0.0;
	vec3 glow = vec3(0.0);
	vec3 n = normalize(world_normal);
	vec3 bent = n;
	vec3 view = normalize(CAMERA_POSITION_WORLD - world_pos);
	bool flat_face = abs(n.y) > 0.5;
	// محور أفقي على امتداد الجدار.
	vec3 along_wall = normalize(vec3(n.z, 0.0, -n.x) + vec3(0.0001, 0.0, 0.0));
	vec3 up_axis = vec3(0.0, 1.0, 0.0);

	if (kind == 18) {
		// إسفلت: حصى وشقوق من الخامة، بقع عريضة ورُقع أغمق من الضجيج.
		vec4 t = texture(asphalt_tex, world_pos.xz * 0.24);
		float blotch = texture(noise_tex, world_pos.xz * 0.041).r;
		float patchwork = texture(noise_tex, world_pos.xz * 0.012 + 3.7).r;
		base *= (0.35 + t.r * 1.3) * (0.9 + (blotch - 0.5) * 0.3);
		base = mix(base, base * 0.8, smoothstep(0.64, 0.66, patchwork));
		bent = bumped(n, vec3(1.0, 0.0, 0.0), vec3(0.0, 0.0, 1.0), t.gb, 0.7);
		rough = 0.9;
		spec = 0.14;
		if (wetness > 0.01) {
			// إسفلت مبتل: أغمق وألمع، وبرك في المنخفضات تعكس السماء.
			float puddle = smoothstep(0.52, 0.7, blotch) * wetness;
			float film = wetness * (0.45 + 0.55 * puddle);
			base *= mix(1.0, 0.5, wetness);
			bent = normalize(mix(bent, n, puddle));
			rough = mix(rough, 0.07, film);
			spec = mix(spec, 0.85, film);
			float graze = pow(1.0 - clamp(dot(view, n), 0.0, 1.0), 4.0);
			glow += sky_reflection(n, view, night_amount) * film * (0.05 + 0.5 * graze);
		}
	} else if (kind == 14 || kind == 13) {
		if (flat_face) {
			// رصيف مقرنص.
			vec4 t = texture(paver_tex, world_pos.xz * 0.56);
			float tone = texture(noise_tex, world_pos.xz * 0.09).r;
			base *= (0.3 + t.r * 1.4) * (0.9 + (tone - 0.5) * 0.3);
			bent = bumped(n, vec3(1.0, 0.0, 0.0), vec3(0.0, 0.0, 1.0), t.gb, 0.8);
		} else {
			// حافة الرصيف مخططة: أصفر وأبيض للرصيف، أسود وأبيض للجزرة الوسطية.
			float along = dot(world_pos.xz, along_wall.xz);
			float stripe = step(0.5, fract(along / 2.4));
			vec3 dark = kind == 14 ? vec3(0.82, 0.52, 0.02) : vec3(0.025);
			float wear = texture(noise_tex, vec2(along * 0.6, world_pos.y * 3.0)).r;
			base = mix(dark, vec3(0.78), stripe) * (0.7 + wear * 0.5);
		}
		rough = 0.92;
		spec = 0.12;
	} else if (kind == 10) {
		// تراب: خامة مصوَّرة بمقاسين حتى لا يظهر تكرارها من بعيد.
		vec4 t = texture(ground_tex, world_pos.xz * 0.19);
		float wide = texture(ground_tex, world_pos.xz * 0.023 + 0.37).r;
		float sand = texture(noise_tex, world_pos.xz * 0.05).r;
		base *= (0.35 + t.r * 0.9 + wide * 0.4) * (0.88 + sand * 0.24);
		bent = bumped(n, vec3(1.0, 0.0, 0.0), vec3(0.0, 0.0, 1.0), t.gb, 0.6);
		rough = 0.96;
		spec = 0.08;
	} else if (kind == 8) {
		// دهان الطريق: يبهت ويتآكل ويظهر الإسفلت من تحته.
		vec4 t = texture(asphalt_tex, world_pos.xz * 0.27);
		float wear = texture(noise_tex, world_pos.xz * 0.37).r;
		vec3 asphalt = vec3(0.1, 0.105, 0.115) * (0.6 + t.r * 0.8);
		base = mix(asphalt, base * (0.74 + t.r * 0.3), smoothstep(0.2, 0.46, wear * 0.7 + t.r * 0.5));
		bent = bumped(n, vec3(1.0, 0.0, 0.0), vec3(0.0, 0.0, 1.0), t.gb, 0.3);
		rough = 0.72;
	} else if (kind >= 15 && kind <= 17) {
		bool shop = kind == 15;
		if (flat_face) {
			// السطح: خرسانة مغبرّة.
			float p = texture(plaster_tex, world_pos.xz * 0.21).r;
			base *= 0.6 * (0.7 + p * 0.6);
			rough = 0.95;
		} else {
			vec2 wall = max(UV2, vec2(0.5));
			vec2 uv = UV;
			vec4 t = kind == 16 ? texture(brick_tex, uv / 1.7) : texture(plaster_tex, uv * 0.31);
			vec2 slope = t.gb;
			float bump = kind == 16 ? 1.0 : 0.5;
			// اللبخ: تفصيل الخامة، وبقع عريضة باهتة وأخرى داكنة كما يشيخ الجدار تحت الشمس والمطر.
			float patches = texture(noise_tex, uv * 0.045 + COLOR.rg * 3.0).r;
			float grime = texture(noise_tex, vec2(uv.x * 0.21, uv.y * 0.035) + COLOR.gb * 5.0).r;
			vec3 wall_color = base * (0.42 + t.r * 1.16) * (0.82 + patches * 0.36) * (1.0 - 0.1 * smoothstep(0.55, 0.8, grime));
			if (kind == 16) {
				// لون الطابوقة من الصورة، مخفَّف التشبع: الطابوق العراقي أصفر باهت، والصورة كانت تجعله برتقالياً (القرار 212).
				vec3 tint = min(texture(brick_color_tex, uv / 1.7).rgb * 2.0, vec3(1.7));
				tint = mix(vec3(dot(tint, vec3(0.333))), tint, 0.4);
				wall_color = pow(COLOR.rgb * tint, vec3(2.2)) * (0.8 + t.r * 0.4);
			}
			// بذرة ثابتة لكل واجهة: تختلف بها البيوت في ما بينها.
			// تُقرَّب إلى درجات: فرق استيفاء ضئيل بين بكسل وآخر كان يقلب نتيجة التجزئة.
			float seed = floor(fract(dot(floor(wall * 4.0 + 0.5), vec2(0.183, 0.094)) + dot(floor(COLOR.rgb * 64.0 + 0.5), vec3(0.048, 0.083, 0.12))) * 64.0) / 64.0;
			// اتساخ قرب الأرض، وسيلان ماء تحت السطح.
			wall_color *= mix(0.72, 1.0, smoothstep(0.0, 1.3, uv.y));
			float streak = texture(noise_tex, vec2(uv.x * 0.8, uv.y * 0.06) + seed).r;
			wall_color *= 1.0 - 0.14 * smoothstep(0.6, 0.82, streak) * smoothstep(wall.y - 1.8, wall.y, uv.y);

			float columns = max(1.0, floor(wall.x / 2.6));
			float floors = max(1.0, floor(wall.y / 3.1));
			vec2 cell = vec2(uv.x / wall.x * columns, uv.y / wall.y * floors);
			vec2 id = floor(cell);
			vec2 f = fract(cell);
			vec2 cell_m = vec2(wall.x / columns, wall.y / floors);
			// p: بالمتر من مركز الخلية. q: بالمتر، وصفره أرضية الطابق.
			vec2 p = (f - 0.5) * cell_m;
			vec2 q = vec2(p.x, f.y * cell_m.y);
			float h1 = hash(id + seed * 91.0);
			float h2 = hash(id * 1.7 + seed * 53.0 + 4.2);
			float h3 = hash(id * 2.3 + seed * 17.0 + 9.1);
			bool ground = id.y < 0.5;
			bool opening = false;
			float fresnel = pow(1.0 - clamp(dot(view, n), 0.0, 1.0), 2.5);
			vec3 mirror = sky_reflection(n, view, night_amount);

			if (shop && ground) {
				float bay = cell_m.x * 0.5 - 0.16;
				float top = min(cell_m.y - 0.95, 2.9);
				if (abs(q.x) < bay && q.y < top) {
					opening = true;
					if (h1 > 0.74) {
						// محل مغلق: باب لفّاف معدني وقفله.
						vec4 s = texture(shutter_tex, q);
						vec3 metal = mix(vec3(0.33, 0.35, 0.37), vec3(0.16, 0.25, 0.3), step(0.5, h2));
						wall_color = metal * (0.45 + s.r * 1.1);
						wall_color = mix(wall_color, vec3(0.02), box(q, vec2(0.0, 0.16), vec2(0.07, 0.05)));
						slope = s.gb;
						bump = 1.1;
						rough = 0.42;
						spec = 0.55;
					} else {
						// واجهة زجاج بإطار ألمنيوم، وخلفها رفوف بضاعة.
						vec3 frame = vec3(0.42, 0.43, 0.44);
						vec3 color = frame;
						float pane = step(abs(q.x), bay - 0.06) * step(0.32, q.y) * step(q.y, top - 0.07);
						if (q.y < 0.32) {
							color = base * 0.34;
						}
						if (pane > 0.5) {
							// رفوف على الجدار الخلفي: بضاعة بألوان هادئة، وأرضية وسقف أفتح.
							vec2 shelf = vec2(q.x * 2.2 + seed * 7.0, q.y * 1.9);
							vec2 item_id = floor(shelf);
							vec2 item_f = fract(shelf);
							float item = hash(item_id + id.x * 7.0 + seed * 13.0);
							vec3 goods = mix(vec3(0.3, 0.26, 0.2), 0.5 + 0.5 * cos(6.2831 * (item + vec3(0.0, 0.33, 0.67))), 0.45);
							float filled = step(0.2, item_f.y) * step(item_f.y, 0.25 + item * 0.7) * step(0.1, item_f.x) * step(item_f.x, 0.9);
							vec3 interior = mix(vec3(0.05, 0.048, 0.045), goods * 0.2, filled);
							// لوح الرف.
							interior = mix(interior, vec3(0.12, 0.1, 0.08), step(item_f.y, 0.07));
							float mullion = step(abs(abs(q.x) - 0.55), 0.03) * step(q.y, 2.2)
								+ step(abs(q.y - 2.2), 0.03) + step(abs(fract(q.x / 1.5 + 0.5) - 0.5), 0.016);
							mullion = clamp(mullion, 0.0, 1.0);
							color = mix(interior, mirror, 0.16 + 0.5 * fresnel);
							color = mix(color, frame, mullion);
							// المحل مفتوح في الليل: ضوء أبيض من الداخل.
							float trading = step(0.18, h2);
							glow = (interior * 3.2 + vec3(0.26, 0.24, 0.19)) * night_amount * trading * (1.0 - mullion);
							rough = mix(0.08, 0.4, mullion);
							spec = 0.7;
						}
						wall_color = color;
						slope = vec2(0.5);
					}
				}
			} else if (ground && abs(id.x - floor(columns * 0.5)) < 0.5) {
				// باب حديد بدرفتين وحشوات، فوقه شبّاك صغير ومصباح.
				wall_color = mix(wall_color, wall_color * 1.2, box(q, vec2(0.0, 1.17), vec2(0.76, 1.25)));
				if (box(q, vec2(0.0, 1.1), vec2(0.64, 1.1)) > 0.5) {
					opening = true;
					vec3 paint = mix(vec3(0.03, 0.1, 0.08), vec3(0.16, 0.05, 0.025), step(0.4, h1));
					paint = mix(paint, vec3(0.02, 0.05, 0.13), step(0.75, h2));
					vec2 leaf = vec2(fract(abs(q.x) / 0.64), fract(q.y / 0.6));
					float panel = step(0.12, leaf.x) * step(leaf.x, 0.88) * step(0.12, leaf.y) * step(leaf.y, 0.88);
					float bevel = step(0.17, leaf.x) * step(leaf.x, 0.83) * step(0.17, leaf.y) * step(leaf.y, 0.83);
					vec3 color = paint * (0.75 + 0.3 * panel + 0.2 * bevel);
					if (q.y > 1.82) {
						// شبّاك فوق الباب بقضبان.
						float bars = step(fract(q.x * 6.0), 0.14);
						color = mix(mix(vec3(0.015), mirror, 0.3 + 0.4 * fresnel), paint, bars);
						glow = vec3(1.0, 0.7, 0.36) * 0.7 * night_amount * (1.0 - bars) * step(0.35, h3);
					}
					color = mix(color, vec3(0.012), step(abs(q.x), 0.012));
					color = mix(color, vec3(0.5, 0.36, 0.1), box(q, vec2(0.09, 1.02), vec2(0.022, 0.08)));
					wall_color = color;
					slope = vec2(0.5);
					rough = 0.5;
					spec = 0.4;
				}
				// عتبة الباب.
				wall_color = mix(wall_color, vec3(0.2, 0.2, 0.19), box(q, vec2(0.0, 0.07), vec2(0.86, 0.07)));
				// مصباح المدخل يضيء الجدار حوله في الليل.
				float porch = length(q - vec2(0.0, 2.52));
				wall_color = mix(wall_color, vec3(0.75), step(porch, 0.07));
				glow += vec3(1.0, 0.74, 0.42) * night_amount * (smoothstep(1.5, 0.0, porch) * 0.5 + step(porch, 0.07) * 2.5);
			} else {
				// نافذة: إطار، ستائر، وشبّاك حماية في الطابق الأرضي. مقاسها ثابت بالمتر.
				vec2 w = p - vec2(0.0, 0.2);
				vec2 half = vec2(0.6, 0.7);
				wall_color = mix(wall_color, wall_color * 1.17 + 0.012, box(w, vec2(0.0), half + 0.08));
				wall_color = mix(wall_color, wall_color * 1.22, box(w, vec2(0.0, -half.y - 0.11), vec2(half.x + 0.16, 0.045)));
				wall_color *= 1.0 - 0.35 * box(w, vec2(0.0, -half.y - 0.2), vec2(half.x + 0.16, 0.045));
				if (h3 > 0.62) {
					// مكيّف شبّاك تحت النافذة، وظله.
					vec2 a = w - vec2(0.2, -half.y - 0.5);
					wall_color *= 1.0 - 0.3 * box(a, vec2(0.03, -0.3), vec2(0.34, 0.07));
					if (box(a, vec2(0.0), vec2(0.34, 0.23)) > 0.5) {
						float louvre = step(0.5, fract(a.y * 22.0)) * step(abs(a.x), 0.28) * step(abs(a.y), 0.17);
						wall_color = vec3(0.6, 0.6, 0.57) * (1.0 - 0.45 * louvre);
						slope = vec2(0.5);
					}
				}
				if (box(w, vec2(0.0), half) > 0.5) {
					opening = true;
					vec3 frame = seed > 0.5 ? vec3(0.5, 0.5, 0.48) : vec3(0.07, 0.05, 0.035);
					vec3 color = frame;
					vec2 g = w / (half - 0.05);
					if (abs(g.x) < 1.0 && abs(g.y) < 1.0) {
						// ستارتان تُسحبان من الجانبين بمقدار يختلف من نافذة إلى أخرى.
						vec3 fabric = mix(vec3(0.5, 0.45, 0.36), vec3(0.3, 0.14, 0.12), step(0.6, h2));
						fabric = mix(fabric, vec3(0.2, 0.3, 0.34), step(0.85, h2));
						float drawn = step(1.0 - h1 * 1.25, abs(g.x));
						float fold = 0.78 + 0.22 * sin(g.x * 36.0);
						vec3 room = mix(vec3(0.012, 0.013, 0.017), fabric * 0.4 * fold, drawn);
						color = mix(room, mirror, 0.22 + 0.5 * fresnel);
						float mullion = clamp(step(abs(g.x), 0.04) + step(abs(g.y - 0.3), 0.035), 0.0, 1.0);
						color = mix(color, frame, mullion);
						// ظل سماكة الجدار على أعلى الزجاج وجانبه.
						color *= 1.0 - 0.45 * step(0.84, g.y);
						color *= 1.0 - 0.25 * step(g.x, -0.9);
						// أكثر من نصف النوافذ مضاء في الليل: ضوء دافئ، وبعضه أبيض.
						float lit = step(0.42, h3 * 0.6 + h1 * 0.4) * night_amount;
						vec3 lamp = mix(vec3(1.0, 0.68, 0.34), vec3(0.8, 0.88, 1.0), step(0.82, h2));
						glow = lamp * mix(vec3(0.55), fabric * 2.2 * fold, drawn) * lit * 1.5 * (1.0 - mullion);
						if (ground) {
							float bars = clamp(step(fract(g.x * 3.5 + 0.5), 0.1) + step(abs(abs(g.y) - 0.55), 0.035), 0.0, 1.0);
							color = mix(color, vec3(0.015), bars);
							glow *= 1.0 - bars;
						}
						rough = 0.1;
						spec = 0.65;
					}
					wall_color = color;
					slope = vec2(0.5);
				}
			}
			if (!opening) {
				// قاعدة الجدار، حافة البلاطة بين الطوابق، وإفريز تحت السطح.
				if (!shop) {
					wall_color *= 1.0 - 0.26 * step(uv.y, 0.42);
				}
				wall_color = mix(wall_color, wall_color * 0.8 + 0.03, step(q.y, 0.17) * step(0.5, id.y));
				wall_color = mix(wall_color, wall_color * 1.14, step(wall.y - 0.32, uv.y));
			}
			base = wall_color;
			bent = bumped(n, along_wall, up_axis, slope, bump);
		}
	} else if (kind == 6) {
		// سور بيت: لبخ، غطاء علوي أفتح، وباب حديدي كل بضعة أمتار بين عمودين.
		vec4 t = texture(plaster_tex, vec2(world_pos.x + world_pos.z, world_pos.y) * 0.31);
		base *= 0.56 + t.r * 0.88;
		vec2 slope = t.gb;
		if (!flat_face) {
			vec2 wall = max(UV2, vec2(0.5));
			base *= mix(0.74, 1.0, smoothstep(0.0, 0.8, UV.y));
			base = mix(base, base * 1.2, step(wall.y - 0.16, UV.y));
			float bays = max(1.0, floor(wall.x / 9.0));
			float along = fract(UV.x / wall.x * bays) * (wall.x / bays);
			float centre = wall.x / bays * 0.5;
			float bay_id = floor(UV.x / wall.x * bays);
			float tint = hash(vec2(bay_id, wall.x));
			float off = abs(along - centre);
			float gate = step(off, 1.5) * step(UV.y, wall.y - 0.22);
			if (gate > 0.5) {
				vec3 paint = mix(vec3(0.05, 0.12, 0.1), vec3(0.13, 0.06, 0.03), step(0.5, tint));
				paint = mix(paint, vec3(0.05, 0.07, 0.11), step(0.8, tint));
				float ribs = 0.8 + 0.2 * step(0.5, fract(along * 5.0));
				float rail = step(abs(UV.y - 0.9), 0.04) + step(abs(UV.y - 0.12), 0.05);
				base = paint * ribs * (1.0 + 0.5 * clamp(rail, 0.0, 1.0));
				base = mix(base, vec3(0.01), step(off, 0.02));
				slope = vec2(0.5);
				rough = 0.5;
				spec = 0.4;
			}
			float post = step(abs(off - 1.62), 0.13);
			base = mix(base, base * 1.22, post * (1.0 - gate));
			// مصباح على عمود الباب.
			float lamp = length(vec2(off - 1.62, UV.y - (wall.y - 0.02)));
			glow = vec3(1.0, 0.76, 0.44) * night_amount * smoothstep(1.3, 0.0, lamp) * 0.45 * step(0.3, tint);
		}
		bent = bumped(n, along_wall, up_axis, slope, 0.45);
	} else if (kind == 5) {
		vec4 t = texture(plaster_tex, vec2(world_pos.x + world_pos.z, world_pos.y) * 0.4 + world_pos.xz * 0.13);
		base *= 0.6 + t.r * 0.8;
		rough = 0.9;
	} else if (kind == 7) {
		// مظلة قماش مخططة.
		float stripe = step(0.5, fract((world_pos.x + world_pos.z) / 0.7));
		float sag = texture(noise_tex, world_pos.xz * 0.5).r;
		base = mix(base, vec3(0.8, 0.78, 0.72), stripe * 0.85) * (0.8 + sag * 0.35);
		rough = 0.9;
	} else if (kind == 9) {
		float leaf = texture(noise_tex, world_pos.xz * 1.7 + world_pos.y * 0.9).r;
		base *= 0.62 + leaf * 0.8;
		rough = 0.9;
		spec = 0.1;
	} else if (kind == 11) {
		// جذع نخلة: حلقات قواعد السعف.
		float ring = fract(world_pos.y * 3.2);
		base *= 0.72 + 0.4 * smoothstep(0.0, 0.5, ring);
		rough = 0.95;
	} else if (kind == 3) {
		// ذهب: صفائح مذهّبة تعكس السماء بلون الذهب، وبريق الشمس عليها. في الليل تضيئها الكشافات.
		vec3 gold = vec3(1.0, 0.72, 0.2);
		vec3 tile = floor(world_pos * vec3(2.4, 3.0, 2.4));
		float vary = 0.86 + 0.28 * hash(tile.xz + tile.y * 7.3);
		vec3 cell = abs(fract(world_pos * vec3(2.4, 3.0, 2.4)) - 0.5);
		float seam = step(0.45, max(cell.y, abs(n.x) > abs(n.z) ? cell.z : cell.x));
		float fres = pow(1.0 - clamp(dot(view, n), 0.0, 1.0), 4.0);
		vec3 mirror = sky_reflection(n, view, night_amount);
		base = gold * 0.62 * vary * (1.0 - 0.3 * seam);
		glow = mirror * gold * (0.55 + 0.45 * fres) * vary * (1.0 - 0.45 * seam) + gold * 0.06;
		// كشافات من الأسفل: جوانب القبة أضوأ من قمتها.
		glow += gold * night_amount * (0.18 + 0.3 * (1.0 - max(n.y, 0.0))) * vary;
		metal = 0.75;
		rough = 0.24;
		spec = 0.9;
	} else if (kind == 1) {
		// جدران الحرم: قاشاني لازوردي وفيروزي، وطاقات بأقواس مدبَّبة في طبقتين، وشريط كتابة تحت الحافة.
		if (flat_face) {
			// أرض الصحن والساحة: رخام فاتح.
			vec4 t = texture(paver_tex, world_pos.xz * 0.35);
			base = vec3(0.29, 0.272, 0.245) * (0.72 + t.r * 0.5);
			// خطوط الرخام: بلاطات كبيرة بفواصل داكنة رفيعة.
			vec2 slab = abs(fract(world_pos.xz / 1.6) - 0.5);
			base *= 1.0 - 0.25 * step(0.485, max(slab.x, slab.y));
			rough = 0.4;
			spec = 0.45;
		} else {
			vec2 wall = max(UV2, vec2(0.5));
			vec2 uv = UV;
			vec3 frame_col = vec3(0.6, 0.48, 0.28);
			vec3 col = kashi(uv, 2.6);
			bool portal = wall.x < 18.0 && wall.y > 12.0;
			float band = min(1.2, wall.y * 0.12);
			float tiers = portal ? 1.0 : (wall.y > 9.0 ? 2.0 : 1.0);
			float tier_h = (wall.y - band) / tiers;
			float ty = min(floor(uv.y / tier_h), tiers - 1.0);
			float local_y = uv.y - ty * tier_h;
			float bays = portal ? 1.0 : max(1.0, floor(wall.x / 4.2));
			float bay = wall.x / bays;
			float bx = (fract(uv.x / bay) - 0.5) * bay;
			float w = portal ? wall.x * 0.62 : bay - 1.3;
			float spring = max(tier_h - 0.55 - 0.866 * w, tier_h * 0.35);
			vec2 q = vec2(bx, local_y - 0.3);
			float inner = pointed_arch(q, w, spring);
			float rim = pointed_arch(q, w + 0.5, spring) - inner;
			float panel = box(vec2(bx, local_y), vec2(0.0, tier_h * 0.5), vec2(bay * 0.5 - 0.22, tier_h * 0.5 - 0.18));
			col = mix(frame_col, col, panel);
			col = mix(col, frame_col * 1.15, rim);
			float lamp_glow = 0.0;
			if (inner > 0.5) {
				if (portal) {
					// الإيوان الكبير مذهّب من الداخل، بخلايا مقرنص.
					// خلايا المقرنص: صفوف من طاقات صغيرة مدبَّبة، كل صف مزاح نصف خلية عن الذي تحته.
					vec2 mq = q * vec2(1.4, 1.1);
					mq.x += 0.5 * mod(floor(mq.y), 2.0);
					vec2 cell_m = vec2(fract(mq.x) - 0.5, fract(mq.y)) / vec2(1.4, 1.1);
					float honey = 0.6 + 0.4 * (1.0 - pointed_arch(cell_m + vec2(0.0, 0.05), 0.5, 0.25));
					vec3 mirror = sky_reflection(n, view, night_amount);
					col = vec3(1.0, 0.66, 0.22) * 0.32 * honey;
					glow = mirror * vec3(1.0, 0.66, 0.22) * 0.45 * honey + vec3(1.0, 0.66, 0.22) * night_amount * 0.6 * honey;
					metal = 0.7;
					rough = 0.25;
					spec = 0.85;
				} else {
					// عمق الطاقة: قاشاني أعتم، وباب خشبي أو شبّاك في الطبقة السفلى.
					col = kashi(uv + 0.25, 3.4) * 0.42;
					float door = box(q, vec2(0.0, 1.1), vec2(min(0.7, w * 0.3), 1.1));
					col = mix(col, vec3(0.08, 0.045, 0.02), door * step(ty, 0.5));
					lamp_glow = step(ty, 0.5) * door;
				}
			}
			// إزار رخامي أسفل الجدار، وشريط كتابة بيضاء على لازوردي تحت الحافة.
			col = mix(col, vec3(0.7, 0.67, 0.6), step(uv.y, 0.3));
			if (uv.y > wall.y - band) {
				float y = (uv.y - (wall.y - band)) / band;
				float script = step(0.56, texture(noise_tex, vec2(uv.x * 0.9, y * 1.6)).r) * step(0.18, y) * step(y, 0.82);
				col = mix(vec3(0.02, 0.06, 0.24), vec3(0.85, 0.82, 0.74), script);
				col = mix(col, frame_col, step(0.88, y) + step(y, 0.1));
			}
			if (metal < 0.5) {
				base = col;
				rough = 0.35;
				spec = 0.55;
				vec3 mirror = sky_reflection(n, view, night_amount);
				float fres = pow(1.0 - clamp(dot(view, n), 0.0, 1.0), 3.0);
				glow = mirror * (0.03 + 0.25 * fres);
				// في الليل: كشافات تضيء الجدران بدفء، وضوء خلف الأبواب.
				glow += col * night_amount * 0.55 + vec3(1.0, 0.72, 0.4) * night_amount * lamp_glow * 0.8;
			} else {
				base = col;
			}
		}
	} else if (kind == 12) {
		// شناشيل: خشب داكن بإطارات، مشبّك في الأعلى وحشوات في الأسفل. بعضها مضاء ليلاً من الداخل.
		vec3 wood = base;
		if (flat_face || UV2.x < 0.01) {
			base = wood * 0.8;
		} else {
			vec2 wall = max(UV2, vec2(0.3));
			vec2 uv = UV;
			float panels = max(1.0, floor(wall.x / 0.85));
			float px = fract(uv.x / wall.x * panels);
			float split = wall.y * 0.36;
			float stile = step(px, 0.07) + step(0.93, px);
			float rail = step(abs(uv.y - split), 0.05) + step(uv.y, 0.09) + step(wall.y - 0.11, uv.y);
			float lit = step(0.45, hash(floor(vec2(uv.x / wall.x * panels, 0.0)) + floor(world_pos.xz * 0.1)));
			vec3 col;
			if (uv.y > split) {
				vec2 d = uv * 7.5;
				float diag = min(abs(fract(d.x + d.y) - 0.5), abs(fract(d.x - d.y) - 0.5));
				float strip = step(diag, 0.2);
				vec3 inside = mix(vec3(0.01, 0.008, 0.006), vec3(0.03, 0.05, 0.06), 0.5);
				col = mix(inside, wood * 1.1, strip);
				glow = vec3(1.0, 0.66, 0.32) * (1.0 - strip) * night_amount * lit * 0.9;
			} else {
				vec2 c = vec2(px - 0.5, (uv.y - split * 0.5) / split);
				float sunk = step(abs(c.x), 0.32) * step(abs(c.y), 0.34);
				col = wood * (0.85 + 0.25 * sunk);
			}
			col = mix(col, wood * 0.75, clamp(stile + rail, 0.0, 1.0));
			glow *= 1.0 - clamp(stile + rail, 0.0, 1.0);
			base = col;
		}
		rough = 0.7;
		spec = 0.25;
	} else if (kind == 0) {
		// حاجز مخطط: شرائط مائلة بلون الحاجز والأبيض، عاكسة في ضوء الليل.
		float stripe = step(0.5, fract((world_pos.x + world_pos.z + world_pos.y) / 0.6));
		base = mix(base, vec3(0.86, 0.86, 0.84), stripe);
		glow = base * night_amount * 0.3;
		rough = 0.45;
		spec = 0.4;
	} else if (kind == 4 || kind == 2) {
		// زجاج السيارة وطلاؤها يعكسان السماء.
		float edge = pow(1.0 - clamp(dot(view, n), 0.0, 1.0), 3.0);
		vec3 sky = sky_reflection(n, view, night_amount);
		if (kind == 4) {
			rough = 0.06;
			spec = 0.85;
			glow = sky * (0.2 + 0.65 * edge);
		} else {
			// لمعان معتدل: الجانب يحتفظ بلون السيارة ولا يصير مرآة للأرض.
			rough = 0.42;
			spec = 0.4;
			glow = sky * (0.04 + 0.26 * edge);
		}
	} else if (kind == 19) {
		// مصباح: يتوهج في الليل، وبصيص خفيف في النهار.
		glow = base * mix(0.12, 3.2, night_amount);
		rough = 0.3;
		spec = 0.5;
	} else {
		// سطح عادي: مجسّمات صغيرة.
		rough = 0.7;
		spec = 0.3;
	}
	ALBEDO = base;
	ROUGHNESS = rough;
	SPECULAR = spec;
	METALLIC = metal;
	EMISSION = glow;
	NORMAL = normalize((VIEW_MATRIX * vec4(bent, 0.0)).xyz);
}
