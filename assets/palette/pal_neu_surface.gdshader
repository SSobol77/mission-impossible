shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

uniform sampler2D palette : source_color, filter_nearest, repeat_disable;
uniform float detail_strength : hint_range(0.0, 1.0) = 1.0;
// Red paint becomes the autumn camouflage of the Red clans (aircraft only, pal_neu_material_autumn.tres).
uniform float autumn_paint : hint_range(0.0, 1.0) = 0.0;
// Blue paint becomes the winter camouflage of the Blue clans (aircraft only, pal_neu_material_winter.tres).
uniform float winter_paint : hint_range(0.0, 1.0) = 0.0;
#include "res://assets/palette/pal_neu_paint.gdshaderinc"
#include "res://assets/env/shared/water/env_neu_water.gdshaderinc"
#include "res://assets/env/shared/terrain/env_neu_ground_detail.gdshaderinc"
varying vec3 rest_position;
varying vec3 rest_normal;
varying float tree_phase;

void vertex() {
    // Anchor foliage variation to the instance transform, not the camera.
    tree_phase = fract(dot(MODEL_MATRIX[3].xz, vec2(0.03841,0.07367)));
    rest_position = VERTEX;
    if (floor(UV.x*16.0)==15.0 && floor(UV.y*16.0)==1.0) {
        float crown = smoothstep(2.5,13.4,VERTEX.y);
        VERTEX.xz *= 0.84+0.38*tree_phase;
        VERTEX.y *= 1.0-0.18*tree_phase;
        VERTEX.x += crown*0.17*sin(1.47*TIME+6.28*tree_phase+0.28*VERTEX.y);
    }
    rest_normal = NORMAL;
}

// All distances are in model metres. Map chunks share the same absolute origin.
float seed2(vec2 p) {
    vec3 q = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973));
    q += dot(q, q.yzx + 33.33);
    return fract((q.x + q.y) * q.z);
}

float grain2(vec2 p) {
    vec2 i = floor(p);
    vec2 t = fract(p);
    t = t * t * (3.0 - 2.0 * t);
    return mix(mix(seed2(i), seed2(i + vec2(1.0,0.0)), t.x),
               mix(seed2(i + vec2(0.0,1.0)), seed2(i + vec2(1.0)), t.x), t.y);
}

float stroke(float d, float radius, float px) {
    return 1.0 - smoothstep(max(0.0, radius - px), radius + px, d);
}

