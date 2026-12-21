extends RefCounted
## Plain game state for the first prototype. No UI or NPC behavior here.

var items: Array = []
var catalog: Dictionary = {}
var config: Dictionary = {}
var day: int = 1
var silver: int = 0
var warehouse_level: int = 0
var inventory: Dictionary = {}
var supplier_stock: Dictionary = {}
var new_today: Dictionary = {}
var interest_id: String = ""
var interest_checked_day: int = 1
var rng := RandomNumberGenerator.new()

func _init() -> void:
	items = JSON.parse_string(FileAccess.get_file_as_string("res://data/items.json"))
	config = JSON.parse_string(FileAccess.get_file_as_string("res://data/prototype.json"))
	for item in items:
		catalog[item.id] = item

func new_run(seed_value: int = -1) -> void:
	if seed_value < 0:
		rng.randomize()
	else:
		rng.seed = seed_value
	day = 1
	silver = int(config.initial_silver)
	warehouse_level = 0
	inventory = config.initial_inventory.duplicate(true)
	supplier_stock.clear()
	new_today.clear()
	interest_id = ""
	interest_checked_day = 1
	restock()

func capacity() -> int:
	return int(config.warehouse_capacities[warehouse_level])

func slots_used(stock: Dictionary = inventory) -> int:
	var count := 0
	for item_id in stock:
		var qty := int(stock[item_id])
		if qty > 0 and catalog.has(item_id):
			count += ceili(float(qty) / int(catalog[item_id].stack_limit))
	return count

func invasion_reached() -> bool:
	return day >= int(config.invasion_day)

func next_day() -> bool:
	if invasion_reached():
		return false
	day += 1
	if not invasion_reached():
		restock()
	else:
		new_today.clear()
	return true

func supplier_ids() -> Array[String]:
	var result: Array[String] = []
	for item in items:
		if item.supplier_eligible:
			result.append(str(item.id))
	return result

func set_interest(item_id: String) -> bool:
	if invasion_reached():
		return false
	if item_id != "" and not supplier_ids().has(item_id):
		return false
	if interest_id != item_id:
		interest_id = item_id
		interest_checked_day = day
	return true

func restock() -> void:
	new_today.clear()
	var pool := supplier_ids()
	var count := rng.randi_range(int(config.daily_supply_types_min), int(config.daily_supply_types_max))
	var picks: Array[String] = []
	# The selection day is day one of the seven-day window.
	if interest_id != "" and day - interest_checked_day >= int(config.interest_max_days) - 1:
		picks.append(interest_id)
		pool.erase(interest_id)
	while picks.size() < count and not pool.is_empty():
		var index := rng.randi_range(0, pool.size() - 1)
		picks.append(pool.pop_at(index))
	for item_id in picks:
		var qty := int(config.supplier_stackable_quantity) if int(catalog[item_id].stack_limit) > 1 else int(config.supplier_single_quantity)
		new_today[item_id] = qty
		supplier_stock[item_id] = int(supplier_stock.get(item_id, 0)) + qty
		if item_id == interest_id:
			interest_checked_day = day

func purchase_error(item_id: String, quantity: int = 1) -> String:
	if invasion_reached():
		return "운영 기간이 종료되었어."
	if quantity <= 0 or not catalog.has(item_id):
		return "올바른 물품과 수량을 선택해."
	if int(supplier_stock.get(item_id, 0)) < quantity:
		return "공급상인의 재고가 부족해."
	var cost := int(catalog[item_id].buy_price) * quantity
	if silver < cost:
		return "은자가 부족해."
	var after := inventory.duplicate()
	after[item_id] = int(after.get(item_id, 0)) + quantity
	if slots_used(after) > capacity():
		return "창고에 빈 칸이 부족해."
	return ""

func buy(item_id: String, quantity: int = 1) -> bool:
	if purchase_error(item_id, quantity) != "":
		return false
	var cost := int(catalog[item_id].buy_price) * quantity
	silver -= cost
	inventory[item_id] = int(inventory.get(item_id, 0)) + quantity
	supplier_stock[item_id] = int(supplier_stock[item_id]) - quantity
	return true

func next_upgrade_cost() -> int:
	if warehouse_level >= config.upgrade_costs.size():
		return -1
	return int(config.upgrade_costs[warehouse_level])

func expand_warehouse() -> bool:
	var cost := next_upgrade_cost()
	if invasion_reached() or cost < 0 or silver < cost:
		return false
	silver -= cost
	warehouse_level += 1
	return true

func warehouse_slots() -> Array[Dictionary]:
	var slots: Array[Dictionary] = []
	for item in items:
		var item_id := str(item.id)
		var remaining := int(inventory.get(item_id, 0))
		while remaining > 0:
			var qty := mini(remaining, int(item.stack_limit))
			slots.append({"item_id": item_id, "quantity": qty})
			remaining -= qty
	while slots.size() < capacity():
		slots.append({})
	return slots
