# Last Breath Forever – time to die addon for WoW Forever

[![Release](https://img.shields.io/github/v/release/KesaObscura/LastBreathForever)](https://github.com/KesaObscura/LastBreathForever/releases/latest)
[![CurseForge](https://img.shields.io/curseforge/dt/1812810?label=CurseForge)](https://www.curseforge.com/wow/addons/last-breath-forever)
[![License: MIT](https://img.shields.io/github/license/KesaObscura/LastBreathForever)](LICENSE)

**Download:** [CurseForge](https://www.curseforge.com/wow/addons/last-breath-forever) (CurseForge app) · [latest release on GitHub](https://github.com/KesaObscura/LastBreathForever/releases/latest)

An addon for **World of Warcraft: Forever** (WoW Forever, "Classic+", client 1.60.1, also the 1.60.2 test server): **time to
die (TTD)** for your target, your focus and every enemy on its nameplate. See **about how many
seconds your target has left** ("~12 s", longer times as "~2:30" or "~12 min"), live in combat:
finish the long cast, switch targets, see which mob of a pull dies first, or save the potion and
the cooldown for the last seconds. Solo, in a group, in dungeons, on bosses and in raids. Part of the
Forever series with [Full Mana Forever](https://www.curseforge.com/wow/addons/full-mana-forever) and
[Mooncloth Forever](https://www.curseforge.com/wow/addons/mooncloth-forever); by the same author also [VertiCrop](https://www.curseforge.com/wow/addons/verticrop).

![One fight: the seconds next to the target and at its nameplate run down, yellow, then red, until it dies](docs/images/know-when-your-target-dies.gif)

![Time to die on every nameplate: which mob of a pull dies first](docs/images/time-to-die-on-nameplates.png)

| Every enemy of the pull | Time to die at your target |
|---|---|
| ![Seconds above every enemy of a dungeon pull](docs/images/every-enemy-of-the-pull.png) | ![About how many seconds your target has left, next to its frame](docs/images/time-to-die-live-in-combat.png) |
| **The last seconds in red, the focus too** | **Settings: target, focus and nameplates** |
| ![The last seconds in red; a second frame for the focus](docs/images/last-seconds-red-focus-frame.png) | ![The settings window: target, focus and nameplates in three columns](docs/images/settings-target-focus-nameplates.png) |
| **White, yellow, red** | **One boss, one number** |
| ![White, then yellow, then big and red in the last seconds](docs/images/white-yellow-red-last-seconds.png) | ![One boss, one number: target frame, focus frame and nameplate](docs/images/one-boss-one-number.png) |

## Time to die: what it shows

- **About how many seconds your target has left**, worked out from how fast it has been losing
  health in this fight. Always "about", never exact: when the damage changes a lot, the number
  follows with a delay.
- **No number is better than a wrong one.** The seconds appear once the target has lost a few
  percent; on a boss after about 10 s, or sooner once a fifth of its health is gone, because the
  first seconds of a pull say too little. Meanwhile a dim icon shows that the addon is counting; the same icon
  stands in the frames of your target and your focus while more than "Show from" is left.
- **Joined late?** A target that was already hurt gets its seconds too, a little later: once it
  has lost some more health. Only an enemy that is first hit below 20 % of its health gets none (it keeps the dim sign).
- **Follows enemies by their nameplates**, also while they are not your target: take one into
  your target and its seconds are there at once. Bosses and adds alike, also in dungeons.
- **Time to die on nameplates**: small seconds at every enemy that is being hit, also the
  target's and the focus's: see which mob of a pull goes down first. The same enemy shows the
  same number everywhere. Only for the last 30 s by default (up to 1:30), over the left end
  of the nameplate (or right of it, above it or left of it); size, place and the rest can be set.
- **Yellow, then red**: yellow from about 20 s (set per frame), then bigger red
  numbers for the last seconds.
- **Last seconds in red**: from 5 s up to a minute before the end (10 s by default), for the
  cooldowns, trinkets and potions you keep for the finish.
- **Time to execute**: a small line under the seconds of your target and your focus,
  "to 20%: ~12 s": how long until the enemy is down to 20 % of its health (Execute, Hammer of
  Wrath) or to another share you choose (10 to 35 %). On for warriors and paladins by default.
- **Focus frame** (optional): a second frame with the seconds of your focus, with the target
  frame's settings or its own. **Healers**: put the boss in your focus, and its seconds stay on
  screen while an ally is your target.
- **Show from**: only once about 30 s, 1, 2, 5 or 10 minutes or less are left, or always.
- **Only elites and bosses**, size, icon, the "~" before the seconds, plain numbers ("6" instead of "6 s"), position: settings in three columns, target, focus and nameplates.
- **Only the nameplates?** Untick "Show seconds" for the target; the target's nameplate still shows its seconds.
- **Show**: Solo, In a party, In a raid, for each of target, focus and nameplates.
- **9 languages**: English, Deutsch, Español (EU and AL), Français, Русский, 한국어, Português,
  简体中文, 繁體中文. The addon follows your game language, or choose one in the settings.

## Commands

| Command | What it does |
|---|---|
| `/lbf` | Opens the settings (also: the addon menu at the minimap) |
| `/lbf unlock` | Lets you drag the seconds where you want them |
| `/lbf lock` | Locks them in place (a fight locks them too) |
| `/lbf reset` | Puts them back in the middle of the screen |
| `/lbf check` | Shows what the game answered in the last fights (for bug reports) |
| `/lbf selftest` | Tries every setting for about 75 seconds and lists any error (`/lbf selftest stop` ends it) |
| `/lbf log on` / `off` / `clear` | Writes down what the addon counts in your fights, for bug reports (off by default; no names: your class, level, game language, group size, the bosses you fight and the times of your fights) |
| `/lbf help` | Lists the commands |

## FAQ

- **Which time to die (TTD) addon works in WoW Forever?** Last Breath Forever: about how many seconds your target, your focus and every enemy on its nameplate have left, live in combat. Made for the WoW Forever client (1.60.1, also the 1.60.2 test server), no other addons needed.
- **How do I see when a boss will die in WoW Forever?** Put the boss in your target or focus: Last Breath Forever shows its seconds next to the frame, and the last seconds turn red, so you can keep the cooldown, trinket or potion for the finish.
- **Which mob of a pull dies first?** Switch on the enemy nameplates: Last Breath Forever shows the seconds beside every enemy's nameplate that is being hit.
- **Is it exact?** No: an estimate from the fight so far. It gets closer towards the end; on a boss it can still be several seconds off, and by more when the damage suddenly changes.

## Install

With the [CurseForge](https://www.curseforge.com/wow/addons/last-breath-forever) app, or unzip into `World of Warcraft/_forever_/Interface/AddOns/` (folder `LastBreathForever`).

## More Forever addons

- [Full Mana Forever](https://www.curseforge.com/wow/addons/full-mana-forever): never waste a mana potion in WoW Forever: the right potion, rune, mana gem or mana spell lights up when it fits your missing mana.
- [VertiCrop](https://www.curseforge.com/wow/addons/verticrop): 9:16 crop frame with YouTube Shorts, TikTok and Instagram Reels safe zones in WoW Retail, every Classic and WoW Forever: lay out your UI for vertical video before you record.
- [Mooncloth Forever](https://www.curseforge.com/wow/addons/mooncloth-forever): Mooncloth cooldown reminder for WoW Forever: an icon with the tailor's name on any character when one of your tailors can make Mooncloth again.

## Bug reports and ideas

[Issues on GitHub](https://github.com/KesaObscura/LastBreathForever/issues). Please add the lines
of `/lbf check`, your class and level, and what you expected.

License: MIT.
