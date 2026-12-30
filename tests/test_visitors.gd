extends SceneTree

var s := preload("res://scripts/shop_state.gd").new()
var checks := 0
var failures := 0

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(label)

func meet(id: String, need: String) -> void:
	for n in range(100):
		s.new_run(n,null,10)
		s.open_shop()
		while not s.current.is_empty():
			if s.current.id == id and s.needs().has(need):
				return
			s.finish_visit()
	check(false, "missing fixture " + id)
	quit(1)

func snapshot() -> Array:
	return [s.inventory, s.silver, s.people].duplicate(true)

func blocked(action: String, item: String) -> void:
	var before := snapshot()
	check(s.trade(action, item) != "" and before == snapshot(), "atomic rejection " + action + item)

func _initialize() -> void:
	for seed_value in range(20):
		s.new_run(seed_value,false)
		while not s.invasion_reached():
			check(not s.next_day(), "must open")
			s.open_shop()
			var seen := []
			while not s.current.is_empty():
				var v := s.current
				check(not seen.has(v.id) and not s.next_day(), "unique and cannot skip")
				seen.append(v.id)
				if v.visits.size() > 1:
					check(s.day - v.visits[-2].day >= 2 or (s.visit.urgent and (v.id == "baek" or (v.id == "jang" and s.story.waiting()))), "cooldown")
				else:
					check(v.favor == 20 and s.relationship() == "경계", "first meeting")
				s.finish_visit()
			check(seen.size() == s.total and s.total <= 3, "visitor cap")
			check(s.next_day(), "advance")
		s.open_shop()
		check(s.current.is_empty(), "invasion lock")

	meet("baek", "iron_sword")
	var price := s.visitor_price("iron_sword")
	s.current.silver = price-1
	blocked("sale", "iron_sword")
	blocked("sale", "hemostatic_powder")
	s.current.silver = price+10
	check(s.trade("sale", "iron_sword") == "", "sale")
	check(s.silver == 300+price and s.current.silver == 10 and s.current.stock.iron_sword == 1 and not s.inventory.has("iron_sword"), "both ledgers")
	check(s.current.favor == 27 and s.needs().is_empty(), "scaled sale")
	s.inventory.iron_sword = 1
	check(s.trade("gift", "iron_sword") == "" and s.current.favor == 27, "no duplicate reward")
	check(s.trade("gift", "rations") == "" and s.current.favor == 30, "useful")
	check(s.trade("gift", "cotton_armor") == "" and s.current.favor == 30, "once per visit")
	check(s.silver == 300+price and s.current.silver == 10, "free gifts")
	s.adjust_favor(-5)
	check(s.current.favor == 28, "truncate negative")
	s.adjust_favor(100)
	check(s.current.favor == 100 and s.relationship() == "은인", "cap")
	s.adjust_favor(-300)
	check(s.current.favor == 0 and s.relationship() == "경계", "floor")

	meet("hwa", "hemostatic_powder")
	s.inventory = {"iron_sword":11,"hemostatic_powder":3}
	blocked("swap", "hemostatic_powder")
	s.inventory.iron_sword -= 1
	var qty: int = s.current.stock.hemostatic_powder
	check(s.trade("swap", "hemostatic_powder") == "", "swap")
	check(s.inventory.rations == 1 and s.inventory.hemostatic_powder == 2 and s.current.stock.rations == 0 and s.current.stock.hemostatic_powder == qty + 1, "swap stocks")
	check(s.silver == 300 and s.current.favor == (25 if qty == 2 else 20), "swap reward")
	blocked("sale", "rations")
	blocked("swap", "hemostatic_powder")

	meet("jang", "wound_medicine")
	s.decline()
	check(s.current.favor == 20 and s.visit.offer.is_empty(), "decline")
	s.inventory.wound_medicine = 2
	check(s.trade("gift", "wound_medicine") == "" and s.current.favor == 20 and s.needs().wound_medicine == 1, "partial")
	check(s.trade("gift", "wound_medicine") == "" and s.current.favor == 30 and s.current.resolved.size() == 1, "complete once")
	s.adjust_favor(-5)
	check(s.current.favor == 23 and s.visit.trades.size() == 2, "jang loss and history")
	meet("baek", "iron_sword")
	check(s.trade("gift", "iron_sword") == "" and s.current.favor == 35, "gift multiplier")
	meet("hwa", "hemostatic_powder")
	s.inventory.wound_medicine = 1
	s.trade("gift", "wound_medicine")
	while s.needs().has("hemostatic_powder"):
		s.trade("gift", "hemostatic_powder")
	check(s.needs().is_empty(), "already supplied next request")
	meet("jang", "wound_medicine")
	s.inventory.century_herb = 1
	check(s.trade("gift", "century_herb") == "" and not s.needs().has("wound_medicine"), "alternative treatment supply")
	print("Visitors checks: %d, failures: %d" % [checks, failures])
	quit(0 if failures == 0 else 1)
