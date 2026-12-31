extends RefCounted
const Chronicle = preload("res://scripts/chronicle.gd")
## Shop and daily visitor state.

const Activities = preload("res://scripts/activities.gd")
const Journal = preload("res://scripts/journal.gd")
const Defense = preload("res://scripts/defense.gd")
const Herbalist = preload("res://scripts/herbalist.gd")
var herbalist: Herbalist
const Swordsman = preload("res://scripts/swordsman.gd")
var swordsman: Swordsman
var economy := preload("res://scripts/economy.gd").new()
var defense: Defense
var run_id: String
var medical_contribution := 0
const World = preload("res://scripts/world_events.gd")
const Delivery = preload("res://scripts/delivery.gd")
var delivery := Delivery.new()
const Notebook = preload("res://scripts/notebook.gd")
var notebook := Notebook.new()
const Specials = preload("res://scripts/special_schedules.gd")
var specials := Specials.new()
var guild := preload("res://scripts/guild.gd").new()
var world: World
const Story = preload("res://scripts/story.gd")
var story: Story
var activities: Activities
var journal: Journal

var items: Array = []
var catalog: Dictionary = {}
var config: Dictionary = {}
var default_days: int
var day: int = 1
var silver: int = 0
var warehouse_level: int = 0
var inventory: Dictionary = {}
# FIFO unit prices. Null marks an unpriced unit; absent queues are entirely unpriced.
var unit_costs := {}
var supplier_trades := []
var supplier_stock: Dictionary = {}
var new_today: Dictionary = {}
var interest_id: String = ""
var interest_checked_day: int = 1
var rng := RandomNumberGenerator.new()

func _init() -> void:
	items = JSON.parse_string(FileAccess.get_file_as_string("res://data/items.json"))
	config = JSON.parse_string(FileAccess.get_file_as_string("res://data/prototype.json"))
	default_days = int(config.invasion_day)
	for item in items:
		catalog[item.id] = item

var profiles: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/visitors.json"))
var rules: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/visitor_test.json"))
var people := {}
var priority := []
var queue := []
var current := {}
var opened := false
var total := 0
var visit := {}

func configure_cast(enabled: bool,five := false) -> void:
	if config.invasion_day==15:
		for spec in activities.rules.events.values():
			if spec.window[1]==9:
				spec.window[1] = int(config.invasion_day)-1
		activities.joint.rules.mentor.window[1] = int(config.invasion_day)-1
		for spec in story.special.specs.values():
			if spec.major=="invasion":
				spec.window[0] = 1-int(config.invasion_day)
		story.words.rules.field_report = story.words.rules.growth.duplicate(true)
	if five:
		swordsman = Swordsman.new()
		swordsman.configure(self)
	if enabled:
		herbalist = Herbalist.new()
		herbalist.configure(self)
	if config.invasion_day==15:
		for actor in profiles:
			story.words[actor].field_report = ["{account}"]

func new_run(seed_value: int = -1,with_soyeon = null,days := 0) -> void:
	# Legacy explicit booleans select the original three or the Soyeon four.
	var five := with_soyeon==null and "--soyeon" not in OS.get_cmdline_user_args()
	config.invasion_day = days if days>0 else (10 if not five or "--classic" in OS.get_cmdline_user_args() else default_days)
	if swordsman:
		profiles.erase("hayeon")
		swordsman = null
	if herbalist:
		profiles.erase("soyeon")
		items.erase(catalog.mountain_herb)
		catalog.erase("mountain_herb")
		economy = preload("res://scripts/economy.gd").new()
		herbalist = null
	if seed_value < 0:
		rng.randomize()
	else:
		rng.seed = seed_value
	run_id = "%s-%d-%d" % [Time.get_unix_time_from_system(),Time.get_ticks_usec(),get_instance_id()]
	defense = Defense.new()
	day = 1
	silver = int(config.initial_silver)
	warehouse_level = 0
	inventory = config.initial_inventory.duplicate(true)
	unit_costs = {}
	supplier_trades = []
	supplier_stock.clear()
	new_today.clear()
	interest_id = ""
	interest_checked_day = 1
	specials = Specials.new()
	restock()
	medical_contribution = 0
	journal = Journal.new()
	activities = Activities.new()
	story = Story.new()
	delivery = Delivery.new()
	configure_cast(with_soyeon!=false,five)
	_reset_people()
	if herbalist:
		people.soyeon.picked = {}
	story.setup(self)
	notebook = Notebook.new()
	guild = preload("res://scripts/guild.gd").new()
	world = World.new()
	activities.setup(self)
	world.setup(self)
	world.major.season.bind_story(self)
	for person in people.values():
		economy.initialize(person)
	activities.morning(self)
	world.morning(self)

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
	return day >= int(config.invasion_day) and (config.invasion_day!=15 or world.major.records.get("invasion",{}).get("actual",0)>0)

