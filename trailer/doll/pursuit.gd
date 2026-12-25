extends "res://toy.gd"
# Toy adaptations of robot_suit and robot_casual. The other two keep the
# split mask, radio aerials, claws and illuminated VU meter of Toy 07.
var kind=0
var scary=false
var cap
var tie
var ink=finish("151323",.61)
var ivory=finish("ffeed5",.42,.02)
var jacket=finish("253352",.42)
var lapel=finish("475b86",.38)
var shirt=finish("0d9790")
var denim=finish("3754a0")
var cherry=finish("da2439",.39)
var flame=finish("fc6317",.43)
var shoe=finish("221e32",.35)
var knees=[]
var feet=[]
var swing=[]
var sign_x=1.

func _ready():
    scary=kind>=2
    sign_x=1. if kind%2 else -1.
    if scary:
        if kind==3:
            copper.albedo_color=Color("cc6521")
            clay.albedo_color=Color("ffac42")
            green.albedo_color=Color("8becff")
            green.emission=green.albedo_color
        super._ready()
        for h in hips:h.hide()
        hips.clear()
    else:
        add_child(torso)
        torso.add_child(head)
        head.position=Vector3(0,.544,.027)
        survivor()
    for j in [-1.,1.]:
        articulated_leg(j)

func face(x,y):
    var z=.326*sqrt(max(.0,1.-pow(x/.396,2.)-pow(y/.381,2.)))
    return Vector3(x,y,z+.004)

func line2d(pts,r):
    var path=[]
    for i in range(pts.size()-1):
        for q in range(6):
            var p=pts[i].lerp(pts[i+1],q/6.)
            path.append(face(p.x,p.y))
    path.append(face(pts[-1].x,pts[-1].y))
    wire(head,ink,path,r)
    for p in [path[0],path[-1]]:oval(head,ink,p,Vector3.ONE*r)

func band(node,m,y,z,r,wide,high):
    var a=rod(node,m,Vector3(0,y-high*.5,z),Vector3(0,y+high*.5,z),r)
    a.scale.z=wide/r
    return a

