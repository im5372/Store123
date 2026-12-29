extends SceneTree
const Journey = preload("res://scripts/journey.gd")
var checks := 0
var failures := 0
var folder := "user://journey-test-%s" % Time.get_ticks_usec()

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(label)

func make_slot() -> Journey:
	var slot := Journey.new()
	slot.directory = folder
	return slot

func step(s) -> void:
	if not s.opened:
		s.open_shop()
	elif not s.current.is_empty():
		if s.visit.trades.is_empty():
			for item in s.needs():
				if s.inventory.get(item,0)>0 and s.trade("gift",item)=="":
					return
		s.finish_visit()
	else:
		s.next_day()

func compare(seed_value: int) -> void:
	var control := Journey.new()
	control.state = Journey.Shop.new()
	control.state.new_run(seed_value)
	var run := make_slot()
	run.resume()
	check(run.start(seed_value),"initial save")
	control.generation = run.generation
	# Defense gets its deterministic seed on invasion morning. Align the unused initial stream.
	control.state.defense.rng.seed = run.state.defense.rng.seed
	control.state.defense.rng.state = run.state.defense.rng.state
	control.state.run_id = run.state.run_id
	while not control.state.invasion_reached():
		step(control.state)
		step(run.state)
		check(run.save(),"autosave")
		run = make_slot()
		if not run.resume():
			check(false,"resume seed %d day %d" % [seed_value,control.state.day])
			return
		if run.snapshot() != control.snapshot():
			for name in Journey.FIELDS:
				for key in Journey.FIELDS[name]:
					if run.snapshot().systems[name][key] != control.snapshot().systems[name][key]:
						print("different ",name," ",key," day ",control.state.day)
			check(false,"replay diverged")
			return
		check(true,"same states including RNG")
	check(run.state.start_defense() == control.state.start_defense(),"same outcome")
	check(run.save() and not make_slot().resume(),"no continue after defense")

func links() -> void:
	var slot := make_slot()
	slot.resume()
	slot.start(3,"none",false)
	var s = slot.state
	s.open_shop()
	check(s.current.id=="jang" and s.needs().wound_medicine == 2,"initial request")
	s.supplier_stock.wound_medicine = 1
	s.buy("wound_medicine")
	s.trade("gift","wound_medicine")
	s.decline()
	s.expand_warehouse()
	s.set_interest("saber")
	check(slot.save() and slot.resume(),"resume partial supply")
	s = slot.state
	check(s.visit.declined and s.visit.offer.is_empty() and s.interest_id=="saber" and s.warehouse_level==1,"decline and economy")
	check(is_same(s.current,s.people.jang) and is_same(s.visit,s.current.visits.back()),"live visit")
	var request = s.current.requests.front()
	check(is_same(request,s.story.requests[request.uid-1]) and s.needs().wound_medicine==1,"shared partial request")
	var lobby = preload("res://scripts/lobby.gd").new()
	lobby._collect(s)
	check(lobby.requests.size()==1 and "금창약 ×1" in lobby.requests.jang and lobby.news.is_empty(),"only known needs")
	lobby.free()
	s.inventory.wound_medicine = 1
	s.trade("gift","wound_medicine")
	check(request.state=="물품 확보" and "금창약" not in s.journal.entries.jang.need,"resolved")
	s.people.hwa.stock = {}
	s.activities.joint.injure(s.people.baek,s.day,"중상")
	s.story.sync_patients(s)
	slot.save()
	check(slot.resume(),"care restored")
	s = slot.state
	var plan = s.story.care.plans.baek
	check(is_same(plan,s.story.chains[plan.id]) and is_same(plan.request,s.people.baek.care_request),"live patient plan")
	check(is_same(plan.request,s.story.requests[plan.request.uid-1]),"request ledger")
	s.activities.joint.recover(s.people.baek)
	s.story.sync_patients(s)
	check(plan.request.state=="해결","recovery propagates")
	s.day = 6
	s.world.set_market(s)
	s.people.jang.stock.basic_sword_manual = 1
	s.story.promise(s)
	s.activities.joint.rules.care.chance = 0
	s.activities.joint.process_day(s)
	slot.save()
	check(slot.resume(),"load lesson")
	s = slot.state
	check(is_same(s.story.chain,s.story.chains[s.story.chain.id]),"shared chain")
	check(is_same(s.activities.joint.pending,s.people.jang.activity) and is_same(s.people.baek.activity,s.people.jang.activity),"shared schedule")
	s.day = 7
	s.world.set_market(s)
	s.activities.joint.process_day(s)
	check(s.story.chain.state in ["성공","실패"] and is_same(s.people.baek.history.back(),s.people.jang.history.back()),"single resolution")

func corrupt() -> void:
	var slot := make_slot()
	check(slot.resume(),"valid before corruption")
	var id = slot.state.run_id
	var index = slot.generation
	var file := folder.path_join("active_run.dat")
	var f := FileAccess.open(file,FileAccess.WRITE)
	f.store_string("truncated")
	f.close()
	check(slot.resume() and slot.recovered and slot.state.run_id==id,"recover valid backup")
	check(slot.save(),"repair")
	slot.directory = folder.path_join("not-created")
	check(not slot.start(4) and slot.state.run_id == id and slot.generation == index,"failed replacement")
	slot = make_slot()
	check(slot.resume() and slot.state.run_id==id and slot.generation==index,"preserve old slot")
	for suffix in ["",".bak"]:
		f = FileAccess.open(file+suffix,FileAccess.WRITE)
		f.store_string("broken")
		f.close()
	check(not slot.resume() and slot.state==null and slot.error!="","reject broken slot")
	check(slot.start(8) and slot.generation==index+1,"independent profile")

func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(folder)
	for n in [3,7,77]:
		compare(n)
	links()
	corrupt()
	for name in DirAccess.get_files_at(folder):
		DirAccess.remove_absolute(folder.path_join(name))
	DirAccess.remove_absolute(folder)
	print("Journey checks: %d, failures: %d" % [checks,failures])
	quit(0 if failures==0 else 1)
