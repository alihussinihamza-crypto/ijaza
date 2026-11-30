shader_type spatial;
// مشاة يتحركون بلا عظام: كل طرف يدور حول مفصله هنا، فيبقى المشاة كلهم نداء رسم واحداً لكل زيّ.
// UV.x رقم الطرف: 0 ثابت، 1 رجل يسرى، 2 رجل يمنى، 3 ذراع يسرى، 4 ذراع يمنى. UV.y ارتفاع المفصل بالمتر.
// INSTANCE_CUSTOM: rgb لون الثياب، a طور المشي (سالب = واقف).
// لون الرأس: ألفا 0 = قماش يأخذ لون الثياب (و rgb درجته)، ألفا 1 = لون ثابت (بشرة، شعر، حذاء).

varying vec3 cloth;

void vertex() {
	cloth = INSTANCE_CUSTOM.rgb;
	float part = UV.x;
	float phase = INSTANCE_CUSTOM.a;
	if (part > 0.5 && phase >= 0.0) {
		// الرجل اليسرى تتقدم مع الذراع اليمنى.
		float together = (part < 1.5 || part > 3.5) ? 1.0 : -1.0;
		float reach = part < 2.5 ? 0.55 : 0.4;
		float angle = sin(phase) * together * reach;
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
