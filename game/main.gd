extends "res://band.gd"
var repo=preload("res://repository.gd").new()
var job
var slot=0
var debt_ms=0
var timer=0.
var monitor=0
var notice=''
var last_tick=Time.get_ticks_msec()
var testing=OS.is_debug_build() and OS.get_cmdline_user_args().has("qa")
var files=[]
var settings=ConfigFile.new()
var file="user://window.cfg"

func _ready():
	Engine.max_fps=60
	get_tree().auto_accept_quit=false
	if testing:
		repo.root="user://qa-"+str(OS.get_process_id())+"/"
	else:
		settings.load(file)
		monitor=settings.get_value("window","screen",0)
		top=settings.get_value("window","top",false)
	if not testing and not repo.acquire():
		printerr("Startup ",repo.exit_code," ",repo.warning)
		if DisplayServer.get_name()!="headless": OS.alert(repo.warning,"Meme Ghetto AFK Adventures")
		get_tree().quit(repo.exit_code)
		return
	setup()
	profiles()
	print("AFK_READY ",ProjectSettings.get_setting("application/config/version")," profiles=",ProjectSettings.globalize_path(repo.root)," slots=",files.size())
	if testing: demo()

var desk:Window
var canvas:Control
var scroller:ScrollContainer
var panel_buttons=[]
var panel_frame=0
var display_check=0.
var main_dpi=0.
var main_screen=-1
var geom=Rect2i()
var pref=60
var framed=false
var factor=1.
var pinned=false
var passthrough=false
var search=""
var zone_pick=-1
var editing=false
var marked={}
var detail=false
var bulk=""
var skill_art=[preload("res://art0_alpha.png"),preload("res://art1_alpha.png"),preload("res://art2_alpha.png")]

func setup():
	make_bell()
	var keys=["geom","framed","pref","factor","zoom","pinned","effects","particles","numbers","compact","chime"]
	for k in keys: set(k,settings.get_value("v2",k,get(k)))
	Engine.max_fps=pref
	get_window().size_changed.connect(resized)
	get_window().focus_exited.connect(dismiss_menu)
	volume=settings.get_value("sound","volume",50)
	muted=settings.get_value("sound","muted",false)
	apply_audio()
	pinned=false
func dismiss_menu():
	mini_menu=false
func display_factor(screen):
	var dpi=DisplayServer.screen_get_dpi(screen)
	return clampf(roundf(dpi/24.)*.25,1.,2.5)
func fit_panel(dim,space,ratio):
	var safe=space.size-Vector2i(20,65)
	var fit=minf(ratio,minf(float(safe.x)/dim.x,float(safe.y)/dim.y))
	return Vector2i((Vector2(dim)*fit).floor())
func bounded_size(requested,minimum,limit):
	var ratio=minf(1.,minf(limit.x/requested.x,limit.y/requested.y))
	return Vector2i((requested*ratio).round()).max(minimum).min(limit)

func update_display(w,ctx):
	if w.mode!=Window.MODE_WINDOWED: return
	var screen=w.current_screen
	var dpi=display_factor(screen)
	var main=w==get_window()
	var previous=main_dpi if main else ctx.get("dpi",dpi)
	var space=DisplayServer.screen_get_usable_rect(screen)
	if space.size.x<100 or space.size.y<100: return
	if main:
		if main_screen==screen and dpi==previous and ctx.get("space")==space: return
		main_screen=screen
		main_dpi=dpi
		monitor=screen
	elif ctx.get("screen",-1)==screen and dpi==previous and ctx.get("space")==space:
		return
	ctx.screen=screen
	ctx.space=space
	ctx.dpi=dpi
	var margin=Vector2i.ZERO if main and w.borderless else Vector2i(10,34)
	var limit=space.size-margin*2 if main else space.size-Vector2i(20,65)
	var minimum=Vector2i(400,150) if main else fit_panel(w.content_scale_size,space,.75)
	if ctx.get("applied",Vector2i.ZERO)!=w.size or not ctx.has("logical"):
		ctx.logical=Vector2(w.size)/maxf(previous,1.)
	var desired=ctx.logical*dpi
	if main: w.max_size=limit
	else: w.min_size=minimum
	var adjusted=bounded_size(desired,minimum,limit)
	if w.size!=adjusted: w.size=adjusted
	ctx.applied=adjusted
	var pos=w.position.clamp(space.position+margin,space.end-adjusted-(margin if main else Vector2i(10,31)))
	if pos!=w.position: w.position=pos
	if main: resized()

var main_display={}
func restore_panel(c):
	var w=c.win
	var screen=clampi(settings.get_value("panel_monitor",c.title,get_window().current_screen),0,DisplayServer.get_screen_count()-1)
	var space=DisplayServer.screen_get_usable_rect(screen)
	var dpi=display_factor(screen)
	c.screen=screen
	c.dpi=dpi
	c.space=space
	var saved=settings.get_value("panels",c.title,Rect2i())
	var size=fit_panel(w.content_scale_size,space,clampf(factor,.75,1.5)*dpi)
	var low=fit_panel(w.content_scale_size,space,.75)
	if saved.has_area():
		var old_dpi=settings.get_value("panel_dpi",c.title,dpi)
		var logical=settings.get_value("panel_logical",c.title,Vector2(saved.size)/maxf(.75,old_dpi))
		if not logical is Vector2 or not logical.is_finite() or logical.x<=0 or logical.y<=0: logical=Vector2(saved.size)/maxf(.75,old_dpi)
		c.logical=logical
		var requested=logical*dpi
		var limit=space.size-Vector2i(20,65)
		size=bounded_size(requested,low,limit)
	w.min_size=low
	w.size=size
	if not saved.has_area(): c.logical=Vector2(size)/dpi
	c.applied=size
	var pos=saved.position if saved.has_area() else space.position+(space.size-size)/2+Vector2i.ONE*int(windows.size()*13)
	w.position=pos.clamp(space.position+Vector2i(10,34),space.end-w.size-Vector2i(10,31))
func area():
	monitor=clampi(monitor,0,DisplayServer.get_screen_count()-1)
	return DisplayServer.screen_get_usable_rect(monitor)
func remember():
	if testing: return
	if s and get_window().mode==Window.MODE_WINDOWED:
		geom=Rect2i(get_window().position,get_window().size)
		monitor=get_window().current_screen
	for ctx in windows.values():
		if ctx.win.visible: remember_one(ctx)
	settings.set_value("sound","volume",volume)
	settings.set_value("sound","muted",muted)
	for k in ["geom","framed","pref","factor","zoom","pinned","effects","particles","numbers","compact","chime"]: settings.set_value("v2",k,get(k))
	settings.set_value("window","top",top)
	settings.set_value("window","screen",monitor)
	if s: settings.set_value("window","dpi",display_factor(monitor))
	settings.save(file)
func resized():
	var w=get_window().size
	if w.x<1 or w.y<1: return
	var k=min(w.x/1220.,w.y/432.) if not s else min(max(display_factor(get_window().current_screen),w.y/260.),w.x/400.,w.y/150.,2.5)
	scale=Vector2.ONE*k
	width=roundi(w.x/k)
	height=roundi(w.y/k)
	band=height
	buttons.clear()
func pass_update():
	var win=get_window()
	if not passthrough or s.is_empty():
		if win.mouse_passthrough: win.mouse_passthrough=false
		return
	var m=DisplayServer.mouse_get_position()-win.position
	var ignore=passthrough and not s.is_empty() and not (m.x>win.size.x-410*scale.x and m.y>win.size.y-59*scale.y)
	if win.mouse_passthrough!=ignore: win.mouse_passthrough=ignore
func layout():
	if DisplayServer.get_name()=="headless": return
	var space=area()
	var win=get_window()
	var margin=Vector2i(9,34) if framed and s else Vector2i.ZERO
	win.borderless=not framed or not s
	win.min_size=Vector2i(400,150)
	win.max_size=space.size-margin*2
	var dim=fit_panel(Vector2i(1220,432),space,display_factor(monitor)) if not s else geom.size if geom.has_area() else fit_panel(Vector2i(500,180),space,display_factor(monitor))
	main_screen=monitor
	main_dpi=display_factor(monitor)
	main_display={"space":space}
	if s and geom.has_area():
		var saved_dpi=settings.get_value("window","dpi",main_dpi)
		dim=bounded_size(Vector2(dim)*(main_dpi/maxf(.75,saved_dpi)),win.min_size,win.max_size)
	win.size=dim.clamp(win.min_size,win.max_size)
	var pos=space.position+(space.size-win.size)/2
	if s:
		if geom.has_area(): pos=geom.position
		if pinned or not geom.has_area(): pos.y=space.end.y-win.size.y-margin.y
	win.position=pos.clamp(space.position+margin,space.end-win.size-margin)
	win.always_on_top=top and not testing
	resized()
var windows={}
var volume=50
var mini_menu=false
var camp_id=5
var history_page=0
var adjusting=false
var plan={}
var skipped=0
var select_mode=false
var unlock_id=-1
var max_level=100
var rare_mask=0
var task_busy=false
var task_label=""
func apply_audio():
	AudioServer.set_bus_mute(0,muted or volume==0)
	AudioServer.set_bus_volume_db(0,linear_to_db(max(.001,volume*.01)))
func remember_one(c):
	if c.title=="Склад" and c.win.mode==Window.MODE_WINDOWED:
		settings.set_value("panels",c.title,Rect2i(c.win.position,c.win.size))
		settings.set_value("panel_monitor",c.title,c.win.current_screen)
		var dpi=c.get("dpi",1.)
		settings.set_value("panel_dpi",c.title,dpi)
		var logical=c.logical if c.get("applied")==c.win.size else Vector2(c.win.size)/dpi
		settings.set_value("panel_logical",c.title,logical)
func bind_panel(c):
	desk=c.win
	tab=c.title
	canvas=c.view
	panel_buttons=c.actions
	chosen=c.choice
	hovered_uid=c.hover
	slot_hover=c.hit
func store_panel(c):
	c.choice=chosen
	c.hover=hovered_uid
	c.hit=slot_hover
const LEFT_TABS=["Умения","Таланты","Сравнение","Статистика","Находки","Параметры"]
var newest_side=""
var item_kind=0
var swap_uid=-1
var target_slot=-1
var bag_msg=""
var cell_hits=[]
var center_tab=""

func dock_area(hub):
	return DisplayServer.screen_get_usable_rect(hub.current_screen)

func fit_center_tab(side,space,scale_hint):
	var w=side.win
	var base=w.content_scale_size
	var limit=minf(float(space.x)/base.x,float(space.y)/base.y)
	if limit>=.75:
		w.size=Vector2i(Vector2(base)*clampf(scale_hint,.75,limit))
		return
	# Keep the canvas and its hit regions in logical pixels on tiny displays.
	var scroll=ScrollContainer.new()
	side.scroll=scroll
	side.original_size=base
	var logical=Vector2i((Vector2(space)/.75).floor()).min(base+Vector2i(16,16))
	w.min_size=Vector2i.ZERO
	w.content_scale_size=logical
	w.size=Vector2i(Vector2(logical)*.75)
	w.add_child(scroll)
	scroll.size=logical
	side.view.reparent(scroll,false)
	side.view.custom_minimum_size=base

func restore_center_tab(side):
	if not side.has("scroll"): return
	side.view.reparent(side.win,false)
	side.view.position=Vector2.ZERO
	side.view.custom_minimum_size=Vector2.ZERO
	side.view.size=side.original_size
	side.win.content_scale_size=side.original_size
	side.win.min_size=side.original_size*.75
	side.scroll.queue_free()
	side.erase("scroll")
	side.erase("original_size")

func dock():
	if not windows.has("Склад"): return
	var hub=windows["Склад"].win
	if not hub.visible: return
	if hub.mode==Window.MODE_MINIMIZED:
		for c in windows.values():
			if c.title!="Склад" and c.win.visible: close_one(c)
		return
	var area_rect=dock_area(hub)
	if area_rect.size.x<=0: return
	if hub.size.x>area_rect.size.x-20 and area_rect.size.x-20>=hub.min_size.x:
		hub.size=bounded_size(Vector2(hub.size),hub.min_size,area_rect.size-Vector2i(20,65))
	var sides=[]
	var span=hub.size.x
	var dx=0
	for c in windows.values():
		if c.win.visible and c.win!=hub:
			sides.append(c)
	if sides.size()==2:
		var total_width=sides[0].win.content_scale_size.x+sides[1].win.content_scale_size.x
		if total_width*.8+hub.size.x+26>area_rect.size.x:
			var older=sides[0] if sides[1].title==newest_side else sides[1]
			close_one(older)
			sides.erase(older)
	if sides.size()==1:
		var side=sides[0]
		var base=side.win.content_scale_size
		if maxi(323,hub.min_size.x)+ceili(base.x*.75)+26>area_rect.size.x:
			center_tab=side.title
			fit_center_tab(side,area_rect.size-Vector2i(16,16),hub.size.y/650.)
			var offset=Vector2i(8,8)
			side.win.position=hub.position.clamp(area_rect.position+offset,area_rect.end-side.win.size-offset)
			hub.hide()
			side.view.queue_redraw()
			return
	for c in sides:
		var w=c.win
		var sz=Vector2(w.content_scale_size)
		var k=minf(hub.size.y/650.,minf((area_rect.size.y-50.)/sz.y,(area_rect.size.x-hub.size.x-22.)/sz.x))
		if sides.size()==2 and windows[newest_side].win.visible:
			var total=0.
			for side in sides:
				if side.win.visible: total+=side.win.content_scale_size.x
			k=minf(k,(area_rect.size.x-hub.size.x-26.)/total)
		if k<.75:
			var next_width=maxi(hub.min_size.x,maxi(323,area_rect.size.x-ceili(sz.x*.75)-26))
			if hub.size.x>next_width:
				hub.size=Vector2i(next_width,hub.size.y)
				return
			k=.75
		var dim=Vector2i((sz*k).floor())
		if w.size!=dim: w.size=dim
		span+=w.size.x+4
		if c.title in LEFT_TABS: dx=w.size.x+4
	var p=hub.position
	p.x=clampi(p.x,area_rect.position.x+dx+8,area_rect.end.x-span+dx-8)
	p.y=clampi(p.y,area_rect.position.y+33,area_rect.end.y-hub.size.y-8)
	if p!=hub.position and not Input.is_mouse_button_pressed(1): hub.position=p
	for c in sides:
		if not c.win.visible: continue
		var pos=p+Vector2i(-dx if c.title in LEFT_TABS else hub.size.x+4,0)
		pos.y=mini(pos.y,area_rect.end.y-c.win.size.y-5)
		if c.win.position!=pos: c.win.position=pos

func close_one(c):
	var back=c.title==center_tab
	if back or c.title=="Склад": center_tab=""
	if c.title=="Склад":
		for side in windows.values():
			if side.title!=c.title and side.win.visible: close_one(side)
	c.dropdown=-1
	remember_one(c)
	c.win.hide()
	restore_center_tab(c)
	c.actions.clear()
	if back:
		var bag=windows["Склад"]
		bag.win.show()
		bag.win.grab_focus()
		bag.view.queue_redraw()
		dock()
	if c.title in ["Склад","Кузница"]:
		unlock_id=-1
	if c.title=="Отчёт" and s:
		s.report={}
		save()
func close_panel():
	if windows.has(tab): close_one(windows[tab])
func panel_event(e,c):
	if frozen or task_busy: return
	if c.title=="Настройки":
		var point=c.view.get_local_mouse_position()
		if e is InputEventMouseButton and e.button_index==1: adjusting=e.pressed and abs(point.y-163)<15
		if adjusting and e is InputEventMouseMotion: sound(clampi(roundi((point.x-15)/3.),0,100))
	if not s or not c.win.visible: return
	bind_panel(c)
	panel_input(e)
	store_panel(c)
func present():
	if not s or not tab: return
	if tab=="Карта": zone_pick=s.zone
	if not windows.has(tab):
		var dim={"Параметры":Vector2i(384,485),"Склад":Vector2i(430,650),"Настройки":Vector2i(330,206),"Статистика":Vector2i(424,478),"Сравнение":Vector2i(384,453),"Находки":Vector2i(424,478),"Отчёт":Vector2i(475,495),"Умения":Vector2i(418,536),"Карта":Vector2i(454,508),"Таланты":Vector2i(654,494),"Группа":Vector2i(444,490),"Кузница":Vector2i(348,314)}.get(tab,Vector2i(1220,432))
		var w=Window.new()
		if tab!="Склад":
			w.borderless=true
			w.unresizable=true
		w.title="AFK   /   "+tab
		w.visible=false
		w.initial_position=Window.WINDOW_INITIAL_POSITION_ABSOLUTE
		w.content_scale_size=dim
		w.content_scale_mode=Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
		w.content_scale_aspect=Window.CONTENT_SCALE_ASPECT_KEEP
		w.min_size=dim*0.75
		var view=Control.new()
		var c={"win":w,"view":view,"title":tab,"actions":[],"choice":-1,"hover":-1,"hit":-1}
		windows[tab]=c
		add_child(w)
		w.add_child(view)
		view.size=dim
		view.draw.connect(paint.bind(c))
		w.window_input.connect(panel_event.bind(c))
		w.window_input.connect(func(event):
			if event is InputEventMouseButton or event is InputEventKey: view.queue_redraw())
		w.close_requested.connect(close_one.bind(c))
	var ctx=windows[tab]
	if not ctx.win.visible and tab=="Склад": restore_panel(ctx)
	if tab!="Склад": ctx.win.position=windows["Склад"].win.position
	sync_panel_mode(ctx)
	ctx.win.show()
	dock()
	ctx.win.grab_focus()
	ctx.view.queue_redraw()
