extends Node3D

# A little russet-coloured, jointed tin automaton with a clamshell mask.
var copper=finish("aa3928")
var clay=finish("e1653a")
var hinge=finish("5c2521",.31,.28)
var enamel=finish("ffdb98",.32,.13)
var brass=finish("f9af43",.29,.5)
var rubber=finish("261620",.5)
var seam=finish("2a1217")
var glass=finish("120e18",.19)
var green=finish("95f052",.32,.12,.34)
var glare=finish("fffbee",.35,0.,1.37)
var led=finish("ffcf83",.34,0.,.77)
var blush=finish("e54b2c")
var torso=Node3D.new()
var head=Node3D.new()
var optics
var pupil
var rods=[]
var hands=[]
var legs=[]
var hips=[]
var arms=[]
var glint=[]

func finish(hex,rough=.44,metal=.045,power=0.):
    var m=StandardMaterial3D.new()
    m.albedo_color=Color.from_string(hex,Color.WHITE)
    m.roughness=rough
    m.metallic=metal
    if power>0.:
        m.emission_enabled=true
        m.emission=m.albedo_color
        m.emission_energy_multiplier=power
    return m

func joint(parent,p):
    var n=Node3D.new()
    parent.add_child(n)
    n.position=p
    return n

func shape(parent,m,p,s,mesh):
    var n=MeshInstance3D.new()
    parent.add_child(n)
    n.position=p
    n.mesh=mesh
    n.scale=s
    n.material_override=m
    return n

func oval(parent,m,p,s):
    var mesh=SphereMesh.new()
    mesh.radius=1.
    mesh.height=2.
    mesh.radial_segments=36 if s.x>.08 else 18
    mesh.rings=22 if s.x>.08 else 10
    return shape(parent,m,p,s,mesh)

func rod(parent,m,a,b,r,r2=-1.):
    var mesh=CylinderMesh.new()
    mesh.radial_segments=24
    mesh.top_radius=r if r2<0. else r2
    mesh.bottom_radius=r
    mesh.height=(b-a).length()
    var n=shape(parent,m,(a+b)*.5,Vector3.ONE,mesh)
    n.quaternion=Quaternion(Vector3.UP,(b-a).normalized())
    return n

func disc(parent,m,p,r,d):
    return rod(parent,m,p-Vector3.BACK*d*.5,p+Vector3.BACK*d*.5,r)

func hoop(parent,m,p,r,t):
    var mesh=TorusMesh.new()
    mesh.inner_radius=r-t
    mesh.outer_radius=r+t
    mesh.rings=36
    mesh.ring_segments=10
    var n=shape(parent,m,p,Vector3.ONE,mesh)
    n.rotation.x=PI/2.
    return n

func wire(parent,m,points,r):
    for i in range(points.size()-1):
        rod(parent,m,points[i],points[i+1],r)
        if i>0:oval(parent,m,points[i],Vector3.ONE*r)

func surface(x,y):
    return Vector3(x,y,.366*sqrt(maxf(.0,1.-pow(x/.425,2.)-pow(y/.432,2.))))

