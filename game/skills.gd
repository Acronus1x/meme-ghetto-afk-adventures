extends "res://items.gd"

func active(h,key):
	return h.buff.get(key,0)>s.tick

func has(id,j):
	return id in s.party and s.heroes[id].hp>0 and j in s.heroes[id].slots

func aura(j):
	if j not in s.totems or s.totems[j][0]<=s.tick or not has(5,j): return 0.
	return 1.15 if active(s.heroes[5],"awake") else 1.

func crit(c):
	return floori(c)+int(roll("combat")<c-floor(c))

func hit(h,e,k,magic=false,extra=0.,periodic=false,area=false,basic=false):
	if e.hp<=0: return 0.
	var armor=(4*scale_at(e.lvl) if magic else e.armor)*(1.-.18*int(active(e,"crack") and not magic)-.18*aura(6))
	var tier=0 if periodic else crit(h.crit+extra)
	var add=h.inc+.12*int(active(h,"bless"))+.12*int(has(5,8))+.12*int(not magic and active(h,"cry"))+.25*int(active(h,"fury"))
	if h.id==1 and has(1,10) and (basic or area): add+=.1
	if h.id==2 and has(2,9) and h.combo>=6: add+=.1
	var value=h.power*k*(1+add)*(1+tier*.75)*(1-min(.75,armor/(armor+80*scale_at(h.lvl))))
	if magic and h.id==5 and active(e,"curse"): value*=1.15
	var done=min(value,e.hp)
	e.hp-=done
	e.hit=s.tick
	e.damage=done
	e.crit=tier
	h.dmg+=done
	if h.id==2 and h.get("unique",false): heal(h,h,done*.03)
	if e.hp<=0: reward(e)
	return done

func reward(_e):
	pass

func shield(t,power,ticks):
	t.shield=min(.6*t.maximum,max(t.shield,power))
	t.buff.barrier=s.tick+ticks

func heal(h,t,n):
	var v=min(t.maximum-t.hp,n)
	h.heal+=v
	t.hp+=v
	t.healed=s.tick
	if h.id==3 and h.get("unique",false) and n>v: shield(t,min(.1*t.maximum,(n-v)*.2),50)

func lowest():
	var t=null
	for id in s.party:
		var h=s.heroes[id]
		if h.hp>0 and (t==null or h.hp/h.maximum<t.hp/t.maximum): t=h
	return t

func team_buff(key,duration):
	for id in s.party:
		var h=s.heroes[id]
		if h.hp>0: h.buff[key]=s.tick+duration

func totems(alive):
	if not s.totems: return
	var h=s.heroes[5]
	for j in s.totems.keys():
		var a=s.totems[j]
		if not aura(j):
			s.totems.erase(j)
			continue
		if a[1]>s.tick: continue
		var strength=a[2]*(1.25 if active(h,"awake") else 1.)
		if j==3:
			var t=lowest()
			if t and t.hp<t.maximum*.9: heal(h,t,h.power*strength)
		elif j in [0,4,10]:
			for e in alive.slice(0,{0:1,4:4,10:2}[j]): hit(h,e,strength,true,0.,true)
		a[1]+={0:12,3:20,4:18,10:15}.get(j,120)

