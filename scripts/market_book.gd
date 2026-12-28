extends "res://scripts/ui_base.gd"

signal closed
const KINDS := {"buy":"매입가","merchant":"상인 판매가","visitor":"인물 판매가"}
var state
var selected := ""
var kind := "buy"
var legend := _label("━ 실제 시세",16,GREEN)
var outlook := _label("",16,preload("res://scripts/market_chart.gd").FORECAST)
var average_cost
var items := {}
var tabs := {}
var cards := {}
var heading := _label("",25,GREEN)
var availability := _label("",18,MUTED)
var average := _label("",18,MUTED)
var historical := _label("",17,MUTED)
var chart := preload("res://scripts/market_chart.gd").new()

func _box(parent: Control, weight: float) -> VBoxContainer:
	var panel := PanelContainer.new()
	panel.size_flags_horizontal = SIZE_EXPAND_FILL
	panel.size_flags_stretch_ratio = weight
	panel.add_theme_stylebox_override("panel",_style(PAPER,Color("#bda17a"),10,14))
	parent.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation",10)
	panel.add_child(box)
	return box

func close() -> void:
	hide()
	closed.emit()
	queue_free()

func build(shop, initial: String) -> void:
	state = shop
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var bg := ColorRect.new()
	bg.color = Color("#e5d1ac")
	add_child(bg)
	bg.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var layout := VBoxContainer.new()
	add_child(layout)
	layout.set_anchors_and_offsets_preset(PRESET_FULL_RECT,PRESET_MODE_MINSIZE,20)
	layout.add_theme_constant_override("separation",14)
	var header := HBoxContainer.new()
	layout.add_child(header)
	var back := _button("돌아가기")
	back.pressed.connect(close)
	header.add_child(back)
	var title := _label("   시세첩",30,WOOD)
	title.size_flags_horizontal = SIZE_EXPAND_FILL
	header.add_child(title)
	header.add_child(_label("제%d일     ·     보유 은자  %d" % [state.day,state.silver],21))
	var body := HBoxContainer.new()
	body.add_theme_constant_override("separation",16)
	body.size_flags_vertical = SIZE_EXPAND_FILL
	layout.add_child(body)
	var left := _box(body,27)
	left.add_child(_label("전체 물품   ·   %d종" % state.items.size(),20,WOOD))
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = SIZE_EXPAND_FILL
	left.add_child(scroll)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = SIZE_EXPAND_FILL
	scroll.add_child(list)
	for item in state.items:
		var b := _button("   "+item.name)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.toggle_mode = true
		var color: Color = RARITY_COLORS[item.rarity]
		for mode in ["normal","hover","focus","pressed","hover_pressed"]:
			var active: bool = mode.contains("pressed")
			b.add_theme_stylebox_override(mode,_style(Color("#c1e1d4") if active else (Color("#ffefd1") if mode=="hover" else PAPER),GREEN if active else PAPER,6,6))
		for key in ["font_color","font_hover_color","font_focus_color","font_pressed_color","font_hover_pressed_color"]:
			b.add_theme_color_override(key,color.darkened(0.16))
		b.pressed.connect(select.bind(item.id))
		items[item.id] = b
		list.add_child(b)
	var right := _box(body,73)
	var row := HBoxContainer.new()
	right.add_child(row)
	heading.size_flags_horizontal = SIZE_EXPAND_FILL
	row.add_child(heading)
	row.add_child(availability)
	var modes := HBoxContainer.new()
	right.add_child(modes)
	var summary := HBoxContainer.new()
	chart.size_flags_vertical = SIZE_EXPAND_FILL
	right.add_child(chart)
	right.add_child(historical)
	var legend_row := HBoxContainer.new()
	right.add_child(legend_row)
	average.size_flags_horizontal = SIZE_EXPAND_FILL
	legend_row.add_child(average)
	legend_row.add_child(legend)
	legend_row.add_child(outlook)
	right.add_child(summary)
	for key in KINDS:
		var tab := _button(KINDS[key])
		tab.size_flags_horizontal = SIZE_EXPAND_FILL
		tab.pressed.connect(switch.bind(key))
		modes.add_child(tab)
		tabs[key] = tab
		var box := _box(summary,1)
		box.add_child(_label(KINDS[key],18,MUTED))
		var labels := [_label("",24,GREEN),_label("",17,MUTED),_label("",17)]
		for label in labels:
			box.add_child(label)
		cards[key] = labels
	select(initial if items.has(initial) else items.keys()[0])
	scroll.ensure_control_visible.call_deferred(items[selected])

func select(id: String) -> void:
	selected = id
	for key in items:
		items[key].set_pressed_no_signal(key==id)
	var item: Dictionary = state.catalog[id]
	heading.text = "%s   ·   보유 %d개" % [item.name,state.inventory.get(id,0)]
	var qty: int = state.supplier_quantity(id)
	availability.text = "공급상인 재고 %d개" % qty if qty else "참고 시세  ·  공급상인 재고 없음"
	var info: Dictionary = state.sale_info(id,true)
	average_cost = info.average
	average.text = "매입가 기록 없음" if not info.paid else "┄┄  구매분 %d개 평균 매입가  %s" % [info.paid,_amount(info.average)]
	average.add_theme_color_override("font_color",chart.GOLD if info.paid else MUTED)
	_card("buy",item.buy_price,state.world.price(state,id),null)
	_card("merchant",info.base,info.price,info.margin)
	var visitor: Dictionary = state.sale_info(id,false)
	_card("visitor",visitor.base,visitor.price,visitor.margin)
	switch(kind)

func _card(key: String, base: int, price: int, margin) -> void:
	var labels: Array = cards[key]
	labels[0].text = "현재 %d은자" % price
	labels[1].text = "기준 %d은자" % base
	labels[2].text = ""
	if margin!=null:
		labels[2].text = "평균 기준 차익 "+("+" if margin>0 else "")+_amount(margin)
		labels[2].add_theme_color_override("font_color",GREEN if margin>0 else (Color("#ad421c") if margin<0 else INK))

func switch(key: String) -> void:
	kind = key
	var past = state.world.historical_average(selected,state.day,kind)
	historical.text = "전일까지 평균 · "+KINDS[kind]+"   "+("기록 없음" if past==null else _amount(past))
	var first = state.fifo_cost(selected,1)
	if first.known:
		historical.text += "      |      첫 출고분 원가  "+_amount(first.cost)
	for k in tabs:
		_style_button(tabs[k],KINDS[k],k==kind)
	var history := {}
	for day in state.world.quotes:
		if day<=state.day and state.world.quotes[day].has(selected):
			history[day] = state.world.quotes[day][selected][kind]
	var future: Dictionary = state.guild.forecast(selected,state.day,kind)
	outlook.text = ""
	if not future.is_empty():
		outlook.text = "     ┄┄ 개방 예상"
		if state.guild.latest("market",selected).changed:
			outlook.text += " (변경됨)"
	chart.plot(history,state.day,average_cost,future)
