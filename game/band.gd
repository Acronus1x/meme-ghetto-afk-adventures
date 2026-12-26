extends Node2D
var model=preload("res://combat.gd").new()
var s:Dictionary
var d=model.d
var font=preload("res://RussoOne.ttf")
var sprites=[preload("res://trail.png"),preload("res://grove.png"),preload("res://forest.png"),preload("res://sigils.png"),preload("res://cat.png"),preload("res://wild.png"),preload("res://shaman.png"),preload("res://motion0.png"),preload("res://motion1.png"),preload("res://motion2.png"),preload("res://rest0.png"),preload("res://rest1.png"),preload("res://pose0.png"),preload("res://pose1.png"),preload("res://gear1.png"),preload("res://gear2.png"),preload("res://gear3.png"),preload("res://gear4.png"),preload("res://gear5.png"),preload("res://fall0.png"),preload("res://fall1.png"),preload("res://hero0.png"),preload("res://hero1.png"),preload("res://hero2.png"),preload("res://hero3.png"),preload("res://hero4.png"),preload("res://hero5.png")]
var sky=preload("res://valley.png")
var cuts=JSON.parse_string(FileAccess.get_file_as_string('res://regions.json'))
var buttons=[]
var surface:CanvasItem=self
var alpha_tick=0.
var zoom=1.
var compact=false
var effects=0
var numbers=true
var chime=true
var bell:AudioStreamPlayer
func make_bell():
	bell=AudioStreamPlayer.new()
	add_child(bell)
	var note=AudioStreamWAV.new()
	var bytes=PackedByteArray()
	bytes.resize(30870)
	for i in 15435:
		var t=i/22050.
		var amp=0.
		for j in 3:
			var u=t-j*.072
			if u>0: amp+=sin(TAU*[659.25,987.77,1318.51][j]*u)*exp(-9*u)*min(1.,u*350.)
		bytes.encode_s16(i*2,int(3900*amp))
	note.format=AudioStreamWAV.FORMAT_16_BITS
	note.mix_rate=22050
	note.data=bytes
	bell.stream=note
var particles=true
var hints=""
var feed=[]
var drops=[]
var fading=[]
var toolbar=["Склад","Умения","Таланты","Группа","Карта","Кузница","Настройки","Статистика"]
var tools=preload("res://tools_alpha.png")
var atlas=preload("res://atlas.png")
func tile(im,i,x,y,z):
	var sz=im.get_size()/Vector2(6,4)
	surface.draw_texture_rect_region(im,Rect2(x-z/2,y-z/2,z,z),Rect2(Vector2(i%6,int(i/6))*sz+Vector2.ONE*3,sz-Vector2.ONE*6))
func pointer():
	return surface.get_local_mouse_position()

var ui_time=0.
var band=245
var width=1280
var height=245
var tab=""
var selected=0
var page=0
var hovered=""
var chosen=-1
var muted=true
var top=false
var frozen=false
var error=""
var menu=["Группа","Склад","Умения","Таланты","Карта","Таверна","Кузница","Статистика","Настройки"]
const INK=Color("101721")
const CARD=Color("222a35")
const EDGE=Color("73624e")
const PALE=Color("fff2ce")
const GOLD=Color("ffcc67")
const MINT=Color("63edc0")
const DIM=Color("a9b8d5")
const RED=Color("ff7c74")
const RARE=[DIM,Color("65d9ff"),Color("dd94ff"),GOLD,RED]
const COLORS=[Color("90ee76"),Color("ff985f"),Color("ffd960"),Color("ffeccd"),Color("a3d8ff"),Color("ce90ff")]

func box(x,y,w,h,t):
	surface.draw_rect(Rect2(round(x),round(y),round(w),round(h)),t)

func label(text,x,y,size=15,t=PALE,limit=900,align=0):
	var st=str(text)
	while font.get_string_size(st,HORIZONTAL_ALIGNMENT_LEFT,-1,size).x>limit and size>10: size-=1
	surface.draw_string(font,Vector2(round(x),round(y)),st,align,limit,size,t)

func panel(x,y,w,h,on=false):
	box(x,y,w,h,GOLD if on else EDGE)
	box(x+1,y+1,w-2,h-2,Color("47372c") if on else CARD)
	box(x+3,y+3,w-6,1,Color("ffffff0b"))

func btn(text,x,y,w,h,fn,on=false,col=PALE,sz=15):
	var r=Rect2(x,y,w,h)
	panel(x,y,w,h,on)
	if r.has_point(pointer()): box(x+2,y+2,w-4,h-4,Color("96ccff1c"))
	label(text,x+5,y+h/2+sz*.34,sz,col,w-10,1)
	buttons.append([r,fn])

func bar(x,y,w,h,v,t):
	box(x-1,y-1,w+2,h+2,INK)
	box(x,y,w,h,Color("29334c"))
	if v>0: box(x,y,w*clampf(v,0,1),h,t)

const SHAMAN_ART=preload("res://acronus.png")
const SHAMAN_BOXES=[
	[56,18,214,267],[367,8,232,286],[676,10,234,284],[995,13,229,281],
	[12,333,286,254],[330,333,287,254],[642,333,287,254],[958,333,284,254],
	[3,665,256,251],[318,664,317,252],[640,625,274,291],[956,610,273,306],
	[10,944,267,277],[326,978,244,243],[606,1009,277,212],[923,1081,338,140]]
