class_name SignPosts
extends RefCounted
## شواخص المرور في الشارع: الرسوم نفسها التي في «دليل السائق» (assets/signs/*.svg) على لوحات فوق أعمدة.
## كل نوع شاخصة شبكة واحدة ونداء رسم واحد، مهما تكرر في الخريطة.

const DIR := "res://assets/signs/"
const POLE := Color("7d838a")
const BACK := Color("8d9299")

var _tools: Dictionary = {}
var count := 0
## قواعد الأعمدة المزروعة، ليُسأل عنها قبل زرع غيرها (شاخصتان في موضع واحد تغطي إحداهما الأخرى).
var feet: PackedVector3Array = []
var _reserved: PackedVector3Array = []


static func has(sign_id: String) -> bool:
	return ResourceLoader.exists(DIR + sign_id + ".svg")


## شاخصة على عمود. foot: قاعدة العمود، facing: الاتجاه الذي تواجهه اللوحة (نحو القادم).
## posts: بنّاء شبكة العالم، يأخذ العمود وظهر اللوحة.
## pole = false: الشاخصة مرسومة على جدار (ساحة التدريب)، بلا عمود ولا ظهر.
func add(sign_id: String, foot: Vector3, facing: Vector2, posts: MeshBuilder, height: float = 2.3, side: float = 0.72,
		pole: bool = true) -> void:
	if not has(sign_id):
		return
	count += 1
	feet.append(foot)
	var pose := Transform3D(Basis(Vector3.UP, atan2(facing.x, facing.y)), foot)
	if pole:
		posts.add_cylinder(pose * Transform3D(Basis(), Vector3(0, (height + side * 0.5) * 0.5, -0.04)), 0.035, height + side * 0.5, 5, POLE)
		posts.add_box(pose * Transform3D(Basis(), Vector3(0, height, -0.012)), Vector3(side * 0.92, side * 0.92, 0.015), BACK)
	if not _tools.has(sign_id):
		var tool := SurfaceTool.new()
		tool.begin(Mesh.PRIMITIVE_TRIANGLES)
		_tools[sign_id] = tool
	var tool: SurfaceTool = _tools[sign_id]
	var half := side * 0.5
	var corners := [
		[Vector3(-half, height + half, 0), Vector2(0, 0)], [Vector3(half, height + half, 0), Vector2(1, 0)],
		[Vector3(half, height - half, 0), Vector2(1, 1)], [Vector3(-half, height - half, 0), Vector2(0, 1)],
	]
	for corner: int in [0, 1, 2, 0, 2, 3]:
		tool.set_normal(pose.basis.z)
		tool.set_uv(corners[corner][1])
		tool.add_vertex(pose * (corners[corner][0] as Vector3))


## يحجز موضعاً لشيء آخر على الرصيف (عمود إشارة ضوئية)، فلا تُزرع شاخصة ملاصقة له.
func reserve(foot: Vector3) -> void:
	_reserved.append(foot)


## هل الموضع بعيد عن كل شاخصة مزروعة بمقدار gap متراً على الأقل؟
func is_free(foot: Vector3, gap: float) -> bool:
	for other: Vector3 in feet + _reserved:
		if other.distance_to(foot) < gap:
			return false
	return true


func build() -> Array[MeshInstance3D]:
	var made: Array[MeshInstance3D] = []
	for sign_id: String in _tools:
		var material := StandardMaterial3D.new()
		material.albedo_texture = load(DIR + sign_id + ".svg")
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
		material.alpha_scissor_threshold = 0.5
		material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		material.roughness = 0.5
		var instance := MeshInstance3D.new()
		instance.name = "Sign_" + sign_id
		instance.mesh = (_tools[sign_id] as SurfaceTool).commit()
		instance.material_override = material
		instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		made.append(instance)
	return made