func paint(c):
	if not s: return
	bind_panel(c)
	surface=canvas
	canvas.tooltip_text=""
	var base=buttons
	buttons=[]
	box(0,0,canvas.size.x,canvas.size.y,INK)
	box(0,0,canvas.size.x,38,Color("492539"))
	box(0,37,canvas.size.x,2,GOLD)
	label(tab,112 if c.has("scroll") else 12,25,17,GOLD,127)
	if c.has("scroll"):
		btn("‹ Склад",8,5,93,27,close_one.bind(c),false,GOLD)
	elif tab==center_tab:
		btn("‹ Склад",canvas.size.x-99,5,93,27,close_one.bind(c),false,GOLD)
	elif tab!="Склад": btn("×",canvas.size.x-34,5,28,27,close_one.bind(c),false,GOLD)
	for i in (toolbar.size() if tab=="Склад" else 0):
		var x=canvas.size.x-234+i*29
		if x<111: continue
		btn("",x,5,27,27,toggle_side.bind(toolbar[i]),toolbar[i] in windows and windows[toolbar[i]].win.visible)
		tile(tools,i,x+14,18,24)
		if Rect2(x,5,27,27).has_point(pointer()): canvas.tooltip_text=toolbar[i]
	compact_view(s.heroes[selected])
	if tab in ["Склад","Кузница"] and c.get("dropdown",-1)>=0: draw_filter(c)
	c.actions=buttons
	store_panel(c)
	buttons=base
	surface=self
func click(list,p):
	for i in range(list.size()-1,-1,-1):
		if list[i][0].has_point(p):
			var fn=list[i][1]
			list.clear()
			fn.call()
			return true
	return false
func panel_input(e):
	if tab=="Сравнение" and not comparison_detail and e is InputEventMouseButton and e.pressed and e.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
		scroll_comparison(-2 if e.button_index==MOUSE_BUTTON_WHEEL_UP else 2)
		return
	if tab=="Склад" and e is InputEventMouseButton and e.button_index==MOUSE_BUTTON_RIGHT and e.pressed:
		if swap_uid>=0:
			swap_uid=-1
			return
		if windows[tab].get("dropdown",-1)>=0 or e.double_click: return
		for entry in cell_hits:
			if entry[0].has_point(e.position) and entry[2]==selected:
				quick_equip(entry[1])
				cell_hits.clear()
				canvas.queue_redraw()
				return
		return
	if windows[tab].get("dropdown",-1)>=0:
		if e is InputEventMouseButton and e.pressed and e.button_index==1:
			click(panel_buttons,canvas.get_local_mouse_position())
			canvas.queue_redraw()
		elif e is InputEventKey and e.pressed and e.keycode==KEY_ESCAPE: open_filter(-1)
		return
	if tab=="Умения" and e is InputEventMouseButton and e.button_index==1 and not e.pressed:
		var p=canvas.get_local_mouse_position()
		if dragging>=0 and Rect2(12,119,396,62).has_point(p):
			chosen=dragging
			var lvl=s.heroes[selected].lvl
			place_skill(int((p.x-12)/66),2+int(lvl>=5)+int(lvl>=10)+int(lvl>=20)+int(lvl>=30))
		dragging=-1
	if tab in ["Склад","Кузница"] and e is InputEventMouseButton and e.button_index==1:
		if e.pressed:
			dragging=hovered_uid
			if e.double_click and dragging in s.items and not select_mode and not plan:
				wear(dragging)
				dragging=-1
				return
		else:
			if not select_mode and not plan and dragging in s.items and slot_hover==s.items[dragging].slot: wear(dragging)
			dragging=-1
	if e is InputEventKey and e.pressed:
		if e.keycode==KEY_ESCAPE: close_panel()
		elif editing:
			clear_marks()
			if e.keycode==KEY_BACKSPACE: search=search.left(-1)
			elif e.keycode==KEY_ENTER: editing=false
			elif e.unicode>=32 and search.length()<25: search+=char(e.unicode)
			page=0
	if e is InputEventMouseButton and e.pressed:
		var p=canvas.get_local_mouse_position()
		if e.button_index==MOUSE_BUTTON_LEFT:
			editing=false
			click(panel_buttons,p)
			canvas.queue_redraw()
		elif tab in ["Склад","Кузница"] and p.y>=310:
			if e.button_index in [4,5]: page=max(0,page+(1 if e.button_index==5 else -1))
func _input(e):
	if exiting: return
	if transfer_busy: return
	if incoming and e is InputEventKey and e.pressed:
		if e.keycode in [KEY_ESCAPE,KEY_ENTER,KEY_KP_ENTER]: incoming={}
		return
	if rename_slot>=0 and e is InputEventKey and e.pressed:
		if e.keycode==KEY_ESCAPE: rename_slot=-1
		elif e.keycode==KEY_ENTER: update_name()
		elif e.keycode==KEY_BACKSPACE: typed=typed.left(-1)
		elif e.unicode>=32 and typed.length()<20: typed+=char(e.unicode)
		return
	if erase_slot>=0 and e is InputEventKey and e.pressed:
		if e.keycode in [KEY_ESCAPE,KEY_ENTER,KEY_KP_ENTER]: cancel_erase()
		elif e.keycode==KEY_BACKSPACE: typed=typed.left(-1)
		elif e.unicode>=32 and typed.length()<24: typed+=char(e.unicode)
		return
	if task_busy: return
	if e is InputEventKey and e.pressed and e.keycode==KEY_ESCAPE:
		if mini_menu: mini_menu=false
		elif s: close_panel()
		elif tab=="Выбор героя": profiles()
	if e is InputEventMouseButton and e.pressed and e.button_index==1:
		var win=get_window()
		var p=e.position
		if s and win.borderless:
			var ix=int(p.x>win.size.x-6)-int(p.x<6)
			var iy=int(p.y>win.size.y-6)-int(p.y<6)
			if ix or iy:
				win.start_resize([0,1,2,3,0,4,5,6,7][4+iy*3+ix])
				return
		if not click(buttons,get_local_mouse_position()):
			if mini_menu: mini_menu=false
			elif not pinned: win.start_drag()
func preferences():
	btn("Звон легендарной добычи   •   "+("да" if chime else "нет"),26,481,398,41,option.bind(12),chime)
	for i in 4:
		btn(["Компактный","Стандартный","Широкий","На всю ширину"][i],26+265*i,228,251,42,option.bind(i))
	for i in 8:
		var txt=["Рамка","У нижнего края","Клики сквозь мир","Масштаб UI  %d%%"%roundi(factor*100),"Камера  %d%%"%roundi(zoom*100),"Добыча  "+["вся","ценная","выкл."][effects],"Эффекты","Числа"][i]
		btn(txt,26+265*(i%4),285+55*int(i/4),251,43,option.bind(i+4),[framed,pinned,passthrough,false,false,false,particles,numbers][i])
func option(i):
	remember()
	var a=area()
	if i<4:
		geom.size=Vector2i(Vector2(a.size)*Vector2([.46,.7,.87,1.][i],[.18,.22,.24,.25][i]))
		geom.position=a.position+Vector2i((a.size.x-geom.size.x)/2,a.size.y-geom.size.y)
	match i:
		4: framed=not framed
		5: pinned=not pinned
		6: passthrough=not passthrough
		7: factor=1. if factor>=1.5 else factor+.25
		8: zoom=.75 if zoom>=1.25 else zoom+.25
		9: effects=(effects+1)%3
		10: particles=not particles
		11: numbers=not numbers
		12: chime=not chime
	desk.content_scale_factor=factor
	layout()
	remember()
func config(i):
	remember()
	match i:
		0: top=not top
		1: geom=Rect2i()
		2: pref=60 if pref==30 else 15 if pref==60 else 30
		3:
			monitor=(monitor+1)%DisplayServer.get_screen_count()
			geom=Rect2i()
	layout()
	remember()

var erase_slot=-1
var erase_id=""
var typed=""
var exiting=false
var transfer_busy=false
var incoming={}
var import_slot=-1
func transfer_dialog(i,exporting):
	if transfer_busy or s or job or incoming: return
	transfer_busy=true
	var mode=DisplayServer.FILE_DIALOG_MODE_SAVE_FILE if exporting else DisplayServer.FILE_DIALOG_MODE_OPEN_FILE
	var name="AFK-%d-%d.afk"%[i+1,Time.get_unix_time_from_system()] if exporting else ""
	var title="Экспорт отряда" if exporting else "Открыть копию отряда"
	var err=DisplayServer.file_dialog_show(title,OS.get_system_dir(OS.SYSTEM_DIR_DOCUMENTS),name,false,mode,["*.afk;Отряд AFK"],transfer_selected.bind(i,exporting))
	if err!=OK:
		transfer_busy=false
		notice="Не удалось открыть выбор файла"

func transfer_selected(success,paths,_filter,i,exporting):
	transfer_busy=false
	if not success or not paths or s or job or tab!="Профили": return
	var path=paths[0]
	if exporting:
		if path.get_extension().to_lower()!="afk": path+=".afk"
		notice="Копия сохранена" if repo.export_profile(i,path) else "Выберите новое имя и доступную папку"
	else:
		incoming=repo.transfer_data(path)
		if not incoming: notice="Повреждённая или несовместимая копия"
		else: import_slot=i

func accept_transfer():
	if not incoming or s or job: return
	var ok=repo.import_profile(import_slot,incoming)
	incoming={}
	profiles()
	notice="Копия импортирована" if ok else "Не удалось записать копию в свободный слот"
func ask_erase(i):
	if s or job or not files[i]: return
	erase_slot=i
	erase_id=repo.identity(files[i],i)
	typed=""
func cancel_erase():
	erase_slot=-1
	erase_id=""
	typed=""
var rename_slot=-1
func edit_name(i):
	rename_slot=i
	typed=files[i].title
func update_name():
	var title=typed.strip_edges()
	if not title or rename_slot<0 or s: return
	var old=repo.read_slot(rename_slot)
	if not old: return
	old.title=title
	if not repo.write(rename_slot,old,old.utc):
		notice="Не удалось записать имя отряда"
		return
	rename_slot=-1
	profiles()
func confirm_erase():
	if typed.strip_edges().to_upper()!="УДАЛИТЬ" or erase_slot<0 or s or job: return
	finish_write()
	var ok=repo.request_delete(erase_slot,erase_id)
	cancel_erase()
	profiles()
	if not ok: notice="Не удалось завершить удаление. Проверьте доступ и перезапустите игру."
func erase_view():
	var p=files[erase_slot]
	label("Удалить профиль %d · %s?"%[erase_slot+1,p.title],120,110,24,GOLD,980,1)
	var names=[]
	for id in p.party: names.append(d.heroes[id].name)
	label("Уровень %d  •  "%p.peak+" · ".join(names),105,149,16,PALE,1010,1)
	label("Весь прогресс будет потерян. Восстановление средствами игры невозможно.",70,198,20,RED,1080,1)
	label("Введите УДАЛИТЬ для подтверждения",180,242,17,DIM,860,1)
	panel(425,255,370,44)
	label(typed+"|",430,283,20,PALE,360,1)
	btn("Отмена",335,331,255,50,cancel_erase,true,MINT,17)
	if typed.strip_edges().to_upper()=="УДАЛИТЬ": btn("Удалить навсегда",610,331,275,50,confirm_erase,false,RED,17)

func profiles():
	swap_uid=-1
	comparison_choice=[]
	cell_hits.clear()
	effect_page=-1
	mastery_view=false
	cancel_plan()
	unlock_id=-1
	rare_mask=0
	max_level=100
	comparison_uid=-1
	backlog=[]
	buckets={}
	pending=false
	center_tab=""
	for c in windows.values():
		c.win.hide()
		restore_center_tab(c)
		c.choice=-1
		c.actions.clear()
	marked.clear()
	plan={}
	cache_key=[]
	zone_pick=-1
	search=""
	passthrough=false
	feed.clear()
	drops.clear()
	fading.clear()
	error=''
	notice=''
	debt_ms=0
	timer=0.
	s={}
	tab="Профили"
	filters=[-2,-1,-1,-1,0]
	files=[]
	for i in 5: files.append(repo.read_slot(i,false))
	layout()

func load_slot(i):
	if job or s: return
	slot=i
	error=''
	if not files[i]:
		if FileAccess.file_exists(repo.marker(i)) or repo.generations(i):
			error=repo.warning
			return
		tab="Выбор героя"
		return
	buttons.clear()
	job=preload("res://profile_load.gd").new()
	job.start(repo.root,i)
	tab="Возвращение"

func start(i):
	model.create(i,randi_range(1,2147483000))
	s=model.s
	s.filter=0
	s.profile=slot
	s.title="Отряд "+str(slot+1)
	selected=i
	enter_world()
	save()
	show_tab("")

var measures={}
var window_start={}
var loadout=[]
var history_filter=0
var inspect_pending=-1
func build_signature():
	var signature=[s.zone,s.advance]
	for id in s.party:
		var h=s.heroes[id]
		signature.append([id,h.row,h.tal.duplicate(),h.get("options",{}).duplicate(true),h.slots.duplicate()])
		for uid in h.eq.values(): signature.append([uid,s.items[uid].plus])
	return signature
func reset_metrics():
	model.reset_support()
	loadout=build_signature()
	measures.clear()
	window_start={"tick":s.tick,"counts":s.counts.duplicate(true),"boss":s.get("boss_ticks",0),"samples":s.get("boss_samples",0),"aura":s.get("aura_ticks",0),"hero":{}}
	for id in s.party:
		var h=s.heroes[id]
		window_start.hero[id]=[h.dmg,h.heal,h.get("prevented",0),h.get("totem_damage",0)]
func measure_hero(h):
	var dt=s.tick-window_start.get("tick",s.tick)
	if dt<100 or h.id not in window_start.hero: return []
	var before=window_start.hero[h.id]
	return [(h.dmg-before[0])*10./dt,(h.heal-before[1])*10./dt,(h.get("prevented",0)-before[2])*10./dt,h.get("totem_damage",0)-before[3]]
func measure(z,money,xp):
	if not measures.has(z): measures[z]=[0,0,0]
	measures[z][1]+=money
	measures[z][2]+=xp
func enter_world():
	for hero in s.heroes.values(): model.refresh(hero)
	reset_metrics()
	history_page=0
	history_filter=0
	inspect_pending=-1
	if not model.measured.is_connected(measure): model.measured.connect(measure)
	s.filter=0
	item_kind=0
	if not model.prize.is_connected(collect): model.prize.connect(collect)
	if not "seen" in s: s.seen=s.serial-1 if not s.report else maxi(0,s.serial-1-int(s.report.gear))
	layout()

var auto_writer:Thread
var pending_save:Dictionary

var staged_pages={}
var staged_items={}

func autosave():
	if frozen or not s or job or auto_writer: return
	if not s.has("dirty"): s.dirty={}
	# Revisit a page if loot or equipment changed after it was copied.
	var deadline=Time.get_ticks_usec()+6500
	while s.dirty:
		var page=s.dirty.keys()[0]
		for uid in range(page*1024,(page+1)*1024):
			if uid in s.items: staged_items[uid]=s.items[uid].duplicate(true)
			else: staged_items.erase(uid)
		staged_pages[page]=true
		s.dirty.erase(page)
		if s.dirty and Time.get_ticks_usec()>=deadline: return
	timer=0
	remember()
	var header=s.duplicate()
	header.erase("items")
	pending_save=header.duplicate(true)
	pending_save.items=staged_items
	pending_save.dirty=staged_pages
	staged_items={}
	staged_pages={}
	auto_writer=Thread.new()
	var task=repo.write_snapshot.bind(slot,pending_save,int(Time.get_unix_time_from_system()),s.items.size())
	if auto_writer.start(task)!=OK:
		auto_writer=null
		s.dirty.merge(pending_save.dirty)
		pending_save={}
		save(true)
		return
	# Changes during I/O belong to the next generation, even on the same page.
	s.dirty={}

func finish_write():
	if not auto_writer: return
	var ok=auto_writer.wait_to_finish()
	auto_writer=null
	if ok:
		s.pages=pending_save.pages
		s.utc=pending_save.utc
	else:
		s.dirty.merge(pending_save.get("dirty",{}))
	pending_save={}
	save_result(ok)

func _exit_tree():
	if job: job.join()
	finish_write()

func save(force=false):
	if not force and not frozen and s and not job and (auto_writer or s.get("dirty",{}).size()+staged_pages.size()>2):
		timer=30.
		autosave()
		return
	finish_write()
	if not s or job: return
	if staged_pages:
		s.dirty.merge(staged_pages)
		staged_pages={}
		staged_items={}
	save_result(repo.write(slot,s,int(Time.get_unix_time_from_system())))

func save_result(ok):
	if ok:
		frozen=false
		error=""
	else:
		frozen=true
		error="Сбой записи. Фарм остановлен. Нажмите здесь для повтора."

func toggle_side(t):
	if t in windows and windows[t].win.visible: close_one(windows[t])
	else: show_tab(t)
func show_tab(t):
	mini_menu=false
	if not t:
		close_panel()
		tab=""
		return
	var prior=tab
	if center_tab:
		close_one(windows[center_tab])
		if t=="Склад": return
	if t!="Склад":
		if not windows.has("Склад") or not windows["Склад"].win.visible:
			tab="Склад"
			present()
		for c in windows.values():
			if c.win.visible and c.title!="Склад" and (c.title in LEFT_TABS)==(t in LEFT_TABS):
				close_one(c)
		newest_side=t
	tab=t
	present()
	tab=prior if prior in windows else t
