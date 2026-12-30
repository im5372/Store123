extends "res://scripts/ui_base.gd"
## Read-only viewer shared by the finale, collection and completed journeys.
signal closed
const Discovery = preload("res://scripts/discovery.gd")
var ui
var profile := {}
var endings := {}
var profiles := {}
var groups := {"":[]}
var pages: Array[Callable] = []
var page: VBoxContainer
var action: Button
var home: Button

func setup(shop) -> void:
	ui = shop
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	profile = shop.journey._profile() if shop.journey else {}
	profile.merge({"history":[],"chronicles":{}})
	endings = shop.state.defense.endings.duplicate()
	profiles = shop.state.profiles.duplicate()
	if endings.has("herb_open") or profile.history.any(func(row):return row.get("report",{}).get("roster",{}).has("soyeon")) or profile.get("item_discoveries",{}).values().any(func(d):return d.owner=="soyeon"):
		var extension := preload("res://scripts/herbalist.gd").new()
		profiles.soyeon = extension.data.profile
		endings.merge(extension.endings())
	if not profiles.has("hayeon") and (profile.history.any(func(row):return row.get("report",{}).get("roster",{}).has("hayeon")) or profile.get("item_discoveries",{}).values().any(func(d):return d.owner=="hayeon")):
		var blade := preload("res://scripts/swordsman.gd").new()
		profiles.hayeon = blade.data.profile
		endings.merge(blade.endings())
	for id in endings:
		if id in ["herb_open","blade_open"]:
			continue
		groups.get_or_add(endings[id].owner,[]).append(id)

func open(draw_page: Callable) -> void:
	pages.append(draw_page)
	draw_page.call()

func back() -> void:
	pages.pop_back()
	if pages.is_empty():
		closed.emit()
		queue_free()
	else:
		pages.back().call()

func _box(parent: Control, horizontal := false, weight := 1.0) -> BoxContainer:
	var box := (HBoxContainer.new() if horizontal else VBoxContainer.new()) as BoxContainer
	box.add_theme_constant_override("separation",12)
	box.size_flags_horizontal = SIZE_EXPAND_FILL
	box.size_flags_stretch_ratio = weight if weight > 0 else 1.0
	if weight > 0:
		box.size_flags_vertical = SIZE_EXPAND_FILL
	parent.add_child(box)
	return box

func _line(parent: Control, caption: String, font := 20, color := INK) -> Label:
	var label := _label(caption,font,color)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.size_flags_horizontal = SIZE_EXPAND_FILL
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	parent.add_child(label)
	return label

func _link(parent: Control, caption: String, callback: Callable, primary := false) -> Button:
	var button := _button(caption,primary)
	button.pressed.connect(callback)
	parent.add_child(button)
	return button

func _begin(title: String) -> void:
	if page:
		remove_child(page)
		page.queue_free()
	page = VBoxContainer.new()
	add_child(page)
	page.set_anchors_and_offsets_preset(PRESET_FULL_RECT,PRESET_MODE_MINSIZE,24)
	page.add_theme_constant_override("separation",12)
	var header := _box(page,true,0)
	if not pages.is_empty():
		_link(header,"돌아가기",back)
	_line(header,title,30,GREEN)
	if not pages.is_empty():
		var spacer := Control.new()
		spacer.custom_minimum_size.x = header.get_child(0).get_combined_minimum_size().x
		header.add_child(spacer)

func _card(parent: Control, locked := false) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel",_style(WOOD if locked else PAPER,Color("#ae9067"),10,10))
	panel.size_flags_horizontal = SIZE_EXPAND_FILL
	panel.size_flags_vertical = SIZE_EXPAND_FILL
	parent.add_child(panel)
	return panel

