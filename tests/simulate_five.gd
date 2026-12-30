extends SceneTree
## Default store only. No injected inventory, money, appointments, or activity rolls.
var counts := {}
var s := preload("res://scripts/shop_state.gd").new()
func add(key: String,n := 1) -> void:
	counts[key]=counts.get(key,0)+n

func support(item: String) -> void:
	if s.inventory.get(item,0)==0 and s.supplier_stock.get(item,0)>0:
		s.buy(item)
	if s.inventory.get(item,0)>0:
		s.trade("gift",item)

func run_seed(n: int) -> void:
	s.new_run(n,null,10)
	while not s.invasion_reached():
		s.open_shop()
		while not s.current.is_empty():
			if s.story.special.waiting(s):
				var options: Array = s.visit.options
				var choice: String = options[0].id
				if s.current.id=="soyeon" and n%4>=2:
					choice = "independent"
				if s.current.id=="hayeon" and n%2==1:
					choice = "alone"
				var answered: bool = s.story.special.answer(s,choice)
				assert(answered)
				add("choice."+choice)
			var p: Dictionary = s.current
			match p.id:
				"baek":
					if s.day<s.activities.contest_day and s.activities.best_sword(p)=="":
						support("iron_sword")
				"jang":
					if s.story.waiting():
						support("basic_sword_manual")
				"hwa":
					if p.stock.get("wound_medicine",0)<2:
						support("wound_medicine")
				"soyeon":
					if p.stock.get("rations",0)==0:
						support("rations")
				"hayeon":
					if p.stock.get("basic_sword_manual",0)==0:
						support("basic_sword_manual")
					if s.day<s.activities.contest_day and p.equipment.weapon=="iron_sword":
						support("steel_sword")
			s.finish_visit()
		var advanced := s.next_day()
		assert(advanced)
	var report := s.start_defense()
	assert(s.day==10 and report.roster.size()==5)
	add(report.outcome)
	add("overall."+report.ending)
	for id in s.people:
		var person: Dictionary = s.people[id]
		var stories: int = person.visits.filter(func(v):return v.has("scene")).size()
		add(id+".visits",person.visits.size())
		add(id+".met",int(not person.visits.is_empty()))
		add(id+".stories",stories)
		add(id+".reach",int(stories>0))
		add(id+"."+report.roster[id].ending)
		for e in person.history:
			if e.id=="tournament":
				add(id+".contest."+e.result)
			if id=="hayeon" and e.id in ["guidance","together","alone"] or id=="soyeon" and e.id=="appraise":
				add(e.id+"."+e.result)
	assert(s.activities.tournament.result!="우승" or s.people.hayeon.contest.result!="우승")

func _initialize() -> void:
	for n in 100:
		run_seed(n)
	print(JSON.stringify(counts,"  "))
	quit()