func toggle_pause():
	super()
	save()

func _notification(what):
	if what==NOTIFICATION_WM_CLOSE_REQUEST and not exiting and not task_busy:
		if not s:
			get_tree().quit()
			return
		finish_session(true)

func finish_session(quit_game):
	exiting=true
	task_busy=true
	remember()
	for c in windows.values(): c.win.hide()
	await get_tree().process_frame
	while auto_writer: await get_tree().process_frame
	while not frozen:
		autosave()
		if auto_writer or not s.get("dirty",{}): break
		await get_tree().process_frame
	while auto_writer: await get_tree().process_frame
	if quit_game and not frozen:
		get_tree().quit()
		return
	exiting=false
	task_busy=false
	if not frozen: profiles()

func take_ticks(elapsed_ms:int) -> int:
	# Keep exact 100 ms boundaries even when frames arrive unevenly.
	debt_ms+=mini(elapsed_ms,86400000)
	var ticks=mini(500,debt_ms/100)
	debt_ms-=ticks*100
	return ticks

func _process(delta):
	if auto_writer and not auto_writer.is_alive(): finish_write()
	if exiting:
		queue_redraw()
		return
	var now=Time.get_ticks_msec()
	var elapsed_ms=now-last_tick
	var elapsed=elapsed_ms*.001
	last_tick=now
	ui_time+=delta
	pass_update()
	if pinned and s and get_window().mode==Window.MODE_WINDOWED and not Input.is_mouse_button_pressed(1):
		var win=get_window()
		var y=area().end.y-win.size.y-(34 if framed else 0)
		if abs(win.position.y-y)>1: win.position=Vector2i(win.position.x,y)
	var minimized=get_window().mode==Window.MODE_MINIMIZED
	if not testing: Engine.max_fps=5 if minimized else pref
	display_check+=delta
	var check_display=not minimized and display_check>=.25 and not Input.is_mouse_button_pressed(1)
	if check_display:
		display_check=0.
		update_display(get_window(),main_display)
	# Spread periodic draws across frames. Input redraws immediately.
	var active=0
	for c in windows.values():
		if c.win.visible and c.win.mode!=Window.MODE_MINIMIZED: active+=1
	var interval=clampi(active,maxi(1,roundi(Engine.max_fps/15.)),maxi(1,roundi(Engine.max_fps/7.5)))
	panel_frame=(panel_frame+1)%interval
	var visible_index=0
	for c in windows.values():
		if minimized and c.win.visible:
			c.restore=true
			c.win.hide()
		elif not minimized and c.get("restore",false):
			c.restore=false
			c.win.show()
		if not c.win.visible or c.win.mode==Window.MODE_MINIMIZED: continue
		if check_display and c.title=="Склад": update_display(c.win,c)
		if visible_index%interval==panel_frame: c.view.queue_redraw()
		visible_index+=1
	if not minimized: dock()
	if pending and cache_key: batch_grid()
	if s and not s.paused:
		alpha_tick=((debt_ms+elapsed_ms)%100)*.01
	if job:
		if not job.worker.is_alive():
			var loaded=job.join()
			job=null
			if not loaded or not loaded.has("model"):
				error=loaded.error if loaded else "Не удалось прочитать профиль"
				tab="Профили"
				queue_redraw()
				return
			notice=loaded.notice
			model=loaded.model
			s=model.s
			selected=s.party[0]
			enter_world()
			save_result(loaded.saved)
			show_tab("Отчёт" if s.report else "")
	elif s and not frozen:
		if not s.paused:
			var n=take_ticks(elapsed_ms)
			if n>0:
				if build_signature()!=loadout: reset_metrics()
				measure(s.zone,0,0)
				measures[s.zone][0]+=n
				model.run(n)
				if s.zone!=loadout[0]: reset_metrics()
		timer+=elapsed
		if timer>=30 and debt_ms<100:
			autosave()
	queue_redraw()

func _draw():
	buttons=[]
	if exiting:
		box(0,0,width,height,INK)
		label("Сохранение отряда…",0,height/2,18,GOLD,width,1)
		return
	if s:
		band_view()
		quick_menu()
	else:
		draw_texture_rect(sky,Rect2(0,0,width,height),false)
		box(0,0,width,height,Color("101328bb"))
	if tab and not s:
		var y=height-band-438 if s else (height-438)/2
		draw_set_transform(Vector2.ZERO)
		box(0,0,1220,432,INK)
		box(0,0,1220,3,GOLD)
		label("MEME GHETTO  /  AFK   v"+ProjectSettings.get_setting("application/config/version"),24,36,16,GOLD,250)
		label(tab,288,36,20)
		if tab=='Отчёт': btn('Закрыть',1081,10,122,36,report_close.bind(''))
		elif s: btn('Закрыть',1081,10,122,36,show_tab.bind(''))
		elif tab=="Выбор героя": btn("Назад",1081,10,122,36,profiles)
		if tab=='Профили': btn('Выход',1081,10,122,36,exit_game)
		panel_content()
		draw_set_transform(Vector2.ZERO)
	if notice and not error: btn(notice+'   •   Закрыть',100,6,width-200,36,clear_notice)
	if error: btn(error,100,6,width-200,36,save,false,RED)

func clear_notice():
	notice=''

func exit_game():
	_notification(NOTIFICATION_WM_CLOSE_REQUEST)

func panel_content():
	if incoming:
		buttons.clear()
		label("Импорт в пустой слот %d"%[import_slot+1],100,114,24,GOLD,1020,1)
		label(incoming.title+"   •   Уровень "+str(incoming.peak),100,163,19,PALE,1020,1)
		label("Копия содержит весь прогресс, включая ранее удалённый вручную. Открывайте только свои файлы.",45,205,16,RED,1130,1)
		btn("Отмена",330,268,255,48,func(): incoming={},true,MINT)
		btn("Создать отряд из копии",602,268,285,48,accept_transfer,false,GOLD)
		return
	if rename_slot>=0:
		buttons.clear()
		label("Название отряда",120,128,24,GOLD,980,1)
		panel(368,164,484,52)
		label(typed+"|",372,199,20,PALE,476,1)
		btn("Отмена",368,243,235,45,func(): rename_slot=-1)
		btn("Сохранить",614,243,238,45,update_name,false,MINT)
		return
	if erase_slot>=0:
		buttons.clear()
		erase_view()
		return
	match tab:
		"Профили":
			label("Выберите отряд или начните новое путешествие",25,84,20)
			for i in 5:
				var p=files[i]
				var x=22+236*i
				btn("",x,115,226,242,load_slot.bind(i))
				if p:
					sprite(0,p.party[0]*6,x+113,246,112)
					btn("Имя",x,360,48,28,edit_name.bind(i),false,GOLD,13)
					btn("Экспорт",x+51,360,78,28,transfer_dialog.bind(i,true),false,MINT,13)
					btn("Удалить",x+132,360,94,28,ask_erase.bind(i),false,RED,13)
					label(p.title,x+6,282,19,GOLD,214,1)
					label("Ур. %d  •  %s"%[p.peak,d.zones[p.zone]],x+6,321,14,DIM,214,1)
				else:
					label("+",x,230,45,MINT,226,1)
					label('Ошибка чтения' if repo.generations(i) else 'Новый отряд',x,286,17,DIM,226,1)
					if not repo.generations(i): btn("Импорт из копии",x,360,226,28,transfer_dialog.bind(i,false),false,MINT,13)
			label("Сохранения локальные   •   Бой и сбор добычи автоматические   •   Окно поверх других включается в настройках",24,403,15,DIM)
		"Выбор героя": camp()
		"Таверна":
			for id in 6:
				var x=21+197*id
				var a=d.heroes[id]
				panel(x,70,188,292)
				sprite(0,id*6+int(ui_time*5)%4,x+94,203,119)
				label(a.name,x+4,233,17,COLORS[id],180,1)
				label(a.job,x,260,15,PALE,188,1)
				label(a.weapon,x+4,284,13,DIM,180,1)
				if not s: btn("Начать",x+12,306,164,42,start.bind(id),true,MINT)
				elif id in s.heroes: label("В отряде",x,333,16,MINT,188,1)
				elif s.peak>=d.levels[s.heroes.size()]:
					btn("Нанять • "+str(int(d.hire[s.heroes.size()])),x+12,306,164,42,recruit.bind(id),false,GOLD)
				else: label("С уровня "+str(int(d.levels[s.heroes.size()])),x,333,15,DIM,188,1)
			label("Выбрать можно любого. Остальные герои присоединятся через таверну на уровнях 10, 25, 40, 60 и 80.",21,401,16,DIM)
		"Возвращение":
			var progress=job.status()
			label(progress[0],50,176,24)
			bar(50,232,1110,12,progress[1],MINT)
		"Отчёт":
			var a=s.report
			label("%s   •   %.1f мин   •   предел 24 ч"%[d.zones[a.zone],a.duration/60],28,90,22,GOLD)
			label("Побед %d   /   поражений %d   /   боссов %d    •    Золото +%d    •    Руда +%d    •    Вещи +%d"%[a.wins,a.losses,a.boss,a.gold,a.ore[0]+a.ore[1],a.gear],28,132,17)
			for i in a.xp.size():
				var p=a.xp[i]
				label("%s   •   +%d опыта   •   Ур. %d → %d"%[d.heroes[p[0]].name,p[1],p[2],p[3]],28,173+i*26,16,MINT)
			for i in 5: label(d.rare[i]+"   "+str(a.rarity[i]),820,176+28*i,16,RARE[i])
			for i in 3: btn(["Продолжить фарм","Склад","Группа"][i],24+i*300,366,281,43,report_close.bind(["","Склад","Группа"][i]))
		"Статистика":
			var k=36000./max(1,s.tick)
			label("За всё время • %.1f мин   /   %d побед   /   %d поражений   /   %d боссов"%[s.tick/600.,s.counts.wins,s.counts.deaths,s.counts.boss],27,84,19)
			for i in s.party.size():
				var h=s.heroes[s.party[i]]
				label("%s  •  Ур. %d    /    %d опыта в час    /    %.1f урона в сек.    /    %.1f лечения в сек."%[d.heroes[h.id].name,h.lvl,h.earned*k,h.dmg*k/3600,h.heal*k/3600],30,130+34*i,17,COLORS[h.id])
			label("Убийств в минуту %.1f     •     Предметов в час %.1f"%[s.counts.kills*k/60,s.counts.gear*k],28,360,17)
			label(s.log,28,402,16,RED)
		"Настройки":
			btn("Поверх окон • "+("да" if top else "нет"),26,80,252,45,config.bind(0))
			btn("Сбросить размер",296,80,232,45,config.bind(1))
			btn("Кадры/с • "+str(Engine.max_fps),545,80,204,45,config.bind(2))
			btn("Монитор "+str(monitor+1),768,80,193,45,config.bind(3))
			btn("Сменить отряд",26,161,252,43,switch_out)
			btn('Сохранить и выйти',296,161,232,43,exit_game)
			label(ProjectSettings.globalize_path(repo.root),26,446,15,DIM)
		_: party_ui()

func recruit(id):
	if model.hire(id): save()

func report_close(t):
	if t=="Склад" and s.report:
		s.seen=max(0,s.serial-1-int(s.report.gear))
		s.filter=0
	s.report={}
	save()
	show_tab(t)

func switch_out():
	if exiting or task_busy or not s: return
	passthrough=false
	await finish_session(false)

func change_zone(z,a):
	drops.clear()
	fading.clear()
	model.route(z,a)
	save()
	show_tab("")

func party_ui():
	var h=s.heroes[selected]
	for i in s.heroes.size():
		var id=s.heroes.keys()[i]
		btn(d.heroes[id].name,22,66+i*53,186,47,select.bind(id),selected==id,COLORS[id])
	sprite(0,selected*6,373,237,135)
	label(d.heroes[selected].job,224,274,20,GOLD,300,1)
	label(progress_text(h),225,310,16,PALE,299,1)
	label("Сила %.1f   •   Броня %.1f"%[h.power,h.armor],224,350,16,MINT,300,1)
	label("Здоровье %d / %d"%[h.hp,h.maximum],224,383,15,PALE,300,1)
	if tab=="Группа":
		for i in 10:
			var x=554+i%2*315
			var y=75+int(i/2)*61
			panel(x,y,297,54)
			if i in h.eq:
				var v=s.items[h.eq[i]]
				icon(icon_id(v),x+29,y+27,43)
				label(v.name+" +"+str(v.plus),x+60,y+34,16,RARE[v.q])
			else: label(d.slots[i],x+24,y+34,15,DIM)
		var first=s.party.find(selected)
		btn(["Передняя","Средняя","Задняя"][h.row],540,378,139,40,party_change.bind("row"))
		btn("Приоритет",689,378,148,40,party_change.bind("focus"),selected==s.focus)
		btn("В резерв" if first>=0 else "Вернуть",850,378,144,40,party_change.bind("reserve"))
		btn("Первым",1007,378,144,40,party_change.bind("front"),first==0)


func select(id):
	swap_uid=-1
	comparison_choice=[]
	target_slot=-1
	cell_hits.clear()
	if windows.has("Склад"):
		var bag=windows["Склад"]
		bag.hover=-1
		bag.hit=-1
		if tab=="Склад":
			hovered_uid=-1
			slot_hover=-1
			dragging=-1
	comparison_uid=-1
	bag_msg=""
	mastery_view=false
	cancel_plan()
	unlock_id=-1
	plan={}
	for c in windows.values(): c.choice=-1
	confirmation=""
	marked.clear()
	selected=id
	chosen=-1
	page=0

func icon_id(v):
	return loot_icon(v)

func choose(uid):
	if tab=="Склад":
		swap_uid=-1
		bag_msg=""
	if tab=="Умения":
		dragging=uid
		chosen=uid
		return
	unlock_id=-1
	if uid in s.items and tab in ["Склад","Кузница"] and not plan and not select_mode: comparison_uid=uid
	if plan and uid in plan.ids:
		marked.erase(uid)
		var left=plan.ids.duplicate()
		left.erase(uid)
		if left: begin_plan(left)
		else: cancel_plan()
		return
	plan={}
	if uid>=0 and tab in ["Склад","Кузница"] and (select_mode or Input.is_key_pressed(KEY_CTRL)):
		if not s.items.has(uid): return
		if marked.has(uid): marked.erase(uid)
		elif not model.worn(uid) and not model.protected(s.items[uid]): marked[uid]=true
		bulk=""
		return
	confirmation=''
	chosen=uid

func confirm_swap(hero,uid,where):
	# A cancelled choice can still receive a click before the next draw.
	if hero==selected and uid==swap_uid:
		quick_equip(uid,where)

func quick_equip(uid,where=-1):
	if select_mode or plan or uid not in s.items: return
	var h=s.heroes[selected]
	var v=s.items[uid]
	bag_msg=""
	if uid in h.eq.values():
		remove_gear(h.eq.find_key(uid))
		swap_uid=-1
		chosen=-1
		return
	if model.worn(uid) or not model.allowed(selected,v):
		bag_msg="Нужно: "+(d.heroes[v.owner].job if v.owner>=0 else "любой класс")+" • ур. "+str(v.lvl)
		return
	var options=model.destinations(v)
	if where<0 and ((options.size()==2 and h.eq.has(options[0]) and h.eq.has(options[1])) or (v.staff and (0 in h.eq or 1 in h.eq)) or (v.slot==1 and 0 in h.eq and s.items[h.eq[0]].staff)):
		swap_uid=uid
		comparison_detail=false
		chosen=uid
		comparison_uid=uid
		target_slot=options[0]
		show_tab("Сравнение")
		return
	swap_uid=-1
	target_slot=-1
	marked.erase(uid)
	if model.equip(selected,uid,where):
		cache_key=[]
		chosen=-1
		cell_hits.clear()
		reset_metrics()
		save()

func wear(uid):
	quick_equip(uid)

func demo():
	pass

func party_change(which):
	var h=s.heroes[selected]
	match which:
		"row": h.row=(h.row+1)%3
		"focus":
			if selected in s.party: s.focus=selected if s.focus!=selected else -1
		"front":
			if selected in s.party:
				s.party.erase(selected)
				s.party.push_front(selected)
		"reserve":
			if selected in s.party:
				if s.party.size()==1: return
				s.party.erase(selected)
				if s.focus==selected: s.focus=-1
				if selected==5: s.totems.clear()
			else: s.party.append(selected)
	save()

