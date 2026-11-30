class_name DriverInput
extends RefCounted
## ما يطلبه السائق في هذه اللحظة. تكتبه أدوات التحكم على الشاشة (أو لوحة المفاتيح) وتقرؤه السيارة.

## المقود: من -1 (أقصى اليمين) إلى 1 (أقصى اليسار).
var steer := 0.0
## الدواسات: من 0 (مرفوعة) إلى 1 (مضغوطة للآخر).
var throttle := 0.0
var brake := 0.0
var clutch := 0.0


func release_all() -> void:
	steer = 0.0
	throttle = 0.0
	brake = 0.0
	clutch = 0.0