func shell():
    # Face seam follows the dome instead of lying in a flat decal.
    oval(head,copper,Vector3.ZERO,Vector3(.425,.432,.365))
    var track=[]
    for i in range(27):track.append(surface(0,.43-.7*i/26.))
    wire(head,seam,track,.008)
    for y in [.409,.374,.327,.273,.213,.151,.086,.023,-.038,-.097,-.154]:
        var p=surface(0.,y)
        var tangent=Vector3(0.,.004,-.003*y/.31)
        rod(head,hinge,p+Vector3(-.037,0,.002)-tangent,p+Vector3(.037,0,.002)+tangent,.0095)
        for side in [-1,1]:
            oval(head,brass,p+Vector3(side*.036,side*tangent.y,.006+side*tangent.z),Vector3.ONE*.0091)
    for side in [-1.,1.]:
        # Side caps with a winding slot and twin flexible radio aerials.
        var root=joint(head,Vector3(side*.404,.014,-.022))
        root.rotation.y=side*1.17
        disc(root,hinge,Vector3.ZERO,.128,.08)
        disc(root,brass,Vector3(.0,.0,.046),.105,.042)
        disc(root,clay,Vector3(.0,.0,.068),.074,.015)
        rod(root,hinge,Vector3(-.033,-.011,.08),Vector3(.033,.011,.08),.009)
        var antenna=joint(head,Vector3(side*.221,.333,-.004))
        rods.append(antenna)
        rod(antenna,hinge,Vector3.ZERO,Vector3(0,.077,0),.058,.034)
        rod(antenna,brass,Vector3(0,.061,0),Vector3(0,.089,0),.042)
        rod(antenna,rubber,Vector3(0,.089,0),Vector3(0,.305,0),.016,.011)
        oval(antenna,clay,Vector3(0,.306,0),Vector3.ONE*.05)
        oval(antenna,led,Vector3(-.011,.318,.043),Vector3.ONE*.011)
        var p=surface(.161*side,.047)
        var socket=joint(head,p)
        socket.rotation.y=side*.24
        disc(socket,hinge,Vector3(0,0,.0),.139,.041)
        hoop(socket,brass,Vector3(0,0,.032),.126,.012)
        oval(socket,glass,Vector3(0,0,.034),Vector3(.12,.12,.046))
        if side<0.:
            hoop(socket,rubber,Vector3(0,0,.064),.084,.01)
            for direction in [-1.,1.]:
                rod(socket,enamel,Vector3(-.045,-.044*direction,.077),Vector3(.045,.044*direction,.077),.0105)
                for tip in [-1,1]:
                    oval(socket,enamel,Vector3(.045*tip,.044*direction*tip,.077),Vector3.ONE*.011)
        else:
            socket.add_child(optics)
            optics.position=Vector3(0,0,.079)
            oval(optics,green,Vector3.ZERO,Vector3(.096,.096,.023))
            optics.add_child(pupil)
            oval(pupil,glass,Vector3(0,0,.014),Vector3(.067,.072,.021))
            oval(pupil,glare,Vector3(-.024,.027,.033),Vector3(.025,.026,.009))
            oval(pupil,glare,Vector3(.031,-.022,.033),Vector3(.009,.009,.005))
        var cheek=joint(head,surface(side*.238,-.114))
        cheek.rotation.y=.58*side
        oval(cheek,blush,Vector3.ZERO,Vector3(.06,.033,.008))
        for x in [-.03,.0,.03]:oval(cheek,hinge,Vector3(x,0,.009),Vector3.ONE*.006)
    var jaw=joint(head,Vector3(0,-.227,.239))
    jaw.rotation.x=.44
    oval(jaw,hinge,Vector3(0.,-.01,-.019),Vector3(.238,.127,.083))
    oval(jaw,clay,Vector3.ZERO,Vector3(.229,.115,.082))
    var mouth=[]
    for k in range(19):
        var v=(k-9)/9.
        mouth.append(Vector3(.151*v,.053*v*v-.027,.083-.022*v*v))
    wire(jaw,seam,mouth,.0102)
    for k in [-1.,1.]:
        oval(jaw,brass,Vector3(.192*k,.016,.048),Vector3.ONE*.015)

func _ready():
    add_child(torso)
    torso.add_child(head)
    head.position=Vector3(0,.573,.043)
    optics=Node3D.new()
    pupil=Node3D.new()
    shell()
    rod(torso,rubber,Vector3(0,.092,0),Vector3(0,.31,0),.11)
    rod(torso,brass,Vector3(0,.126,0),Vector3(0,.173,0),.128)
    oval(torso,copper,Vector3(0,-.054,0),Vector3(.278,.331,.217))
    oval(torso,hinge,Vector3(0,-.251,.0),Vector3(.226,.124,.177))
    oval(torso,clay,Vector3(0,-.045,.142),Vector3(.202,.235,.082))
    disc(torso,hinge,Vector3(0,-.035,.212),.127,.035)
    hoop(torso,brass,Vector3(0,-.035,.234),.115,.011)
    disc(torso,rubber,Vector3(0,-.035,.231),.104,.008)
    for x in [-.049,.0,.049]:
        var h=.061 if x==0. else .048
        rod(torso,led,Vector3(x,-.035-h,.245),Vector3(x,-.035+h,.245),.013)
    for j in [-1.,1.]:
        var shoulder=joint(torso,Vector3(j*.266,.033,.0))
        arms.append(shoulder)
        oval(shoulder,hinge,Vector3.ZERO,Vector3.ONE*.099)
        oval(shoulder,clay,Vector3(.023*j,.011,0),Vector3(.108,.097,.11))
        var arm=joint(shoulder,Vector3.ZERO)
        rod(arm,rubber,Vector3.ZERO,Vector3(0,-.271,0),.048)
        oval(arm,copper,Vector3(0,-.151,0),Vector3(.073,.119,.076))
        var elbow=joint(arm,Vector3(0,-.271,0))
        oval(elbow,hinge,Vector3.ZERO,Vector3.ONE*.071)
        var fore=joint(elbow,Vector3.ZERO)
        rod(fore,brass,Vector3(0,-.04,0),Vector3(0,-.234,0),.066,.076)
        oval(fore,clay,Vector3(0,-.132,0),Vector3(.085,.116,.092))
        var glove=joint(fore,Vector3(0,-.276,0))
        oval(glove,copper,Vector3.ZERO,Vector3(.078,.105,.094))
        for k in [-1.,0.,1.]:
            var claw=oval(glove,clay,Vector3(k*.047,-.077,.011),Vector3(.027,.075-.01*abs(k),.046))
            claw.rotation.z=k*.14
        oval(glove,clay,Vector3(-.069*j,-.01,.039),Vector3(.039,.071,.055))
        hands.append([arm,fore,glove])
        var hip=joint(torso,Vector3(.138*j,-.296,0))
        hips.append(hip)
        oval(hip,rubber,Vector3.ZERO,Vector3.ONE*.078)
        rod(hip,hinge,Vector3.ZERO,Vector3(0,-.39,0),.061)
        oval(hip,copper,Vector3(0,-.123,0),Vector3(.109,.158,.107))
        disc(hip,brass,Vector3(0,-.237,.052),.067,.06)
        oval(hip,copper,Vector3(0,-.338,0),Vector3(.112,.106,.11))
        oval(hip,hinge,Vector3(0,-.443,.044),Vector3(.14,.063,.179))
        oval(hip,clay,Vector3(0,-.406,.065),Vector3(.139,.081,.178))