func survivor():
    var suited=kind==0
    var fabric=jacket if suited else shirt
    var accent=cherry if suited else flame
    oval(head,ivory,Vector3.ZERO,Vector3(.396,.381,.326))
    cap=Node3D.new()
    head.add_child(cap)
    if suited:
        # The fedora, felt band, frown and dripping ink marks from the suit skin.
        cap.position=Vector3(.0,.214,.0)
        band(cap,ink,0.,0.,.479,.401,.042)
        var crown=rod(cap,jacket,Vector3(0,.005,0),Vector3(0,.268,-.018),.348,.287)
        crown.scale.z=.91
        band(cap,cherry,.076,0.,.343,.314,.079)
        band(cap,ink,.271,-.018,.281,.248,.017)
        for j in [-1.,1.]:
            line2d([Vector2(.052*j,.047),Vector2(.114*j,.069),Vector2(.207*j,.112)],.018)
            oval(head,ink,face(.125*j,.021),Vector3(.032,.047,.018))
        line2d([Vector2(-.124,-.135),Vector2(-.025,-.092),Vector2(.066,-.103),Vector2(.121,-.13)],.016)
        line2d([Vector2(-.13,.011),Vector2(-.126,-.079)],.009)
        oval(head,ink,face(-.126,-.08),Vector3(.016,.019,.011))
    else:
        cap.position=Vector3(0,.157,-.012)
        oval(cap,flame,Vector3(0,.001,0),Vector3(.411,.306,.363))
        band(cap,flame,.015,0.,.411,.366,.076)
        oval(cap,flame,Vector3(.002,.006,-.334),Vector3(.347,.032,.256))
        oval(cap,hinge,Vector3(0,.315,0),Vector3(.044,.027,.045))
        oval(cap,hinge,Vector3(.0,.02,.355),Vector3(.112,.046,.016))
        for k in [-1.,0.,1.]:
            oval(cap,enamel,Vector3(.056*k,.02,.371),Vector3.ONE*.011)
        for j in [-1.,1.]:
            var plug=joint(head,Vector3(j*.382,-.013,.0))
            plug.rotation.y=j*1.32
            disc(plug,ink,Vector3.ZERO,.126,.106)
            disc(plug,flame,Vector3(0,0,.064),.097,.045)
            hoop(plug,brass,Vector3(0,0,.088),.071,.009)
            line2d([Vector2(-.191,.042+.059*j),Vector2(-.083,.042-.059*j)],.019)
        oval(head,ink,face(.127,.041),Vector3(.033,.068,.018))
        line2d([Vector2(-.128,-.072),Vector2(-.093,-.105),Vector2(-.045,-.121),Vector2(.046,-.122),Vector2(.096,-.09),Vector2(.124,-.063)],.017)
        line2d([Vector2(.062,-.115),Vector2(.062,-.184)],.009)
        oval(head,ink,face(.062,-.181),Vector3(.015,.022,.012))
    rod(torso,ink,Vector3(0,.083,0),Vector3(0,.271,0),.105)
    oval(torso,fabric,Vector3(0,-.036,0),Vector3(.266,.308,.213))
    oval(torso,ink if suited else denim,Vector3(0,-.264,0),Vector3(.219,.114,.178))
    if suited:
        oval(torso,ivory,Vector3(0,.039,.16),Vector3(.137,.176,.062))
        for j in [-1.,1.]:
            var fold=oval(torso,lapel,Vector3(j*.104,.021,.187),Vector3(.048,.172,.033))
            fold.rotation.z=-j*.427
        tie=Node3D.new()
        torso.add_child(tie)
        tie.position=Vector3(0,.131,.223)
        oval(tie,cherry,Vector3.ZERO,Vector3(.047,.043,.026))
        oval(tie,cherry,Vector3(0,-.137,.014),Vector3(.039,.121,.023))
        rod(tie,brass,Vector3(-.041,-.154,.04),Vector3(.042,-.141,.04),.01)
        for j in [-1.,1.]:oval(torso,brass,Vector3(j*.079,-.155,.182),Vector3.ONE*.018)
    else:
        disc(torso,hinge,Vector3(0,-.027,.203),.128,.027)
        disc(torso,flame,Vector3(0,-.027,.22),.113,.016)
        wire(torso,ivory,[Vector3(.035,.057,.232),Vector3(-.037,-.023,.232),Vector3(.031,-.036,.232),Vector3(-.031,-.109,.232)],.017)
    for j in [-1.,1.]:
        var shoulder=joint(torso,Vector3(.26*j,.038,0))
        var elbow=joint(shoulder,Vector3(0,-.237,0))
        swing.append([shoulder,elbow])
        oval(shoulder,fabric,Vector3(0,-.054,0),Vector3(.101,.129,.103))
        rod(shoulder,fabric,Vector3(0,-.063,0),Vector3(0,-.217,0),.081,.089)
        oval(elbow,ink,Vector3.ZERO,Vector3.ONE*.075)
        rod(elbow,fabric,Vector3.ZERO,Vector3(0,-.192,0),.079,.089)
        rod(elbow,ivory if suited else flame,Vector3(0,-.164,0),Vector3(0,-.211,0),.092)
        oval(elbow,ivory,Vector3(0,-.262,0),Vector3(.107,.118,.116))
        oval(elbow,ivory,Vector3(-.049*j,-.231,.072),Vector3(.051,.071,.065))

