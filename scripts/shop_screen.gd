extends "res://scripts/ui_base.gd"
## A simple landscape test UI. All operation rules are in ShopState.

const ShopState = preload("res://scripts/shop_state.gd")
var state := ShopState.new()
var date_label: Label
var silver_label: Label
var space_label: Label
var warehouse_grid: GridContainer
var supplier_list: VBoxContainer
var interest_select: OptionButton
var next_button: Button
var expand_button: Button
var status_label: Label
var sell_supplier: Button
const Counter = preload("res://scripts/supplier_counter.gd")
var counter: Counter
var selected_label: Label
var cost_label: Label
var margin_label: Label
const Journey = preload("res://scripts/journey.gd")
var journey: Journey
const Lobby = preload("res://scripts/lobby.gd")
var lobby: Lobby
var menu: PopupPanel
var menu_button: Button
var from_lobby := false
var route_view: Control
var route_return := {}
var prior_page := ""
var prior_reading := false
var save_warning: AcceptDialog

var finale := preload("res://scripts/defense_screen.gd").new()
var shop_margin: MarginContainer
var body: HBoxContainer
var records: PanelContainer
var book_button: Button
var reading := false
var page := ""
var progress: Label
var visuals := preload("res://scripts/visuals.gd").new()
var guest_panel: PanelContainer
var guest: VBoxContainer
var supplier: PanelContainer
var actions: HBoxContainer
var exchange: HBoxContainer
var toggle: Button
var selected := ""
const GROUPS := {"전체":[],"무기":["무기"],"방어구":["방어구"],"약재":["치료약","약재"],"영약":["영약"],"비급":["비급","서책"],"기타":["기타","특수","채집 도구"]}
var category := "전체"
var filters: HBoxContainer
var quantity := 1
var quantity_row: HBoxContainer
var less: Button
var more: Button
var amount_label: Label
var profit: Label
var restriction: Label
var market_button: Button
var shopping := false
var showing_discovery := false

func _notify_discovery() -> void:
	if showing_discovery or journey==null or journey.item_notices.is_empty():
		return
	showing_discovery = true
	var info: Dictionary = journey.item_notices.pop_front()
	var notice := PanelContainer.new()
	notice.mouse_filter = MOUSE_FILTER_IGNORE
	notice.z_index = 40
	notice.add_theme_stylebox_override("panel",_style(GREEN,WOOD))
	var text := _label("새로운 발견   ·   %s   ·   %s   |   강호열전에 기록했습니다.\n%s"%[state.profiles[info.owner].name,info.name,info.text],17,PAPER)
	text.mouse_filter = MOUSE_FILTER_IGNORE
	text.custom_minimum_size.x = 610
	text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	notice.add_child(text)
	add_child(notice)
	notice.set_anchors_and_offsets_preset(PRESET_CENTER_TOP)
	notice.offset_left = -325
	notice.offset_right = 325
	notice.offset_top = 8
	notice.offset_bottom = 86
	notice.size = Vector2(650,78)
	await get_tree().create_timer(3.5).timeout
	notice.queue_free()
	showing_discovery = false
	_notify_discovery()

func _book_discoveries(owner: String) -> void:
	var viewer := preload("res://scripts/archive_screen.gd").new()
	shop_margin.hide()
	add_child(viewer)
	viewer.setup(self)
	viewer.closed.connect(shop_margin.show)
	viewer.open(viewer.discoveries.bind(owner,true))

func _test_seed() -> int:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--seed=") and arg.substr(7).is_valid_int():
			return int(arg.substr(7))
	return -1

func _ready() -> void:
	if journey != null:
		state = journey.state
	else:
		state.new_run(_test_seed())
	_build_ui()
	add_child(finale)
	finale.hide()
	var saved: Dictionary = {} if journey == null else journey.ui
	reading = saved.get("reading",false)
	page = saved.get("page","")
	selected = saved.get("selected","")
	if GROUPS.has(saved.get("category")):
		category = saved.category
	if saved.get("quantity") is int:
		quantity = saved.quantity
	shopping = saved.get("shopping",false)
	counter.selling = saved.get("selling",false)==true
	if saved.get("supplier_count") is int:
		counter.count = saved.supplier_count
	interest_select.select(state.supplier_ids().find(state.interest_id)+1)
	_refresh(saved.get("message","공급상인과 물품을 사고팔 수 있어."))
	if journey != null:
		_show_lobby(false)
		_notify_discovery()
		if journey.error != "":
			save_warning.dialog_text = journey.error
			save_warning.popup_centered()
	elif "--last-result" in OS.get_cmdline_user_args():
		if state.defense.load_result():
			shop_margin.hide()
			finale.display(true)
		else:
			status_label.text = "저장된 항전 결과를 읽을 수 없어."

func _save() -> bool:
	if journey == null:
		return true
	journey.ui = {"reading":prior_reading if from_lobby else reading,
		"page":prior_page if from_lobby else page,"shopping":shopping,
		"selling":counter.selling,"supplier_count":counter.count,
		"selected":selected,"category":category,"quantity":quantity,"message":status_label.text}
	if not journey.save() or journey.error != "":
		save_warning.dialog_text = journey.error
		save_warning.popup_centered()
		return false
	_notify_discovery()
	return true

func _main() -> void:
	if not _save():
		return
	var title = load("res://scenes/main_menu.tscn").instantiate()
	title.review_shortcut = false
	if journey != null:
		title.journey.directory = journey.directory
	get_tree().change_scene_to_node(title)

