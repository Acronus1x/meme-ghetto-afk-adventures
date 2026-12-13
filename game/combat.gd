extends "res://skills.gd"

func create(id:int,initial:int=67):
	s={"save_schema_version":1,"combat":initial,"loot":initial+517,"tick":0,"party":[],"heroes":{},"items":{},"serial":1,"gold":0,"ore":[0,0],"peak":1,"focus":-1,"zone":0,"open":0,"advance":false,"paused":false,"wave":0,"cycle":0,"walk":20,"road":0,"en":[],"lost":[],"started":0,"totems":{},"notice":"","notice_end":0,"report":{},"counts":{"wins":0,"deaths":0,"kills":0,"gear":0,"boss":0,"rarity":[0,0,0,0,0]},"log":""}
	hire(id)

func encounter():
	var tier=0
	if s.wave==5: tier=1
	if s.wave==6: tier=3 if s.zone%5==4 and (s.advance or s.open>s.zone) else 2
	var level=s.zone*2+1+int(tier==3)
	var chapter=int(s.zone/5)
	var factor=scale_at(level)*(1+.1*chapter)
	s.started=s.tick
	s.en=[]
	for j in (1 if tier else 1+chapter+int(roll("combat")<.5)):
		var kind=chapter*6+(tier+2 if tier else int(roll("combat")*3))
		var hp=round((d.hp if tier<2 else 32)*factor)*[1,3,8,25][tier]
		s.en.append({"id":j,"kind":kind,"lvl":level,"tier":tier,"hp":hp,"maximum":hp,"power":d.enemy_power*factor*[1.,1.4,1.8,2.2][tier],"armor":5*scale_at(level),"next":s.tick+14+j*3,"burn":[],"hit":-50,"action":-50,"buff":{},"turn":0})
	for id in s.party:
		var h=s.heroes[id]
		h.res_used=false
		if id!=2 or not h.get('unique',false): h.combo=0

signal prize(origin,first,last,ore)
signal measured(zone,gold,xp)
func reward(e):
	var first=s.serial
	var gold_before=s.gold
	var xp_before=s.heroes[s.party[0]].earned
	var start_ore=s.ore[0]+s.ore[1]
	var m=[1,3,8,25][e.tier]
	s.counts.kills+=1
	var n=roundi(20*pow(1.105,e.lvl-1))*m
	var money=0.
	for id in s.party:
		var h=s.heroes[id]
		xp(h,n,m)
		money=max(money,h.gold)
	for id in s.party: s.peak=max(s.peak,s.heroes[id].lvl)
	s.gold+=roundi(round(2*scale_at(e.lvl))*(1.08 if has(2,10) else 1.)*[1,3,8,20][e.tier]*(1+money))
	if roll()<[.12,.45,1.,1.][e.tier]: s.ore[int(s.zone/5)]+=1+int(roll()<.5)
	if roll()<[.03,.15,.60,1.][e.tier]: drop(e.lvl,e.tier==3 and s.zone==s.open)
	if e.tier==3:
		s.counts.boss+=1
		if roll()<.35: drop(e.lvl)

	measured.emit(s.zone,s.gold-gold_before,s.heroes[s.party[0]].earned-xp_before)
	prize.emit(e.id,first,s.serial,s.ore[0]+s.ore[1]-start_ore)
func route(zone,advance):
	if zone<0 or zone>min(s.open,d.zones.size()-1): return
	s.zone=zone
	s.advance=advance
	s.en=[]
	s.wave=0
	s.cycle=0
	s.walk=d.travel
	s.totems.clear()

func finish(won):
	if won:
		s.counts.wins+=1
		if s.wave==6 or (s.wave==5 and not s.advance and s.cycle%3!=2):
			if s.advance:
				s.open=max(s.open,s.zone+1)
				if s.zone+1<d.zones.size(): s.zone+=1
				else: s.advance=false
			s.wave=0
			s.cycle+=1
		else: s.wave+=1
		s.walk=int(d.travel)
		for id in s.party:
			var h=s.heroes[id]
			h.hp=min(h.maximum,h.hp+.06*h.maximum) if h.hp>0 else h.maximum*.3
			h.energy=min(100.,h.energy+20)
	else:
		s.counts.deaths+=1
		s.lost.append(s.tick)
		while s.tick-s.lost[0]>3000: s.lost.pop_front()
		if s.lost.size()>=3:
			s.zone=max(0,s.zone-1)
			s.advance=false
			s.lost=[]
		s.walk=80
		s.wave=0
	s.en=[]
	s.totems.clear()

func target(rear=false):
	var t=null
	for id in s.party:
		var h=s.heroes[id]
		if h.hp<=0: continue
		if active(h,"aggro") and not rear: return h
		if t==null or (h.row>t.row if rear else h.row<t.row): t=h
	return t

func enemy(e):
	var special=e.tier==3 and e.turn%3==2
	var t=target(special and e.kind==11)
	if not t: return
	var n=e.power*(2. if special else 1.)
	suffer(t,e,n,e.kind in [6,11])
	if e.tier==3 and e.turn%4==1: t.buff.weak=s.tick+40
	e.turn+=1
	e.next=s.tick+roundi([20,15,18,19,16,22][e.kind%6]/(1.-(e.slow if active(e,'slow') else 0.)))
	e.action=s.tick

func step():
	if s.walk>0:
		for hero in s.heroes.values():
			if hero.has("planned"):
				hero.tal=hero.planned
				hero.erase("planned")
				refresh(hero)
	s.tick+=1
	if s.walk>0:
		s.walk-=1
		s.road+=1
		if s.walk==0:
			for id in s.party:
				var h=s.heroes[id]
				if target()==null or h.hp<=0:
					h.hp=h.maximum
					h.energy=100.
				else: h.hp=min(h.maximum,h.hp+h.maximum*.003*d.travel)
			encounter()
		return
	var alive=[]
	for e in s.en:
		if e.hp<=0: continue
		for b in e.burn:
			if b[2]<=s.tick and b[3]>0:
				hit(s.heroes[b[0]],e,b[1],false,0.,true)
				b[2]+=10
				b[3]-=1
		if e.hp>0: alive.append(e)
	totems(alive)
	if s.totems: alive=alive.filter(func(e):return e.hp>0)
	for id in s.party:
		var h=s.heroes[id]
		if h.hp<=0: continue
		h.energy=min(100.,h.energy+.8)
		if not active(h,'barrier'): h.shield=0
		if 'hot' in h and h.hot[0]<=s.tick and h.hot[1]>0:
			heal(s.heroes[h.hot[3]],h,h.hot[2])
			h.hot[0]+=10
			h.hot[1]-=1
		if alive.is_empty(): break
		if h.busy<=s.tick:
			for j in h.slots:
				if use(h,j,alive): break
		for e in alive.duplicate():
			if e.hp<=0: alive.erase(e)
		if not alive: break
		if h.next<=s.tick and alive[0].hp>0: strike(h,alive[0])
		if alive[0].hp<=0: alive.pop_front()
	if not alive:
		finish(true)
		return
	for e in alive:
		if e.next<=s.tick: enemy(e)
	if not target() or s.tick-s.started>=1800: finish(false)

func run(ticks:int):
	if s.paused: return
	for i in ticks: step()
