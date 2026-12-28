extends RefCounted
## Inventory is authoritative. Equipment is a projection, never a second stock.
var rules: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/economy.json"))

func _best(p: Dictionary,order: Array) -> String:
	for item in order:
		if p.stock.get(item,0)>0:
			return item
	return ""

func equipment(p: Dictionary) -> Dictionary:
	if p.path in ["gathering","medical"]:
		var medicines := {}
		for item in rules.medicine_value:
			if p.stock.get(item,0)>0:
				medicines[item] = p.stock[item]
		if p.path=="gathering":
			var gear := {"weapon":"","armor":_best(p,rules.armor),"medicine":medicines}
			for tool in rules.field_tools:
				if p.stock.get(tool,0)>0:
					gear[tool] = tool
			return gear
		return {"medicine":medicines,"tool":_best(p,rules.medical_tools)}
	return {"weapon":_best(p,rules.weapons[p.id]),"armor":_best(p,rules.armor),
		"manual":_best(p,rules.manuals.get(p.id,[]))}

func initialize(p: Dictionary) -> void:
	p.equipment = equipment(p)
	var initial := int(rules.weapon_value.get(p.equipment.get("weapon",""),0))
	# Pre-equipment saves may retain evidence of a sword lost to breakage.
	if not p.has("weapon_peak") and p.id=="baek" and p.attempted.has("break"):
		initial = maxi(initial,int(rules.weapon_value.iron_sword))
	p.merge({"weapon_peak":initial,"income":[],"last_job":0})

func upgrade(p: Dictionary,item: String) -> bool:
	if p.path != "martial":
		return false
	for order in [rules.weapons[p.id],rules.armor]:
		if item in order:
			var old := _best(p,order)
			return old != "" and order.find(item)<order.find(old)
	return false

func wants_upgrade(s,p: Dictionary) -> bool:
	if p.path != "martial":
		return false
	for order in [rules.weapons[p.id],rules.armor]:
		for item in order:
			if upgrade(p,item) and (p.silver>=s.visitor_price(item) or s.inventory.get(item,0)>0):
				return true
	return false

func can_release(p: Dictionary,item: String,give: String) -> bool:
	if p.stock.get(item,0)>1:
		return true
	var gear := equipment(p)
	if item == gear.get("manual",""):
		return false
	if item in [gear.get("weapon",""),gear.get("armor","")]:
		var order: Array = rules.armor if item in rules.armor else rules.weapons[p.id]
		return give in order and upgrade(p,give)
	return true

func upgrade_offer(s,p: Dictionary,sent: Dictionary) -> Dictionary:
	if p.path != "martial":
		return {}
	for order in [rules.weapons[p.id],rules.armor]:
		var take := _best(p,order)
		if take=="" or p.stock[take]<=sent.get(take,0):
			continue
		for item in order:
			if s.inventory.get(item,0)>0 and upgrade(p,item):
				return {"take":take,"give":item}
	return {}

func spare(p: Dictionary,sent: Dictionary,give: String) -> String:
	for item in rules.weapon_value.keys()+rules.armor:
		if item!=give and p.stock.get(item,0)>sent.get(item,0) and can_release(p,item,give):
			return item
	return ""

func received(s,p: Dictionary,record: Dictionary,required: bool,old: Dictionary) -> void:
	var item: String = record.given
	p.equipment = equipment(p)
	var points := 0
	var reason := ""
	if p.path=="medical":
		if required and rules.medicine_value.get(item,0)>0:
			points = int(rules.medicine_value[item])
			reason = "요청 약재 확보"
	else:
		if p.equipment.weapon==item and old.weapon!=item:
			var value := int(rules.weapon_value[item])
			points = maxi(0,value-p.weapon_peak)
			p.weapon_peak = maxi(p.weapon_peak,value)
			reason = "무기 장착"
		elif p.equipment.armor==item and old.armor!=item:
			reason = "방어구 장착"
	if reason=="":
		return
	record.equipped = reason
	record.previous = old
	var before: float = p.progress
	s.activities._gain(p,points)
	record.progress_gain = p.progress-before
	var source: Dictionary = p.sources[item].back()
	var event := {"id":"acquisition","key":record.event}
	var entry: Dictionary = s.activities.effects.record(p,item,source,s.day,event,"instant",reason,false)
	entry.replaced = (item == p.equipment.get("weapon","") and old.weapon != "") or (item == p.equipment.get("armor","") and old.armor != "")
	entry.previous = old.duplicate(true)
	entry.progress_gain = record.progress_gain
	s.activities.effects.finish(p,event,s.day,reason)
	p.training.append({"day":s.day,"actor":p.id,"event":"acquisition","activity":reason,
		"support":[source],"before":before,"after":p.progress,"from":p.rank,"to":p.rank,
		"attempt":false,"used":{item:1},"key":record.event})

func _pay(s,p: Dictionary,event: Dictionary,source: String,amount: int,public := true) -> void:
	if event.has("payment") or not p.alive or s.invasion_reached() or amount<=0:
		return
	var payment := {"day":s.day,"source":source,"amount":amount,"activity":event.id,"key":event.get("key","")}
	p.silver += amount
	event.payment = payment
	p.income.append(payment)
	if public and s.journal.entries.has(p.id):
		s.journal._log(s.journal.entries[p.id],s.day,"수입","%s · %d은자" % [source,amount],payment.key)

func contest(s,p: Dictionary,event: Dictionary) -> void:
	_pay(s,p,event,"무림대회 "+event.result+" 상금",int(rules.tournament.get(event.result,0)))

func special(s,p: Dictionary,event: Dictionary,amount: int) -> void:
	_pay(s,p,event,s.activities.rules.events[event.id].title+" 사례금",amount)

func _stream(s,p: Dictionary,key: String) -> RandomNumberGenerator:
	var stream := RandomNumberGenerator.new()
	stream.seed = hash([s.rng.seed,"income",s.day,p.id,key])
	return stream

func treatment(s,event: Dictionary) -> void:
	if event.id not in ["care","old_care"] or event.result!="성공" or event.end>s.day:
		return
	var doctor: Dictionary = s.people[event.actor]
	var kind: String = event.id
	if kind=="care" and event.condition in ["중상","위독"]:
		kind = "serious"
	var bounds: Array = rules.treatment[kind]
	var amount := _stream(s,doctor,event.key).randi_range(bounds[0],bounds[1])
	_pay(s,doctor,event,"지역 의원회 치료 지원금",amount)

func commission(s,p: Dictionary,event: Dictionary) -> void:
	if p.path=="gathering" or p.last_job>=s.day or s.activities.busy(p,s.day) or s.invasion_reached():
		return
	p.last_job = s.day
	var spec: Dictionary = rules.commission
	var stream := _stream(s,p,"commission")
	if stream.randi_range(1,100)<=spec.chance:
		_pay(s,p,event,spec.jobs[p.id],stream.randi_range(spec.pay[0],spec.pay[1]),false)
