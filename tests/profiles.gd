extends SceneTree
func _init():
	if not OS.get_environment("APPDATA").replace("\\","/").contains("/qa/"): quit(2); return
	var create=OS.get_cmdline_user_args()[0]=="create"
	var repo=preload("res://repository.gd").new()
	for i in 5:
		var c=preload("res://combat.gd").new()
		c.create(i,710+i)
		c.s.profile=i
		c.s.title="Q"+str(i)
		c.s.filter=0
		c.s.seen=0
		c.run(8000)
		if create:
			assert(not repo.generations(i))
			assert(repo.write(i,c.s,1700000000))
		else:
			var before=repo.read_slot(i)
			for k in ["heroes","items","tick","loot","counts","ore","gold","party","combat"]: assert(before[k]==c.s[k])
			var job=preload("res://offline.gd").new()
			job.begin(before,1700003600)
			while not job.batch(): pass
			c.run(36000)
			assert(job.model.s.items==c.s.items and job.model.s.heroes==c.s.heroes)
			assert(repo.write(i,job.model.s,1700003600))
			job.begin(repo.read_slot(i),1700003600)
			assert(job.total==0)
		print(i," items=",c.s.items.size()," gold=",c.s.gold," tick=",c.s.tick)
	print("PROFILES_OK")
	quit()
