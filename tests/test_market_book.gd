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
		press(ui.lobby if mode=="lobby" else ui.menu,"시세첩")
		var book = ui.get_child(-1)
		book.select("millennium_ginseng")
		check("재고 없음" in book.availability.text and book.average.text=="매입가 기록 없음","reference")
		book.select("wound_medicine")
		for key in ["buy","visitor","merchant"]:
			book.tabs[key].pressed.emit()
			check(book.chart.actual=={1:day_one.wound_medicine[key],2:q[key]} and book.chart.forecast.is_empty(),"observed only "+key)
			check(book.cards[key][0].text=="현재 %d은자" % q[key],"current "+key)
		check(book.cards.visitor[2].text.contains(str(q.visitor-day_one.wound_medicine.buy)+"은자"),"visitor margin")
		check(book.chart.average==day_one.wound_medicine.buy and book.chart.actual.size()==2,"two observations")
		book.chart.points = {1:Vector2(60,70),2:Vector2(120,60)}
		var mouse := InputEventMouseMotion.new()
		mouse.position = Vector2(61,72)
		book.chart._gui_input(mouse)
		check(book.chart.hovered==1,"hover")
		var touch := InputEventScreenTouch.new()
		touch.position = Vector2(121,60)
		touch.pressed = true
		book.chart._gui_input(touch)
		check(book.chart.hovered==2,"touch")
		press(book,"돌아가기")
		await process_frame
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
