# Testing Gesture

## Automated checks

Open Terminal in the repository folder and type:

```
./run-tests.sh
```

It runs the automated tests and Luacheck, and ends with **All checks passed** or **N problems found**. Anything above that line explains each problem.

First time only, install the tools:

```
brew install luajit luarocks
luarocks --lua-dir="$(brew --prefix luajit)" --lua-version=5.1 install --local busted
luarocks --lua-dir="$(brew --prefix luajit)" --lua-version=5.1 install --local luacheck
```

## In-game checklist (before each release)

Run the whole checklist **on each client you are releasing for**: WoW Forever (`_forever_` folder, loads `Gesture_Camelot.toc`) and Retail (`_retail_` folder, loads `Gesture.toc`). On each, check the AddOns list shows Gesture without "Out of date", and that `/dump select(4, GetBuildInfo())` matches that client's `## Interface`.

Run `/reload` after installing the build. Turn on `/gesture debug` to see who each emote was aimed at; turn it off again at the end.

### Targeting: aim priority "Target first" (default)

- [ ] Target an NPC, open the wheel anywhere, pick an emote: it goes to the NPC.
- [ ] Target a player, hover another player, emote: it goes to the **target**.
- [ ] No target, hover a player: it goes to that player (Forever: chat shows their full "Firstname Lastname").
- [ ] No target, hover a player, press the key, move the cursor off them, release: still goes to that player.
- [ ] No target, hover an NPC: untargeted (no name in the emote text).
- [ ] No target, nothing under the cursor: untargeted.
- [ ] Target something, press the key, clear the target (Escape is fine) while holding, release: untargeted.
- [ ] Target A, press the key, switch target to B while holding, release: goes to B.
- [ ] No target, press the key, target something while holding, release: untargeted.

### Retail only: player names

With `/gesture debug` on, no target:

- [ ] Hover a player **from your own realm**, emote: it reaches them, and debug shows their name alone (no realm).
- [ ] Hover a player **from another realm** (ideally one with a space or hyphen, e.g. Argent Dawn), emote: it reaches them, and debug shows `Name-Realm` with the realm compacted (`Name-ArgentDawn`).
- [ ] For both: press the key, move the cursor off them, release: it still reaches them.
- [ ] The centre label shows only the character name, without the realm.

### Targeting: aim priority "Mouseover first"

- [ ] Target an NPC, hover a player, emote: it goes to the **player**.
- [ ] Target a player, hover an NPC, emote: it goes to the target.
- [ ] Target only, nothing under the cursor: it goes to the target.
- [ ] No target, hover an NPC: untargeted.

### Wheel

- [ ] The wheel opens centred on the cursor, zooming in; the default order is Wave top, Cheer right, Bow bottom, Thank left.
- [ ] The centre shows the recipient's first name, the target's name, or nothing when untargeted, and **Cancel** when the cursor is in the middle.
- [ ] Release in the middle: nothing is sent.
- [ ] Right-click while holding: the wheel closes; releasing the key then sends nothing, and the click doesn't select or move anything in the world.
- [ ] Escape while holding: the wheel closes; releasing sends nothing.
- [ ] The chosen slice grows slightly; the wheel zooms out as it closes.
- [ ] Long emote names fit inside their slices (two lines at most, never split mid-word).

### Settings page (`/gesture`, or Options → AddOns → Gesture)

- [ ] **Wheel key:** click the button, press a free key: it is bound and the button shows it.
- [ ] Click, press a key used elsewhere (e.g. Space): the page names the action and asks you to press it again. Press it again: it is bound. Check the old action lost the key under Options → Keybindings.
- [ ] Click, press a conflicting key, then Escape: nothing changes.
- [ ] Right-click the key button: the key is cleared ("Not set").
- [ ] Shift/Ctrl/Alt + key works; a modifier on its own is ignored.
- [ ] **Aim priority, Font, Outline:** each dropdown opens, ticks the current choice, saves a new one, and closes on a click elsewhere. Font names are shown in their own fonts.
- [ ] **Number boxes:** type above the maximum or below the minimum, press Enter: the value is clamped (wheel size 60–160, slice text 6–20, centre text 8–24). Escape reverts a typed value.
- [ ] Add, remove, and move emotes in the wheel list; the next wheel matches.
- [ ] **Reset to defaults:** everything resets except the key.
- [ ] Settings survive `/reload`.

### Combat

- [ ] In combat, emote at a targeted enemy NPC, at an untargeted enemy under the cursor, and at a player: no Lua errors, and the centre label behaves.
- [ ] In a dungeon, in combat: the wheel opens, release prints "emotes are currently blocked" once (not on every try), nothing is sent and BugSack stays empty. After combat, emotes work again; the next lockdown warns again.
- [ ] Try to change the key in combat: Gesture says it can't.

### Keyboard still works afterwards

After using the wheel and the settings page (including key capture):

- [ ] **Enter** opens chat.
- [ ] **Escape** opens the game menu (or closes windows).
- [ ] **/** opens chat with a slash.
