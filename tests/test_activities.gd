extends SceneTree

const Shop = preload("res://scripts/shop_state.gd")
var shop := Shop.new()
var checks := 0
var failures := 0

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(label)

func fixture(day: int, event: String = "") -> void:
	shop.new_run(7,false)
	shop.day = day
	shop.activities.joint.rules.care.chance = 0
	shop.activities.joint.rules.mentor.chance = 0
	shop.activities.joint.rules.injury_weights = {"경상":100}
	for id in shop.activities.rules.events:
		shop.activities.rules.events[id].chance = 100 if id == event else 0
	for person in shop.people.values():
		person.available = 11

func close() -> void:
	shop.open_shop()
	while not shop.current.is_empty():
		shop.finish_visit()

func contest() -> void:
	fixture(4)
	var expected := {"iron_sword":[15,45,40],"steel_sword":[25,50,25],"clear_sword":[40,50,10]}
	for weapon in expected:
		var counts := [0,0,0]
		for roll in range(1,101):
			var result := shop.activities.tournament_result(weapon, roll)
			counts[["우승","입상","탈락"].find(result)] += 1
		check(counts == expected[weapon], "distribution " + weapon)
		fixture(4)
		var b: Dictionary = shop.people.baek
		b.stock = {}
		b.available = 4
		shop.inventory[weapon] = 1
		shop.open_shop()
		check(shop.trade("gift", weapon) == "", "real support")
		close()
		shop.next_day()
		b.available = 5
		check(shop.activities.tournament.weapon == weapon, "morning qualification")
		shop.open_shop()
		check(shop.total == 0 and b.stock[weapon] == 1, "competing prevents visit")
		var snapshot := b.duplicate(true)
		var seed_before := shop.activities.rng.state
		shop.activities.close_day(shop)
		check(b == snapshot and shop.activities.rng.state == seed_before and b.history.size() == 1, "no replay")
		check(shop.activities.reports.size() >= 2, "known outcome")
	fixture(4)
	shop.people.baek.stock = {}
	close()
	shop.next_day()
	shop.people.baek.available = 5
	shop.open_shop()
	shop.trade("gift","iron_sword")
	close()
	check(shop.activities.tournament.result == "불참" and shop.activities.tournament.reason == "적합한 검 부족", "late weapon")
	fixture(4)
	shop.people.baek.stock = {"clear_sword":1}
	shop.people.baek.hurt_until = 5
	close()
	shop.next_day()
	close()
	check(shop.activities.tournament.result == "불참" and shop.people.baek.progress == 0 and shop.activities.tournament.reason == "부상", "injury")
	check(shop.activities.reports.size() == 1 and shop.journal.entries.is_empty(), "private")

func timing() -> void:
	fixture(1, "heal")
	var j: Dictionary = shop.people.jang
	j.injured = true
	j.stock = {"wound_medicine":2}
	check(shop.activities.plan(j,"heal",1).success == 50, "medicine rate")
	shop.activities.rules.events.heal.medicine.wound_medicine[1] = 100
	close()
	check(j.injured and j.stock.wound_medicine == 0 and j.activity.end == 2, "consume on start")
	shop.activities.close_day(shop)
	check(j.stock.wound_medicine == 0 and j.history.is_empty(), "once")
	shop.next_day()
	j.available = 2
	close()
	check(shop.total == 0 and not j.injured and j.activity.is_empty(), "completion evening")
	shop.next_day()
	shop.open_shop()
	check(shop.current.id == "jang" and shop.journal.entries.jang.lines[0].day == 3, "return without hidden history")
	fixture(9, "retreat")
	var b: Dictionary = shop.people.baek
	b.stock = {"great_elixir":1}
	close()
	check(b.activity.end == 11 and b.stock.great_elixir == 0, "three days")
	shop.next_day()
	close()
	shop.activities.close_day(shop)
	check(shop.day == 10 and b.history.is_empty() and b.rank == "삼류" and not shop.next_day(), "deadline")
	fixture(1,"break")
	b = shop.people.baek
	b.stock = {"iron_sword":1}
	b.requests = []
	close()
	shop.next_day()
	check(b.stock.iron_sword == 0 and b.requests.size() == 1, "broken sword request")
	b.stock.iron_sword = 1
	close()
	shop.next_day()
	check(b.stock.iron_sword == 1, "break once")
	fixture(6,"escort")
	b = shop.people.baek
	b.stock = {"steel_sword":1,"rations":1,"cotton_armor":1}
	close()
	check(b.activity.success == 75 and b.stock.rations == 0 and b.stock.steel_sword == 1, "escort bonuses")
	b.activity.success = 0
	shop.activities.rules.injury_chance = 110
	shop.next_day()
	close()
	check(b.progress == 5 and b.stock.cotton_armor == 1 and b.hurt_until == 8, "failure without pity")
	shop.next_day()
	b.available = 8
	close()
	check(shop.total == 0, "injury blocks visit")

