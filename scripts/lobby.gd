extends "res://scripts/ui_base.gd"
## Read-only summary. Only journal entries and public announcements reach this view.
signal archive(history: bool)
signal delivery
signal guild
signal route
signal market
signal notebook(day: int)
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

var headlines := []
var schedule := []
var right: VBoxContainer

func _collect(s) -> void:
	news.clear()
	headlines.clear()
	requests.clear()
	schedule.clear()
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
	for order in s.delivery.orders:
		if order.received:
			rows.append({"day":order.arrival,"text":"표행 완료 · %s에게 %s 전달"%[order.name,order.summary]})
	for event in s.world.major.records.values():
		if event.public and event.finished:
			var text: String = event.title+" · "+event.status
			if event.id=="tournament" and s.journal.entries.get("baek",{}).get("lines",[]).any(func(line): return line.get("event")=="tournament" and line.source=="소식"):
				continue
			if event.result!="" and event.id!="tournament":
				text += " · "+event.result
			rows.append({"day":event.finished,"text":text})
	var route_data := preload("res://scripts/route_data.gd").new()
	route_data.build(s)
	var forecasts := {}
	for record in s.guild.records:
		if record.kind=="market" and record.last>s.day:
			var first := maxi(record.first,s.day+1)
			forecasts.get_or_add(first,[]).append("제%d~%d일   개방   ·   %s"%[first,record.last,record.title])
	for day in range(s.day,route_data.duration+1):
		schedule.append_array(forecasts.get(day,[]))
		for row in route_data.days.get(day,[]):
			if row.get("phase","") in ["취소","취소됨","완료","변경"] or row.get("first",-1)!=day:
				continue
			if row.origin=="천하표국" and row.title!="수령 예정":
				continue
			if day==s.day and row.origin=="개방" and not row.has("phase"):
				continue
			if row.origin=="점주수첩" and (day==s.day or row.get("phase","").ends_with("완료")):
				continue
			var text: String = "제%d일   %s   ·   %s"%[day,row.origin,row.title]
			if row.origin=="천하표국":
				text += " · "+row.text
			schedule.append(text)
	for e in s.specials.records:
		if e.cancelled:
			rows.append({"day":e.cancelled,"text":e.title+" 취소 · "+e.reason})
		elif e.executed:
			rows.append({"day":e.day,"text":e.title+" · "+e.result})
	rows.reverse()
	rows.sort_custom(func(a,b): return a.day > b.day)
	for row in rows:
		headlines.append("제%d일  %s" % [row.day,row.text])
	news = headlines.slice(0,3)
	upcoming = route_data.next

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

func _details(title: String,items: Array) -> void:
	var page := PanelContainer.new()
	add_child(page)
	page.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	page.add_theme_stylebox_override("panel",_style(PAPER,WOOD,0,32))
	var col := VBoxContainer.new()
	page.add_child(col)
	var back := _button("돌아가기")
	back.pressed.connect(page.queue_free)
	col.add_child(back)
	col.add_child(_label(title,26,GREEN))
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	col.add_child(scroll)
	var lines := VBoxContainer.new()
	scroll.add_child(lines)
	lines.size_flags_horizontal = SIZE_EXPAND_FILL
	for text in items:
		var label := _label(text)
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		lines.add_child(label)
		lines.add_child(HSeparator.new())
	if items.is_empty():
		_line(lines,"표시할 내용이 없습니다.",MUTED)

func _summary(title: String,items: Array,empty: String,caption := "전체 보기",action := Callable()) -> VBoxContainer:
	var panel := _card(right,"",0)
	panel.get_parent().size_flags_vertical = SIZE_EXPAND_FILL
	var bar := HBoxContainer.new()
	panel.add_child(bar)
	var heading := _label(title,21,GREEN)
	heading.size_flags_horizontal = SIZE_EXPAND_FILL
	bar.add_child(heading)
	var more := _button(caption)
	more.custom_minimum_size.y = 40
	more.add_theme_font_size_override("font_size",17)
	more.pressed.connect(action if action.is_valid() else _details.bind(title,items))
	bar.add_child(more)
	if items.is_empty():
		_line(panel,empty,MUTED)
	for text in items.slice(0,2):
		_line(panel,text)
	return panel