func use(h,j,alive):
	var a=d.abilities[h.id*12+j]
	if a.cd<=0 or h.energy<a.cost or h.cd.get(j,0)>s.tick: return false
	var k=a.k*(1+.04*(h.rank.get(j,1)-1))
	var key=h.id*12+j
	var t=lowest()
	var v=t.hp/t.maximum
	var limit=int(a.targets)
	if key==13 and h.get("unique",false): limit+=2
	match key:
		1,8:
			for e in alive.slice(0,limit):
				if key==8: e.burn=e.burn.filter(func(b):return b[4]!=key)
				if e.burn.size()>=3 and key==1: e.burn.pop_front()
				e.burn.append([h.id,k/5,s.tick+10,5,key])
		5: h.buff.evade=s.tick+40
		6: h.buff.haste=s.tick+67
		9:
			if h.combo<1: return false
			hit(h,alive[0],k*(1+.08*h.combo))
			h.combo=0
		14: team_buff("cry",60)
		17: h.buff.parry=s.tick+30
		20: h.buff.fury=s.tick+60
		27: heal(h,h,min(h.maximum*.08,hit(h,alive[0],k)*.15))
		30: h.buff.steel=s.tick+50
		32:
			if h.hp>=h.maximum*.60: return false
			h.hot=[s.tick+10,4,h.maximum*.045,h.id]
		37,54:
			if v>=(.75 if key==37 else .5): return false
			heal(h,t,h.power*k)
		38:
			if v>=.85: return false
			t.hot=[s.tick+10,6,h.power*k/6,h.id]
		39:
			if v>=.7: return false
			shield(t,.15*t.maximum,50)
		41,47:
			var injured=0
			for id in s.party:
				var u=s.heroes[id]
				if u.hp>0 and u.hp<u.maximum*.75: injured+=1
			if key==41 and (v>=.5 if s.party.size()==1 else injured<2): return false
			if key==47 and v>=.45: return false
			for id in s.party:
				var u=s.heroes[id]
				if u.hp>0:
					heal(h,u,k*h.power)
					if key==47: shield(u,u.maximum*.08,40)
		42:
			var found=false
			for id in s.party:
				if active(s.heroes[id],"weak"):
					s.heroes[id].buff.erase("weak")
					found=true
					break
			if not found: return false
		43: team_buff("bless",80)
		45:
			if v>.84 and alive[0].tier<2: return false
			team_buff("ward",50)
		46:
			if h.get("res_used",false): return false
			for id in s.party:
				var u=s.heroes[id]
				if u.hp<=0:
					u.hp=u.maximum*.3
					h.res_used=true
					break
			if not h.get("res_used",false): return false
		50: h.buff.aggro=s.tick+40
		52: h.buff.block=s.tick+50
		57:
			for id in s.party:
				var u=s.heroes[id]
				if u.hp>0: shield(u,.12*u.maximum,50)
		59: team_buff("bastion",50)
		60,62,63,64,65,66,67,70:
			if s.totems.size()>=3+int(h.get("unique",false)) and j not in s.totems: return false
			s.totems[j]=[s.tick+120,s.tick,k]
		71:
			if not s.totems: return false
			h.buff.awake=s.tick+60
		_:
			for e in alive.slice(0,limit):
				for i in int(a.hits):
					var mult=1.
					if key==35: mult+=h.combo*.03
					if key==23 and e==alive[0] and e.hp<.3*e.maximum: mult+=.2
					hit(h,e,k*mult,h.id>=3 and key!=49,.15 if key in [3,11] else 0.,false,limit>1)
				if key==15: e.buff.crack=s.tick+60
				if key==25 and not e.tier: e.next+=4
				if key in [7,19,29]:
					e.buff.slow=s.tick+(40 if key==7 else 30)
					e.slow=.10 if e.tier==3 else .25 if key==7 else .15
				if key==69: e.buff.curse=s.tick+60
	if key in [0,24,28]: h.combo=min(h.combo+1,5 if h.id==0 else 10)
	if key==49: h.buff.aggro=max(h.buff.get("aggro",0),s.tick+20)
	h.cd[j]=s.tick+max(5,roundi(10*a.cd/(1+.18*aura(5))))
	h.energy-=a.cost
	h.busy=s.tick+4
	h.action=s.tick
	h.last=j
	return true

func strike(h,e):
	h.swings=h.get("swings",0)+1
	hit(h,e,1.,h.id in [3,5],0.,false,false,true)
	if h.id==0 and h.swings%7==0:
		if has(0,10):
			for i in 6: hit(h,e,.15)
		if h.get("unique",false):
			for j in h.slots:
				if h.cd.get(j,0)>s.tick and d.abilities[j].k>0:
					h.cd[j]-=6.7
					break
	var speed=h.speed+.18*aura(5)+.25*int(active(h,"haste"))-.2*int(active(h,"weak"))
	if h.id==2: speed+=.02*floor(h.combo/2)+.08*int(has(2,2))
	h.next=max(h.next,s.tick-.99)+max(2.,10*d.heroes[h.id].stats[3]/(1+speed))
	h.energy=min(100.,h.energy+(5 if h.id==1 else 4))
	if h.id in [0,2]: h.combo=min(h.combo+1,5 if h.id==0 else 10)
	if h.action<s.tick-2:
		h.action=s.tick
		h.last=-1

func suffer(t,e,n,magic):
	if active(t,"evade") and roll("combat")<.2: return
	var armor=(14 if t.id==4 else 8)*scale_at(t.lvl) if magic else t.armor
	armor*=1+.15*int(has(4,7))+.15*aura(2)+(.3*int(active(t,"steel"))+.05*int(t.id==2 and has(2,2)) if not magic else 0.)
	var dr=min(.75,armor/(armor+80*scale_at(e.lvl)))
	var extra=.15*int(active(t,"ward"))+.15*int(active(t,"steel"))+.25*int(active(t,"parry") and not magic)+(.4 if t.id==4 else .12)*int(active(t,"bastion"))
	var v=n*max(.15,(1-dr)*(1-extra))*(1-.12*aura(7))
	if roll("combat")<min(.75,t.block+.2*int(active(t,"block"))):
		v*=.65
		if t.id==4 and has(4,8) and t.get("counter",0)<=s.tick:
			hit(t,e,.6)
			t.counter=s.tick+10
		if t.get("unique",false) and t.id==4 and t.get("gift",0)<=s.tick:
			var u=lowest()
			shield(u,u.maximum*.06,30)
			t.gift=s.tick+30
	if active(t,"barrier"):
		var take=min(v,t.shield)
		v-=take
		t.shield-=take
	t.hp=max(0.,t.hp-v)
	t.hurt=s.tick
	if t.hp==0:
		s.log=d.foes[e.kind]+" → "+d.heroes[t.id].name+" • "+str(roundi(v))
		if t.id==5: s.totems.clear()
