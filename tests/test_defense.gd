extends SceneTree

var shop := preload("res://scripts/shop_state.gd").new()
var joint
var b: Dictionary
var j: Dictionary
var h: Dictionary
var checks := 0
var failures := 0

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(label)

func setup(day: int = 6) -> void:
	shop.new_run(77,false)
	shop.day = day
	b = shop.people.baek
	j = shop.people.jang
	h = shop.people.hwa
	for p in shop.people.values():
		p.stock = {}
		p.requests = []
		p.available = 11
		p.history.clear()
	j.stock.basic_sword_manual = 1
	j.injured = false
	for event in shop.activities.rules.events.values():
		event.chance = 0
	joint = shop.activities.joint
	joint.rules.care.chance = 100
	joint.rules.mentor.chance = 0

func close() -> void:
	shop.open_shop()
	while not shop.current.is_empty():
		shop.finish_visit()
func battle(baek: String, jang: String, medical: int, food: int, seed_value := 7) -> Dictionary:
	setup(9)
	b.rank = baek
	j.rank = jang
	h.rank = "명의"
	h.stock.hemostatic_powder = medical
	b.stock.rations = food
	shop.opened = true
	shop.next_day()
	shop.defense.rng.seed = seed_value
	return shop.start_defense()

func _initialize() -> void:
	var r := battle("초절정","삼류",0,0,2)
	check(r.conditions == ["A"] and r.ending == "costly" and r.civilians == "심각","A costly")
	check(r.roster.jang.ending == "sacrifice" and not j.alive and r.roster.baek.risk == 1,"victory before death")
	r = battle("이류","절정",0,6)
	check(r.conditions == ["B"] and r.ending == "victory" and r.roster.baek.ending == "star","B")
	r = battle("일류","일류",6,6)
	check(r.conditions == ["C"] and r.ending == "peace" and r.roster.hwa.ending == "healer","C")
	r = battle("일류","일류",5,2)
	check(not r.won and r.ending == "scarred" and r.roster.hwa.ending == "shortfall","below C")
	r = battle("절정","삼류",12,6)
	check(not r.won and r.ending == "hope" and r.civilians == "적음" and r.roster.hwa.ending == "master","no double count")
	r = battle("삼류","일류",0,0,0)
	check(r.ending == "fall" and r.roster.baek.ending == "last_sword","fall")
	r = battle("삼류","일류",0,0)
	check(r.roster.baek.ending == "late" and r.roster.jang.ending == "loyal","survivors")
	r = battle("화경","일류",11,3)
	check(r.conditions == ["A","B","C"] and r.civilians == "보통","all routes")
	r = battle("일류","일류",12,6,1)
	check(r.ending == "victory" and b.injury == "부상" and r.roster.baek.risk == 0,"new wound prevents peace")
	var frozen := r.duplicate(true)
	var state: int = shop.defense.rng.state
	check(shop.start_defense() == frozen and shop.defense.rng.state == state,"no reroll")
	var path := "user://test_defense.dat"
	check(shop.defense.save_result(path),"save")
	shop.new_run(77,false)
	check(shop.defense.result.is_empty() and shop.run_id != r.run_id and shop.people.baek.rank == "삼류","reset")
	check(shop.defense.load_result(path) and shop.defense.resolve() == frozen,"reload")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	for i in 3:
		var counts := [0,0,0]
		for roll in range(1,101):
			counts[["무사","부상","전사"].find(shop.defense.casualty(i,roll))] += 1
		check(counts == [[90,10,0],[70,25,5],[40,40,20]][i],"distribution")
	for i in 4:
		setup(9)
		h.rank = shop.activities.rules.paths.medical.ranks[i]
		h.stock = {"century_herb":4,"rations":2}
		j.stock.rations = 3
		joint.injure(h,10,"경상")
		shop.opened = true
		shop.next_day()
		r = shop.start_defense()
		check(r.medicine == 4*(i+1) and r.provisions == 5 and r.roster.hwa.damage == "","cap and medic")
	setup(9)
	shop.inventory = {"century_herb":8,"rations":9}
	h.stock = {"century_herb":4,"rations":6}
	joint.injure(h,10,"중상")
	b.activity = {"id":"retreat","end":10}
	j.activity = {"id":"mentor","end":11}
	shop.opened = true
	shop.next_day()
	shop.open_shop()
	check(not shop.opened and not shop.buy("rations") and not shop.expand_warehouse() and not shop.next_day(),"lock")
	r = shop.start_defense()
	check(r.absent.size() == 3 and r.absent.baek.contains("폐관") and r.medicine == 0 and r.provisions == 0,"absent and warehouse")
	check(r.roster.baek.ending == "dream" and r.roster.jang.ending == "retired" and r.roster.jang.damage == "","absentee endings")
	setup(8)
	joint.rules.mentor.chance = 100
	close()
	j.activity.success = 100
	j.activity.growth = 100
	shop.activities.rules.growth_limit = 100
	shop.next_day()
	close()
	shop.next_day()
	shop.defense.rng.seed = 7
	r = shop.start_defense()
	check(r.day == 10 and r.roster.baek.rank == "이류" and r.roster.jang.ending == "teacher","day nine growth")
	setup(9)
	j.rank = "절정"
	j.history.append({"id":"heal"})
	b.alive = false
	h.stock.wound_medicine = 2
	j.injured = false
	shop.opened = true
	shop.next_day()
	shop.defense.rng.seed = 7
	r = shop.start_defense()
	check(r.absent.baek == "사망" and not r.won and r.roster.jang.ending == "returned","recovered fighter alone")
	setup(9)
	j.injured = true
	h.stock.wound_medicine = 3
	close()
	shop.next_day()
	r = shop.start_defense()
	check(h.stock.wound_medicine == 1 and r.medicine == 0 and r.absent.has("hwa"),"unfinished care")
	print("Defense checks: %d, failures: %d" % [checks,failures])
	quit(0 if failures == 0 else 1)