func _show_lobby(write := true) -> void:
	if journey == null or (write and not _save()):
		return
	if from_lobby:
		reading = prior_reading
		page = prior_page
		from_lobby = false
		_refresh_records()
	shop_margin.hide()
	finale.hide()
	if lobby:
		lobby.queue_free()
	lobby = Lobby.new()
	add_child(lobby)
	var profile := journey._profile()
	visuals.choose(profile.get("background","basic"))
	_refresh_guest()
	lobby.build(state,journey.generation,visuals,journey.legacy.rules.titles[profile.get("title","novice")].name)
	lobby.delivery.connect(_delivery)
	lobby.guild.connect(_guild)
	lobby.route.connect(_route)
	lobby.notebook.connect(_notebook.bind(lobby))
	lobby.market.connect(_market)
	lobby.collection.connect(_collection)
	lobby.operate.connect(_operate)
	lobby.main.connect(_main)
	lobby.book.connect(_lobby_book)
	lobby.archive.connect(_archive)

func _collection() -> void:
	var viewer := preload("res://scripts/collection.gd").new()
	add_child(viewer)
	lobby.hide()
	viewer.closed.connect(_show_lobby.bind(false))
	viewer.build(journey)

func _archive(history: bool) -> void:
	var viewer := preload("res://scripts/archive_screen.gd").new()
	add_child(viewer)
	lobby.hide()
	viewer.setup(self)
	viewer.closed.connect(lobby.show)
	viewer.open(viewer.history if history else viewer.gallery)

func _operate() -> void:
	if not state.defense.result.is_empty():
		return
	lobby.hide()
	if state.invasion_reached():
		finale.display(false)
	else:
		shop_margin.show()

func _lobby_book(id: String) -> void:
	prior_reading = reading
	prior_page = page
	from_lobby = true
	lobby.hide()
	shop_margin.show()
	reading = true
	page = id if id != "" else page
	_refresh_records()

func _menu_book() -> void:
	reading = true
	_refresh_records()
	_save()

func _return_to_shop() -> void:
	if reading:
		_toggle_book()

func _delivery() -> void:
	var source: Control = lobby if lobby and lobby.visible else shop_margin
	var view := preload("res://scripts/delivery_view.gd").new()
	add_child(view)
	source.hide()
	view.closed.connect(source.show)
	view.route.connect(_route.bind(view))
	view.journal.connect(_route_journal.bind(view))
	view.changed.connect(_service_changed)
	view.build(state)

func _guild() -> void:
	var source: Control = lobby if lobby and lobby.visible else shop_margin
	var view := preload("res://scripts/guild_view.gd").new()
	add_child(view)
	source.hide()
	view.closed.connect(source.show)
	view.market.connect(func(): _market(view,view.market_item))
	view.route.connect(_route.bind(view))
	view.journal.connect(_route_journal.bind(view))
	view.bought.connect(_service_changed)
	view.build(state)

func _service_changed() -> void:
	_refresh(status_label.text)
	if lobby:
		lobby.refresh(state)
	_save()

func _notebook(day: int,source: Control) -> void:
	var view := preload("res://scripts/notebook_view.gd").new()
	add_child(view)
	source.hide()
	view.closed.connect(source.show)
	view.changed.connect(func():
		if lobby:
			lobby.refresh(state)
		if source!=lobby:
			source.reload(state)
		_save()
	)
	view.build(state,day)

func _route(parent_view: Control = null) -> void:
	var source: Control = parent_view if parent_view else (lobby if lobby and lobby.visible else shop_margin)
	var view := preload("res://scripts/route_view.gd").new()
	route_view = view
	add_child(view)
	view.notebook.connect(_notebook.bind(view))
	view.rescheduled.connect(func():
		if lobby:
			lobby.refresh(state)
		_save()
	)
	source.hide()
	view.closed.connect(source.show)
	view.market.connect(_market.bind(view))
	view.journal.connect(_route_journal.bind(view))
	view.build(state)

func _route_journal(view: Control) -> void:
	route_view = view
	route_return = {"page":page,"reading":reading}
	route_view.hide()
	shop_margin.show()
	reading = true
	_refresh_records()

func _market(parent_view: Control = null,focus_item := "") -> void:
	var source: Control = parent_view if parent_view else (lobby if lobby and lobby.visible else shop_margin)
	var book := preload("res://scripts/market_book.gd").new()
	add_child(book)
	source.hide()
	book.closed.connect(source.show)
	book.build(state,focus_item if focus_item!="" else selected)

func _open_menu() -> void:
	menu.popup_centered(Vector2i(360,560))

func _build_menu() -> void:
	save_warning = AcceptDialog.new()
	save_warning.title = "여정 저장"
	add_child(save_warning)
	menu = PopupPanel.new()
	menu.add_theme_stylebox_override("panel",_style(PAPER,WOOD,10,20))
	add_child(menu)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation",12)
	menu.add_child(col)
	var actions := {"영업으로 돌아가기":_return_to_shop,"강호인연록":_menu_book,"시세첩":_market,"강호여정도":_route,"개방":_guild,"천하표국":_delivery,"만물상 로비로":_show_lobby,"메인 화면으로":_main}
	for title in actions:
		var button := _button(title,title=="영업으로 돌아가기")
		button.custom_minimum_size = Vector2(300,54)
		button.pressed.connect(menu.hide)
		button.disabled = title == "만물상 로비로" and journey == null
		button.pressed.connect(actions[title])
		col.add_child(button)

func _panel() -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", _style(PAPER, Color("#9b8264"), 10, 16))
	p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	p.size_flags_vertical = Control.SIZE_EXPAND_FILL
	return p

