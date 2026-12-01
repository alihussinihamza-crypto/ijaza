class_name DailyChallenges
extends RefCounted
## التحديات اليومية: مهمات قصيرة من data/challenges.json، يُختار منها كل يوم عدد ثابت بحسب التاريخ وحده.
## لا شبكة ولا خادم: التاريخ نفسه يعطي التحديات نفسها على كل هاتف. المكافأة مرة في اليوم لكل تحدٍّ (Economy).

static func today() -> String:
	return Time.get_date_string_from_system()


## تحديات هذا التاريخ (YYYY-MM-DD)، بترتيب ثابت له.
static func for_date(date: String, count: int = -1) -> Array:
	var config := ContentDB.get_doc("challenges")
	var pool: Array = (config.get("records", []) as Array).duplicate()
	var wanted := mini(int(config.get("per_day", 4)) if count < 0 else count, pool.size())
	var rng := RandomNumberGenerator.new()
	# بذرة من التاريخ: hash النص ثابت بين التشغيلات والأجهزة.
	rng.seed = date.hash()
	QuizSession._shuffle(pool, rng)
	return pool.slice(0, wanted)


static func find(challenge_id: String) -> Dictionary:
	return ContentDB.find_record("challenges", challenge_id)


## تخطيط الخريطة كما يريده التحدي: نسخة بمرور أكثر إن حمل traffic_scale (ساعة الذروة)، وإلا التخطيط نفسه.
static func scaled_layout(layout: Dictionary, challenge_id: String) -> Dictionary:
	var challenge := find(challenge_id)
	var scale := float(challenge.get("traffic_scale", 1.0))
	# طلب تحدٍّ بقي لخريطة أخرى لا يزحم هذه الخريطة.
	if is_equal_approx(scale, 1.0) or not layout.has("traffic") or str(challenge.get("map", "")) != str(layout.get("id", "")):
		return layout
	var busy := layout.duplicate(true)
	for key: String in ["vehicles", "pedestrians"]:
		if busy.traffic.has(key):
			busy.traffic[key] = roundi(float(busy.traffic[key]) * scale)
	return busy


## هل هذا السجل تحدٍّ (لا مهمة أكاديمية)؟
static func is_challenge(record: Dictionary) -> bool:
	return record.has("reward_iqd")

