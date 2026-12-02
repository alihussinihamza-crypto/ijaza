extends GutTest
## شهادة إتمام التدريب: مقفلة حتى يُجتاز الاختباران، تسأل عن الاسم، وتقول بوضوح إنها ليست وثيقة رسمية.

const MENU_SCENE := "res://scenes/ui/boot_screen.tscn"
const RECORD := "user://test_certificate_record.json"
const PROGRESS := "user://test_certificate_academy.json"

var _saved: Dictionary = {}
var _menu: Control
var _screen: LicenceScreen


func before_all() -> void:
	_saved = {"record": DriverRecord.save_path, "progress": AcademyProgress.save_path}
	DriverRecord.save_path = RECORD
	AcademyProgress.save_path = PROGRESS


func before_each() -> void:
	for path: String in [RECORD, PROGRESS]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	Localization.apply_locale("ar", false)


func after_all() -> void:
	before_each()
	DriverRecord.save_path = _saved.record
	AcademyProgress.save_path = _saved.progress


func _open() -> void:
	_menu = (load(MENU_SCENE) as PackedScene).instantiate()
	add_child_autofree(_menu)
	await get_tree().process_frame
	_screen = _menu._academy
	_screen.open_page(_screen.certificate.page_home)
	await get_tree().process_frame


func _pass_theory() -> void:
	AcademyProgress.load_saved().record_exam(18, 20, true)


func _pass_practical() -> void:
	var progress := AcademyProgress.load_saved()
	for stage: Dictionary in ContentDB.get_doc("exam").stages:
		var weight := 0.0
		for item: Dictionary in stage.items:
			weight += float(item.weight)
		progress.record_practical_stage({"stage": stage.id, "rows": [], "earned": weight * 0.9, "weight": weight, "violations": [], "failed": ""})


func _find(node_name: String) -> Node:
	return _screen.find_child(node_name, true, false)


func _all_text(node: Node) -> String:
	var words := ""
	if node is Label:
		words += tr((node as Label).text) + "\n"
	for child in node.get_children():
		words += _all_text(child)
	return words


func test_the_certificate_stays_locked_until_both_exams_are_passed() -> void:
	_pass_theory()
	await _open()
	assert_null(_find("CertificateName"), "no name is asked for yet")
	assert_null(_find("Certificate"))
	assert_string_contains(_all_text(_screen), tr("CERT_LOCKED"))
	_screen.certificate.issue_to("someone")
	assert_true(AcademyProgress.load_saved().certificate.is_empty(), "nothing is issued while it is locked")


func test_it_asks_for_a_name_then_shows_a_certificate_that_says_it_is_not_official() -> void:
	_pass_theory()
	_pass_practical()
	await _open()
	var field := _find("CertificateName") as LineEdit
	var issue := _find("CertificateIssue") as Button
	assert_not_null(field)
	assert_true(issue.disabled, "an empty name issues nothing")
	field.text = "  سائق متدرّب  "
	field.text_changed.emit(field.text)
	assert_false(issue.disabled)
	issue.pressed.emit()
	await get_tree().process_frame
	var saved := AcademyProgress.load_saved().certificate
	assert_eq(str(saved.name), "سائق متدرّب", "the name is trimmed and kept on the device")
	assert_eq(str(saved.date), Time.get_date_string_from_system())
	assert_not_null(_find("Certificate"))
	assert_eq((_find("CertificateHolder") as Label).text, "سائق متدرّب")
	assert_eq(tr((_find("CertificateNotice") as Label).text), tr("CERT_NOT_OFFICIAL"), "the line that it is not an official document")
	var words := _all_text(_screen)
	assert_string_contains(words, "18 / 20", "the theory score")
	assert_string_contains(words, "90%", "the practical score")
	assert_string_contains(words, str(saved.date))
	assert_null(_find("CertificateName"), "the form is gone")
	_menu.go_back()
	assert_false(_screen.visible, "one page: back closes it")


func test_the_name_can_be_changed_and_the_date_of_issue_stays() -> void:
	_pass_theory()
	_pass_practical()
	var progress := AcademyProgress.load_saved()
	progress.certificate = {"name": "الاسم الأول", "date": "2026-01-15"}
	progress.save()
	await _open()
	assert_eq((_find("CertificateHolder") as Label).text, "الاسم الأول", "an issued certificate opens directly")
	(_find("CertificateRename") as Button).pressed.emit()
	await get_tree().process_frame
	var field := _find("CertificateName") as LineEdit
	assert_eq(field.text, "الاسم الأول")
	field.text = "الاسم الثاني"
	field.text_submitted.emit(field.text)
	await get_tree().process_frame
	var saved := AcademyProgress.load_saved().certificate
	assert_eq(str(saved.name), "الاسم الثاني")
	assert_eq(str(saved.date), "2026-01-15")
	assert_eq((_find("CertificateHolder") as Label).text, "الاسم الثاني")


func test_the_final_stage_of_the_path_leads_to_the_certificate() -> void:
	_pass_theory()
	_pass_practical()
	await _open()
	var final: Dictionary = LicencePath.stages().back()
	_screen.open_path()
	_screen.push(_screen.path.page_stage.bind(final))
	await get_tree().process_frame
	assert_not_null(_find("PathTheory"))
	assert_not_null(_find("PathPractical"))
	(_find("PathCertificate") as Button).pressed.emit()
	await get_tree().process_frame
	assert_not_null(_find("CertificateName"))