func next_day() -> bool:
	if invasion_reached() or not opened or not current.is_empty():
		return false
	if day==config.invasion_day:
		world.major.morning(self)
		defense.prepare(self)
		medical_contribution = defense.preparation.medicine
		return true
	day += 1
	opened = false
	world.morning(self)
	activities.reports.clear()
	delivery.morning(self)
	activities.morning(self)
	total = 0
	if not invasion_reached():
		restock()
	else:
		story.sync_patients(self)
		defense.prepare(self)
		medical_contribution = defense.preparation.medicine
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
	if invasion_reached():
		return
	new_today.clear()
	var pool := supplier_ids()
	var count := rng.randi_range(int(config.daily_supply_types_min), int(config.daily_supply_types_max))
	var picks: Array[String] = []
	# The selection day is day one of the seven-day window.
	if interest_id != "" and day - interest_checked_day >= int(config.interest_max_days) - 1:
		picks.append(interest_id)
		pool.erase(interest_id)
	while picks.size() < count and not pool.is_empty():
		var tickets := pool.duplicate()
		for id in config.priority_stock:
			if id in pool:
				tickets.append(id)
		var selected: String = tickets[rng.randi_range(0,tickets.size()-1)]
		pool.erase(selected)
		picks.append(selected)
	for item_id in picks:
		add_supply(item_id)
	specials.morning(self)

func add_supply(item_id: String) -> void:
	var qty := int(config.supplier_stackable_quantity) if int(catalog[item_id].stack_limit) > 1 else int(config.supplier_single_quantity)
	new_today[item_id] = qty
	supplier_stock[item_id] = int(supplier_stock.get(item_id, 0)) + qty
	if item_id == interest_id:
		interest_checked_day = day

func supplier_quantity(item_id: String) -> int:
	return world.special_stock(item_id,day) if item_id == "century_herb" else int(supplier_stock.get(item_id,0))

func purchase_error(item_id: String, quantity: int = 1) -> String:
	if invasion_reached():
		return "운영 기간이 종료되었어."
	if quantity <= 0 or not catalog.has(item_id):
		return "올바른 물품과 수량을 선택해."
	var stock := supplier_quantity(item_id)
	if stock < quantity:
		return "공급상인의 재고가 부족해."
	var cost := world.price(self,item_id) * quantity
	if silver < cost:
		return "은자가 부족해."
	var after := inventory.duplicate()
	after[item_id] = int(after.get(item_id, 0)) + quantity
	if slots_used(after) > capacity():
		return "창고에 빈 칸이 부족해."
	return ""

func _receive_units(id: String,quantity: int,unit = null) -> void:
	if unit == null and not unit_costs.has(id):
		return
	var costs: Array = unit_costs.get_or_add(id,[])
	# Initial stock, legacy saves and family perks have no known purchase cost.
	costs.resize(int(inventory.get(id,0)))
	for i in quantity:
		costs.append(unit)

func _issue_units(id: String,quantity: int) -> void:
	if not unit_costs.has(id):
		return
	var costs: Array = unit_costs[id]
	if quantity >= costs.size():
		unit_costs.erase(id)
	else:
		unit_costs[id] = costs.slice(quantity)

func visitor_price(id: String) -> int:
	return world.adjusted(self,id,int(catalog[id].sell_price))