func _art(parent: Control,id: String, zoom := true) -> TextureRect:
	var spec: Dictionary = endings[id]
	var texture: Texture2D
	if spec.image!="" and ResourceLoader.exists(spec.image,"Texture2D"):
		texture = load(spec.image)
	if not texture:
		if spec.owner != "":
			texture = ui.visuals.character(spec.owner,"portrait")
		if not texture:
			var fallback: TextureRect = ui.visuals.background_layer()
			texture = fallback.texture
			fallback.free()
	var picture: TextureRect = ui.visuals._layer(texture)
	picture.size_flags_horizontal = SIZE_EXPAND_FILL
	picture.size_flags_vertical = SIZE_EXPAND_FILL
	parent.add_child(picture)
	if zoom and texture:
		var hit := Button.new()
		hit.flat = true
		hit.mouse_default_cursor_shape = CURSOR_POINTING_HAND
		hit.tooltip_text = "크게 보기"
		picture.add_child(hit)
		hit.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
		hit.pressed.connect(_zoom.bind(id))
	return picture

func _zoom(id: String) -> void:
	var shade := ColorRect.new()
	shade.color = Color("#17120e")
	add_child(shade)
	shade.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_art(shade,id,false).set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var dismiss := Button.new()
	dismiss.flat = true
	shade.add_child(dismiss)
	dismiss.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	dismiss.pressed.connect(shade.queue_free)
	dismiss.grab_focus()

func _progress(ids: Array) -> String:
	ids = ids.filter(func(id):return id not in ["herb_open","blade_open"])
	var n := ids.filter(func(id): return profile.chronicles.has(id)).size()
	return "%d / %d" % [n,ids.size()]

func gallery() -> void:
	_begin("강호열전     ·     " + _progress(endings.keys()))
	var row := _box(page,true)
	var personal := endings.keys().filter(func(id): return endings[id].owner != "")
	for overall in [true,false]:
		var col := _box(_card(row))
		col.alignment = BoxContainer.ALIGNMENT_CENTER
		var ids: Array = groups[""] if overall else personal
		if overall:
			col.add_child(ui.visuals.background_layer())
			col.get_child(0).size_flags_vertical = SIZE_EXPAND_FILL
		else:
			var portraits := _box(col,true)
			for owner in groups:
				if owner != "" and _known(owner):
					var portrait: TextureRect = ui.visuals._layer(ui.visuals.character(owner,"portrait"))
					portrait.size_flags_horizontal = SIZE_EXPAND_FILL
					portraits.add_child(portrait)
		_line(col,_progress(ids),32,GREEN)
		var button := _link(col,"강호의 결말" if overall else "인물 열전",open.bind(overall_grid if overall else actors),overall)
		button.custom_minimum_size.y = 96
		button.add_theme_font_size_override("font_size",30)

func _tile(parent: Control,id: String,callback: Callable,compact := false) -> void:
	var locked: bool = not profile.chronicles.has(id)
	var box := _box(_card(parent,locked),compact)
	if locked:
		box.alignment = BoxContainer.ALIGNMENT_CENTER
		var lock := Control.new()
		lock.custom_minimum_size = Vector2(50,50)
		lock.size_flags_horizontal = SIZE_SHRINK_CENTER
		lock.size_flags_vertical = SIZE_SHRINK_CENTER
		box.add_child(lock)
		lock.draw.connect(func():
			lock.draw_arc(Vector2(25,22),11,PI,TAU,20,PAPER,4)
			lock.draw_rect(Rect2(9,22,32,22),PAPER)
			lock.draw_circle(Vector2(25,32),3,WOOD))
		_line(box,"???",24,PAPER)
		return
	var thumb := _art(box,id,false)
	thumb.mouse_filter = MOUSE_FILTER_STOP
	thumb.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	thumb.gui_input.connect(_tap.bind(callback))
	var button := _link(box,endings[id].title,callback,true)
	if compact:
		button.custom_minimum_size.x = 196
		button.size_flags_vertical = SIZE_SHRINK_CENTER
		button.add_theme_font_size_override("font_size",18)

func _tap(event: InputEvent, callback: Callable) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		callback.call()

func overall_grid() -> void:
	_begin("강호의 결말     ·     "+_progress(groups[""]))
	var grid := _box(page)
	var row: HBoxContainer
	var i := 0
	for id in groups[""]:
		if i % 3 == 0:
			row = _box(grid,true)
		_tile(row,id,open.bind(detail.bind(id)))
		i += 1

func _known(owner: String) -> bool:
	if ui.state.journal.entries.has(owner) or profile.history.any(func(row):return row.get("visits",{}).get(owner,[]).size()>0):
		return true
	if groups[owner].any(func(id): return profile.chronicles.has(id)):
		return true
	return profile.get("item_discoveries",{}).values().any(func(d):return d.owner==owner)

