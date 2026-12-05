# Nyx Freeplay

State: `source/states/NyxFreeplayState.hx` (replaces the classic freeplay; it can be turned off in
Options > Mobile Settings > "Nyx Freeplay").

## Controls
- Touch: swipe the list, tap a song to select it, tap it again (or PLAY) to start. Tap `< >` to change the difficulty / mix.
- Tap the section label (top right) or NEXT SECTION to jump to the next week.
- Tap the character button (bottom left) to pick who you play as.
- Keyboard / controller: UP/DOWN song, LEFT/RIGHT difficulty, Q/E mix, TAB character, PAGEUP/PAGEDOWN section, ACCEPT play, CTRL modifiers, RESET reset score.

## Sections
The list is grouped by mod, and inside each mod by week. The base game goes first. If the base game
has no weeks, the list simply starts with the mods (only enabled mods with `weeks/*.json` show up).

## Mixes (V-Slice style)
Create `data/<song>/mixes.json` (in the base game or inside the mod):

```json
{
  "mixes": [
    { "id": "pico", "name": "Pico Mix", "suffix": "-pico", "player": "pico-playable", "icon": "pico" }
  ]
}
```

- Charts of the mix: `data/<song>/<song>-pico.json`, `data/<song>/<song>-pico-hard.json`, ...
- `player` (optional): character used in that mix. `icon` (optional): icon shown for the mix.
- Every mix keeps its own score.
- If you just want a separate entry, add it as another song in a week, no mixes.json needed.

## Playable characters
Any character of the base game, global mods, `mods/characters` or the mod of the song shows up in the
selector when its json has one of these:

```json
{ "playable": true }          // explicit
{ "_editor_isPlayer": true }  // what the Character Editor saves for player characters
```
`"playable": false` hides it. `bf` is always there. Dead / holding variants are hidden unless they say `"playable": true`.
The selected character replaces `player1` of the chart. "DEFAULT" uses the character of the chart.
