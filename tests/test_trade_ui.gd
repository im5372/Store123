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
var folder := "user://trade-ui-%d" % Time.get_ticks_usec()

func slot() -> Journey:
	var j := Journey.new()
	j.directory = folder
	return j

func _initialize() -> void:
	call_deferred("run")

const Main = preload("res://scenes/main.tscn")

func visitor(id: String) -> void:
	s.new_run(3)
	s.opened = true
	s.queue = [id]
	s.total = 1
	s._receive()

func batch() -> void:
	visitor("jang")
	var item := "wound_medicine"
	s.inventory[item] = 3
	s.unit_costs[item] = [20,30,70]
	var price := s.visitor_price(item)
	s.current.silver = price*4
	check(s.sale_info(item,false).average==40.0 and s.sale_margin(item,2,false)==price*2-50,"average vs FIFO")
	var j := Journey.new()
	j.state = s
	var before := var_to_bytes(j.snapshot())
	check(s.trade("sale",item,3)!="" and before==var_to_bytes(j.snapshot()),"no partial transfer after request satisfied")
	s.current.silver = price
	before = var_to_bytes(j.snapshot())
	check(s.trade("sale",item,2)!="" and before==var_to_bytes(j.snapshot()),"silver short")
	s.current.silver = price*2
	var start := s.silver
	check(s.trade("sale",item,2)=="" and s.silver==start+price*2 and s.current.silver==0,"total")
	check(s.current.favor==25 and s.visit.trades.size()==2 and s.unit_costs[item]==[70],"one request bonus")
	check(s.journal.entries.jang.lines.filter(func(l):return l.source=="판매").size()==2,"journal")
	s.unit_costs.rations = [null,20,30]
	check(s.sale_margin("rations",2,false)==null,"unknown basis")
	s.visit.received.rations = 1
	before = var_to_bytes(j.snapshot())
	check(s.trade("gift","rations",3)!="" and before==var_to_bytes(j.snapshot()),"same visit lock")
	check(s.trade("gift","rations",2)=="" and s.current.favor==27,"useful gift bonus once")
	visitor("baek")
	s.activities.joint.injure(s.current,s.day,"경상")
	var previous: int = s.current.stock.get("hemostatic_powder",0)
	check(s.trade("gift","hemostatic_powder",2)=="" and s.current.favor==35 and s.current.stock.hemostatic_powder==previous+1,"one dose")
	visitor("jang")
	check(s.trade_error("swap","wound_medicine",2)!="","exchange is single")
	s.inventory.wound_medicine = 1
	check(s.trade("swap","wound_medicine")=="" and s.needs().wound_medicine==1,"exchange partial")

func run() -> void:
	DirAccess.make_dir_recursive_absolute(folder)
	batch()
	var j := slot()
	check(j.start(3,"none",false),"start")
	s = j.state
	s.supplier_stock.wound_medicine = 3
	check(s.buy("wound_medicine",2),"buy")
	s.open_shop()
	var ui := Main.instantiate()
	ui.journey = j
	root.add_child(ui)
	await process_frame
	ui._operate()
	ui._filter("약재")
	check(ui.warehouse_grid.get_child_count()==2,"medicine filter")
	ui._show_item("wound_medicine")
	ui.more.pressed.emit()
	var price = s.visitor_price("wound_medicine")*2
	check(ui.quantity==2 and ui.more.disabled and str(price) in ui.actions.get_child(0).text,"button total")
	var saved := slot()
	check(saved.resume(),"resume")
	var other := Main.instantiate()
	other.journey = saved
	root.add_child(other)
	await process_frame
	other._operate()
	check(other.quantity==2 and other.category=="약재" and other.selected=="wound_medicine","selection restored")
	var money = saved.state.silver
	other.actions.get_child(0).pressed.emit()
	check(saved.state.silver==money+price and saved.state.current.id=="jang" and saved.state.day==1,"actual transfer")
	check(other.actions.get_child(0).disabled and "물품 확보" in other.status_label.text,"feedback")
	other.queue_free()
	for id in s.profiles:
		visitor(id)
		s.warehouse_level = 3
		ui._filter("전체")
		ui._show_item("rations")
		await process_frame
		await process_frame
		var gear = ui.guest.get_node("Equipment")
		check(("약재" in gear.get_child(0).text)==(id=="hwa"),"profession "+id)
		check(ui.warehouse_grid.get_child_count()==24 and ui.warehouse_grid.get_parent().get_v_scroll_bar().visible,"expanded scroll")
		check(ui.next_button.get_global_rect().end.y<=720 and ui.body.get_global_rect().end.x<=1280,"bounds")
		s.current.rank = s.activities.rules.paths[s.current.path].ranks.back()
		ui._refresh("")
		check(ui.guest.find_children("*","Label",true,false).any(func(l):return "최고 경지" in l.text),"highest")
	for id in ["soyeon","hwa"]:
		s.new_run(3,true)
		s.opened=true
		s.queue=[id]
		s.total=1
		for item in s.catalog:
			s.people[id].stock[item]=1
		s._receive()
		ui._refresh("")
		await process_frame
		await process_frame
		var slots = ui.guest.get_node("Equipment")
		check(slots.get_children().any(func(b):return ("호미" if id=="soyeon" else "본초록") in b.text),"tools "+id)
		check(slots.get_global_rect().end.x<=ui.guest_panel.get_global_rect().end.x and ui.next_button.get_global_rect().end.y<=720,"tool bounds "+id)
	ui.queue_free()
	await process_frame
	for file in DirAccess.get_files_at(folder):
		DirAccess.remove_absolute(folder.path_join(file))
	DirAccess.remove_absolute(folder)
	print("TradeUI checks: %d, failures: %d" % [checks,failures])
	quit(int(failures>0))
