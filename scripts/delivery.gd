extends RefCounted
## Only steps are public. Exposure is retained even if the road reopens before arrival.
var rules: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/delivery.json"))
var orders := []

func recipients(s) -> Array:
	var result := []
	for id in s.profiles:
		var report: Dictionary = s.guild.latest("person",id)
		var entry: Dictionary = s.journal.entries.get(id,{})
		if entry.is_empty() and report.is_empty():
			continue
		if entry.get("status","") in ["사망","전사"] or report.get("report",{}).get("status","")=="사망":
			continue
		if orders.any(func(o): return o.target==id and o.get("deceased",false)):
			continue
		result.append(id)
	return result

func warning(s,eta: int) -> bool:
	var paid: Dictionary = s.guild.latest("world","road")
	if not paid.is_empty() and paid.status not in ["종료","취소"] and paid.first<=eta and paid.last>=s.day:
		return true
	var active := false
	for line in s.journal.entries.get("jang",{}).get("lines",[]):
		if line.event=="road" and line.source in ["풍문","진행 중","종료","취소"]:
			active = line.source in ["풍문","진행 중"]
	return active

func summary(s,items: Dictionary) -> String:
	var parts: Array[String] = []
	for id in items:
		parts.append("%s %d개"%[s.catalog[id].name,items[id]])
	return ", ".join(parts)

func error(s,target: String,method: String,items: Dictionary) -> String:
	if s.invasion_reached() or not s.defense.result.is_empty():
		return "표행 접수가 끝났습니다."
	if target not in recipients(s):
		return "수령인을 선택하세요."
	if not rules.services.has(method):
		return "표행 방식을 선택하세요."
	var service: Dictionary = rules.services[method]
	if s.day+service.days>s.config.invasion_day:
		return "마교 침공일까지 도착할 수 없습니다."
	if s.silver<service.fee:
		return "배송비가 부족합니다."
	if items.is_empty():
		return "물품을 선택하세요."
	for id in items:
		if not s.catalog.has(id) or not items[id] is int or items[id]<=0 or items[id]>s.inventory.get(id,0):
			return "물품과 수량을 확인하세요."
	if s.slots_used(items)>rules.capacity:
		return "표행 공간이 부족합니다."
	return ""

func dispatch(s,target: String,method: String,items: Dictionary) -> bool:
	if error(s,target,method,items)!="":
		return false
	var service: Dictionary = rules.services[method]
	var eta := int(s.day+service.days)
	var order := {"id":"%s-delivery-%d"%[s.run_id,orders.size()+1],"target":target,"name":s.profiles[target].name,
		"items":items.duplicate(),"summary":summary(s,items),"costs":{},"method":method,"service":service.name,
		"fee":int(service.fee),"start":s.day,"initial":eta,"eta":eta,"arrival":0,"status":"배송 중",
		"exposed":s.world.active("road",s.day),"checked":false,"risk":"","processed":false,"received":false,
		"pending":false,"recovered":false,"steps":[],"effects":[],"last_check":s.day}
	for id in items:
		var count: int = items[id]
		var units: Array = s.unit_costs.get(id,[]).slice(0,count)
		units.resize(count)
		order.costs[id] = units
		s._issue_units(id,count)
		s.inventory[id] -= count
		if s.inventory[id]==0:
			s.inventory.erase(id)
	s.silver -= order.fee
	orders.append(order)
	for id in items:
		s.notebook.record(s,"delivery",target,id,items[id],"dispatch")
	_step(order,s.day,"표행 출발","%s · 제%d일 도착 예정"%[order.service,eta])
	s.Chronicle.postscript(s)
	if not s.current.is_empty():
		s._propose()
	return true

func _step(o: Dictionary,day: int,title: String,reason := "") -> void:
	if o.processed and not o.has("finished"):
		o.finished = day
	o.steps.append({"day":day,"title":title,"reason":reason,"text":title+(" · "+reason if reason!="" else "")})

func recover(s,id: String) -> bool:
	for o in orders:
		if o.id!=id or not o.pending or o.recovered or not s.defense.result.is_empty():
			continue
		var after: Dictionary = s.inventory.duplicate()
		for item in o.items:
			after[item] = int(after.get(item,0))+o.items[item]
		if s.slots_used(after)>s.capacity():
			return false
		for item in o.items:
			for unit in o.costs[item]:
				s._receive_units(item,1,unit)
				s.inventory[item] = int(s.inventory.get(item,0))+1
		o.pending = false
		o.recovered = true
		_step(o,s.day,"창고 회수")
		s.Chronicle.postscript(s)
		if not s.current.is_empty():
			s._propose()
		return true
	return false

func _risk(s,o: Dictionary) -> void:
	var stream := RandomNumberGenerator.new()
	stream.seed = hash([s.rng.seed,"delivery",o.start,orders.find(o)])
	var rule: Dictionary = rules.road
	var roll := stream.randi_range(1,int(rule.normal+rule.delay+rule.loss))
	o.checked = true
	o.risk = "정상"
	if roll>rule.normal+rule.delay:
		o.risk = "분실"
		o.status = "물품 분실"
		o.processed = true
		_step(o,s.day,o.status,"산길의 위험")
	elif roll>rule.normal:
		o.risk = "지연"
		_delay(s,o,int(rule.extra_days),"산길의 위험")

func _delay(s,o: Dictionary,days: int,reason: String) -> void:
	o.eta += days
	o.status = "배송 지연"
	_step(o,s.day,o.status,"%s · 제%d일로 변경"%[reason,o.eta])

func morning(s) -> void:
	var bonuses := {}
	for o in orders:
		if o.processed or o.last_check>=s.day:
			continue
		o.last_check = s.day
		o.exposed = o.exposed or s.world.active("road",s.day)
		var p: Dictionary = s.people[o.target]
		if not p.alive:
			o.status = "반송"
			o.processed = true
			o.deceased = true
			o.pending = true
			_step(o,s.day,o.status,"수령인 사망")
			recover(s,o.id)
			continue
		if s.day>=o.eta and o.exposed and not o.checked:
			_risk(s,o)
		if o.processed:
			continue
		if s.day>=o.eta:
			if p.activity.get("id","") in rules.away:
				_delay(s,o,maxi(1,int(p.activity.end)-s.day+1),"수령인 부재")
			else:
				_arrive(s,p,o,bonuses.get_or_add(p.id,{"bonus":false}))
		if not o.processed and s.invasion_reached():
			o.processed = true
			o.status = "미도착"
			_step(o,s.day,o.status,"침공 시점까지 전달하지 못함")

func _arrive(s,p: Dictionary,o: Dictionary,allowance: Dictionary) -> void:
	o.received = true
	o.processed = true
	o.arrival = s.day
	o.status = "전달 완료"
	_step(o,s.day,o.status)
	s.activities.reports.append("천하표국이 %s에게 짐을 전했다.  ·  %s"%[o.name,o.summary])
	for item in o.items:
		s.notebook.record(s,"delivery",o.target,item,o.items[item],"arrival")
		for i in o.items[item]:
			var request: Dictionary = s.pending_request(p,item)
			var record: Dictionary = s.receive_item(p,item,"delivery",request,s.economy.equipment(p),allowance,"",0,o.id)
			o.effects.append(record)
	s.journal.delivery(s,p,o)

func acknowledge(id: String) -> bool:
	var thanks := false
	for o in orders:
		if o.target==id and o.received and not o.get("thanked",false):
			o.thanked = true
			thanks = true
	return thanks
