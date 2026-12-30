extends SceneTree

var s := preload("res://scripts/shop_state.gd").new()
var checks := 0
var failures := 0

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(label)


const Journey = preload("res://scripts/journey.gd")
var folder := "user://delivery-%d" % Time.get_ticks_usec()

func slot() -> Journey:
	var j := Journey.new()
	j.directory = folder
	return j

func _initialize() -> void:
	call_deferred("run")

func tomorrow() -> void:
	s.opened = true
	check(s.next_day(),"advance")

func known(id: String) -> void:
	s.world.events.clear()
	check(not s.guild.buy(s,"person",id).is_empty(),"guild contact")

func route(day: int,title: String) -> bool:
	var view := preload("res://scripts/route_data.gd").new()
	view.build(s)
	return view.days.get(day,[]).any(func(row):return row.title==title)

func normal() -> void:
	s.new_run(3,null,10)
	var d = s.delivery
	check(not d.dispatch(s,"jang","urgent",{"iron_sword":1}),"unknown recipient")
	known("jang")
	s.inventory = {"iron_sword":4,"wound_medicine":4}
	for bad in [{},{"iron_sword":0},{"iron_sword":-1},{"iron_sword":4},{"wound_medicine":5},{"x":1}]:
		check(not d.dispatch(s,"jang","standard",bad),"invalid cargo")
	check(s.silver==280 and s.inventory.iron_sword==4 and d.orders.is_empty(),"atomic rejection")
	s.silver = 9
	check(not d.dispatch(s,"jang","standard",{"iron_sword":1}),"fee")
	s.silver = 280
	var p = s.people.jang
	var before = p.favor
	var stock = p.stock.duplicate()
	s.activities.joint.injure(p,1,"중상")
	for method in ["standard","express","urgent"]:
		check(d.dispatch(s,"jang",method,{"iron_sword":1,"wound_medicine":1}),method)
	check(s.silver==220 and s.inventory=={"iron_sword":1,"wound_medicine":1},"one fee per trip")
	check(p.favor==before and p.stock==stock,"no early effects")
	check(route(1,"표행 출발") and route(2,"배송 중") and route(4,"수령 예정"),"schedule")
	for i in 3:
		tomorrow()
		var o = d.orders[2-i]
		check(o.received and o.arrival==s.day and not o.checked,"timely delivery to injured recipient")
		d.morning(s)
		check(p.stock.iron_sword==stock.get("iron_sword",0)+i+1,"once")
	check(route(4,"전달 완료") and not route(4,"수령 예정"),"actual arrival")
	check(not s.journal.entries.has("jang") and s.journal.ledger(s).jang.lines.filter(func(line):return line.source=="표국 배송").size()==3 and s.journal.ledger(s).jang.lines.any(func(line):return line.source=="치료"),"unmet ledger")
	check(d.acknowledge("jang") and not d.acknowledge("jang"),"thanks once")

func events() -> void:
	s.new_run(3,null,10)
	known("baek")
	s.day = 4
	var p = s.people.baek
	p.stock.clear()
	p.weapon_peak = 0
	s.inventory.steel_sword = 2
	var progress = p.progress
	check(s.delivery.dispatch(s,"baek","urgent",{"steel_sword":2}),"swords")
	check(p.progress==progress,"no early growth")
	tomorrow()
	check(s.activities.tournament.weapon=="steel_sword" and p.equipment.weapon=="steel_sword","before tournament")
	check(p.progress>progress and p.sources.steel_sword[0].day==5,"growth and provenance")
	known("jang")
	s.day = 6
	s.people.jang.stock.erase("basic_sword_manual")
	s.story.promise(s)
	check(s.delivery.dispatch(s,"jang","urgent",{"basic_sword_manual":1}),"manual")
	tomorrow()
	check(s.story.chain.support.method=="delivery" and s.story.chain.state=="준비 완료","mentor support")
	known("hwa")
	s.day = 9
	s.inventory.wound_medicine = 2
	check(not s.delivery.dispatch(s,"hwa","express",{"wound_medicine":1}),"deadline")
	var n = s.people.hwa.stock.get("wound_medicine",0)
	check(s.delivery.dispatch(s,"hwa","urgent",{"wound_medicine":2}),"last chance")
	tomorrow()
	check(s.defense.preparation.roster.hwa.stock.wound_medicine==n+2,"before defense")
	check(s.story.care.supplied.wound_medicine.back().method=="delivery","medicine source")
	check(s.start_defense().deliveries.size()==3,"final report")

