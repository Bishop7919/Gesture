# Gesture

An emote wheel addon for **WoW Forever**. Hold a keybind, point the cursor towards a slice, release to perform that emote. The emote goes to your target, otherwise the player under the cursor, otherwise no one.

## Git handling

Never stage, commit, push or tag; the user handles all git operations. Read-only commands (`git status`, `git diff`, `git log`) are fine. When work is ready, say so and suggest a commit message.

## Working on this project

- The user tests in game; you cannot run WoW. After a change, say exactly what to test in game.
- When the user asks to "evaluate first" or "create nothing", explain and propose; do not edit files.
- Ask before changing any behaviour listed under "Behaviour spec" below.
- Use British English in comments and user-facing text.
- Comment the code thoroughly in plain English: the user reads it to learn Lua and the WoW API.
- Do not bump `## Version` in `Gesture.toc` unless asked.

## Platform facts (verified in game unless marked otherwise)

- WoW Forever runs on the **Midnight (retail 12.x) client**, interface number **16001**. Classic-client addons and APIs do not apply.
- Midnight **secret values**: some API returns (mainly NPC data, mainly in combat) are secret. Tainted code may store or display them but any test (`if v then`, comparisons, `#`, indexing) errors. Wrap with `ns.Known(value, fallback)` (Core.lua) before testing.
- Player names on Forever are **"Firstname Lastname"**. `UnitName(unit)` returns the two parts separately; the second part is where other clients put the realm. The full name is `first .. " " .. last`.
- Emote API results:
  - `DoEmote(token)` with no unit: goes to the current target, NPCs included.
  - `DoEmote(token, "mouseover")` on a player: works. On an NPC: comes out untargeted.
  - `DoEmote(token, "Firstname Lastname")`: works on players, even after the cursor moves away.
  - `DoEmote(token, "Firstname-Lastname")`: fails (untargeted).
  - `C_ChatInfo.PerformEmote` exists, but `PerformEmote(token, "mouseover")` on an NPC is untargeted, and aiming it by name is untested. Gesture prefers `DoEmote` and falls back to `PerformEmote` only if `DoEmote` is missing.
  - Neither is protected; no hardware event needed. Server throttle of about 0.25 s between emotes.
