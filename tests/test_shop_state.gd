extends SceneTree

const ShopState = preload("res://scripts/shop_state.gd")
var failures := 0
var checks := 0

func check(condition: bool, label: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error("FAIL: " + label)

func advance(s) -> bool:
	s.open_shop()
	while not s.current.is_empty():
		s.finish_visit()
	return s.next_day()

func _initialize() -> void:
	var s := ShopState.new()
	s.new_run(12345)
	check(s.catalog.size() == 22, "22 items including mountain herb")
	check(s.day == 1 and s.silver == 300, "initial date and silver")
	check(s.capacity() == 12 and s.slots_used() == 5, "initial warehouse")
	check(s.inventory == s.config.initial_inventory, "initial items")
	check(s.warehouse_slots().size() == 12, "12 visible slots")
	check(s.slots_used({"iron_sword":3}) == 3, "three swords require three slots")
	check(s.slots_used({"hemostatic_powder":5}) == 1, "stack of five")
	check(s.slots_used({"hemostatic_powder":6}) == 2, "six requires two slots")
	check(s.slots_used({"century_herb":2,"small_elixir":2}) == 4, "rare and elixir nonstackable")
	check(s.new_today.size() >= 3 and s.new_today.size() <= 4, "daily unique kinds")
	for item_id in s.new_today:
		check(s.catalog[item_id].supplier_eligible, "regular supply eligibility")
	var old_stock := s.supplier_stock.duplicate()
	advance(s)
	for item_id in old_stock:
		check(int(s.supplier_stock.get(item_id,0)) >= int(old_stock[item_id]), "unbought stock persists")
	s.supplier_stock["iron_sword"] = 3
	var old_silver := s.silver
	var old_qty := int(s.inventory["iron_sword"])
	check(s.buy("iron_sword"), "valid buy")
	check(s.silver == old_silver - s.world.price(s,"iron_sword") and int(s.inventory["iron_sword"]) == old_qty + 1 and int(s.supplier_stock["iron_sword"]) == 2, "atomic debit, credit and stock")
	check(not s.buy("iron_sword", 3), "not enough stock")
	check(not s.buy("iron_sword", 0) and not s.buy("missing"), "invalid quantity and id")
	s.silver = 0
	var snapshot := s.inventory.duplicate()
	var supply_snapshot := s.supplier_stock.duplicate()
	check(not s.buy("iron_sword") and s.inventory == snapshot and s.supplier_stock == supply_snapshot and s.silver == 0, "insufficient silver leaves both states unchanged")
	check(advance(s) and s.silver == 0, "zero silver still continues")
	s.silver = 300
	s.inventory = {"iron_sword":11, "hemostatic_powder":4}
	s.supplier_stock["hemostatic_powder"] = 3
	s.supplier_stock["iron_sword"] = 3
	check(s.slots_used() == 12, "full warehouse")
	check(s.buy("hemostatic_powder"), "buy into existing stack when full")
	snapshot = s.inventory.duplicate()
	old_silver = s.silver
	supply_snapshot = s.supplier_stock.duplicate()
	check(not s.buy("hemostatic_powder") and not s.buy("iron_sword"), "capacity check")
	check(s.inventory == snapshot and s.silver == old_silver and s.supplier_stock == supply_snapshot, "failed purchase atomicity")
	s.silver = 800
	check(s.expand_warehouse() and s.capacity() == 16 and s.silver == 650, "first expansion")
	check(s.expand_warehouse() and s.capacity() == 20 and s.silver == 400, "second expansion")
	check(s.expand_warehouse() and s.capacity() == 24 and s.silver == 0, "third expansion")
	check(not s.expand_warehouse() and s.next_upgrade_cost() == -1, "warehouse cap")
	# Check the interest guarantee across 50 reproducible random runs.
	for n in range(50):
		s.new_run(n)
		check(s.set_interest("protective_talisman"), "valid interest")
		check(not s.set_interest("millennium_ginseng"), "rare interest rejected")
		var selected_day := s.day
		var seen := false
		for d in range(1,7):
			advance(s)
			if s.new_today.has("protective_talisman"):
				seen = true
		check(seen and s.day - selected_day <= 6, "7-day interest guarantee")
		for item_id in s.supplier_stock:
			check(s.catalog[item_id].supplier_eligible, "rare never enters regular supply")
		s.set_interest("protective_talisman")
		check(s.interest_checked_day <= s.day, "interest timer")
	s.new_run(42)
	while not s.invasion_reached():
		check(advance(s), "advance to invasion")
	check(s.day == s.config.invasion_day and not advance(s), "invasion date cap")
	check(not s.buy("iron_sword") and not s.expand_warehouse() and not s.set_interest("rations"), "invasion locks operations")
	s.new_run(42)
	check(s.day == 1 and s.silver == 300 and s.capacity() == 12 and s.slots_used() == 5 and s.interest_id == "", "reset")
	print("ShopState checks: %d, failures: %d" % [checks, failures])
	quit(0 if failures == 0 else 1)
