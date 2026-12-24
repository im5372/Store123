extends RefCounted

const KINDS := {"acquire":"물품 확보","support":"인물 지원","intel":"개방 정보 구매","delivery":"천하표국 배송","free":"자유 기록"}
const STAGES := {"dispatch":"발송","arrival":"수령 완료"}
const TARGET := ["day","kind","person","item","phase","goal"]
var plans := []
var serial := 0

func on_day(day: int) -> Array:
	return plans.filter(func(p): return p.day==day)

func find(id: String) -> Dictionary:
	for p in plans:
		if p.id==id:
			return p
	return {}

func put(s,id: String,draft: Dictionary) -> bool:
	var p := find(id)
	if (id!="" and p.is_empty()) or not s.defense.result.is_empty():
		return false
	var row := {"day":draft.day,"kind":draft.kind,"person":draft.get("person",""),
		"item":draft.get("item",""),"phase":draft.get("phase",""),"goal":draft.get("goal",1),
		"text":draft.get("text","").strip_edges()}
	if not valid(s,row):
		return false
	if p.is_empty():
		serial += 1
		p = {"id":"%s-plan-%d"%[s.run_id,serial]}
		plans.append(p)
	if TARGET.any(func(key): return p.get(key)!=row[key]):
		p.merge({"progress":0,"done":false,"completed_day":0},true)
	p.merge(row,true)
	return true

func valid(s,p: Dictionary) -> bool:
	if not p.get("day") is int or p.day<1 or p.day>s.config.invasion_day or not KINDS.has(p.get("kind")):
		return false
	if not p.get("goal") is int or p.goal<1 or not p.get("text") is String:
		return false
	if p.get("person")!="" and not s.profiles.has(p.get("person")):
		return false
	if p.get("item")!="" and not s.catalog.has(p.get("item")):
		return false
	if p.kind=="delivery":
		return STAGES.has(p.get("phase"))
	if p.get("phase")!="":
		return false
	match p.kind:
		"free": return p.text!="" and p.goal==1 and p.item=="" and p.person==""
		"acquire": return p.item!="" and p.person==""
		"intel": return p.person=="" or p.item==""
	return true

func remove(id: String) -> void:
	plans.erase(find(id))

func complete(s,id: String) -> void:
	var p := find(id)
	if p.get("kind")=="free" and not p.done:
		_credit(p,1,s.day)

# Only committed actions call this. Opening a view or restoring a slot never replays history.
func record(s,kind: String,person := "",item := "",amount := 1,phase := "") -> void:
	for p in plans:
		if p.done or p.day!=s.day or p.kind!=kind or p.phase!=phase or kind=="free":
			continue
		if p.person in ["",person] and p.item in ["",item]:
			_credit(p,amount,s.day)

func _credit(p: Dictionary,amount: int,day: int) -> void:
	p.progress = mini(p.goal,p.progress+amount)
	if p.progress==p.goal:
		p.done = true
		p.completed_day = day

func describe(s,p: Dictionary) -> String:
	var parts := [KINDS[p.kind]]
	if p.phase!="":
		parts.append(STAGES[p.phase])
	if p.person!="":
		parts.append(s.profiles[p.person].name)
	if p.item!="":
		parts.append(s.catalog[p.item].name)
	if p.kind!="free":
		parts.append("%d/%d"%[p.progress,p.goal])
	if p.text!="":
		parts.append(p.text)
	return " · ".join(parts)