func sprite(sheet,idx,x,y,z,shade=Color.WHITE):
	if sheet==0 and idx>=30:
		sheet=6
		idx=int(ui_time*7)%6
	if sheet in [6,26]:
		var frame=[0,1,2,3,2,1][idx%6] if idx<24 else 12
		if sheet==26:
			frame=[[4,4,5,5,6,6,6,7,7,4],[0,8,8,9,9,9,9,8,8,0],[0,8,10,10,11,11,11,10,8,0],[12,12,13,13,14,14,15,15,15,15]][int(idx/10)][idx%10]
		var b=SHAMAN_BOXES[frame]
		# Ignore transparent margins for alignment while preserving the glow.
		var ref_height=[267.,271.,267.,261.][frame] if frame<4 else 286.
		if frame<4: y+=9.*z/ref_height
		var dim=(Vector2(b[2],b[3])*z/ref_height).round()
		var dst=Rect2(round(x-dim.x*.5),round(y-dim.y),dim.x,dim.y)
		surface.draw_texture_rect_region(SHAMAN_ART,dst,Rect2(b[0],b[1],b[2],b[3]),shade)
		return dst
	var im=sprites[sheet]
	var cut=cuts[sheet][idx]
	var r=Rect2(cut[0],cut[1],cut[2],cut[3])
	var k=z/max(cut[2],cut[3])
	if sheet in [7,8,13]:
		k=z/(im.get_width()/6.*.94)
	if sheet in [0,10]: k=float(z)/cut[3]
	if sheet==12: k=float(z)/cuts[12][idx-idx%6][3]
	if sheet>=21: k=z/(im.get_width()/10.*.92)
	# Fixed standing reference per motion atlas keeps attack arcs and falls intact.
	if sheet>=21 and sheet<=25: k=float(z)/[156,152,138,153,154][sheet-21]
	var wh=(r.size*k).round()
	var rect=Rect2(round(x-wh.x/2),round(y-wh.y),wh.x,wh.y)
	surface.draw_texture_rect_region(im,rect,r,shade,false,true)
	return rect

const RELICS=preload("res://relics.png")
const GearVariants=preload("res://gear_variants.gd")
var gear_textures={}
func icon(idx,x,y,z=34):
	if idx in GearVariants.IDS:
		if not gear_textures.has(idx): gear_textures[idx]=GearVariants.texture(idx)
		surface.draw_texture_rect(gear_textures[idx],Rect2(x-z*.5,y-z*.5,z,z),false)
	elif idx>=600 and idx<640:
		var i=idx-600
		surface.draw_texture_rect_region(RELICS,Rect2(x-z*.5,y-z*.5,z,z),Rect2(i%8*68+2,int(i/8)*68+2,64,64))
	elif idx>=100:
		sprite(14+int(idx/100)-1,idx%100,x,y+z*.5,z)
	else: sprite(3,idx,x,y+z/2,z)

func scenery(y,floor_y):
	var offset=(s.road+(alpha_tick if s.walk>0 else 0.))*4.
	var tint=Color("b1bcf2") if s.zone>=5 else Color.WHITE
	var span=max(640,int(band*4))
	var left=-fmod(offset*.12,span)
	for j in range(0,2+int(width/span)):
		var pos=left+span*j
		draw_texture_rect(sky,Rect2(pos,y,span,floor_y-y+6),false,tint,false)
	for depth in 2:
		var step=185 if depth==0 else 96
		for i in range(-1,int(width/step)+3):
			var dist=offset*(.37+depth*.45)
			var x=step*i-fmod(dist,step)
			var index=i+floori(dist/step)
			var n=abs(int(sin(index*177.43+depth*121)*9999))
			var tall=52+n%42 if depth==0 else 15+n%24
			if depth==0 and n%4<2 and s.zone<5: continue
			var types=([0,1,2,3,1,0,8,2,1] if s.zone<5 else [9,12,13,14,15,12,13,8,11]) if depth==0 else ([4,5,6,7] if s.zone<5 else [5,6,10,11])
			sprite(5,types[n%types.size()],x,floor_y,tall,Color("d4e4cb") if depth==0 else tint)
	box(0,floor_y,width,30,Color("93563c"))
	box(0,floor_y-5,width,7,Color("31563b"))
	box(0,floor_y-6,width,4,Color("acca53"))
	for i in range(0,int(width/12)+3):
		var x=i*12-fmod(offset,12)
		var m=(i+int(offset/12))*617
		box(x,floor_y+4+m%8,5+m%9,3,Color("c78651"))
		box(x,floor_y-7-m%5,3,5+m%5,Color("6d9f37"))
		if m%7==0: box(x-1,floor_y-12,5,4,GOLD)

const STRIDE=preload("res://mob_stride.png")
const BOSSES=preload("res://boss_moves.png")
const WALK_ROW={0:0,1:1,2:2,6:3,7:4,8:5}
const ELITE_ROW={3:0,4:1,9:3,10:4}
var enemy_frames=JSON.parse_string(FileAccess.get_file_as_string("res://enemy_frames.json"))

func enemy_frame(boss,index,x,feet,z,tint):
	var b=enemy_frames[int(boss)][index]
	var unit=(205. if index<12 else 215.) if boss else [153.,160.,157.,160.,165.,162.][int(index/8)]
	var scale_px=z/unit
	var wh=(Vector2(b[2],b[3])*scale_px).round()
	var corner=Vector2(x-wh.x*.5,feet-wh.y).round()
	surface.draw_texture_rect_region(BOSSES if boss else STRIDE,Rect2(corner,wh),Rect2(b[0],b[1],b[2],b[3]),tint,false,true)