func skill_ui(h):
	var cap=2+int(h.lvl>=5)+int(h.lvl>=10)+int(h.lvl>=20)+int(h.lvl>=30)
	panel(19,116,739,511)
	panel(771,116,429,511)
	label("Автоматическое применение   /   %d из %d"%[rotation(h).size(),cap],40,149,18,GOLD)
	for i in 6:
		var x=40+i*116
		btn("",x,167,100,81,place_skill.bind(i,cap),i<rotation(h).size())
		if i<rotation(h).size():
			var key=h.id*12+rotation(h)[i]
			tile(art_for(key),key%24,x+50,207,69)
			label(str(i+1),x+6,186,14,GOLD)
		else: label("+" if i<cap else "Ур. "+str([1,1,5,10,20,30][i]),x,211,17,DIM,100,1)
	label("Книга класса",40,291,19,GOLD)
	for i in 12:
		var key=h.id*12+i
		var a=d.abilities[key]
		var x=38+i%6*117
		var y=308+int(i/6)*137
		btn("",x,y,104,101,choose.bind(i),i in rotation(h) or i==chosen)
		tile(art_for(key),key%24,x+52,y+50,86)
		if a.level>h.lvl:
			box(x+1,y+1,102,99,Color("090d1cac"))
			label("Ур. "+str(int(a.level)),x,y+57,17,PALE,104,1)
		if i in rotation(h):
			box(x,y,22,22,GOLD)
			label(str(1+rotation(h).find(i)),x,y+17,15,INK,22,1)
		if i==chosen: surface.draw_rect(Rect2(x-2,y-2,108,105),MINT,false,2)
		label(a.name,x-5,y+120,13,DIM if a.level>h.lvl else PALE,116,1)
	var j=chosen if chosen in range(12) else 0
	var a=d.abilities[h.id*12+j]
	var rank=h.rank.get(j,1)
	var k=a.k*(1+.04*(rank-1))
	label("Базовая атака   •   всегда",794,150,17,MINT)
	label(a.name,794,202,23,GOLD,383)
	surface.draw_multiline_string(font,Vector2(794,237),a.text,HORIZONTAL_ALIGNMENT_LEFT,375,16,5,PALE)
	label("%.1f с   •   расход %d    •   целей %d"%[a.cd,a.cost,a.targets] if a.cd else "Пассивное умение",794,359,16,MINT,386)
	label("Ранг %d   •   опыт %d / %d"%[rank,h.practice.get(j,0),roundi(6000*pow(1.19,rank-1))],794,393,16)
	label("Коэффициент  ×%.2f"%k+("   →   ×%.2f"%(k+a.k*.04) if rank<20 else ""),794,424,16)
	if h.id==5: label("Тотемы   %d / %d"%[s.totems.size(),3+int(h.unique)],793,609,14,DIM)
	if h.lvl>=a.level:
		if j in rotation(h):
			btn("Снять",790,455,158,43,skill_change.bind(j,0))
			btn("В начало",957,455,223,43,skill_change.bind(j,1))
		elif rotation(h).size()<cap: btn("Взять",790,455,158,43,skill_change.bind(j,2))
		else: label("Нажмите слот для замены",794,485,16,GOLD)
	else: label("Откроется на уровне "+str(int(a.level)),794,480,17,DIM)
	btn("Запомнить набор",789,540,191,41,save_rotation.bind(true))
	if h.has("preset"): btn("Применить",987,540,188,41,save_rotation.bind(false))
func rotation(h):
	return h.get("pending_slots",h.slots)

func cancel_rotation():
	s.heroes[selected].erase("pending_slots")
	save()

func save_rotation(write):
	var h=s.heroes[selected]
	if write: h.preset=rotation(h).duplicate()
	elif h.has("preset"): model.request_rotation(h,h.preset)
	save()

func place_skill(i,cap):
	var h=s.heroes[selected]
	var order=rotation(h).duplicate()
	if chosen<0 or chosen>=12 or d.abilities[selected*12+chosen].level>h.lvl:
		if i<order.size(): choose(order[i])
		return
	if i>=cap: return
	if i<order.size():
		var j=order.find(chosen)
		if j>=0: order[j]=order[i]
		order[i]=chosen
	elif chosen not in order: order.append(chosen)
	if model.request_rotation(h,order): save()

func skill_change(j,op):
	var h=s.heroes[selected]
	var order=rotation(h).duplicate()
	order.erase(j)
	if op==1: order.push_front(j)
	if op==2: order.append(j)
	if model.request_rotation(h,order): save()

func talent_ui(h):
	var r=model.ranks(h.get("planned",h.tal))
	var t=model.tree
	var free=h.lvl-1-model.spent(r)
	label("Свободно   %d"%free,395,71,16,GOLD)
	var focus=clampi(chosen,0,35)
	for b in 3:
		var x=10+b*213
		var branch=t.branches[h.id*3+b]
		panel(x,94,207,266)
		label(branch.name+"   "+str(model.spent(r,b)),x+5,118,15,GOLD,197,1)
		for j in 12:
			var idx=j*3+b
			var tier=int(j/4) if j<11 else 3
			var y=128+56*tier
			var xx=x+8+48*(j%4) if j<8 else x+31+48*(j-8) if j<11 else x+80
			var enabled=h.lvl>=t.levels[tier] and model.spent(r,b)>=t.points[tier]
			if tier>0: box(xx+21,y-8,2,8,MINT if enabled else EDGE)
			btn("",xx,y,44,47,choose.bind(idx),focus==idx)
			var art=selected*12+(int(branch.nodes[j]) if j<11 else [11,5,8][b])
			tile(art_for(art),art%24,xx+22,y+19,33)
			if not enabled: box(xx+1,y+1,42,45,Color("111320ad"))
			box(xx+2,y+32,40,13,INK)
			label(str(r[idx])+"/3" if j<11 else "Ключ",xx,y+43,11,MINT if r[idx] else PALE if enabled else DIM,44,1)
			if Rect2(xx,y,44,47).has_point(pointer()): canvas.tooltip_text=talent_text(selected,idx)
		btn("Запись "+str(b+1),x,449,98,33,template_tal.bind(b,true),false,PALE,13)
		if b in h.get("plans",{}): btn("Загрузить",x+102,449,105,33,template_tal.bind(b,false),false,PALE,13)
	var tier=int(focus/12) if focus<33 else 3
	label(talent_text(selected,focus),12,385,15,GOLD,423)
	label("Ур. %d    •    В ветке %d    •    Цена %d"%[t.levels[tier],t.points[tier],2 if tier==3 else 1],12,407,13,PALE)
	label("Применится между боями" if h.has("planned") else "Один ключевой талант на героя",12,428,13,MINT)
	r[focus]+=1
	var ok=model.can_build(r,h.lvl)
	btn("Вложить" if ok else "Изучено" if r[focus]>(1 if tier==3 else 3) else "Недоступно",445,369,195,32,talent.bind(focus) if ok else clear_notice,ok,MINT if ok else DIM)
	btn("Подтвердить" if confirmation=="reset" else "Сбросить",445,406,195,32,talent.bind(-1))
func talent_text(id,i):
	var branch=model.tree.branches[id*3+i%3]
	if i>=33: return branch.key
	var k=int(branch.nodes[int(i/3)])
	return model.tree.effects[k]+"   +%d"%model.tree.rate[k]+(" п.п." if k==3 else "%")+" за ранг"
func template_tal(i,write):
	var h=s.heroes[selected]
	if write:
		if not h.has("plans"): h.plans={}
		h.plans[i]=h.get("planned",h.tal).duplicate()
	elif i in h.get("plans",{}) and model.can_build(h.plans[i],h.lvl):
		h.planned=model.ranks(h.plans[i])
	save()
func talent(i):
	var h=s.heroes[selected]
	var r=model.ranks(h.get("planned",h.tal))
	if i==-1:
		if confirmation!="reset":
			confirmation="reset"
			return
		r.fill(0)
	else: r[i]+=1
	confirmation=""
	if model.can_build(r,h.lvl):
		h.planned=r
		save()
func pick_zone(i):
	zone_pick=i
func world():
	var pts=[Vector2(98,404),Vector2(189,338),Vector2(130,236),Vector2(273,223),Vector2(385,167),Vector2(505,226),Vector2(602,314),Vector2(686,243),Vector2(581,180),Vector2(664,126)]
	surface.draw_texture_rect(atlas,Rect2(18,65,766,508),false)
	for i in 9:
		surface.draw_dashed_line(pts[i],pts[i+1],INK,6,9)
		surface.draw_dashed_line(pts[i],pts[i+1],GOLD if i<s.open else DIM,3,9)
	for i in 10:
		var p=pts[i]
		surface.draw_circle(p,22,INK)
		surface.draw_arc(p,21,0,TAU,32,GOLD if i==zone_pick else MINT if i<=s.open else DIM,3)
		if i==s.zone: surface.draw_arc(p,27+sin(ui_time*4)*2,0,TAU,32,MINT,3)
		if i>s.open or i%5==4: tile(tools,11 if i>s.open else 10,p.x,p.y,31)
		else: label(("+" if i<s.open else "")+str(i+1),p.x-18,p.y+6,17,PALE,36,1)
		buttons.append([Rect2(p-Vector2(22,22),Vector2(44,44)),pick_zone.bind(i)])
		if p.distance_to(pointer())<24:
			box(p.x-92,p.y+25,184,26,INK)
			label(d.zones[i],p.x-92,p.y+43,14,GOLD,184,1)
		btn(str(i+1),18+i*68,585,63,38,pick_zone.bind(i),zone_pick==i)
	btn("Текущий",701,585,83,38,pick_zone.bind(s.zone))
	var z=max(0,zone_pick)
	var n=int(z/5)
	panel(799,65,402,558)
	label(["I    /    Зелёные земли","II    /    Забытый лес"][n],822,109,19,MINT)
	label(d.zones[z],822,159,24,GOLD,359)
	label("Уровень %d   •   "%(z*2+1)+("Вы здесь" if z==s.zone else "Пройдено" if z<s.open else "Открыто" if z==s.open else "Закрыто"),822,192,15)
	label("Враги",822,242,17,GOLD)
	label("  •  ".join(d.foes.slice(n*6,n*6+3)),822,271,15,DIM,355)
	label(("Босс   " if z%5==4 else "Страж   ")+d.foes[n*6+(5 if z%5==4 else 4)],822,307,16,PALE)
	label("Снаряжение   •   "+["Медная руда","Лесной кристалл"][n],822,361,16,MINT,357)
	if z in measures and measures[z][0]>=100:
		var r=measures[z]
		label("За час ≈ %d XP лидера  •  %d золота"%[r[2]*36000/r[0],r[1]*36000/r[0]],822,391,14,GOLD,355)
	else: label("Нет замеров за сеанс",822,391,14,DIM)
	if z<=s.open:
		btn("Фармить здесь",822,419,354,51,change_zone.bind(z,false),z==s.zone and not s.advance)
		btn("Испытание   /   Автопоход",822,480,354,51,change_zone.bind(z,true),z==s.zone and s.advance,GOLD)
	else: label("Сначала пройдите «"+d.zones[z-1]+"»",822,450,16,RED,359)
	label("Главы III – X в разработке",822,595,15,DIM)
var cache_key=[]
var listing=[]
var filter=0
var sorting=0
var confirmation=""

var filters=[-2,-1,-1,-1,0]
var old_serial=0
var dragging=-1
var hovered_uid=-1
var slot_hover=-1
func art_for(key):
	return skill_art[int(key/24)]
func portraits():
	var h=s.heroes[selected]
	for i in s.heroes.size():
		var id=s.heroes.keys()[i]
		btn("",18+i*54,59,50,46,select.bind(id),selected==id)
		sprite(0,id*6,43+i*54,102,40)
	label(d.heroes[selected].name+"   /   "+d.heroes[selected].job,367,87,20,GOLD,400)
	label("Ур. %d    •    Ресурс %d    •    %d золота"%[h.lvl,h.energy,s.gold],771,87,16,MINT,427,2)

func item_cell(v,x,y,z):
	if tab=="Склад": cell_hits.append([Rect2(x,y,z,z),v.uid,selected])
	btn("",x,y,z,z,choose.bind(v.uid),chosen==v.uid or v.uid in marked)
	surface.draw_rect(Rect2(x+2,y+2,z-4,z-4),RARE[v.q],false,2 if v.q>=2 else 1)
	icon(loot_icon(v),x+z/2,y+z/2-1,z-10)
	if Rect2(x,y,z,z).has_point(pointer()): hovered_uid=v.uid
	if model.protected(v): tile(tools,11,x+10,y+9,16)
	if v.get("unique",false) and not v.staff:
		box(x+4,y+z-16,14,13,INK)
		for dy in range(-5,6):
			var span=maxi(0,4-absi(dy)*2)
			box(x+10-span,y+z-10+dy,1+span*2,1,GOLD)
	if v.staff:
		var bx=x+4
		box(bx,y+z-16,12,13,INK)
		label("2",bx,y+z-5,11,GOLD if v.get("unique",false) else PALE,12,1)
	if v.uid in marked: box(x+3,y+3,10,10,MINT)
	elif v.uid>s.seen and v.uid not in s.heroes[selected].eq.values(): box(x+z-9,y+3,6,6,GOLD)
	if v.plus:
		box(x+z-24,y+z-16,22,14,INK)
		label("+"+str(v.plus),x+z-24,y+z-5,11,GOLD,22,1)

func include_item(v,used):
	if (v.uid in used)!=(filter==5): return false
	if filter==1 and not model.allowed(selected,v): return false
	if filter==3 and not model.protected(v): return false
	if filter==4 and not v.get("unique",false): return false
	if filter==7 and v.uid<=s.seen: return false
	if filters[0]>=0 and v.owner not in [-1,filters[0]]: return false
	if item_kind and item_kind!=(1 if v.slot<2 else 2 if v.slot<7 else 3): return false
	if filters[1]>=0 and filters[1]!=v.slot: return false
	if rare_mask and not (rare_mask & (1<<v.q)): return false
	if v.lvl>max_level: return false
	if v.lvl<filters[4] or (search and v.name.findn(search)<0): return false
	if filters[3]>=0:
		for a in v.aff:
			if a[0]==filters[3]: return true
		return false
	return true

var backlog=[]
var buckets={}
var indexed=0
var worn_set={}
var pending=false
func batch_grid():
	var start=Time.get_ticks_usec()
	while indexed<backlog.size():
		var v=backlog[indexed if sorting else backlog.size()-1-indexed]
		indexed+=1
		if include_item(v,worn_set):
			if not sorting: listing.append(v.uid)
			else:
				var k=v.q if sorting==1 else v.lvl if sorting==2 else v.name
				if k not in buckets: buckets[k]=[]
				buckets[k].append(v.uid)
		if indexed%256==0 and Time.get_ticks_usec()-start>=5500: return
	if sorting:
		var keys=buckets.keys()
		keys.sort()
		for k in keys: listing.append_array(buckets[k])
		listing.reverse()
	pending=false
	backlog=[]
	buckets={}
func rebuild(h):
	var key=[item_kind,selected,filter,sorting,h.lvl,search,filters.duplicate(),s.seen,rare_mask,max_level]
	if key==cache_key and old_serial==s.serial: return
	var used={}
	for u in s.heroes.values():
		for uid in u.eq.values(): used[uid]=true
	if key!=cache_key:
		cache_key=key
		listing=[]
		worn_set=used
		backlog=s.items.values()
		buckets={}
		indexed=0
		pending=true
		batch_grid()
	elif pending: return
	else:
		for id in range(old_serial,s.serial):
			if id not in s.items or not include_item(s.items[id],used): continue
			var idx=0
			if sorting:
				var attr="q" if sorting==1 else "lvl" if sorting==2 else "name"
				idx=listing.bsearch_custom(id,func(a,b):return s.items[a][attr]>s.items[b][attr],true)
			listing.insert(idx,id)
			if idx<page*columns(): page+=1.0/columns()
	old_serial=s.serial

func columns():
	return 8
func inventory(h):
	portraits()
	hovered_uid=-1
	slot_hover=-1
	panel(18,115,349,266)
	panel(376,115,309,266)
	panel(694,115,507,266)
	draw_card(h)
	var names=["Экипировка","Подходит","Материалы","Избранное","Уникальные","Надето","Расходники","Новое"]
	filter=s.get("filter",0)
	for i in names.size():
		btn(names[i],18+i*120,390,116,32,change_filter.bind(i),filter==i,GOLD if filter==i else PALE,14)
	btn(["Новые сверху","Редкость","Уровень"][sorting],980,390,218,32,sort_items)
	if filter in [2,6]:
		if filter==6: label("Нет расходников",34,486,18,DIM)
		else:
			for i in 2:
				panel(20+i*336,452,316,99)
				icon(21+i,71+i*336,501,72)
				label(["Медная руда","Лесной кристалл"][i],122+i*336,493,17)
				label(str(s.ore[i]),122+i*336,524,20,GOLD)
		return
	btn(("Поиск…" if not search else search)+("|" if editing else ""),18,429,214,31,begin_search,editing)
	var labels=["Класс","Слот","Редкость","Свойство","Ур. от "+str(filters[4])]
	if filters[0]>=-1: labels[0]="Общий" if filters[0]==-1 else d.heroes[filters[0]].job
	if filters[1]>=0: labels[1]=d.slots[filters[1]]
	if rare_mask: labels[2]=rarity_label()
	if filters[3]>=0: labels[3]=model.AFFIX[filters[3]]
	for i in 5: btn(labels[i],239+i*145,429,141,31,cycle_filter.bind(i))
	btn("Сброс фильтров",970,429,228,31,reset_filters)
	rebuild(h)
	if pending:
		label("Сортировка   %d / %d"%[indexed,backlog.size()],20,510,17,GOLD)
		return
	var cols=columns()
	var rows=max(2,int((canvas.size.y-516)/52))
	var limit=max(0,ceili(float(listing.size())/cols)-rows)
	page=clamp(page,0,limit)
	var start_index=roundi(page*cols)
	for i in rows*cols:
		var x=19+i%cols*52
		var y=467+int(i/cols)*52
		if start_index+i<listing.size(): item_cell(s.items[listing[start_index+i]],x,y,49)
		else: panel(x,y,49,49)
	var bottom=470+rows*52
	var right=canvas.size.x-27
	bar_vertical(right,467,rows*52,limit)
	label("Предметов  "+str(listing.size()),20,bottom+23,16,GOLD,205)
	btn("Прочитано",236,bottom,144,33,mark_read)
	label("Ctrl + клик   •   Выбрано %d"%marked.size(),398,bottom+22,14,DIM)
	if marked:
		btn("Подтвердить" if bulk=="sell" else "Продать",660,bottom,174,33,mass.bind("sell"),false,RED)
		btn("Подтвердить" if bulk=="break" else "Разобрать",842,bottom,172,33,mass.bind("break"),false,RED)
	if tab=="Кузница": btn("Создать  •  50 + 5",1022,bottom,174,33,craft)
	var uid=hovered_uid if hovered_uid in s.items and hovered_uid!=dragging else chosen
	if uid in s.items: compare(h,s.items[uid])
	else:
		tile(tools,9,942,208,92)
		label("Выберите вещь для сравнения",700,299,18,DIM,494,1)
	if dragging in s.items: icon(loot_icon(s.items[dragging]),pointer().x,pointer().y,42)