func _build_ui() -> void:
	filters = HBoxContainer.new()
	quantity_row = HBoxContainer.new()
	less = _button("−")
	more = _button("+")
	amount_label = _label("",19)
	profit = _label("",17)
	restriction = _label("",17,MUTED)
	market_button = _button("시세첩")
	var font := SystemFont.new()
	font.font_names = PackedStringArray(["Noto Sans CJK KR", "Malgun Gothic", "Apple SD Gothic Neo", "Arial"])
	var shared_theme := Theme.new()
	shared_theme.default_font = font
	shared_theme.default_font_size = 20
	theme = shared_theme

	var bg := ColorRect.new()
	bg.color = Color("#e4d2af")
	bg.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)

	var margin := MarginContainer.new()
	shop_margin = margin
	margin.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	for edge in ["left", "top", "right", "bottom"]:
		margin.add_theme_constant_override("margin_" + edge, 20)
	add_child(margin)

	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 12)
	margin.add_child(root)
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 20)
	root.add_child(header)
	header.add_child(_label("강호만물상", 29))
	date_label = _label("", 22, GREEN)
	header.add_child(date_label)
	progress = _label("", 19, GREEN)
	header.add_child(progress)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(spacer)
	silver_label = _label("", 23)
	space_label = _label("", 22)
	header.add_child(silver_label)
	header.add_child(space_label)
	menu_button = _button("메뉴")
	menu_button.pressed.connect(_open_menu)
	header.add_child(menu_button)

	body = HBoxContainer.new()
	body.add_theme_constant_override("separation", 14)
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(body)

	guest_panel = _panel()
	body.add_child(guest_panel)
	guest = VBoxContainer.new()
	guest.add_theme_constant_override("separation", 5)
	guest_panel.add_child(guest)
	var left := _panel()
	body.add_child(left)
	var left_col := VBoxContainer.new()
	left_col.add_theme_constant_override("separation", 7)
	left.add_child(left_col)
	var warehouse_bar := HBoxContainer.new()
	left_col.add_child(warehouse_bar)
	var title := _label("내 창고",23,WOOD)
	title.size_flags_horizontal = SIZE_EXPAND_FILL
	warehouse_bar.add_child(title)
	expand_button = _button("")
	expand_button.custom_minimum_size.y = 40
	expand_button.add_theme_font_size_override("font_size",17)
	expand_button.pressed.connect(_on_expand)
	warehouse_bar.add_child(expand_button)
	left_col.add_child(filters)
	for group in GROUPS:
		var tab := _button(group)
		tab.size_flags_horizontal = SIZE_EXPAND_FILL
		tab.pressed.connect(_filter.bind(group))
		filters.add_child(tab)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	left_col.add_child(scroll)
	warehouse_grid = GridContainer.new()
	warehouse_grid.columns = 4
	warehouse_grid.add_theme_constant_override("h_separation", 8)
	warehouse_grid.add_theme_constant_override("v_separation", 6)
	warehouse_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(warehouse_grid)
	selected_label = _label("물품을 선택하면 용도를 확인할 수 있어.", 17, MUTED)
	selected_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	selected_label.custom_minimum_size.y = 55
	left_col.add_child(selected_label)
	var comparison := HBoxContainer.new()
	left_col.add_child(comparison)
	cost_label = _label("",17)
	cost_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	comparison.add_child(cost_label)
	margin_label = _label("",17)
	comparison.add_child(margin_label)
	left_col.add_child(quantity_row)
	quantity_row.add_theme_constant_override("separation",8)
	quantity_row.add_child(_label("판매 · 선물",17,MUTED))
	for b in [less,more]:
		b.custom_minimum_size = Vector2(48,42)
	quantity_row.add_child(less)
	amount_label.custom_minimum_size.x = 55
	amount_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	quantity_row.add_child(amount_label)
	quantity_row.add_child(more)
	less.pressed.connect(_adjust.bind(-1))
	more.pressed.connect(_adjust.bind(1))
	profit.size_flags_horizontal = SIZE_EXPAND_FILL
	profit.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	quantity_row.add_child(profit)
	restriction.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	left_col.add_child(restriction)

	actions = HBoxContainer.new()
	left_col.add_child(actions)
	for action in ["sale", "gift"]:
		var button := _button("판매" if action == "sale" else "선물", true)
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.pressed.connect(_trade.bind(action))
		actions.add_child(button)

	exchange = HBoxContainer.new()
	actions.add_child(exchange)
	var accept := _button("교환 수락", true)
	accept.pressed.connect(_trade.bind("swap"))
	exchange.add_child(accept)
	var reject := _button("거절")
	reject.pressed.connect(_decline)
	exchange.add_child(reject)

	var right := _panel()
	supplier = right
	body.add_child(right)
	var right_col := VBoxContainer.new()
	right_col.add_theme_constant_override("separation", 10)
	right.add_child(right_col)
	counter = Counter.new()
	add_child(counter)
	counter.build(state,right_col)
	counter.ledger_button.pressed.connect(counter.show_ledger.bind(self))
	counter.tab_changed.connect(_supplier_tab)
	counter.changed.connect(_save)
	counter.confirmed.connect(_confirm_supplier)
	sell_supplier = counter.confirm
	var interest_row := HBoxContainer.new()
	interest_row.add_child(_label("관심 물품", 18, MUTED))
	interest_select = OptionButton.new()
	interest_select.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	interest_select.custom_minimum_size.y = 42
	interest_select.add_item("지정 안 함")
	for item_id in state.supplier_ids():
		interest_select.add_item(str(state.catalog[item_id].name))
		interest_select.set_item_metadata(interest_select.item_count - 1, item_id)
	interest_select.item_selected.connect(_on_interest)
	interest_row.add_child(interest_select)
	right_col.add_child(interest_row)
	var supplier_scroll := ScrollContainer.new()
	supplier_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	supplier_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	right_col.add_child(supplier_scroll)
	supplier_list = VBoxContainer.new()
	supplier_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	supplier_list.add_theme_constant_override("separation", 6)
	supplier_scroll.add_child(supplier_list)
	right_col.add_child(counter.controls)

	records = _panel()
	root.add_child(records)
	var footer := HBoxContainer.new()
	footer.add_theme_constant_override("separation", 12)
	root.add_child(footer)
	status_label = _label("", 18)
	status_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	status_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	footer.add_child(status_label)
	toggle = _button("공급상인")
	toggle.pressed.connect(_toggle)
	footer.add_child(toggle)
	market_button.pressed.connect(_market)
	footer.add_child(market_button)
	book_button = _button("강호인연록")
	book_button.pressed.connect(_toggle_book)
	footer.add_child(book_button)
	next_button = _button("다음 날", true)
	next_button.pressed.connect(_advance)
	footer.add_child(next_button)
	_build_menu()

