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
var folder := "user://guild-%d" % Time.get_ticks_usec()

func slot() -> Journey:
	var j := Journey.new()
	j.directory = folder
	return j

func _initialize() -> void:
	call_deferred("run")

func press(parent: Node, caption: String) -> void:
	for b in parent.find_children("*","Button",true,false):
		if b.text==caption:
			b.pressed.emit()
			return
	check(false,"missing "+caption)

const Route = preload("res://scripts/route_data.gd")

func read_route() -> Route:
	var route := Route.new()
	route.build(s)
	return route

func play_to(target: int) -> void:
	while s.day<target:
		s.open_shop()
		while not s.current.is_empty():
			s.finish_visit()
		s.next_day()

func prices() -> void:
	s.new_run(3,null,10)
	play_to(4)
	var id := "wound_medicine"
	var sources := [s.rng,s.world.rng,s.activities.rng,s.activities.contest_rng,s.activities.joint.rng,s.story.rng]
	var streams := sources.map(func(r):return r.state)
	var r := s.guild.buy(s,"market",id)
	check(s.silver==270 and r.original.keys()==[5,6,7],"3 future trading days")
	check(s.guild.buy(s,"market",id).is_empty() and s.silver==270,"duplicate forecast")
	check(s.guild.forecast("iron_sword",4,"buy").is_empty(),"one item")
	check(read_route().days[5].size()==1 and not read_route().days.has(7),"forecast no event")
	check(streams==sources.map(func(rng):return rng.state) and s.day==4,"no rng or time")
	for day in [5,6,7]:
		play_to(day)
		check(s.world.quotes[day][id]==r.original[day],"exact including shortage "+str(day))
		check(not s.guild.forecast(id,s.day,"buy").has(day),"real replaces forecast")
	check(s.guild.buy(s,"market",id).original.keys()==[8,9],"truncated")
	play_to(8)
	check(s.guild.buy(s,"market",id).is_empty(),"already covered")
	play_to(9)
	check(s.guild.buy(s,"market","saber").is_empty(),"no day ten")
	play_to(10)
	check(s.guild.buy(s,"person","baek").is_empty(),"no sales during defense")
	s.new_run(3,null,10)
	play_to(4)
	r = s.guild.buy(s,"market",id)
	var original: Dictionary = r.original.duplicate(true)
	s.world.cancel(s,"shortage","해소")
	check(r.changed and r.original==original and r.quotes[5].buy<original[5].buy,"update without overwrite")
	play_to(5)
	check(s.world.quotes[5][id]==r.quotes[5],"cancellation reflected")

func people() -> void:
	s.new_run(3,false)
	var control := preload("res://scripts/shop_state.gd").new()
	control.new_run(3,false)
	var prior := var_to_bytes(s.people)
	var receipt := s.guild.buy(s,"person","jang")
	check(s.silver==280 and receipt.source=="개방" and "오래된 상처" in receipt.report.text,"status")
	check(prior==var_to_bytes(s.people) and s.journal.entries.is_empty(),"no discovery")
	var entry: Dictionary = s.journal.ledger(s).jang
	check(entry.role=="미조우" and not entry.has("favor") and not entry.has("equipment"),"limited")
	check(s.guild.buy(s,"person","jang").is_empty() and s.silver==280,"unchanged")
	s.open_shop()
	control.open_shop()
	check(s.current.id==control.current.id and s.queue==control.queue and s.visit.lines==control.visit.lines,"same visits")
	check(s.journal.entries.jang.lines[0].text=="첫 만남" and s.journal.ledger(s).jang.lines.size()>s.journal.entries.jang.lines.size(),"first meeting")
	s.people.jang.activity = {"id":"saber","start":1,"end":2}
	var update := s.guild.buy(s,"person","jang")
	check(not update.report.contactable and "도법 수련" in update.report.text and read_route().days.has(2),"confirmed activity")
	s.people.jang.alive = false
	check("사망" in s.guild.buy(s,"person","jang").report.text,"dead")
	s.silver = 19
	check(s.guild.buy(s,"person","hwa").is_empty() and s.silver==19,"insufficient")
	check(s.guild.buy(s,"person","invalid").is_empty(),"invalid")

