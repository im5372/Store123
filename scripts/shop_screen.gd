extends Control
## A simple landscape test UI. All operation rules are in ShopState.

const ShopState = preload("res://scripts/shop_state.gd")
const INK := Color("#352820")
const MUTED := Color("#755e4a")
const PAPER := Color("#f5e7cc")
const WOOD := Color("#533b2d")
const GREEN := Color("#34665e")
const RARITY_COLORS := {
	"일반": Color("#726e65"), "고급": Color("#3b7854"), "희귀": Color("#3f6d9a"),
	"영웅": Color("#7955a1"), "전설": Color("#a47929")
}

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
var selected_label: Label
var reset_confirm: ConfirmationDialog

func _ready() -> void:
	_build_ui()
	state.new_run()
	_refresh("공급상인에게 필요한 물품을 매입해 보자.")

func _style(bg: Color, border: Color, radius: int = 8, padding: int = 10) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = bg
	box.border_color = border
	box.set_border_width_all(2)
	box.set_corner_radius_all(radius)
	box.content_margin_left = padding
	box.content_margin_right = padding
	box.content_margin_top = padding
	box.content_margin_bottom = padding
	return box

func _label(value: String, size: int = 20, color: Color = INK) -> Label:
	var label := Label.new()
	label.text = value
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	return label

func _button(value: String, primary: bool = false) -> Button:
	var button := Button.new()
	button.text = value
	button.custom_minimum_size = Vector2(90, 46)
	button.add_theme_font_size_override("font_size", 20)
	var base := GREEN if primary else WOOD
	for mode in ["normal", "hover", "pressed", "disabled", "focus"]:
		var color := base
		if mode == "hover":
			color = base.lightened(0.11)
		elif mode == "pressed":
			color = base.darkened(0.13)
		elif mode == "disabled":
			color = Color("#b5a78e")
		button.add_theme_stylebox_override(mode, _style(color, color.darkened(0.18), 7, 6))
	for c in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		button.add_theme_color_override(c, Color("#fff5dd"))
	button.add_theme_color_override("font_disabled_color", Color("#6b5f51"))
	return button

func _panel() -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", _style(PAPER, Color("#9b8264"), 10, 16))
	p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	p.size_flags_vertical = Control.SIZE_EXPAND_FILL
	return p

func _build_ui() -> void:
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
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(spacer)
	silver_label = _label("", 23)
	space_label = _label("", 22)
	header.add_child(silver_label)
	header.add_child(space_label)

	var body := HBoxContainer.new()
	body.add_theme_constant_override("separation", 14)
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(body)

	var left := _panel()
	body.add_child(left)
	var left_col := VBoxContainer.new()
	left_col.add_theme_constant_override("separation", 10)
	left.add_child(left_col)
	left_col.add_child(_label("내 창고", 24))
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	left_col.add_child(scroll)
	warehouse_grid = GridContainer.new()
	warehouse_grid.columns = 4
	warehouse_grid.add_theme_constant_override("h_separation", 8)
	warehouse_grid.add_theme_constant_override("v_separation", 8)
	warehouse_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(warehouse_grid)
	selected_label = _label("물품을 선택하면 용도를 확인할 수 있어.", 17, MUTED)
	selected_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	selected_label.custom_minimum_size.y = 55
	left_col.add_child(selected_label)
	expand_button = _button("")
	expand_button.pressed.connect(_on_expand)
	left_col.add_child(expand_button)

	var right := _panel()
	body.add_child(right)
	var right_col := VBoxContainer.new()
	right_col.add_theme_constant_override("separation", 10)
	right.add_child(right_col)
	right_col.add_child(_label("공급상인", 24))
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

	var footer := HBoxContainer.new()
	footer.add_theme_constant_override("separation", 12)
	root.add_child(footer)
	status_label = _label("", 18)
	status_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	status_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	footer.add_child(status_label)
	var reset := _button("다시 시작")
	reset.pressed.connect(func(): reset_confirm.popup_centered())
	footer.add_child(reset)
	next_button = _button("다음 날", true)
	next_button.pressed.connect(_on_next_day)
	footer.add_child(next_button)
	reset_confirm = ConfirmationDialog.new()
	reset_confirm.title = "새로운 테스트"
	reset_confirm.dialog_text = "현재 여정을 초기화하고 제1일부터 다시 시작할까?"
	reset_confirm.ok_button_text = "다시 시작"
	reset_confirm.cancel_button_text = "취소"
	reset_confirm.confirmed.connect(_on_reset)
	add_child(reset_confirm)

