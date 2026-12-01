shader_type spatial;
// مادة نماذج السيارات (assets/vehicles، انظر tools/make_vehicles.py). خامة واحدة ونداء رسم واحد لكل سيارة.
// قناة ألفا في الخامة قناع الطلاء: هناك يُضرب اللون بلون هذه السيارة (paint)، فالنموذج الواحد يظهر بألوان كثيرة.
// ألوان الرؤوس: r عجلة تدور حول محورها (UV2 = ارتفاع المحور وموضعه على الطول)، g زجاج، b مصباح يتوهج ليلاً.

#include "res://assets/shaders/sky_reflection.gdshaderinc"

global uniform float night_amount;

uniform sampler2D atlas : source_color, filter_linear_mipmap;
// متغيرات عادية لا «instance uniform»: لكل سيارة مادتها (VehicleModels.instance).
// متغيرات النسخة خلطت قيم السيارات ببعضها على هاتف صاحب المشروع (مربعات بألوان سيارات أخرى، القرار 104).
uniform vec3 paint : source_color = vec3(1.0);
uniform float wheel_turn = 0.0;
// 1 مصابيح مضاءة ليلاً (مركبة سائرة)، 0 مطفأة (واقفة).
uniform float lamps = 1.0;
// الفرامل تضيء المصابيح الخلفية. turn: 1 إشارة اليسار مضاءة الآن، -1 اليمين، 2 الجهتان (الوميض يحسبه السكربت).
uniform float brake = 0.0;
uniform float turn = 0.0;
// شريط بلون آخر على الأبواب (التاكسي: أبيض بشريط برتقالي). band_low و band_high ارتفاعاه في النموذج، و band_on 0 بلا شريط.
uniform vec3 band_color : source_color = vec3(0.88, 0.44, 0.11);
uniform float band_on = 0.0;
uniform float band_low = 0.4;
uniform float band_high = 0.62;

varying vec3 world_pos;
varying vec3 world_normal;
varying vec3 model_pos;

void vertex() {
	model_pos = VERTEX;
	if (COLOR.r > 0.5) {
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

void fragment() {
	vec4 texel = texture(atlas, UV);
	float stripe = band_on * step(band_low, model_pos.y) * step(model_pos.y, band_high);
	vec3 coat_color = mix(paint, band_color, stripe);
	vec3 base = texel.rgb * mix(vec3(1.0), coat_color, texel.a);
	vec3 n = normalize(world_normal);
	vec3 view = normalize(CAMERA_POSITION_WORLD - world_pos);
	float edge = pow(1.0 - clamp(dot(view, n), 0.0, 1.0), 3.0);
	vec3 sky = sky_reflection(n, view, night_amount);
	float rough = 0.6;
	float spec = 0.3;
	vec3 glow = vec3(0.0);
	if (COLOR.g > 0.5) {
		// زجاج داكن يعكس السماء.
		base = vec3(0.012, 0.016, 0.022);
		rough = 0.06;
		spec = 0.85;
		glow = sky * (0.2 + 0.65 * edge);
	} else if (COLOR.b > 0.5) {
		glow = base * mix(0.08, 2.6, night_amount) * lamps;
		// +X يسار السيارة، و -Z مؤخرتها.
		float rear = step(model_pos.z, 0.0);
		glow += vec3(1.0, 0.07, 0.04) * (base.r + 0.25) * brake * rear * 2.4;
		float side = model_pos.x > 0.0 ? 1.0 : -1.0;
		float blinking = turn > 1.5 ? 1.0 : step(0.5, turn * side);
		glow += vec3(1.0, 0.5, 0.04) * blinking * 2.6;
		rough = 0.2;
		spec = 0.6;
	} else if (COLOR.r > 0.5) {
		rough = 0.75;
	} else {
		// طلاء بطبقة شفافة (القرار 212): لون السيارة تحت طبقة لامعة تعكس السماء والأفق بحدّة،
		// قليلاً حين ينظر إليها الناظر مباشرة، وكثيراً عند الحواف (فرينل). ما ليس طلاءً (صدّام، شبك) مطفأ.
		float coat = texel.a;
		float fresnel = 0.04 + 0.96 * pow(1.0 - clamp(dot(view, n), 0.0, 1.0), 5.0);
		// الطبقة الشفافة تأخذ من الضوء ما تعكسه: الحواف أغمق قليلاً ولامعة.
		base *= 1.0 - 0.35 * fresnel * coat;
		rough = mix(0.62, 0.22, coat);
		spec = mix(0.3, 0.6, coat);
		// الطلاء الفاتح يعكس أقل من الداكن نسبةً إلى لونه: الداكن يبدو مرآة، والأبيض يبقى أبيض.
		float dark = 1.0 - clamp(dot(coat_color, vec3(0.333)), 0.0, 1.0);
		glow = sky * (0.02 + 0.05 * dark + 0.7 * fresnel) * mix(0.25, 1.0, coat);
	}
	ALBEDO = base;
	ROUGHNESS = rough;
	SPECULAR = spec;
	EMISSION = glow;
}