- `/target [@mouseover]`-style macro conditionals reportedly do not resolve on Forever (per the Manners addon's source; not verified by us).
- The game setting "Interact on Left Click" causes "You need to be closer to interact with that target" when clicking distant NPCs. It is not caused by Gesture.

## Behaviour spec (decided with the user; ask before changing)

- **Who the emote goes to is decided at key press** (snapshot), not at release:
  - Aim priority "Target first" (default): target → emote at the *current* target on release (untargeted if the target is gone by then; a new target counts). No target, player under cursor → that player by full name. NPC under cursor or nothing → untargeted.
  - Aim priority "Mouseover first": player under cursor → that player; else target; else untargeted.
  - If there was no target at press and one is acquired while holding, the snapshot still wins.
- **Gesture never changes the target or focus** and uses no protected actions (user decision). NPC mouseover emotes are therefore untargeted.
- Wheel: opens centred on the cursor; only the cursor's direction matters; centre dead zone (40 px radius) cancels; right-click while holding cancels; Escape closes. Slice 1 is at the top, clockwise.
- Centre label: "Cancel" in the dead zone; otherwise the recipient's first name (players) or the target's name; blank when untargeted.
- Look and feel (modelled on OPie's behaviour, written from scratch): opening zoom from 135 % to 100 % with fade over 0.25 s; closing zoom to 125 % with fade over 0.25 s (the emote fires immediately; the zoom is visual); chosen slice grows 10 % (5 % on very large rings) in 0.1 s at a steady rate; no pointer. Animations are skipped below 20 fps.
- Text shrinks to fit: slice text starts at the user's size and shrinks a point at a time (minimum 6) to fit inside the bubble, wrapping onto two lines only between words; the centre label is fitted on one line. Secret names are not measured.
- Defaults (clockwise from top): Wave, Laugh, Cheer, Hello, Bow, Salute, Thank, Dance (Wave top, Cheer right, Bow bottom, Thank left). 2 to 16 slices.
- Settings live on the **Options → AddOns → Gesture** page (`/gesture` opens it), with a standalone window only as a fallback if the Options page can't be registered.
  - Wheel key: click, then press a key. A key already bound to something else must be pressed a second time to confirm (the conflict is named). Escape cancels; right-click clears.
  - Aim priority and Outline: dropdowns. Font: dropdown showing each name in its own font (built-in fonts plus LibSharedMedia fonts if present).
  - Wheel size (60–160 %), slice text size (6–20), centre text size (8–24): numeric input boxes, clamped on Enter or focus loss.
  - Reset to defaults resets everything except the key.
- Settings are account-wide (`## SavedVariables: GestureDB`).
- `/gesture debug` prints what was detected at key press and what was sent.

## Files (load order from Gesture.toc)

| File | Role |
|---|---|
| `Gesture.toc` | Manifest: interface 16001, title, notes, author, version, `GestureDB`, icon, file list |
| `Bindings.xml` | The `GESTURE_WHEEL` binding with `runOnUp="true"`; calls global `Gesture_OnBinding(keystate)` |
| `Emotes.lua` | Default wheel; builds the emote list from `EMOTE<n>_TOKEN` / `EMOTE<n>_CMD1` globals (fallback list if none) |
| `Core.lua` | Saved settings and defaults, fonts list, secret-value helper, snapshot (who the emote is for), performing the emote, keybind handler, slash commands, debug |
| `Wheel.lua` | Drawing the ring, cursor tracking, slice selection, animations, text fitting, right-click catcher |
| `Config.lua` | The settings page: key capture, dropdowns, number boxes, emote lists |
| `icon.tga` | 64×64 addon-list icon (wave emoji from Noto Emoji, Apache 2.0, in a gold ring) |

All files share the addon namespace table `ns` (`local _, ns = ...`). Keep new globals to a minimum; current globals are `GestureDB`, `Gesture_OnBinding`, `BINDING_*`, `SLASH_GESTURE1`, `GestureWheelFrame`, `GestureConfigFrame`.

## Pitfalls already hit (do not reintroduce)

- **Keyboard capture**: setting an `OnKeyDown` script on a frame silently enables keyboard capture. The key-capture button calls `EnableKeyboard(false)` straight after, and enables it only while waiting for a key. A visible frame with keyboard enabled swallows every key in the game (Enter, Escape, `/`).
- **Options page visibility**: the canvas page frame is created hidden (`page:Hide()`); the Options window shows it. A shown parentless frame counts as visible from login.
- **Blizzard menu pooling**: do not restyle Blizzard's dropdown/menu rows (e.g. to preview fonts); they are pooled and shared game-wide. Gesture uses its own dropdown frames.
- **SetScale moves offsets**: a frame's anchor offsets scale with it. Slices divide their offsets by their own scale (`Place()` in Wheel.lua); the root is re-anchored on every zoom step.
- **Cursor maths during zoom**: selection uses the un-zoomed scale (`state.pixelScale`) so the dead zone doesn't change size while zooming.
- Wrap optional or uncertain API calls (`Settings.*`, `RegisterEvent("GLOBAL_MOUSE_DOWN")`, `SetBinding`) in `pcall` so a missing API degrades gracefully.

## Third-party code

- **OPie**: its licence is "All rights reserved. Do not redistribute, in whole or in part". Its behaviour inspired the wheel; never copy its code, textures or other assets.
- No libraries are bundled. LibSharedMedia is used only if another addon provides it (`LibStub("LibSharedMedia-3.0", true)`).

## Checking code

- Syntax check: `luac -p *.lua` (`brew install lua`). Note Homebrew's Lua is 5.4 and WoW uses 5.1; avoid 5.2+ syntax such as `goto`, integer division `//` and bitwise operators.
- WoW globals are unknown to standard Lua tools; `.luarc.json` (if present) disables undefined-global warnings.

## Releasing (the user runs these)

1. Set `## Version` in `Gesture.toc`; commit and push.
2. Build the zip from the commit: `git archive --format=zip --prefix=Gesture/ -o ~/Desktop/Gesture-X.Y.Z.zip HEAD` (files marked `export-ignore` in `.gitattributes` are excluded).
3. `gh release create vX.Y.Z ~/Desktop/Gesture-X.Y.Z.zip --title "Gesture X.Y.Z" --notes "..."` (add `--prerelease` for betas).
4. Upload the same zip to CurseForge, game version WoW Forever.
