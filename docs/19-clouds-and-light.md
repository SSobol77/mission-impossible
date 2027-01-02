# 19. Clouds and light of the slim version (M8-99)

Scope: every map with generated land (docs/18), so campaign, dogfight, test flight and (M8-100) duels of the slim version on computers. The full version and Android do not create `CloudSky` and look as before.
Everything here is presentation: no value reaches the fixed tick, so records, replays and the pilots of the computer do not know the clouds.

## 1. Why not the global illumination of Godot

The slim version draws with OpenGL ("Compatibility"), so that it starts on old computers. SDFGI, VoxelGI, volumetric fog, compute shaders and TAA of Godot 4.8 need a renderer on
Vulkan, D3D12 or Metal, most of them Forward+. SDFGI also does not light clouds. What makes the reference pictures (sea of clouds, 4 km up) is scattering in air and clouds, and the light that
sky, clouds and ground send each other. Those are worked out here for open air. Not covered: light that jumps between single buildings.

## 2. Parts

| Part | Task |
|---|---|
| `CloudSkyDef`, `content/terrain/clouds.tres` | heights of the layers, share of clouds per weather, wind, colours of clear air |
| `CloudSky` | takes over the environment of the map, feeds the shaders each frame |
| `CloudLevel` | how much a computer spends, §5 |
| `env_neu_cloud_shape.png`, `env_neu_cloud_weather.png` | seamless 3D noise and the map of the clouds, from `tools/gen_cloud_noise.py` |
| `env_neu_cloud_field.gdshaderinc` | density of the lower clouds at a point |
| `env_neu_cloud_march.gdshader` | ray march in a small picture: sunlight, begin, mean distance, cover |
| `env_neu_cloud_keep.gdshader` | keeps that picture for the next frame, which moves it to its own view and mixes it in |
| `env_neu_cloud_view.gdshader` | puts the clouds into the scene by its depth |
| `env_neu_cloud_flat.gdshader` | the same clouds as one sheet, for old cards |
| `env_neu_cloud_upper.gdshaderinc` | the upper layer, shared by sky and clouds |
| `env_neu_sky.gdshader` | air, sun, upper layer; as radiance map the light of §4 |
| `env_neu_cloud_shadow.gdshaderinc` | shadow on ground, woods, vehicles, aircraft |

## 3. Clouds

- Lower layer 700 to 1700 m: flat undersides, round tops, gaps. The share of the sky with clouds is exact, because the map stores ranks: `R > 1 - share` is cloud. Missions fly below 300 m in
  clear air; a pilot can climb through the layer and on to 12 000 m.
- The sky gets the height of the eye and the drift in every frame as global parameter `sky_eye` (M8-103). As parameters of the material they renew the radiance map, so they were sent every 60 m only, and in a
  climb the upper clouds stood still and jumped about once a second.
- **The upper layer stands over the land (M8-105).** `sky_eye` held only the height of the eye, so the pattern flew along with the aircraft and nobody could ever reach those clouds. Now it holds the place too
  (`CloudSky.sky_eye`), and within 450 m of their height a pale mist surrounds the eye where the map has a cloud (`upper_mist`).
- Upper layer at 5200 m: thin. From below it is part of the sky, from above the shader of the lower clouds lays it over them and the ground (`upper_from_above`). Within 700 m it fades out, so an
  aircraft crosses it without an edge.
- High up the sky turns dark blue, the pale air at the horizon thins out slowly, and clouds are seen up to 72 km (`WideAir`, docs/18 §8).
- Light: Beer's law towards the sun, two lobes of scattering, three orders of multiple scattering (each weaker, less absorbed, less directed), darker thin rims away from the sun.
- Clouds hide what is behind them. A point inside a cloud is covered by its depth in it; the own aircraft stays visible in the thickest cloud. Smoke, fire and tracers are drawn after the clouds.
- The sheet that carries the picture goes along with the camera (M8-102). It stood at the middle of the map before, and whoever flew more than 16 km out and looked away from the map saw no clouds: the
  engine left the sheet out, because it was behind the camera.
- The round map leaves the clouds out (`CloudSky.LAYER`).
- Clouds hide aircraft from the eye only. Radar, markers and pilots of the computer see through them.

## 4. Light between sky, clouds and ground

`CloudSky.bounce` is the light from below: sun and sky on the ground, less the shadow of the clouds, times the colour of the land; above the clouds their white tops take its place. It is the
lower half of the radiance map, the sky is the upper one, so the belly of an aircraft is greenish low over meadows and bright over a sea of clouds. The map (32 pixels) is worked out again only when
the light has changed or the eye has climbed 60 m. Undersides of the clouds take the same ground light.

Haze hides the end of the land (docs/18 §4); above the clouds it lies lower and the land stands out clearer. Sun glints on the water of the generated land where no cloud stands before it.

Colours in shaders of the OpenGL renderer are as shown (sRGB), not light: work in light and end with `as_shown()`.

## 5. Levels of cost

| Level | Picture | Steps | Towards the sun | Who |
|---|---|---|---|---|
| FLAT | none, straight into the scene | 1 | 1 | OpenGL below 4.3, or too slow |
| LIGHT | 30 % of the window height, at most 432 lines | 72 | 3 | quality low |
| FULL | 50 %, at most 432 lines | 110 | 5 | quality medium |

Mean frame time above 42 ms over 5 s: one level down for the rest of the flight. `CLOUDS=flat|light|full` fixes a level for a comparison.
Not measured: cost on a real graphics card. The build machine has software OpenGL only.

## 6. Tools and tests

```bash
python3 tools/gen_cloud_noise.py [--check]    # noise and map of the clouds (numpy, Pillow)
KEYS_START="1500,2500,20,1050" KEYS="0+Equal 2+Down 3-Down" ... res://tools/capture_keys.tscn -- --slim   # a flight that starts inside a cloud (x, z, heading, height)
CLOUDS=full PROBE_VIEWS="4200,2000,-4200,120,-14" ... res://tools/probe_wide_land.tscn -- --slim          # still pictures
```

`tests/unit/mission/test_cloud_sky.gd`: definition, share of clouds, levels, light from below, weather, shadow code.