func sale_info(id: String,supplier: bool) -> Dictionary:
	var paid := 0
	var total := 0
	for unit in unit_costs.get(id,[]):
		if unit != null:
			paid += 1
			total += unit
	var base := world.resale_from(int(catalog[id].buy_price)) if supplier else int(catalog[id].sell_price)
	var current_price := world.resale(self,id) if supplier else visitor_price(id)
	return {"base":base,"price":current_price,"paid":paid,
		"average":float(total)/paid if paid else null,
		"margin":float(current_price*paid-total)/paid if paid else null}

func buy(item_id: String, quantity: int = 1) -> bool:
	if purchase_error(item_id, quantity) != "":
		return false
	var unit := world.price(self,item_id)
	silver -= unit * quantity
	_receive_units(item_id,quantity,unit)
	inventory[item_id] = int(inventory.get(item_id, 0)) + quantity
	if item_id == "century_herb":
		world.events.herbs.special_stock -= quantity
	else:
		supplier_stock[item_id] = int(supplier_stock[item_id]) - quantity
	_supplier_trade("buy",item_id,quantity,unit)
	notebook.record(self,"acquire","",item_id,quantity)
	return true

func sell_to_supplier(item_id: String,quantity := 1) -> bool:
	if invasion_reached() or (opened and current.is_empty()) or not catalog.has(item_id):
		return false
	if quantity<=0 or inventory.get(item_id,0)<quantity:
		return false
	var unit := world.resale(self,item_id)
	var basis := fifo_cost(item_id,quantity)
	_issue_units(item_id,quantity)
	inventory[item_id] -= quantity
	if inventory[item_id]==0:
		inventory.erase(item_id)
	if catalog[item_id].supplier_eligible:
		supplier_stock[item_id] = int(supplier_stock.get(item_id,0))+quantity
	silver += unit*quantity
	_supplier_trade("sell",item_id,quantity,unit)
	supplier_trades.back().merge(basis)
	return true

func _supplier_trade(action: String,id: String,quantity: int,unit: int) -> void:
	var sequence := 0
	for entry in journal.entries.values():
		sequence += entry.lines.size()
	supplier_trades.append({"day":day,"item":id,"name":catalog[id].name,"quantity":quantity,
		"action":action,"unit":unit,"total":unit*quantity,"balance":silver,"sequence":sequence})
	if not current.is_empty():
		_propose()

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

func _reset_people() -> void:
	opened = false
	total = 0
	queue.clear()
	current = {}
	visit = {}
	people.clear()
	for id in profiles:
		var p: Dictionary = profiles[id]
		var stock: Dictionary = rules.barter_stock.get(id, {}).duplicate()
		var chances: Dictionary = rules.initial_percent.get(id, {}).duplicate()
		chances.merge(p.get("initial", {}), true)
		for item in chances:
			if rng.randi_range(1, 100) <= chances[item]:
				stock[item] = 1
		for item in p.get("stock", {}):
			var bounds: Array = p.stock[item]
			stock[item] = rng.randi_range(bounds[0], bounds[1])
		var injured := rng.randi_range(1, 100) <= int(p.get("injury", 0))
		var requests := []
		for request in p.requests:
			if request.get("injured_only", false) and not injured:
				continue
			if not _missing(request, stock).is_empty():
				requests.append(request)
		people[id] = {
			"id":id, "rank":p.rank, "stock":stock, "injured":injured,
			"silver":rng.randi_range(p.silver[0], p.silver[1]), "favor":20,
			"requests":requests, "resolved":[], "visits":[], "available":1
		}

func _missing(request: Dictionary, stock: Dictionary) -> Dictionary:
	var result := {}
	for item in request.options:
		var amount := int(request.options[item]) - int(stock.get(item, 0))
		if amount <= 0:
			return {}
		result[item] = amount
	return result

func needs() -> Dictionary:
	if current.is_empty() or current.requests.is_empty():
		return {}
	return _missing(current.requests[0], current.stock)