func _clear(container: Node) -> void:
	for child in container.get_children():
		container.remove_child(child)
		child.queue_free()

func _refresh(message: String,change := 0,gain := 0.0) -> void:
	date_label.text = "제%d일 / 마교 침공까지 %d일" % [state.day, maxi(0, int(state.config.invasion_day) - state.day)]
	silver_label.text = "은자  %d" % state.silver
	space_label.text = "창고  %d / %d" % [state.slots_used(), state.capacity()]
	status_label.text = message
	_refresh_guest(change,gain)
	sell_supplier.visible = supplier.visible
	_refresh_records()
	if selected != "":
		_show_item(selected,false)
	else:
		selected_label.text = "창고의 물품을 선택해 설명과 거래 조건을 확인하세요."
		cost_label.text = ""
		margin_label.text = ""
		_controls()
		counter.refresh("")
	_refresh_inventory()
	_refresh_supplier()
	var cost := state.next_upgrade_cost()
	expand_button.text = "창고 확장 · %d은자" % cost if cost >= 0 else "최대 창고 확장 완료"
	expand_button.disabled = cost < 0 or state.silver < cost or state.invasion_reached()
	next_button.disabled = state.invasion_reached() or (state.story.special.waiting(state) and not state.visit.defer)
	interest_select.disabled = state.invasion_reached()

class InventorySlot extends Button:
	func _make_custom_tooltip(text: String) -> Object:
		var label := Label.new()
		label.text = text
		label.add_theme_font_size_override("font_size",18)
		label.add_theme_color_override("font_color",Color("#fff3da"))
		var panel := StyleBoxFlat.new()
		panel.bg_color = Color("#352820")
		panel.set_content_margin_all(12)
		label.add_theme_stylebox_override("normal",panel)
		return label

func _filter(group: String) -> void:
	category = group
	selected = ""
	quantity = 1
	warehouse_grid.get_parent().scroll_vertical = 0
	_refresh(status_label.text)
	_save()

func _group(item: String) -> String:
	for group in GROUPS:
		if state.catalog[item].category in GROUPS[group]:
			return group
	return "기타"

func _refresh_inventory() -> void:
	for tab in filters.get_children():
		_style_button(tab,tab.text,tab.text==category)
		tab.custom_minimum_size = Vector2(50,40)
		tab.add_theme_font_size_override("font_size",17)
	_clear(warehouse_grid)
	for slot in state.warehouse_slots():
		if category!="전체" and (slot.is_empty() or _group(slot.item_id)!=category):
			continue
		var b := InventorySlot.new()
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size = Vector2(110, 56)
		b.add_theme_font_size_override("font_size", 16)
		b.add_theme_color_override("font_color", INK)
		b.add_theme_color_override("font_hover_color", INK)
		b.add_theme_color_override("font_pressed_color", INK)
		b.add_theme_color_override("font_disabled_color", MUTED)
		if slot.is_empty():
			b.text = "빈 칸"
			b.disabled = true
			b.add_theme_stylebox_override("disabled", _style(Color("#e9dcc3"), Color("#c7b79b"), 6, 3))
		else:
			var item: Dictionary = state.catalog[slot.item_id]
			var border: Color = RARITY_COLORS[item.rarity]
			b.text = "%s\n× %d" % [item.name, slot.quantity]
			b.tooltip_text = "%s · %s\n방문객 판매가 %d은자 · 보유 %d개\n%s" % [
				item.name,item.rarity,state.visitor_price(slot.item_id),state.inventory[slot.item_id],item.description]
			b.set_meta("item",slot.item_id)
			b.toggle_mode = true
			b.button_pressed = selected == slot.item_id
			b.add_theme_stylebox_override("normal", _style(Color("#fff2d6"),border,6,3))
			b.add_theme_stylebox_override("hover", _style(Color("#ffdfa5"),border,6,3))
			for mode in ["pressed","hover_pressed"]:
				b.add_theme_stylebox_override(mode,_style(Color("#bce1d2"),GREEN,6,3))
			b.add_theme_color_override("font_hover_pressed_color",INK)
			b.pressed.connect(_show_item.bind(str(slot.item_id)))
		warehouse_grid.add_child(b)
	if not warehouse_grid.get_child_count():
		warehouse_grid.add_child(_label("이 분류에 보유한 물품이 없습니다.",17,MUTED))

func _refresh_supplier() -> void:
	_clear(supplier_list)
	var notice := state.specials.notice(state)
	if notice!="":
		var banner := _label(notice,18,GREEN)
		banner.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		supplier_list.add_child(banner)
	for item in state.items:
		var item_id := str(item.id)
		var special := state.world.special_stock(item_id,state.day)
		var event: Dictionary = state.specials.at(state.day)
		var qty := int(state.inventory.get(item_id,0)) if counter.selling else state.supplier_quantity(item_id)
		if qty <= 0:
			continue
		var row_panel := PanelContainer.new()
		row_panel.set_meta("item",item_id)
		row_panel.add_theme_stylebox_override("panel", _style(Color("#fff3db"), Color("#cbb38c"), 6, 7))
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		row_panel.add_child(row)
		var labels := VBoxContainer.new()
		labels.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var new_tag := ""
		if not counter.selling:
			if event.get("stock",{}).has(item_id):
				new_tag = " · 장날 추가 %d개"%event.stock[item_id]
			elif state.new_today.has(item_id):
				new_tag = " · 일반 입고"
		var title: String = "특별 입고 · "+item.name if special and not counter.selling else str(item.name)
		labels.add_child(_label(title, 19, RARITY_COLORS[item.rarity]))
		var info := state.sale_info(item_id,true)
		var price: int = info.price if counter.selling else state.world.price(state,item_id)
		var base: int = info.base if counter.selling else item.buy_price
		var delta := price-base
		var change := "▲ %d" % delta if delta>0 else ("▼ %d" % -delta if delta<0 else "기준가")
		var color := Color("#ad421c") if delta>0 else (GREEN if delta<0 else MUTED)
		var reason := " · 약재 품귀" if state.world.shortage_applies(state,item_id) else ""
		var side := "보유 %d개 · 판매" if counter.selling else "재고 %d개 · 매입"
		var label := _label(side%qty+" %d은자  ·  기준 %d  %s%s%s"%[price,base,change,reason,new_tag], 16, color)
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		labels.add_child(label)
		row.add_child(labels)
		var buy_button := _button("선택",selected==item_id)
		buy_button.custom_minimum_size = Vector2(76, 48)
		var error := "" if counter.selling else state.purchase_error(item_id)
		buy_button.set_meta("item",item_id)
		buy_button.tooltip_text = (error + "\n" if error != "" else "") + item.description
		buy_button.pressed.connect(_show_item.bind(item_id,true,false))
		row.add_child(buy_button)
		supplier_list.add_child(row_panel)
		if special and not counter.selling:
			supplier_list.move_child(row_panel,int(notice!=""))
	if supplier_list.get_child_count()==int(notice!=""):
		supplier_list.add_child(_label("판매할 물품이 없습니다." if counter.selling else "매입할 재고가 없습니다.",19,MUTED))