// Fields, meadows, lanes and hedges of the border country; `lean` is the sideways lean of the normal.
vec3 farmland(vec3 p, float px, out vec2 lean) {
    vec2 xz = p.xz;
    GroundLook look = ground_look(xz);
    float river = 350.0 * sin(p.z / 800.0) + 150.0 * sin(p.z / 310.0 + 1.3);
    float bank = abs(p.x - river);
    float broad = grain2(xz * 0.008);
    vec2 field = mat2(vec2(0.94,0.34),vec2(-0.34,0.94)) * xz;
    field += vec2(63.0 * broad, 42.0 * grain2(xz * 0.005));
    float lane = abs(fract((field.y+70.0)/515.0)-0.5)*515.0;
    float row = floor(field.y / 152.0);
    vec2 size_m = vec2(120.0 + 185.0 * seed2(vec2(row, 3.0)), 152.0);
    field.x += 174.0 * seed2(vec2(row, 7.0));
    vec2 id = floor(field / size_m);
    float kind = seed2(id);
    float tone = seed2(id + 31.0);
    vec2 edge = abs(fract(field / size_m + 0.5) - 0.5) * size_m;
    // Ploughmen do not follow a ruler: the edge of a field wanders a little.
    float margin = min(edge.x, edge.y) + (look.drift - 0.5) * 7.0;
    bool ploughed = kind > 0.86;
    vec3 crop = mix(vec3(0.098,0.146,0.032), vec3(0.205,0.236,0.062), smoothstep(0.0,0.5,kind));
    crop = mix(crop, vec3(0.400,0.268,0.094), smoothstep(0.52,0.72,kind));
    if (ploughed) { crop = vec3(0.196,0.146,0.100); }
    crop *= mix(vec3(0.80,0.86,0.82), vec3(1.16,1.08,1.02), tone);
    // Drill rows and tramlines of the tractor; both fade out before they become finer than a pixel.
    float furrow = tone > 0.5 ? field.y : field.x;
    float rows = cos(furrow * 2.1) * (1.0-smoothstep(0.35,1.3,px));
    float tracks = stroke(abs(fract(furrow/21.0)-0.5)*21.0, 0.8, px) * (1.0-smoothstep(1.2,5.0,px));
    float cover = ploughed ? look.soil : mix(1.0, look.grass, 0.62) * mix(1.0, look.soil, 0.25);
    crop *= cover * (1.0 + 0.11 * rows) * (1.0 - 0.3 * tracks);
    // Damp hollows and thin spots.
    crop *= 0.90 + 0.40 * look.drift;
    // Pasture instead of a crop on every sixth parcel.
    if (tone > 0.84 && !ploughed) { crop = mix(vec3(0.084,0.124,0.036), vec3(0.186,0.194,0.072), look.drift) * look.grass; }
    lean = look.soft_lean * (ploughed ? 1.2 : 0.8);
    // Rough grass and hedges between the fields.
    vec3 meadow_look = mix(vec3(0.084,0.124,0.036), vec3(0.186,0.194,0.072), clamp(look.broad*1.5-0.25,0.0,1.0)) * look.grass;
    float verge = stroke(margin, 4.6, max(px, 0.9));
    crop = mix(crop, meadow_look, verge);
    float hedge = step(0.42, tone) * stroke(margin, 1.7 + 1.5 * (look.grass - 1.0), max(px, 0.35));
    crop = mix(crop, vec3(0.030,0.050,0.016) * (0.4 + 0.6 * look.grass), hedge * 0.9);
    float dirt = stroke(lane, 3.4 + (look.soil - 1.0), max(px, 0.4));
    float ruts = stroke(abs(lane - 1.3), 0.45, px) * (1.0-smoothstep(0.5,2.0,px));
    crop = mix(crop, vec3(0.315,0.232,0.138) * (0.45 + 0.55 * look.soil) * (1.0 - 0.25 * ruts), dirt);
    float meadow = 1.0-smoothstep(92.0,146.0,bank+34.0*broad+22.0*(look.drift-0.5));
    crop = mix(crop, meadow_look, meadow);
    crop = mix(crop, vec3(0.216,0.170,0.098) * look.soil, 1.0-smoothstep(44.0,64.0,bank+18.0*look.drift));
    crop *= mix(vec3(0.86,0.90,0.84), vec3(1.14,1.08,0.98), look.broad);
    return ground_wooded(crop, ground_shade(xz), look.soil);
}

// A shared upward normal keeps light continuous where the two meshes intersect.
float wet_surface(vec3 p, int slot, int shade) {
    if (slot==12 || slot==13 || slot==9 || (slot==8 && shade!=2) || (slot==10 && shade==1) || slot==11) {
        float river_x = 350.0*sin(p.z/800.0) + 150.0*sin(p.z/310.0+1.3);
        return 1.0-smoothstep(51.0,62.0,abs(p.x-river_x));
    }
    return 0.0;
}

// Water of the river valley (M8-70): current along +Z, following the bends.
vec4 river_water(vec2 st, float shore, float clock_s, float px, out vec3 up) {
    float bend = 0.4375*cos(st.y/800.0) + 0.4839*cos(st.y/310.0+1.3);
    vec2 flow = normalize(vec2(bend,1.0));
    return water_look(st,flow,-shore,smoothstep(0.0,34.0,-shore),0.0,vec3(0.055,0.120,0.092),vec3(0.008,0.034,0.046),clock_s,px,up);
}