func bar_vertical(x,y,l,limit):
	box(x,y,15,l,EDGE)
	box(x,y+(l-24)*page/max(1,limit),15,24,GOLD)
	if Rect2(x,y,15,l).has_point(pointer()) and Input.is_mouse_button_pressed(1):
		page=roundi(clamp((pointer().y-y)/l,0,1)*limit)

var mastery_view=false

func progress_text(h):
	if h.lvl<100: return "Ур. %d   •   %d / %d"%[h.lvl,h.xp,d.xp[h.lvl]]
	var rank=h.get("mastery",0)
	if rank>=model.balance.mastery.limit: return "М%d   •   Карьера   %d XP"%[rank,h.xp]
	return "М%d   •   %d / %d"%[rank,h.xp,model.mastery_cost(rank)]

func toggle_mastery():
	mastery_view=not mastery_view

func pick_master(id,kind):
	if id==selected and model.choose_mastery(s.heroes[id],kind): save()

func draw_mastery(h):
	var rank=h.get("mastery",0)
	var choices=h.get("master_picks",[])
	var free=int(rank/model.balance.mastery.interval)-choices.size()
	label("Мастерство   %d / %d"%[rank,model.balance.mastery.limit],15,121,20,GOLD,413,1)
	label(progress_text(h),15,148,15,PALE,413,1)
	label("Выборов осталось  %d"%free if free else "Бонус каждые 5 рангов",15,178,15,MINT,413,1)
	for i in 3:
		var y=192+i*63
		var text=["Золото","Опыт навыков","Редкость"][i]
		var current=choices.count(i)*model.balance.mastery.bonuses[i]
		var title="%s   %.1f%%   →   %.1f%%"%[text,current*100,(current+model.balance.mastery.bonuses[i])*100]
		if free: btn(title,15,y,412,35,pick_master.bind(h.id,i))
		else: label("%s   +%.1f%%"%[text,current*100],15,y+22,15,PALE,412,1)
		label("На профиль   +%.1f%%"%(model.master_bonus(i)*100),15,y+52,13,DIM,412,1)
	label("Для каждого бонуса берётся лучший результат",15,398,13,GOLD,412,1)
	btn("Назад",15,420,412,38,toggle_mastery)

func draw_card(h):
	var staff=0 in h.eq and s.items[h.eq[0]].staff
	sprite(0,selected*6,190,309+2*sin(ui_time*3),176)
	for i in 10:
		var x=30+274*int(i/5)
		var y=122+i%5*51
		if Rect2(x,y,48,48).has_point(pointer()): slot_hover=i
		if i in h.eq: item_cell(s.items[h.eq[i]],x,y,48)
		else:
			panel(x,y,48,48)
			if i==1 and staff: tile(tools,11,x+24,y+24,33)
			else: sprite(3,i*6+selected if i<2 else i+10,x+24,y+41,34,Color("79849096"))
	label((d.slots[slot_hover]+(" "+str(slot_hover-6) if slot_hover in [7,8] else "")) if slot_hover>=0 else "Двуручное" if staff else "Снаряжение",85,356,15,GOLD,211,1)
	var interval=max(.2,d.heroes[h.id].stats[3]/(1+h.speed))
	var vals=["HP   %d / %d"%[h.hp,h.maximum],"Сила   %.1f     Броня   %.1f"%[h.power,h.armor],"Сопротивление   %.1f"%[(14 if h.id==4 else 8)*model.scale_at(h.lvl)],"Атаки/с   %.2f     Крит   %.1f%%"%[1/interval,h.crit*100],"База DPS   ≈ %.1f"%(h.power*(1+h.inc)/interval)]
	if detail: vals=["Весь профиль  •  факт","DPS   %.2f     HPS   %.2f"%[10*h.dmg/max(1,s.tick),10*h.heal/max(1,s.tick)],"Урон   %+.1f%%     Блок   %.0f%%"%[100*h.inc,100*h.block],"Золото   %+.1f%%    XP   %+.1f%%"%[100*h.gold,100*h.learning],"Всего XP   %d"%h.earned]
	for i in vals.size(): label(vals[i],392,144+i*29,16,MINT if i==0 else PALE,275)
	label(progress_text(h),393,294,15,GOLD,272,1)
	var full=h.lvl>=100 and h.get("mastery",0)>=model.balance.mastery.limit
	var goal=d.xp[h.lvl] if h.lvl<100 else model.mastery_cost(h.get("mastery",0))
	bar(393,304,272,6,1. if full else float(h.xp)/goal,GOLD)
	btn("Назад" if detail else "Подробнее",391,325,130 if h.lvl==100 else 275,39,flip_detail)
	if h.lvl==100: btn("Мастерство",525,325,141,39,toggle_mastery)
func flip_detail():
	detail=not detail
func compare(h,v):
	var worn=model.worn(v.uid)
	var own=v.uid in h.eq.values()
	var can=model.allowed(selected,v) and not worn
	var c=RARE[v.q]
	icon(loot_icon(v),737,155,54)
	label(v.name+"  +"+str(v.plus),777,146,18,c,406)
	label("%s  •  Ур. %d  •  %s  •  База %d"%[d.rare[v.q],v.lvl,d.heroes[v.owner].job if v.owner>=0 else "Общий",v.base],777,173,14,DIM,405)
	for i in v.aff.size():
		var a=v.aff[i]
		label(model.AFFIX[a[0]]+"  "+("%.1f%%"%(a[2]*100) if a[0]>=3 else str(a[2]))+"  Т"+str(a[1]),711+i%3*160,200+int(i/3)*21,14,PALE,154)
	if can:
		var copy=h.duplicate(true)
		s.heroes[selected]=copy
		model.equip(selected,v.uid)
		s.heroes[selected]=h
		var old=[]
		for i in h.eq:
			if copy.eq.get(i)!=h.eq[i]: old.append(s.items[h.eq[i]].name+" +"+str(s.items[h.eq[i]].plus))
		label("Смена   "+" / ".join(old) if old else "Свободный слот",710,248,14,DIM,470)
		for i in 4:
			var diff=[copy.power-h.power,copy.maximum-h.maximum,copy.armor-h.armor,(copy.crit-h.crit)*100][i]
			label(["Сила","HP","Броня","Крит"][i]+" %+.1f"%diff,710+119*i,274,14,RED if diff<0 else MINT,115)
	else: label("Надето" if own else "У другого героя" if worn else "Нужен уровень "+str(v.lvl) if v.lvl>h.lvl else "Другой класс",710,259,16,GOLD)
	if v.get("unique",false):
		label(["Каждый 7-й удар сокращает откат","Круговой удар поражает ещё две цели","Лечение на 3% нанесённого урона","Избыточное лечение даёт щит","Блок даёт щит союзнику","Лимит тотемов +1"][v.owner],711,235,12,GOLD,461)
	if v.uid!=chosen: return
	if own: btn("Снять",704,289,107,35,remove_gear.bind(h.eq.find_key(chosen)))
	elif can: btn("Надеть",704,289,107,35,wear.bind(chosen))
	if not v.get("unique",false):
		btn("Точно?" if confirmation=="unlock" else "Открыть" if v.locked else "Защитить",817,289,122,35,lock_item)
		if not worn and not v.locked:
			for i in 2:
				var op=["sell","break"][i]
				btn("Точно?" if confirmation==op else ["Продать","Разобрать"][i],945+i*124,289,120,35,transaction.bind(op),false,RED)
	else: label("Уникальный предмет",820,310,15,GOLD)
	if tab=="Кузница" and v.plus<10: btn("Заточить • %d золота + %d руды"%[model.forge_price(v),2+v.plus],705,331,483,37,transaction.bind("up"),false,GOLD)
func remove_gear(i):
	cell_hits.clear()
	var h=s.heroes[selected]
	h.eq.erase(i)
	model.refresh(h)
	cache_key=[]
	save()
func mark_read():
	s.seen=s.serial-1
	s.seen_count=s.counts.gear
	save()
func mass(op):
	if bulk!=op:
		bulk=op
		return
	for uid in marked: model.forge(uid,op)
	bulk=""
	marked.clear()
	chosen=-1
	cache_key=[]
	save()
func begin_search():
	editing=true
func cycle_filter(i):
	filters[i]+=5 if i==4 else 1
	if filters[i]>[5,9,4,7,100][i]: filters[i]=[-2,-1,-1,-1,0][i]
	page=0
func reset_filters():
	item_kind=0
	rare_mask=0
	max_level=100
	filters=[-2,-1,-1,-1,0]
	search=""
	change_filter(0)
func sort_items():
	sorting=(sorting+1)%4
	page=0

func change_filter(i):
	swap_uid=-1
	cell_hits.clear()
	cancel_plan()
	marked.clear()
	bulk=""
	s.filter=i
	page=0
	choose(-1)
	save()

func lock_item():
	if chosen not in s.items: return
	var v=s.items[chosen]
	if model.protected(v) and model.valuable(v) and unlock_id!=chosen:
		unlock_id=chosen
		return
	unlock_id=-1
	v.locked=not model.protected(v)
	if model.valuable(v): v.allow_salvage=not v.locked
	marked.erase(chosen)
	plan={}
	model.dirty(chosen)
	cache_key=[]
	save()
func transaction(which):
	if chosen not in s.items: return
	cache_key=[]
	if which!="up" and confirmation!=which+str(chosen):
		confirmation=which+str(chosen)
		return
	confirmation=""
	if model.forge(chosen,which):
		if which!="up": chosen=-1
		save()

func craft():
	var l=s.heroes[selected].lvl
	var index=int((l-1)/10)
	if index<s.ore.size() and s.gold>=50 and s.ore[index]>=5:
		s.gold-=50
		s.ore[index]-=5
		s.filter=0
		chosen=model.item(selected,0,l,0).uid
		windows["Склад"].choice=chosen
		save()

func quick_menu():
	btn("≡",width-33,3,29,29,menu_action.bind(0),mini_menu,GOLD,21)
	if mini_menu:
		var list=["Настройки","Звук  "+("выкл" if muted else "вкл"),"Поверх окон  "+("да" if top else "нет"),"Свернуть","Сохранить и выйти"]
		for i in 5: btn(list[i],width-178,33+i*22,174,22,menu_action.bind(i+1),false,GOLD if i==4 else PALE,13)
func sync_panel_mode(c):
	# Godot Windows forbids WS_EX_TOPMOST on transient windows.
	if top and c.win.transient: c.win.transient=false
	c.win.always_on_top=top
	if not top and c.title!="Склад": c.win.transient=true

func menu_action(i):
	mini_menu=not mini_menu if not i else false
	match i:
		1: show_tab("Настройки")
		2: muted=not muted
		3:
			top=not top
			get_window().always_on_top=top
			for c in windows.values(): sync_panel_mode(c)
		4: get_window().mode=Window.MODE_MINIMIZED
		5: exit_game()
	apply_audio()
	remember()
func set_pref(v):
	pref=v
	remember()
func sound(v):
	volume=v
	muted=false
	apply_audio()
	remember()
var effect_page=-1
const EFFECTS={
	"evade":[5,"Уклонение +20 п.п."],"haste":[6,"Скорость +25%"],
	"cry":[14,"Физ. урон +12%"],"parry":[17,"Физ. урон −25%"],
	"fury":[20,"Урон +25%"],"steel":[30,"Броня +30%, защита +15%"],
	"barrier":[39,"Щит"],"bless":[43,"Урон +12%"],"ward":[45,"Защита +15%"],
	"aggro":[50,"Провокация"],"block":[52,"Блок +20 п.п."],
	"bastion":[59,"Защита"],"awake":[71,"Тотемы +25%, ауры +15%"],
	"slow":[7,"Замедление"],"weak":[67,"Скорость −20%"],"crack":[15,"Броня −18%"],"curse":[69,"Стихийный урон +15%"]}

func set_effect_page(page_index):
	effect_page=page_index

func status_rows(unit,rows,prefix=""):
	for tag in unit.buff:
		if not model.active(unit,tag) or tag not in EFFECTS: continue
		var data=EFFECTS[tag]
		var code=unit.get("sources",{}).get(tag,data[0])
		var title=d.abilities[data[0]].name
		if code>=200: title=d.heroes[code-200].name+" • уникальный предмет"
		elif code>=100: title=model.tree.branches[code-100].name
		elif code>=0: title=d.abilities[code].name
		var value=data[1]
		if tag=="slow": value="Скорость −%.0f%%"%(unit.slow*100)
		if tag=="weak": title="Ослабление босса"
		if tag=="barrier":
			if unit.shield<=0: continue
			value+="  %d HP"%ceili(unit.shield)
		if tag=="bastion": value+=" +40%" if unit.id==4 else " +12%"
		rows.append([code if code>=0 and code<72 else data[0],prefix+title,value,unit.buff[tag]])

func effects_view(h):
	var rows=[]
	status_rows(h,rows)
	if h.id in s.party:
		for j in [2,5,6,7]:
			var power=model.aura(j)
			if power<=0: continue
			var stat={2:["Броня и сопротивление +",15],5:["Скорость и откат +",18],6:["Защита врагов −",18],7:["Урон врагов −",12]}[j]
			rows.append([60+j,d.abilities[60+j].name,stat[0]+("%.1f%%"%(stat[1]*power)),s.totems[j][0]])
	for e in s.en:
		if e.hp<=0 or e.get("enter",0)>s.tick: continue
		var prefix="%s №%d • "%[d.foes[e.kind],e.id+1]
		status_rows(e,rows,prefix)
		for dot in e.burn:
			if dot[3]<=0: continue
			var key=dot[4]
			var title=model.tree.branches[key-100].name if key>=100 else d.abilities[key].name
			rows.append([1 if key>=100 else key,prefix+title,"Осталось импульсов   %d"%dot[3],dot[2]+10*(dot[3]-1)])
	var pages=maxi(1,ceili(rows.size()/6.))
	effect_page=mini(pages-1,effect_page)
	label("Эффекты   •   "+d.heroes[h.id].name,15,113,17,GOLD,410)
	if not rows: label("Нет временных эффектов",15,240,16,DIM,410,1)
	for i in mini(6,rows.size()-effect_page*6):
		var r=rows[effect_page*6+i]
		var y=125+i*50
		panel(13,y,416,47)
		tile(art_for(r[0]),r[0]%24,38,y+23,35)
		label(r[1],64,y+19,14,PALE,286)
		label(r[2],64,y+38,13,MINT,286)
		label("%.1f с"%((r[3]-s.tick)*.1),352,y+29,14,GOLD,68,2)
	btn("Назад",14,436,175,38,set_effect_page.bind(-1))
	if pages>1:
		btn("‹",209,436,52,38,set_effect_page.bind(maxi(0,effect_page-1)))
		label("%d / %d"%[effect_page+1,pages],265,461,15,PALE,104,1)
		btn("›",375,436,52,38,set_effect_page.bind(mini(pages-1,effect_page+1)))

func faces():
	for i in s.heroes.size():
		var id=s.heroes.keys()[i]
		btn("",10+i*48,44,45,41,select.bind(id),selected==id)
		sprite(0,id*6,33+i*48,83,38)
		var hero=s.heroes[id]
		var n=0
		for key in hero.buff:
			if key in EFFECTS and model.active(hero,key) and (key!="barrier" or hero.shield>0):
				var icon_key=hero.get("sources",{}).get(key,EFFECTS[key][0])
				if icon_key>=72 or icon_key<0: icon_key=EFFECTS[key][0]
				tile(art_for(icon_key),icon_key%24,17+i*48+n*14,79,14)
				n+=1
				if n==3: break
	label("Ур. %d"%s.heroes[selected].lvl,303,70,15,GOLD)
