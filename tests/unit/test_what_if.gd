extends GutTest
## «ماذا تفعل لو؟»: سلامة المواقف في الملف، ومنطق الجولة (الاختيار، الوقت، النتيجة).

func _records() -> Array:
	return ContentDB.get_records("what_if")


func test_there_are_at_least_twelve_well_formed_situations() -> void:
	var records := _records()
	assert_gte(records.size(), 12)
	var seen := {}
	for record: Dictionary in records:
		assert_false(seen.has(record.id), "duplicate id %s" % record.id)
		seen[record.id] = true
		for field: String in ["title", "situation", "explanation"]:
			assert_ne(str(record[field].ar), "", "%s.%s" % [record.id, field])
			assert_ne(str(record[field].en), "", "%s.%s" % [record.id, field])
		assert_eq((record.options as Array).size(), 3, "%s offers three actions" % record.id)
		for option: Dictionary in record.options:
			assert_ne(str(option.ar), "")
			assert_ne(str(option.en), "")
		assert_between(int(record.answer), 0, 2, str(record.id))
		assert_false(ContentDB.find_record("lessons", "unit_%d" % int(record.unit)).is_empty(), "%s points at a unit" % record.id)
	for id: String in ["brake_failure", "tyre_burst", "skid_wet", "child_runs_out", "dazzled", "stall_in_junction"]:
		assert_true(seen.has(id), "the brief's example %s is there" % id)


## النصائح قواعد قيادة آمنة عامة: لا رقم ولا غرامة ولا مادة قانونية فيها (قاعدة المصادر).
func test_the_advice_states_no_law_no_fine_and_no_number() -> void:
	var forbidden := ["دينار", "غرامة", "المادة", "قانون", "fine", "dinar", "article", "law "]
	for record: Dictionary in _records():
		var texts: Array = [record.title, record.situation, record.explanation]
		texts.append_array(record.options)
		for text: Dictionary in texts:
			for language: String in ["ar", "en"]:
				var words := str(text[language])
				for digit in 10:
					assert_eq(words.find(str(digit)), -1, "%s: '%s' carries a number" % [record.id, words])
				for word: String in forbidden:
					assert_eq(words.to_lower().find(word), -1, "%s: '%s' speaks of '%s'" % [record.id, words, word])


func test_a_round_is_a_shuffled_handful_with_shuffled_options() -> void:
	var config := ContentDB.get_doc("what_if")
	var round := WhatIfSession.start(7)
	assert_eq(round.total(), int(config.round))
	assert_eq(round.seconds, float(config.seconds))
	assert_almost_eq(round.left, round.seconds, 0.001)
	var ids := {}
	for situation: Dictionary in round.situations:
		ids[situation.id] = true
	assert_eq(ids.size(), round.total(), "no situation twice in a round")
	for order: Array in round.orders:
		var sorted := order.duplicate()
		sorted.sort()
		assert_eq(sorted, [0, 1, 2], "every option is shown once")
	var same := WhatIfSession.start(7)
	assert_eq(same.situations.map(func(s: Dictionary) -> String: return str(s.id)), round.situations.map(func(s: Dictionary) -> String: return str(s.id)), "the same seed deals the same round")
	assert_eq(WhatIfSession.start(3, 0).total(), _records().size(), "a count of zero deals them all")
	# في جولات كثيرة لا يبقى الصحيح في الموضع نفسه.
	var first_slot := 0
	for seed_value in range(1, 41):
		var dealt := WhatIfSession.start(seed_value, 1)
		first_slot += 1 if int(dealt.order()[0]) == int(dealt.current().answer) else 0
	assert_between(first_slot, 3, 30, "the right action moves around")


func test_the_right_action_scores_and_a_second_choice_is_ignored() -> void:
	var round := WhatIfSession.start(11, 3)
	var right := int(round.current().answer)
	assert_false(round.answered())
	assert_true(round.answer(right))
	assert_true(round.answered())
	assert_false(round.answer((right + 1) % 3), "the first choice stands")
	assert_eq(round.answers.size(), 1)
	assert_false(round.tick(60.0), "the clock stops once answered")
	round.next()
	assert_eq(round.index, 1)
	assert_almost_eq(round.left, round.seconds, 0.001, "a fresh clock for the next one")
	assert_false(round.answer((int(round.current().answer) + 1) % 3))
	round.next()
	assert_eq(round.score(), 1)


func test_running_out_of_time_counts_as_wrong_once() -> void:
	var round := WhatIfSession.start(5, 2)
	assert_false(round.tick(round.seconds - 1.0))
	assert_almost_eq(round.left, 1.0, 0.001)
	assert_true(round.tick(1.5), "this is the moment the time runs out")
	assert_false(round.tick(1.0), "reported once")
	assert_true(round.answered())
	assert_eq(int(round.answers[0].choice), WhatIfSession.TIMED_OUT)
	assert_false(round.answer(int(round.current().answer)), "too late to choose")
	assert_eq(round.score(), 0)
	round.next()
	round.next()
	assert_eq(round.index, 1, "next does nothing until the situation on screen is answered")
	round.answer(int(round.current().answer))
	round.next()
	assert_true(round.finished())
	assert_eq(round.score(), 1)
	assert_false(round.tick(1.0))
