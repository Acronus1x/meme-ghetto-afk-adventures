extends RefCounted
const Model=preload("res://combat.gd")
var model=Model.new()
var before
var done=0
var total=0
var until=0

func begin(state,now):
	before=state
	until=now
	model.s=state.duplicate(true)
	total=0 if state.paused else 10*clampi(now-state.utc,0,86400)
	if total>0 and model.s.advance:
		model.route(min(model.s.zone,max(0,model.s.open-1)),false)
	done=0

func batch(steps=3000):
	var n=min(steps,total-done)
	model.run(n)
	done+=n
	if done<total: return false
	var s=model.s
	if total>=100:
		var report={"duration":total/10.,"away":until-before.utc,"zone":s.zone,"gold":s.gold-before.gold,"ore":[],"xp":[],"gear":s.counts.gear-before.counts.gear,"kills":s.counts.kills-before.counts.kills,"wins":s.counts.wins-before.counts.wins,"losses":s.counts.deaths-before.counts.deaths,"boss":s.counts.boss-before.counts.boss,"rarity":[]}
		for id in s.party: report.xp.append([id,s.heroes[id].earned-before.heroes[id].earned,before.heroes[id].lvl,s.heroes[id].lvl])
		for i in 2: report.ore.append(s.ore[i]-before.ore[i])
		for i in 5: report.rarity.append(s.counts.rarity[i]-before.counts.rarity[i])
		s.report=report
		s.job="%s-%s-%s"%[s.get("profile",0),before.utc,until]
	return true