func compact_view(h):
	if tab in ["Склад","Группа","Умения","Таланты"]: faces()
	match tab:
		"Сравнение": comparison(h)
		"Склад": bag_view(h)
		"Кузница":
			chosen=windows["Склад"].choice
			if chosen in s.items:
				var v=s.items[chosen]
				icon(loot_icon(v),174,120,72)
				label(v.name+" +"+str(v.plus),10,155,16,RARE[v.q],328,1)
				btn("Заточить • %d золота + %d руды"%[model.forge_price(v),2+v.plus],12,177,324,42,transaction.bind("up"),false,GOLD,14)
			else: label("Выберите предмет в центре",16,136,16,DIM,316,1)
			btn("Создать • 50 золота + 5 руды",12,240,324,43,craft)
		"Параметры": attributes(h)
		"Умения": book_view(h)
		"Таланты": talent_ui(h)
		"Настройки":
			label("Частота кадров",16,65,15,GOLD)
			for i in 3: btn(str([15,30,60][i])+" FPS",14+102*i,77,98,32,set_pref.bind([15,30,60][i]),pref==[15,30,60][i])
			label("Громкость   %d%%"%volume,16,143)
			bar(15,159,300,9,volume*.01,MINT)
			for i in 101: buttons.append([Rect2(14+3*i,148,3,29),sound.bind(i)])
		"Группа":
			if effect_page>=0:
				effects_view(h)
				return
			if h.lvl==100:
				if mastery_view:
					draw_mastery(h)
					return
				btn("Мастерство   %d"%h.get("mastery",0),216,429,208,32,toggle_mastery,false,GOLD)
			label(progress_text(h),172,223,13,MINT,254)
			preview_actor(h,89,222,128)
			label(d.heroes[selected].name,172,119,19,COLORS[selected])
			label(d.heroes[selected].job,172,147,16)
			label("HP %d / %d"%[h.hp,h.maximum],172,174,14,MINT)
			label("Сила %d   Броня %d"%[h.power,h.armor],172,199)
			var n=s.party.size()
			label("Шанс среди классовых вещей  %.1f%%"%(100.*(1. if n==1 else max(.5,1./n+.2) if selected==s.focus else (1.-max(.5,1./n+.2))/(n-1) if s.focus in s.party else 1./n) if selected in s.party else 0.),18,257,14,GOLD)
			for i in 4:
				btn([["Передняя","Средняя","Задняя"][h.row],"Приоритет","В резерв" if selected in s.party else "Вернуть","Первым"][i],15+i%2*209,273+int(i/2)*45,205,40,party_change.bind(["row","focus","reserve","front"][i]),i==1 and selected==s.focus)
			btn("Нанять героя",15,384,204,38,show_tab.bind("Таверна"))
			btn("Сменить профиль",224,384,204,38,switch_out)
			btn("Эффекты боя",15,429,192,32,set_effect_page.bind(0),false,MINT)
			if h.lvl<100: label("Золото   %d"%s.gold,220,451,14,GOLD)
			var r=measure_hero(h)
			label("Замер   %.1f DPS   •   лечение %.1f/с   •   защита %.1f/с"%r.slice(0,3) if r else "Недостаточно данных за текущий замер",18,478,13,DIM,410)
		"Карта": map_view()
		"Отчёт":
			var a=s.report
			if not a: return
			label("С возвращением!   "+d.zones[a.zone],16,72,19,GOLD)
			label("%d ч %d мин   /   лимит 24 ч   •   Убито %d"%[a.duration/3600,int(a.duration/60)%60,a.kills],16,104)
			label("Побед %d   •   Поражений %d   •   Боссов %d"%[a.wins,a.losses,a.boss],16,133)
			label("Золото +%d    Руда +%d    Вещи +%d"%[a.gold,a.ore[0]+a.ore[1],a.gear],16,162,15,GOLD)
			for i in a.xp.size():
				var p=a.xp[i]
				label("%s   +%d XP   %d → %d"%[d.heroes[p[0]].name,p[1],p[2],p[3]],16,199+i*24,14,MINT,275)
			for i in 5: label(d.rare[i]+"   "+str(a.rarity[i]),296,199+i*24,14,RARE[i])
			for i in a.get("best",[]).size():
				var uid=a.best[i]
				if uid in s.items:
					btn("",18+72*i,349,64,62,inspect_loot.bind(uid))
					icon(loot_icon(s.items[uid]),50+72*i,379,53)
			btn("Продолжить",16,430,208,40,close_panel)
			btn("Склад",232,430,220,40,show_tab.bind("Склад"))
		"Статистика": stats_window()
		"Находки":
			var finds=recent_items()
			btn(["Все","Эпические","Легендарные","Мифические"][history_filter],14,48,133,30,next_history_filter,false,GOLD,13)
			btn("Звон "+("вкл" if chime else "выкл"),151,48,109,30,change_feed.bind(true),false,PALE,13)
			btn(["Вся добыча","Ценная","Без эффектов"][effects],264,48,146,30,change_feed.bind(false),false,PALE,13)
			if not finds: label("Нет находок этой редкости",15,120)
			for i in 8:
				var j=i+8*history_page
				if j>=finds.size(): break
				var entry=finds[j]
				var uid=entry[0]
				btn(entry[1]+("   /   нет на складе" if uid not in s.items else "   /   надето" if model.worn(uid) else "   /   склад"),14,85+i*41,396,38,inspect_loot.bind(uid) if uid in s.items else clear_notice,false,RARE[entry[2]])
			btn("Назад",14,420,188,40,history.bind(-1))
			btn("Далее",210,420,198,40,history.bind(1))
		_: panel_content()
func history(delta):
	history_page=clampi(history_page+delta,0,maxi(0,ceili(recent_items().size()/8.)-1))
func recent_items():
	var found=s.get("finds",[])
	return found if not history_filter else found.filter(func(v):return v[2]==history_filter+1)
func next_history_filter():
	history_filter=(history_filter+1)%4
	history_page=0
func change_feed(sound_only):
	if sound_only: chime=not chime
	else: effects=(effects+1)%3
	remember()
func open_drop(uid):
	if not plan and not task_busy: inspect_loot(uid)
func inspect_loot(uid):
	if uid not in s.items or task_busy: return
	reset_filters()
	if model.worn(uid):
		for hero in s.heroes.values():
			if uid in hero.eq.values(): select(hero.id)
	inspect_pending=uid
	show_tab("Склад")
	windows["Склад"].choice=uid
func replay():
	s.report=s.last_report
	show_tab("Отчёт")
func map_view():
	surface.draw_texture_rect(atlas,Rect2(12,48,430,286),false)
	var last=Vector2.ZERO
	for i in 10:
		var p=Vector2([57,109,75,155,216,286,337,386,326,377][i],[236,200,143,136,104,137,187,145,111,85][i])
		if i: surface.draw_dashed_line(last,p,INK,3,6)
		last=p
		surface.draw_circle(p,15,INK)
		surface.draw_arc(p,16,0,TAU,32,GOLD if i==zone_pick else MINT if i<=s.open else DIM,2)
		if i>s.open or i%5==4: tile(tools,11 if i>s.open else 10,p.x,p.y,24)
		else: label(str(i+1),p.x-15,p.y+5,14,MINT if i<s.open else PALE,30,1)
		if i==s.zone: surface.draw_arc(p,20+sin(ui_time*3),0,TAU,32,MINT,2)
		buttons.append([Rect2(p-Vector2.ONE*17,Vector2.ONE*34),pick_zone.bind(i)])
	var z=max(0,zone_pick)
	label(d.zones[z]+"    •    Ур. "+str(z*2+1),16,365,19,GOLD)
	label(d.foes[int(z/5)*6+(5 if z%5==4 else 4)],16,394,15,PALE,188)
	if z%5==4:
		var bonus=model.balance.chapter_bonus[int(z/5)]
		var material="руды" if z==4 else "кристалла"
		var reward="Первая победа   +%d з.   +%d %s"%[bonus.gold,bonus.ore,material]
		label("Награда за главу получена" if s.open>z else reward,208,394,13,MINT if s.open>z else GOLD,230,2)
	var r=measures.get(z,[0,0,0])
	if r[0]>=100: label("%d XP/ч    %d золота/ч"%[r[2]*36000/r[0],r[1]*36000/r[0]],16,420,14,MINT)
	if z<=s.open:
		btn("Фармить",16,441,205,44,change_zone.bind(z,false))
		btn("Автопоход",230,441,205,44,change_zone.bind(z,true))
	else: label("Пройдите «"+d.zones[z-1]+"»",16,462,15,RED)
func toggle_options():
	var c=windows["Умения"]
	c.options_open=not c.get("options_open",false)

func pick_option(j,i,col):
	var h=s.heroes[selected]
	if h.rank.get(j,1)<model.paths.thresholds[i]: return
	var options=h.get("pending_options",h.get("options",{})).duplicate(true)
	var row=options.get(j,[-1,-1,-1,-1])
	row[i]=-1 if row[i]==col else col
	options[j]=row
	if s.walk>0:
		h.options=options
		h.erase("pending_options")
		model.refresh(h)
	else: h.pending_options=options
	save()

func option_view(h,j):
	var key=h.id*12+j
	var a=d.abilities[key]
	var rank=h.rank.get(j,1)
	var row=h.get("pending_options",h.get("options",{})).get(j,[-1,-1,-1,-1])
	var paths=model.paths
	tile(art_for(key),key%24,39,133,52)
	label(a.name,76,124,17,GOLD,325)
	label("Ранг %d / 20"%rank,76,147,14,MINT)
	if rank<5: label("Первый выбор на ранге 5",176,147,12,DIM,222,2)
	if rank<20:
		var need=roundi(6000*pow(1.19,rank-1))
		bar(14,167,390,6,float(h.practice.get(j,0))/need,MINT)
		label("Опыт навыка   %d / %d"%[h.practice.get(j,0),need],14,192,13,PALE)
	else: label("Достигнут максимальный ранг",14,190,14,MINT)
	for i in 4:
		var y=206+i*44
		var open=rank>=paths.thresholds[i]
		label("Р. %d"%paths.thresholds[i],12,y+23,13,GOLD if open else DIM)
		for col in 3:
			var kind=paths.choices[key][col]
			var info=paths.effects[kind]
			var unit=" п.п." if kind in ["crit","restore"] else "" if kind=="focus" else "%"
			var caption=info[0]+(" −" if kind in ["cost","cool"] else " +")+str(int(info[i+1]))+unit
			var x=55+col*117
			if open: btn(caption,x,y,114,37,pick_option.bind(j,i,col),row[i]==col,MINT if row[i]==col else PALE,12)
			else:
				box(x,y,114,37,CARD)
				label(caption,x,y+23,12,DIM,114,1)
	var tip="Бонус действует, пока навык в ротации." if a.cd==0 else "Бонусы строк складываются для этого умения."
	if key==42: tip="Лечение после очищения в процентах от силы."
	if key==46: tip="Здоровье и энергия воскрешённого героя."
	if "aura" in paths.choices[key]: tip="Аура усиливает базовый эффект тотема."
	label(tip,14,402,13,PALE,390)
	label("Один выбор в строке. Повторный клик снимает его.",14,428,12,DIM,390)
	label("Изменения вступят в силу после боя" if h.has("pending_options") and h.pending_options.get(j,[])!=h.get("options",{}).get(j,[]) else "Смена бесплатна. Откат умения сохраняется.",14,455,13,GOLD,390)
	btn("К книге умений",13,481,391,39,toggle_options,false,MINT,14)

func book_view(h):
	if windows["Умения"].get("options_open",false):
		option_view(h,chosen if chosen in range(12) else 0)
		return
	var cap=2+int(h.lvl>=5)+int(h.lvl>=10)+int(h.lvl>=20)+int(h.lvl>=30)
	if h.has("pending_slots"):
		label("После боя",13,108,14,GOLD)
		btn("Отменить",115,87,114,27,cancel_rotation,false,PALE,13)
	else: label("Автоатака   •   Очерёдность умений",13,110,15,GOLD)
	if selected==5:
		var n=rotation(h).filter(func(i):return i in [0,2,3,4,5,6,7,10]).size()
		label("Тотемы %d/%d"%[n,model.totem_cap(h)],295,110,13,RED if n>model.totem_cap(h) else MINT)
	for i in 18:
		var j=rotation(h)[i] if i<rotation(h).size() else -1 if i<6 else i-6
		var x=12+i%6*66
		var y=119+int(i/6)*68
		btn("",x,y,62,62,place_skill.bind(i,cap) if i<6 else choose.bind(j),j>=0 and (chosen==j or j in rotation(h)))
		if j<0:
			label("+" if i<cap else "Ур. "+str([1,1,5,10,20,30][i]),x,y+36,14,DIM,62,1)
			continue
		var key=selected*12+j
		tile(art_for(key),key%24,x+31,y+31,54)
		var lvl=d.abilities[key].level
		box(x+2,y+44,58,16,INK)
		label("Ур. "+str(int(lvl)) if h.lvl<lvl else "Ранг "+str(h.rank.get(j,1)),x,y+56,12,RED if h.lvl<lvl else MINT,62,1)
	var j=chosen if chosen in range(12) else 0
	var a=d.abilities[selected*12+j]
	var rank=h.rank.get(j,1)
	label(a.name,13,342,17,GOLD,390)
	surface.draw_multiline_string(font,Vector2(13,363),a.text,HORIZONTAL_ALIGNMENT_LEFT,394,13,3,PALE)
	var limit=int(a.targets)+int(a.id==13 and h.unique)*2
	var target_text="группа" if a.id in [14,41,43,45,47,57,59,62,65] else "1 цель" if limit==1 else "до %d целей"%limit
	if a.id in [5,6,17,20,30,32,50,52,71]: target_text="на себя"
	if a.id in [66,67]: target_text="все враги"
	if a.hits>1: target_text+=" ×"+str(int(a.hits))
	var delay=maxi(5,roundi(model.skill_delay(h,j)*10))*.1
	label(("%.1f с  •  расход %d  •  "%[delay,model.skill_cost(h,j)]).replace(".",",")+target_text if a.cd else "Пассивное умение",13,411,13,MINT,253)
	if a.cd and Rect2(12,390,258,26).has_point(pointer()):
		canvas.tooltip_text=("Базовое время %.1f с  •  Итог %.1f с\nСнижение до 70%% • минимум %.1f с"%[a.cd,delay,model.rules.minimum.get(str(a.id),.5)]).replace(".",",")
	var value="Ранг %d"%rank
	if a.k>0: value+="   ×%.2f"%model.skill_power(h,j)+(" → ×%.2f"%model.skill_power(h,j,rank+1) if rank<20 else "")
	if a.k==0 and model.option(h,j,"time")>0:
		value+="   Время +%d%%"%roundi(100*model.option(h,j,"time"))
	label(value,13,433,14,PALE,248)
	btn("Модификаторы",267,394,137,43,toggle_options,false,GOLD,13)
	if j in rotation(h):
		btn("Снять",12,446,190,33,skill_change.bind(j,0))
		btn("В начало",208,446,194,33,skill_change.bind(j,1))
	elif h.lvl>=a.level and rotation(h).size()<cap: btn("Взять",12,446,190,33,skill_change.bind(j,2))
	btn("Запомнить",12,486,190,33,save_rotation.bind(true))
	if h.has("preset"): btn("Применить",208,486,194,33,save_rotation.bind(false))

func next_owner():
	cell_hits.clear()
	var ids=[-2]+s.heroes.keys()
	filters[0]=ids[(ids.find(filters[0])+1)%ids.size()]
	clear_marks()
	page=0
func next_kind():
	cell_hits.clear()
	item_kind=(item_kind+1)%4
	clear_marks()
	page=0
func hero_values(h):
	return [["Физ. атака",h.physical],["Маг. атака",h.magical],["Здоровье",h.maximum],["Броня",h.armor],["Маг. защита",h.resist],["Ресурс",h.capacity],["Блок, %",100.*h.block],["Скорость, %",100.*h.speed],["Крит, %",100.*h.crit],["Крит ×",h.crit_mult],["Двойной, %",100.*h.double_hit],["Тройной, %",100.*h.triple_hit],["Снижение CD, %",100.*h.cdr],["Исходное снижение, %",100.*h.raw_cd],["Лечение, %",100.*h.wisdom]]

func attributes(h):
	label(d.heroes[selected].name,12,71,18,GOLD)
	var rows=hero_values(h)
	label("СИЛ %d   ЛОВ %d   ВЫН %d   ИНТ %d   МДР %d"%h.attributes,12,402,12,PALE,360)
	label("СИЛ +1 физ.  •  ИНТ +1 маг.  •  ВЫН +5 HP, +0,5 брони",12,425,12,GOLD,360)
	label("ЛОВ +0,3% скорости и +0,2% крита",12,445,12,DIM,360)
	label("МДР +2 ресурса и +0,3% лечения",12,465,12,DIM,360)
	for i in rows.size():
		label(rows[i][0],14,97+i*22,14,DIM)
		label("%.2f"%rows[i][1],216,97+i*22,14,PALE,145,2)
