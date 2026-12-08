# Dial In

A bean-to-cup coffee game made in Godot 4. Take one coffee through four stations, then taste what you made.

**Play in your browser:** https://jaigod.github.io/dial-in/

| Station | What you do | The real coffee idea behind it |
| --- | --- | --- |
| **Sort** | Flick defective beans off a speeding belt | Green grading: full black, full sour, broken, insect damage, shell |
| **Roast** | Ride the gas so your curve stays in the target band, then drop | Heat lags, beans yellow at 150 C, first crack at 196 C, development time 20 to 25% |
| **Pull** | Find the hidden grind in three shots and stop each at 36 g | Dialing in: 18 g in, 36 g out, 25 to 30 s; sour means finer, bitter means coarser |
| **Pour** | Pour a heart, a tulip and a rosetta before the pitcher runs dry | Slow pours pool wide, fast pours cut thin |

Play one station to practise, or **work a full shift**: all four in order, ending on a cupping card scored on the 100-point scale where 80 is specialty grade.

## Controls

| Station | Controls |
| --- | --- |
| Sort | Left click a bean to reject it |
| Roast | W / S (or drag the gas bar, or mouse wheel) for gas, Space to drop |
| Pull | A / D for grind, Space to start and stop the pump |
| Pour | Hold left mouse to pour, Space to finish the cup |

## Project layout

```
project.godot            Godot 4.4 project (GL Compatibility renderer, 1280x720)
scenes/                  main_menu, shift_summary, stations/{sort,roast,pull,pour}
scripts/core/            autoloads: save.gd, audio.gd, game.gd; style.gd (palette, fonts, drawings)
scripts/stations/        station.gd (shared frame) and one script per station
scripts/ui/              backdrop.gd, main_menu.gd, shift_summary.gd
assets/                  fonts, music, icon
docs/                    web export served by GitHub Pages
```

How it fits together:

- `Station` (scripts/stations/station.gd) owns everything stations share: briefing card, countdown, top bar, screen shake, floating feedback, result card and saving. A minigame overrides a handful of hooks (`_setup`, `_tick`, `_draw_stage`, `_pointer`, `_key`) and nothing else.
- `Style` holds the palette, fonts, button factory and every shared vector drawing. All art is drawn in code, so there are no sprite files.
- `Audio` synthesizes the sound effects at start-up (noise bursts and short tones) and plays the music track.
- `Save` writes best scores, play counts and volume settings to `user://dial_in_save.cfg` (IndexedDB in the browser).
- `Game` holds the station order, the shift flow and the fade transition.

## Run and export

Open the folder in Godot 4.4 or newer and press F5. Export presets for Web and Windows are included; the web build in `docs/` was exported with the single-threaded Web template, so it runs on GitHub Pages without special headers.

## Credits

Game design, code and art by Jaineil Rana. Part of [The Coffee Collection](https://github.com/JaiGod/coffee-collection).

- Music: "Lobby Time" and "Bossa Antigua" Kevin MacLeod (incompetech.com). Licensed under Creative Commons: By Attribution 4.0. https://creativecommons.org/licenses/by/4.0/
- Fonts: Fraunces, Inter and DM Mono, each under the SIL Open Font License (texts in `assets/fonts/`).
- Engine: Godot Engine (MIT).
