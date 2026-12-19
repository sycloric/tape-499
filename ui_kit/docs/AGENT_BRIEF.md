# Brief for UI worker agents (TAPE 499 / LIMINAL, Godot 4.8)

Read first: ui_kit/docs/STYLE.md (the art style), ui_kit/ui_style.gd (palette, fonts, helpers),
ui_kit/widgets/*.gd (OsdButton, OsdPanel, TapeSlider, OsdToggle, KeyCap). Use them; don't invent a new look.
The theme ui_kit/theme/osd_theme.tres is already set as the project theme.

Godot binary: /root/tools/Godot_v4.8-stable_linux.x86_64 (call it $G).
- Re-import after adding files/assets: `timeout 300 $G --headless --path . --import`
- Script errors check: watch for "SCRIPT ERROR" / "Parse Error" in any run output.
- Screenshot stand: `timeout 90 xvfb-run -a -s "-screen 0 1280x960x24" $G --path . --rendering-driver opengl3 --resolution 960x720 res://ui_kit/tools/shot.tscn -- --demo=<name> --out=<dir> --lang=en|ru`
  A demo is ui_kit/tools/demos/<name>.gd: `extends RefCounted` with `func run(s) -> void` (a coroutine) that
  builds UI under `s.root_ui` (or adds CanvasLayers to `s`), uses `await s.wait(sec)` and `await s.shot("name")`.
  `s.fake_bg()` draws a game-like backdrop. See ui_kit/tools/demos/widgets.gd. Autoloads Settings/Audio/Game exist.
- Real game screenshots: `... --path . --rendering-driver opengl3 --resolution 960x720 -- --capture=<dir> --only=menu|game|quick` (tools/capture_driver.gd).
- Look at your PNGs with the Read tool and iterate until they look polished. Test EN and RU (RU is ~30% longer).

Hard rules
- Base frame is 4:3, 960x720, window stretch mode "viewport" + aspect "keep". Keep 48 px safe margins.
  VHS OSD (layer 60) owns: top-left REC (48,36), top-right SP (830,36), bottom-left counter (48,660),
  bottom-right clock (640-912, 630-690). Don't put HUD there.
- No text may overflow its box: use autowrap with fixed widths, or clip + ellipsis, or shrink font.
- Keep the PUBLIC API of any existing script you replace: same class_name, same public methods, signals,
  properties and constructor behaviour, because scripts/game.gd and others call them. Read the callers (grep).
- New UI text: add keys to ui_kit/localization/ui_strings.csv (keys,en,ru) — call UIStyle.ensure_strings() before tr().
  Only append rows; other agents append too, so add your rows in one go at the end with a small script that
  re-reads the file just before writing. Never remove rows.
- Icons: UIStyle.icon(id) loads ui_kit/icons/<id>.svg; another agent is drawing them right now, so the file may be
  missing — always handle null (draw nothing or a simple fallback). Icon ids: lockpick battery vitamins nvg
  flashlight flashlight_pro key coin health stamina door save note fuse lever hide eye skull gear sound keyboard
  globe play rewind stop eject pause lock unlock warning bag shop draft echo rage zone.
- Sounds only through UIStyle.sfx("hover"|"click"|"back"|"confirm"|"error"|"toggle"|"open"|"close"|"tick"|"buy").
- Animations with Tweens / _process; no external assets except what is in the project; no AI images.
- Comments in Russian like the rest of the project (short, clear). GDScript static typing like the existing code.
- Work ONLY in your own project copy (path given in your task). Edit only the files your task names
  (plus your own demos and appended csv rows). Do not touch ui_kit/ui_style.gd or ui_kit/widgets/* —
  if you need a helper, put it in your own file. If you find a real bug in them, describe it in your final report.
- Do not call any mcp__hearthbot__ tools. Do not install anything or download anything.
- Final report (your last message): list of files you created/changed, what each screen does, public API notes,
  how you tested, screenshot paths, known issues.
