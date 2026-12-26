extends SceneTree
func _init():
	var sheets=[]
	for name in ["trail","grove","forest","sigils","cat","wild","shaman","motion0","motion1","motion2","rest0","rest1","pose0","pose1","gear1","gear2","gear3","gear4","gear5","fall0","fall1","hero0","hero1","hero2","hero3","hero4","hero5"]:
		var im=Image.load_from_file("res://"+name+".png")
		var n=9 if name.begins_with("gear") else 6 if name in ["trail","sigils","shaman","motion0","motion1","motion2","rest0","rest1","pose0","pose1"] else 4
		var results=[]
		var w=im.get_width()
		var h=im.get_height()
		var columns=10 if name.begins_with("hero") else 8 if name.begins_with("fall") else n
		var lines=[]
		var ys=PackedInt32Array()
		ys.resize(h)
		for y in h:
			for x in w:
				if im.get_pixel(x,y).a>.28: ys[y]+=1
		for i in n+1: lines.append(boundary(ys,n,i))
		for row in n:
			var xs=PackedInt32Array()
			xs.resize(w)
			for y in range(lines[row],lines[row+1]):
				for x in w:
					if im.get_pixel(x,y).a>.28: xs[x]+=1
			for i in columns:
				var x1=boundary(xs,columns,i)
				var x2=boundary(xs,columns,i+1)
				var rect=Rect2i(x1,lines[row],x2-x1,lines[row+1]-lines[row])
				var sub=im.get_region(rect)
				for y in sub.get_height():
					for x in sub.get_width():
						if sub.get_pixel(x,y).a<.32: sub.set_pixel(x,y,Color.TRANSPARENT)
				var a=sub.get_used_rect()
				results.append([int(a.position.x+x1),int(a.position.y+lines[row]),a.size.x,a.size.y])
		sheets.append(results)
	var f=FileAccess.open("res://regions.json",FileAccess.WRITE)
	f.store_string(JSON.stringify(sheets))
	f.close()
	quit()
func boundary(arr,n,i):
	var cell=arr.size()/float(n)
	var a=roundi(i*cell)
	if i==0 or i==n: return a
	if n==6: cell*=.2/.44
	var best=a
	for j in range(a-int(cell*.44),a+int(cell*.44)):
		if arr[j]*100+abs(a-j)<arr[best]*100+abs(a-best): best=j
	return best
