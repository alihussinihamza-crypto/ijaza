class_name ChallengePages
extends RefCounted
## تحديات اليوم في القائمة: ما اختاره التاريخ من data/challenges.json، مكافأة كل تحدٍّ، وما أُنجز منها اليوم.
## زر «ابدأ» يطلب قيادة على خريطة التحدي كما تُطلب مهمات الأكاديمية.

const GOOD := Color("5fc27e")

var screen: LicenceScreen


func _init(owner_screen: LicenceScreen) -> void:
	screen = owner_screen


func page_home() -> void:
	var today := DailyChallenges.today()
	var economy := Economy.open()
	screen.set_title(screen.tr("CHALLENGES_TITLE"))
	var head := screen.row(12)
	screen.add(head)
	head.add_child(screen.wide(screen.text(screen.tr("CHALLENGES_NOTE"), UiTheme.SIZE_SMALL, UiTheme.TEXT_MUTED)))
	head.add_child(screen.number(today, UiTheme.SIZE_BODY, UiTheme.TEXT_MUTED))
	for challenge: Dictionary in DailyChallenges.for_date(today):
		var id := str(challenge.id)
		var done := economy.daily_done(id, today)
		var box := screen.card(UiTheme.PALM_GREEN.darkened(0.45) if done else UiTheme.ASPHALT)
		screen.add(box.get_parent())
		var line := screen.row()
		box.add_child(line)
		var words := VBoxContainer.new()
		words.add_theme_constant_override("separation", -4)
		line.add_child(screen.wide(words))
		var title := screen.row(12)
		words.add_child(title)
		title.add_child(screen.plain(ContentDB.localized(challenge.get("title", "")), UiTheme.SIZE_VALUE, UiTheme.LANE_WHITE, true))
		title.add_child(screen.plain(ContentDB.localized(ContentDB.get_doc(str(challenge.map)).get("name", "")), UiTheme.SIZE_SMALL, UiTheme.TEXT_MUTED))
		words.add_child(screen.text(ContentDB.localized(challenge.get("brief", "")), UiTheme.SIZE_SMALL, UiTheme.TEXT_MUTED))
		var prize := VBoxContainer.new()
		prize.add_theme_constant_override("separation", -8)
		prize.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		line.add_child(prize)
		var caption := screen.label("CHALLENGE_DONE_TODAY" if done else "REWARD_EARNED", UiTheme.SIZE_SMALL, GOOD if done else UiTheme.TEXT_MUTED)
		caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		prize.add_child(caption)
		var sum := screen.number(LawHud.format_iqd(int(challenge.get("reward_iqd", 0))), UiTheme.SIZE_VALUE, UiTheme.TAXI_YELLOW if not done else UiTheme.TEXT_MUTED)
		sum.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		prize.add_child(sum)
		var start := screen.button("CHALLENGE_AGAIN" if done else "CHALLENGE_START", Vector2(220, AcademyScreen.TOUCH), UiTheme.ASPHALT_LIGHT if done else UiTheme.PALM_GREEN)
		start.name = "Challenge_" + id
		start.pressed.connect(func() -> void: start_challenge(id))
		line.add_child(start)


## يبدأ التحدي: يُسجَّل طلبه ليقرأه مشهد القيادة، ثم تُفتح خريطته.
func start_challenge(challenge_id: String) -> void:
	var challenge := DailyChallenges.find(challenge_id)
	if challenge.is_empty():
		return
	screen.drive_requested.emit(str(challenge.map), {DrivingSession.MISSION_SETTING: challenge_id})