func articulated_leg(j):
    var mat=copper if scary else (jacket if kind==0 else denim)
    var hip=joint(torso,Vector3(j*.131,-.279,0))
    var knee=joint(hip,Vector3(0,-.244,0))
    var boot=joint(knee,Vector3(0,-.24,0))
    hips.append(hip)
    knees.append(knee)
    feet.append(boot)
    oval(hip,mat,Vector3(0,-.101,.0),Vector3(.109,.162,.117))
    oval(knee,hinge if scary else shoe,Vector3.ZERO,Vector3(.09,.087,.098))
    if scary:
        disc(knee,brass,Vector3(0,0,.092),.059,.03)
    rod(knee,mat,Vector3(0,-.02,0),Vector3(0,-.189,0),.091,.102)
    var color=clay if scary else (shoe if kind==0 else flame)
    oval(boot,shoe,Vector3(0,-.054,.059),Vector3(.139,.049,.193))
    oval(boot,color,Vector3(0,-.011,.061),Vector3(.139,.094,.19))
    if kind==1:oval(boot,ivory,Vector3(0,-.019,.172),Vector3(.119,.067,.097))

func run(i,beat,turn,pounce):
    # Left and right boots take turns bearing weight. At contact the foot
    # travels backwards at the same speed as the tiles under the camera.
    var phase=beat+[.018,.477,.044,.532][kind]+pounce*.14
    var step=phase*TAU
    var reach=sin(step)
    var bounce=pow(sin(step),2.)
    var accent=pow(sin(beat*PI),2.)
    var spring=.042*bounce+.066*accent
    torso.position=Vector3(-.024*reach,.816+spring+.188*pounce,0)
    torso.rotation=Vector3(.154-.055*bounce,-.115*reach,-.07*reach+.026*cos(step))
    head.rotation=Vector3(-.211+.046*cos(2.*step)-.074*accent+.12*pounce,turn+.159*reach,-.068*reach)
    if scary:
        head.rotation.x-=.104*(1.-pounce)
        pupil.position.x=.024*sin(.53*step-1.2)+.013*sign_x
        optics.scale.y=1.-.955*exp(-pow((i-45.-(kind-2.)*11.)/1.2,2.))
        for k in range(2):
            var j=k*2.-1.
            rods[k].rotation.z=-j*(.39+.075*sin(2.*step-.79))-.122*reach
            rods[k].rotation.x=-.18+.163*cos(step-1.13)
            var target=Vector3(j*(.427+.173*pounce),.026-.123*j*reach+.232*pounce,.434-.117*j*reach)
            var end=aim_arm(k,target,Vector3(j,-1.,-.565))
            hands[k][2].quaternion=end.inverse()*Quaternion(Vector3.RIGHT,-1.36-.296*pounce)*Quaternion(Vector3.BACK,j*(.424+.164*reach))
    else:
        head.rotation.x-=.259
        cap.rotation.z=.053*reach-.083*sign_x
        cap.position.y=(.214 if kind==0 else .157)+.026*bounce
        if kind==0:
            tie.rotation.z=.351*sin(step-.69)
            tie.rotation.x=-.279+.173*cos(step)
        for k in range(2):
            var j=k*2.-1.
            swing[k][0].rotation=Vector3(.389+.823*j*reach,0,.162*j)
            swing[k][1].rotation.x=-1.26+.149*j*reach
    for k in range(2):
        var j=k*2.-1.
        var t=fposmod(phase+.5*k+.5,1.)-.5
        var dz=-sin(TAU*t)*.302
        var lift=.0
        if abs(t)<.133:
            dz=-t*1.826
        else:
            var q=(fposmod(t,1.)-.133)/.734
            lift=(.183+.073*cos(q*PI))*pow(sin(q*PI),1.35)
            dz=-.244*cos(q*PI)-.134*sin(q*TAU)
        var pivot=torso.transform*hips[k].position
        var target=Vector3(j*.139,.103+lift+.172*pounce,dz-.095*pounce)
        var vec=torso.basis.inverse()*(target-pivot)
        var span=clampf(vec.length(),.075,.4839)
        var bend=acos(clampf((span*span-.244*.244-.24*.24)/(.488*.24),-1.,1.))
        var phi=atan2(-vec.z,-vec.y)
        hips[k].rotation=Vector3(phi-bend*.5,0.,.018*j)
        knees[k].rotation.x=bend
        feet[k].rotation.x=-phi-.5*bend-torso.rotation.x+lift*1.75
