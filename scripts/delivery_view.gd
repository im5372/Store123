extends "res://scripts/service_view.gd"

signal changed
var agency
var cart := {}
var rows := VBoxContainer.new()
var packed := _label("",18)
var space := _label("",20,GREEN)
var recipient := OptionButton.new()
var services := {}
var method := "standard"
var price := _label("",19)
var hint := _label("",17,MUTED)
var send := _button("의뢰하기",true)
var confirm := ConfirmationDialog.new()
var pending := {}
var history := PanelContainer.new()
var log_rows := VBoxContainer.new()
var notice := _label("",18,GREEN)

func _scroll(parent: Control,content: Control) -> void:
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = SIZE_EXPAND_FILL
	content.size_flags_horizontal = SIZE_EXPAND_FILL
	parent.add_child(scroll)
	scroll.add_child(content)

func build(shop) -> void:
	s = shop
	agency = s.delivery
	var body := _frame("천하표국","철대산 (鐵大山)   ·   천하표국주   ·   38세",_stage(agency.rules.art,"천하표국주 · 철대산"))
	var center := _panel(body,33)
	center.add_child(_label("내 창고",24,GREEN))
	_scroll(center,rows)
	center.add_child(HSeparator.new())
	center.add_child(space)
	packed.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	packed.custom_minimum_size.y = 64
	center.add_child(packed)
	var right := _panel(body,33)
	right.add_child(_label("표행 의뢰",24,GREEN))
	right.add_child(_label("수령인",18))
	_picker(recipient)
	for id in agency.recipients(s):
		recipient.add_item(s.profiles[id].name+("  ·  개방 확인" if not s.journal.entries.has(id) else ""))
		recipient.set_item_metadata(recipient.item_count-1,id)
	recipient.disabled = recipient.item_count==0
	if recipient.disabled:
		recipient.text = "확인된 수령인 없음"
	recipient.item_selected.connect(func(_i): _update())
	right.add_child(recipient)
	for key in agency.rules.services:
		var b := _button("")
		b.pressed.connect(_choose.bind(key))
		right.add_child(b)
		services[key] = b
	right.add_child(price)
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.size_flags_vertical = SIZE_EXPAND_FILL
	right.add_child(hint)
	right.add_child(send)
	send.pressed.connect(_preview)
	var footer := HBoxContainer.new()
	body.get_parent().add_child(footer)
	for title in ["표행 기록","강호인연록","강호여정도"]:
		var b := _button(title)
		b.size_flags_horizontal = SIZE_EXPAND_FILL
		b.pressed.connect({"표행 기록":_history,"강호인연록":journal.emit,"강호여정도":route.emit}[title])
		footer.add_child(b)
	confirm.title = "표행 의뢰 확인"
	confirm.get_label().autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	confirm.get_label().custom_minimum_size = Vector2(470,205)
	confirm.get_label().add_theme_font_size_override("font_size",20)
	confirm.get_label().add_theme_color_override("font_color",INK)
	confirm.add_theme_stylebox_override("panel",_style(PAPER,WOOD,8,20))
	_style_button(confirm.get_ok_button(),"확인",true)
	_style_button(confirm.get_cancel_button(),"취소",false)
	confirm.confirmed.connect(_dispatch)
	confirm.canceled.connect(func(): pending.clear())
	add_child(confirm)
	add_child(history)
	history.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	history.add_theme_stylebox_override("panel",_style(PAPER,WOOD,0,24))
	var col := VBoxContainer.new()
	history.add_child(col)
	var header := HBoxContainer.new()
	col.add_child(header)
	var back := _button("돌아가기")
	back.pressed.connect(history.hide)
	header.add_child(back)
	header.add_child(_label("   표행 기록     ",26,GREEN))
	header.add_child(notice)
	_scroll(col,log_rows)
	history.hide()
	_inventory()
	_choose(method)

func _clear(list: Control) -> void:
	for child in list.get_children():
		list.remove_child(child)
		child.queue_free()

func _inventory() -> void:
	_clear(rows)
	for id in s.inventory:
		if s.inventory[id]<=0:
			continue
		var row := HBoxContainer.new()
		rows.add_child(row)
		var item: Dictionary = s.catalog[id]
		var name_label := _label("%s ×%d"%[item.name,s.inventory[id]],18,RARITY_COLORS[item.rarity].darkened(0.15))
		name_label.size_flags_horizontal = SIZE_EXPAND_FILL
		name_label.tooltip_text = item.description
		row.add_child(name_label)
		for delta in [-1,0,1]:
			if delta==0:
				var count := _label("0",19,GREEN)
				count.custom_minimum_size.x = 32
				count.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
				row.add_child(count)
			else:
				var b := _button("+" if delta>0 else "−",delta>0)
				b.custom_minimum_size.x = 48
				b.pressed.connect(_adjust.bind(id,delta))
				row.add_child(b)
		row.set_meta("item",id)
	if rows.get_child_count()==0:
		rows.add_child(_label("창고가 비어 있습니다.",18,MUTED))

