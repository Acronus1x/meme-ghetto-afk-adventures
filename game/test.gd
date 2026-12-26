extends SceneTree
func _init():
	var c=preload("res://combat.gd").new()
	for id in 6:
		var t=0
		var deaths=0
		for i in 20:
			c.create(id,712+i)
			while c.s.peak<10 and c.s.tick<36000: c.step()
			t+=c.s.tick
			deaths+=c.s.counts.deaths
		print(id," L10 min ",t/12000.," losses ",deaths," money ",c.s.gold)
	quit()