func actors() -> void:
	_begin("인물 열전")
	var grid := GridContainer.new()
	grid.columns = mini(5,groups.size()-1)
	grid.size_flags_vertical = SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation",12)
	grid.add_theme_constant_override("v_separation",12)
	page.add_child(grid)
	for owner in groups:
		if owner == "":
			continue
		var actor: Dictionary = profiles[owner]
		var col := _box(_card(grid))
		if not _known(owner):
			col.alignment = BoxContainer.ALIGNMENT_CENTER
			_line(col,"아직 만나지 못한 인물",20,MUTED)
			continue
		var portrait: TextureRect = ui.visuals._layer(ui.visuals.character(owner,"portrait"))
		portrait.size_flags_vertical = SIZE_EXPAND_FILL
		col.add_child(portrait)
		var ids: Array = groups[owner]
		_line(col,actor.role+"    "+_progress(ids))
		var bar := ProgressBar.new()
		bar.max_value = ids.size()
		bar.value = ids.filter(func(id): return profile.chronicles.has(id)).size()
		bar.show_percentage = false
		bar.custom_minimum_size.y = 14
		bar.add_theme_stylebox_override("fill",_style(GREEN,GREEN,5,0))
		col.add_child(bar)
		_link(col,actor.name,open.bind(person.bind(owner)),true)

func discoveries(owner: String,local := false) -> void:
	if not pages.is_empty():
		pages[-1] = discoveries.bind(owner,local)
	_begin("발견 기록   ·   "+profiles[owner].name)
	var row := _box(page,true)
	var actors_list := _box(row,false,2)
	for id in profiles:
		if ui.state.journal.entries.has(id) or (not local and groups.has(id) and _known(id)):
			_link(actors_list,profiles[id].name,discoveries.bind(id,local),id==owner)
	var right := _box(row,false,7)
	if not local:
		var tabs := _box(right,true,0)
		_link(tabs,"인물 결말",person.bind(owner))
		_link(tabs,"발견 기록",discoveries.bind(owner),true)
	_line(right,"처음 확인한 당시의 기록입니다. 현재 소지품은 강호인연록에서 확인하세요.",17,MUTED)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	right.add_child(scroll)
	var col := _box(scroll,false,0)
	if ui.state.journal.entries.has(owner):
		for line in ui.state.journal.entries[owner].lines:
			if line.source=="이야기":
				_line(col,"제%d일 · %s"%[line.day,line.text],18)
	if owner=="soyeon":
		for past in profile.history:
			for line in past.report.get("journal",{}).get(owner,{}).get("lines",[]):
				if line.source=="이야기":
					_line(col,"제%d대 · 제%d일 · %s"%[past.generation,line.day,line.text],18)
	var grouped := {}
	for d in profile.get("item_discoveries",{}).values():
		if d.owner==owner:
			grouped.get_or_add(d.item,[]).append(d)
	if grouped.is_empty():
		_line(col,"아직 기록된 활용 사례 없음",20,MUTED)
	for item in grouped:
		var examples: Array = grouped[item]
		var panel := _card(col)
		panel.size_flags_vertical = SIZE_SHRINK_BEGIN
		var box := _box(panel,false,0)
		_line(box,examples.front().name,23,GREEN)
		for d in examples:
			var line := _box(box,true,0)
			var details := _box(line,false,0)
			var when := "이번 여정에서 첫 발견" if d.run==ui.state.run_id else "이전 여정의 발견"
			_line(details,"%s  ·  제%d대 점주 제%d일  ·  %d회"%[when,d.generation,d.day,d.count],17,MUTED)
			_line(details,d.activity+"   ·   "+d.text,19)
			_link(line,"당시 기록",open.bind(example.bind(d)))

