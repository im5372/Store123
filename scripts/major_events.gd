extends RefCounted
## One stored plan per segment. Never read live rolls from the calendar.
const SPAN := 5
const NOTE_TYPES := ["personal","invitation","market_day","investigation","shipment"]
var draw_seed: int
var season := preload("res://scripts/season.gd").new()
var definitions: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/major_events.json"))
var titles: Array = JSON.parse_string(FileAccess.get_file_as_string("res://data/journey_segments.json")).titles
var selected := {}
var records := {}
var pending := {}
var notes := []

func _valid(s,id: String,d: Dictionary) -> bool:
	if not d.get("enabled",true) is bool or not d.get("enabled",true) or not d.get("title") is String or d.title.is_empty():
		return false
	for key in ["segments","dates","people","requires","exclude","next","factions"]:
		if not d.get(key,[]) is Array:
			return false
	for key in ["duration","offset","weight"]:
		var n = d.get(key,1)
		if typeof(n) not in [TYPE_FLOAT,TYPE_INT] or n<=0 or not is_finite(n) or (key!="weight" and int(n)!=n):
			return false
	for key in ["dates","segments"]:
		for n in d.get(key,[]):
			if typeof(n) not in [TYPE_FLOAT,TYPE_INT] or int(n)!=n or n<1:
				return false
	for key in ["description","icon","illustration","world_event"]:
		if not d.get(key,"") is String:
			return false
	if d.get("disclosure","public") not in ["public","hidden","guild"] or not d.get("fixed",false) is bool:
		return false
	if d.get("date_source","") not in ["",id] or (d.has("date_source") and id not in ["tournament","invasion"]):
		return false
	for key in ["market","supplier","visitors","requests","growth","injury","delivery"]:
		if d.get(key,{})!={}:
			return false
	if d.get("factions",[]) or (d.get("activities",{})!={} and (id!="tournament" or d.activities!={"event":id})):
		return false
	if id=="tournament" and (int(d.get("duration",1))!=1 or d.get("disclosure","public")!="public"):
		return false
	if d.get("weight",1)<0.000001 or d.get("weight",1)>1000000:
		return false
	if d.get("guild",{}) not in [{},{"kind":"world"}]:
		return false
	if not d.get("conditions",{}) is Dictionary or not d.get("results",{}) is Dictionary:
		return false
	for actor in d.get("people",[]):
		if not s.people.has(actor):
			return false
	for actor in d.get("conditions",{}):
		if not s.people.has(actor) or d.conditions[actor] not in ["alive","available"]:
			return false
	for key in ["requires","exclude","next","results"]:
		for other in d.get(key,[]):
			if not definitions.has(other) or other==id:
				return false
	var link: String = d.get("world_event","")
	return link=="" or (s.world.definitions.has(link) and not s.world.events.has(link) and int(s.world.definitions[link].duration)==int(d.get("duration",1)))

func _eligible(s,d: Dictionary) -> bool:
	for actor in d.get("conditions",{}):
		var p: Dictionary = s.people[actor]
		if not p.alive or (d.conditions[actor]=="available" and s.activities.busy(p,s.day)):
			return false
	for other in d.get("exclude",[]):
		if records.has(other):
			return false
	for other in _parents(d):
		var prior: Dictionary = records.get(other,{})
		if prior.get("status")!="완료" or prior.result!=d.get("results",{}).get(other,prior.result):
			return false
	return true

func _parents(d: Dictionary) -> Array:
	var parents: Array = d.get("requires",[]).duplicate()
	for id in d.get("results",{}):
		if id not in parents:
			parents.append(id)
	return parents

func _dates(s,id: String,d: Dictionary,segment: int) -> Array:
	if id=="invasion":
		return [int(s.config.invasion_day)]
	var first := (segment-1)*SPAN+1
	var dates: Array = d.get("dates",[])
	if id=="tournament":
		dates = [s.activities.rules.tournament.day]
	if dates.is_empty():
		dates = [first+int(d.get("offset",1))-1]
	var valid := []
	for day in dates:
		if day>=first and day<first+SPAN and day+int(d.get("duration",1))-1<s.config.invasion_day and day>=s.day:
			valid.append(int(day))
	return valid