func _clear(container: Node) -> void:
	for child in container.get_children():
		container.remove_child(child)
		child.queue_free()

func _refresh(message: String) -> void:
	date_label.text = "제%d일 / 마교 침공까지 %d일" % [state.day, maxi(0, int(state.config.invasion_day) - state.day)]
	silver_label.text = "은자  %d" % state.silver
	space_label.text = "창고  %d / %d" % [state.slots_used(), state.capacity()]
	status_label.text = message
	_refresh_inventory()
	_refresh_supplier()
	var cost := state.next_upgrade_cost()
	expand_button.text = "창고 확장 · %d은자" % cost if cost >= 0 else "최대 창고 확장 완료"
	expand_button.disabled = cost < 0 or state.silver < cost or state.invasion_reached()
	next_button.disabled = state.invasion_reached()
	interest_select.disabled = state.invasion_reached()

func _refresh_inventory() -> void:
	_clear(warehouse_grid)
	for slot in state.warehouse_slots():
		var b := Button.new()
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size = Vector2(110, 82)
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
			for mode in ["normal", "hover", "pressed"]:
				b.add_theme_stylebox_override(mode, _style(Color("#fff2d6"), border, 6, 3))
			b.pressed.connect(_show_item.bind(str(slot.item_id)))
		warehouse_grid.add_child(b)

func _refresh_supplier() -> void:
	_clear(supplier_list)
	for item in state.items:
		var item_id := str(item.id)
		var qty := int(state.supplier_stock.get(item_id, 0))
		if qty <= 0:
			continue
		var row_panel := PanelContainer.new()
		row_panel.add_theme_stylebox_override("panel", _style(Color("#fff3db"), Color("#cbb38c"), 6, 7))
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		row_panel.add_child(row)
		var labels := VBoxContainer.new()
		labels.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var new_tag := " · 오늘 입고" if state.new_today.has(item_id) else ""
		labels.add_child(_label(str(item.name), 19, RARITY_COLORS[item.rarity]))
		labels.add_child(_label("재고 %d개 · %d은자%s" % [qty, int(item.buy_price), new_tag], 15, MUTED))
		row.add_child(labels)
		var buy_button := _button("매입")
		buy_button.custom_minimum_size = Vector2(76, 48)
		var error := state.purchase_error(item_id)
		buy_button.disabled = error != ""
		buy_button.tooltip_text = error if error != "" else str(item.description)
		buy_button.pressed.connect(_on_buy.bind(item_id))
		row.add_child(buy_button)
		supplier_list.add_child(row_panel)
	if supplier_list.get_child_count() == 0:
		supplier_list.add_child(_label("현재 매입 가능한 재고가 없어.", 19, MUTED))

func _show_item(item_id: String) -> void:
	var item: Dictionary = state.catalog[item_id]
	selected_label.text = "%s · %s · 보유 %d개\n%s" % [item.name, item.rarity, int(state.inventory.get(item_id, 0)), item.description]

func _on_buy(item_id: String) -> void:
	var error := state.purchase_error(item_id)
	if error != "":
		status_label.text = error
		return
	if state.buy(item_id):
		_refresh("%s 1개 매입 완료." % state.catalog[item_id].name)
		_show_item(item_id)

func _on_interest(index: int) -> void:
	var item_id := "" if index == 0 else str(interest_select.get_item_metadata(index))
	if state.set_interest(item_id):
		status_label.text = "관심 물품을 지정했어. 7일 이내 신규 입고가 보장돼." if item_id != "" else "관심 물품을 해제했어."

func _on_expand() -> void:
	if state.expand_warehouse():
		_refresh("창고가 %d칸으로 확장됐어." % state.capacity())

func _on_next_day() -> void:
	if state.next_day():
		if state.invasion_reached():
			_refresh("제10일 마교 침공 도달. 침공 판정은 후속 단계에서 구현해.")
		elif state.day == 5:
			_refresh("제5일 도달. 무림대회는 후속 단계에서 구현해.")
		else:
			_refresh("새로운 물품이 입고됐어. 남은 공급 재고는 유지돼.")

func _on_reset() -> void:
	state.new_run()
	interest_select.select(0)
	selected_label.text = "물품을 선택하면 용도를 확인할 수 있어."
	_refresh("새로운 여정을 시작했어.")