const ELITE_WALK=preload("res://elite_walk.png")
const FOE_ATTACK=preload("res://foe_attack.png")
var foe_frames=JSON.parse_string(FileAccess.get_file_as_string("res://foe_frames.json"))

func extra_pose(walk,index,x,feet,z,tint):
	var b=foe_frames[0 if walk else 1][index]
	var r=Rect2(b[0],b[1],b[2],b[3])
	var wh=(r.size*z/maxf(b[2],b[3])).round()
	surface.draw_texture_rect_region(ELITE_WALK if walk else FOE_ATTACK,Rect2(Vector2(x-wh.x*.5,feet-wh.y).round(),wh),r,tint,false,true)

func elite_entry(kind,age,center,width_px,ground,size):
	var progress=clampf((age+6.)/6.,0.,1.)
	var x=lerpf(width_px+size*.5,center+size*.63,1.-pow(1.-progress,1.55))
	var row=[3,4,9,10].find(kind)
	var frame=clampi(int(progress*8.),0,7)
	var lift=[.04,.14,.035,.02][row]*size*absf(sin(progress*PI*(1. if row==1 else 2.)))
	draw_ellipse41(x,ground+5,size)
	extra_pose(true,row*8+frame,x,ground+6-lift,size,Color.WHITE)
	return x

func enemy_pose(e,tick,age,x,feet,z):
	var since=tick-e.action
	var until=e.next-tick
	var hit_time=tick-e.hit
	var tint=Color(1.35,1.12,1.12) if hit_time>=0 and hit_time<.9 else Color.WHITE
	var breath=sin(tick*.43+e.id)*z*.022
	if e.kind in [5,11]:
		var f=0
		if since>=0 and since<4.2:
			f=6+mini(5,int(since/.7))
		elif until>=0 and until<4.2:
			f=clampi(int((4.2-until)/.7),0,5)
		var leap=[0,0,0,0,4,12,17,10,3,0,0,0][f] if e.kind==11 else 0
		var shift=[0,0,0,0,0,0,15,0,15,0,0,0][f] if e.kind==5 else 0
		enemy_frame(true,f+(12 if e.kind==11 else 0),x,feet-(leap-shift)*z/210.-(breath if f==0 else 0.),z,tint)
		return
	if (since>=0 and since<2.4) or (until>=0 and until<=2.4):
		var phase=clampi(int((since if since>=0 and since<2.4 else -until)/.6+4.),0,7)
		if phase==1 or phase==5:
			var index=(e.kind-int(e.kind/6))*2+int(phase==5)
			extra_pose(false,index,x,feet,z,tint)
			return
		var frame=[0,-1,1,2,3,-1,4,5][phase]
		var row=[0,1,2,5,6,7].find(e.kind)
		if row>=0: sprite(9,row*6+frame,x,feet,z,tint)
		else: sprite(11,(2 if e.kind==8 else ELITE_ROW[e.kind])*6+frame,x,feet,z,tint)
	elif e.kind in WALK_ROW:
		var f=clampi(int((age+5.)*1.6),0,7) if age<0 else 0
		var lift=[0.,.04,.10,.18,.1,.045,.02,0.][f]*z
		if age>=0: lift=breath
		var recoil=sin(clampf(hit_time/2.,0.,1.)*PI)*z*.05
		enemy_frame(false,8*WALK_ROW[e.kind]+f,x+recoil,feet-lift,z,tint)
	else:
		sprite(11,ELITE_ROW[e.kind]*6,x,feet-breath,z,tint)

const COMPANION=preload("res://companion.png")
const CAT_BOUNDS=[
	[172,0,390,200],[559,0,787,200],[950,0,1182,200],[1348,0,1576,200],
	[162,230,390,421],[558,230,782,421],[950,230,1182,421],[1345,230,1579,421],
	[170,447,408,643],[544,447,798,643],[930,447,1198,643],[1314,447,1586,643],
	[157,673,410,866],[542,673,796,866],[931,673,1182,866],[1317,673,1563,866]]
func companion(x,feet,size,walking,tick):
	var phase=(s.road+alpha_tick)*1.6 if walking else tick*.72
	var frame=int(phase)%8
	var b=CAT_BOUNDS[frame+(8 if walking else 0)]
	var r=Rect2(b[0],b[1],b[2]-b[0],b[3]-b[1])
	var wh=(r.size*size/220.).round()
	var lift=maxf(0.,sin((phase-.35)*PI/4.))*size*.19 if walking else 0.
	surface.draw_texture_rect_region(COMPANION,Rect2(Vector2(x-wh.x*.5,feet-wh.y-lift).round(),wh),r,Color.WHITE,false,true)

