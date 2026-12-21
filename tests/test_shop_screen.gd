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
	for d in range(9):
		scene._on_next_day()
	check(scene.state.day == 10 and scene.next_button.disabled and scene.interest_select.disabled, "day ten operation lock")
	scene._on_reset()
	check(scene.state.day == 1 and scene.warehouse_grid.get_child_count() == 12 and not scene.next_button.disabled, "restart refreshes UI")
	scene.queue_free()
	await process_frame
	print("ShopScreen checks: %d, failures: %d" % [checks, failures])
	quit(0 if failures == 0 else 1)
