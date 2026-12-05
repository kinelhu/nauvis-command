# Nauvis Command

A Factorio 2.1 + Space Age mod, in beta: real-time strategy in the manner of Command & Conquer. You have no character
and no factory. You build a base from a sidebar, capture oil derricks, harvest ore and fight an AI opponent under fog
of war, as one of two factions:

- **The Engineer** runs a company base: gun turrets, tesla coils, battle tanks and, late in the game, a nuclear missile.
- **Grubstake** is a mining outfit that hauls its ore by truck and fights with cheap, fast crews, buggies and a rocket
  storm.

The first release is skirmish only, on generated maps, against an AI that sees only what its units see and spends only
what it earns. Each side starts with its headquarters vehicle and a few men.

On the mod portal: <https://mods.factorio.com/mod/nauvis-command>. It needs Landing Party: Graphics and Communal
Comforts, which the game installs with it, and the art comes in three separate mods, `nauvis-command-graphics`,
`nauvis-command-graphics-infantry` and `nauvis-command-graphics-vehicles`.

## Use of AI

Claude (Anthropic) was used to write the mod's code, build its 3D models in Blender and make the trailer. The textures
are CC0 materials from ambientCG and Poly Haven; no image-generation model was used. The unit voices are the author's
own recordings, turned into lines by AI voice tools; the announcer is a text to speech voice (see `mod/CREDITS.md`).
The author designed the mod, playtested it and reviewed every change. Behaviour is verified by scripted headless test
games before each release.

## Layout

- `mod/`: the mod, its pictures included. For the portal it is split into four mods: `nauvis-command` (code, sounds,
  locale) and three for the pictures (each mod's `info.json` in `release/`), each under the portal's upload limit.

## License

MIT (`LICENSE`). Third-party assets and their licences are listed in `mod/CREDITS.md`.