func aim_arm(k,target,elbow_dir):
    # Elbow pole is kept outboard. Both hands land on the kick together.
    var bones=hands[k]
    var u=target-arms[k].position
    var axis=u.normalized()
    var d=clampf(u.length(),.10,.544)
    var a=(.271*.271-.276*.276+d*d)/(2.*d)
    var elbow=axis*a+elbow_dir.slide(axis).normalized()*sqrt(maxf(.0,.271*.271-a*a))
    var upper=Quaternion(Vector3.DOWN,elbow.normalized())
    var lower=Quaternion(Vector3.DOWN,(axis*d-elbow).normalized())
    bones[0].quaternion=upper
    bones[1].quaternion=upper.inverse()*lower
    return lower

func animate(i):
    var t=i/30.
    var u=fposmod(i+.6,15.22)/15.22
    var close=1.-smoothstep(.025,.41,u)+smoothstep(.84,1.,u)
    var pop=exp(-pow((u-.05)/.121,2.))
    var crossed=smoothstep(58.,66.,i)
    var kick=smoothstep(153.,158.,i)
    var look=smoothstep(68.,94.,i)-1.72*smoothstep(104.,122.,i)+1.08*smoothstep(130.,150.,i)
    var wave=sin(t*6.19)
    var bop=(.043*wave-.062*pop)*(1.-crossed)
    torso.position=Vector3(0,.824+bop-.035*crossed,0)
    torso.rotation=Vector3(.012*wave,-.106*wave*(1.-crossed),.036*wave)
    head.rotation=Vector3(-.09*pop+.038*sin(4.*t),.16*sin(4.*t)+.312*look,.067*wave-.075*look)
    var blink=1.-.985*(smoothstep(6.,11.,i)-smoothstep(31.,36.,i))
    if i>58:blink=1.-.96*exp(-pow((i-67.)/2.4,2.))
    optics.scale.y=blink
    pupil.position.x=.025*look+.012*sin(t*4.)
    if i>=151:
        torso.position.y=.743-1.06*(1.-smoothstep(151.,155.,i))+.151*exp(-pow((i-156.)/2.1,2.))
        torso.rotation=Vector3(.018,.19,-.23+.154*kick)
        head.rotation=Vector3(.0,-.21,.162-.17*kick)
        pupil.position.x=.0
    for k in range(2):
        var j=k*2.-1.
        rods[k].rotation.z=-j*(.37+.111*sin(12.4*t-.47)+.14*pop)
        hips[k].rotation=Vector3(.03*cos(6.*t),-.11*j,.077*j)
        var target=Vector3(j*(.533-.462*close),.186-.196*close,.182+.163*close)
        target=target.lerp(Vector3(-j*.139,-.043-.088*j,.313+j*.016),crossed)
        var pole=Vector3(j,-.93,.15)
        if i>=151:
            hips[k].rotation.x=(-1.025*kick-.26) if k==0 else .136
            hips[k].rotation.z=(-.517*kick-.13) if k==0 else .12
            target=Vector3(-.681,.273-.069*kick,.097) if k==0 else Vector3(.649,.22-.415*kick,.164)
            pole=Vector3(j,-.4,-.3)
            rods[k].rotation.z=-j*(.44-.3*kick)+.32*(1.-kick)
        var final=aim_arm(k,target,pole)
        var angle=j*(1.2+.033*wave) if crossed>.87 else j*(3.0-.26*close)
        if i>=151:angle=-2.22 if k==0 else 2.41-.97*kick
        hands[k][2].quaternion=final.inverse()*Quaternion(Vector3.BACK,angle)
