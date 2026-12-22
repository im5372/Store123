extends SceneTree
const RUNS := 500
var barter := "--barter" in OS.get_cmdline_user_args()
var s := preload("res://scripts/shop_state.gd").new()

func supply(item: String, target := 1) -> void:
	while s.current.stock.get(item,0) < target:
		if not s.inventory.has(item) and not s.buy(item):
			break
		if s.trade("sale",item)=="":
			continue
		if barter and s.visit.offer.get("give")==item and s.trade("swap",item)=="":
			continue
		if s.trade("gift",item) != "":
			break

func support(active: bool) -> void:
	match s.current.id:
		"baek":
			if active:
				supply("steel_sword")
				supply("basic_sword_manual")
				if s.day <= 6:
					supply("small_elixir")
			if s.activities.best_sword(s.current)=="":
				supply("iron_sword")
		"jang":
			supply("saber")
			if s.current.injured:
				supply("wound_medicine",2)
			if active and s.day>=5:
				supply("basic_sword_manual")
		"hwa":
			supply("hemostatic_powder",4 if active else 3)
			supply("wound_medicine",4 if active else 1)
	if active:
		supply("rations",3)

func increment(table: Dictionary,key: String,n := 1) -> void:
	table[key] = table.get(key,0)+n

func simulate(mode: int) -> void:
	var stats := {"npc":{},"earned":{},"sales":0,"trades":{"sale":0,"gift":0,"swap":0},"mode":mode,"runs":RUNS,"training":{},"wins":0,"endings":{},"ranks":{},"gains":{},"absent":{},"swords":{},"routes":{}}
	for seed_value in RUNS:
		s.new_run(seed_value)
		if mode:
			s.set_interest("steel_sword" if mode==2 else "saber")
		while not s.invasion_reached():
			s.open_shop()
			while not s.current.is_empty():
				if mode:
					support(mode==2)
				s.finish_visit()
			s.next_day()
		var r := s.start_defense()
		increment(stats.endings,r.ending)
		stats.wins += int(r.won)
		for route in r.conditions:
			increment(stats.routes,route)
		for id in r.roster:
			var actor: Dictionary = r.roster[id]
			var person: Dictionary = s.people[id]
			increment(stats.npc,id,person.silver)
			for pay in person.get("income",[]):
				increment(stats.earned,id,pay.amount)
			for visit in person.visits:
				for trade in visit.trades:
					increment(stats.trades,trade.action)
					stats.sales += trade.price
			var ranks: Array = s.activities.rules.paths[s.profiles[id].path].ranks
			var gain := ranks.find(actor.rank)-ranks.find(s.profiles[id].rank)
			increment(stats.ranks.get_or_add(id,{}),actor.rank)
			increment(stats.gains,id,gain)
			if not actor.participates:
				increment(stats.absent.get_or_add(id,{}),actor.reason.get_slice(" · ",0))
			if id=="baek":
				for log in actor.get("training",[]):
					if log.event != "daily":
						continue
					var blade := ""
					for item in s.activities.rules.tournament.priority:
						if log.used.has(item):
							blade = item
							break
					var sessions: Dictionary = stats.training.get_or_add(blade,{"days":0,"attempts":0,"advances":0})
					sessions.days += 1
					sessions.attempts += int(log.attempt)
					sessions.advances += int(log.from!=log.to)
				var weapon := s.activities.best_sword(s.people.baek)
				var group: Dictionary = stats.swords.get_or_add(weapon,{"n":0,"gain":0})
				group.n += 1
				group.gain += gain
	print(JSON.stringify(stats))

func _initialize() -> void:
	for mode in 3:
		simulate(mode)
	quit()
