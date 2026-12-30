extends RefCounted
## Public snapshots, independent of private inventories, schedules and event rolls.
var chapters := {}
var read_pages := {}
var entries := {}
var announcements := []

# Public notices only. Never reconstruct a schedule from private event dates.
func announce(day: int, key: String, status: String, text: String) -> void:
	var row := {"day":day,"event":key,"source":status,"text":text}
	if row not in announcements:
		announcements.append(row)

func migrate_notices(s) -> void:
	for id in entries:
		for line in entries[id].lines:
			if line.source!="예정" or not line.has("start"):
				continue
			var old: String = line.text
			var message: String = s.story.words[id][line.event][0]
			line.text = message
			line.source = "풍문"
			line.status = "풍문"
			line.erase("start")
			line.erase("end")
			for visit in s.people[id].visits:
				for i in visit.lines.size():
					visit.lines[i] = visit.lines[i].replace(old,message)
			for speech in s.story.spoken:
				if speech.text==old:
					speech.text = message
					speech.values.erase("start")
					speech.values.erase("end")
	for alert in s.world.alerts:
		var recorded := false
		for entry in entries.values():
			if entry.lines.any(func(line): return line.day==s.day and line.text==alert):
				recorded = true
				break
		if not recorded:
			announce(s.day,"","공고",alert)

func _log(entry: Dictionary, day: int, source: String, text: String, key: String = "") -> void:
	var sequence := 0
	for person in entries.values():
		sequence += person.lines.size()
	entry.lines.append({"day":day,"sequence":sequence,"source":source,"text":text,"event":key})

func _request(shop, entry: Dictionary, p: Dictionary) -> void:
	var names: Array[String] = []
	var missing: Dictionary = {} if p.requests.is_empty() else shop._missing(p.requests[0], p.stock)
	for item in missing:
		names.append("%s ×%d" % [shop.catalog[item].name, missing[item]])
	var description := "없음" if names.is_empty() else " 또는 ".join(names)
	if description != entry.need:
		entry.need = description
		entry.need_day = shop.day
		if not names.is_empty():
			_log(entry, shop.day, "요청", description + " · " + p.requests[0].line,p.requests[0].get("event",""))

func observe(shop,p: Dictionary,entry: Dictionary) -> void:
	entry.stock_day = shop.day
	entry.rations = int(p.stock.get("rations",0))
	if p.path=="medical":
		entry.medicine = shop.economy.equipment(p).medicine

func meet(shop) -> void:
	var p: Dictionary = shop.current
	var profile: Dictionary = shop.profiles[p.id]
	var first := not entries.has(p.id)
	if first:
		entries[p.id] = {"name":profile.name,"role":profile.role,"lines":[],"need":"","resolved":[]}
	var entry: Dictionary = entries[p.id]
	observe(shop,p,entry)
	entry.rank_day = shop.day
	entry.rank = p.rank
	entry.progress = p.progress
	entry.favor = p.favor
	entry.relation = shop.relationship()
	entry.status = "옛 부상" if p.injured else "방문 가능"
	entry.status_day = shop.day
	_log(entry, shop.day, "방문", "첫 만남" if first else "다시 만났다.")
	_request(shop, entry, shop.current)

func trade(shop, record: Dictionary, solved: bool) -> void:
	var entry: Dictionary = entries[shop.current.id]
	var action: String = {"sale":"판매","gift":"선물","swap":"교환"}[record.action]
	var text: String = shop.catalog[record.given].name
	if record.taken != "":
		text += " ↔ " + shop.catalog[record.taken].name
	if record.price:
		text += " · %d은자" % record.price
	if solved:
		if not record.acquired:
			entry.resolved.append(shop.catalog[record.given].name)
		text += " · 물품 확보" if record.acquired else " · 요청 해결"
	if record.favor:
		text += " · 호감도 %d → %d"%[shop.current.favor-record.favor,shop.current.favor]
	if record.get("consumed",false):
		text += " · 치료에 사용"
	if record.get("progress_gain",0)>0:
		text += " · 성장 진척"
	if record.has("equipped"):
		text += " · "+record.equipped
		var previous: String = record.previous.get({"무기 장착":"weapon","방어구 장착":"armor"}.get(record.equipped,""),"")
		if previous!="":
			text += " ("+shop.catalog[previous].name+" → "+shop.catalog[record.given].name+")"
	observe(shop,shop.current,entry)
	entry.equipment = shop.current.equipment.duplicate(true)
	entry.progress = shop.current.progress
	_log(entry, shop.day, action, text,record.event)
	entry.favor = shop.current.favor
	entry.relation = shop.relationship()
	_request(shop, entry, shop.current)

