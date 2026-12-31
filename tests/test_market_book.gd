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
var folder := "user://quotes-%d" % Time.get_ticks_usec()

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

func run() -> void:
	DirAccess.make_dir_recursive_absolute(folder)
	var j := slot()
	check(j.start(3),"new journey")
	s = j.state
	var day_one: Dictionary = s.world.quotes[1].duplicate(true)
	check(day_one.size()==s.catalog.size() and s.world.quotes.size()==1,"day one")
	for id in s.catalog:
		check(day_one[id].visitor==roundi(s.catalog[id].sell_price*s.world.rates[id]/100.0),"daily visitor "+id)
	s.world.schedule(s,"shortage",2)
	s.supplier_stock.wound_medicine = 2
	check(s.buy("wound_medicine",2),"cost")
	s.open_shop()
	while not s.current.is_empty():
		s.finish_visit()
	check(s.next_day(),"advance")
	var q: Dictionary = s.world.quotes[2].wound_medicine
	check(q.visitor==roundi(60*s.world.rates.wound_medicine/100.0) and q.buy==s.world.price(s,"wound_medicine") and q.merchant==s.world.resale(s,"wound_medicine"),"shortage")
	check(s.world.quotes[1]==day_one and s.world.quotes.size()==2,"immutable history")
	check(j.save(),"save")
	j = slot()
	check(j.resume() and j.state.world.quotes==s.world.quotes,"restore")
	s = j.state
	var ui := preload("res://scenes/main.tscn").instantiate()
	ui.journey = j
	root.add_child(ui)
	await process_frame
	for mode in ["lobby","supplier","guest","shopping"]:
		if mode=="supplier":
			ui.lobby.enter.pressed.emit()
		elif mode=="guest":
			ui._advance()
		elif mode=="shopping":
			ui._toggle()
		var before := var_to_bytes(j.snapshot())
		var labels := ui.find_children("*","Button",true,false).map(func(btn):return btn.text)
		for caption in ["시세첩","강호인연록","강호여정도","점주수첩","발견 기록","특별 일정 등록"]:
			check(caption not in labels,"retired "+caption)
		if mode=="supplier":
			ui.counter.refresh("wound_medicine")
			check(str(q.buy)+"은자" in ui.counter.summary.text and "기준" in ui.counter.summary.text,"buy panel")
			ui.counter.refresh("")
		if mode=="shopping":
			ui._open_menu()
			await process_frame
			check(ui.menu.size.y<=720 and ui.menu.size.x<=1280,"menu size")
			press(ui.menu,"게임으로 돌아가기")
			for title in ["강호열전","역대 만물상","만물보감","항전 준비 현황"]:
				press(ui.menu,title)
				var viewer = ui.get_child(-1)
				await process_frame
				press(viewer,"영업으로 돌아가기" if title=="만물보감" else "돌아가기")
				await process_frame
				check(ui.shop_margin.visible and ui.shopping,"resume from "+title)
		check(s.world.quotes[1]==day_one and s.world.quotes[2].wound_medicine==q,"price data retained")
		check(before==var_to_bytes(j.snapshot()) and (ui.lobby.visible if mode=="lobby" else ui.shop_margin.visible),"read only "+mode)
	ui.queue_free()
	await process_frame
	s.world.cancel(s,"shortage","공급 회복")
	check(s.world.quotes.size()==2 and s.world.quotes[2].wound_medicine.visitor<q.visitor and s.world.quotes[1]==day_one,"same day update")
	var old := j.snapshot()
	old.systems.world.erase("quotes")
	check(j._write("active_run.dat",j._pack(old,{"count":0})),"legacy slot")
	j = slot()
	check(j.resume() and j.state.world.quotes.keys()==[2],"no backfill")
	check(j.start(77) and j.state.world.quotes.keys()==[1],"reset")
	for file in DirAccess.get_files_at(folder):
		DirAccess.remove_absolute(folder.path_join(file))
	DirAccess.remove_absolute(folder)
	print("MarketBook checks: %d, failures: %d" % [checks,failures])
	quit(int(failures>0))
