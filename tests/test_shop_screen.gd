extends SceneTree

const MainScene = preload("res://scenes/main.tscn")
var checks := 0
var failures := 0

func check(condition: bool, label: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error("FAIL: " + label)

func _initialize() -> void:
	call_deferred("_run")

func buy_one(scene,id: String) -> void:
	scene.counter.change_tab(false)
	scene._show_item(id,true,false)
	scene.counter.confirm.pressed.emit()

func descriptions(scene) -> void:
	var s = scene.state
	s.new_run(7,false)
	s.silver = 0
	s.supplier_stock.clear()
	s.inventory.clear()
	s.world.schedule(s,"herbs",s.day)
	s.world.morning(s)
	for item in s.items:
		s.inventory[item.id] = 1
		if item.id != "century_herb":
			s.supplier_stock[item.id] = 1
	scene._refresh_inventory()
	scene._refresh_supplier()
	for slot in scene.warehouse_grid.get_children():
		if not slot.has_meta("item"):
			continue
		var item = s.catalog[slot.get_meta("item")]
		slot.pressed.emit()
		check(slot.tooltip_text.ends_with(item.description),"warehouse tooltip " + item.id)
		check(scene.selected_label.text.ends_with(item.description),"selection " + item.id)
	scene.counter.change_tab(false)
	var buttons = scene.supplier_list.find_children("*","Button",true,false)
	check(buttons.size() == s.items.size(),"all supplier descriptions")
	for button in buttons:
		var title = button.get_parent().get_child(0).get_child(0).text
		var item = s.catalog.century_herb if title.begins_with("특별 입고") else s.items.filter(func(x): return x.name == title)[0]
		button.pressed.emit()
		check(not button.disabled and scene.counter.confirm.disabled and "은자" in button.tooltip_text and button.tooltip_text.ends_with(item.description),"price error and description " + item.id)
	scene.selected = ""

func _run() -> void:
	var scene = MainScene.instantiate()
	root.add_child(scene)
	await process_frame
	var art = scene.guest.get_node("ShopArt")
	check(art.get_node("Background").texture != null and not art.get_node("Visitor").visible,"empty counter")
	var paths := {"baek":"baekun.png","jang":"jang_mujin.png","hwa":"hwajin.png"}
	scene.state.new_run(3,false)
	scene._advance()
	var seen := []
	while not scene.state.current.is_empty():
		var id: String = scene.state.current.id
		seen.append(id)
		art = scene.guest.get_node("ShopArt")
		var actor = art.get_node("Visitor")
		check(actor.visible and actor.texture.atlas.resource_path.get_file() == paths[id],"correct visitor")
		check(art.mouse_filter == Control.MOUSE_FILTER_IGNORE and actor.mouse_filter == Control.MOUSE_FILTER_IGNORE,"input passes through")
		scene.book_button.pressed.emit()
		var tabs = scene.biographies.page.find_children("*","Button",true,false).filter(func(tab): return tab.icon != null)
		check(tabs.size() == seen.size() and tabs.back().icon.atlas == actor.texture.atlas,"only met visitors")
		check(scene.biographies.page.find_children("*","TextureRect",true,false)[0].texture.atlas == actor.texture.atlas,"journal portrait")
		scene.book_button.pressed.emit()
		scene._advance()
	check(seen.size() == 3 and not scene.guest.get_node("ShopArt/Visitor").visible,"no lingering visitor")
	scene.visuals.config.characters["missing"] = {"path":"res://assets/characters/missing.png"}
	var fallback := Label.new()
	art = scene.visuals.stage("missing",fallback)
	check(fallback.visible and not art.get_node("Visitor").visible,"unknown character")
	art.free()
	scene.visuals.config.background = "missing"
	fallback = Label.new()
	art = scene.visuals.stage("baek",fallback)
	check(fallback.visible and not art.get_node("Visitor").visible,"missing background")
	art.free()
	scene.visuals.config.background = "basic"
	descriptions(scene)
	scene.state.new_run(7,false)
	scene._refresh("test")
	await process_frame
	var iron = scene.warehouse_grid.get_child(0)
	var other = scene.warehouse_grid.get_child(1)
	check(ProjectSettings.get_setting("gui/timers/tooltip_delay_sec") == 0.25,"tooltip delay")
	check("철검" in iron.tooltip_text and "일반" in iron.tooltip_text and str(scene.state.visitor_price("iron_sword"))+"은자" in iron.tooltip_text and "1개" in iron.tooltip_text and scene.state.catalog.iron_sword.description in iron.tooltip_text,"tooltip details")
	check(scene.warehouse_grid.get_child(11).tooltip_text.is_empty(),"blank slot")
	iron.pressed.emit()
	other.mouse_entered.emit()
	check(scene.selected == "iron_sword" and iron.button_pressed and not other.button_pressed,"hover keeps selection")
	check(scene.warehouse_grid.get_child_count() == 12, "warehouse shows all slots")
	check("300" in scene.silver_label.text and "5 / 12" in scene.space_label.text, "initial header")
	check(scene.supplier_list.get_child_count() >= 3, "supplier shows initial stock")
	var item_id: String = scene.state.new_today.keys()[0]
	var old_silver: int = scene.state.silver
	buy_one(scene,item_id)
	check(scene.state.silver < old_silver and str(scene.state.silver) in scene.silver_label.text, "buy refreshes header")
	check(str(scene.state.catalog[item_id].name) in scene.selected_label.text, "selected item description")
	scene._on_interest(1)
	check(scene.state.interest_id != "", "interest selection")
	scene.state.silver = 300
	scene._on_expand()
	check(scene.warehouse_grid.get_child_count() == 16 and scene.state.capacity() == 16, "expand refreshes slots")
	scene.next_button.pressed.emit()
	await process_frame
	var visitor = scene.state.current.id
	check(scene.guest_panel.visible and not scene.supplier.visible and scene.actions.visible, "visitor UI")
	var bars = scene.guest.find_children("*","ProgressBar",true,false)
	check(bars.size()==2 and not bars[0].show_percentage and not bars[1].show_percentage,"no public numbers")
	check(bars[0].get_child_count()==2 and is_equal_approx(bars[0].get_child(0).anchor_left,0.4) and is_equal_approx(bars[0].get_child(1).anchor_left,0.8),"relationship ticks")
	scene.book_button.pressed.emit()
	check(scene.biographies.visible and not scene.shop_margin.visible and scene.page == visitor, "journal during visit")
	check(scene.biographies.page.find_children("*","ProgressBar",true,false).size()==2,"journal meters")
	scene.book_button.pressed.emit()
	check(scene.body.visible and scene.state.current.id == visitor, "resume from journal")
	scene.toggle.pressed.emit()
	check(scene.supplier.visible and not scene.guest_panel.visible, "supplier during visit")
	scene.state.supplier_stock.rations = 1
	buy_one(scene,"rations")
	scene.toggle.pressed.emit()
	check(scene.state.current.id == visitor and scene.guest_panel.visible and scene.state.inventory.rations == 4, "resume same visit")
	scene.state.current.favor = 39
	scene._show_item("rations")
	scene.actions.get_child(1).pressed.emit()
	check("신뢰" in scene.status_label.text and not "호감도 +" in scene.status_label.text,"tier message")
	await create_timer(0.45).timeout
	check(scene.guest.find_children("*","ProgressBar",true,false)[0].value==scene.state.current.favor,"animated favor")
	check(scene.state.inventory.rations == 3 and scene.state.visit.trades.size() == 1, "gift button")
	scene.state.new_run(1,false)
	scene.state.people.baek.stock = {"iron_sword":1,"protective_armor":1,"basic_sword_manual":1}
	scene.state.people.baek.requests = []
	scene.state.people.baek.weapon_peak = 8
	scene.state.inventory.steel_sword = 1
	scene.state.queue = ["baek"]
	scene.state._receive()
	scene._refresh("")
	scene._show_item("steel_sword")
	scene._trade("gift")
	var slots = scene.guest.get_node("Equipment").get_children()
	check(slots.size()==3 and "강철검" in slots[0].text and "호신갑" in slots[1].text,"automatic loadout")
	check(scene.state.catalog.steel_sword.description in slots[0].tooltip_text,"equipment tooltip")
	var progress = scene.guest.find_children("*","ProgressBar",true,false)[1]
	check(progress.value==0 and "장착" in scene.status_label.text,"acquisition animation begins")
	await create_timer(0.45).timeout
	check(progress.value==8 and scene.state.current.rank=="삼류","acquisition animation completes")
	scene._toggle_book()
	check(scene.biographies.page.find_children("Equipment","HBoxContainer",true,false).size()==1,"journal slots")
	scene.queue_free()
	await process_frame
	scene = MainScene.instantiate()
	root.add_child(scene)
	await process_frame
	var last_trade := 15 if scene.state.config.invasion_day==15 else 9
	for d in range(last_trade):
		if scene.morning_notice:
			scene.morning_notice.confirm.pressed.emit()
		scene.next_button.pressed.emit()
		while not scene.state.current.is_empty():
			scene.next_button.pressed.emit()
		check(scene.records.visible and scene.state.activities.last_day == d + 1, "daily reports")
		var prior: int = scene.state.activities.rng.state
		scene.book_button.pressed.emit()
		scene.book_button.pressed.emit()
		check(prior == scene.state.activities.rng.state and scene.records.visible, "book cannot reroll")
		scene.next_button.pressed.emit()
	check(scene.state.day == scene.state.config.invasion_day and scene.next_button.disabled and scene.interest_select.disabled, "invasion operation lock")
	check(scene.finale.find_children("*","TextureRect",true,false).size() == 5,"prepare portraits")
	check(scene.finale.visible and scene.finale.screen == "prepare","defense ready")
	var report = scene.state.start_defense().duplicate(true)
	scene.finale.action.pressed.emit()
	var viewer = scene.finale.viewer
	check(viewer.find_children("*","TextureRect",true,false).size() == 1,"overall illustration")
	check(scene.finale.screen == "result","result")
	for person in report.roster.values():
		viewer.action.pressed.emit()
		var images = viewer.find_children("*","TextureRect",true,false)
		check(images.size() == 1 and images[0].texture.resource_path == scene.state.defense.endings[person.ending].image,"personal illustration")
	viewer.action.pressed.emit()
	check(viewer.home.visible,"end")
	check(scene.state.defense.result == report,"unchanged")
	scene.queue_free()
	await process_frame
	scene = MainScene.instantiate()
	root.add_child(scene)
	await process_frame
	check(scene.state.day == 1 and scene.warehouse_grid.get_child_count() == 12 and not scene.next_button.disabled, "restart refreshes UI")
	scene._show_item("iron_sword")
	var quote: int = scene.state.world.resale(scene.state,"iron_sword")
	check(scene.sell_supplier.visible and str(quote)+"은자" in scene.sell_supplier.text,"supplier quote")
	scene.sell_supplier.pressed.emit()
	check(scene.state.silver==300+quote and scene.sell_supplier.disabled and "보유 0개" in scene.selected_label.text,"last sale")
	scene._advance()
	check(not scene.sell_supplier.visible,"visitor mode")
	scene._toggle()
	scene._show_item("rations")
	check(scene.sell_supplier.visible and not scene.sell_supplier.disabled,"visitor shopping")
	scene.sell_supplier.pressed.emit()
	check(scene.state.inventory.rations==2 and scene.state.supplier_trades.size()==2,"sale during visit")
	check(scene.cost_label.text=="매입가 기록 없음" and scene.margin_label.text=="","unpriced gift stock")
	scene.state.world.rates.rations = 100
	buy_one(scene,"rations")
	check("구매분 1개" in scene.cost_label.text and "차익 -" in scene.margin_label.text,"mixed purchase loss")
	scene.state.world.rates.rations = 120
	scene._show_item("rations")
	check("차익 0은자" in scene.margin_label.text and scene.margin_label.get_theme_color("font_color")==scene.INK,"break even")
	scene._toggle()
	check("방문객 기준 판매가" in scene.selected_label.text and "차익 +" in scene.margin_label.text,"visitor margin")
	scene.queue_free()
	await process_frame
	print("ShopScreen checks: %d, failures: %d" % [checks, failures])
	quit(0 if failures == 0 else 1)