func confirm(shop, p: Dictionary, text: String, status: String, key: String = "") -> bool:
	if not entries.has(p.id):
		return false
	var entry: Dictionary = entries[p.id]
	_log(entry, shop.day, "소식", text, key)
	entry.rank_day = shop.day
	entry.rank = p.rank
	entry.progress = p.progress
	if status != "":
		entry.status = status
		entry.status_day = shop.day
	return true

func request_news(shop, p: Dictionary, solved: bool, reason: String = "스스로 마련해 요청 해결") -> void:
	if not entries.has(p.id):
		return
	var entry: Dictionary = entries[p.id]
	if solved and entry.need != "없음":
		_log(entry, shop.day, "소식", entry.need + " · " + reason)
	_request(shop, entry, p)

# Keep the encounter registry separate: buying a dossier grants no future NPC reports.
func ledger(s) -> Dictionary:
	var result := entries.duplicate()
	var copied := {}
	for r in s.guild.records:
		if r.kind!="person":
			continue
		var entry: Dictionary = result.get_or_add(r.target,{"name":s.profiles[r.target].name,"role":"미조우","lines":[]})
		if not copied.has(r.target):
			entry = entry.duplicate(true)
			result[r.target] = entry
			copied[r.target] = true
		var met := entries.has(r.target)
		var count: int = entries[r.target].lines.size() if met else 0
		var index: int = entry.lines.size()-count+mini(count,r.position)
		entry.lines.insert(index,{"day":r.day,"source":"개방","text":r.report.text})
		if met and count==r.position:
			entry.status = r.report.status
			entry.status_day = r.day
			entry.need = r.report.need
			entry.need_day = r.day
	for o in s.delivery.orders:
		if not o.get("unmet",false) or not result.has(o.target):
			continue
		var lines: Array = result[o.target].lines
		var at := 0
		while at<lines.size() and (lines[at].day<o.arrival or (lines[at].day==o.arrival and lines[at].source=="표국 배송")):
			at += 1
		lines.insert(at,{"day":o.arrival,"source":"표국 배송","text":o.message,"event":o.id})
	for line in announcements:
		if line.get("unmet",false) and result.has(line.actor):
			var lines: Array = result[line.actor].lines
			var at := 0
			while at<lines.size() and lines[at].day<=line.day:
				at += 1
			lines.insert(at,line)
	return result

func health(s,p: Dictionary,message: String,status: String) -> void:
	s.activities.reports.append(message)
	var line := {"day":s.day,"event":"aid-"+p.id,"source":"치료","text":message,"actor":p.id}
	line.status = status
	line.support = p.aid.duplicate()
	announcements.append(line)
	if entries.has(p.id):
		var entry: Dictionary = entries[p.id]
		entry.status = status
		entry.status_day = s.day
		_log(entry,s.day,"치료",message,line.event)
	else:
		line.unmet = true

func delivery(s,p: Dictionary,o: Dictionary) -> void:
	o.message = "천하표국을 통해 %s 전달"%o.summary
	for effect in o.effects:
		if effect.solved:
			o.message += " · "+s.catalog[effect.given].name+(" 확보" if effect.acquired else " 요청 해결")
	if not entries.has(p.id):
		o.unmet = true
		return
	var entry: Dictionary = entries[p.id]
	_log(entry,s.day,"표국 배송",o.message,o.id)
	for effect in o.effects:
		if effect.solved and not effect.acquired:
			entry.resolved.append(s.catalog[effect.given].name)
	entry.favor = p.favor
	entry.relation = s.story.words.relations[s.tier(p.favor)].name
	entry.progress = p.progress
	entry.equipment = p.equipment.duplicate(true)
	_request(s,entry,p)