func band_view():
	var y=height-band
	var ground=height-(42 if width<1150 else 24)
	var size=min(width/11.,clamp(band*.42*zoom,44,band*.56))
	scenery(y,ground)
	var tick=s.tick+alpha_tick
	var walking=s.walk>0
	var center=width*.51
	var casts=[]
	var allies={}
	var emitters=[]
	var overlays=[]
	var enemies={}
	var ordered=s.party.duplicate()
	ordered.sort_custom(func(a,b): return s.heroes[a].row<s.heroes[b].row)
	for id in ordered:
		var h=s.heroes[id]
		var i=ordered.find(id)
		var x=center-size*.6-i*size*.83-h.row*4
		var elapsed=tick-h.action
		var feet=ground+6-i%2*4
		var attack=elapsed>=0 and elapsed<4.2
		var hurt=tick-h.get("hurt",-20)
		var anchor=x
		var sheet=21+id
		var pose=0
		if h.hp<=0:
			pose=30+clampi(int(hurt*1.15),0,9)
		elif attack:
			var progress=elapsed/4.2
			pose=(20 if h.last>=0 else 10)+clampi(int(progress*10.),0,9)
			x+=sin(PI*progress)*size*(.07 if id in [3,5] else .15)
		elif hurt>=0 and hurt<2.5:
			sheet=6 if id==5 else 12
			var stage=clampi(int(hurt*2.),0,4)
			pose=(24 if id==5 else id*6)+mini(stage,2)
			if stage>=3:
				sheet=6 if id==5 else 10
				pose=(0 if id==5 else id*6)+(5 if stage==3 else 0)
			feet-=size*.055*maxf(0.,sin(hurt*PI/1.45))
		elif walking:
			pose=int((s.road+alpha_tick)*1.8+i*1.7)%10
		else:
			sheet=6 if id==5 else 10
			pose=(0 if id==5 else id*6)+int((tick+i)*.75)%6
			if id==5 and model.active(h,"awake"): pose=18+int(tick*1.35)%6
		var tint=Color.WHITE if h.hp>0 else Color("aa98ae88")
		if h.hp>0 and hurt>=0 and hurt<2.5:
			x-=sin(PI*hurt/2.5)*size*(.035 if attack else .09)
			if hurt<.65: tint=Color(1.38,1.08,1.08)
		draw_ellipse41(x,ground+6-i%2*4,size)
		sprite(sheet,pose,x,feet,size,tint)
		if id==3: companion(anchor-size*.42,ground+15-i%2*4,size*.43,walking,tick)
		if id==5: spirits(x,feet,size,tick,emitters)
		if particles and h.hp>0:
			var buff_count=0
			for j in h.slots:
				var ability=id*12+j
				if d.abilities[ability].cd==0:
					tile(art_for(ability),ability%24,x-12+buff_count*15,feet+4,14)
					buff_count+=1
		if h.shield>0 and model.active(h,'barrier'): draw_arc(Vector2(x,feet-size*.48),size*.52,0,TAU,32,MINT,2)
		if tick-h.get("healed",-20)<6: label("+",x-10,feet-size,22,MINT)
		allies[id]=Vector2(x,feet-size*.52)
		if particles and h.hp>0 and elapsed>=0 and elapsed<4.2:
			var key=id*12+h.last
			var to=Vector2(center+size*.63,ground-size*.5)
			if h.last<0:
				var basic=model.aims.get(id,[])
				if basic and basic[0]==h.action:
					to.x+=basic[2]*min(size*.82,(width-center-size*1.13)/max(1,basic[3]-1))
			var origin=Vector2(x+size*.22,feet-size*.6)
			var t=elapsed/4.2
			var color=COLORS[id]
			if h.last>=0:
				casts.append([id,key,origin,to,t])
			elif id in [3,5]:
				var p=flight(origin,to,t)
				draw_line(flight(origin,to,max(0,t-.07)),p,color,3)
				draw_circle(p,5,PALE)
			else:
				for k in 2: draw_arc(to,size*(.32+t*.23)+k*5,1.6+t,3.8+t,15,Color(color,1-t*.85),3-k)
	for i in range(fading.size()-1,-1,-1):
		var f=fading[i]
		var t=(ui_time-f[0])/.75
		if t>=1 or f[5]!=s.zone:
			fading.remove_at(i)
			continue
		var dx=center+size*.63+f[2]*min(size*.82,(width-center-size*1.13)/max(1,f[3]-1))-(s.road-f[4])*4+t*8
		var z=size*(1.13 if f[6]==3 else 1. if f[6] else .79)
		var row=[0,1,2,2,1,3][f[1]%6]
		var sheet=19+int(f[1]/6)
		var frame=row*8+mini(7,int(t*10))
		var cut=cuts[sheet][frame]
		var initial=cuts[sheet][row*8]
		var ratio=float(max(cut[2],cut[3]))/max(initial[2],initial[3])
		sprite(sheet,frame,dx,ground+6,z*ratio,Color(1.,1.,1.,1.-smoothstep(.59,1.,t)))
		for k in 6: box(dx+cos(k*9)*t*20,ground-z*(.3+t*.52)+sin(k*5)*8,2,2,Color(GOLD,1.-t))
	if walking and s.walk<=5:
		var tier=model.upcoming_tier()
		if tier in [1,2]:
			elite_entry(int(s.zone/5)*6+tier+2,alpha_tick-s.walk-1.,center,width,ground,size)
	for e in s.get("en",[]):
		var age=tick-e.get("enter",s.started)
		if age<0 and e.kind in ELITE_ROW:
			if age>=-6 and e.hp>0: elite_entry(e.kind,age,center,width,ground,size)
			continue
		if age< -5: continue
		var x=center+size*.63+e.id*min(size*.82,(width-center-size*1.13)/max(1,s.en.size()-1))
		x=lerpf(x,width+size,smoothstep(0.,5.,-age))
		if e.kind in [5,11]:
			var wind=clampf((tick-e.next+4.2)/4.2,0.,1.)
			var back=clampf((tick-e.action)/4.2,0.,1.)
			x-=size*.35*(smoothstep(.52,1.,wind)+1.-smoothstep(.24,1.,back))
		else:
			var distance=minf(absf(tick-e.action),absf(tick-e.next))
			x-=size*.22*(1.-smoothstep(.15,2.4,distance))
		var z=size*(1.13 if e.tier==3 else 1.0 if e.tier else .79)
		enemies[e.id]=Vector2(x,ground-z*.46)
		if e.hp<=0: continue
		draw_ellipse41(x,ground+5,z)
		enemy_pose(e,tick,age,x,ground+6,z)
		if particles and effects!=2 and e.burn:
			var marks=0
			for b in e.burn:
				var fire=b[4]==113
				var bit=2 if fire else 1
				if marks & bit: continue
				marks|=bit
				var phase=clampf(1.-(b[2]-tick)*.1,0.,1.)
				var px=round(x+z*(.27 if fire else -.27)+sin(phase*TAU)*2.)
				var py=round(ground-z*(.35+.43*phase))
				var glow=Color("ff803b" if fire else "85ef49",1.-smoothstep(.72,1.,phase))
				box(px-2,py-2,5,5,Color("221a30",glow.a))
				box(px-1,py-1,3,3,glow)
				box(px,py-2 if fire else py-1,1,2,Color("fffcc3",glow.a))
				if marks==3: break
		overlays.append([e,x,z,age])
	for emitter in emitters:
		var pulse=emitter[3]
		var phase=emitter[4]
		var source=emitter[1]
		var tint=emitter[2]
		var healing=pulse[1]>=0
		for victim in ([pulse[1]] if healing else pulse[2]):
			var dest=allies.get(victim) if healing else enemies.get(victim)
			if not healing and dest==null:
				dest=Vector2(center+size*.63+victim*min(size*.82,(width-center-size*1.13)/max(1,pulse[3]-1)),ground-size*.42)
			if dest==null: continue
			var fade=1.-smoothstep(.0,.68,phase)
			if fade>0:
				var start=source.lerp(dest,phase*.85)
				if emitter[0]==10:
					bolt(start,dest,phase,Color(tint,fade))
					source=dest
				else:
					if emitter[0]==4:
						start=start.lerp(dest,.48)
						var shard=(dest-start).normalized()
						var wing=shard.orthogonal()*3.
						var head=dest-shard*(5.+phase*14.)
						draw_colored_polygon(PackedVector2Array([head,head-shard*6.+wing,head-shard*14.,head-shard*6.-wing]),Color(PALE,fade))
					draw_line(start,dest,Color(tint,fade*.32),4)
					draw_line(start,dest,Color(tint,fade),1)
			contact(dest,size,phase,tint,healing)
	var counts={}
	var flashed={}
	for cast in casts:
		var event=model.aims.get(cast[0],[])
		if event and event[0]==s.heroes[cast[0]].action and event[1]<0 and fx[cast[1]][0]!="summon":
			counts[event[2]]=counts.get(event[2],0)+1
	for cast in casts:
		var id=cast[0]
		var key=cast[1]
		var aim=cast[3]
		var crowded=false
		var record=model.aims.get(id,[])
		if record and record[0]==s.heroes[id].action:
			if record[1]>=0: aim=allies.get(record[1],cast[2])
			else:
				var spacing=min(size*.82,(width-center-size*1.13)/max(1,record[3]-1))
				var base=aim
				crowded=counts.get(record[2],0)>1
				aim=enemies.get(record[2],base+Vector2(record[2]*spacing,0))
				if record.size()>4:
					for victim in record[4]:
						if victim in flashed: continue
						flashed[victim]=true
						contact(enemies.get(victim,base+Vector2(victim*spacing,0)),size,cast[4],Color(fx[key][1]))
		if crowded:
			var offset=[Vector2(-.19,-.04),Vector2(-.11,.12),Vector2(0,.14),Vector2(.16,-.16),Vector2(.13,-.24),Vector2(-.06,-.2)]
			aim+=offset[id]*size
		cast_effect(key,cast[2],aim,cast[4],size,crowded)
		if key in [14,41,43,45,47,57,59]:
			for recipient in allies:
				if recipient==id or s.heroes[recipient].hp<=0: continue
				var p=allies[recipient]
				var shade=Color(Color(fx[key][1]),sin(cast[4]*PI))
				spark(p+Vector2(0,-size*(.32+.25*cast[4])),3,shade)
				if key in [45,47,57,59]: draw_arc(p,size*.46,0,TAU,24,shade,1)
	var occupied=[]
	for entry in overlays:
		var e=entry[0]
		var x=entry[1]
		var z=entry[2]
		var age=entry[3]
		var name_y=ground-14 if width<1150 else ground-36
		if e.tier and age>=0: box(x+z*.55-3,name_y-17,min(205,width-x-z*.55),23,Color("141323bf"))
		bar(x-z*.39,ground-z-3,z*.78,3,e.hp/e.maximum,RED)
		if e.tier and age>=0: label(d.foes[e.kind],x+z*.55,name_y,15,PALE,min(205,width-x-z*.55))
		if e.tier==3 and e.turn%3==2 and e.next-tick<10: label("!",x+34,ground-30,30,RED)
		if numbers and tick-e.hit<7:
			var value=str(roundi(e.damage))+(" ·"+str(e.crit) if e.crit>3 else "")
			var spacing=minf(size*.82,(width-center-size*1.13)/maxi(1,s.en.size()-1))
			var stagger=s.en.size()>1 and spacing<80.
			var available=minf(88.,spacing*1.75) if stagger else 88.
			var px=clampf(x-available*.5,1.,width-available-2.)
			var lane=0.
			var rise=(tick-e.hit)*(.65 if stagger else 2.)
			var py=maxf(y+51.+(17. if stagger else 0.),ground-z-9.-rise)
			# Reserve actual text bounds, including enemies that move past each other.
			var extent=minf(available,font.get_string_size(value,HORIZONTAL_ALIGNMENT_LEFT,-1,15).x)+5.
			var bounds=Rect2(Vector2(px+(available-extent)*.5,py-15),Vector2(extent,19))
			for attempt in occupied.size()+1:
				var clash=false
				for other in occupied:
					if bounds.intersects(other):
						clash=true
						break
				if not clash: break
				lane+=19.
				bounds.position.y=py-15-lane if py-lane>=y+52 else py-15+lane-19.*floor((py-y-52)/19.)
			occupied.append(bounds)
			py=bounds.position.y+15
			var tint=[PALE,GOLD,Color.ORANGE,RED][min(3,e.crit)]
			label(value,px+1,py+2,15,Color("141323"),available,1)
			label(value,px,py,15,tint,available,1)
	box(0,y,width,35,Color("111529f7"))
	box(0,y+35,width,2,GOLD)
	var gap=min(144,int(width*.32/s.party.size()))
	for id in s.party:
		var h=s.heroes[id]
		var x=12+gap*s.party.find(id)
		if gap>57: sprite(0,id*6,x+16,y+33,31)
		else: x-=31
		label(str(h.lvl),x+32,y+16,12,PALE,gap-2)
		bar(x+34,y+19,gap-42 if gap>57 else gap-6,5,h.hp/h.maximum,MINT)
		if id==selected: bar(x+34,y+27,gap-42 if gap>57 else gap-6,3,h.xp/d.xp[h.lvl] if h.lvl<100 else 1.,GOLD)
	var mode="Пауза" if s.paused else "Поход" if s.advance else "Фарм"
	var mid=width*.33
	var room=width-146-mid
	if width<620:
		label(d.zones[s.zone],mid,y+15,13,PALE,room,1)
		label(mode+"   "+str(s.wave+1)+" / 7",mid,y+30,12,GOLD,room,1)
	else: label(d.zones[s.zone]+"   /   "+mode+"   "+str(s.wave+1)+" / 7",mid,y+23,14,PALE,width*.34,1)
	if tick<s.notice_end and width>900 and effects==0 and not feed: label(s.notice,width*.69,y+22,13,MINT,width*.18,2)
	icon(23,width-129,y+17,25)
	label(str(s.gold),width-115,y+23,14,GOLD,72,2)
	draw_loot(center,ground,size)
	var count=1
	var side=34 if height>=180 else 29
	var bx=width-9-side
	var by=height-side-6
	bx+=side
	for i in count:
		var j=[0,3,4][i]
		var x=bx-(count-i)*side
		btn("",x,by,side-1,side,show_tab.bind(toolbar[j]),tab==toolbar[j])
		tile(tools,j,x+side/2,by+side/2,side-5)
		if Rect2(x,by,side,side).has_point(pointer()): hints=toolbar[j]
		var n=s.counts.gear-s.get("seen_count",0) if j==0 else 0
		if j==2:
			for h in s.heroes.values(): n+=max(0,h.lvl-1-model.spent(h.tal))
		if n>0:
			box(x+15,by-7,18,14,RED)
			label(str(min(n,99)),x+15,by+4,11,INK,18,1)
	btn(">" if s.paused else "II",bx-(count+1)*side,by,side-1,side,toggle_pause,false,MINT)
	if hints:
		box(width-185,by-31,175,25,INK)
		label(hints,width-185,by-13,14,GOLD,175,1)
		hints=""
