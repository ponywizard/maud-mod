# Maud Mod

A character mod for **Home: Equestria 0.4.0.1-maredev**. Maud Pie wears her
slate-blue frock, and every so often she takes out Boulder for a quiet look.
Boulder is a rock.

## Playtest 0.3.0

Open **Settings → Mods → Open mods folder**. With the game closed, put the
built pack in that folder and restart. If you used Maud's Frock, replace
its pack. Maud Mod keeps the same mod ID, `maud_frock`, so there should
only be one copy. Toggle **Maud Mod** in Settings → Mods to compare looks.

Stand within six metres of Maud while she's standing still with her hooves free.

- **Desktop** — press **Shift+B**.
- **VR** — choose **Show Boulder** on the VR Action Wheel with that mod enabled.
- **Conversation** — Maud can show him when her spoken reply contains the
  name **Boulder**. The gesture starts at playback and has a 45-second
  cooldown. A mention by the player alone won't trigger it.
- **Idle** — every 2½ to 5 minutes the mod checks whether Maud is nearby,
  at rest and out of conversation. Manual and idle gestures work with AI off.

Maud draws back her right foreleg, turns her hoof up, looks at Boulder and
puts him away. The gesture lasts about six seconds. Movement, a change in
posture or another physical interaction can interrupt it. Boulder is a
visual prop. He can't be dropped, traded or put in a briefcase.

## How it works

The entry script uses the game's node and input hooks. A temporary pose
layer rotates the right foreleg, neck and head within the rig's joint
limits. The pebble follows the hoof mount. Maud keeps her conversation
partner while her eyes turn toward Boulder. The mod listens for a spoken
reply and leaves prompts, dialogue tags, navigation and saves alone.

The fitted bodice, sleeves, folded collar and skirt use the game's mare
skeleton. The painted belt levels out behind the neck fold to avoid
stretching when Maud sits. The mane correction lifts the crown at both
detail levels. The game supplies Maud's body, mane, rig and shaders.
The pack contains scripts and a manifest. No game models or reference
images are included.

## Build from source

Use the matching Home: Equestria source and source data with Godot 4.5.
Copy the mod directory from this repository into the game's mods directory,
keeping its name. Only the manifest and four runtime scripts are needed.
After importing the game project, run the stock packager from its root.

```sh
godot --headless --xr-mode off --path . --script res://tools/modding/build_mod.gd -- maud_frock --out "$PWD/maud_frock.pck"
```

## Verification

Use the exported game with a fresh, isolated profile for each test. Keep
AI and update checks off. Both test scripts require a disposable profile
marked with `user://.stock-smoke`. Never run them on a player profile.

- Run the verification script with the pack enabled, then in a separate
  profile with the pack disabled and the user argument `--disabled`.
  Look for `MAUD_FROCK` and zero failures. The checks use a simulated
  reply signal and exercise input routing, interruptions, live removal,
  both mesh caches, the belt and the mane.
- Run the preview script with a graphical display and the pack enabled.
  It captures the stock and dressed looks, belt, Boulder and seated view
  in the disposable profile.
- For an interactive check, try the desktop key or VR wheel, ask Maud
  about Boulder, then walk away during the gesture.
