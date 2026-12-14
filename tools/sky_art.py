# SPDX-License-Identifier: GPL-2.0-only
"""Sky Clans art direction: procedural airframes and scenery, in metres."""


# Palette indices, defined by the art bible.
IVORY, NAVY, GLASS, TYRE, WINE, BRASS, CANVAS, SLATE, TILE, STONE, TIMBER, FOAM, LEAF = range(19, 32)
SPANS = {
    'blue': ((18, 12, 13), (10, 10, 11), (22, 24, 28)),
    'red': ((11, 12, 13), (10, 11, 12), (24, 27, 32)),
}
ROLES = ('scout', 'fighter', 'bomber')


def block(g, mesh, x, y, z, width, height, depth, colour):
    g.box(mesh, (x-width/2, y-height/2, z-depth/2), (x+width/2, y+height/2, z+depth/2), colour)


def airframe(g, team, role, tier):
    """Build in nominal 10 m coordinates, then scale every part about the same datum."""
    red = team == 'red'
    scout, fighter, heavy = (role == r for r in ROLES)
    biplane = scout and not red and tier == 1
    twin = scout and red and tier < 3
    jet = tier == 3 or (tier == 2 and fighter)
    compact = red and tier == 1
    scale = SPANS[team][ROLES.index(role)][tier-1] / 10
    paint, trim, belly, dark = (WINE, 4, 5, 5) if red else (NAVY, 1, IVORY, 2)
    bright = 3 if red else 0
    m = g.Mesh()
    parts = []

    def cube(*args):
        block(g, m, *args)

    def skin(x, y, sections, colour, bottom=None, sides=12):
        if compact:
            sides = min(7, sides)
        shell = g.Mesh()
        g.loft(shell, [g.ring(z, w, h, sides, offset) for z, w, h, offset in sections], colour, bottom)
        g.merge(m, g.translated(shell, (x, y, 0)))

    def fan(x, z, radius):
        name = 'Propeller' + (str(len(parts)+1) if parts else '')
        rotor = g.propeller(radius, .115, 6, blades=4 if biplane else 3)
        parts.append(g.Part(name, g.scaled(rotor, scale), (x*scale, 0, z*scale)))

    width = .57 if biplane or fighter else .44 if heavy else .39
    nose = -4.1 if fighter else -3.25
    tail = 1.38 if twin else 4.1 if fighter else 3.65
    nose_width = .84 if not (jet or heavy or twin) else .18
    stations = [(nose, nose_width), (nose+.38, .85), (nose+1, 1), (-.8, 1.04),
                (.7, .96), (tail-.4, .25), (tail, .095)]
    skin(0, 0, [(z, width*r, width*r*1.14, max(0,z)*.05) for z,r in stations], paint, belly, 16)
    # Framed glass, shoulder stripe, portholes and canopy glazing bars.
    cab = nose+1.18
    skin(0, width*.77, [(cab-.53,.21,.08,0),(cab-.13,width*.8,.32,0),
                        (cab+.52,width*.78,.31,0),(cab+1,width*.46,.06,0)], GLASS, None, 10)
    for z in (() if compact else (cab-.12, cab+.45)):
        skin(0,width*.77,[(z,width*.82,.334,0),(z+.045,width*.82,.334,0)],6,None,10)
    cube(0,width*.77+.32,cab+.15,.055,.04,.68,6)
    for sign in (-1,1):
        cube(sign*width*.985,-.105,-1.25,.04,.058,2.52,trim)
        if not fighter and not compact:
            for j in range(5 if biplane else 3):
                g.cylinder_x(m,(sign*width*1.016,.12,-1.6+j*.39),.104,.05,8,GLASS)
        if biplane:
            g.cylinder_x(m,(sign*.69,-1.04,-1.23),.28,.19,12,TYRE)
            g.cylinder_x(m,(sign*.69,-1.04,-1.23),.125,.21,10,6)
            cube(sign*.64,-.64,-1.23,.1,.79,.09,7)
            cube(sign*.51,-.39,-1.23,.36,.1,.1,7)
            cube(sign*3.23,.22,-.82,.065,1.21,.12,IVORY)
            cube(sign*3.23,.22,-1.49,.065,1.21,.12,IVORY)
    if scout and not compact:
        skin(0,-width, [(-1.92,.1,.18,0),(-1.69,.23,.25,0),(-1.4,.15,.13,0)],GLASS,None,8)
    # Segmented wing profile, contrasting identification bands and navigation tips.
    # Sweep, root chord, tip chord and longitudinal wing station.
    planforms = {
        'blue': {
            'scout': ((.22,1.32,1.12,-1.86),(1.06,1.25,.68,-1.06),(.68,1.35,.67,-1.47)),
            'fighter': ((.4,2.15,1.48,-1.53),(.56,2.03,1.19,-.98),(2.81,3.8,.76,-1.6)),
            'bomber': ((.4,1.49,1.01,-1.53),(1.04,1.84,.85,-1.23),(2.04,1.63,.69,-1.32)),
        },
        'red': {
            'scout': ((.98,1.49,.72,-1.53),(.16,1.62,1.1,-1.7),(1.95,1.6,.59,-1.32)),
            'fighter': ((1.68,2.15,1.1,-1.53),(2.03,2.98,.85,-2.14),(3.1,3.6,.85,-2.16)),
            'bomber': ((.98,1.49,.72,-1.53),(.23,1.7,1.16,-1.43),(1.11,1.82,.93,-1.53)),
        },
    }
    sweep, chord, tip_chord, station = planforms[team][role][tier-1]
    for side in (-1,1):
        for span,y in ([(5,.73),(4.1,-.38)] if biplane else [(5,.23 if scout else -.13)]):
            def section(f):
                x = side*span*f
                h = y + .14*f
                z = station + sweep*f + max(0,f-.95)*3.3
                end = station+chord+(sweep+tip_chord-chord)*f-max(0,f-.95)*2
                return (x,h,z),(x,h,max(end,z+.13)),.22-.14*f
            cuts = [0,.37,.64,.70,.73,.81,.95,1]
            colours = (paint,paint,bright,trim,trim if red else IVORY,paint,dark)
            if compact:
                cuts, colours = [0,.69,.8,1], (paint,trim,paint)
            for a,b,col in zip(cuts,cuts[1:],colours):
                u,v,h = section(a)
                w,q,k = section(b)
                g.panel(m,u,v,w,q,h,k,col,belly)
            cube(side*span*.983,y+.155,section(.985)[0][2]+.16,.09,.07,.17,4 if side<0 else 1)
        if not compact:
            # Thin upper-wing access strips and contrasting panel seams.
            for f in (.41,.53,.88):
                u,v,h = section(f)
                start = (u[0],u[1]+h*.5+.003,u[2])
                end = (v[0],v[1]+h*.2+.003,v[2])
                m.quad(start,end,(end[0]+.021,end[1],end[2]),(start[0]+.021,start[1],start[2]),dark,None,(0,1,0))
        if fighter and tier == 3 and not red:
            g.panel(m,(0,0,-2.62),(0,0,-1.78),(side*1.52,0,-1.96),(side*1.52,0,-1.7),.12,.05,bright,belly)
    rear = 3.62 if twin else tail-.25
    split = twin or (heavy and tier==1 and not red) or (fighter and tier==3) or (red and heavy and tier==2)
    for side in (-1,1):
        if twin:
            skin(side*1.46,0,[(-1.65,.095,.1,0),(-.83,.21,.19,0),(rear,.09,.1,.19)],paint,belly,8)
        height = 1.21 if heavy and tier>1 and not (red and tier==2) else .22
        reach = 1.55 if twin else 2 if heavy else 1.77
        g.panel(m,(0,height,rear-1.09),(0,height,rear+.19),(side*reach,height,rear-.41),
                (side*reach,height,rear+.15),.14,.063,paint,belly)
        if split or side == 1:
            x = side*(1.46 if twin else 1.18 if heavy else .42) if split else 0
            tip = x+side*.36 if fighter and split else x
            g.panel(m,(x,.14,rear-1.2),(x,.14,rear+.2),(tip,1.39,rear-.4),
                    (tip,1.39,rear+.14),.15,.064,paint,belly,True)
            if tip != x:
                tip -= side*.026
            cube(tip,1.28,rear-.1,.089,.082,.48,trim if red else IVORY)
    if heavy or jet or (twin and tier==2):
        count = (6 if red else 4) if heavy and jet else 4 if heavy and red and tier==2 else 2
        for sign in (-1,1):
            for idx in range(count//2):
                x = sign*((1.4+idx*1.12) if not fighter else .67)
                front = station-.4+abs(x)*sweep/5
                r = .28 if heavy else .32
                skin(x,0,[(front,r*.86,r*.86,0),(front+.12,r,r,0),(front+1,r,r,0),
                          (front+1.9,r*.68,r*.68,0)],paint,belly,8)
                if not compact:
                    skin(x,0,[(front-.02,r*.74,r*.74,0),(front,r*.74,r*.74,0)],TYRE,None,8)
                if not jet:
                    fan(x,front-.05,.64 if count==4 else .9)
    elif twin:
        fan(0,tail+.1,1)
    else:
        skin(0,0,[(nose-.04,width*.78,width*.82,0),(nose,width*.78,width*.82,0)],TYRE,None,12)
        fan(0,nose-.07,.9 if biplane else 1.13)
    if scout and not red and tier==3:
        cube(0,.84,.04,.22,1,.54,7)
        skin(0,1.38,[(-1.14,.14,.025,0),(-.75,.91,.095,0),(0,1.23,.13,0),
                     (.75,.91,.095,0),(1.14,.14,.025,0)],IVORY,7,10)
    # Roundels and trim on the upper surface, readable at mission scale.
    if not compact:
        for sign in (-1, 1):
            y = .73 if biplane else .23 if scout else -.13
            f = .58
            z = station+sweep*f+.34
            def badge(u, v):
                q = f+sign*u/5
                dist = z+v-station-sweep*q
                return (sign*5*f+u, y+.14*q+(.22-.14*q)*(.5-.3*dist/(chord+(tip_chord-chord)*q))+.009,z+v)
            for k in range(2):
                v = .13*k
                for direction in (-1,1):
                    m.quad(badge(0,v-.16),badge(.24*direction,v),badge(.24*direction,v+.07),
                           badge(0,v-.09),trim if red else IVORY,None,(0,1,0))
    anim = [g.SpinAnimation('prop_spin','Propeller',tuple(p.name for p in parts[1:]))] if parts else []
    return g.build_glb(f'ac_{team[:3]}_{role}_t{tier}',[g.Part('Body',g.scaled(m,scale)),*parts],anim)


def register(g, models):
    def blue_radar():
        base, dish, origin, _ = g.build_red_radar()
        return g.build_glb("gu_blu_radar", [g.Part("Base",base),g.Part("Turret",dish,origin)])
    models["assets/ground/blue/radar/gu_blu_radar.glb"] = blue_radar
    for name in ('base','bridge','dam','village','factory','airfield','depot','citadel'):
        biome = {'factory':'iron','citadel':'citadel'}.get(name,'border')
        models[f'assets/env/{biome}/landmarks/env_neu_{name}.glb'] = lambda n=name: ground(g,n)
    for team in SPANS:
        for role in ROLES:
            for tier in (1,2,3):
                path = f'assets/aircraft/{team}/{role}_t{tier}/ac_{team[:3]}_{role}_t{tier}.glb'
                models[path] = lambda t=team,r=role,k=tier: airframe(g,t,r,k)


def ground(g, name):
    """Reusable scenery. Coordinates use a ground-level origin; windows face the street."""
    import math
    m = g.Mesh()

    def box(*args):
        block(g, m, *args)

    def house(x, z, w, h, d, wall, roof):
        box(x,h/2,z,w,h,d,wall)
        box(x,.34,z,w+.14,.68,d+.14,SLATE)
        for side in (-1,1):
            edge = z+side*(d/2+.39)
            ridge = h+d*.36
            m.quad((x-w/2-.35,h,edge),(x+w/2+.35,h,edge),
                   (x+w/2+.35,ridge,z),(x-w/2-.35,ridge,z),roof,None,(0,1,side))
            end = x+side*w/2
            m.tri((end,h,z-d/2),(end,h,z+d/2),(end,ridge,z),wall,None,(side,0,0))
            box(x,1.3,z+side*d/2,1.45,2.6,.15,TIMBER)
            for floor in range(max(1,int(h/3))):
                for i in (-.34,-.19,.19,.34):
                    box(x+i*w,1.96+floor*3,z+side*d/2,1.12,1.27,.14,GLASS)
                    box(x+i*w,1.27+floor*3,z+side*d/2,1.29,.13,.28,STONE)
        box(x+w*.27,h+d*.25,z+.4,.94,d*.58,.97,TILE)

    def shed(x,z,colour):
        # Barrel-vault roof with raised steel ribs and a recessed opening.
        for j in range(12):
            a,b = math.pi*j/12, math.pi*(j+1)/12
            def arc(t,depth):
                return x+11*math.cos(t),3+9*math.sin(t),z+depth
            m.quad(arc(a,-13),arc(a,13),arc(b,13),arc(b,-13),
                   colour if j not in (4,7) else STONE,None,(math.cos(a),math.sin(a),0))
            for side in (-1,1):
                m.tri((x,3,z+side*13),arc(a,side*13),arc(b,side*13),colour,None,(0,0,side))
        box(x,1.5,z,22,3,26,colour)
        box(x,3.8,z-13,15,7.6,.23,TYRE)
        for side in (-1,1):
            box(x+side*7.7,3.95,z-13.2,.46,7.9,.46,IVORY)
            for j in range(6):
                box(x+side*11,2,z-10+j*4,.2,1,2.7,GLASS)
        box(x,7.8,z-13.2,15.8,.33,.41,IVORY)
        for j in range(5):
            box(x-6+j*3,7.47,z-13.19,.64,.22,.35,BRASS)

    if name in ('base','airfield','depot'):
        box(0,.01,0,70,.14,48,7)
        shed(-13,3,NAVY if name=='base' else WINE)
        if name == 'airfield':
            shed(12,3,WINE)
            box(29,9,3,5,18,5,STONE)
            box(29,17,3,8,3,8,GLASS)
            box(29,19,3,9,1,9,WINE)
            box(29,22,3,.18,6,.18,7)
            box(0,.02,-39,164,.18,30,SLATE)
            for j in range(-7,8):
                box(j*10,.14,-39,5,.05,.6,IVORY)
        else:
            house(8,-6,15,6,9,STONE,SLATE)
            for j in range(3):
                box(18+j*3,1,-13,2.6,2,2,TIMBER)
            if name=='depot':
                for x in (9,21):
                    for y,r,h,c in [(4,5,8,STONE),(8.5,5.1,1,WINE),(11,5,4,IVORY)]:
                        vertical(g,m,x,y,10,r,h,c)
            else:
                box(26,7,-4,.28,14,.28,6)
                box(28,13.4,-4,4,.78,.72,4)
                box(28,13.4,-4,1,.82,.77,IVORY)
    elif name == 'village':
        for x,z,w,h in [(-14,-9,10,4),(1,-7,11,6),(15,6,9,4),(-10,9,13,5)]:
            house(x,z,w,h,7,IVORY,TILE)
        for j in range(13):
            box(j*2-12,.8,17,.19,1.6,.19,TIMBER)
        for y in (.52,1.24):
            box(0,y,17,24,.15,.13,TIMBER)
    elif name == 'factory':
        for x in (-16,0,16):
            house(x,0,15,9,16,TILE,SLATE)
        for x in (-12,12):
            for i in range(8):
                vertical(g,m,x,2+i*4,11,2.1-.09*i,4,STONE if i in (5,7) else TILE)
    elif name == 'citadel':
        for level in range(3):
            box(0,5+level*10,0,62-level*16,10,44-level*10,STONE if level==0 else WINE)
            box(0,10+level*10,0,63-level*16,1,45-level*10,SLATE)
            for side in (-1,1):
                for j in range(-5,6):
                    box(j*(5-level),7+level*10,side*(22-level*5),1.2,2,.4,GLASS)
        for x in (-27,27):
            for z in (-17,17):
                vertical(g,m,x,10,z,6,20,STONE)
                vertical(g,m,x,20,z,6.6,2,WINE)
                for j in range(10):
                    box(x+5*math.sin(j*math.pi/5),22,z+5*math.cos(j*math.pi/5),1.8,2,1.8,STONE)
        box(0,35,0,.38,10,.38,7)
        box(3.2,38,0,6.4,3,.18,WINE)
    elif name in ('bridge','dam'):
        dam = name=='dam'
        h = 16 if dam else 8
        box(0,h,0,80,1,9,SLATE)
        for side in (-1,1):
            box(0,h+.84,side*4.4,80,1,.52,STONE)
        for i in range(-2,3):
            x = i*16
            box(x,h/2,0,3,h,10,STONE)
            box(x,h-.63,0,4,.8,10.5,IVORY)
            if i==2:
                break
            if dam:
                box(x+8,h/2,0,13,h,8,7)
                for j in range(9):
                    u=x+2+j*1.5
                    m.quad((u,h-3,-4.2),(u+1.48,h-3,-4.2),(u+1.48,0,-12),(u,0,-12),
                           FOAM if j%3==0 else 12,None,(0,1,-1))
            else:
                for j in range(16):
                    def arch(k):
                        a=math.pi*k/16
                        return x+8+6.53*math.cos(a),1.1+5.25*math.sin(a)
                    a,b=arch(j),arch(j+1)
                    for side in (-1,1):
                        z=side*4
                        m.quad((*a,z),(*b,z),(b[0],h,z),(a[0],h,z),STONE,None,(0,0,side))
                    m.quad((*a,-4),(*a,4),(*b,4),(*b,-4),7,None,(0,-1,0))
        if dam:
            house(40,0,14,18,13,STONE,TILE)
    else:
        raise ValueError(name)
    return g.build_glb('env_neu_'+name,[g.Part('Architecture',m)])


def vertical(g, mesh, x, y, z, radius, height, colour):
    """Rotate a capped loft from the Z axis onto the vertical axis."""
    part = g.Mesh()
    g.loft(part,[g.ring(t,radius,radius,16) for t in (-height/2,height/2)],colour,None)
    part.positions = [(x+a,y+c,z-b) for a,b,c in part.positions]
    part.normals = [(a,c,-b) for a,b,c in part.normals]
    g.merge(mesh,part)


def finish_ground(g, name, parts):
    """Apply faction paint, bodywork, scenery and broken silhouettes at export."""
    import math
    red = name.startswith('gu_red')
    paint = WINE if red else NAVY
    trim = 4 if red else IVORY
    m = parts[0].mesh
    def box(*args):
        block(g,m,*args)
    if name.endswith('_destroyed'):
        # Keep each wreck's original footprint; scatter charred, tilted panels on top.
        for j in range(9):
            x,z = 1.15*math.sin(j*2.4),1.64*math.cos(j*2.4)
            h = .46+.19*(j%4)
            m.tri((x-.62,.17,z-.52),(x+.58,.18,z-.29),(x+.16,h+.48,z+.43),
                  paint if j%3==0 else TYRE,None,(0,1,0))
            box(x,h*.5,z,.43,h,.52,SLATE if j%2 else TYRE)
        if 'truck' in name or 'tank' in name:
            for side in (-1,1):
                for z in (-2,0,1.75):
                    g.cylinder_x(m,(side*1.26,.39,z),.4,.33,9,TYRE)
            box(0,.81,-1.7,1.74,1.32,1.43,paint)
            box(0,1.26,-2.43,1.57,.34,.12,TYRE)
    elif 'truck' in name:
        front = -3.84 if red else -2.86
        start,end = (-1.68,4.16) if red else (-.72,2.6)
        for i,(u,v) in enumerate(m.uvs):
            if m.positions[i][2]>=start-.05 and (u,v)==g.palette_uv(0 if not red else 3):
                m.uvs[i]=g.palette_uv(SLATE if red else CANVAS)
        box(0,1.86,front,1.43,.57,.45,GLASS)
        box(0,1.87,front-.24,.08,.61,.09,6)
        box(0,1.13,front-.23,1.22,.55,.19,TYRE)
        for j in range(-4,5):
            box(j*.125,1.13,front-.34,.041,.5,.04,6)
        for side in (-1,1):
            box(side*.73,1.19,front-.2,.22,.25,.3,BRASS)
            box(side*.86,1.02,(start+end)/2,.39,.2,end-start,trim)
            for z in ((-2.7,1.6,3) if red else (-1.7,1.6)):
                g.cylinder_x(m,(side*1.2,.51,z),.28,.17,10,paint)
            for j in range(5):
                box(side*(1.45 if red else 1.06),1.87,start+j*(end-start)/4,.1,1.51,.1,TIMBER)
        box(0,.78,front-.28,1.97,.19,.26,7)
    elif 'tank' in name:
        for side in (-1,1):
            for z in ((-2.45,-1.5,-.5,.5,1.5,2.45) if red else (-2,0,2)):
                g.cylinder_x(m,(side*(2.21 if red else 1.56),.48,z),.35,.13,10,SLATE)
                g.cylinder_x(m,(side*(2.25 if red else 1.62),.48,z),.19,.12,8,paint)
            box(side*.81,1.07,-2.97,.25,.15,.22,BRASS)
            box(side*1.25,1.28,0,.18,.18,4.55,trim)
    elif 'radar' in name:
        # Concave dish on the existing swivel pivot.
        dish = g.Mesh()
        block(g,dish,0,.52,0,.34,1.4,.35,7)
        for j in range(24):
            def rim(k):
                a=k*math.pi/12
                return 2.1*math.cos(a),1.68+1.8*math.sin(a),-.81+.79*math.sin(a)
            for sign in (-1,1):
                dish.tri((0,1.3,0),rim(j),rim(j+1),STONE if sign<0 else paint,None,(0,0,sign))
        parts[1].mesh=dish
        for i in range(3):
            box(-1.78+i*.83,1.41,-1.63,.65,.68,.13,GLASS)
        box(-.8,2.21,0,3.1,.19,3.57,trim)
        if not red:
            m.uvs=[g.palette_uv(NAVY) if uv==g.palette_uv(3) else uv for uv in m.uvs]
    else:
        # A low retaining wall and hazard-coloured edging around the existing site.
        r=2.36 if 'aa' in name else 3.13
        for side in (-1,1):
            for j in range(9):
                box(side*r,.39,(j-4)*r*.225,.24,.63,.183*r,STONE if j%2 else 7)
            box(0,.22,side*r,2*r,.18,.18,BRASS)
