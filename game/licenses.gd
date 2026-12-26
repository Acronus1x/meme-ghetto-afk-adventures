extends SceneTree
func _init():
	var f=FileAccess.open("res://../build/Godot.txt",FileAccess.WRITE)
	f.store_line(Engine.get_license_text())
	for c in Engine.get_copyright_info():
		f.store_line(c.name)
		for p in c.parts:
			f.store_line(str(p.copyright)+" "+str(p.license))
	var licenses=Engine.get_license_info()
	for key in licenses: f.store_line(key+"\n"+licenses[key])
	f.close()
	quit()
