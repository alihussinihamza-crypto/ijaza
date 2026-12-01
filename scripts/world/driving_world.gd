class_name DrivingWorld
extends Node3D
## أساس كل خريطة قيادة: ساحة التدريب، والخرائط المبنية من قطع الطرق.
## جلسة القيادة تتعامل مع الخريطة من هنا فقط، فلا تعرف نوعها.

## تخطيط الخريطة كما في ملف بياناتها.
var layout: Dictionary = {}
var spawn_pose := Transform3D()
## أقماع قابلة للسقوط، أو null إن لم يكن في الخريطة أقماع.
var cones: ConeField


func setup(_map_layout: Dictionary) -> void:
	pass


## مواقف الركن التي يُحكم عليها.
func bays() -> Array:
	return layout.get("bays", [])


## تُستدعى بعد إنشاء سيارة اللاعب، لتتفاعل معها الخريطة (المرور والمشاة).
func attach_player(_car: PlayerCar) -> void:
	pass


## ما تعدّه الخريطة من مناورات (ساحة التدريب: اللفّات وخطوط التوقف والمنحدر)، بمفاتيح من MISSION_FACTS.
func course_facts() -> Dictionary:
	return {}


## حد السرعة عند موضع بالكيلومتر/ساعة، أو صفر إن لم يكن هناك حد.
func speed_limit_at(_position: Vector3) -> float:
	return 0.0


## وضعية على الأرض من إحداثيات الخريطة [x, z] واتجاه بالدرجات.
static func pose_at(position: Array, heading_deg: float, height: float = 0.0) -> Transform3D:
	return Transform3D(
		Basis(Vector3.UP, deg_to_rad(heading_deg)), Vector3(position[0], height, position[1]))