func fold():
	compact=not compact

func draw_ellipse41(x,y,z):
	box(x-z*.32,y-5,z*.64,6,Color("180e2799"))
	box(x-z*.24,y-7,z*.48,2,Color("180e2777"))

func show_tab(_t):
	pass

func toggle_pause():
	s.paused=not s.paused

func art_for(_key):
	return tools
func spirits(x,y,z,t,emitters):
	for j in s.totems:
		if not model.aura(j): continue
		var k=[0,2,3,4,5,6,7,10].find(j)
		if k<0: continue
		var a=s.totems.keys().find(j)
		var xx=max(15.,x-z*.4)+a*max(22.,z*.41)
		var yy=max(53,y-z*1.28+sin(t*.6+a)*3)
		var c=[RED,GOLD,MINT,Color.SKY_BLUE,Color.ORANGE,Color.VIOLET,Color.ORCHID,Color.CYAN][k]
		if particles:
			draw_circle(Vector2(xx,yy),z*.21,Color(c,.18))
			draw_arc(Vector2(xx,yy),z*.18,t*.5,t*.5+4,18,c,1.5)
			var r=fmod(t*.1+a*.25,1.)
			draw_arc(Vector2(x,y-4),z*(.28+r*.5),0,TAU,40,Color(c,.6*(1-r)),2)
		var sz=max(21.,z*.38)
		box(xx-sz*.5,yy+sz*.45,sz,2,c)
		var beat=t-model.pulses[j][0] if j in model.pulses else 10.
		if particles and beat>=0 and beat<4.2:
			var charge=sin(PI*beat/4.2)
			sz+=roundf(charge*4.)
			yy-=roundf(charge*3.)
			draw_arc(Vector2(xx,yy),sz*(.42+.4*beat/4.2),0,TAU,24,Color(c,1.-beat/4.2),1.)
		tile(tools,12+k,xx,yy,sz)
		if particles and j in model.pulses:
			var pulse=model.pulses[j]
			var age=t-pulse[0]
			if age>=0 and age<4.2:
				emitters.append([j,Vector2(xx,yy),c,pulse,age/4.2])

