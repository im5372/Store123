extends SceneTree
const Journey = preload("res://scripts/journey.gd")
var s := Journey.Shop.new()
var checks := 0
var failures := 0

func check(ok: bool,label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(label)

func meet(id: String,stock: Dictionary,requests := []) -> Dictionary:
	s.new_run(77,null,10)
	var p: Dictionary = s.people[id]
	p.stock = stock.duplicate()
	p.requests = requests
	p.attempted.clear()
	p.erase("weapon_peak")
	s.economy.initialize(p)
	for r in requests:
		s.story.register(s,p,r)
	s.queue = [id]
	s.opened = true
	s._receive()
	return p

func gear() -> void:
	var b := meet("baek",{})
	for id in ["iron_sword","steel_sword","clear_sword","iron_sword","clear_sword","saber","cotton_armor","protective_armor","basic_sword_manual"]:
		s.inventory[id] = 1
		check(s.trade("gift",id)=="","equip "+id)
		check(b.progress=={"iron_sword":8,"steel_sword":16,"clear_sword":25}[b.equipment.weapon],"differential")
	check(b.equipment=={"weapon":"clear_sword","armor":"protective_armor","manual":"basic_sword_manual"},"best appropriate gear")
	check(b.stock.steel_sword==1 and b.stock.iron_sword==2 and b.stock.clear_sword==2,"old equipment retained")
	s.activities.rules.growth_limit = 100
	check(s.activities.grow(b,100) and b.weapon_peak==25,"peak survives growth")
	s.inventory.clear_sword = 1
	check(s.trade("gift","clear_sword")=="" and b.progress==0,"no duplicate across ranks")
	var j := meet("jang",{"iron_sword":1})
	s.inventory.saber = 1
	j.progress = 99.0
	check(j.equipment.weapon=="" and s.trade("gift","saber")=="" and j.equipment.weapon=="saber" and j.progress==100 and j.rank=="일류","no automatic rank")
	b = meet("baek",{"iron_sword":1,"steel_sword":1})
	s.activities.rules.events["break"].chance = 100
	s.day = 2
	s.activities.morning(s)
	check(b.stock.iron_sword==0 and b.equipment.weapon=="steel_sword" and b.progress==0 and b.weapon_peak==16,"break without grant")

func upgrades() -> void:
	for method in ["gift","sale","swap"]:
		var b := meet("baek",{"iron_sword":1})
		b.silver = 0
		s.inventory.erase("iron_sword")
		s.inventory.steel_sword = 1
		s._propose()
		check("장비 개선" in s.story.purposes(s,b) and s.visit.offer=={"give":"steel_sword","take":"iron_sword"},"upgrade proposed")
		check(s.trade("sale","steel_sword")!="" and b.progress==0 and b.stock.iron_sword==1,"poor buyer")
		b.silver = s.visitor_price("steel_sword")
		check(s.trade(method,"steel_sword")=="" and b.equipment.weapon=="steel_sword" and b.progress==8,"same growth "+method)
		check(b.stock.iron_sword==int(method!="swap") and b.silver==(0 if method=="sale" else s.visitor_price("steel_sword")),"settled "+method)
		if method=="swap":
			check(s.trade("gift","iron_sword")!="" and s.inventory.iron_sword==1,"received sword lock")
		s.inventory.steel_sword = 1
		b.silver = 500
		check(s.trade("sale","iron_sword")!="" and s.trade("sale","steel_sword")!="","no downgrade")
		s.visit.offer = {"take":"steel_sword","give":"iron_sword"}
		check(s.trade("swap","iron_sword")!="","protected weapon")
	var b := meet("baek",{"iron_sword":1})
	s.inventory.steel_sword = 1
	s._propose()
	s.decline()
	check(b.equipment.weapon=="iron_sword" and s.trade("swap","steel_sword")!="","decline")

func medicine() -> void:
	var h := meet("hwa",{},[{"options":{"wound_medicine":2},"line":"치료약"},{"options":{"wound_medicine":1},"line":"치료약"}])
	s.inventory.wound_medicine = 3
	for amount in [6,12,12]:
		check(s.trade("gift","wound_medicine")=="" and h.progress==amount,"only missing units")
	check(h.training.size()==2 and h.equipment.medicine.wound_medicine==3,"one record per needed unit")
	for item in ["hemostatic_powder","century_herb"]:
		h = meet("hwa",{},[{"options":{item:1},"line":"약재"}])
		s.inventory[item] = 1
		check(s.trade("gift",item)=="" and h.progress==(3 if item=="hemostatic_powder" else 15),"medicine "+item)

func earnings() -> void:
	for result in ["우승","입상","탈락","불참"]:
		var b := meet("baek",{"iron_sword":1})
		b.silver = 0
		s.inventory.erase("iron_sword")
		s.day = 5
		s.activities.tournament = {"result":"","weapon":"" if result=="불참" else "iron_sword","reason":""}
		s.activities.rules.tournament.weapons.iron_sword = [100 if result=="우승" else 0,100 if result=="입상" else 0,0]
		s.activities._contest(s,b)
		check(b.silver=={"우승":220,"입상":150,"탈락":0,"불참":0}[result],"prize "+result)
		if result=="입상":
			s.day = 6
			s.inventory.steel_sword = 1
			s.queue = ["baek"]
			s._receive()
			check(s.trade("sale","steel_sword")=="" and b.silver==150-s.visitor_price("steel_sword") and s.silver==300+s.visitor_price("steel_sword"),"earned money funds sale")
	for condition in ["경상","부상","중상","위독","옛 부상"]:
		var h := meet("hwa",{})
		var j: Dictionary = s.people.jang
		var prior: int = j.silver
		h.silver = 0
		var kind := "old_care" if condition=="옛 부상" else "care"
		var event := {"id":kind,"condition":condition,"actor":"hwa","target":"jang","key":"care","end":2,"result":"성공"}
		s.economy.treatment(s,event)
		s.day = 2
		event.result = "실패"
		s.economy.treatment(s,event)
		check(h.silver==0,"unfinished or failed")
		event.result = "성공"
		s.economy.treatment(s,event)
		s.economy.treatment(s,event)
		var bounds: Array = s.economy.rules.treatment["serious" if condition in ["중상","위독"] else kind]
		check(h.income.size()==1 and h.silver>=bounds[0] and h.silver<=bounds[1] and j.silver==prior,"external pay "+condition)
		check(s.journal.entries.hwa.lines.back().source=="수입","known income")

func save() -> void:
	var folder := "user://income-%d" % Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(folder)
	var slot := Journey.new()
	slot.directory = folder
	slot.start(3,"none",null,10)
	s = slot.state
	var b := meet("baek",{})
	s.inventory.steel_sword = 1
	s.trade("gift","steel_sword")
	s.economy.rules.commission.chance = 100
	s.activities.daily(s,b)
	check(b.income.size()==1 and b.income[0].amount in range(10,21),"small job")
	var snapshot := b.duplicate(true)
	check(slot.save() and slot.resume(),"resume")
	s = slot.state
	s.activities.daily(s,s.people.baek)
	check(s.people.baek==snapshot and s.current.weapon_peak==16,"same day locked")
	s.inventory.steel_sword = 1
	check(s.trade("gift","steel_sword")=="" and s.current.progress==snapshot.progress,"restored peak")
	for key in ["equipment","weapon_peak","income","last_job"]:
		s.current.erase(key)
	check(slot.save() and slot.resume() and slot.state.current.weapon_peak==16 and slot.state.current.income.is_empty(),"legacy save")
	for file in DirAccess.get_files_at(folder):
		DirAccess.remove_absolute(folder.path_join(file))
	DirAccess.remove_absolute(folder)

func _initialize() -> void:
	gear()
	upgrades()
	medicine()
	earnings()
	save()
	print("Economy checks: %d, failures: %d" % [checks,failures])
	quit(int(failures>0))