func _adjust(id: String,delta: int) -> void:
	var n := int(cart.get(id,0))+delta
	if n<=0:
		cart.erase(id)
	elif n<=s.inventory.get(id,0):
		var after := cart.duplicate()
		after[id] = n
		if s.slots_used(after)<=agency.rules.capacity:
			cart = after
	_update()

func _choose(key: String) -> void:
	method = key
	for k in services:
		var spec: Dictionary = agency.rules.services[k]
		_style_button(services[k],"%s   ·   %d일   ·   %d은자"%[spec.name,spec.days,spec.fee],k==key)
	_update()

func _target() -> String:
	return "" if recipient.disabled else recipient.get_selected_metadata()

func _update() -> void:
	wallet.text = "제%d일     ·     보유 은자  %d"%[s.day,s.silver]
	for row in rows.get_children():
		if not row.has_meta("item"):
			continue
		var id: String = row.get_meta("item")
		var n := int(cart.get(id,0))
		row.get_child(1).disabled = n==0
		row.get_child(2).text = str(n)
		var after := cart.duplicate()
		after[id] = n+1
		row.get_child(3).disabled = n>=s.inventory[id] or s.slots_used(after)>agency.rules.capacity
	space.text = "사용 공간   %d / %d칸"%[s.slots_used(cart),agency.rules.capacity]
	packed.text = agency.summary(s,cart) if not cart.is_empty() else "＋ 버튼으로 보낼 물품을 담으세요."
	var spec: Dictionary = agency.rules.services[method]
	var eta := int(s.day+spec.days)
	price.text = "도착 예정  제%d일     배송비  %d은자"%[eta,spec.fee]
	var reason: String = agency.error(s,_target(),method,cart)
	send.disabled = reason!=""
	hint.text = "직접 만나거나 개방에서 인물 동향을 확인하세요." if recipient.disabled else reason
	speech.text = "요즘 산길의 사정이 좋지 않소. 표행이 지연되거나 짐을 잃을 수도 있겠구려." if agency.warning(s,eta) else "어디로 물건을 보내시겠소? 정성을 다해 전달하리다."

func _preview() -> void:
	if agency.error(s,_target(),method,cart)!="":
		_update()
		return
	var spec: Dictionary = agency.rules.services[method]
	pending = {"target":_target(),"method":method,"items":cart.duplicate(),"day":s.day}
	confirm.dialog_text = "수령인   %s\n물품   %s\n%s   ·   %d일\n배송비   %d은자\n도착 예정   제%d일"%[s.profiles[_target()].name,agency.summary(s,cart),spec.name,spec.days,spec.fee,s.day+spec.days]
	confirm.popup_centered(Vector2i(540,320))

func _dispatch() -> void:
	var request := pending
	pending = {}
	if request.is_empty() or request.day!=s.day or not agency.dispatch(s,request.target,request.method,request.items):
		_update()
		return
	cart.clear()
	changed.emit()
	_inventory()
	_update()
	speech.text = "맡겨 주신 물품은 안전하게 전달할 수 있도록 최선을 다하겠소."

func _history() -> void:
	_clear(log_rows)
	history.show()
	notice.text = ""
	if agency.orders.is_empty():
		log_rows.add_child(_label("아직 의뢰한 표행이 없습니다.",20,MUTED))
	var sorted: Array = agency.orders.duplicate()
	sorted.sort_custom(func(a,b): return a.steps.back().day < b.steps.back().day)
	for active in [true,false]:
		for o in sorted:
			if (not o.processed or o.pending)!=active:
				continue
			log_rows.add_child(HSeparator.new())
			var row := HBoxContainer.new()
			log_rows.add_child(row)
			var title := _label("%s   ·   %s   ·   %s  %d은자     %s"%[o.name,o.status,o.service,o.fee,o.summary],20,GREEN)
			title.size_flags_horizontal = SIZE_EXPAND_FILL
			row.add_child(title)
			if o.pending:
				var reclaim := _button("회수 대기 · 찾기",true)
				reclaim.pressed.connect(_recover.bind(o.id))
				row.add_child(reclaim)
			var dates := "출발 제%d일     최초 예정 제%d일     조정 후 예정 제%d일     실제 도착 %s"%[o.start,o.initial,o.eta,"제%d일"%o.arrival if o.arrival else "—"]
			log_rows.add_child(_label(dates,18))
			for step in o.steps.slice(1):
				log_rows.add_child(_label("제%d일  ·  %s"%[step.day,step.text],17,MUTED))
			if not o.processed:
				var bar := ProgressBar.new()
				bar.max_value = o.eta-o.start
				bar.value = s.day-o.start
				bar.show_percentage = false
				bar.custom_minimum_size.y = 12
				bar.add_theme_stylebox_override("fill",_style(GREEN,GREEN,4,0))
				log_rows.add_child(bar)

func _recover(id: String) -> void:
	if not agency.recover(s,id):
		notice.text = "창고 공간을 확보한 뒤 다시 시도하세요."
		return
	changed.emit()
	_inventory()
	_update()
	_history()
	notice.text = "반송 물품을 창고로 옮겼습니다."