func contact(p,z,t,c,healing=false):
	var a=1.-smoothstep(.15,1.,t)
	var r=z*(.06+.23*sqrt(t))
	for i in 4:
		var dir=Vector2.from_angle(PI*.5*i+(.0 if healing else .78))
		var tip=(p+dir*r).round()
		draw_line(tip,(tip+dir*z*.09).round(),Color(c,a),2)
	if healing:
		draw_line(p-Vector2(4,0),p+Vector2(4,0),Color(MINT,a),3)
		draw_line(p-Vector2(0,4),p+Vector2(0,4),Color(MINT,a),3)
	else: spark(p,3,Color(PALE,a))

func collect(origin,first,last,ore):
	if origin<s.en.size():
		var victim=s.en[origin]
		fading.append([ui_time,victim.kind,origin,s.en.size(),s.road,s.zone,victim.tier])
	if effects==2: return
	if effects==0:
		emit_drop(origin,23,0,0)
		if ore: emit_drop(origin,21+int(s.zone/5),0,-1)
	for uid in range(first,last):
		if uid not in s.items: continue
		var v=s.items[uid]
		if v.q==0 and effects: continue
		emit_drop(origin,loot_icon(v),v.q,1)
		if chime and v.q>=3: bell.play()
		if v.q>0:
			feed.push_front([ui_time,v.name,v.q,loot_icon(v),d.heroes[v.owner].name if v.owner>=0 else "Общий",v.get("unique",false),uid])
			if feed.size()>3: feed.pop_back()
