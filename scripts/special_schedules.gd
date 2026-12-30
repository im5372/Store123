extends RefCounted

const SPAN := preload("res://scripts/major_events.gd").SPAN
var rules: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/special_schedules.json"))
# Each non-cancelled row reserves one use in its own segment, including after completion.
var records := []

func at(day: int) -> Dictionary:
	for e in records:
		if e.day==day and e.status!="취소됨":
			return e
	return {}

func remaining(day: int,except_id := 0) -> int:
	var count := int(rules.limit_per_segment)
	for e in records:
		if e.id!=except_id and e.status!="취소됨" and e.segment==floori(float(day-1)/SPAN):
			count -= 1
	return maxi(count,0)

func blocked(s,day: int,except_id := 0) -> String:
	if day>=s.config.invasion_day:
		return "마교 침공일부터는 개최할 수 없습니다."
	if day<=s.day:
		return "내일부터 예약할 수 있습니다."
	var existing := at(day)
	if not existing.is_empty() and existing.id!=except_id:
		return "이미 예약된 날짜입니다."
	if remaining(day,except_id)==0:
		return "이 구간의 특별 일정 기회를 모두 사용했습니다."
	return ""

func reason(s,id: String,day: int) -> String:
	if not s.people.has(id) or not s.journal.entries.has(id) or s.people[id].visits.is_empty():
		return "아직 만나지 못한 인물입니다."
	var p: Dictionary = s.people[id]
	if not p.alive or p.get("missing",false):
		return "연락이 닿지 않습니다."
	if s.activities.busy(p,s.day):
		if p.hurt_until==-1 or p.hurt_until>=s.day:
			return "부상으로 쉬고 있습니다."
		return "다른 활동 중이라 방문할 수 없습니다."
	if p.available>day:
		return "아직 다시 방문하기 어렵습니다."
	return ""

func guests(s,day: int) -> Array:
	var ids := []
	for id in s.journal.entries:
		if reason(s,id,day)=="":
			ids.append(id)
	return ids

func reserve(s,day: int,kind: String,target := "",old_day := 0) -> bool:
	var old := at(old_day)
	if old_day and (old_day<=s.day or old.get("status")!="예약됨"):
		return false
	var rule: Dictionary = rules.events.get(kind,{})
	if blocked(s,day,old.get("id",0))!="" or rule.is_empty() or rule.cost!=0 or rule.unlock!="":
		return false
	match rule.effect:
		"visit":
			if rule.person_condition!="met_available" or reason(s,target,day)!="":
				return false
		"stock":
			if target!="":
				return false
		_: return false
	var e := {"id":records.size()+1,"kind":kind,"day":day,"booked":s.day,"segment":floori(float(day-1)/SPAN),
		"title":"[%s] %s"%[rule.mark,rule.name],"target":target,"status":"예약됨","stock":{},
		"executed":false,"result":"","reason":"","cancelled":0}
	if target!="":
		e.title += " · "+s.profiles[target].name
	if not old.is_empty():
		e.id = old.id
		records[old.id-1] = e
	else:
		records.append(e)
	return true

func cancel(s,day: int) -> bool:
	var e := at(day)
	if day<=s.day or e.get("status")!="예약됨":
		return false
	_cancel(e,s.day,"점주가 예약을 취소했습니다.")
	s.Chronicle.postscript(s)
	return true

func _cancel(e: Dictionary,day: int,message: String) -> void:
	e.status = "취소됨"
	e.reason = message
	e.cancelled = day

func morning(s) -> void:
	var e := at(s.day)
	if e.get("status")!="예약됨":
		return
	e.status = "개최 중"
	if e.target!="":
		check_guest(s)
		return
	var rule: Dictionary = rules.events[e.kind]
	var pool := []
	for id in s.supplier_ids():
		if id not in s.new_today and s.catalog[id].category in rule.categories and not s.world.special_stock(id,s.day):
			pool.append(id)
	var stream := RandomNumberGenerator.new()
	stream.seed = hash([s.rng.seed,"shop_event",s.day,e.kind])
	var lines := []
	for i in mini(pool.size(),int(rules.extra_types)):
		var id: String = pool.pop_at(stream.randi_range(0,pool.size()-1))
		s.add_supply(id)
		e.stock[id] = s.new_today[id]
		lines.append("%s ×%d"%[s.catalog[id].name,e.stock[id]])
	e.executed = true
	e.result = "추가 입고 · "+", ".join(lines) if lines else "오늘은 추가로 들여올 품목이 없습니다."

func check_guest(s) -> String:
	var e := at(s.day)
	if e.get("status")!="개최 중" or e.target=="" or e.executed:
		return ""
	var message := reason(s,e.target,s.day)
	if message!="":
		_cancel(e,s.day,message)
		return ""
	return e.target

func assign(s,limit: int) -> void:
	var id := check_guest(s)
	if id=="" or id in s.queue:
		return
	if s.queue.size()>=limit:
		_cancel(at(s.day),s.day,"긴급한 방문이 겹쳐 자리가 없습니다.")
	else:
		s.queue.append(id)

func visited(s,id: String) -> void:
	var e := at(s.day)
	if e.get("status")=="개최 중" and e.target==id and not e.executed:
		e.executed = true
		e.result = "초청 방문 완료"
		s.visit.purposes.append("인연 초청")

func finish(s) -> void:
	var e := at(s.day)
	if e.get("status")=="개최 중" and e.executed:
		e.status = "완료"

func notice(s) -> String:
	for i in range(records.size()-1,-1,-1):
		var e: Dictionary = records[i]
		if e.day!=s.day:
			continue
		if e.status=="취소됨":
			if e.cancelled==s.day:
				return e.title+" 취소 · "+e.reason
			continue
		if e.target!="" and not e.executed:
			return e.title+" · 오늘 찾아올 예정입니다."
		return e.title+" · "+e.result
	return ""
