extends "res://scripts/ui_base.gd"
## Read-only summary. Only journal entries and public announcements reach this view.
signal archive(history: bool)
signal delivery
signal guild
signal route
signal market
signal collection
signal operate
signal main
signal book(person: String)

var news := []
var requests := {}
var upcoming := ""
var stats: Label
var enter: Button
var home: Button

func _collect(s) -> void:
	var rows := []
	var seen := {}
	for id in s.journal.entries:
		var entry: Dictionary = s.journal.entries[id]
		if entry.need not in ["","없음"] and requests.size() < 3:
			requests[id] = entry.name + " · " + entry.need
		for line in entry.lines:
			if line.source not in ["소식","결과","진행 중","종료"]:
				continue
			var key := str([line.day,line.event,line.text])
			if seen.has(key):
				continue
			seen[key] = true
			var shared: bool = s.story.chains.has(line.event) and line.text.contains(entry.name)
			var prefix: String = "" if shared or line.source != "소식" else entry.name+" · "
			rows.append({"day":line.day,"text":prefix+line.text})
	for line in s.journal.announcements:
		if line.source=="치료":
			rows.append(line)
	for alert in s.world.alerts:
		if not rows.any(func(row): return row.text == alert):
			rows.append({"day":s.day,"text":alert})
	rows.reverse()
	rows.sort_custom(func(a,b): return a.day > b.day)
	for row in rows.slice(0,3):
		news.append("제%d일  %s" % [row.day,row.text])
	upcoming = preload("res://scripts/route_data.gd").upcoming(s)

func _card(parent: Control, title: String, height: int) -> VBoxContainer:
	var card := PanelContainer.new()
	card.custom_minimum_size.y = height
	card.add_theme_stylebox_override("panel",_style(PAPER,Color("#b49871"),10,14))
	parent.add_child(card)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation",6)
	card.add_child(col)
	if title != "":
		col.add_child(_label(title,22,GREEN))
	return col

func _line(col: VBoxContainer,text: String,color := INK) -> void:
	var line := _label(text,18,color)
	line.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	line.tooltip_text = text
	col.add_child(line)

func build(s,generation: int,visuals,honor := "초보 상인") -> void:
	_collect(s)
	var complete: bool = not s.defense.result.is_empty()
	if complete:
		upcoming = "마교 침공  ·  항전 종료"
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var root := VBoxContainer.new()
	add_child(root)
	root.set_anchors_and_offsets_preset(PRESET_FULL_RECT,PRESET_MODE_MINSIZE,24)
	root.add_theme_constant_override("separation",16)
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation",24)
	root.add_child(header)
	var title := _label("강호만물상",30)
	title.size_flags_horizontal = SIZE_EXPAND_FILL
	header.add_child(title)
	header.add_child(_label("제%d대 점주 · %s" % [generation,honor],22,GREEN))
	home = _button("메인 화면으로")
	home.pressed.connect(main.emit)
	var readiness := _button("항전 준비 현황",true)
	header.add_child(readiness)
	readiness.pressed.connect(func():
		var panel := preload("res://scripts/defense_detail.gd").new()
		add_child(panel)
		panel.build(s)
	)
	header.add_child(home)

	var body := HBoxContainer.new()
	body.size_flags_vertical = SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation",18)
	root.add_child(body)
	var left := _card(body,"",0)
	left.get_parent().size_flags_horizontal = SIZE_EXPAND_FILL
	left.get_parent().size_flags_stretch_ratio = 0.55
	left.add_theme_constant_override("separation",12)
	var date := "제%d일    ·    마교 침공까지 %d일" % [s.day,maxi(0,int(s.config.invasion_day)-s.day)]
	left.add_child(_label(date,24,GREEN))
	var image: TextureRect = visuals.background_layer()
	image.size_flags_vertical = SIZE_EXPAND_FILL
	left.add_child(image)
	stats = _label("보유 은자  %d냥          창고  %d / %d칸" % [s.silver,s.slots_used(),s.capacity()],22)
	left.add_child(stats)
	enter = _button("여정 종료" if complete else "만물상 운영하기",true)
	enter.disabled = complete
	enter.custom_minimum_size.y = 62
	enter.add_theme_font_size_override("font_size",25)
	enter.pressed.connect(operate.emit)
	left.add_child(enter)

	var right := VBoxContainer.new()
	right.size_flags_horizontal = SIZE_EXPAND_FILL
	right.size_flags_stretch_ratio = 0.45
	right.add_theme_constant_override("separation",12)
	body.add_child(right)
	var messages := _card(right,"오늘의 강호 소식",168)
	messages.get_parent().size_flags_vertical = SIZE_EXPAND_FILL
	if news.is_empty():
		_line(messages,"새로 전해진 소식이 없습니다.",MUTED)
	for text in news:
		_line(messages,text)
	var people := _card(right,"기억할 인연",218)
	if requests.is_empty():
		_line(people,"아직 남은 부탁이 없습니다.",MUTED)
	for id in requests:
		var link := _button(requests[id])
		link.alignment = HORIZONTAL_ALIGNMENT_LEFT
		link.clip_text = true
		link.tooltip_text = requests[id]
		link.add_theme_font_size_override("font_size",18)
		link.pressed.connect(book.emit.bind(id))
		people.add_child(link)
	_line(_card(right,"다음 주요 사건",100),upcoming)

	var footer := HBoxContainer.new()
	footer.add_theme_constant_override("separation",12)
	root.add_child(footer)
	for name_text in ["강호인연록","강호열전","역대 만물상","만물보감","시세첩","강호여정도","개방","천하표국"]:
		var button := _button(name_text)
		button.custom_minimum_size.y = 56
		button.size_flags_horizontal = SIZE_EXPAND_FILL
		if name_text == "강호인연록":
			button.pressed.connect(book.emit.bind(""))
		elif name_text == "천하표국":
			button.pressed.connect(delivery.emit)
		elif name_text == "개방":
			button.pressed.connect(guild.emit)
		elif name_text == "강호여정도":
			button.pressed.connect(route.emit)
		elif name_text == "시세첩":
			button.pressed.connect(market.emit)
		elif name_text == "만물보감":
			button.pressed.connect(collection.emit)
		else:
			button.pressed.connect(archive.emit.bind(name_text == "역대 만물상"))
		footer.add_child(button)