func _focus_supplier() -> void:
	# Pin the current item when switching lists, keeping the event notice above it.
	supplier_list.get_parent().scroll_vertical = 0
	for row in supplier_list.get_children():
		if row.has_meta("item") and row.get_meta("item")==selected:
			var first := 1 if supplier_list.get_child(0) is Label else 0
			supplier_list.move_child(row,first)
			return

func _supplier_tab() -> void:
	counter.refresh(selected)
	_refresh_supplier()
	_focus_supplier()
	_save()

func _show_item(item_id: String, persist := true,warehouse := true) -> void:
	var item: Dictionary = state.catalog[item_id]
	if selected!=item_id:
		quantity = 1
		if persist:
			counter.count = 1
	if supplier.visible and persist and warehouse:
		counter.selling = true
	selected = item_id
	if category!="전체" and category!=_group(item_id):
		category = "전체"
		_refresh_inventory()
	for slot in warehouse_grid.get_children():
		if slot.toggle_mode:
			slot.set_pressed_no_signal(slot.get_meta("item") == selected)
	var qty := int(state.inventory.get(item_id,0))
	var info := state.sale_info(item_id,supplier.visible)
	var buyer := "상인에게 팔 때 ·" if supplier.visible else "방문객"
	if supplier.visible:
		counter.refresh(selected)
		if persist and warehouse:
			_refresh_supplier()
			_focus_supplier()
		elif persist:
			for b in supplier_list.find_children("*","Button",true,false):
				_style_button(b,"선택",b.get_meta("item","")==selected)
				b.custom_minimum_size = Vector2(76,48)
	selected_label.text = "%s · %s · 보유 %d개\n%s 기준 판매가 %d은자   ·   현재 판매가 %d은자\n%s" % [
		item.name,item.rarity,qty,buyer,info.base,info.price,item.description]
	cost_label.text = "매입가 기록 없음"
	margin_label.text = ""
	if info.paid:
		var scope := "구매분 %d개 " % info.paid if info.paid<qty else ""
		cost_label.text = scope+"평균 매입가 "+_amount(info.average)
		margin_label.text = "평균 기준 개당 차익 "+("+" if info.margin>0 else "")+_amount(info.margin)
		var color := GREEN if info.margin>0 else (Color("#ad421c") if info.margin<0 else INK)
		margin_label.add_theme_color_override("font_color",color)

	_controls()
	if persist:
		_save()

func _adjust(delta: int) -> void:
	quantity += delta
	_controls()
	_save()

func _controls() -> void:
	quantity_row.visible = actions.visible
	restriction.visible = actions.visible
	if not actions.visible:
		return
	var limit := state.tradeable(selected)
	quantity = clampi(quantity,1,maxi(1,limit))
	less.disabled = quantity<=1
	more.disabled = quantity>=limit
	amount_label.text = "%d개"%quantity
	var sale: Button = actions.get_child(0)
	var gift: Button = actions.get_child(1)
	var reason := "물품을 선택하세요." if selected=="" else state.trade_error("sale",selected,quantity)
	sale.disabled = reason!=""
	sale.text = "판매" if selected=="" else "판매  %d은자"%(state.visitor_price(selected)*quantity)
	gift.disabled = limit==0
	gift.text = "선물" if not limit else "%d개 선물"%quantity
	var offer: Dictionary = state.visit.offer
	var swap := "교환 제안 없음" if offer.is_empty() else state.trade_error("swap",offer.give)
	exchange.get_child(0).disabled = swap!=""
	exchange.get_child(1).disabled = offer.is_empty()
	if not offer.is_empty() and state.tradeable(offer.give)==0:
		swap = "교환 불가 · "+state.catalog[offer.give].name+" 부족"
	elif swap!="" and not offer.is_empty():
		swap = "교환 불가 · "+swap
	if reason=="구매할 의사가 없어." and state.current.resolved.any(func(r): return r.request.options.has(selected)):
		reason = "이미 충족된 요청입니다."
	if selected!="" and not limit:
		reason = "보유 수량 부족" if not state.inventory.get(selected,0) else "이번 방문에서 받은 물품입니다."
	var reasons := []
	if reason!="":
		reasons.append(reason if not limit else "판매 불가 · "+reason)
	if swap!="":
		reasons.append(swap)
	restriction.text = "   /   ".join(reasons)
	restriction.visible = not reasons.is_empty()
	profit.text = ""
	if limit:
		var delta = state.sale_margin(selected,quantity,false)
		if delta==null:
			profit.text = "출고분 원가 미상 · 차익 미확인"
			profit.add_theme_color_override("font_color",MUTED)
		else:
			profit.text = "출고분 예상 차익 "+("+" if delta>0 else "")+_amount(delta)
			profit.add_theme_color_override("font_color",GREEN if delta>0 else (Color("#ad421c") if delta<0 else INK))