func example(d: Dictionary) -> void:
	_begin("최초 발견   ·   "+d.name)
	var box := _box(_card(page))
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	_line(box,"제%d대 점주   ·   제%d일   ·   %s"%[d.generation,d.day,profiles[d.owner].name],26,GREEN)
	_line(box,"%s   ·   상태 %s%s"%[d.rank,d.status," (제%d일 확인)"%d.checked if d.checked else ""])
	if d.delivered!=null and Discovery.ACTIONS.has(d.method):
		_line(box,"제%d일   ·   %s"%[d.delivered,Discovery.ACTIONS[d.method]])
	_line(box,"제%d일 활용   ·   %s"%[d.used,d.activity])
	_line(box,d.text,23,GREEN)

func person(owner: String,selected := "") -> void:
	if not pages.is_empty():
		pages[-1] = person.bind(owner,selected)
	_begin(profiles[owner].name+"     ·     "+_progress(groups[owner]))
	var row := _box(page,true)
	var list := _box(row,false,3)
	for id in groups[owner]:
		_tile(list,id,person.bind(owner,id),true)
		if selected == "" and profile.chronicles.has(id):
			selected = id
	var panel := _box(row,false,7)
	var tabs := _box(panel,true,0)
	_link(tabs,"인물 결말",person.bind(owner),true)
	var available := _known(owner)
	_link(tabs,"발견 기록",discoveries.bind(owner)).disabled = not available
	if selected == "":
		panel.alignment = BoxContainer.ALIGNMENT_CENTER
		_line(panel,"아직 발견한 결말이 없습니다.",22,MUTED)
	else:
		_line(panel,endings[selected].title,26,GREEN)
		_detail(panel,selected)

func detail(id: String) -> void:
	_begin(endings[id].title)
	_detail(page,id)

func _detail(parent: Control,id: String) -> void:
	_art(parent,id)
	_line(parent,endings[id].text)
	var discovery: Dictionary = profile.chronicles[id]
	_line(parent,"최초 발견   제%d대 점주      ·      발견 %d회" % [discovery.generation,discovery.count],19,MUTED)
	for row in profile.history:
		if row.run_id == discovery.first_run:
			_link(parent,"해당 여정 기록 보기",open.bind(record.bind(row)),true)
			break

func _summary(r: Dictionary) -> String:
	return "%s     ·     의료 지원  %s     ·     물자 지원  %s     ·     주민 피해  %s" % [
		"승리" if r.won else "패배",r.medical_status,r.supply_status,r.civilians]

func _status(p: Dictionary) -> String:
	return "%s   ·   %s   ·   %s   ·   %s" % [p.name,p.rank,"참여" if p.participates else "불참",p.status]

func _scroll() -> VBoxContainer:
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = SIZE_EXPAND_FILL
	page.add_child(scroll)
	return _box(scroll,false,0)

func history() -> void:
	_begin("역대 만물상")
	var rows: Array = profile.history.duplicate()
	rows.reverse()
	var wins := rows.filter(func(row): return row.report.won).size()
	_line(page,"완료한 여정  %d회         항전 승리  %d회         발견한 결말  %s" % [rows.size(),wins,_progress(endings.keys())],22)
	if rows.is_empty():
		_line(page,"아직 기록된 여정이 없습니다.",22,MUTED)
	var list := _scroll()
	for row in rows:
		var r: Dictionary = row.report
		var strip := _box(_card(list),true)
		_art(strip,r.ending,false).custom_minimum_size = Vector2(224,126)
		var info := _box(strip,false,4)
		info.alignment = BoxContainer.ALIGNMENT_CENTER
		_line(info,"제%d대 만물상     ·     %s" % [row.generation,endings[r.ending].title],24,GREEN)
		_line(info,_summary(r),18)
		_link(strip,"상세 기록 보기",open.bind(record.bind(row)),true).size_flags_vertical = SIZE_SHRINK_CENTER

func record(row: Dictionary) -> void:
	var r: Dictionary = row.report
	_begin("제%d대 만물상" % row.generation)
	var body := _box(page,true)
	var left := _box(_card(body))
	_line(left,endings[r.ending].title,26,GREEN)
	_art(left,r.ending)
	_line(left,"최종 은자  %s냥     ·     창고  %s칸" % [row.silver,row.capacity],22)
	_line(left,_summary(r),18)
	var right := _box(_card(body))
	_line(right,"함께했던 인물",24,GREEN)
	for id in r.roster:
		var p: Dictionary = r.roster[id]
		var strip := _box(right,true)
		strip.add_child(ui.visuals.thumbnail(id,60 if r.roster.size()>4 else (74 if r.roster.size()>3 else 108)))
		var col := _box(strip)
		col.alignment = BoxContainer.ALIGNMENT_CENTER
		_line(col,_status(p),19)
		_link(col,endings[p.ending].title,open.bind(revisit.bind(p)))
	var links := HBoxContainer.new()
	right.add_child(links)
	_link(links,"지난 여정 되돌아보기",open.bind(review.bind(r)),true)
	_link(links,"항전 결과 상세",battle_details.bind(r))