func open_shop() -> void:
	if opened or invasion_reached():
		return
	story.sync_patients(self)
	if herbalist:
		herbalist.request(self)
	world.major.season.requests(self)
	story.prepare_work(self)
	opened = true
	var roll := rng.randi_range(1, 100)
	var target := 2 if roll <= 20 else (3 if roll <= 80 else 4)
	var weights := {}
	if activities.needs_priority_visit(people.baek, day):
		queue.append("baek")
	if story.waiting() and not activities.busy(people.jang,day) and not story.chain.get("asked",false):
		queue.append("jang")
	priority = queue.duplicate()
	specials.assign(self,target)
	story.special.reserve(self,target)
	for id in people:
		var person: Dictionary = people[id]
		if id in queue or person.available > day or activities.busy(person, day):
			continue
		if story.purposes(self,person).is_empty():
			continue
		var weight := int(rules.new_weight) if person.visits.is_empty() else day - int(person.visits.back().day)
		weights[id] = weight + int(person.favor / 20.0) + (0 if person.requests.is_empty() else int(rules.need_bonus))
	while queue.size() < target and not weights.is_empty():
		var index := rng.rand_weighted(PackedFloat32Array(weights.values()))
		var id: String = weights.keys()[index]
		queue.append(id)
		weights.erase(id)
	story.special.fill_vacancy(self,target)
	total = queue.size()
	_receive()

func _receive() -> void:
	current = {}
	visit = {}
	if queue.is_empty():
		activities.close_day(self)
		specials.finish(self)
		Chronicle.seal(self)
		return
	current = people[queue.pop_front()]
	current.available = day + rng.randi_range(rules.return_days[0], rules.return_days[1])
	visit = {"day":day, "trades":[], "bonus":false, "received":{}, "sent":{}, "offer":{}, "declined":false}
	if current.id == "jang" and story.waiting():
		story.chain.asked = true
	visit.urgent = current.id in priority
	visit.purposes = story.purposes(self,current)
	specials.visited(self,current.id)
	current.visits.append(visit)
	journal.meet(self)
	story.special.begin(self)
	story.speak(self)
	world.major.hear_visit(self)
	current.equipment = economy.equipment(current)
	journal.entries[current.id].equipment = current.equipment.duplicate(true)
	_propose()

func visit_speech() -> Array:
	var speech: Array = visit.lines.duplicate()
	if visit.get("ask","") != "":
		speech.append(visit.ask)
	var scene: Dictionary = story.episodes.get(visit.get("scene",""),{})
	if not scene.is_empty() and not scene.get("inline",false) and (visit.trades.is_empty() or story.special.waiting(self) or scene.has("reply")):
		if story.special.waiting(self):
			speech = [speech.front()] if current.visits.size()==1 and not speech.is_empty() else []
		speech.append(scene.get("reply",scene.text))
	return speech

func finish_visit() -> void:
	if story.special.waiting(self) and not story.special.answer(self,""):
		return
	if not current.is_empty():
		_receive()

func _propose() -> void:
	visit.offer = {}
	if visit.declined:
		return
	visit.offer = offer_for(current,visit.sent,not visit.received.has("century_herb"))
	var give: String = visit.offer.get("give","")
	if visit.received.has(give) and inventory.get(give,0)<=visit.received[give]:
		visit.offer = {}

# Only unspent autonomous loot is eligible. Keep medicine for patients and research.
func _spare_herb(p: Dictionary, sent: Dictionary) -> bool:
	var count := int(p.stock.get("century_herb",0)) - int(sent.get("century_herb",0))
	if count <= 0 or p.herb_loot <= 0 or p.injured or not p.activity.is_empty():
		return false
	for r in p.requests:
		if r.options.has("century_herb"):
			return false
	if p.id == "hwa":
		for plan in story.care.plans.values():
			if plan.options.has("century_herb"):
				count -= 1
		var study: Dictionary = activities.plan(p,"study",day)
		count -= int(study.get("cost",{}).get("century_herb",0))
	return count > 0

