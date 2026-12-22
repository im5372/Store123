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
var folder := "user://market-%d" % Time.get_ticks_usec()

func slot() -> Journey:
	var j := Journey.new()
	j.directory = folder
	return j

func prices() -> void:
	s.new_run(3)
	var streams := [s.rng,s.world.rng,s.activities.rng,s.story.rng]
	var before := streams.map(func(r): return r.state)
	var first := s.world.rates.duplicate()
	s.day = 2
	s.world.set_market(s)
	check(first!=s.world.rates and before==streams.map(func(r): return r.state),"independent daily rates")
	for id in s.catalog:
		check(s.world.rates[id] in [80,90,100,110,120],"valid rate")
		for rate in [80,90,100,110,120]:
			s.world.rates[id] = rate
			var cost := s.world.price(s,id)
			var quote := s.world.resale(s,id)
			check(cost==roundi(s.catalog[id].buy_price*rate/100.0) and quote==floori(cost*0.85) and quote<cost,id)
	s.world.rates.wound_medicine = 90
	s.world.schedule(s,"shortage",2)
	s.world.schedule(s,"herbs",2)
	s.world.morning(s)
	check(s.world.price(s,"wound_medicine")==34 and s.world.resale(s,"wound_medicine")==28,"round once")
	check(s.buy("century_herb") and s.sell_to_supplier("century_herb"),"rare sale")
	check(not s.supplier_stock.has("century_herb") and not s.buy("century_herb"),"special exhausted")
	check(not s.sell_to_supplier("century_herb") and not s.sell_to_supplier("rations",-1) and s.supplier_trades.size()==2,"invalid")
	for seed_value in 200:
		s.new_run(seed_value)
		if s.world.rates.iron_sword!=80:
			continue
		s.supplier_stock.iron_sword = 1
		check(s.buy("iron_sword"),"buy low")
		s.open_shop()
		while not s.current.is_empty():
			s.finish_visit()
		check(not s.sell_to_supplier("iron_sword"),"closed")
		s.next_day()
		if s.world.rates.iron_sword==120:
			check(s.sell_to_supplier("iron_sword") and s.silver>300,"overnight profit")
			return
	check(false,"missing price pair")

func visitor() -> void:
	s.new_run(77)
	var p: Dictionary = s.people.baek
	p.stock = {"iron_sword":1}
	p.requests = []
	p.erase("weapon_peak")
	s.economy.initialize(p)
	s.queue = ["baek"]
	s.opened = true
	s._receive()
	s.supplier_stock.steel_sword = 1
	var before := [p.favor,p.stock,p.requests,p.progress,p.silver,s.journal.entries].duplicate(true)
	check(s.buy("steel_sword") and s.visit.offer.give=="steel_sword","new offer")
	check(s.sell_to_supplier("steel_sword") and s.visit.offer.is_empty(),"offer removed")
	check(before==[p.favor,p.stock,p.requests,p.progress,p.silver,s.journal.entries] and s.day==1,"no support")

func costs() -> void:
	s.new_run(3)
	var id := "rations"
	check(s.sale_info(id,true).average==null,"initial units unpriced")
	s.supplier_stock[id] = 3
	s.world.rates[id] = 80
	check(s.buy(id,2),"two at four")
	s.world.rates[id] = 120
	check(s.buy(id),"one at six")
	var info := s.sale_info(id,true)
	check(info.paid==3 and is_equal_approx(info.average,14.0/3) and info.base==4 and info.price==5,"weighted cost")
	check(is_equal_approx(info.margin,1.0/3),"unrounded margin")
	check(not s.sell_to_supplier(id,7) and s.unit_costs[id]==[null,null,null,4,4,6],"failed sale")
	check(s.sell_to_supplier(id,4) and s.sale_info(id,true).average==5,"FIFO across batches")
	s.open_shop()
	check(s.trade("gift",id)=="" and s.sale_info(id,false).average==6,"gift releases oldest")
	check(s.sell_to_supplier(id) and not s.unit_costs.has(id),"empty clears costs")
	for action in ["swap","sale"]:
		visitor()
		s.current.silver = 500
		s.silver = 500
		check(s.buy("steel_sword"),"paid upgrade")
		var quote := s.sale_info("steel_sword",false)
		var balance := s.silver
		check(s.trade(action,"steel_sword")=="" and not s.unit_costs.has("steel_sword"),"issued "+action)
		if action=="sale":
			check(s.silver==balance+quote.price and quote.price==roundi(quote.base*s.world.rates.steel_sword/100.0),"visitor settlement")
		else:
			check(s.inventory.iron_sword==2 and s.sale_info("iron_sword",false).paid==0,"swap unpriced")
			s.supplier_stock.iron_sword = 1
			check(s.buy("iron_sword") and s.unit_costs.iron_sword.slice(0,2)==[null,null],"swap before paid")

func history() -> void:
	DirAccess.make_dir_recursive_absolute(folder)
	var j := slot()
	check(j.start(3),"start")
	var old := j.snapshot()
	old.systems.shop.erase("unit_costs")
	old.systems.shop.erase("supplier_trades")
	old.systems.world.erase("rates")
	old.systems.world.erase("market_day")
	var first := j.state.world.rates
	check(j._write("active_run.dat",j._pack(old,{"count":0})),"legacy save")
	j = slot()
	check(j.resume() and j.state.world.rates==first and j.state.supplier_trades.is_empty(),"migration")
	s = j.state
	check(s.sale_info("rations",true).average==null,"legacy unknown")
	var stock := int(s.supplier_stock.get("rations",0))
	for i in 4:
		var silver := s.silver
		check(s.sell_to_supplier("rations",2) and s.supplier_stock.rations==stock+2 and s.inventory.rations==1,"restock")
		check(s.buy("rations",2) and s.silver<silver and s.inventory.rations==3 and s.supplier_stock.rations==stock,"spread")
	check(j.save(),"save")
	j = slot()
	check(j.resume() and j.state.world.rates==first and j.state.supplier_trades==s.supplier_trades,"load")
	check(j.state.unit_costs==s.unit_costs and not s.unit_costs.is_empty(),"resume FIFO")
	s = j.state
	while not s.invasion_reached():
		s.open_shop()
		while not s.current.is_empty():
			s.finish_visit()
		s.next_day()
	check(not s.sell_to_supplier("rations"),"invasion")
	s.start_defense()
	check(j.save(),"complete")
	var report: Dictionary = j._profile().history.back().report
	check(report.supplier_trades==s.supplier_trades and report.supplier_trades.back().balance==s.silver,"archive")
	var viewer := preload("res://scripts/archive_screen.gd").new()
	viewer.endings = s.defense.endings
	var lines := viewer.timeline(report)
	check(lines.filter(func(line): return "공급상인 판매" in line or "공급상인 매입" in line).size()==8,"review")
	viewer.free()
	for file in DirAccess.get_files_at(folder):
		DirAccess.remove_absolute(folder.path_join(file))
	DirAccess.remove_absolute(folder)

func _initialize() -> void:
	prices()
	costs()
	history()
	print("Market checks: %d, failures: %d" % [checks,failures])
	quit(int(failures>0))
