extends "res://skills.gd"

func create(id:int,initial:int=67):
	support={}
	aims.clear()
	pulses.clear()
	s={"gear_revision":4,"xp_revision":2,"save_schema_version":1,"combat":initial,"loot":initial+517,"tick":0,"party":[],"heroes":{},"items":{},"serial":1,"gold":0,"ore":[0,0],"peak":1,"focus":-1,"zone":0,"open":0,"advance":false,"paused":false,"wave":0,"cycle":0,"walk":20,"road":0,"en":[],"lost":[],"started":0,"totems":{},"notice":"","notice_end":0,"report":{},"counts":{"wins":0,"deaths":0,"kills":0,"gear":0,"boss":0,"rarity":[0,0,0,0,0]},"log":""}
	hire(id)

func migrate_xp():
	var rev=s.get("xp_revision",0)
	if rev>=2: return
	for h in s.heroes.values():
		var level=int(h.lvl)
		if level>0 and level<balance.xp_v1.size():
			var old=balance.previous_xp[level] if rev==0 and level<balance.previous_xp.size() else balance.xp_v1[level]
			if h.xp>=0 and h.xp<old:
				h.xp=mini(int(d.xp[level])-1,ceili(float(h.xp)*d.xp[level]/old))
		if level==100: advance_mastery(h)
	s.xp_revision=2

func upcoming_tier():
	var tier=0
	if s.wave==5: tier=1
	if s.wave==6: tier=3 if s.zone%5==4 and (s.advance or s.open>s.zone) else 2
	return tier

func encounter():
	var tier=upcoming_tier()
	var level=s.zone*2+1+int(tier==3)
	var chapter=int(s.zone/5)
	var factor=scale_at(level)*(1+.1*chapter)
	s.started=s.tick
	s.en=[]
	var limits=balance.groups[2 if chapter else 1 if s.zone>=2 else 0]
	var count=1 if tier else int(limits[0]+roll("combat")*(limits[1]-limits[0]+1))
	var extra=1+int(roll("combat")*2) if chapter and not tier else 0
	for j in count+extra:
		var enter=s.tick+1+j if j<count else s.tick+15+(j-count)*4
		var kind=chapter*6+(tier+2 if tier else int(roll("combat")*3))
		var hp=round((d.hp if tier<2 else 32)*factor)*[1,3,8,25][tier]
		s.en.append({"id":j,"enter":enter,"spawn":s.tick*10+j,"kind":kind,"lvl":level,"tier":tier,"hp":hp,"maximum":hp,"power":d.enemy_power*factor*[1.,1.4,1.8,2.2][tier],"armor":5*scale_at(level),"next":enter+14+j,"burn":[],"hit":-50,"action":-50,"buff":{},"turn":0})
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
	s.gold+=roundi(round(2*scale_at(e.lvl))*(1.08 if has(2,10) else 1.)*[1,3,8,20][e.tier]*(1+money+master_bonus(0)))
	if roll()<balance.ore[e.tier]: s.ore[int(s.zone/5)]+=1+int(roll()<.5)
	var chance=balance.chance[e.tier]
	if e.tier==0: chance=balance.regular_chance_by_zone.get(str(s.zone),chance)
	if roll()<chance or (s.counts.gear==0 and s.tick>=300): drop(e.lvl,e.tier==3 and s.zone==s.open)
	if e.tier==3:
		if s.zone==s.open and s.advance and s.zone%5==4:
			var chapter=int(s.zone/5)
			var bonus=balance.chapter_bonus[chapter]
			s.gold+=int(bonus.gold)
			s.ore[chapter]+=int(bonus.ore)
		s.counts.boss+=1
		s.boss_ticks=s.get("boss_ticks",0)+s.tick-s.started
		s.boss_samples=s.get("boss_samples",0)+1
		if s.zone<s.open and roll()<balance.repeat: drop(e.lvl)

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
			h.energy=min(h.get("capacity",100.),h.energy+20)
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

func request_rotation(h,order):
	var cap=2+int(h.lvl>=5)+int(h.lvl>=10)+int(h.lvl>=20)+int(h.lvl>=30)
	if order.size()>cap: return false
	var seen={}
	for j in order:
		if typeof(j)!=TYPE_INT or j<0 or j>=12 or j in seen: return false
		if d.abilities[h.id*12+j].level>h.lvl: return false
		seen[j]=true
	h.erase("pending_slots")
	if order==h.slots: return true
	if s.walk>0 or h.id not in s.party:
		h.slots=order.duplicate()
		refresh(h)
	else:
		h.pending_slots=order.duplicate()
	return true

func step():
	if s.walk>0:
		for hero in s.heroes.values():
			if hero.has("pending_slots"):
				hero.slots=hero.pending_slots
				hero.erase("pending_slots")
				refresh(hero)
			if hero.has("pending_options"):
				hero.options=hero.pending_options
				hero.erase("pending_options")
				refresh(hero)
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
				if h.hp<=0:
					h.hp=h.maximum
					h.energy=h.get("capacity",100.)
				else: h.hp=min(h.maximum,h.hp+h.maximum*.003*d.travel)
			encounter()
		return
	var alive=[]
	var waiting=false
	for e in s.en:
		if e.hp<=0: continue
		if e.get("enter",0)>s.tick:
			waiting=true
			continue
		for b in e.burn:
			if b[2]<=s.tick and b[3]>0:
				hit(s.heroes[b[0]],e,b[1],false,0.,true)
				b[2]+=10
				b[3]-=1
		if e.burn and e.burn.any(func(b):return b[3]<=0): e.burn=e.burn.filter(func(b):return b[3]>0)
		if e.hp>0: alive.append(e)
	if s.totems and 5 in s.party:
		for j in s.totems:
			if aura(j):
				s.aura_ticks=s.get("aura_ticks",0)+1
				break
	totems(alive)
	if s.totems: alive=alive.filter(func(e):return e.hp>0)
	for id in s.party:
		var h=s.heroes[id]
		if h.hp<=0: continue
		h.energy=min(h.get("capacity",100.),h.energy+.8*(1.+h.mods[9] if "mods" in h else 1.))
		if not active(h,'barrier'): h.shield=0
		if "second_wind" in h and h.second_wind[0]<=s.tick and h.second_wind[1]>0:
			heal(h,h,h.second_wind[2])
			h.second_wind[0]+=10
			h.second_wind[1]-=1
		if 'hot' in h and h.hot[0]<=s.tick and h.hot[1]>0:
			heal(s.heroes[h.hot[3]],h,h.hot[2])
			h.hot[0]+=10
			h.hot[1]-=1
		if alive.is_empty(): break
		if h.busy<=s.tick:
			for j in h.slots:
				if use(h,j,alive):
					for i in range(alive.size()-1,-1,-1):
						if alive[i].hp<=0: alive.remove_at(i)
					break
		if not alive: break
		if h.next<=s.tick and alive[0].hp>0: strike(h,alive[0])
		if alive[0].hp<=0: alive.pop_front()
	if not alive:
		if waiting: return
		finish(true)
		return
	for e in alive:
		if e.next<=s.tick: enemy(e)
	for id in s.party:
		if s.heroes[id].hp>0:
			if s.tick-s.started>=1800: finish(false)
			return
	finish(false)

func run(ticks:int):
	if s.paused: return
	while ticks>0:
		var walking=s.walk>0
		step()
		ticks-=1
		if support: sample_support()
		# The first travel tick applies pending builds, the last starts combat.
		if walking and s.walk>1 and not support:
			var skip=mini(ticks,s.walk-1)
			s.walk-=skip
			s.road+=skip
			s.tick+=skip
			ticks-=skip