func bag_view(h):
	cell_hits.clear()
	if task_busy:
		label(task_label,17,150,16,GOLD)
		return
	hovered_uid=-1
	slot_hover=-1
	label(d.heroes[selected].name+"   /   "+d.heroes[selected].job,13,105,14,GOLD,400,1)
	btn("Статы",365,49,56,31,toggle_side.bind("Параметры"),false,GOLD,13)
	draw_ellipse41(291,226,106)
	preview_actor(h,291,226,106)
	# Hands, head, torso, gloves, legs, boots, rings and necklace.
	var cells=[[16,166],[116,166],[66,116],[66,166],[16,216],[66,216],[116,216],[373,166],[373,216],[373,116]]
	box(88,139,2,100,Color("94704a"))
	box(39,188,100,2,Color("94704a"))
	box(39,238,100,2,Color("94704a"))
	for i in 10:
		var x=cells[i][0]
		var y=cells[i][1]
		if i in h.eq: item_cell(s.items[h.eq[i]],x,y,46)
		else:
			panel(x,y,46,46)
			if i==1 and h.eq.has(0) and s.items[h.eq[0]].staff: tile(tools,11,x+23,y+23,31)
			else:
				var ghost=[0,5,35,41,49,54,59,64,64,69][i]
				sprite(14,ghost,x+23,y+39,33,Color(.65,.73,.85,.39))
		if Rect2(x,y,46,46).has_point(pointer()):
			slot_hover=i
			if i not in h.eq: canvas.tooltip_text="Вторая рука занята посохом" if i==1 and h.eq.has(0) and s.items[h.eq[0]].staff else d.slots[i]
		if chosen in s.items and model.allowed(selected,s.items[chosen]) and i in model.destinations(s.items[chosen]): surface.draw_rect(Rect2(x,y,46,46),MINT,false,2)
	var limit=d.xp[h.lvl] if h.lvl<100 else model.mastery_cost(h.get("mastery",0))
	bar(123,109,184,3,float(h.xp)/maxf(1.,limit),MINT)
	label("Атака %d"%h.power,215,244,12,PALE,78,1)
	label("HP %d"%h.maximum,293,244,12,MINT,78,1)
	label("Крит %.0f%%"%(100*h.crit),216,261,12,GOLD,154,1)
	label("Золото",120,134,12,DIM,100)
	label(str(s.gold),120,153,14,GOLD,101)
	filter=s.get("filter",0)
	btn("Экипировка",10,270,202,26,change_filter.bind(0),filter==0,PALE,13)
	btn("Материалы",218,270,202,26,change_filter.bind(2),filter==2,PALE,13)
	if filter==2:
		for i in 2:
			icon(21+i,48,345+i*72,53)
			label(["Медная руда","Лесной кристалл"][i]+"   ×"+str(s.ore[i]),95,352+i*72,17,MINT)
		return
	btn("Все герои" if filters[0]<0 else d.heroes[filters[0]].name,10,301,145,27,next_owner,false,PALE,13)
	btn(["Все типы","Оружие","Броня","Бижутерия"][item_kind],160,301,132,27,next_kind,false,PALE,13)
	if select_mode:
		btn("Ранг",298,301,57,27,open_filter.bind(2),rare_mask!=0,PALE,12)
		btn("Ур.",359,301,61,27,open_filter.bind(4),false,PALE,12)
	else: label("ПКМ • надеть / снять",296,320,12,DIM,125)
	rebuild(h)
	if pending:
		# Newest-first order is stable before the rest of the index is ready.
		if not sorting and page==0:
			for i in mini(24,listing.size()):
				if listing[i] in s.items: item_cell(s.items[listing[i]],13+51*(i%8),336+48*int(i/8),46)
		label("Выборка   %d / %d"%[indexed,backlog.size()],15,503,14,GOLD)
		bar(15,515,395,5,float(indexed)/maxi(1,backlog.size()),MINT)
		return
	if inspect_pending>=0 and tab=="Склад":
		page=maxi(0,int(listing.find(inspect_pending)/8))
		inspect_pending=-1
	page=clamp(page,0,max(0,ceili(listing.size()/8.)-3))
	for i in 24:
		var j=int(page*8)+i
		var x=13+51*(i%8)
		var y=336+48*int(i/8)
		if j<listing.size() and listing[j] in s.items: item_cell(s.items[listing[j]],x,y,46)
		else: panel(x,y,46,46)
	label("Предметов: %d"%listing.size(),10,503,13,DIM,140)
	btn(["Дата","Редкость","Уровень","Имя"][sorting],149,482,90,27,sort_items,false,PALE,13)
	btn("Прочитано",242,482,88,27,mark_read,false,PALE,12)
	btn("Выбор",333,482,88,27,toggle_marking,select_mode,GOLD,12)
	if plan:
		label("Распыление   •   защищено %d"%(plan.skip+skipped),12,535,15,GOLD)
		for i in 5: label(d.rare[i].left(4)+" "+str(plan.rarity[i]),11+82*i,557,12,RARE[i],80)
		label("+%d золота   +%d руды   +%d кристаллов"%[plan.gold,plan.ore[0],plan.ore[1]],12,580,14,MINT)
		btn("Распылить %d предметов"%plan.ids.size(),10,596,289,39,commit_plan,false,RED)
		btn("Отмена",303,596,116,39,cancel_plan)
		return
	if select_mode:
		label("Выбрано %d   •   Защищено %d"%[marked.size(),skipped],12,537,15,GOLD)
		label("ЛКМ меняет выбор. Надетые вещи и замки исключены.",12,559,13,DIM,406)
		btn("Все по фильтру",10,572,190,31,mark_all,false,MINT,14)
		btn("Снять выбор",207,572,211,31,clear_marks,false,PALE,14)
		btn("Завершить выбор",10,610,175,31,cancel_plan,false,DIM,13)
		btn("Распылить   /   %d"%marked.size(),190,610,229,31,begin_plan.bind(marked.keys()),false,GOLD,14)
		return
	if swap_uid in s.items:
		var candidate=s.items[swap_uid]
		var options=model.destinations(candidate)
		label("Выберите замену" if options.size()==2 else "Сменить двуручное снаряжение?",14,547,16,GOLD)
		for j in options.size():
			var dest=options[j]
			var title=d.slots[dest]+(" "+str(j+1) if dest in [7,8] else "")
			btn(title,12+j*136,562,131,42,confirm_swap.bind(selected,swap_uid,dest),false,MINT,14)
			if Rect2(12+j*136,562,131,42).has_point(pointer()): target_slot=dest
		btn("Отмена",285,562,128,42,func(): swap_uid=-1)
		return
	var uid=hovered_uid if hovered_uid in s.items else chosen
	if hovered_uid in s.items and "Сравнение" in windows and tab=="Склад" and dragging<0 and swap_uid<0:
		comparison_uid=uid
	if uid in s.items:
		var v=s.items[uid]
		label(v.name+"   •   "+d.rare[v.q]+"   •   Ур. "+str(v.lvl)+"   +"+str(v.plus),12,530,14,RARE[v.q],406)
		var a=[]
		for aff in v.aff: a.append(model.aff_text(aff))
		var base_text=("База с заточкой %.2f"%model.item_base(v)).replace(".",",")
		label(base_text+"   "+"  ".join(a.slice(0,2)),12,551,13,PALE,405)
		if hovered_uid in s.items:
			var owner=d.heroes[v.owner].job if v.owner>=0 else "Все герои"
			var kind="Двуручное" if v.staff else d.slots[v.slot]
			var lines=[v.name+"   +"+str(v.plus)+" • "+d.rare[v.q],kind+" • "+owner+" • Ур. "+str(v.lvl),base_text]
			lines.append_array(a)
			if v.get("unique",false) and v.owner>=0: lines.append(unique_text(v.owner))
			canvas.tooltip_text="\n".join(lines)
		if unlock_id==v.uid:
			label("Снять защиту от распыления с этой вещи?",12,570,13,RED,405)
		elif model.allowed(selected,v):
			var copy=preview_build(h,v)
			label("Атака %+.1f   Броня %+.1f   HP %+.1f   Крит %+.1f%%"%[copy.power-h.power,copy.armor-h.armor,copy.maximum-h.maximum,(copy.crit-h.crit)*100],12,570,13,MINT,403)
		else: label("Требуется "+(d.heroes[v.owner].job if v.owner>=0 else "")+"   ур. "+str(v.lvl),12,570,13,RED)
	else: label("Ctrl + клик для выбора нескольких вещей",12,548,14,DIM)
	if chosen in s.items:
		var v=s.items[chosen]
		if chosen in h.eq.values(): btn("Снять",10,578,99,29,confirm_removal.bind(selected,chosen))
		elif not model.worn(chosen) and model.allowed(selected,v): btn("Надеть",10,578,99,29,wear.bind(chosen))
		btn("Открыть" if v.locked else "Защита",112,578,99,29,lock_item)
		if tab=="Кузница": btn("+1   %d з.  %d р."%[model.forge_price(v),2+v.plus],215,578,202,29,transaction.bind("up"))
		elif not model.protected(v) and not model.worn(chosen):
			btn("Точно?" if confirmation==("sell"+str(chosen)) else "Продать",215,578,99,29,transaction.bind("sell"))
			btn("Разобрать",317,578,102,29,begin_plan.bind([chosen]),false,RED,13)
	if bag_msg: label(bag_msg,12,635,13,RED,175)
	elif chosen in s.items and tab=="Склад" and not marked: btn("Сравнить",10,611,175,30,show_comparison.bind(chosen),false,MINT,14)
	elif tab=="Кузница": btn("Создать 50 з. + 5 р.",10,611,175,30,craft,false,GOLD,13)
	elif marked: btn("Снять выделение",10,611,175,30,cancel_plan,false,DIM,13)
	else: btn("Найти улучшения",10,611,175,30,find_upgrade,false,MINT,13)
	btn("Распыление   /   %d"%marked.size(),190,611,229,30,begin_plan.bind(marked.keys()),false,GOLD,14)
func begin_plan(ids):
	if not ids: return
	if not select_mode: skipped=0
	plan={}
	if ids.size()<1000:
		plan=model.preview(ids)
		return
	task_busy=true
	var result=model.preview([])
	for i in range(0,ids.size(),512):
		var part=model.preview(ids.slice(i,i+512))
		result.ids.append_array(part.ids)
		result.skip+=part.skip
		result.gold+=part.gold
		for j in 2: result.ore[j]+=part.ore[j]
		for j in 5: result.rarity[j]+=part.rarity[j]
		task_label="Подготовка   %d / %d"%[i,ids.size()]
		if i%2048==0: await get_tree().process_frame
	task_busy=false
	plan=result
func toggle_marking():
	if select_mode: cancel_plan()
	else:
		select_mode=true
		plan={}
		chosen=-1
func clear_marks():
	marked.clear()
	skipped=0
	plan={}
func mark_all():
	if pending: return
	select_mode=true
	clear_marks()
	var snapshot=listing.duplicate()
	task_busy=true
	for i in range(0,snapshot.size(),1024):
		var part=model.preview(snapshot.slice(i,i+1024))
		skipped+=part.skip
		for uid in part.ids: marked[uid]=true
		if i%4096==0 and snapshot.size()>4096:
			task_label="Выбор   %d / %d"%[i,snapshot.size()]
			await get_tree().process_frame
	task_busy=false
func cancel_plan():
	rare_mask=0
	max_level=100
	filters[4]=0
	clear_marks()
	select_mode=false
func commit_plan():
	if not plan: return
	if plan.ids.size()>1000:
		task_busy=true
		var candidate=preload("res://combat.gd").new()
		candidate.s=s.duplicate()
		candidate.s.items=s.items.duplicate()
		candidate.s.dirty=s.get("dirty",{}).duplicate()
		candidate.s.ore=s.ore.duplicate()
		var check_gold=0
		var check_ore=[0,0]
		var check_counts=[0,0,0,0,0]
		var cutoff=s.serial
		for i in range(0,plan.ids.size(),512):
			var part=candidate.preview(plan.ids.slice(i,i+512))
			if part.skip or not candidate.dismantle(part):
				task_busy=false
				begin_plan(plan.ids)
				return
			check_gold+=part.gold
			for j in 2: check_ore[j]+=part.ore[j]
			for j in 5: check_counts[j]+=part.rarity[j]
			task_label="Проверка   %d / %d"%[i,plan.ids.size()]
			if i%1024==0: await get_tree().process_frame
		task_busy=false
		if check_gold!=plan.gold or check_ore!=plan.ore or check_counts!=plan.rarity:
			begin_plan(plan.ids)
			return
		for uid in range(cutoff,s.serial):
			if uid in s.items: candidate.s.items[uid]=s.items[uid]
		s.items=candidate.s.items
		if not s.has("dirty"): s.dirty={}
		s.dirty.merge(candidate.s.dirty)
		s.gold+=check_gold
		for i in 2: s.ore[i]+=check_ore[i]
		s.transaction=s.get("transaction",0)+1
		cancel_plan()
		cache_key=[]
		chosen=-1
		# Save the committed state in pages. The normal close path still flushes synchronously.
		task_busy=true
		task_label="Сохранение склада…"
		while auto_writer:
			await get_tree().process_frame
		timer=0
		while not frozen:
			autosave()
			if auto_writer or not s.get("dirty",{}): break
			task_label="Сохранение склада   •   осталось страниц: %d"%s.dirty.size()
			await get_tree().process_frame
		while auto_writer:
			await get_tree().process_frame
		task_busy=false
	elif model.dismantle(plan):
		cancel_plan()
		cache_key=[]
		chosen=-1
		save()
	else: plan=model.preview(plan.ids)

func pick_camp(id):
	camp_id=id
func camp():
	surface.draw_texture_rect(sky,Rect2(0,50,1220,382),false,Color("7480ad"))
	box(0,293,1220,139,Color("161426bf"))
	for i in 8:
		sprite(5,i%4,i*165,304,160,Color("707193"))
	for j in 9:
		surface.draw_circle(Vector2(610,280),160-j*16,Color(1.,.51,.15,.035))
	for j in 23:
		var t=fmod(ui_time*1.25+j*.173,1.)
		var x=610+sin(j*3.4+t*6)*31*(1.-t)
		box(x-7,294-t*87,14*(1-t),16,Color(1.,.29+.59*t,.09,1.-t))
	for id in 6:
		var x=[138,309,469,751,911,1082][id]
		var y=[287,259,236,236,259,287][id]
		if id==camp_id: surface.draw_arc(Vector2(x,y-67),82,0,TAU,48,GOLD,3)
		sprite(0,id*6+int(ui_time*6)%5,x,y,145)
		btn(d.heroes[id].name,x-80,y+8,160,32,pick_camp.bind(id),id==camp_id,COLORS[id])
	label(d.heroes[camp_id].job+"    /    "+d.heroes[camp_id].weapon,90,389,20,GOLD,620,1)
	btn("Начать",752,355,315,51,start.bind(camp_id),true,MINT,19)
func estimate(h):
	return h.power*(1.+h.inc)*(1.+h.speed)*(1.+(h.get("crit_mult",1.75)-1.)*h.crit)*(1.+h.get("double_hit",0.)+2.*h.get("triple_hit",0.))+h.armor*.3+h.maximum*.025
func find_upgrade():
	var h=s.heroes[selected]
	var owner_panel=windows[tab]
	var best=estimate(h)
	var found=-1
	task_busy=true
	var n=0
	for uid in listing.duplicate():
		n+=1
		if n%256==0:
			task_label="Сравнение   %d / %d"%[n,listing.size()]
			await get_tree().process_frame
		var v=s.items.get(uid)
		if not v or not model.allowed(selected,v) or model.worn(uid): continue
		var copy=h.duplicate(true)
		if v.staff: copy.eq.erase(1)
		if v.slot==1 and 0 in copy.eq and s.items[copy.eq[0]].staff: copy.eq.erase(0)
		copy.eq[v.slot]=uid
		model.refresh(copy)
		var rating=estimate(copy)
		if rating>best:
			best=rating
			found=uid
	task_busy=false
	owner_panel.choice=found
	chosen=found
	if found>=0: page=int(listing.find(found)/8)
	owner_panel.view.tooltip_text="Оценка по характеристикам без уникальных эффектов. Не замер DPS."

func open_filter(i):
	windows[tab].dropdown=i
	dragging=-1
func apply_filter(i,n):
	if i==2: rare_mask=0 if n<0 else 1<<n
	filters[i]=n
	open_filter(-1)
	cancel_plan()
	page=0
	cache_key=[]
func draw_filter(c):
	var i=c.dropdown
	var opts=["Все"]
	if i in [2,4]:
		draw_range_filter(i)
		return
	if i==0:
		opts.append("Общие")
		for hero in d.heroes: opts.append(hero.job)
	elif i==1: opts.append_array(d.slots)
	elif i==2: opts.append_array(d.rare)
	elif i==3: opts.append_array(model.AFFIX)
	else:
		for j in 20: opts.append("От "+str(5+j*5))
	buttons=[[Rect2(0,0,430,650),open_filter.bind(-1)]]
	var cols=2 if i==4 else 1
	var x=mini(118+i*53,415-cols*146)
	var rows=ceili(opts.size()/float(cols))
	panel(x-4,328,cols*146+8,rows*27+8,true)
	for j in opts.size():
		var val=j*5 if i==4 else j-2 if i==0 else j-1
		btn(opts[j],x+int(j/rows)*146,332+j%rows*27,145,26,apply_filter.bind(i,val),filters[i]==val,RARE[val] if i==2 and val>=0 else PALE,13)

var comparison_uid=-1
var comparison_detail=false
var comparison_offset=0
var comparison_key=[]
var comparison_limit=0
var comparison_choice=[]
const COMPARE_VISIBLE=11

func confirm_removal(hero,uid):
	if selected==hero and uid in s.heroes[hero].eq.values():
		quick_equip(uid)

func scroll_comparison(amount):
	comparison_offset=clampi(comparison_offset+amount,0,comparison_limit)
	windows["Сравнение"].view.queue_redraw()

func compare_page(detail):
	comparison_detail=detail

func compare_slot(hero,uid,slot_index):
	if selected!=hero or comparison_uid!=uid: return
	if swap_uid==uid: target_slot=slot_index
	comparison_choice=[hero,uid,slot_index]
	comparison_offset=0

func preview_build(h,v):
	var copy=h.duplicate(true)
	var where=target_slot if v.uid==swap_uid else -1
	if swap_uid<0 and tab=="Сравнение" and comparison_choice and comparison_choice[0]==h.id and comparison_choice[1]==v.uid:
		where=comparison_choice[2]
	if v.uid not in h.eq.values(): model.assign_item(copy,v,where)
	return copy

func unique_text(id):
	return ["Каждый 7-й удар сокращает откат на 0,67 с",
		"Круговой удар поражает ещё две цели",
		"Лечение на 3% нанесённого урона",
		"Избыток лечения даёт щит до 10% здоровья",
		"Блок даёт союзнику щит на 6% здоровья",
		"Можно поддерживать ещё один тотем"][id]

