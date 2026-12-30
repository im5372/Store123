extends SceneTree

const Shop = preload("res://scripts/shop_state.gd")
const RUNS := 2000
var shop := Shop.new()
var errors := 0

func verify(ok: bool, n: int, message: String) -> void:
	if not ok:
		errors += 1
		push_error("seed %d: %s" % [n, message])

func simulate(weapon: String) -> void:
	var counts := {"참가":0,"우승":0,"입상":0,"탈락":0,"불참":0,"성장":0,"지원":0,"정상 보유":0,"오불참":0}
	for n in range(RUNS):
		shop.new_run(n,null,10)
		var p: Dictionary = shop.people.baek
		var supported := false
		var request_day := 0
		# Standard initial stock for the control. In support arms, give one
		# test sword on the first encounter, even if he owns an iron sword.
		if weapon != "":
			shop.inventory[weapon] = 1
		for day in range(1,5):
			shop.open_shop()
			var seen := false
			while not shop.current.is_empty():
				if shop.current.id == "baek":
					verify(not seen, n, "duplicate visit")
					seen = true
					if shop.needs().has("iron_sword"):
						request_day = day
					if weapon != "" and not supported:
						supported = shop.trade("gift", weapon) == ""
						verify(supported, n, "gift failed")
						counts["지원"] += int(supported)
				shop.finish_visit()
			if day < 4:
				shop.next_day()
		var best := ""
		for sword in ["clear_sword","steel_sword","iron_sword"]:
			if p.stock.get(sword, 0) > 0:
				best = sword
				break
		verify(best != "" or (request_day > 0 and request_day >= shop.activities.broken_day), n, "no request")
		var eligible: bool = best != "" and p.activity.is_empty() and p.hurt_until < 5
		counts["정상 보유"] += int(eligible)
		var rank: String = p.rank
		shop.next_day()
		shop.open_shop()
		while not shop.current.is_empty():
			shop.finish_visit()
		var contest := shop.activities.tournament
		var entered: bool = contest.result != "불참"
		verify(eligible == entered and (not entered or contest.weapon == best), n, "qualification")
		counts["오불참"] += int(eligible and not entered)
		counts["참가"] += int(entered)
		counts[contest.result] += 1
		counts["성장"] += int(p.rank != rank)
	print("control" if weapon == "" else weapon, " n=", RUNS, " ", counts)

func _initialize() -> void:
	for weapon in ["","iron_sword","steel_sword","clear_sword"]:
		simulate(weapon)
	print("Simulation errors: ", errors)
	quit(1 if errors else 0)
