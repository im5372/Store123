extends "res://scripts/ui_base.gd"

signal changed
signal tab_changed
signal confirmed

var shop
var selling := false
var item := ""
var count := 1
var buy_tab := _button("물품 매입")
var sell_tab := _button("물품 판매")
var ledger_button := _button("거래 장부")
var summary := _label("",18,GREEN)
var estimate := _label("",17)
var result := _label("",17)
var less := _button("−")
var more := _button("+")
var first := _button("최소")
var last := _button("전체")
var quantity := _label("",18)
var confirm := _button("",true)
var tabs := HBoxContainer.new()
var controls := VBoxContainer.new()

func build(s,parent: Control) -> void:
	shop = s
	parent.add_child(tabs)
	var title := _label("공급상인",21,WOOD)
	title.size_flags_horizontal = SIZE_EXPAND_FILL
	tabs.add_child(title)
	for b in [buy_tab,sell_tab,ledger_button]:
		tabs.add_child(b)
		b.custom_minimum_size.x = 114
	buy_tab.pressed.connect(change_tab.bind(false))
	sell_tab.pressed.connect(change_tab.bind(true))
	controls.add_child(HSeparator.new())
	for label in [summary,estimate,result]:
		controls.add_child(label)
	var row := HBoxContainer.new()
	controls.add_child(row)
	for b in [first,less,quantity,more,last,confirm]:
		row.add_child(b)
		if b!=quantity:
			b.custom_minimum_size.x = 60
	for b in [less,more]:
		b.custom_minimum_size.x = 44
	quantity.custom_minimum_size.x = 102
	quantity.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	confirm.size_flags_horizontal = SIZE_EXPAND_FILL
	first.pressed.connect(set_quantity.bind(1))
	last.pressed.connect(func(): set_quantity(shop.supplier_limit(item,selling)))
	less.pressed.connect(func(): set_quantity(count-1))
	more.pressed.connect(func(): set_quantity(count+1))
	confirm.pressed.connect(confirmed.emit)

func change_tab(mode: bool) -> void:
	if mode!=selling:
		selling = mode
		count = 1
		tab_changed.emit()

func set_quantity(value: int) -> void:
	count = value
	refresh(item)
	changed.emit()

func refresh(id: String) -> void:
	item = id
	_style_button(buy_tab,"물품 매입",not selling)
	_style_button(sell_tab,"물품 판매",selling)
	var limit: int = shop.supplier_limit(id,selling)
	count = clampi(count,1,maxi(limit,1))
	first.disabled = count<=1
	less.disabled = first.disabled
	last.disabled = count>=limit
	more.disabled = last.disabled
	confirm.disabled = limit==0
	quantity.text = "%d / %d개"%[count if limit else 0,limit]
	result.add_theme_color_override("font_color",INK)
	var side := "판매" if selling else "매입"
	confirm.text = side
	estimate.text = ""
	result.text = ""
	if id=="":
		summary.text = "창고에서 판매할 물품을 선택하세요." if selling else "목록에서 매입할 물품을 선택하세요."
		return
	var quote: Dictionary = shop.supplier_preview(id,selling,count)
	var product: Dictionary = shop.catalog[id]
	if selling:
		var basis: Dictionary = shop.sale_info(id,true)
		var paid := "매입가 기록 없음" if not basis.paid else "내 평균 매입가 "+_amount(basis.average)
		summary.text = "%s  ·  현재 판매가 %d은자    |    %s"%[product.name,quote.unit,paid]
	else:
		var diff := int(quote.unit)-int(product.buy_price)
		var comparison := "기준과 같음" if diff==0 else ("▲ %d 비쌈"%diff if diff>0 else "▼ %d 저렴"%-diff)
		summary.text = "%s  ·  매입가 %d은자   |   기준 %d   %s   ·   재고 %d개"%[product.name,quote.unit,product.buy_price,comparison,shop.supplier_quantity(id)]
	if limit==0:
		result.text = quote.error
		return
	confirm.text = "%s  %d은자"%[side,quote.total]
	estimate.text = "은자 %d → %d    ·    창고 %d → %d칸    ·    보유 %d → %d개"%[
		shop.silver,quote.balance,shop.slots_used(),quote.slots,shop.inventory.get(id,0),quote.quantity]
	if selling:
		if quote.known<count:
			result.text = "출고 원가 미확인 %d개  ·  전체 차익 미확인"%(count-quote.known)
		else:
			var margin: int = quote.total-quote.cost
			result.text = "선택분 매입 원가 %d은자    ·    예상 차익 %+d은자"%[quote.cost,margin]
			result.add_theme_color_override("font_color",GREEN if margin>0 else (Color("#ad421c") if margin<0 else INK))
	else:
		result.text = "총 지출 %d은자    ·    최대 매입 가능 %d개"%[quote.total,limit]

func receipt(trade: Dictionary) -> String:
	var title := "%s ×%d  ·  "%[trade.name,trade.quantity]
	if trade.action=="buy":
		title += "지출 %d은자"%trade.total
	else:
		title += "수입 %d은자"%trade.total
		if trade.known==trade.quantity:
			title += "  ·  손익 %+d은자"%(trade.total-trade.cost)
		else:
			title += "  ·  전체 손익 미확인"
	return title+"  ·  보유 %d개"%shop.inventory.get(trade.item,0)

func show_ledger(parent: Control) -> void:
	var page := PanelContainer.new()
	parent.add_child(page)
	page.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	page.add_theme_stylebox_override("panel",_style(PAPER,WOOD,0,40))
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation",14)
	page.add_child(col)
	var header := HBoxContainer.new()
	col.add_child(header)
	var back := _button("돌아가기")
	back.pressed.connect(page.queue_free)
	header.add_child(back)
	header.add_child(_label("   거래 장부     ·     제%d일     ·     보유 %d은자"%[shop.day,shop.silver],26,WOOD))
	var rows: Dictionary = shop.ledger()
	var names := {"supplier":"공급상인","visitor":"방문객","all":"합계"}
	for period in ["today","run"]:
		col.add_child(_label("오늘" if period=="today" else "이번 여정 누적",23,GREEN))
		var grid := GridContainer.new()
		grid.columns = 6
		grid.add_theme_constant_override("v_separation",8)
		col.add_child(grid)
		for text in ["거래처","매입 지출","판매 수입","매매 수지","확인된 실현 손익","원가 미확인"]:
			_cell(grid,text,MUTED)
		for key in names:
			var r: Dictionary = rows[key][period]
			_cell(grid,names[key],WOOD)
			_cell(grid,"%d은자"%r.spent if key!="visitor" else "—")
			_cell(grid,"%d은자"%r.income)
			_cell(grid,"%+d은자"%(r.income-r.spent))
			var value := "미확인" if r.unknown and not r.known else "%+d은자"%r.profit
			_cell(grid,value,GREEN if r.profit>0 else (Color("#ad421c") if r.profit<0 else INK))
			_cell(grid,"%d개"%r.unknown)
		col.add_child(HSeparator.new())
	col.add_child(_label("매매 수지 = 판매 수입 − 매입 지출. 실현 손익은 원가가 확인된 판매분만 합산합니다.",18,MUTED))
	col.add_child(_label("선물·교환·배송비·정보 구매·창고 확장은 제외합니다. 현재 은자에는 거래 외 지출도 반영됩니다.",18,MUTED))

func _cell(grid: GridContainer,text: String,color := INK) -> void:
	var label := _label(text,20,color)
	label.size_flags_horizontal = SIZE_EXPAND_FILL
	grid.add_child(label)
