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

func _run() -> void:
	var scene = MainScene.instantiate()
	root.add_child(scene)
	await process_frame
	scene.state.new_run(7)
	scene._refresh("test")
	await process_frame
	check(scene.warehouse_grid.get_child_count() == 12, "warehouse shows all slots")
	check("300" in scene.silver_label.text and "5 / 12" in scene.space_label.text, "initial header")
	check(scene.supplier_list.get_child_count() >= 3, "supplier shows initial stock")
	var item_id: String = scene.state.new_today.keys()[0]
	var old_silver: int = scene.state.silver
	scene._on_buy(item_id)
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
	scene.book_button.pressed.emit()
	check(scene.records.visible and not scene.body.visible and scene.page == visitor, "journal during visit")
	scene.book_button.pressed.emit()
	check(scene.body.visible and scene.state.current.id == visitor, "resume from journal")
	scene.toggle.pressed.emit()
	check(scene.supplier.visible and not scene.guest_panel.visible, "supplier during visit")
	scene.state.supplier_stock.rations = 1
	scene._on_buy("rations")
	scene.toggle.pressed.emit()
	check(scene.state.current.id == visitor and scene.guest_panel.visible and scene.state.inventory.rations == 4, "resume same visit")
	scene._show_item("rations")
	scene.actions.get_child(1).pressed.emit()
	check(scene.state.inventory.rations == 3 and scene.state.visit.trades.size() == 1, "gift button")
	scene._on_reset()
	for d in range(9):
		scene.next_button.pressed.emit()
		while not scene.state.current.is_empty():
			scene.next_button.pressed.emit()
		check(scene.records.visible and scene.state.activities.last_day == d + 1, "daily reports")
		var prior: int = scene.state.activities.rng.state
		scene.book_button.pressed.emit()
		scene.book_button.pressed.emit()
		check(prior == scene.state.activities.rng.state and scene.records.visible, "book cannot reroll")
		scene.next_button.pressed.emit()
	check(scene.state.day == 10 and scene.next_button.disabled and scene.interest_select.disabled, "day ten operation lock")
	check(scene.finale.visible and scene.finale.screen == "prepare","defense ready")
	var report = scene.state.start_defense().duplicate(true)
	scene.finale.action.pressed.emit()
	check(scene.finale.screen == "result","result")
	scene.finale.action.pressed.emit()
	check(scene.finale.screen == "stories","stories")
	scene.finale.action.pressed.emit()
	check(scene.state.defense.result == report,"unchanged")
	scene._on_reset()
	check(scene.state.day == 1 and scene.warehouse_grid.get_child_count() == 12 and not scene.next_button.disabled, "restart refreshes UI")
	scene.queue_free()
	await process_frame
	print("ShopScreen checks: %d, failures: %d" % [checks, failures])
	quit(0 if failures == 0 else 1)