func loot_icon(v):
	var start=[0,5,10,74,15,76][v.owner] if v.slot==0 else [0,5,10,74,20,79][v.owner] if v.slot==1 else [0,0,35,41,49,54,59,64,64,69][v.slot]
	if v.staff: start=30 if v.owner==5 else 25
	var count={35:6,41:8,74:2,76:3,79:2}.get(start,5)
	if count<5 and "sprite_id" in v:
		var pick_index=int(v.sprite_id)%5
		if pick_index>=count: return 600+8*v.q+{74:0,76:3,79:5}[start]+pick_index-count
		return (1+v.q)*100+start+pick_index
	return (1+v.q)*100+start+int(v.get("sprite_id",v.uid*37+v.lvl))%count
func emit_drop(origin,i,q,lane):
	if drops.size()>=32:
		var low=0
		for k in drops.size():
			if drops[k][3]<drops[low][3]: low=k
		if drops[low][3]>q: return
		drops.remove_at(low)
	drops.append([ui_time,origin,i,q,lane,s.road,s.en.size()])
func draw_loot(center,ground,z):
	for k in range(drops.size()-1,-1,-1):
		var a=drops[k]
		var t=ui_time-a[0]
		if t>.91 or effects==2:
			drops.remove_at(k)
			continue
		var p=min(1.,t/.5)
		var f=max(0.,(t-.5)/.41)
		var x=center+z*.63+a[1]*min(z*.82,(width-center-z*1.13)/max(1,a[6]-1))+a[4]*30*p-(s.road-a[5])*4
		var y=ground-16-z*.58*sin(p*PI)-z*.22*(1-p)
		x=lerp(x,center-z,f*f)
		y=lerp(y,ground-z*.56,f)-sin(f*PI)*20
		var c=RARE[a[3]]
		if a[3]>0:
			draw_circle(Vector2(x,y),18,Color(c,.34))
			if a[3]>=3:
				for j in 9: box(x-j,y-z,j*2+1,z,Color(c,.092))
				for j in 5:
					var v=Vector2(x+sin(t*12+j)*24,y-fmod(t*84+j*15,z))
					box(v.x-4,v.y,9,1,PALE)
					box(v.x,v.y-4,1,9,PALE)
			for j in 6:
				var pos=Vector2(x,y)+Vector2.from_angle(t*5+j*TAU/6)*21
				box(pos.x,pos.y,3,3,c)
		icon(a[2],x,y,(34 if a[4]==1 else 22)*(1-.55*f))
	for i in feed.size():
		var a=feed[i]
		if ui_time-a[0]>3.4 or effects==2: continue
		if width<800:
			if i>0: break
			var w=min(185.,width-164.)
			var bottom=height-34
			box(5,bottom,w,29,Color("141225e5"))
			box(5,bottom,2,29,RARE[a[2]])
			icon(a[3],22,bottom+14,26)
			label(("◆ " if a[5] else "")+a[1],38,bottom+19,13,RARE[a[2]],w-38)
			if a[6] in s.items: buttons.append([Rect2(5,bottom,w,29),open_drop.bind(a[6])])
			continue
		var y=41+i*34
		if y>height-76: break
		box(width-240,y,233,32,Color("111322e4"))
		if a[6] in s.items: buttons.append([Rect2(width-240,y,233,32),open_drop.bind(a[6])])
		icon(a[3],width-222,y+16,29)
		label(("◆ " if a[5] else "")+a[1],width-201,y+14,13,RARE[a[2]],190)
		label(d.rare[a[2]]+"  •  "+a[4],width-201,y+27,11,PALE,185)