func battle_details(report: Dictionary) -> void:
	var panel := preload("res://scripts/defense_detail.gd").new()
	add_child(panel)
	panel.build(null,report)

func revisit(p: Dictionary) -> void:
	_begin(endings[p.ending].title)
	_line(page,_status(p))
	if p.has("story_note"):
		_line(page,p.story_note,18,GREEN)
	_art(page,p.ending)
	_line(page,endings[p.ending].text)

# Replay only confirmed journal entries and public announcements. Preserve
# individual transactions even when their captions and dates are identical.
func timeline(r: Dictionary) -> Array:
	var days := {}
	var seen := {}
	for e in r.get("special_schedules",[]):
		if e.executed:
			days.get_or_add(e.day,[]).append({"order":-3,"text":"특별 일정 · "+e.title+" · "+e.result})
	for event in r.get("major_events",{}).values():
		if event.actual>0 and event.public:
			var summary := "주요 사건 · %s"%event.title
			days.get_or_add(event.actual,[]).append({"order":-2,"text":summary})
			if event.finished and event.result!="":
				days.get_or_add(event.finished,[]).append({"order":99998,"text":event.title+" · "+event.result})
	for event in r.world.values():
		if event.category == "경제":
			for change in event.history:
				if change.has("status"):
					days.get_or_add(change.day,[]).append({"order":-1,"text":change.text})
					seen[[change.day,event.id,change.text]] = true
	for entry in r.journal.values():
		for line in entry.lines:
			if line.source not in ["이야기","판매","선물","교환","소식","수입","진행 중","결과","종료","취소"] and line.text != "첫 만남":
				continue
			var key := [line.day,line.event,line.text]
			var shared: bool = line.event != "" and line.source not in ["이야기","판매","선물","교환","수입"]
			if shared and seen.has(key):
				continue
			if shared:
				seen[key] = true
			var title: String = line.text
			if not title.contains(entry.name):
				title = entry.name+"   ·   "+title
			if line.source in ["판매","교환","선물"]:
				title = line.source+"   ·   "+title
			days.get_or_add(line.day,[]).append({"order":line.get("sequence",0),"text":title})
	# Trades occurring between two public entries share a sequence number.
	# Use the ledger index as the tie breaker, including repeat sales.
	for line in r.get("health",[]):
		days.get_or_add(line.day,[]).append({"order":0,"text":line.text})
	for order in r.get("deliveries",[]):
		for step in order.steps:
			var text := "천하표국 · %s · %s · %s"%[order.name,order.summary,step.text]
			days.get_or_add(step.day,[]).append({"order":-0.5 if step.day>order.start else 99999,"text":text})
	for person in r.roster.values():
		for i in person.get("item_effects",[]).size():
			var effect: Dictionary = person.item_effects[i]
			if not effect.has("public_use"):
				continue
			var info: Dictionary = effect.public_use
			var token := [effect.finished,info.id,effect.key]
			if effect.phase=="instant":
				token.append(i)
			if seen.has(token):
				continue
			seen[token] = true
			var caption := "%s · %s · %s · %s"%[person.name,info.name,info.activity,info.text]
			if effect.day!=effect.finished:
				caption += " (제%d일 사용)"%effect.day
			days.get_or_add(effect.finished,[]).append({"order":info.get("sequence",99996)+0.1,"text":caption})
	var trades: Array = r.get("supplier_trades",[])
	for i in trades.size():
		var trade: Dictionary = trades[i]
		var side := "매입" if trade.action=="buy" else "판매"
		var caption := "공급상인 %s   ·   %s ×%d   ·   단가 %d은자   ·   합계 %d은자   ·   잔액 %d은자" % [
			side,trade.name,trade.quantity,trade.unit,trade.total,trade.balance]
		var order: float = trade.sequence-1+(i+1.0)/(trades.size()+1)
		days.get_or_add(trade.day,[]).append({"order":order,"text":caption})
	var last := []
	last.append("최종 항전   ·   "+endings[r.ending].title+"   ·   "+_summary(r))
	for p in r.roster.values():
		last.append(p.name+"   ·   "+endings[p.ending].title)
	var lines := []
	for day in range(1,r.day+1):
		var events: Array = days.get(day,[])
		events.sort_custom(func(a,b): return a.order < b.order)
		for event in events:
			lines.append("제%d일     —     %s" % [day,event.text])
	for caption in last:
		lines.append("제%d일     —     %s" % [r.day,caption])
	return lines