// RGB is linear albedo; alpha carries roughness. `bump` is a change of the normal, or, on water, `water_up` the normal.
vec4 surface_finish(vec3 p, vec3 n, vec3 base, int slot, int shade, float px, float clock_s, float fresnel, float phase, out vec3 bump, out vec3 water_up) {
    bump = vec3(0.0);
    water_up = vec3(0.0);
    // Spillways are local sloped surfaces, independent of valley coordinates.
    if ((slot==12 || slot==30) && p.y>=0.0) {
        float stream = grain2(vec2(p.x*3.2,p.y*0.32+clock_s*1.74));
        float mist = smoothstep(0.55,0.94,stream+0.38*(1.0-smoothstep(0.0,3.0,p.y)));
        return vec4(mix(vec3(0.04,0.174,0.235),vec3(0.74,0.84,0.88),mist+0.035),0.29);
    }
    bool terrain = (slot==8 && shade!=2) || slot==9 || (slot==10 && shade==1) || (slot==11 && n.y>0.85);
    if (terrain || slot==12 || slot==13) {
        // Evaluate both meshes in the same river coordinates, even where
        // a coarse shoreline triangle intersects the flat water surface.
        vec2 st = p.xz;
        float center_x = 350.0*sin(st.y/800.0) + 150.0*sin(st.y/310.0+1.3);
        float dist = abs(st.x-center_x);
        vec2 lean;
        if (dist>72.0 && terrain) {
            vec3 land = farmland(p,px,lean);
            bump = vec3(lean.x,0.0,lean.y);
            return vec4(land,0.94);
        }
        float bank_noise = grain2(st*0.066);
        float shore = dist-50.0 + (bank_noise-0.5)*5.0;
        vec4 water = shore<1.3 ? river_water(st,shore,clock_s,px,water_up) : vec4(0.0);
        if (shore < -1.0) { return water; }
        vec3 sand = vec3(0.208,0.153,0.074)*(0.6+0.72*bank_noise);
        vec3 bank = mix(sand,farmland(p,px,lean),smoothstep(1.0,9.0,shore));
        float dry = smoothstep(-1.0,1.3,shore);
        water_up = mix(water_up,vec3(0.0,1.0,0.0),dry);
        // Wet sand at the edge.
        bank *= mix(0.5,1.0,smoothstep(0.0,4.0,shore));
        return vec4(mix(water.rgb,bank,dry),mix(water.a,0.94,dry));
    }
    vec3 an = abs(n);
    vec2 q = an.y>max(an.x,an.z) ? p.xz : (an.x>an.z ? p.zy : p.xy);
    float near_detail = 1.0-smoothstep(0.02,0.16,px);
    float grit = grain2(q*3.1);
    float patina = grain2(q*0.64);
    float fine = near_detail*(grain2(q*52.0)-0.5);
    vec3 tint = base * (0.90+0.16*patina+0.09*grit+0.13*fine);
    float rough = 0.71;
    if (slot==31) {
        float fleck = grain2(q*1.14 + phase*15.0);
        float leaves = (grit-0.5)*(1.0-smoothstep(0.13,0.7,px));
        float warmth = smoothstep(0.47,0.92,phase+0.13*(fleck-0.5));
        vec3 summer = mix(vec3(0.024,0.082,0.018),vec3(0.108,0.189,0.035),phase*1.4);
        vec3 autumn = mix(vec3(0.275,0.083,0.012),vec3(0.58,0.32,0.032),patina);
        vec3 canopy = mix(summer,autumn,warmth);
        float occlusion = 0.38+0.74*smoothstep(2.5,11.0,p.y);
        return vec4(canopy*occlusion*(0.78+0.45*fleck+0.44*leaves),0.88);
    }
    if (shade>=6) {
        tint = mix(tint*0.54,vec3(0.198,0.064,0.024),smoothstep(0.47,0.86,grit*patina+fine*0.21));
        rough = 0.96;
    } else if (slot==21) {
        float glint = smoothstep(0.975,1.0,cos(2.6*q.x+5.1*q.y))*near_detail;
        tint = mix(vec3(0.012,0.035,0.054),vec3(0.19,0.395,0.57),clamp(0.15+0.49*n.y+fresnel,0.0,1.0));
        tint += vec3(0.19,0.225,0.26)*glint;
        rough = 0.13;
    } else if (slot==8 || slot==31 || slot==11 || slot==10 || slot==29) {
        tint *= 0.67+grit*0.58+fine*0.32;
        if (slot==8 || slot==31) {
            tint = mix(tint,vec3(0.324,0.201,0.028),smoothstep(0.53,0.92,patina)*0.83);
            tint *= 0.63+0.44*smoothstep(0.0,9.0,p.y);
        }
        rough = 0.92;
    } else if (slot==27 || slot==28 || slot==26) {
        vec2 unit_m = slot==27 ? vec2(0.31,0.23) : vec2(1.16,0.51);
        vec2 grid = q/unit_m;
        grid.x += mod(floor(grid.y),2.0)*0.5;
        vec2 d = abs(fract(grid+0.5)-0.5)*unit_m;
        float grout = stroke(min(d.x,d.y),0.016,px);
        tint *= 0.78+0.41*seed2(floor(grid));
        tint *= 1.0-0.44*grout*(1.0-smoothstep(0.05,0.34,px));
        rough = 0.89;
    } else if (slot==25 || slot==22) {
        float fold = cos(q.x*(slot==25 ? 13.0 : 85.0));
        tint *= 0.91 + 0.13*fold*near_detail+0.20*fine;
        rough = 0.92;
    } else {
        if (slot==0 || slot==20) { tint *= vec3(0.72,0.75,0.81); }
        if (slot==3 || slot==23) { tint = mix(tint*vec3(0.81,0.65,0.64),paint_shown(autumn_camouflage(p,n,1.0)),autumn_paint); }
        if (slot==5) { tint = mix(tint,paint_shown(autumn_belly(p,n)),autumn_paint); }
        if (slot==1) { tint = mix(tint,vec3(0.79,0.69,0.49),0.88); }
        if (slot==0 || slot==20) { tint = mix(tint,paint_shown(winter_camouflage(p,n,1.0,px)),winter_paint); }
        if (slot==2) { tint = mix(tint,paint_shown(mix(vec3(0.044,0.071,0.112),vec3(0.340,0.415,0.500),smoothstep(0.1,0.6,-n.y))),winter_paint); }
        if (slot==1) { tint = mix(tint,paint_shown(vec3(0.700,0.750,0.800)),winter_paint); }
        if (slot==19) { tint = mix(tint,paint_shown(mix(vec3(0.340,0.415,0.500),vec3(0.700,0.750,0.800),smoothstep(-0.08,0.0,n.y))),winter_paint); }
        Paint metal = painted_metal(p,n,tint,px);
        tint = metal.tint;
        rough = metal.rough;
        bump = metal.bump;
    }
    return vec4(tint,rough);
}