func preview_actor(h,x,y,z):
	var frame=int(ui_time*6)%6
	sprite(6 if h.id==5 else 10,frame if h.id==5 else h.id*6+frame,x,y,z)

var fx=JSON.parse_string(FileAccess.get_file_as_string("res://effects.json"))
func spark(p,n,c):
	var a=p.round()
	box(a.x-n,a.y-1,n*2+1,3,c)
	box(a.x-1,a.y-n,3,n*2+1,c)
	box(a.x,a.y,1,1,Color.WHITE)
func flight(a,b,u):
	var p=a.lerp(b,u)
	var lift=minf(maxf(0.,minf(a.y,b.y)-44.),absf(b.x-a.x)*.35)
	p.y-=lift*pow(maxf(0.,sin(PI*u)),.45) if u>0 and u<1 else 0.
	return p
func bolt(a,b,t,c):
	var last=a
	for i in range(1,10):
		var next=flight(a,b,i/9.)
		if i<9: next.y+=sin(i*35.+floor(t*8)*7.)*6.
		draw_line(last.round(),next.round(),Color(c,.35*c.a),5)
		draw_line(last.round(),next.round(),c,2)
		last=next
const SIGNATURES=preload("res://signatures.png")
const SIGNATURE_ROW={2:0,13:1,31:2,46:3,58:4,71:5,4:6,15:7,25:8,42:9,57:10,69:11}
func signature_frame(key,origin,target,t,z,crowded):
	var row=SIGNATURE_ROW[key]
	var frame=clampi(int(t*8.),0,7)
	var p=target
	match key:
		4: p=origin.lerp(target,smoothstep(0.,.85,t))
		25: p.x-=z*.12
		13: p=origin.lerp(target,.52)+Vector2(0,z*.08)
		31: p.y=height-(42 if width<1150 else 24)-z*.22
		46: p.y-=z*.18
		71: p=origin-Vector2(z*.21,z*.12)
	var side=roundf(z*(1.72 if key==13 else 1.17))
	var pos=(p-Vector2.ONE*side*.5).round()
	var fade=(.8 if crowded else 1.)*(1.-smoothstep(.72,1.,t))
	draw_texture_rect_region(SIGNATURES,Rect2(pos,Vector2.ONE*side),Rect2(frame*64,row*64,64,64),Color(1,1,1,fade))

func cast_effect(key,origin,target,t,z,crowded=false):
	if crowded: z*=.82
	if key in SIGNATURE_ROW:
		signature_frame(key,origin,target,t,z,crowded)
		return
	var v=fx[key]
	var col=Color(v[1])
	var c=Color(col,1.-smoothstep(.6,1.,t))
	var count=mini(2,int(v[2])) if crowded else int(v[2])
	var r=z*.44
	var phase=key*2.4
	var u=smoothstep(0.,.75,t)
	match v[0]:
		"slash","poison":
			for j in count:
				var p=clampf(t*1.35-j*.12,0.,1.)
				var a=phase+j*2.+p*2.8
				draw_arc(target,r*(.82+.14*j),a-1.6,a,12,Color(c,c.a*(1.-p)),3)
				var tip=target+Vector2.from_angle(a)*r*(.82+.14*j)
				if p<1: spark(tip,2,c)
			if v[0]=="poison":
				for j in 5: draw_circle((target+Vector2(sin(j*6.9)*r,-r*fmod(t+j*.31,1.))).round(),2,c)
		"fan":
			for j in count:
				var p=flight(origin,target,u)+Vector2(0,(j-(count-1)*.5)*r*.5*u)
				draw_line(p-Vector2(12,0),p,c,3)
				spark(p,2,c)
		"lightning":
			bolt(origin,target,t,c)
			for j in count: bolt(target,target+Vector2.from_angle(j*2.1+t)*r*.8,t,c)
		"beam","sky":
			var start=origin if v[0]=="beam" else Vector2(target.x,36)
			var end=start
			for i in range(1,17):
				var point=flight(start,target,minf(t*3,1.)*i/16.)
				draw_line(end,point,Color(c,c.a*.23),6)
				draw_line(end,point,c,2)
				end=point
			spark(end,4,c)
		"impact","wave":
			for j in count:
				var q=clampf(t*1.4-j*.15,0.,1.)
				if q<=0 or q>=1: continue
				draw_arc(target,maxf(1.,r*q*(1.6 if v[0]=="wave" else 1.)),0,TAU,24,Color(c,1.-q),2)
			for j in 7:
				var p=target+Vector2.from_angle(j*TAU/7+phase)*r*u
				box(p.x,p.y,3,3,c)
		"heal","guard","chant","summon":
			var center=origin if v[0] in ["chant","summon"] else target
			if v[0]=="guard":
				for j in 6:
					var a=Vector2.from_angle(j*TAU/6+t*.4)*r
					var b=a.rotated(TAU/6)
					draw_line(center+a,center+b,c,2)
			else:
				draw_arc(center,r*(.45+t),0,TAU,28,Color(c,.55*c.a),2)
			for j in count:
				var offset=Vector2.from_angle(phase+j*TAU/count+t*2.)*r*.85
				if v[0]=="heal": offset.y=r*(.6-fmod(t+j*.27,1.)*1.6)
				spark(center+offset,3 if v[0]=="heal" else 2,c)

func open_drop(_uid):
	pass