func offer_for(p: Dictionary, sent: Dictionary, allow_rare := true) -> Dictionary:
	if p.path=="gathering":
		return herbalist.offer(p,sent,allow_rare and _spare_herb(p,sent))
	if p.requests.is_empty():
		return economy.upgrade_offer(self,p,sent)
	var rare := allow_rare and _spare_herb(p,sent)
	for give in _missing(p.requests[0],p.stock):
		var spare := economy.spare(p,sent,give)
		if spare != "":
			return {"give":give,"take":spare}
		if rare and give != "century_herb" and hash([rng.seed,day,p.id]) % 2 == 0:
			return {"give":give,"take":"century_herb"}
		for take in rules.barter_stock.get(p.id, {}):
			if take == story.BOOK and not story.chain.is_empty():
				continue
			if take != give and p.stock.get(take, 0) > sent.get(take, 0) and economy.can_release(p,take,give):
				return {"give":give, "take":take}
		if rare and give != "century_herb":
			return {"give":give,"take":"century_herb"}
	return {}

func decline() -> void:
	if not current.is_empty() and not visit.offer.is_empty():
		visit.declined = true
		visit.offer = {}

func adjust_favor(base: int) -> void:
	_favor(current,base)

func _favor(p: Dictionary,base: int) -> void:
	var profile: Dictionary = profiles[p.id]
	var change := int(base * float(profile.gain if base >= 0 else profile.loss))
	p.favor = clampi(p.favor + change, 0, 100)

func tier(favor: int) -> int:
	return 0 if favor < 40 else (1 if favor < 80 else 2)

func relationship() -> String:
	return story.words.relations[tier(current.favor)].name

func tradeable(item: String) -> int:
	if current.is_empty() or not catalog.has(item):
		return 0
	return maxi(0,int(inventory.get(item,0))-int(visit.received.get(item,0)))

# The warehouse issues the oldest units first, including unpriced units.
func fifo_cost(item: String,count: int) -> Dictionary:
	var costs: Array = unit_costs.get(item,[])
	var known := 0
	var total := 0
	for i in mini(count,costs.size()):
		if costs[i]!=null:
			known += 1
			total += costs[i]
	return {"known":known,"cost":total if known else null}

func sale_margin(item: String,count: int,supplier: bool) -> Variant:
	var basis := fifo_cost(item,count)
	if count<1 or basis.known!=count:
		return null
	return sale_info(item,supplier).price*count-basis.cost

func supplier_limit(item: String,selling: bool) -> int:
	if not catalog.has(item) or invasion_reached() or (opened and current.is_empty()):
		return 0
	var held := int(inventory.get(item,0))
	if selling:
		return held
	var stack := int(catalog[item].stack_limit)
	var room := (capacity()-slots_used())*stack + posmod(-held,stack)
	return maxi(0,mini(supplier_quantity(item),mini(room,floori(float(silver)/world.price(self,item)))))

func supplier_preview(item: String,selling: bool,count: int) -> Dictionary:
	var limit := supplier_limit(item,selling)
	var unit := world.resale(self,item) if selling else world.price(self,item)
	var total := count*unit
	var after := inventory.duplicate()
	after[item] = int(after.get(item,0))+(-count if selling else count)
	var result := {"limit":limit,"unit":unit,"total":total,"balance":silver+(total if selling else -total),
		"slots":slots_used(after),"quantity":after[item],"error":""}
	if count<1 or count>limit:
		result.error = "보유 수량 부족" if selling else purchase_error(item,maxi(count,1))
	elif selling:
		result.merge(fifo_cost(item,count))
	return result

# Sales retain the known subset of a mixed FIFO issue. Older records lack this information.
func ledger() -> Dictionary:
	var rows := {}
	for source in ["supplier","visitor","all"]:
		rows[source] = {"today":{"spent":0,"income":0,"profit":0,"known":0,"unknown":0},
			"run":{"spent":0,"income":0,"profit":0,"known":0,"unknown":0}}
	for trade in supplier_trades:
		_add_entry(rows,"supplier",trade.day,trade,trade.unit,trade.quantity)
	for p in people.values():
		for v in p.visits:
			for trade in v.get("trades",[]):
				if trade.get("action")=="sale" and trade.has("price"):
					_add_entry(rows,"visitor",v.day,trade,trade.price,1)
	return rows