void fragment() {
    vec2 cell = floor(UV*16.0);
    int slot = int(cell.x+16.0*mod(cell.y,2.0));
    int shade = int(floor(cell.y*0.5));
    vec3 paint = texture(palette,UV).rgb;
    float px = max(0.0001,length(fwidth(rest_position))*0.5);
    float wet = wet_surface(rest_position,slot,shade);
    vec3 surface_up = (VIEW_MATRIX * vec4(0.0,1.0,0.0,0.0)).xyz;
    NORMAL = normalize(mix(NORMAL,surface_up,wet));
    float rim = pow(1.0-clamp(dot(NORMAL,VIEW),0.0,1.0),4.0);
    vec3 bump;
    vec3 water_up;
    vec4 result = surface_finish(rest_position, normalize(rest_normal), paint, slot, shade, px, TIME, rim, tree_phase, bump, water_up);
    if (water_up != vec3(0.0)) {
        NORMAL = normalize(mix(surface_up,(VIEW_MATRIX * vec4(water_up,0.0)).xyz,detail_strength));
    }
    if (bump != vec3(0.0)) {
        NORMAL = normalize(NORMAL + (VIEW_MATRIX * MODEL_MATRIX * vec4(bump,0.0)).xyz * detail_strength);
        vec3 mirrored = (INV_VIEW_MATRIX * vec4(reflect(-VIEW,NORMAL),0.0)).xyz;
        // Only painted metal shines; the relief of the fields does not.
        if (slot < 8 || slot > 11) {
            EMISSION = lacquer_shine(mirrored, clamp(dot(NORMAL,VIEW),0.0,1.0), result.a) * detail_strength;
        }
    }
    ALBEDO = mix(paint,result.rgb,detail_strength);
    ROUGHNESS = mix(0.85,result.a,detail_strength);
    METALLIC = ((slot==6 || slot==7 || slot==24) ? 0.64 : 0.0)*detail_strength;
}
