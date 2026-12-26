extends RefCounted

# Small equipment variants drawn once on the same pixel grid at every UI scale.
const IDS=[123,124,168,175,242,360,575]
const STEEL=["161525","393749","625871","898098","bdb1b5","efe0c8","fff7de"]
const BRASS=["251325","512336","87382b","be682e","e3a244","ffda79","fffbd6"]
const AMETHYST=["190e29","391b50","662483","a746bf","d685ef","f5baff","fff2ff"]
const JADE=["101c29","11353c","126064","198982","42c19d","93f6cd","eefff1"]
const RUBY=["270e20","551233","941937","d63441","ff6b4c","ffab72","fff4d9"]
const AZURE=["0b142d","182652","25447d","3574ae","63b9df","b1efff","f2ffff"]

static func gem(x:int,y:int,r:int,palette:Array):
	var dist=x*x+y*y
	if dist>r*r: return null
	var light=clampi(4-roundi(float(x+y)*2/r)-int(dist>r*r*.6),1,5)
	if dist>=(r-1)*(r-1): light=1 if y<0 else 3
	if (x+2)*(x+2)+(y+2)*(y+2)<=1: light=6
	return palette[light]

static func pixel(id:int,x:int,y:int):
	var a=absi(x)
	var shine=1 if x<0 else 0
	match id:
		123: # Narrow kite shield with a bronze spine and stepped rim.
			var edge=9-maxi(0,ceili((y-1)*.65))
			if y< -14+int(a*.6) or a>edge: return null
			if a==edge or y==-14+int(a*.6): return STEEL[4+shine]
			if a==edge-1: return STEEL[1]
			if a+absi(y+4)<=4: return BRASS[clampi(4-int((x+y+4)*.7),1,6)]
			if a<=1 or absi(y+4)-a==0: return BRASS[3+shine]
			return STEEL[2+shine+int(a==4)]
		124: # Round shield with four iron bosses and oak planks.
			var d=x*x+y*y
			if d>196: return null
			if d>=121: return STEEL[(5 if y<0 else 3) if d>=160 else (2 if y<0 else 4)]
			if d<=30: return gem(x,y,5,STEEL)
			if (a-6)*(a-6)+(absi(y)-6)*(absi(y)-6)<=3: return STEEL[5 if absi(y)==5 else 3]
			return BRASS[[1,3,2,2,1][(x+15)%5]]
		168: # Signet with a broad octagonal face.
			if a<=9 and abs(y+7)<=6 and a+abs(y+7)<=12:
				if a+abs(y+7)<=5: return JADE[clampi(4-int((x+y+7)*.6),1,6)]
				if a+abs(y+7)==6: return STEEL[1]
				if a+abs(y+7)==7: return BRASS[4+shine]
				return STEEL[5 if y==-12 or a==8 else 2+shine+int(y< -9)]
			var d=x*x+(y-3)*(y-3)
			if d>=49 and d<=121: return STEEL[(4 if d>90 else 2)+shine]
		175,575: # Orb held between prongs, with a different crown at the top rank.
			var rare=id==575
			var metal=BRASS if rare else STEEL
			var ball=gem(x,y+3,8,RUBY if rare else JADE)
			if ball: return ball
			if rare and a+absi(y+13)<=2: return BRASS[5]
			if rare and y<=-8 and a>=8 and a<=11 and a+y>=-3: return BRASS[4+shine]
			if y>=-5 and y<=7 and absi(a-(11-maxi(0,y)))<=mini(2,1+int(y/4.)):
				return metal[2+shine+int(a==11-maxi(0,y))*2]
			if y>=6 and y<=13 and a<=[6,7,5,3,3,4,6,7][y-6]:
				return metal[5 if y in [6,12] else 2+shine+int(a==1)]
		242: # Blue cuirass with open armholes, silver ribs and flared waist.
			if y< -13 or y>13 or (a<5 and y< -8-int(a*.5)): return null
			var edge=9 if y< -6 else 12 if y<1 else 8 if y<8 else 11
			if a>edge or (y>10 and a<y-8): return null
			if y< -7: return STEEL[5 if a in [5,8] else 2+shine]
			if y in [6,7]: return BRASS[5 if a<=2 else 2+shine]
			if a+absi(y+2)<=3: return AZURE[clampi(4-x,2,6)]
			var rib=(y+16+int(a*.5))%5
			if a==edge or rib==0: return STEEL[4+shine]
			if rib==1: return STEEL[1]
			return AZURE[2+shine+int(a==5)]
		360:
			var front=boot(x-7,y-2,0)
			return front if front else boot(x+4,y+2,1)
	return null

static func boot(x:int,y:int,shadow:int):
	if y< -13 or y>12: return null
	var a=absi(x)
	if y<=-6:
		if a>6 or y+13<a*.6: return null
		if a+absi(y+9)<=2: return AMETHYST[6-a-shadow]
		if y==-6 or a==6: return STEEL[2-shadow]
		return STEEL[[4,5,3,2,4,5][a]-shadow]
	if x>4 or x< -4-clampi((y-3)*2,0,7): return null
	if y>=11:
		if y==12 and x in [-2,-1]: return null
		return STEEL[2-shadow]
	if x< -4: return STEEL[clampi(5-shadow-abs(y-8)-int(x< -9),1,5)]
	if y in [0,5] or x==4: return STEEL[2-shadow]
	if y in [-1,4]: return STEEL[5-shadow]
	var light=[3,5,4,3,2,3,2,1,1][x+4]
	return AMETHYST[maxi(1,light-shadow-int(y>8))]

static func texture(id:int):
	var img=Image.create(33,33,false,Image.FORMAT_RGBA8)
	for y in range(-15,16):
		for x in range(-15,16):
			var color=pixel(id,x,y)
			if color: img.set_pixel(x+16,y+16,Color(color))
	for y in range(1,32):
		for x in range(1,32):
			if img.get_pixel(x,y).a<1.: continue
			for p in [Vector2i.LEFT,Vector2i.RIGHT,Vector2i.UP,Vector2i.DOWN]:
				var pos=Vector2i(x,y)+p
				if img.get_pixelv(pos).a==0: img.set_pixelv(pos,Color("100c1bdd"))
	img.resize(64,64,Image.INTERPOLATE_NEAREST)
	return ImageTexture.create_from_image(img)