func _confirm_supplier() -> void:
	if not supplier.visible or selected=="" or counter.confirm.disabled:
		return
	var success := state.sell_to_supplier(selected,counter.count) if counter.selling else state.buy(selected,counter.count)
	if success:
		counter.count = 1
		_refresh(counter.receipt(state.supplier_trades.back()))
	else:
		_refresh("거래 조건이 달라졌습니다. 수량과 재고를 확인하세요.")
	_save()

func _on_interest(index: int) -> void:
	var item_id := "" if index == 0 else str(interest_select.get_item_metadata(index))
	if state.set_interest(item_id):
		status_label.text = "관심 물품을 지정했어. 7일 이내 신규 입고가 보장돼." if item_id != "" else "관심 물품을 해제했어."
		_save()

func _on_expand() -> void:
	if state.expand_warehouse():
		_refresh("창고가 %d칸으로 확장됐어." % state.capacity())
		_save()

func _on_next_day() -> void:
	if state.next_day():
		if state.invasion_reached():
			_refresh("마교 침공")
			shop_margin.hide()
			finale.display(false)
		elif state.day == state.activities.contest_day:
			_refresh("무림대회가 열리는 날이야. 영업을 마치면 소식을 확인할 수 있어.")
		else:
			_refresh("새로운 물품이 입고됐어. 남은 공급 재고는 유지돼.")
		if not state.world.alerts.is_empty():
			status_label.text = ("무림대회 당일 · " if state.day == state.activities.contest_day else "") + " ".join(state.world.alerts)

		_save()

func _advance() -> void:
	counter.selling = false
	counter.count = 1
	shopping = false
	selected = ""
	selected_label.text = "창고에서 물품을 선택해."
	if not state.opened:
		state.open_shop()
	elif not state.current.is_empty():
		state.finish_visit()
	else:
		_on_next_day()
		return
	if state.current.is_empty():
		_refresh("오늘 영업을 마쳤어. 확인한 소식은 강호인연록에 남겨 둘게.")
	else:
		page = state.current.id
		_refresh("새 인연을 강호인연록에 기록했어." if state.current.visits.size() == 1 else "손님의 이야기를 들어 보자.")
	_save()

func _toggle() -> void:
	shopping = not shopping
	_refresh("공급상인과 매매 후 응대로 돌아갈 수 있어." if shopping else "응대를 계속하자.")
	_save()

func _trade(action: String) -> void:
	if state.current.is_empty():
		return
	var item: String = state.visit.offer.get("give","") if action=="swap" else selected
	var count := 1 if action=="swap" else quantity
	var before: int = state.current.favor
	var rank: String = state.current.rank
	var margin = state.sale_margin(item,count,false) if action=="sale" else null
	var error := state.trade(action,item,count)
	if error!="":
		status_label.text = error
		_controls()
		return
	var change: int = state.current.favor-before
	var gain := 0.0
	var results := ["%s ×%d %s"%[state.catalog[item].name,count,{"sale":"판매","gift":"선물","swap":"교환"}[action]]]
	var income := 0
	for record in state.visit.trades.slice(-count):
		income += record.price
		gain += record.get("progress_gain",0.0)
		if record.taken!="":
			results.append(state.catalog[record.taken].name+" 수령")
		if record.has("equipped") and record.equipped not in results:
			results.append(record.equipped)
		if record.solved:
			results.append("물품 확보" if record.acquired else "요청 해결")
		if record.get("consumed",false):
			results.append(_health(state.current) if state.current.injury in ["","위독"] else "회복 기간 단축")
	if income:
		results.append("+%d은자"%income)
		results.append("손익 미확인" if margin==null else "손익 %+d은자"%margin)
		results.append("보유 %d개"%state.inventory.get(item,0))
	if change:
		results.append("호감도 %d → %d"%[before,state.current.favor])
	if state.tier(before)!=state.tier(state.current.favor):
		results.append(state.relationship())
	if state.current.rank!=rank:
		results.append(rank+" → "+state.current.rank)
	elif gain>0:
		results.append("성장 진척")
	quantity = 1
	_refresh(" · ".join(results),change,gain)
	_save()

func _decline() -> void:
	state.decline()
	_refresh("교환을 거절했어.")
	_save()

func _meter(row: Control,amount: float,favor := false) -> ProgressBar:
	var bar := ProgressBar.new()
	bar.show_percentage = false
	bar.step = 0.0
	bar.custom_minimum_size = Vector2(80,14)
	bar.size_flags_horizontal = SIZE_EXPAND_FILL
	bar.size_flags_vertical = SIZE_SHRINK_CENTER
	bar.add_theme_stylebox_override("background",_style(Color("#d7c4a1"),Color("#bba27a"),6,0))
	var fill := Color("#ae593c") if favor else GREEN
	bar.add_theme_stylebox_override("fill",_style(fill,fill,6,0))
	bar.value = amount
	row.add_child(bar)
	if favor:
		for point in [0.4,0.8]:
			var tick := ColorRect.new()
			tick.color = PAPER
			tick.mouse_filter = MOUSE_FILTER_IGNORE
			bar.add_child(tick)
			tick.anchor_left = point
			tick.anchor_right = point
			tick.anchor_bottom = 1
			tick.offset_right = 2
	return bar

