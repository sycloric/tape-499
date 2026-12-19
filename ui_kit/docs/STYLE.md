# TAPE 499 — UI art style "NIGHT SHIFT OSD"

The whole interface looks like the on-screen display of a cheap 90s camcorder /
VCR that recorded someone walking through endless rooms. Everything is a
"tape overlay": thin bone-white monospace text, viewfinder corner brackets,
tape counters, chapter codes, amber sodium-lamp highlight. Nothing is a plain
rounded box.

## Palette (UIStyle.*)
| name | rgb | use |
|---|---|---|
| BONE   | #EDE3C7 (0.93,0.89,0.78) | main text, outlines |
| BONE_DIM | #A39C86 (0.64,0.61,0.53) | secondary text |
| MILDEW | #5E5A4A (0.37,0.35,0.29) | disabled, empty segments |
| AMBER  | #FFB547 (1.00,0.71,0.28) | the ONE accent: hover bars, selection, brackets |
| AMBER_DEEP | #C9731E (0.79,0.45,0.12) | amber shadow / pressed |
| SIGNAL_RED | #F0402E (0.94,0.25,0.18) | danger, health low, death |
| PHOSPHOR | #7CF29A (0.49,0.95,0.60) | success only (pick ok, saved, bought) |
| INK    | #0B0A08 (0.043,0.039,0.031) | panel fill at 0.86–0.94 alpha |
| CYAN_SPLIT | (0.2,0.75,1.0) + RED_SPLIT (1.0,0.2,0.15) | chromatic aberration ghosts at ~0.35 alpha |

Rule: amber marks "what you can act on now". Red only for danger. Green only for success.

## Type
- Headings / buttons: Oswald Variable (wght 500–650), UPPERCASE, letter spacing +2..+4.
- OSD / numbers / small labels / body: IBM Plex Mono (Regular, SemiBold).
- Notes (handwritten papers): Caveat Variable.
- Pixel accents only for big title cards: Press Start 2P (already in project).
All four have Cyrillic.

## Shapes & motifs
1. Viewfinder brackets: L-corners (len 10–18 px, 2 px) at panel corners, amber or bone.
2. Chapter codes: every menu row is numbered like a VCR menu: `01  NEW GAME`, tabs `A1 GRAPHICS`.
3. Tape counters: values shown as zero-padded mono digits (`DOOR 042`, `070%`, `₵ 0135`).
4. Segmented bars: health/stamina/sliders/durability are rows of thin segments (like a
   camcorder battery meter), never smooth pills.
5. Tracking tear: on hover/appear, text gets a 1–2 frame horizontal RGB split + slice offset.
6. Panels: INK fill 0.9, 1 px BONE border at 0.16 alpha, brackets, a 22 px header strip with a
   chapter code left (`CH-02 ▸ SETTINGS`) and a running timecode right. Scanline texture inside at 4% alpha.
7. Chamfered slots: inventory/hotbar slots are squares with one cut corner (top-left) and a tiny number tab.

## Motion (all tweens, ease out expo/cubic)
- Panel open: CRT power-on — scale.y 0.02→1 over 0.18 s, then brackets slide from centre to corners 0.22 s, content fades 0.15 s.
- Panel close: reverse, 0.14 s.
- Button hover: amber bar wipes in left→right 0.12 s, text turns INK, caret `▶` slides in from -8 px, 1-frame RGB split. Unhover: bar wipes out 0.10 s.
- Press: bar flashes BONE for 0.06 s, text shifts +2 px.
- Value change: digits roll (count) instead of jumping.
- Toasts: slide in from left with tape "click", sit 2.2 s, dissolve with scanline wipe.

## Sound hooks
UIStyle.sfx(kind): hover, click, back, confirm, error, toggle, open, close, tick, buy.
Maps to Audio.ui()/Audio.play_2d() if those exist; silently does nothing otherwise.

## Layout rules (4:3, base 960×720)
- Keep 48 px safe margin; VHS OSD owns these spots: top-left (REC), top-right (SP),
  bottom-left (tape counter 48,660), bottom-right (clock 640–912 × 630–690). HUD avoids them.
- Every label that can hold translated text uses autowrap or clip+ellipsis and a fixed max width;
  RU strings run ~30% longer than EN — design for RU width.
- Anchor-based layout (not hard pixel positions) so any resolution/stretch works.