func growth() -> void:
	fixture(1)
	var a := shop.activities
	var b: Dictionary = shop.people.baek
	var h: Dictionary = shop.people.hwa
	check(a.growth_chance(b,70) == 84 and a.growth_chance(shop.people.jang,60) == 48, "rank multipliers")
	for n in range(4):
		a.rules.growth_limit = 0.001
		a._growth(shop,b,40,{"id":"mentor"})
		check(b.progress == mini(100,(n+1)*40),"mentor progress")
	a.rules.growth_limit = 95
	check(a.growth_chance(b,70) == 95 and h.progress == 0, "cap and isolation")
	a.rules.growth_limit = 100
	check(a.grow(b,100) and b.rank == "이류" and b.progress == 0, "reset on growth")
	for rank in ["숙련 의원","명의","신의"]:
		check(a.grow(h,300) and h.rank == rank, "medical rank")
	check(not a.grow(h,300) and h.progress == 0, "max rank")
	fixture(5, "study")
	shop.activities.morning(shop)
	h = shop.people.hwa
	h.stock = {"hemostatic_powder":2}
	close()
	check(h.stock.hemostatic_powder == 1 and h.activity.growth == 60, "study cost")
	h.activity.success = 100
	h.activity.growth = 100
	shop.activities.rules.growth_limit = 100
	shop.next_day()
	close()
	check(h.rank == "숙련 의원" and h.stock.hemostatic_powder == 1, "study growth")

func journal() -> void:
	fixture(1,"gather")
	var h: Dictionary = shop.people.hwa
	h.available = 1
	shop.open_shop()
	shop.trade("gift", "rations")
	var entry: Dictionary = shop.journal.entries.hwa
	check(entry.lines[0].text == "첫 만남" and entry.lines.back().source == "선물", "journal visit gift")
	close()
	h.activity.success = 100
	shop.next_day()
	close()
	check(entry.lines.back().day == 2 and entry.lines.back().source == "소식", "dated activity")
	h.progress = 30
	shop.new_run(7,false)
	check(shop.journal.entries.is_empty() and shop.people.hwa.progress == 0 and shop.activities.last_day == 0, "restart")

func candidates() -> void:
	fixture(1, "saber")
	var j: Dictionary = shop.people.jang
	j.injured = true
	j.stock = {"saber":1, "century_herb":1}
	check(shop.activities.plan(j,"heal",1).success == 80, "herb treatment")
	close()
	check(j.activity.success == 60 and j.stock.saber == 1, "old wound and retained saber")
	check(shop.activities.plan(j,"heal",2).is_empty(), "one activity")
	fixture(6, "reunion")
	j = shop.people.jang
	var money: int = j.silver
	close()
	j.activity.success = 100
	shop.next_day()
	close()
	check(j.silver > money and j.history.back().id == "reunion", "reunion reward")
	fixture(1, "break")
	var b: Dictionary = shop.people.baek
	b.stock = {"iron_sword":1}
	b.requests = []
	b.available = 1
	close()
	shop.next_day()
	check("철검" in shop.journal.entries.baek.need, "new request after break")
	fixture(1, "gather")
	shop.people.jang.injured = false # Isolate gathering from the separate treatment request.
	var h: Dictionary = shop.people.hwa
	h.stock = {"hemostatic_powder":2,"wound_medicine":1}
	h.requests = [shop.profiles.hwa.requests[0]]
	h.available = 1
	shop.activities.rules.events.gather.loot = {"hemostatic_powder":1}
	close()
	h.activity.success = 100
	shop.next_day()
	close()
	check(shop.journal.entries.hwa.need == "없음" and h.requests.is_empty(), "self-supplied request")
	fixture(1, "heal")
	j = shop.people.jang
	j.stock = {"wound_medicine":2}
	j.requests = []
	j.injured = true
	close()
	j.activity.success = 0
	shop.next_day()
	close()
	check(j.injured and j.requests.size() == 1 and j.progress == 0, "failed treatment requires more medicine")

func preparation() -> void:
	for sword in ["iron_sword","steel_sword","clear_sword"]:
		fixture(4, "break")
		var p: Dictionary = shop.people.baek
		p.stock = {}
		p.requests = shop.profiles.baek.requests.duplicate(true)
		p.silver = 300
		shop.inventory[sword] = 1
		shop.open_shop()
		check(shop.current.id == "baek", "deadline priority")
		check(shop.trade("sale", sword) == "" and p.stock[sword] == 1, "sold sword")
		close()
		shop.next_day()
		check(shop.activities.tournament.weapon == sword, "sold weapon qualifies")
	fixture(1, "break")
	var b: Dictionary = shop.people.baek
	b.stock = {"iron_sword":1}
	b.requests = []
	b.available = 1
	close()
	check(b.stock.iron_sword == 1, "no evening break")
	b.available = 5
	shop.next_day()
	check(b.stock.iron_sword == 0 and not shop.opened, "morning break")
	shop.open_shop()
	check(shop.current.id == "baek" and shop.needs().has("iron_sword"), "emergency visit")
	check(shop.trade("gift","iron_sword") == "", "replacement")
	close()
	check(shop.total == 1 and b.visits.size() == 2, "one visit per day")
	fixture(1, "break")
	b = shop.people.baek
	b.stock = {"clear_sword":1,"iron_sword":1,"steel_sword":1}
	b.requests = []
	close()
	shop.next_day()
	check(b.stock.iron_sword == 0 and b.requests.is_empty(), "backup swords")
	while shop.day < 5:
		close()
		shop.next_day()
	check(shop.activities.tournament.weapon == "clear_sword", "best remaining weapon")
	fixture(3, "break")
	b = shop.people.baek
	b.stock = {"iron_sword":1}
	close()
	shop.next_day()
	check(b.stock.iron_sword == 1, "no morning break on day four")
	close()
	b.activity = {"id":"escort","end":6}
	shop.next_day()
	close()
	check(b.history.back().reason == "다른 활동 중", "busy reason")

func _initialize() -> void:
	preparation()
	candidates()
	contest()
	timing()
	growth()
	journal()
	print("Activities checks: %d, failures: %d" % [checks, failures])
	quit(0 if failures == 0 else 1)