func _gauges(parent: Control,id: String,info: Dictionary,change := 0,gain := 0.0) -> void:
	var favor := HBoxContainer.new()
	favor.add_theme_constant_override("separation",10)
	parent.add_child(favor)
	favor.add_child(_label("호감도",18,WOOD))
	var bar := _meter(favor,info.favor-change,true)
	if change:
		bar.create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT).tween_property(bar,"value",float(info.favor),0.35)
	favor.add_child(_label(state.story.words.relations[state.tier(info.favor)].name,18,WOOD))
	var path: String = state.profiles[id].path
	var ranks: Array = state.activities.rules.paths[path].ranks
	var next := ranks.find(info.rank)+1
	var amount := float(info.get("progress",0))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation",8)
	parent.add_child(row)
	var title: String = state.activities.rules.paths[path].get("meter","성장")
	var hint := "활동을 통해 기량을 쌓으면 다음 돌파에 도움이 됩니다.\n바가 가득 차도 돌파가 보장되지는 않습니다."
	var stage := ""
	for pair in state.activities.growth.stages:
		if amount >= pair[0]:
			stage = pair[1]
			break
	row.add_child(_label(title+"   "+info.rank+"  →",18,GREEN))
	var meter := _meter(row,amount-gain if next < ranks.size() else 100.0)
	if gain>0 and next < ranks.size():
		meter.create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT).tween_property(meter,"value",amount,0.35)
	meter.tooltip_text = hint
	row.add_child(_label(ranks[next]+"  ·  "+stage if next < ranks.size() else "최고 경지 도달",17,GREEN))
	var help := _button("ⓘ")
	help.custom_minimum_size = Vector2(44,40)
	help.tooltip_text = hint
	help.pressed.connect(_growth_info.bind(title,hint))
	row.add_child(help)

func _growth_info(title: String,hint: String) -> void:
	var dialog := AcceptDialog.new()
	dialog.title = title
	dialog.dialog_text = hint
	dialog.ok_button_text = "닫기"
	dialog.visibility_changed.connect(func():
		if not dialog.visible:
			dialog.queue_free())
	add_child(dialog)
	dialog.popup_centered()

func _equipment_slots(parent: Control,gear: Dictionary) -> void:
	if gear.is_empty():
		return
	var row: Container = HFlowContainer.new() if gear.has("medicine") else HBoxContainer.new()
	row.name = "Equipment"
	row.add_theme_constant_override("h_separation" if row is HFlowContainer else "separation",6)
	parent.add_child(row)
	for key in gear:
		var spec: Dictionary = state.economy.rules.display_slots.get(key,{})
		var title: String = spec.get("label","")
		if gear[key] is Dictionary:
			row.add_child(_label(title,17,WOOD))
			for item in gear[key]:
				_slot(row,"",item," ×%d"%gear[key][item])
			if gear[key].is_empty():
				_slot(row,"보유","","")
		elif gear[key] is String and (gear[key]!="" or not spec.get("optional",false)):
			_slot(row,title,gear[key],"")

func _slot(row: Control,title: String,id: String,suffix: String) -> void:
	var button := preload("res://scripts/help_button.gd").new()
	button.size_flags_horizontal = SIZE_EXPAND_FILL
	button.custom_minimum_size.y = 38
	button.add_theme_font_size_override("font_size",16)
	var color := MUTED
	var caption := title+" 없음"
	if id!="":
		var item: Dictionary = state.catalog[id]
		color = RARITY_COLORS[item.rarity].darkened(0.18)
		caption = (title+" · " if title!="" else "")+item.name+suffix
		var hint: String = item.name+" · "+item.rarity+" · "+item.category+"\n"+item.description
		button.configure(hint,func(text): _growth_info(item.name,text))
		button.activated.connect(_growth_info.bind(item.name,hint))
	else:
		button.disabled = true
	button.text = caption
	for mode in ["normal","hover","pressed","focus","disabled"]:
		button.add_theme_color_override("font_"+("" if mode=="normal" else mode+"_")+"color",color)
		button.add_theme_stylebox_override(mode,_style(Color("#fff5de") if mode=="hover" else Color("#eee1c5"),color.lightened(0.38),6,3))
	row.add_child(button)

func _health(person: Dictionary) -> String:
	if person.injury!="":
		return "위독 · 안정" if person.injury=="위독" and person.has("aid") else person.injury
	if person.injured:
		return "옛 부상"
	var history: Array = state.journal.announcements
	var recovered := history.any(func(line): return line.day==state.day and line.get("actor")==person.id and line.get("status")=="회복")
	return "회복" if recovered or person.has("aid_thanks") else "건강"

func _answer_story(id: String,choice: String) -> void:
	if state.visit.get("scene")==id and state.story.special.answer(state,choice):
		_refresh(state.story.episodes[id].reply)
		_save()