func refresh(s) -> void:
	_collect(s)
	stats.text = "보유 은자  %d냥      창고  %d / %d칸"%[s.silver,s.slots_used(),s.capacity()]
	for child in right.get_children():
		right.remove_child(child)
		child.queue_free()
	_summary("오늘의 강호 소식",headlines,"새로 전해진 소식이 없습니다.")
	_summary("다가오는 일정",schedule,"공개된 일정이 없습니다.")
	var plans: Array = s.notebook.on_day(s.day)
	var count := plans.filter(func(p): return p.done).size()
	var lines := plans.map(func(p): return ("완료   " if p.done else "계획   ")+s.notebook.describe(s,p))
	_summary("점주수첩   ·   %d / %d 완료"%[count,plans.size()],lines,"오늘 기록한 계획이 없습니다.","점주수첩 열기",notebook.emit.bind(s.day))

func _menu(root: Control,title: String,actions: Dictionary) -> void:
	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation",10)
	root.add_child(bar)
	var label := _label(title,19,WOOD)
	label.custom_minimum_size.x = 115
	bar.add_child(label)
	for caption in actions:
		var button := _button(caption)
		button.custom_minimum_size.y = 49
		button.size_flags_horizontal = SIZE_EXPAND_FILL
		button.pressed.connect(actions[caption])
		bar.add_child(button)

func build(s,generation: int,visuals,honor := "초보 상인") -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var root := VBoxContainer.new()
	add_child(root)
	root.set_anchors_and_offsets_preset(PRESET_FULL_RECT,PRESET_MODE_MINSIZE,22)
	root.add_theme_constant_override("separation",12)
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation",22)
	root.add_child(header)
	header.add_child(_label("강호만물상",30,WOOD))
	var date := _label("제%d일    ·    마교 침공까지 %d일"%[s.day,maxi(0,int(s.config.invasion_day)-s.day)],21,GREEN)
	date.size_flags_horizontal = SIZE_EXPAND_FILL
	header.add_child(date)
	stats = _label("",21)
	header.add_child(stats)
	home = _button("메인 화면으로")
	home.pressed.connect(main.emit)
	header.add_child(home)

	var body := HBoxContainer.new()
	body.size_flags_vertical = SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation",16)
	root.add_child(body)
	var left := _card(body,"",0)
	left.get_parent().size_flags_horizontal = SIZE_EXPAND_FILL
	left.get_parent().size_flags_stretch_ratio = 1.12
	left.add_theme_constant_override("separation",10)
	var owner := HBoxContainer.new()
	left.add_child(owner)
	var title := _label("제%d대 점주 · %s"%[generation,honor],21,GREEN)
	title.size_flags_horizontal = SIZE_EXPAND_FILL
	owner.add_child(title)
	var image: TextureRect = visuals.background_layer()
	image.size_flags_vertical = SIZE_EXPAND_FILL
	left.add_child(image)
	var phase := "영업 전"
	var caption := "영업 준비"
	if not s.defense.result.is_empty():
		phase = "항전 종료"
		caption = "여정 종료"
	elif s.invasion_reached():
		phase = "침공 당일"
		caption = "항전 준비"
	elif s.opened:
		phase = "오늘 영업 마감" if s.current.is_empty() else "%s 응대 중"%s.profiles[s.current.id].name
		caption = "마감 확인" if s.current.is_empty() else "영업 재개"
	owner.add_child(_label(phase,20,WOOD))
	enter = _button(caption,true)
	enter.disabled = not s.defense.result.is_empty()
	enter.custom_minimum_size.y = 58
	enter.add_theme_font_size_override("font_size",24)
	enter.pressed.connect(operate.emit)
	left.add_child(enter)
	right = VBoxContainer.new()
	right.size_flags_horizontal = SIZE_EXPAND_FILL
	right.add_theme_constant_override("separation",10)
	body.add_child(right)
	refresh(s)
	var links := HBoxContainer.new()
	left.add_child(links)
	if requests.is_empty():
		links.add_child(_label("기억할 인연   ·   아직 남은 부탁이 없습니다.",18,MUTED))
	for id in requests:
		var link := _button(requests[id])
		link.size_flags_horizontal = SIZE_EXPAND_FILL
		link.clip_text = true
		link.tooltip_text = requests[id]
		link.add_theme_font_size_override("font_size",16)
		link.pressed.connect(book.emit.bind(id))
		links.add_child(link)
	var readiness := func():
		var panel := preload("res://scripts/defense_detail.gd").new()
		add_child(panel)
		panel.build(s)
	_menu(root,"현재 여정",{"시세첩":market.emit,"천하표국":delivery.emit,"개방":guild.emit,"강호여정도":route.emit,"강호인연록":book.emit.bind(""),"항전 준비 현황":readiness})
	_menu(root,"기록과 수집",{"강호열전":archive.emit.bind(false),"역대 만물상":archive.emit.bind(true),"만물보감":collection.emit})