func support_values(h):
	var rows=[]
	for j in h.slots:
		var key=h.id*12+j
		var a=d.abilities[key]
		var power=h.power*model.skill_power(h,j)
		match key:
			37,41,47,54,63: rows.append([a.name,power])
			38: rows.append(["Жизнь • за 6 импульсов",power])
			32: rows.append(["Второе дыхание • 4 тика",h.maximum*.18*(1.+model.option(h,j,'life'))*(1.+h.mods[10])])
			27: rows.append(["Предел кражи жизни",h.maximum*.08*(1.+h.mods[10])])
	if h.get("spec",-1)==9: rows.append(["Каждый третий удар",h.power*.65])
	if h.id==5: rows.append(["Лимит тотемов",model.totem_cap(h)])
	return rows

func party_gold(h):
	var bonus=0.
	for id in s.party:
		bonus=maxf(bonus,h.gold if id==h.id else s.heroes[id].gold)
	return bonus

func detail_view(h,copy):
	var gaining=copy.unique and not h.unique
	var losing=h.unique and not copy.unique
	var tone=MINT if gaining else RED if losing else GOLD if h.unique else DIM
	box(10,137,364,48,CARD)
	label("Уникальное свойство   •   "+("добавится" if gaining else "исчезнет" if losing else "сохранится" if h.unique else "нет"),17,154,13,tone,350)
	if gaining or losing or h.unique:
		label(unique_text(h.id),17,176,13,PALE,350)
	else: label("Обычная замена экипировки",17,176,13,DIM,350)
	var rows=support_values(h)
	var next_rows=support_values(copy)
	for i in 2:
		var stat=["gold","learning"][i]
		var title=["Золото группы, %","Личный опыт, %"][i]
		rows.append([title,(party_gold(h) if i==0 else h[stat])*100.])
		next_rows.append([title,(party_gold(copy) if i==0 else copy[stat])*100.])
	label("На одну цель",14,204,13,GOLD)
	label("Сейчас",211,204,13,GOLD,76,2)
	label("Будет",292,204,13,GOLD,76,2)
	for i in rows.size():
		var y=226+20*i
		var a=rows[i][1]
		var b=next_rows[i][1]
		if i%2==0: box(10,y-15,364,19,CARD)
		label(rows[i][0],14,y,12,PALE,198)
		label("%.2f"%a,211,y,12,DIM,76,2)
		label("%.2f"%b,292,y,12,MINT if b>a else RED if b<a else PALE,76,2)
	label("Лечение союзника до бонусов цели и лимита HP.",12,386,12,DIM,360)
	label("Тотем жизни — один импульс без пробуждения." if h.id==5 else "Золото группы — лучший бонус в активном составе.",12,403,12,DIM,360)

func show_comparison(uid):
	comparison_offset=0
	comparison_choice=[]
	if swap_uid!=uid: target_slot=-1
	comparison_uid=uid
	comparison_detail=false
	show_tab("Сравнение")
func predict(h):
	var mods=h.mods if h.has('mods') else model.bonuses(h.duplicate(true))
	var speed=h.speed+(.08 if h.id==2 and 2 in h.slots else 0.)
	var rate=min(5.,(1.+speed)/d.heroes[h.id].stats[3])
	var damage=h.power*(1.+h.inc+mods[5]+(.1 if h.id==1 and 10 in h.slots else 0.))*(1.+(h.get("crit_mult",1.75)-1.)*h.crit)*(1.+h.get("double_hit",0.)+2.*h.get("triple_hit",0.))*rate
	var defense=h.armor*(1.15 if h.id==4 and 7 in h.slots else 1.)
	var armor=min(.75,defense/(defense+80*model.scale_at(s.zone*2+1)))
	var heal=0.
	var spell=""
	for j in h.slots:
		var key=h.id*12+j
		if key in [37,38,41,47,54,63]:
			var a=d.abilities[key]
			heal=h.power*model.skill_power(h,j)
			spell=a.name
			break
	return [h.power,rate,damage,100.*h.crit,h.maximum,100.*armor,h.block*100.,heal,spell]
func comparison(h):
	var v=s.items.get(comparison_uid)
	if not v:
		label("Выберите вещь в окне склада",15,91)
		return
	icon(loot_icon(v),42,79,56)
	label(v.name+"   +"+str(v.plus)+"   •   "+d.rare[v.q],82,69,17,RARE[v.q],285)
	label(d.heroes[selected].name+"   •   Ур. "+str(h.lvl)+"   /   "+("Двуручное" if v.staff else d.slots[v.slot])+" • ур. "+str(v.lvl),82,93,14,GOLD,284)
	if not model.allowed(selected,v):
		label("Требуется "+(d.heroes[v.owner].job if v.owner>=0 else "")+"   ур. "+str(v.lvl),15,142,15,RED)
		return
	if model.worn(v.uid) and v.uid not in h.eq.values():
		label("Предмет надет другим героем",15,142,15,RED)
		return
	var copy=preview_build(h,v)
	var removed=[]
	for i in h.eq:
		if h.eq[i]!=copy.eq.get(i,-1): removed.append(s.items[h.eq[i]].name+" +"+str(s.items[h.eq[i]].plus))
	var options=model.destinations(v)
	var pick=options.size()==2 and v.uid not in h.eq.values()
	label("Снимается   "+(", ".join(removed) if removed else "—"),15,125,14,DIM,220 if pick else 350)
	if pick:
		for i in 2:
			var title=("Кольцо " if options[i]>=7 else "Рука ")+str(i+1)
			btn(title,239+68*i,105,66,27,compare_slot.bind(h.id,v.uid,options[i]),copy.eq.get(options[i])==v.uid,GOLD,12)
	btn("Характеристики",10,413,178,31,compare_page.bind(false),not comparison_detail,PALE,13)
	btn("Эффекты и лечение",195,413,178,31,compare_page.bind(true),comparison_detail,GOLD,13)
	if comparison_detail:
		detail_view(h,copy)
		return
	var context=[selected,v.uid,target_slot,h.eq.duplicate()]
	if context!=comparison_key:
		comparison_key=context
		comparison_offset=0
	var rows=comparison_rows(h,copy)
	comparison_limit=maxi(0,rows.size()-COMPARE_VISIBLE)
	comparison_offset=mini(comparison_offset,comparison_limit)
	for i in 3: label(["Сейчас","Будет","Разница"][i],155+i*72,149,13,GOLD,70,2)
	for i in range(comparison_offset,mini(comparison_offset+COMPARE_VISIBLE,rows.size())):
		var y=169+(i-comparison_offset)*19
		var row=rows[i]
		if row.size()==1:
			box(10,y-14,364,18,CARD)
			label(row[0],14,y,12,GOLD,350)
			continue
		var delta=snappedf(row[2]-row[1],.01)
		var gain=delta*row[3]
		var tone=MINT if gain>0 else RED if gain<0 else DIM
		label(row[0],14,y,12,PALE,140)
		label(("%.2f"%row[1]).replace(".",","),155,y,12,DIM,70,2)
		label(("%.2f"%row[2]).replace(".",","),227,y,12,PALE,70,2)
		label(("%+.2f"%delta).replace(".",",") if delta else "—",299,y,12,tone,70,2)
	if comparison_limit:
		btn("Выше",10,376,84,29,scroll_comparison.bind(-COMPARE_VISIBLE),false,PALE,13)
		label("%d–%d из %d"%[comparison_offset+1,comparison_offset+COMPARE_VISIBLE,rows.size()],96,396,13,DIM,191,1)
		btn("Ниже",290,376,84,29,scroll_comparison.bind(COMPARE_VISIBLE),false,PALE,13)

func changed_stats(h,other):
	var stats={}
	for slot in h.eq:
		if h.eq[slot]==other.eq.get(slot): continue
		var v=s.items[h.eq[slot]]
		if v.slot>=2 or (v.slot==1 and h.id==4):
			var key="База брони" if v.slot<7 else "База украшения"
			stats[key]=stats.get(key,0.)+model.item_base(v)
		for aff in v.aff:
			stats[aff[0]]=stats.get(aff[0],0.)+aff[2]
	if h.eq.get(0)!=other.eq.get(0) or (h.id!=4 and h.eq.get(1)!=other.eq.get(1)):
		var weapons=[]
		for slot in [0,1]:
			if slot in h.eq and (slot==0 or h.id!=4): weapons.append(model.item_base(s.items[h.eq[slot]]))
		if weapons: stats["База оружия"]=weapons.reduce(func(total,n):return total+n,0.)/weapons.size()
	return stats

func comparison_rows(h,copy):
	var rows=[]
	var old=changed_stats(h,copy)
	var next=changed_stats(copy,h)
	var keys=old.duplicate()
	keys.merge(next)
	var caps={9:"cdr",10:"double_hit",11:"triple_hit",21:"block"}
	if keys: rows.append(["Вещи с заточкой • до ограничений"])
	for id in keys:
		var name=str(id) if id is String else model.AFFIX[id]
		var mult=100. if id in [3,4,5,6,7,9,10,11,21] else 1.
		var a=old.get(id,0.)*mult
		var b=next.get(id,0.)*mult
		var limited=id in caps and not is_equal_approx(b-a,(copy[caps[id]]-h[caps[id]])*100.)
		rows.append([name+(", %" if mult>1 else ""),a,b,0 if limited else 1])
		if limited:
			rows.append(["С учётом предела, %",h[caps[id]]*100.,copy[caps[id]]*100.,1])
	rows.append(["Итог героя • с учётом ограничений"])
	var before=hero_values(h)
	var after=hero_values(copy)
	for i in before.size():
		var a=before[i][1]
		var b=after[i][1]
		if is_equal_approx(a,b) and i not in [0,1,2,8,12]: continue
		rows.append([before[i][0],a,b,0 if i==13 else 1])
	if not is_equal_approx(h.raw_cd,copy.raw_cd):
		rows.append(["Перезарядка умений, секунды"])
		for j in h.slots:
			var a=model.skill_delay(h,j)
			if a<=0: continue
			var b=model.skill_delay(copy,j)
			rows.append([d.abilities[h.id*12+j].name,maxi(5,roundi(a*10))*.1,maxi(5,roundi(b*10))*.1,-1])
	return rows

func rarity_label():
	var names=[]
	for i in 5:
		if rare_mask & (1<<i): names.append(d.rare[i].left(1))
	return "+".join(names)
func flip_rarity(i):
	rare_mask=0 if i<0 else rare_mask^(1<<i)
	clear_marks()
	cache_key=[]
	page=0
func level_bound(top_side,value):
	if top_side: max_level=clampi(value,maxi(1,filters[4]),100)
	else: filters[4]=clampi(value,0,max_level)
	clear_marks()
	cache_key=[]
	page=0
func draw_range_filter(i):
	buttons=[[Rect2(0,0,430,650),open_filter.bind(-1)]]
	panel(133,328,288,233,true)
	if i==2:
		for j in 5:
			btn(d.rare[j],142,337+j*35,270,32,flip_rarity.bind(j),bool(rare_mask & (1<<j)),RARE[j],14)
		btn("Все",142,519,130,32,flip_rarity.bind(-1),rare_mask==0)
	else:
		label("Уровень предмета",148,357,16,GOLD)
		for j in 2:
			var value=max_level if j else filters[4]
			var y=373+j*63
			label(("До " if j else "От ")+str(value),145,y+24,14)
			for k in 4:
				var step=[-5,-1,1,5][k]
				btn("%+d"%step,218+k*49,y,46,36,level_bound.bind(j==1,value+step))
		btn("До 20",142,519,130,32,level_bound.bind(true,20))
	btn("Готово",279,519,132,32,open_filter.bind(-1),false,MINT)

var stats_page=0
func set_stats_page(i):
	stats_page=i

func defense_stats():
	var sum_heal=0.
	var excess=0.
	var absorbed=0.
	for i in 5:
		label(["Герой","Снижено","Блок","Щит","Уворот"][i],12 if i==0 else 106+(i-1)*76,124,12,GOLD,92 if i==0 else 73,0 if i==0 else 2)
	for i in s.party.size():
		var id=s.party[i]
		var row=model.support.heroes[id]
		var y=149+i*26
		if i%2==0: box(10,y-18,404,24,CARD)
		label(d.heroes[id].name,13,y,13,COLORS[id],94)
		for j in 4:
			var n=row[["armor","block","barrier","evade"][j]]
			label("%.0f"%n,106+j*76,y,13,MINT if n>0 else DIM,73,2)
			absorbed+=n
		sum_heal+=s.heroes[id].heal-window_start.hero[id][1]
		excess+=row.excess
	label("Предотвращено   %.1f"%absorbed,14,308,15,GOLD,395)
	label("Лечение   %.1f    •    Избыток   %.1f"%[sum_heal,excess],14,333,14,MINT,395)
	label("По получателям за весь замер. Снижение включает",14,360,12,DIM,396)
	label("броню и эффекты. Блок и щит указаны отдельно.",14,377,12,DIM,396)
	label("В лечение входит только восполненное здоровье.",14,399,12,PALE,395)

func spirit_stats(dt):
	if 5 not in s.party:
		label("Добавьте Акронуса в активную группу.",14,144,14,DIM,395)
		return
	var info=model.support
	label("Тотем",14,123,13,GOLD)
	label("Активность",174,123,13,GOLD,94,2)
	label("Вклад",272,123,13,GOLD,132,2)
	var idx=0
	for j in [0,2,3,4,5,6,7,10]:
		var y=148+idx*24
		if idx%2==0: box(10,y-17,404,23,CARD)
		var time=info.uptime.get(j,0)
		tile(tools,12+idx,24,y-5,21)
		label(d.abilities[60+j].name,41,y,13,PALE if time else DIM,136)
		label("%.1f%%"%(100.*time/dt),181,y,13,MINT if time else DIM,87,2)
		var val=info.totals.get(j,0.)
		var txt="%.0f лечения"%val if j==3 else "%.0f урона"%val if j in [0,4,10] else ["Броня","Скорость","Пробитие","Ослабление"][[2,5,6,7].find(j)]
		label(txt,272,y,13,MINT if val else DIM,132,2)
		idx+=1
	label("Проклятие стихий   %.1f%% времени"%(100.*info.curse/dt),14,347,14,GOLD,395)
	label("В том числе от проклятия   %.1f урона"%info.bonus,14,370,13,PALE,395)
	label("Доля времени за весь замер. Проклятие учитывается",14,390,12,DIM,398)
	label("один раз за такт при любой численности врагов.",14,405,12,DIM,398)

func stats_window():
	if build_signature()!=loadout: reset_metrics()
	var dt=s.tick-window_start.tick
	var old=window_start.counts
	var first=s.heroes[s.party[0]]
	var r=measures.get(s.zone,[0,0,0])
	label(d.zones[s.zone]+"   •   %d мин %02d с"%[dt/600,int(dt/10)%60],14,67,16,GOLD,295)
	btn("Сброс",325,46,85,29,reset_metrics,false,PALE,13)
	for i in 3:
		btn(["Отряд","Защита","Тотемы"][i],12+i*134,77,131,27,set_stats_page.bind(i),stats_page==i,PALE,13)
	if dt<100:
		label("Недостаточно данных. Замер от 10 секунд.",14,144,15,MINT,396)
		label("Новый замер при смене места, состава или сборки",14,172,13,DIM,396)
	elif stats_page==1: defense_stats()
	elif stats_page==2: spirit_stats(dt)
	else:
		var k=36000./dt
		label("За час   %d XP лидера    •    %d золота    •    %.1f вещей"%[r[2]*k,r[1]*k,(s.counts.gear-old.gear)*k],14,123,14,MINT,395)
		label("%.1f убийств/мин   •   Побед %d   •   Поражений %d"%[(s.counts.kills-old.kills)*k/60,s.counts.wins-old.wins,s.counts.deaths-old.deaths],14,145,14,PALE,395)
		var count=s.get("boss_samples",0)-window_start.samples
		if count>0: label("Босс   %.1f с"%[(s.boss_ticks-window_start.boss)*.1/count],285,171,13,GOLD)
		if r[2]>0 and first.lvl<100: label("До уровня ≈ %.1f мин"%[(d.xp[first.lvl]-first.xp)*dt/600./r[2]],14,171,13,DIM)
		label("Герой",14,200,13,GOLD)
		for j in 3: label(["DPS","Леч./с","Защ./с"][j],156+j*84,200,13,GOLD,80,2)
		var totals=[0.,0.,0.]
		for i in s.party.size():
			var h=s.heroes[s.party[i]]
			var v=measure_hero(h)
			var y=222+i*21
			label(d.heroes[h.id].name,14,y,14,COLORS[h.id],142)
			for j in 3:
				totals[j]+=v[j]
				label("%.1f"%v[j],156+j*84,y,14,PALE,80,2)
			if h.id==5: label("Вклад тотемов   %.1f DPS   •   активны %.1f%%"%[v[3]*10./dt,100.*model.support.any/dt],14,374,13,MINT,396)
		box(10,334,404,24,CARD)
		label("Отряд",14,351,14,GOLD)
		for j in 3: label("%.1f"%totals[j],156+j*84,351,14,GOLD,80,2)
	if stats_page==0: label("Всего   %d побед    •    %d поражений"%[s.counts.wins,s.counts.deaths],14,401,13,DIM,396)
	if s.get("last_report",{}): btn("Последний отчёт",14,420,188,40,replay)
	btn("Находки",210,420,198,40,show_tab.bind("Находки"))