func _add_entry(rows: Dictionary,source: String,date: int,trade: Dictionary,unit: int,count: int) -> void:
	for key in [source,"all"]:
		for period in ["today","run"]:
			if period=="today" and date!=day:
				continue
			var row: Dictionary = rows[key][period]
			if trade.action=="buy":
				row.spent += unit*count
				continue
			row.income += unit*count
			var known := int(trade.get("known",0))
			row.unknown += count-known
			if known:
				row.known += known
				row.profit += unit*known-trade.cost

func trade_error(action: String,item: String,count := 1) -> String:
	if current.is_empty() or action not in ["sale","gift","swap"]:
		return "진행 중인 거래가 없어."
	if count<1 or count>tradeable(item):
		return "보유 수량 부족 또는 이번 방문에서 받은 물품이야."
	if action=="swap":
		if count!=1:
			return "교환은 제안한 한 쌍만 가능해."
		if visit.offer.get("give", "") != item:
			return "교환 제안과 맞지 않아."
		var take: String = visit.offer.take
		if not economy.can_release(current,take,item):
			return "사용 중인 장비는 교환할 수 없어."
		if take == "century_herb" and (visit.received.has(take) or not _spare_herb(current,visit.sent)):
			return "지금은 백년영초를 교환할 수 없어."
		if current.path=="gathering" and current.picked.get(take,0)<1:
			return "직접 채집한 약재가 부족해."
		if current.stock.get(take, 0) <= visit.sent.get(take, 0):
			return "교환할 소지품이 부족해."
		var after := inventory.duplicate()
		after[item] -= 1
		after[take] = int(after.get(take, 0)) + 1
		if slots_used(after) > capacity():
			return "창고에 빈 칸이 부족해."
	if action!="sale":
		return ""
	if current.silver<visitor_price(item)*count:
		return "방문객의 은자가 부족해."
	# Only stock affects the next unit's equipment and outstanding requests.
	var buyer := current.duplicate() if count>1 else current
	if count>1:
		buyer.stock = current.stock.duplicate()
	for index in count:
		var improving := economy.upgrade(buyer,item)
		var equipped := economy.equipment(buyer)
		var weapon: bool = item in economy.rules.weapon_value
		var armor: bool = item in economy.rules.armor
		if (weapon and item not in economy.rules.weapons.get(buyer.id,[])) or (armor and buyer.path not in ["martial","gathering"]):
			return "사용할 수 없는 장비야."
		if not improving and ((weapon and equipped.weapon!="") or (armor and equipped.armor!="")):
			return "이미 충분한 장비를 갖추고 있어."
		if pending_request(buyer,item).is_empty() and not improving and not weapon and (item not in profiles[buyer.id].useful or buyer.stock.get(item, 0) > 0):
			return "구매할 의사가 없어."
		if index+1<count and not (index==0 and activities.joint.can_aid(self,current,item)):
			buyer.stock[item] = int(buyer.stock.get(item,0))+1
	return ""

func trade(action: String,item: String,count := 1) -> String:
	var error := trade_error(action,item,count)
	if error!="":
		return error
	for i in count:
		_transfer(action,item)
	return ""

func _transfer(action: String,item: String) -> void:
	var request := pending_request(current,item)
	var price := visitor_price(item) if action=="sale" else 0
	var take: String = visit.offer.take if action=="swap" else ""
	var after := inventory.duplicate()
	after[item] -= 1
	if after[item]==0:
		after.erase(item)
	if take!="":
		after[take] = int(after.get(take,0))+1
	var old := economy.equipment(current)
	var basis := fifo_cost(item,1) if action=="sale" else {}
	_issue_units(item,1)
	if take != "":
		_receive_units(take,1)
	inventory = after
	silver += price
	current.silver -= price
	if take != "":
		current.stock[take] -= 1
		if current.path=="gathering":
			current.picked[take]-=1
		elif take != "century_herb" and not current.sources.get(take,[]).is_empty():
			current.sources[take].pop_front()
		if take == "century_herb":
			current.herb_loot -= 1
		visit.received[take] = int(visit.received.get(take, 0)) + 1
	# Both directions are locked by item type for the units just received.
	visit.sent[item] = int(visit.sent.get(item, 0)) + 1
	var record := receive_item(current,item,action,request,old,visit,take,price)
	record.merge(basis)
	visit.trades.append(record)
	if take!="":
		notebook.record(self,"acquire","",take)
	var solved: bool = record.solved
	journal.trade(self, record, solved)
	story.request_line(self)
	if solved:
		story.reaction(self,request)
	world.major.hear_visit(self)
	_propose()

