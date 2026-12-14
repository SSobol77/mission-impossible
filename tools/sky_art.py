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
    for team in SPANS:
        for role in ROLES:
            for tier in (1,2,3):
                path = f'assets/aircraft/{team}/{role}_t{tier}/ac_{team[:3]}_{role}_t{tier}.glb'
                models[path] = lambda t=team,r=role,k=tier: airframe(g,t,r,k)
