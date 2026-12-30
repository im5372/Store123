extends "res://scripts/ui_base.gd"

signal closed
const Book = preload("res://scripts/chronicle.gd")
var shop
var archive := {}
var reached := 0
var day := 1
var dates := []
var body := _label("",22)
var heading := _label("",25,GREEN)
var scroll := ScrollContainer.new()
var dates_scroll := ScrollContainer.new()
var previous := _button("이전 장")
var following := _button("다음 장")
var number := _label("")

func build(s,d: int) -> void:
	shop = s
	reached = s.day
	layout(d,s.config.invasion_day,"오늘   제%d일"%s.day)

func past(report: Dictionary) -> void:
	archive = report.chapters
	reached = report.day
	layout(reached,reached,"지난 여정")

func layout(d: int,duration: int,caption: String) -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var col := VBoxContainer.new()
	add_child(col)
	col.set_anchors_and_offsets_preset(PRESET_FULL_RECT,PRESET_MODE_MINSIZE,24)
	col.add_theme_constant_override("separation",14)
	var bar := HBoxContainer.new()
	col.add_child(bar)
	var back := _button("돌아가기")
	back.pressed.connect(func():
		closed.emit()
		queue_free())
	bar.add_child(back)
	var title := _label("강호록   江湖錄",30,WOOD)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.size_flags_horizontal = SIZE_EXPAND_FILL
	bar.add_child(title)
	bar.add_child(_label(caption,21,GREEN))
	var middle := HBoxContainer.new()
	middle.size_flags_vertical = SIZE_EXPAND_FILL
	middle.add_theme_constant_override("separation",20)
	col.add_child(middle)
	middle.add_child(dates_scroll)
	dates_scroll.custom_minimum_size.x = 193
	var list := VBoxContainer.new()
	dates_scroll.add_child(list)
	for i in range(1,duration+1):
		var button := _button("")
		button.custom_minimum_size.x = 166
		button.disabled = i>reached
		button.pressed.connect(select.bind(i))
		list.add_child(button)
		dates.append(button)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel",_style(PAPER,Color("#b49871"),12,26))
	panel.size_flags_horizontal = SIZE_EXPAND_FILL
	middle.add_child(panel)
	var story := VBoxContainer.new()
	panel.add_child(story)
	story.add_child(heading)
	story.add_child(HSeparator.new())
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = SIZE_EXPAND_FILL
	story.add_child(scroll)
	body.size_flags_horizontal = SIZE_EXPAND_FILL
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_theme_constant_override("line_spacing",6)
	scroll.add_child(body)
	var foot := HBoxContainer.new()
	col.add_child(foot)
	foot.add_child(previous)
	previous.pressed.connect(func(): select(day-1))
	number.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	number.size_flags_horizontal = SIZE_EXPAND_FILL
	foot.add_child(number)
	foot.add_child(following)
	following.pressed.connect(func(): select(day+1))
	select(d)

func select(d: int) -> void:
	if d<1 or d>reached:
		return
	day = d
	var entries: Array = Book.page(shop,d) if shop else archive.get(d,[])
	if shop and not entries.is_empty():
		shop.journal.read_pages[d] = hash(entries)
	for i in dates.size():
		var caption := "제%d일"%(i+1)
		if shop and Book.unread(shop,i+1):
			caption += "   • 새 글"
		_style_button(dates[i],caption,i+1==d)
	dates_scroll.ensure_control_visible.call_deferred(dates[d-1])
	previous.disabled = d==1
	following.disabled = d==reached
	number.text = "%d   /   %d 장"%[d,reached]
	heading.text = "제%d일    ·    %s"%[day,"마친 이야기" if not shop or d<reached or shop.journal.chapters.has(d) else "오늘의 이야기"]
	var paragraphs := []
	var actor := ""
	for row in entries:
		if row.actor!="" and actor==row.actor and row.type in ["talk","sale","gift","swap","choice"]:
			paragraphs[-1]+=" "+row.text
		else:
			paragraphs.append(row.text)
		actor = row.actor
	body.text = "\n\n".join(paragraphs) if not paragraphs.is_empty() else "아직 적어 둔 이야기가 없다."
	scroll.scroll_vertical = 0
