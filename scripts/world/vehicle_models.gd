class_name VehicleModels
extends RefCounted
## نماذج السيارات المحوَّلة في assets/vehicles (انظر tools/make_vehicles.py و CREDITS.md).
## لكل نموذج ثلاث شبكات: Full (هيكل وعجلاته، نداء رسم واحد)، Body، Wheel. ومادة واحدة بخامته.
## لون الطلاء ودوران العجلات ومصابيح الليل متغيرات في vehicle.gdshader، ولكل سيارة مادتها.
## لا تُستعمل «متغيرات النسخة» (instance uniform): خلطت قيم السيارات ببعضها على هاتف (القرار 104).

const DIR := "res://assets/vehicles/"
const SHADER := "res://assets/shaders/vehicle.gdshader"

static var _meshes: Dictionary = {}
static var _materials: Dictionary = {}
static var _parked: Dictionary = {}


static func has(id: String) -> bool:
	return info(id).size() > 0 and ResourceLoader.exists(DIR + id + ".gltf")


static func info(id: String) -> Dictionary:
	return ContentDB.get_doc("vehicle_models").get("models", {}).get(id, {})


## مقاس النموذج كما صُمّم: عرض، ارتفاع، طول.
static func size(id: String) -> Vector3:
	var numbers: Array = info(id).get("size", [1.8, 1.4, 4.4])
	return Vector3(numbers[0], numbers[1], numbers[2])


static func mesh(id: String, part: String = "Full") -> Mesh:
	if not _meshes.has(id):
		var parts := {}
		var scene := load(DIR + id + ".gltf") as PackedScene
		if scene != null:
			var root := scene.instantiate()
			for node in root.find_children("*", "MeshInstance3D", true, false):
				parts[str(node.name)] = (node as MeshInstance3D).mesh
			root.free()
		_meshes[id] = parts
	return (_meshes[id] as Dictionary).get(part)


static func material(id: String) -> ShaderMaterial:
	if not _materials.has(id):
		var shared := ShaderMaterial.new()
		shared.shader = load(SHADER)
		shared.set_shader_parameter("atlas", load(DIR + id + ".png"))
		_materials[id] = shared
	return _materials[id]


## مادة خاصة بسيارة واحدة: المظلّل والخامة مشتركان، والقيم (لون، عجلات، مصابيح) لها وحدها.
static func own_material(id: String, paint: Color) -> ShaderMaterial:
	var own := material(id).duplicate() as ShaderMaterial
	own.set_shader_parameter("paint", paint if bool(info(id).get("tintable", true)) else Color.WHITE)
	return own


## مادة السيارات الواقفة: لا تتغير، فتتشاركها كل الواقفات من النموذج واللون نفسيهما.
static func parked_material(id: String, paint: Color) -> ShaderMaterial:
	var key := id + "/" + paint.to_html(false)
	if not _parked.has(key):
		var shared := own_material(id, paint)
		shared.set_shader_parameter("lamps", 0.0)
		_parked[key] = shared
	return _parked[key]


## نسخة من النموذج بلون طلاء. scale_to_length: طول المركبة المطلوب بالمتر (0 = كما هو).
static func instance(id: String, paint: Color, part: String = "Full", scale_to_length: float = 0.0) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh(id, part)
	node.material_override = own_material(id, paint)
	if scale_to_length > 0.0:
		node.scale = Vector3.ONE * (scale_to_length / size(id).z)
	return node


## يغيّر قيمة في مادة هذه السيارة (wheel_turn, lamps, brake, turn).
static func set_param(node: MeshInstance3D, param: StringName, value: Variant) -> void:
	var own := node.material_override as ShaderMaterial
	if own != null:
		own.set_shader_parameter(param, value)