func events() -> void:
	s.new_run(3,null,10)
	check(s.guild.buy(s,"rare","road").is_empty() and s.silver==300,"wrong offer")
	var before := s.guild.offers.duplicate()
	s.guild.refresh(s)
	check(before==s.guild.offers and "shortage" in before,"fixed")
	var r := s.guild.buy(s,"world","shortage")
	check(r.first==5 and r.last==7 and s.silver==270,"real dates")
	check(s.guild.buy(s,"world","shortage").is_empty(),"one event")
	for day in [5,6,7]:
		check(read_route().days[day].any(func(row):return row.origin=="개방" and row.first==5 and row.last==7),"band")
	play_to(5)
	check(r.status=="진행 중" and read_route().days[5].filter(func(row):return row.title=="약재 품귀").size()==1,"merge rumor")
	play_to(8)
	check(r.status=="종료","ended")
	s.new_run(3,null,10)
	s.guild.buy(s,"world","shortage")
	s.world.cancel(s,"shortage","수급 회복")
	check(s.guild.records[0].status=="취소" and not read_route().days.has(6),"cancel")
	s.new_run(3,null,10)
	s.world.events.clear()
	s.guild.offer_day = 0
	s.guild.refresh(s)
	check(s.guild.offers.is_empty() and s.guild.buy(s,"world","road").is_empty() and s.silver==300,"empty offers")
	s.world.schedule(s,"road",6)
	s.guild.offer_day = 0
	s.guild.refresh(s)
	var road := s.guild.buy(s,"world","road")
	check(road.title=="산길의 위험" and "면갑" in road.text and not "%" in road.text,"road conditions")
	var seen := false
	var hidden := false
	for seed_value in 150:
		s.new_run(seed_value,null,10)
		if not s.world.events.has("herbs"):
			check(not "herbs" in s.guild.offers,"no fake event")
		elif "herbs" in s.guild.offers:
			var stock := var_to_bytes([s.inventory,s.supplier_stock,s.world.events])
			check(s.guild.buy(s,"rare","herbs").cost==50 and s.silver==250,"rare")
			check(stock==var_to_bytes([s.inventory,s.supplier_stock,s.world.events]),"no granted loot")
			seen = true
		else:
			hidden = true
		if seen and hidden:
			break
	check(seen and hidden,"rare not guaranteed")

func run() -> void:
	prices()
	people()
	events()
	DirAccess.make_dir_recursive_absolute(folder)
	var j := slot()
	check(j.start(3,"none",null,10),"start")
	s = j.state
	var old := j.snapshot()
	old.systems.erase("guild")
	check(j._write("active_run.dat",j._pack(old,{"count":0})),"legacy")
	j = slot()
	check(j.resume() and j.state.guild.records.is_empty() and j.state.guild.offers==s.guild.offers,"legacy restore")
	s = j.state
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
		press(ui.lobby if mode=="lobby" else ui.menu,"개방")
		var view = ui.get_child(-1)
		await process_frame
		check(view.find_child("Visitor",true,false).texture!=null and view.find_child("Background",true,false).texture!=null,"art")
		if mode=="lobby":
			var path: String = s.guild.rules.art.actor
			s.guild.rules.art.actor = "res://absent.png"
			var art = view._art()
			check(not art.get_node("Visitor").visible and art.get_child(-1).visible,"art fallback")
			art.free()
			s.guild.rules.art.actor = path
			view.orders.person.pressed.emit()
			view.modal.hide()
			view.orders.market.pressed.emit()
			view.modal.hide()
			view._request("world","shortage")
			view.modal.hide()
			var copy := slot()
			check(copy.resume() and copy.state.guild.records==s.guild.records and copy.state.silver==220 and copy.state.guild.offers==s.guild.offers,"autosave")
			before = var_to_bytes(j.snapshot())
			view.orders.person.pressed.emit()
			view.modal.hide()
		press(view,"강호인연록")
		if mode=="lobby":
			check(ui.records.find_children("*","TextureRect",true,false).all(func(t):return not t.texture is AtlasTexture) and ui.records.find_children("*","Button",true,false).all(func(b):return b.icon==null),"no portrait")
		ui.book_button.pressed.emit()
		check(view.visible,"journal return")
		for title in ["강호여정도","시세첩"]:
			press(view,title)
			var sub = ui.get_child(-1)
			if title=="시세첩":
				for key in ["buy","merchant","visitor"]:
					sub.switch(key)
					check(sub.chart.forecast.size()==3,"chart "+key)
				sub.select("saber")
				check(sub.chart.forecast.is_empty(),"hidden other")
			press(sub,"돌아가기")
			await process_frame
			check(view.visible,title+" return")
		press(view,"돌아가기")
		await process_frame
		check(before==var_to_bytes(j.snapshot()),"unchanged "+mode)
	ui.queue_free()
	await process_frame
	check(j.start(33,"none",null,10) and j.state.guild.records.is_empty(),"reset")
	for file in DirAccess.get_files_at(folder):
		DirAccess.remove_absolute(folder.path_join(file))
	DirAccess.remove_absolute(folder)
	print("Guild checks: %d, failures: %d" % [checks,failures])
	quit(int(failures>0))
