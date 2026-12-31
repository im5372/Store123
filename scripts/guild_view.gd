extends "res://scripts/service_view.gd"

signal bought
var guild
var person := OptionButton.new()
var item := OptionButton.new()
var orders := {}
var news := VBoxContainer.new()
var history := OptionButton.new()
var modal := AcceptDialog.new()
var result := _label("",19)

func _art() -> Control:
	return _stage(guild.rules.art,"개방 정보상  ·  곽삼")

func build(shop) -> void:
	s = shop
	guild = s.guild
	var body := _frame("개방","곽삼 (郭三)   ·   개방 정보상   ·   26세",_art())
	var center := _panel(body,33)
	center.add_child(_label("정보 의뢰",24,GREEN))
	for kind in ["person","market"]:
		center.add_child(HSeparator.new())
		center.add_child(_label("인물 동향" if kind=="person" else "물품 수급과 시세",21))
		var picker := person if kind=="person" else item
		_picker(picker)
		for id in (s.profiles if kind=="person" else s.catalog):
			picker.add_item(s.profiles[id].name if kind=="person" else s.catalog[id].name)
			picker.set_item_metadata(picker.item_count-1,id)
		picker.item_selected.connect(func(_i): _refresh())
		center.add_child(picker)
		if kind=="market":
			var count: int = guild.horizon(s)-s.day
			center.add_child(_label("내일부터 %d일간 · 세 가지 예상 가격"%count if count>0 else "남은 거래일이 없습니다.",17,MUTED))
		var buy := _button("",true)
		orders[kind] = buy
		buy.pressed.connect(_order.bind(kind,picker))
		center.add_child(buy)
	var right := _panel(body,33)
	right.add_child(_label("오늘의 풍문",24,GREEN))
	news.size_flags_vertical = SIZE_EXPAND_FILL
	news.add_theme_constant_override("separation",10)
	var scroll_news := ScrollContainer.new()
	scroll_news.size_flags_vertical = SIZE_EXPAND_FILL
	scroll_news.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	news.size_flags_horizontal = SIZE_EXPAND_FILL
	right.add_child(scroll_news)
	scroll_news.add_child(news)
	right.add_child(HSeparator.new())
	right.add_child(_label("구매 기록 다시 보기",19))
	_picker(history)
	history.item_selected.connect(func(i): _show(guild.records[i-1],false))
	right.add_child(history)
	var footer := HBoxContainer.new()
	body.get_parent().add_child(footer)
	for caption in ["강호열전"]:
		var button := _button(caption)
		button.size_flags_horizontal = SIZE_EXPAND_FILL
		button.pressed.connect(journal.emit)
		footer.add_child(button)
	modal.title = "개방의 정보"
	modal.ok_button_text = "확인"
	modal.add_theme_stylebox_override("panel",_style(PAPER,WOOD,8,18))
	result.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.custom_minimum_size = Vector2(520,260)
	result.size_flags_horizontal = SIZE_EXPAND_FILL
	modal.add_child(scroll)
	scroll.add_child(result)
	_style_button(modal.get_ok_button(),"확인",true)
	add_child(modal)
	_refresh()
	speech.text = "헤헤, 점주님. 오늘은 어떤 소식이 궁금하십니까?" if not s.invasion_reached() else "이제는 지난 소식만 다시 살펴보실 수 있습죠."

func _order(kind: String,picker: OptionButton) -> void:
	_request(kind,picker.get_selected_metadata())

func _configure(button: Button,kind: String,id: String) -> void:
	var owned: bool = not guild.purchased(s,kind,id).is_empty()
	button.text = "구매 완료 · 다시 보기" if owned else "정보 구매   ·   %d은자"%guild.rules.prices[kind]
	button.disabled = not owned and (s.invasion_reached() or (kind=="market" and guild.horizon(s)<=s.day))

func _refresh() -> void:
	wallet.text = "제%d일     ·     보유 은자  %d"%[s.day,s.silver]
	_configure(orders.person,"person",person.get_selected_metadata())
	_configure(orders.market,"market",item.get_selected_metadata())
	for node in news.get_children():
		news.remove_child(node)
		node.queue_free()
	for id in guild.offers:
		if not guild.available(s,id) or s.invasion_reached():
			continue
		var spec: Dictionary = guild.product(id)
		news.add_child(HSeparator.new())
		news.add_child(_label("희귀 기연" if spec.kind=="rare" else "강호 동향",20,GREEN))
		var hint := _label(("제%d일  ·  "%s.world.major.records[id.trim_prefix("major/")].day if id.begins_with("major/") else "")+spec.teaser,18)
		hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		news.add_child(hint)
		var button := _button("",true)
		_configure(button,spec.kind,id)
		button.pressed.connect(_request.bind(spec.kind,id))
		news.add_child(button)
	if news.get_child_count()==0:
		news.add_child(_label("아직 전해진 소식이 없습니다.",18,MUTED))
	history.clear()
	history.add_item("정보를 선택하세요" if not guild.records.is_empty() else "구매 기록 없음")
	history.set_item_disabled(0,true)
	for r in guild.records:
		history.add_item("제%d일 · %s · %d은자"%[r.day,r.title,r.cost])
	history.select(0)
	history.disabled = guild.records.is_empty()

func _request(kind: String,id: String) -> void:
	var prior: Dictionary = guild.purchased(s,kind,id)
	if not prior.is_empty():
		_show(prior,false)
		return
	var receipt: Dictionary = guild.buy(s,kind,id)
	if receipt.is_empty():
		speech.text = "은자가 조금 모자라네요, 점주님." if s.silver<guild.rules.prices[kind] else "지금은 팔 수 없는 소식입죠."
		return
	bought.emit()
	_refresh()
	_show(receipt,true)

func _show(r: Dictionary,fresh: bool) -> void:
	speech.text = "헤헤, 이 정도 소식이면 은자가 아깝지 않으실 겁니다." if fresh else "이미 값을 치르신 소식입죠. 다시 들려드릴까요?"
	result.text = guild.describe(r)+"\n\n"+"개방의 구매 기록에서 다시 확인할 수 있습니다."
	result.get_parent().scroll_vertical = 0
	modal.popup_centered(Vector2i(590,410))
	history.select(0)