func pending_request(p: Dictionary,item: String) -> Dictionary:
	var request := {}
	for pending in p.requests:
		if pending.get("state","") in ["해결","물품 확보","취소","종료"]:
			continue
		if _missing(pending, p.stock).has(item):
			request = pending
			break
	return request

# Shared receipt after validation. Transport has no visit, payment or barter.
func receive_item(p: Dictionary,item: String,action: String,request: Dictionary,old: Dictionary,allowance: Dictionary,take := "",price := 0,receipt := "") -> Dictionary:
	notebook.record(self,"support",p.id,item)
	var required := not request.is_empty()
	var useful: bool = item in profiles[p.id].useful
	var before: int = p.favor
	if allowance.has("trades"):
		receipt = "%s/visits/%d/trades/%d"%[p.id,p.visits.size()-1,allowance.trades.size()]
	var reward: int = activities.joint.aid(self,p,item,action,receipt)
	if reward>0:
		if action in ["gift","delivery"]:
			_favor(p,reward)
			allowance.bonus = true
		return {"action":action,"given":item,"taken":take,"price":price,"favor":p.favor-before,
			"solved":false,"acquired":false,"event":"aid","consumed":true,"day":day}
	if item==p.get("aid",{}).get("item","") or item==p.get("aid_thanks",""):
		useful = false
	p.stock[item] = int(p.stock.get(item,0))+1
	var solved := required and _missing(request, p.stock).is_empty()
	if required:
		story.progress(self,p,request)
	if solved:
		if request.get("kind","") == "" and not request.get("injured_only",false):
			request.state = "해결"
		p.requests.erase(request)
		p.resolved.append({"day":day, "request":request, "item":item})
		_favor(p,10 if action in ["gift","delivery"] else 5)
	elif not required and useful and action in ["gift","delivery"] and not allowance.bonus:
		allowance.bonus = true
		_favor(p,2)
	var record := {"action":action, "given":item, "taken":take, "price":price, "favor":p.favor - before,"solved":solved}
	record.event = request.get("event","")
	p.sources.get_or_add(item,[]).append({"day":day,"method":action,"item":item,"recipient":p.id,"event":record.event,"receipt":receipt})
	if p.id == "hwa":
		story.care.receive(self,record)
		if take != "" and take != "century_herb":
			story.care.consume(take,1)
	record.acquired = solved and request.state == "물품 확보"
	if solved and request.get("kind","") == "mentor":
		story.supplied(self,record)
	for pending in p.requests.duplicate():
		if _missing(pending,p.stock).is_empty():
			pending.state = "물품 확보"
			p.requests.erase(pending)
	if p.id == "hwa":
		story.sync_patients(self)
	economy.received(self,p,record,required,old)
	return record

func start_defense() -> Dictionary:
	if not invasion_reached():
		return {}
	if defense.result.is_empty():
		var report := defense.resolve()
		if report.is_empty():
			return {}
		world.major.finish(self,"invasion","승리" if report.won else "패배")
		report.major_events = world.major.records.duplicate(true)
		report.special_schedules = specials.records.duplicate(true)
		Chronicle.finale(self,report)
		for id in report.roster:
			var row: Dictionary = report.roster[id]
			if row.damage == "전사":
				people[id].alive = false
			elif row.damage == "부상":
				activities.joint.injure(people[id],day,"부상")
	return defense.result
