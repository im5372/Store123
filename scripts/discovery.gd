extends RefCounted
## Public evidence is frozen on the original item-use row. The profile keeps
## only the first example and a replay-safe count per discovery.
const ACTIONS := {"sale":"판매","gift":"선물","swap":"교환","delivery":"표국 배송"}
const ACTIVITIES := {"harvest":"약초 채집","appraise":"약재 감별","stall":"약재 장사 연습","daily":"일상 수련","escort":"호위 임무","saber":"도법 수련",
	"tournament":"무림대회","mentor":"무공 지도","care":"환자 치료","old_care":"옛 부상 치료",
	"heal":"자가 치료","gather":"약초 채집","study":"의술 연구","retreat":"폐관수련",
	"acquisition":"물품 확보","aid":"응급 처치"}

static func describe(e: Dictionary) -> String:
	match e.activity:
		"acquisition":
			if e.effect in ["무기 장착","방어구 장착"]:
				return "쓰던 장비를 새것으로 바꿨다." if e.replaced else "새 장비를 갖췄다."
			return "요청한 약재를 구해 의술에 진전이 있었다." if e.get("progress_gain",0)>0 else ""
		"aid":
			return "위중한 상태가 안정됐다. 의원의 치료가 더 필요하다." if e.result=="위독 안정" else "상처가 예정보다 빨리 아물기 시작했다."
		"daily":
			var t: Dictionary = e.get("growth",{})
			if t.is_empty() or (t.before==t.after and t.from==t.to):
				return ""
			return e.effect+"에 활용해 기량을 갈고닦았다."
		"tournament":
			return "이 검을 들고 무림대회에 출전했다. · "+e.result
		"mentor":
			return "비급을 펴고 후배에게 검법을 가르쳤다. · "+e.result
		"care","old_care","heal":
			return "약재를 써서 상처를 치료했다." if e.result=="성공" or "회복했다" in e.result else "약재를 썼지만 치료에 실패했다."
		"retreat":
			return "영약을 복용하고 폐관수련을 마쳤다."
		"study":
			return "본초록을 펼쳐 약재의 성질을 연구했다." if e.item=="herbal_book" else "약재를 써서 치료법을 연구했다."
		"saber":
			return "비급의 초식을 따라 도법을 익혔다." if e.item=="basic_saber_manual" else "도를 휘두르며 초식을 연마했다."
		"appraise":
			if e.item=="herbal_book":
				return "약초꾼과 본초록을 대조하며 산약초를 살폈다."
			return "의원과 함께 산약초를 살피며 약재를 감별했다." if e.result=="성공" else ""
		"stall":
			return "산약초를 장에 내다 팔았다." if "성공" in e.result else ""
		"escort","gather","harvest":
			if e.item=="herb_hoe":
				return "호미로 흙을 고르며 약초를 찾았다."
			if e.item=="herb_basket":
				return "바구니에 약초를 더 담아 내려왔다."
			if e.effect=="부상 방지":
				return "호신부가 위기를 막아 다치지 않았다."
			if e.effect=="부상 위험 감소":
				return "방어구로 몸을 보호했다."
			return "건량을 먹으며 먼 길을 버텼다." if e.item=="rations" else "무기를 갖추고 호위에 나섰다."
	return ""

static func reveal(e: Dictionary,person: Dictionary,name: String) -> void:
	if person.is_empty() or not e.has("finished") or e.result=="" or "취소" in e.result:
		return
	var text := describe(e)
	if text=="" or e.result=="불참" or "미완료" in e.result:
		return
	var kind: String = e.activity
	if kind=="acquisition":
		kind = "replace" if e.replaced else "equip" if "장착" in e.effect else "progress"
	elif kind=="aid":
		kind = e.result
	elif kind in ["care","old_care","heal","mentor"]:
		kind += "_failed" if "실패" in e.result else "_completed"
	var growth: Dictionary = e.get("growth",{})
	if growth.get("actor")==e.owner and growth.from!=growth.to:
		text += " %s 경지에 올랐다."%growth.to
	e.public_use = {"id":"%s/%s/%s"%[e.owner,e.item,kind],"kind":kind,"name":name,
		"text":text,"activity":ACTIVITIES[e.activity],"rank":growth.to if growth.get("actor")==e.owner else person.get("rank","미확인"),
		"status":person.get("status","미확인"),"checked":person.get("status_day",0)}

static func collect(profile: Dictionary,people: Dictionary,run: String,generation: int,notices: Array) -> bool:
	var changed := false
	var index: Dictionary = profile.get_or_add("item_discoveries",{})
	for p in people.values():
		for i in p.get("item_effects",[]).size():
			var e: Dictionary = p.item_effects[i]
			if not e.has("public_use"):
				continue
			var info: Dictionary = e.public_use
			# Two doses spent together are one observation.
			var token := [info.id,e.finished,e.key]
			if e.phase=="instant":
				token.append(i)
			if not index.has(info.id):
				var first := info.duplicate()
				first.merge({"owner":e.owner,"item":e.item,"run":run,"generation":generation,
					"day":e.finished,"used":e.day,"method":e.method,"delivered":e.delivered,
					"receipt":e.get("receipt",""),"event":e.key,"activity_id":e.activity,"count":0,"last_run":"","observations":[]})
				index[info.id] = first
				notices.append(first)
			var d: Dictionary = index[info.id]
			if d.last_run!=run:
				d.last_run = run
				d.observations = []
			if token not in d.observations:
				d.observations.append(token)
				d.count += 1
				changed = true
	return changed

# No guesses from end-of-run inventory or from a victory alone.
static func migrate(profile: Dictionary,catalog: Dictionary) -> void:
	profile.item_discoveries = {}
	for row in profile.history:
		if not row.has("run_id") or not row.has("generation"):
			continue
		var report: Dictionary = row.get("report",{})
		var roster: Dictionary = report.get("roster",{})
		restore_evidence(roster,report.get("journal",{}),catalog)
		collect(profile,roster,row.run_id,row.generation,[])

static func restore_evidence(roster: Dictionary,journal: Dictionary,catalog: Dictionary) -> void:
	for id in roster:
		var person: Dictionary = journal.get(id,{})
		for e in roster[id].get("item_effects",[]):
			if e.has("evaluated") or e.has("public_use") or not e.has("finished") or not catalog.has(e.item):
				continue
			var name: String = catalog[e.item].name
			for line in person.get("lines",[]):
				if line.day!=e.finished or name not in line.text:
					continue
				if (e.activity=="acquisition" and e.effect in line.text and line.source in ACTIONS.values()) or (e.activity=="aid" and line.source=="치료") or (e.activity=="daily" and line.source=="소식" and e.effect in line.text):
					reveal(e,{"rank":e.get("growth",{}).get("to","미확인")},name)
					break
