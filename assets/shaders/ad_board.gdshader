shader_type spatial;
// وجوه إعلانات الشوارع (AdBoards): كل الإعلانات من أطلس واحد لكل صيغة، فمادة واحدة ونداء رسم واحد لكل صيغة.
// ألفا لون الرأس مقدار إضاءة اللوحة في الليل: 1 لوحة طريق مضاءة، أقل لجدار، 0 لإعلان على مركبة.
// لا قيم خاصة بنسخة (القرار 104): موضع الإعلان في الأطلس محمول في UV الرؤوس.

global uniform float night_amount;
uniform sampler2D atlas : source_color, filter_linear_mipmap;

void fragment() {
	vec3 picture = texture(atlas, UV).rgb;
	ALBEDO = picture * COLOR.rgb;
	ROUGHNESS = 0.62;
	SPECULAR = 0.25;
	// ضوء كشافات اللوحة: يكفي لقراءتها ليلاً من غير أن تتوهج كالشاشة.
	EMISSION = picture * night_amount * COLOR.a * 0.85;
}
