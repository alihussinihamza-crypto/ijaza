shader_type spatial;
// مشاة يتحركون بلا عظام: كل طرف يدور حول مفصله هنا، فيبقى المشاة كلهم نداء رسم واحداً لكل زيّ.
// UV.x رقم الطرف: 0 ثابت، 1 رجل يسرى، 2 رجل يمنى، 3 ذراع يسرى، 4 ذراع يمنى. UV.y ارتفاع المفصل بالمتر.
// نصف زائد على الرقم (1.5 و 2.5) = ما تحت الركبة: ينثني عند الركبة أولاً ثم يدور مع الفخذ.
// INSTANCE_CUSTOM: rgb لون الثياب، a طور المشي (سالب = واقف).
// لون الرأس: ألفا 0 = قماش يأخذ لون الثياب (و rgb درجته)، ألفا 1 = لون ثابت (بشرة، شعر، حذاء).

const float KNEE = 0.5;

varying vec3 cloth;

void vertex() {
	cloth = INSTANCE_CUSTOM.rgb;
	float part = floor(UV.x + 0.1);
	bool below_knee = fract(UV.x + 0.1) > 0.3;
	float phase = INSTANCE_CUSTOM.a;
	if (phase >= 0.0) {
		// الجسم يرتفع قليلاً حين تمرّ الرجلان إحداهما بالأخرى، وينخفض عند الخطوة.
		VERTEX.y += 0.022 * cos(phase) * cos(phase);
	}
	if (part > 0.5 && phase >= 0.0) {
		// الرجل اليسرى تتقدم مع الذراع اليمنى.
		float together = (part < 1.5 || part > 3.5) ? 1.0 : -1.0;
		float reach = part < 2.5 ? 0.5 : 0.4;
		float angle = sin(phase) * together * reach;
		if (below_knee) {
			// الركبة تنثني والرجل تتأرجح إلى الأمام، وتستقيم قبل أن تطأ القدم الأرض.
			float flex = 0.06 + 0.95 * max(0.0, -cos(phase) * together) * (0.55 + 0.45 * sin(phase) * together);
			float kc = cos(flex);
			float ks = sin(flex);
			vec2 shin = vec2(VERTEX.y - KNEE, VERTEX.z);
			VERTEX.y = KNEE + shin.x * kc - shin.y * ks;
			VERTEX.z = shin.x * ks + shin.y * kc;
			vec2 kn = vec2(NORMAL.y, NORMAL.z);
			NORMAL.y = kn.x * kc - kn.y * ks;
			NORMAL.z = kn.x * ks + kn.y * kc;
		}
		float pivot = UV.y;
		float c = cos(angle);
		float s = sin(angle);
		vec2 limb = vec2(VERTEX.y - pivot, VERTEX.z);
		VERTEX.y = pivot + limb.x * c - limb.y * s;
		VERTEX.z = limb.x * s + limb.y * c;
		vec2 n = vec2(NORMAL.y, NORMAL.z);
		NORMAL.y = n.x * c - n.y * s;
		NORMAL.z = n.x * s + n.y * c;
	}
}

void fragment() {
	vec3 base = COLOR.a < 0.5 ? cloth * COLOR.rgb : COLOR.rgb;
	ALBEDO = pow(base, vec3(2.2));
	ROUGHNESS = 0.85;
	SPECULAR = 0.2;
}