func _assign(s,segment: int,id: String,d: Dictionary,first: int) -> void:
	if id=="tournament":
		s.activities.contest_day = first
	selected[segment] = id
	records[id] = {"id":id,"segment":segment,"title":d.title,"description":d.get("description",""),
		"illustration":d.get("illustration",""),"icon":d.get("icon",""),"day":first,
		"last":first+int(d.get("duration",1))-1,"actual":0,"finished":0,"status":"예정","result":"",
		"public":d.get("disclosure","public")=="public","sale":d.get("disclosure")=="guild",
		"source":"공통 일정","parents":_parents(d),"children":[],"conditions":d.get("conditions",{}).duplicate(),
		"exclude":d.get("exclude",[]).duplicate(),"world_event":d.get("world_event",""),"applied":false}
	# Keep the opening preparation window while withholding the draw from the map.
	if s.config.invasion_day==15 and segment==1 and records[id].public:
		records[id].public = false
		records[id].sale = true
	for parent in records[id].parents:
		records[parent].children.append(id)

func _pick(s,segment: int,pool: Dictionary,earliest: int) -> void:
	var stream := RandomNumberGenerator.new()
	stream.seed = hash([draw_seed,"major",segment])
	var names := []
	var weights := PackedFloat32Array()
	var dates := {}
	for id in pool:
		var spec: Dictionary = pool[id]
		var link: String = spec.get("world_event","")
		if link!="" and (s.world.events.has(link) or records.values().any(func(e): return e.world_event==link)):
			continue
		if records.has(id) or not _eligible(s,spec):
			continue
		var options := _dates(s,id,spec,segment).filter(func(day):return day>=earliest)
		if options.is_empty():
			continue
		dates[id] = options
		if spec.get("fixed",false):
			names = [id]
			break
		names.append(id)
		weights.append(spec.get("weight",1))
	if names.is_empty():
		return
	var key: String = names[0] if names.size()==1 else names[stream.rand_weighted(weights)]
	_assign(s,segment,key,pool[key],dates[key][stream.randi_range(0,dates[key].size()-1)])
	if s.config.invasion_day==15:
		records[key].selection_state = stream.state
		records[key].selection_seed = stream.seed
		records[key].people = pool[key].get("people",[]).duplicate()

func choose(s,seed_override = null) -> void:
	draw_seed = s.rng.seed if seed_override==null else seed_override
	selected.clear()
	records.clear()
	pending.clear()
	notes.clear()
	var count := ceili(float(s.config.invasion_day)/SPAN)
	# Normalize outgoing links into prerequisites without changing the catalog.
	if s.config.invasion_day==15:
		definitions.merge(season.catalog)
		definitions.tournament.people = ["baek","hayeon"]
	var catalog := definitions.duplicate(true)
	for id in catalog:
		var parent = catalog[id]
		if parent is Dictionary and parent.get("next") is Array:
			for child in parent.next:
				if catalog.get(child) is Dictionary and catalog[child].get("requires",[]) is Array:
					var requirements: Array = catalog[child].get_or_add("requires",[])
					if id not in requirements:
						requirements.append(id)
	for id in catalog.keys():
		if id=="invasion" or not catalog[id] is Dictionary or not _valid(s,id,catalog[id]):
			catalog.erase(id)
	for segment in range(1,count):
		var pool := {}
		for id in catalog:
			var d: Dictionary = catalog[id]
			if not d.get("segments",[]).any(func(n):return int(n)==segment):
				continue
			if not _parents(d).is_empty():
				pending.get_or_add(segment,{})[id] = d.duplicate(true)
			else:
				pool[id] = d
		_pick(s,segment,pool,s.day)
		if selected.has(segment):
			pending.erase(segment)
	_assign(s,count,"invasion",definitions.invasion,s.config.invasion_day)
	s.activities.contest_day = records.get("tournament",{}).get("day",0)

func can_prepare(s,e: Dictionary) -> bool:
	return e.get("public",false) or (s.config.invasion_day==15 and e.get("segment")==1 and e.get("sale",false) and definitions.get(e.id,season.catalog.get(e.id,{})).get("disclosure")=="public")

func hear_visit(s) -> void:
	var spoken := " ".join(s.visit_speech())
	for e in records.values():
		if not e.public and e.sale and e.status=="예정" and e.title in spoken:
			reveal(e.id,"인물 대화")
			e.revealed = s.day

func reveal(id: String,source := "개방") -> void:
	if records.has(id) and not records[id].public:
		records[id].public = true
		records[id].source = source

func finish(s,id: String,result: String) -> void:
	var e: Dictionary = records.get(id,{})
	if e.get("status")!="진행 중":
		return
	e.status = "완료"
	e.result = result
	e.finished = s.day
	for segment in pending.keys():
		_pick(s,segment,pending[segment],s.day+1)
		if selected.has(segment) or segment*SPAN<=s.day:
			pending.erase(segment)

