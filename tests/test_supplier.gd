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
var folder := "user://supplier-%d" % Time.get_ticks_usec()

func slot() -> Journey:
	var j := Journey.new()
	j.directory = folder
	return j

func _initialize() -> void:
	call_deferred("run")

func prices() -> void:
	s.new_run(3)
	s.world.events.clear()
	var id := "wound_medicine"
	s.supplier_stock[id] = 8
	s.world.rates[id] = 80
	s.world.record_prices(s)
	check(s.world.historical_average(id,1)==null,"no made-up average")
	check(s.buy(id,2),"two at 20")
	s.opened = true
	s.next_day()
	s.world.rates[id] = 120
	s.world.record_prices(s)
	check(s.world.historical_average(id,2)==20,"past only")
	check(s.buy(id,2) and s.sale_info(id,true).average==25,"two at 30")
	var q = s.supplier_preview(id,true,2)
	check(q.cost==40 and q.total==50 and q.balance==250 and q.quantity==2,"FIFO quote")
	check(s.sell_to_supplier(id,2) and s.silver==q.balance,"confirmed")
	check(s.ledger().all.today.profit==10 and s.unit_costs[id]==[30,30],"real gain")
	s.world.rates[id] = 80
	check(s.sell_to_supplier(id) and s.ledger().all.run.profit==-3,"real loss")
	check(s.ledger().all.run.income-s.ledger().all.run.spent==s.silver-300,"cash movement")
	s.new_run(5)
	s.supplier_stock.rations = 8
	check(s.buy("rations",2),"mix free and paid")
	var cost = s.unit_costs.rations.back()
	check(s.sell_to_supplier("rations",4),"mixed sale")
	var r = s.ledger().all.run
	check(r.unknown==3 and r.known==1 and r.profit==s.world.resale(s,"rations")-cost,"unknown excluded")
	s.supplier_trades.back().erase("cost")
	s.supplier_trades.back().erase("known")
	check(s.ledger().all.run.unknown==4,"legacy sales not repriced")

func limits() -> void:
	s.new_run(4)
	s.supplier_stock.rations = 20
	s.inventory = {"iron_sword":11,"rations":3}
	check(s.supplier_limit("rations",false)==2,"partial stack")
	var before = [s.inventory,s.silver,s.supplier_stock,s.supplier_trades].duplicate(true)
	check(not s.buy("rations",3) and before==[s.inventory,s.silver,s.supplier_stock,s.supplier_trades],"atomic full")
	s.silver = s.world.price(s,"rations")
	check(s.supplier_limit("rations",false)==1 and not s.buy("rations",2),"silver")
	check(s.buy("rations") and s.supplier_limit("rations",false)==0,"spent all")
	check(s.supplier_limit("rations",true)==4 and not s.sell_to_supplier("rations",5),"actual holding")
	s.new_run(4)
	s.supplier_stock.wound_medicine = 5
	for i in 5:
		var balance = s.silver
		check(s.buy("wound_medicine") and s.sell_to_supplier("wound_medicine") and s.silver<balance,"no arbitrage")

func run() -> void:
	prices()
	limits()
	DirAccess.make_dir_recursive_absolute(folder)
	var j := slot()
	check(j.start(3,"none",false),"start")
	s = j.state
	s.supplier_stock.wound_medicine = 4
	var ui = preload("res://scenes/main.tscn").instantiate()
	ui.journey = j
	root.add_child(ui)
	await process_frame
	ui._operate()
	var counter = ui.counter
	ui._show_item("wound_medicine",true,false)
	counter.last.pressed.emit()
	check(counter.count==4 and s.silver==300,"preview only")
	counter.confirm.pressed.emit()
	check(s.inventory.wound_medicine==4 and s.supplier_trades.size()==1,"buy all")
	counter.sell_tab.pressed.emit()
	check(ui.supplier_list.get_child(0).get_meta("item","")=="wound_medicine","retain selection on tab switch")
	counter.more.pressed.emit()
	ui.market_button.pressed.emit()
	var book = ui.get_child(-1)
	check(book.selected=="wound_medicine" and book.chart.forecast.is_empty(),"market focus")
	book.close()
	await process_frame
	check(counter.selling and counter.count==2 and ui.selected=="wound_medicine","market return")
	var resumed := slot()
	check(resumed.resume() and resumed.ui.supplier_count==2 and resumed.ui.selling and resumed.state.unit_costs==s.unit_costs,"resume")
	counter.confirm.pressed.emit()
	check("손익 -" in ui.status_label.text and s.inventory.wound_medicine==2,"sale receipt")
	ui._advance()
	check(s.current.id=="jang" and s.trade("sale","wound_medicine",2)=="","visitor sale")
	var ledger = s.ledger()
	check(ledger.visitor.today.income==2*s.visitor_price("wound_medicine"),"actual visitor income")
	check(ledger.visitor.run.known==2 and ledger.supplier.run.known==2,"distinct sources")
	check(ledger.all.today.profit==s.silver-300,"all acquired stock sold")
	s.trade("gift","rations")
	check(s.ledger()==ledger,"gifts excluded")
	check(j.save() and resumed.resume() and resumed.state.ledger()==ledger,"saved realized profit")
	ui.queue_free()
	await process_frame
	for file in DirAccess.get_files_at(folder):
		DirAccess.remove_absolute(folder.path_join(file))
	DirAccess.remove_absolute(folder)
	print("Supplier checks: %d, failures: %d" % [checks,failures])
	quit(int(failures>0))