func risk() -> void:
	var j := slot()
	check(j.start(3,"none",null,10),"new journey")
	s = j.state
	known("baek")
	s.world.schedule(s,"road",2)
	check(not s.delivery.warning(s,2),"hidden danger")
	s.guild.offer_day = 0
	s.guild.refresh(s)
	check(not s.guild.buy(s,"world","road").is_empty() and s.delivery.warning(s,2),"paid warning")
	s.delivery.rules.road = {"normal":0,"delay":100,"loss":0,"extra_days":1}
	check(s.delivery.dispatch(s,"baek","urgent",{"iron_sword":1}),"dispatch")
	tomorrow()
	check(route(2,"배송 지연") and route(3,"수령 예정"),"new date")
	check(j.save(),"save delayed")
	j = slot()
	check(j.resume(),"resume")
	s = j.state
	var o = s.delivery.orders[0]
	check(o.checked and o.risk=="지연" and o.eta==3,"saved decision")
	s.delivery.rules.road = {"normal":0,"delay":0,"loss":100,"extra_days":1}
	tomorrow()
	check(o.received and o.risk=="지연","no reroll")
	check(j.save() and j.resume() and j.state.delivery.orders[0].received,"saved receipt")
	check(j.start(4,"none",null,10) and j.state.delivery.orders.is_empty(),"new run reset")
	var old = j.snapshot()
	old.systems.erase("delivery")
	check(j._write("active_run.dat",j._pack(old,{"count":0})) and j.resume() and j.state.delivery.orders.is_empty(),"legacy")
	for lost in [true,false]:
		s.new_run(3,null,10)
		known("hwa")
		s.day = 9
		s.world.schedule(s,"road",10)
		s.delivery.rules.road = {"normal":0,"delay":0 if lost else 100,"loss":100 if lost else 0,"extra_days":1}
		var stock = s.people.hwa.stock.duplicate()
		check(s.delivery.dispatch(s,"hwa","urgent",{"hemostatic_powder":1}),"day 9")
		tomorrow()
		check(s.delivery.orders[0].status==("물품 분실" if lost else "미도착") and s.defense.preparation.roster.hwa.stock==stock,"invasion cutoff")

func returns() -> void:
	s.new_run(3,null,10)
	known("jang")
	s.inventory = {"wound_medicine":3}
	s.unit_costs = {"wound_medicine":[null,24,35]}
	s.people.jang.alive = false
	check(s.delivery.dispatch(s,"jang","urgent",{"wound_medicine":2}),"private death")
	var o = s.delivery.orders[0]
	check(o.costs.wound_medicine==[null,24] and s.unit_costs.wound_medicine==[35],"FIFO")
	s.inventory.wound_medicine = 0
	s.unit_costs.clear()
	s.inventory.iron_sword = s.capacity()
	tomorrow()
	check(o.pending and not s.delivery.recover(s,o.id) and "jang" not in s.delivery.recipients(s),"pending")
	s.inventory.clear()
	check(s.delivery.recover(s,o.id) and not s.delivery.recover(s,o.id),"reclaim once")
	check(s.inventory.wound_medicine==2 and s.unit_costs.wound_medicine==[null,24] and s.silver==250,"original costs, no refund")
	s.new_run(3,null,10)
	known("baek")
	s.people.baek.activity = {"id":"retreat","end":3}
	check(s.delivery.dispatch(s,"baek","urgent",{"rations":1}),"absent")
	tomorrow()
	check(s.delivery.orders[0].eta==4,"hold for retreat")

