extends SceneTree
const Shop = preload("res://scripts/shop_state.gd")
const Journey = preload("res://scripts/journey.gd")
const PRICES := {"steel_saber":[80,120],"basic_saber_manual":[40,60],"herb_hoe":[25,40],
	"herb_basket":[20,30],"herbal_book":[50,75],"lingzhi":[50,75]}
var s := Shop.new()
var checks := 0
var failures := 0

func check(ok: bool,label: String) -> void:
	checks+=1
	if not ok:
		failures+=1
		push_error(label)

func meet(id: String) -> void:
	s.queue=[id]
	s._receive()

func give(item: String) -> void:
	s.inventory[item]=1
	check(s.trade("gift",item)=="","gift "+item)

func supply() -> void:
	s.new_run(1,true)
	check(s.catalog.size()==22 and s.items.size()==22,"unique")
	var count := {}
	for i in 10000:
		s.restock()
		for id in s.new_today:
			count[id]=count.get(id,0)+1
	print(count)
	for id in s.config.priority_stock:
		check(count[id]>2700,"staples "+id)
	for id in PRICES:
		var row: Dictionary = s.catalog[id]
		check([int(row.buy_price),int(row.sell_price)]==PRICES[id] and s.set_interest(id),"price and interest")
		var quote: Dictionary = s.world.quotes[1][id]
		var before := s.silver
		check(count[id]>0 and s.buy(id) and s.silver==before-quote.buy,"stock and market")
		check(s.sell_to_supplier(id) and s.silver==before-quote.buy+quote.merchant and s.silver<before,"spread")
	check(s.supplier_trades.size()==12,"ledger")

func blade() -> void:
	s.new_run(4,true)
	var p: Dictionary = s.people.jang
	p.injured=false
	p.stock={"saber":1}
	p.weapon_peak=8
	p.silver=200
	meet("jang")
	s.inventory.steel_saber=1
	check(s.trade("sale","steel_saber")=="" and p.equipment.weapon=="steel_saber" and p.progress==8,"blade upgrade")
	give("steel_saber")
	give("basic_saber_manual")
	check(p.progress==8 and s.activities.practice(p).points==18,"no duplicate growth")
	s.story.promise(s)
	check(s.story.chain.needs_book,"not a sword manual")
	check(s.activities.plan(p,"escort",6).success==65,"escort")
	s.activities.rules.events.saber.chance=100
	s.activities._start(p,2)
	check(p.activity.success==85 and p.activity.growth==64,"saber training")
	s.day=3
	s.activities._finish(s,p)
	check(p.stock.basic_saber_manual==1 and p.item_effects.any(func(e):return e.item=="basic_saber_manual" and e.has("public_use")),"retained reference")
	check(s.story.inbox.jang.any(func(n):return "강철도" in n.data.get("blade","") and "기초도법" in n.data.get("prelude","")),"story")

func field() -> void:
	s.new_run(3,true)
	meet("soyeon")
	var p: Dictionary = s.current
	give("herb_hoe")
	give("herb_hoe")
	give("herb_basket")
	s.herbalist.data.harvest.chance=100
	s.herbalist.data.harvest.loot={"mountain_herb":100}
	s.herbalist.fieldwork(s,p)
	check(p.activity.success==72 and p.activity.used.herb_hoe==1,"one hoe")
	p.activity.success=100
	s.activities._finish(s,p)
	check(p.stock.mountain_herb==3 and p.stock.herb_basket==1 and p.history.back().used.herb_basket==1,"basket")
	s.herbalist.data.harvest.loot={"lingzhi":100}
	s.day=2
	s.herbalist.fieldwork(s,p)
	p.activity.success=100
	s.activities._finish(s,p)
	check(p.stock.lingzhi==1 and not p.history.back().used.has("herb_basket"),"no bonus for advanced herb")
	meet("hwa")
	give("herbal_book")
	s.herbalist.data.appraise.chance=100
	s.herbalist.appraise(s,[])
	check(s.people.hwa.item_effects.any(func(e):return e.item=="herbal_book" and e.activity=="appraise" and e.has("public_use")),"book owner")
	check(p.history.back().reference=="herbal_book","linked result")

func medicine() -> void:
	s.new_run(9,true)
	meet("hwa")
	var h: Dictionary = s.current
	h.stock={}
	give("herbal_book")
	give("lingzhi")
	check(h.progress==0 and s.activities.joint.medicine_value(h)==0,"no instant growth or medical value")
	s.activities.rules.events.study.chance=100
	s.activities.rules.events.gather.chance=0
	s.activities._start(h,5)
	check(h.activity.growth==64 and h.stock.lingzhi==0 and h.stock.herbal_book==1,"book retained, material consumed")
	s.day=6
	s.activities._finish(s,h)
	check(h.history.back().used.size()==2 and h.item_effects.any(func(e):return e.item=="lingzhi" and e.consumed and e.has("public_use")),"study evidence")
	s.day=7
	meet("hwa")
	check("영지버섯" in s.visit.lines.front() and "본초록" in s.visit.lines.front(),"research report")

func compatibility() -> void:
	var j := Journey.new()
	j.directory="user://expanded-%d"%Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(j.directory)
	check(j.start(5,"none",true),"start")
	s=j.state
	s.opened=true
	s.next_day()
	for id in PRICES:
		s.world.rates.erase(id)
		for day in s.world.quotes:
			s.world.quotes[day].erase(id)
	check(j.save() and j.resume(),"legacy rates")
	s=j.state
	check(not s.world.quotes[1].has("lingzhi") and s.world.quotes[2].size()==22,"no invented quotes")
	s.inventory.herb_hoe=1
	meet("soyeon")
	check(s.delivery.dispatch(s,"soyeon","urgent",{"herb_hoe":1}),"dispatch")
	s.current={}
	s.opened=true
	s.next_day()
	check(s.people.soyeon.stock.get("herb_hoe")==1 and s.people.soyeon.item_effects.is_empty(),"receipt is not use")
	check(j.save() and j.resume() and j.state.people.soyeon.stock.herb_hoe==1,"resume")
	for file in DirAccess.get_files_at(j.directory):
		DirAccess.remove_absolute(j.directory.path_join(file))
	DirAccess.remove_absolute(j.directory)

func barter() -> void:
	s.new_run(5,true)
	meet("soyeon")
	var p: Dictionary = s.current
	give("rations")
	p.stock.lingzhi=1
	p.picked.lingzhi=1
	p.history.append({"id":"harvest","ok":true,"end":1})
	s.day=2
	s.story.prepare_work(s)
	s.inventory.herb_hoe=1
	meet("soyeon")
	check(s.needs().has("herb_hoe") and s.visit.offer.take=="lingzhi","work request and herbs")
	check(s.trade("swap","herb_hoe")=="" and p.stock.herb_hoe==1 and s.inventory.lingzhi==1,"tools for herbs")
	s.day=3
	s.story.prepare_work(s)
	check(s.needs().has("herb_basket") and not s.needs().has("herb_hoe"),"no duplicate request")

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	supply()
	barter()
	blade()
	field()
	medicine()
	compatibility()
	for seed_value in 50:
		s.new_run(seed_value,true)
		while not s.invasion_reached():
			s.open_shop()
			while not s.current.is_empty():
				s.finish_visit()
			s.next_day()
		check(s.start_defense().roster.size()==4,"10-day run")
	print("Expansion checks: %d, failures: %d"%[checks,failures])
	quit(int(failures>0))