func morning(s) -> void:
	for id in records.keys():
		var e: Dictionary = records[id]
		if s.config.invasion_day==15:
			if id=="invasion" and (not s.opened or not s.current.is_empty() or s.activities.last_day!=s.day):
				continue
			if e.status=="예정" and not e.public and s.day==e.day-3 and e.sale:
				reveal(id,"공식 소식")
				e.revealed = s.day
				var news := "제%d일에 있을 %s 소식이 전해졌다."%[e.day,e.title]
				s.journal.announce(s.day,id,e.source,news)
				s.world.alerts.append(news)
		if e.status!="예정" or e.day!=s.day:
			continue
		if id!="invasion" and (not _eligible(s,e) or (e.world_event!="" and s.world.events.has(e.world_event))):
			e.status = "취소"
			e.result = "발생 조건 미충족"
			if id=="tournament":
				s.activities.contest_day = 0
			e.finished = s.day
			continue
		e.actual = s.day
		e.status = "진행 중"
		if not e.public and e.sale:
			reveal(id,"현장 소식")
		if e.world_event!="":
			s.world.schedule(s,e.world_event,s.day)
		e.applied = true
		if s.config.invasion_day==15 and id!="invasion":
			s.world.alerts.append(e.title+" · "+e.description)

func close_day(s) -> void:
	for id in records.keys():
		var e: Dictionary = records[id]
		if id!="invasion" and e.status=="진행 중" and e.last<=s.day:
			var result := "종료"
			if id=="tournament":
				result = s.activities.tournament.get("result","")
			elif e.world_event!="":
				var linked: Dictionary = s.world.events.get(e.world_event,{})
				if linked.get("status")=="취소":
					e.status = "취소"
					e.finished = s.day
					e.result = linked.result
					continue
				result = "종료"
			if e.has("summary"):
				result = e.summary
			finish(s,id,result)
	for r in s.guild.records:
		if r.has("major_id") and records.has(r.major_id):
			r.status = records[r.major_id].status

func public_events(_s) -> Array:
	var result := []
	for e in records.values():
		if e.public:
			result.append({"id":e.id,"title":e.title,"description":e.description,"day":e.day,"last":e.last,
				"status":e.status,"source":e.source,"illustration":e.illustration,"icon":e.icon})
	result.sort_custom(func(a,b):return a.day<b.day)
	return result

# Pre-calendar slots have only the two original dates or selected IDs.
func migrate(s) -> void:
	var count := ceili(float(s.config.invasion_day)/SPAN)
	if selected.is_empty():
		selected[1] = "tournament"
	selected[count] = "invasion"
	for segment in selected.keys():
		var id: String = selected[segment]
		if id not in ["tournament","invasion"]:
			continue
		var first: int = s.config.invasion_day if id=="invasion" else s.activities.rules.tournament.day
		_assign(s,segment,id,definitions[id],first)
		if first<=s.day:
			var e: Dictionary = records[id]
			e.status = "진행 중"
			e.applied = true
			e.actual = first
			if id=="tournament" and s.activities.tournament.get("result","")!="":
				e.status = "완료"
				e.finished = first
				e.result = s.activities.tournament.result

func valid_save(s) -> bool:
	if selected.get(ceili(float(s.config.invasion_day)/SPAN))!="invasion":
		return false
	if not records.get("invasion") is Dictionary or records.invasion.get("day")!=s.config.invasion_day:
		return false
	for id in records:
		var e = records[id]
		if not e is Dictionary or e.get("id")!=id or selected.get(e.get("segment"))!=id:
			return false
		for key in ["title","description","illustration","icon","source","result","world_event"]:
			if not e.get(key) is String:
				return false
		for key in ["public","applied","sale"]:
			if not e.get(key) is bool:
				return false
		if not e.get("conditions") is Dictionary or not e.get("exclude") is Array or not e.get("children") is Array:
			return false
		for key in ["day","last","actual","finished"]:
			if not e.get(key) is int:
				return false
		if e.day<1 or e.day>e.last or e.last>s.config.invasion_day:
			return false
		if e.get("status") not in ["예정","진행 중","완료","취소","변경"]:
			return false
	for segment in pending:
		if not segment is int or not pending[segment] is Dictionary:
			return false
		for id in pending[segment]:
			if not pending[segment][id] is Dictionary:
				return false
	return true

# Future reservation definitions live separately from per-run notes and ordinary plans.
# A scheduled note can reference a definition by ID. No effects are registered yet.
class ScheduleDefinition:
	var id: String
	var kind: String # market_day, invitation, investigation, shipment
	var target_id: String # commodity group, person, profession or service
	var cost: int
	var effects: Array[Dictionary] = []
	var usage_limit: int
	var reservable_days: Array[int] = []
	var conditions: Array[Dictionary] = []