func medicine() -> void:
	s.new_run(3,null,10)
	known("hwa")
	s.people.hwa.stock.clear()
	s.people.hwa.requests.clear()
	s.people.jang.injured = false
	var joint = s.activities.joint
	joint.injure(s.people.baek,1,"중상")
	s.story.sync_patients(s)
	s.inventory.wound_medicine = 3
	for i in 3:
		check(s.delivery.dispatch(s,"hwa","urgent",{"wound_medicine":1}),"multiple packages")
	var favor = s.people.hwa.favor
	tomorrow()
	check(s.people.hwa.progress==6 and s.people.hwa.favor<=favor+12,"only one medicine request and one useful bonus")
	joint.rules.care.chance = 100
	joint._start(s)
	check(joint.pending.target=="baek" and s.people.hwa.stock.wound_medicine==2,"treatment consumed shipment")
	var chain = s.story.chains[joint.pending.key]
	check(chain.support.front().method=="delivery" and chain.support.front().day==2,"care provenance")
	joint.pending.success = 100
	joint._finish(s)
	check(s.people.baek.injury=="" and chain.result=="성공","care completed")

func press(parent: Node, caption: String) -> void:
	for b in parent.find_children("*","Button",true,false):
		if b.text==caption:
			b.pressed.emit()
			return
	check(false,"missing "+caption)

func screens() -> void:
	var j := slot()
	check(j.start(3,"none",null,10),"UI journey")
	s = j.state
	known("jang")
	var ui := preload("res://scenes/main.tscn").instantiate()
	ui.journey = j
	root.add_child(ui)
	await process_frame
	for mode in ["lobby","morning","guest","shopping"]:
		if mode=="morning":
			ui.lobby.enter.pressed.emit()
		elif mode=="guest":
			ui._advance()
		elif mode=="shopping":
			ui._toggle()
		var before := var_to_bytes(j.snapshot())
		press(ui.lobby if mode=="lobby" else ui.menu,"천하표국")
		var view = ui.get_child(-1)
		await process_frame
		check(view.find_child("Visitor",true,false).texture!=null and view.find_child("Background",true,false).texture!=null,"art")
		view._adjust("rations",1)
		view._preview()
		view.confirm.canceled.emit()
		view.confirm.hide()
		view._dispatch()
		check(before==var_to_bytes(j.snapshot()),"cancel")
		if mode=="guest":
			var who = s.current.id
			view._preview()
			view.confirm.confirmed.emit()
			view.confirm.hide()
			var copy := slot()
			check(copy.resume() and copy.state.delivery.orders==s.delivery.orders and copy.state.current.id==who and copy.state.visit==s.visit,"autosave in visit")
			before = var_to_bytes(j.snapshot())
		press(view,"표행 기록")
		press(view.history,"돌아가기")
		press(view,"강호인연록")
		ui.book_button.pressed.emit()
		check(view.visible,"journal return")
		press(view,"강호여정도")
		press(ui.get_child(-1),"돌아가기")
		await process_frame
		check(view.visible,"route return")
		press(view,"돌아가기")
		await process_frame
		check(before==var_to_bytes(j.snapshot()),"unchanged "+mode)
	ui.queue_free()
	await process_frame

func archive() -> void:
	var j := slot()
	check(j.start(9,"none",null,10),"full journey")
	s = j.state
	check(not s.guild.buy(s,"person","jang").is_empty(),"contact")
	check(s.delivery.dispatch(s,"jang","urgent",{"cotton_armor":1}),"armor")
	check(j.save() and j.resume(),"in transit")
	s = j.state
	while not s.invasion_reached():
		s.open_shop()
		while not s.current.is_empty():
			s.finish_visit()
		s.next_day()
	s.start_defense()
	check(j.save(),"record")
	var report: Dictionary = j._profile().history.back().report
	check(report.deliveries.size()==1 and report.deliveries.front().arrival==2,"archive delivery")
	var viewer := preload("res://scripts/archive_screen.gd").new()
	viewer.endings = s.defense.endings
	var lines := viewer.timeline(report)
	check(lines.filter(func(line): return "천하표국" in line).size()==2,"one dispatch and one receipt")
	viewer.free()

func run() -> void:
	DirAccess.make_dir_recursive_absolute(folder)
	normal()
	events()
	risk()
	returns()
	medicine()
	await screens()
	archive()
	for file in DirAccess.get_files_at(folder):
		DirAccess.remove_absolute(folder.path_join(file))
	DirAccess.remove_absolute(folder)
	print("Delivery checks: %d, failures: %d" % [checks,failures])
	quit(int(failures>0))
