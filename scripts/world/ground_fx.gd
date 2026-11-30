class_name GroundFx
extends RefCounted
## مسطحات على الأرض بمادتين صغيرتين: بقع ضوء تضاف في الليل، وظلال ناعمة تحت المركبات الواقفة.
## كل نوع شبكة واحدة ونداء رسم واحد.

const POOL_SHADER := "res://assets/shaders/light_pool.gdshader"
const SHADOW_SHADER := "res://assets/shaders/soft_shadow.gdshader"
const ROUND := 0.0
const BEAM := 1.0

static var _pool_material: ShaderMaterial
static var _shadow_material: ShaderMaterial

var _pools := SurfaceTool.new()
var _shadows := SurfaceTool.new()
var _has_pools := false
var _has_shadows := false


func _init() -> void:
	_pools.begin(Mesh.PRIMITIVE_TRIANGLES)
	_shadows.begin(Mesh.PRIMITIVE_TRIANGLES)


static func pool_material() -> ShaderMaterial:
	if _pool_material == null:
		_pool_material = ShaderMaterial.new()
		_pool_material.shader = load(POOL_SHADER)
	return _pool_material


static func shadow_material() -> ShaderMaterial:
	if _shadow_material == null:
		_shadow_material = ShaderMaterial.new()
		_shadow_material.shader = load(SHADOW_SHADER)
	return _shadow_material


## بقعة ضوء. pose: مركزها واتجاهها (+Z المحلي أمام). color.a شدتها.
func add_pool(pose: Transform3D, size: Vector2, color: Color, shape: float = ROUND) -> void:
	_has_pools = true
	_quad(_pools, pose, size, color, shape)


func add_shadow(pose: Transform3D, size: Vector2) -> void:
	_has_shadows = true
	_quad(_shadows, pose, size, Color.WHITE, 0.0)


## يعيد ما بُني: شبكة للبقع وشبكة للظلال (ما كان فارغاً لا يُعاد).
func build() -> Array[MeshInstance3D]:
	var result: Array[MeshInstance3D] = []
	if _has_shadows:
		result.append(_instance("SoftShadows", _shadows, shadow_material()))
	if _has_pools:
		result.append(_instance("LightPools", _pools, pool_material()))
	return result


func _instance(node_name: String, tool: SurfaceTool, material: ShaderMaterial) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.name = node_name
	instance.mesh = tool.commit()
	instance.material_override = material
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return instance


func _quad(tool: SurfaceTool, pose: Transform3D, size: Vector2, color: Color, shape: float) -> void:
	var hx := size.x * 0.5
	var hz := size.y * 0.5
	var corners := [
		[Vector3(-hx, 0, -hz), Vector2(0, 0)], [Vector3(hx, 0, -hz), Vector2(1, 0)],
		[Vector3(hx, 0, hz), Vector2(1, 1)], [Vector3(-hx, 0, hz), Vector2(0, 1)],
	]
	for index: int in [0, 1, 2, 0, 2, 3]:
		tool.set_normal(Vector3.UP)
		tool.set_color(color)
		tool.set_uv(corners[index][1])
		tool.set_uv2(Vector2(shape, 0.0))
		tool.add_vertex(pose * (corners[index][0] as Vector3))
