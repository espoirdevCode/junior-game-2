# GoDNA

Copyright (c) 2026 Daniel Hunter Drury. All rights reserved.

Bring Unreal Engine MetaHuman characters into Godot 4.5+, without Blender.

**Documentation: https://godna.danikakes.workers.dev**

## What it does

GoDNA comes in three editions: GoDNA Lite (free), GoDNA Standard and GoDNA Pro. Each feature below lists the
editions that have it; the Unreal exporter is the same free plugin for all of them. Editions:
https://godna.danikakes.workers.dev/editions/

| Feature | Lite (free) | Standard | Pro |
|---|:---:|:---:|:---:|
| **Imports MetaHumans like any model.** A character exported with the free GoDNA Human Exporter for Unreal is a `.gdna` file that imports through Godot's normal pipeline. | ✓ | ✓ | ✓ |
| **One skeleton, ready to retarget.** About 1,200 bones become 103 with Godot's humanoid names, so Mixamo, UE5 Mannequin and MetaHuman animations play through Godot's own retargeting. | ✓ | ✓ | ✓ |
| **Body, clothes and hair cards** skinned to that skeleton, with twist bones that keep wrists and forearms from pinching. | ✓ | ✓ | ✓ |
| **Eyes and head.** Real eye bones turned by the eye driver, and a head driver on top of animations. | ✓ | ✓ | ✓ |
| **No native code at runtime.** The importer runs only in the editor; characters run on GDScript, so exported games work on every platform Godot supports. | ✓ | ✓ | ✓ |
| **Standard materials.** Godot's StandardMaterial3D with the exported textures, and a light hair-card shader. No subsurface scattering or eye refraction. | ✓ | | |
| **Shaders.** Skin (subsurface scattering, detail, cavity), eye, teeth, hair-card and cloth shaders, set up from the Unreal materials on import. | | ✓ | ✓ |
| **Face.** ARKit blend shapes baked from Unreal's face rig, on the face, teeth, eyelashes and face hair, so brows and beards follow expressions. | | | ✓ |
| **GoDNA tab.** An editor tab to import and look at characters, with studio lights, graphics presets and camera views. | ✓ | ✓ | ✓ |
| **Pack animations, edit materials.** Pack body and face animations into a character (retargeting FBX and glTF clips) and tune its shaders: Standard's Animations and Materials tabs, Pro's studios below. | | ✓ | ✓ |
| **Studios.** Body Studio, Character Animations, and Groom, Outfit and Skin Studio for every shader setting, with a preview timeline. | | | ✓ |
| **Face Studio.** Live face capture from Live Link Face (iPhone), MeowFace (Android), FoxyFace (webcam) or VMC apps, recording takes, tracking calibration. | | | ✓ |
| **Face capture in games.** Drive characters live from the same apps at runtime. | | | ✓ |
| **Animation Combiner.** Body clips and face takes on one timeline, baked and packed into the character. | | | ✓ |

## Getting started

1. Install the GoDNA Human Exporter in Unreal Engine (5.6+) and export a MetaHuman Creator character.
2. Copy this `addons/godna/` folder into your Godot project.
3. Enable **GoDNA** in *Project > Project Settings > Plugins*, then in the GoDNA tab (**GoDNA Pro**, **GoDNA
   Standard** or **GoDNA Lite**, after your edition) open the **Characters** drawer, click **Import Character...**
   and pick the exported `.gdna`. Or copy the export folder into your project; the `.gdna` imports like any model.
   With GoDNA Lite, products you ship credit GoDNA (`LICENSE.md` section 4).

Step-by-step guides:

- Installation: https://godna.danikakes.workers.dev/getting-started/installation/
- Your first character: https://godna.danikakes.workers.dev/getting-started/first-character/

## License

GoDNA is commercial software, licensed (not sold) under the GoDNA License Agreement in `LICENSE.md` in this folder.
The agreement covers all three editions (the free GoDNA Lite, GoDNA Standard, GoDNA Pro); your license is
for the edition you bought, or for GoDNA Lite if you got it free.
**Using, copying, modifying or distributing GoDNA, or any part of it, needs a license** bought from the author or a
store the author sells it through (GoDNA Lite: downloaded from the author or a store the author distributes it
through). GoDNA Lite is free but not open source: products made with it must credit GoDNA, and it may not be
modified or redistributed (`LICENSE.md` section 4). With a license you can use GoDNA in any number of projects and
ship games and apps made with it, royalty-free. You may not share, resell or give away GoDNA, or sell anything that
contains or is based on it. `LICENSE.md` is the binding text; the summary, with links to Epic's terms for MetaHuman characters, is at
https://godna.danikakes.workers.dev/reference/license/

The GoDNA Human Exporter for Unreal is a separate, free download on Fab under Fab's End User License Agreement.

GoDNA contains no MetaHuman or Unreal Engine content. The characters you export stay under Epic's MetaHuman and
Unreal Engine license terms, and you are responsible for following them.

## Third-party notices

GoDNA includes ufbx and godot-cpp (MIT), icons from at-icons (MIT), a gear icon from Pepicons (CC BY 4.0), and a few
CC0 or public-domain icons. Their notices are in `THIRD_PARTY_NOTICES.md` and `icons/LICENSE-at-icons.txt`.

## Trademarks

MetaHuman, Unreal Engine and Live Link Face are trademarks of Epic Games, Inc. Godot is a trademark of the Godot
Foundation; GoDNA is an addon made for the Godot Engine. ARKit is a trademark of Apple Inc. Mixamo is a trademark of
Adobe Inc. Other product names are trademarks of their owners. GoDNA is not affiliated with or endorsed by any of
them, nor by the makers of the face-tracking apps it can receive from.