func _refresh_guest(change := 0,gain := 0.0) -> void:
	_clear(guest)
	var person := state.current
	var active := not person.is_empty()
	toggle.visible = active
	toggle.text = "응대로 돌아가기" if shopping else "공급상인"
	supplier.visible = not active or shopping
	guest_panel.visible = not supplier.visible
	actions.visible = guest_panel.visible
	next_button.text = "거래 종료" if active else (("항전 준비" if state.day==state.config.invasion_day else "다음 날") if state.opened else "영업 시작")
	progress.text = "방문객 %d / %d  ·  남은 손님 %d명" % [state.total - state.queue.size(), state.total, state.queue.size()] if state.opened else "영업 준비"
	if state.invasion_reached():
		progress.text = "영업 종료"
	var portrait := _label("초상 준비 중", 18, MUTED)
	portrait.add_theme_stylebox_override("normal", _style(Color("#e7d7b7"), Color("#bfab87")))
	portrait.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	portrait.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	var art := visuals.stage(person.get("id",""),portrait)
	if person.get("path")=="gathering" and not art.get_node("Visitor").visible:
		portrait.text = "소연   ·   산골 약초꾼"
		portrait.visible = true
		portrait.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
		portrait.position = -portrait.get_combined_minimum_size()/2
	if not active:
		guest.add_child(art)
		return
	var p: Dictionary = state.profiles[person.id]
	var header := HBoxContainer.new()
	guest.add_child(header)
	var nameplate := _label("%s   ·   %s   ·   %s   ·   %d은자" % [p.name,p.role,person.rank,person.silver],21)
	nameplate.size_flags_horizontal = SIZE_EXPAND_FILL
	header.add_child(nameplate)
	header.add_child(_label(_health(person),19,GREEN))
	guest.add_child(art)
	_equipment_slots(guest,state.economy.equipment(person))
	_gauges(guest,person.id,person,change,gain)
	var missing := state.needs()
	var speech: Array = state.visit.lines.duplicate()
	if state.visit.get("ask","") != "":
		speech.append(state.visit.ask)
	var scene: Dictionary = state.story.episodes.get(state.visit.get("scene",""),{})
	if not scene.is_empty() and not scene.get("inline",false) and (state.visit.trades.is_empty() or state.story.special.waiting(state) or scene.has("reply")):
		if state.story.special.waiting(state):
			speech = [speech.front()] if person.visits.size()==1 and not speech.is_empty() else []
		speech.append(scene.get("reply",scene.text))
	var line := _label("\n".join(speech) if not speech.is_empty() else state.story.words.facts.done, 18)
	line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	line.add_theme_stylebox_override("normal",_style(Color("#fff4df"),Color("#dac39f"),6,6))
	guest.add_child(line)
	if state.story.special.waiting(state):
		for option in state.visit.options:
			var button := _button(option.text,true)
			button.add_theme_font_size_override("font_size",18)
			button.pressed.connect(_answer_story.bind(scene.id,option.id))
			guest.add_child(button)
		if state.visit.defer:
			var later := _button("나중에 답하기" if state.day<state.visit.deadline else "답하지 않고 마치기")
			later.pressed.connect(_answer_story.bind(scene.id,""))
			guest.add_child(later)
		return
	var names: Array[String] = []
	for item in missing:
		var wanted := int(person.requests.front().options[item])
		var text: String = state.catalog[item].name+" ×"+str(missing[item])
		if wanted>1:
			var supplied := 0
			for lot in person.sources.get(item,[]):
				if lot.get("method") in ["sale","gift","swap","delivery"]:
					supplied += 1
			var held: int = wanted-missing[item]
			var scope := "지원" if held>0 and supplied>=held else "확보"
			text = "%s (%s %d / 남은 %d)"%[state.catalog[item].name,scope,held,missing[item]]
		names.append(text)
	var need := _label(("택 1    " if names.size()>1 else "필요 물품    ")+("없음" if names.is_empty() else " 또는 ".join(names)),18,GREEN)
	need.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	guest.add_child(need)
	var offer: Dictionary = state.visit.offer
	if not offer.is_empty():
		var proposal := _label("교환    내 %s ×1  ↔  손님의 %s ×1"%[state.catalog[offer.give].name,state.catalog[offer.take].name],18,WOOD)
		proposal.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		guest.add_child(proposal)

func _toggle_book() -> void:
	if not route_return.is_empty():
		page = route_return.page
		reading = route_return.reading
		route_return.clear()
		_refresh_records()
		shop_margin.hide()
		route_view.show()
		return
	if from_lobby:
		_show_lobby()
		return
	reading = not reading
	_refresh_records()
	_save()

func _select_page(id: String) -> void:
	page = id
	_refresh_records()
	if route_return.is_empty():
		_save()

func _refresh_records() -> void:
	var closed := state.opened and state.current.is_empty()
	records.visible = reading or closed
	body.visible = not records.visible
	book_button.text = "돌아가기" if reading else "강호인연록"
	menu_button.visible = not from_lobby and route_return.is_empty()
	next_button.visible = not reading
	toggle.visible = not reading and not state.current.is_empty()
	market_button.visible = not reading and not closed
	_clear(records)
	if not records.visible:
		return
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 14)
	records.add_child(col)
	var heading := HBoxContainer.new()
	heading.add_theme_constant_override("separation", 12)
	col.add_child(heading)
	heading.add_child(_label("강호인연록" if reading else "제%d일  ·  오늘의 강호 소식" % state.day, 26, GREEN))
	var entries := state.journal.ledger(state) if reading else state.journal.entries
	if reading:
		if entries.is_empty():
			col.add_child(_label("아직 만난 인물이 없어.", 20, MUTED))
			return
		if not entries.has(page):
			page = entries.keys()[0]
		for id in entries:
			var tab := _button(entries[id].name, page == id)
			if state.journal.entries.has(id):
				tab.icon = visuals.character(id,"portrait")
			tab.add_theme_constant_override("icon_max_width",36)
			tab.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
			tab.pressed.connect(_select_page.bind(id))
			heading.add_child(tab)
		var entry: Dictionary = entries[page]
		var detail := HBoxContainer.new()
		col.add_child(detail)
		var met := state.journal.entries.has(page)
		if met and journey!=null:
			var button := _button("발견 기록",true)
			button.pressed.connect(_book_discoveries.bind(page))
			heading.add_child(button)
		if met:
			detail.add_child(visuals.thumbnail(page,76))
		var facts := VBoxContainer.new()
		facts.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		facts.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		detail.add_child(facts)
		facts.add_child(_label("%s   ·   %s" % [entry.name,entry.role],22))
		if met and page=="soyeon":
			facts.add_child(_label("21세 · 작은 약재상을 여는 것이 꿈이다.    최근 활동  "+entry.get("last_work","미확인"),17,MUTED))
		if met:
			_equipment_slots(facts,entry.get("equipment",{}))
			_gauges(facts,page,entry)
			facts.add_child(_label("상태  %s (제%d일 확인)       필요 물품  %s (제%d일 확인)" % [entry.status, entry.status_day, entry.need, entry.need_day], 18, MUTED))
	col.add_child(HSeparator.new())
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	col.add_child(scroll)
	var lines := VBoxContainer.new()
	lines.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lines.add_theme_constant_override("separation", 12)
	scroll.add_child(lines)
	if reading:
		for record in entries[page].lines:
			var line := _label("제%d일    %s    ·    %s" % [record.day, record.source, record.text], 19)
			line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			lines.add_child(line)
	else:
		if state.activities.reports.is_empty():
			lines.add_child(_label("오늘은 새로 전해진 소식이 없어.", 20, MUTED))
		for report in state.activities.reports:
			var item := _label(report,21)
			item.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			lines.add_child(item)