func review(r: Dictionary) -> void:
	_begin("지난 여정 되돌아보기")
	if r.has("chapters"):
		_link(page,"강호록 열기",_read_chapters.bind(r),true)
	var list := _scroll()
	for caption in timeline(r):
		var label := _line(_card(list),caption)
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT

func _read_chapters(report: Dictionary) -> void:
	var reader := preload("res://scripts/chronicle_view.gd").new()
	add_child(reader)
	page.hide()
	reader.closed.connect(page.show)
	reader.past(report)

func finale(index := -1) -> void:
	var r: Dictionary = ui.state.defense.result
	var people: Array = r.roster.values()
	if index == people.size():
		if ui.journey and not ui.journey.discoveries.is_empty():
			_begin("새로운 열전 발견")
			var grid := GridContainer.new()
			grid.columns = 2 if ui.journey.discoveries.size()==4 else mini(3,ui.journey.discoveries.size())
			grid.size_flags_vertical = SIZE_EXPAND_FILL
			page.add_child(grid)
			for key in ui.journey.discoveries:
				var card := _box(_card(grid))
				_art(card,key)
				_line(card,endings[key].title,22,GREEN)
			action = _link(page,"다음" if not ui.journey.unlocks.is_empty() else "여정 마치기",rewards,true)
		else:
			rewards()
		return
	var id: String = r.ending if index < 0 else people[index].ending
	_begin(endings[id].title)
	if index >= 0:
		_line(page,_status(people[index]))
		if people[index].has("story_note"):
			_line(page,people[index].story_note,18,GREEN)
	_art(page,id)
	_line(page,endings[id].text,22)
	if index < 0:
		_line(page,_summary(r),19,GREEN)
	if ui.finale.save_failed:
		_line(page,"저장에 실패했습니다. 저장 공간을 확인해 주세요.",18)
	var bar := _box(page,true,0)
	bar.alignment = BoxContainer.ALIGNMENT_CENTER
	if index >= 0:
		_link(bar,"전체 결말" if index == 0 else "이전 인물",finale.bind(index-1))
	else:
		_link(bar,"항전 결과 상세",battle_details.bind(r))
	var caption := "다음 인물" if index+1 < people.size() else "다음"
	action = _link(bar,"인물별 결말 보기" if index < 0 else caption,finale.bind(index+1),true)
	action.custom_minimum_size.x = 220

func rewards() -> void:
	if not ui.journey or ui.journey.unlocks.is_empty():
		finish()
		return
	_begin("만물보감    ·    새롭게 해금한 유산")
	var list := _scroll()
	for caption in ui.journey.unlocks:
		_line(_card(list),caption,22,GREEN)
	action = _link(page,"여정 마치기",finish,true)

func finish() -> void:
	pages.clear()
	_begin("여정 종료")
	var center := _box(page)
	center.alignment = BoxContainer.ALIGNMENT_CENTER
	if ui.journey:
		for row in profile.history:
			if row.run_id == ui.state.run_id:
				_link(center,"이번 여정 기록 보기",_current.bind(row),true)
		_link(center,"만물상 로비로",_leave)
	home = _link(center,"메인 화면으로",ui._main)

func _current(row: Dictionary) -> void:
	pages.assign([finish])
	open(record.bind(row))

func _leave() -> void:
	ui._show_lobby()
	if ui.lobby.visible:
		queue_free()
