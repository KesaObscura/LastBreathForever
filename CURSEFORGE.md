**Time to die (TTD) for World of Warcraft: Forever (WoW Forever, Classic+): about how many seconds your target, your focus and every enemy have left, also at their nameplates. Ready for dungeons and the raids.**

Last Breath Forever is a time to die addon for WoW Forever: a small frame next to your target shows **"~12 s"** (longer times as "~2:30" or "~12 min"), live in combat, and the same seconds stand **at every enemy's nameplate**. White, then yellow, then big and red in the last seconds. Finish the long cast or switch targets, see which mob of a pull dies first, keep the potion, the trinket, the cooldown or the finisher (Execute, Hammer of Wrath) for the last seconds, and see when a boss is about to go down. Solo, in a group, in dungeons, on bosses and in raids. For every class: damage dealers, tanks and healers.

![One fight: the seconds next to the target and at its nameplate run down, yellow, then red, until it dies](https://raw.githubusercontent.com/KesaObscura/LastBreathForever/main/docs/images/know-when-your-target-dies.gif)

*Also for WoW Forever, by the same author: [Full Mana Forever](https://www.curseforge.com/wow/addons/full-mana-forever): never waste a mana potion: the right potion, rune, mana gem or mana spell lights up when it fits your missing mana · [Mooncloth Forever](https://www.curseforge.com/wow/addons/mooncloth-forever): an icon on any character when one of your tailors can make Mooncloth again · [VertiCrop](https://www.curseforge.com/wow/addons/verticrop): 9:16 crop frame with Shorts, TikTok and Reels safe zones for vertical video.*

*Features asked for in the comments get built. Tell us what you need: comment here or open an issue on [GitHub](https://github.com/KesaObscura/LastBreathForever/issues).*

## Time to die, kill time: what it shows

- **About how many seconds your target has left**, worked out from how fast it has been losing health in this fight. Always "about", never exact: when the damage changes a lot (a burn phase, the group arriving late), the number follows with a delay. It gets closer towards the end of a fight; on a boss it can still be several seconds off.
- **No number is better than a wrong one.** The seconds appear once the target has lost a few percent; on a boss after about 10 s, or sooner once a fifth of its health is gone, because the first seconds of a pull say too little. Meanwhile a **dim icon** shows that the addon is counting; the same icon stands in the frames of your target and your focus while more than "Show from" is left.
- **Joined late?** A boss you take into your target at 50 %, the next mob of a pull: it gets its seconds too, a little later, once it has lost some more health. Only an enemy that is first hit below 20 % of its health gets none (it keeps the dim sign).
- **Time to die on nameplates:** small seconds above every enemy that is being hit, also above your target and your focus: see which mob of a pull goes down first and where to put the next cast. The same enemy shows the same number everywhere. Only for the last 30 s by default (up to 1:30), over the left end of the nameplate by default, or right of it, above it or left of it, moved to fit your nameplate addon.
- **Boss and adds at the same time:** every enemy with a nameplate is counted from its first hit, also while it is not your target. Switch from an add to the boss and back, and the seconds are there at once. Needs the enemy nameplates switched on.

![Time to die on every nameplate: which mob of a pull dies first](https://raw.githubusercontent.com/KesaObscura/LastBreathForever/main/docs/images/time-to-die-on-nameplates.png)

![Seconds above every enemy of a dungeon pull](https://raw.githubusercontent.com/KesaObscura/LastBreathForever/main/docs/images/every-enemy-of-the-pull.png)

- **Yellow, then red**: the seconds turn yellow from about 20 s left, then bigger and red in the last seconds (from 5 s up to a minute before the end, 10 s by default), for the cooldowns, trinkets and potions you keep for the finish.
- **Time to execute**: a small line under the seconds of your target and your focus, **"to 20%: ~12 s"**: how long until the enemy is down to 20 % of its health, for Execute or Hammer of Wrath, or to another share you choose (10 to 35 %). On for warriors and paladins by default; every other class can switch it on in the settings.
- **Longer fights read easily:** "~2:30" above 90 s, "~12 min" above 10 minutes.

![White, then yellow, then big and red in the last seconds](https://raw.githubusercontent.com/KesaObscura/LastBreathForever/main/docs/images/white-yellow-red-last-seconds.png)

![The last seconds in red; a second frame for the focus](https://raw.githubusercontent.com/KesaObscura/LastBreathForever/main/docs/images/last-seconds-red-focus-frame.png)

## Healers: keep the boss on your focus

Switch on the **focus frame** and `/focus` the boss: its seconds stay on screen while an ally is your target. Damage dealers use the same for the boss while they kill adds. When your target is your focus, both frames show the same seconds.

![One boss, one number: target frame, focus frame and nameplate](https://raw.githubusercontent.com/KesaObscura/LastBreathForever/main/docs/images/one-boss-one-number.png)

## Settings

Three columns, target, focus and nameplates (the focus frame and the nameplates can use the target's settings or their own):

- **Show from**: only once about 30 s, 1, 2, 5 or 10 minutes or less are left (5 minutes by default), or always.
- **Last seconds in red**: off, 5, 10, 15, 20, 30 or 45 s, or 1 min.
- **Yellow before the red** (target, focus and nameplates each on their own): off, 15, 20, 30 or 45 s, or 1 min.
- **Time to execute** (target and focus, each on their own): by class (20 % for warriors and paladins), off, or 10, 15, 20, 25, 30 or 35 %.
- **Only elites and bosses**, **size**, **icon**, the **"~"** before the seconds (on by default: the seconds are an estimate), the **"s"** after them (off: "6" instead of "6 s").
- **Show seconds** for the target: off keeps only the nameplates and the focus; the target is still counted, so its nameplate shows its seconds.
- **Show**: Solo, In a party, In a raid, for each of target, focus and nameplates.
- **Nameplates:** seconds at every nameplate, their own size and rules (from 30 s, 1 min or 1:30), above, right or left of the nameplate, moved up, down, left or right to fit your nameplate addon.
- **Count every enemy with a nameplate**: a new target shows its seconds at once; off, only your target and focus are counted.
- **Language**: your game's language or any of the 9; the window opens where you left it.
- Unlock the frames to drag them anywhere; a fight locks them again.

![The settings window: target, focus and nameplates in three columns](https://raw.githubusercontent.com/KesaObscura/LastBreathForever/main/docs/images/settings-target-focus-nameplates.png)

## Commands

| Command | Does |
|---|---|
| `/lbf` | open the settings (also: the addon menu at the minimap) |
| `/lbf unlock` / `/lbf lock` | move the frames / lock them |
| `/lbf reset` | put the frames back in the middle of the screen |
| `/lbf check` | what the game answered in the last fights, for bug reports |
| `/lbf selftest` | tries every setting for about 75 seconds and lists any error with the setting it came from; your settings come back (`/lbf selftest stop` ends it) |
| `/lbf log on` / `off` / `clear` | writes down what the addon counts in your fights, for a bug report about a number that looked wrong; off by default; no names; besides the counts and your settings it holds your class, level, game language, group size, the bosses you fight and the times of your fights; saved with your settings at logout or `/reload` |
| `/lbf help` | list the commands |

## FAQ

### Which time to die (TTD) addon works in WoW Forever?

Last Breath Forever: about how many seconds your target, your focus and every enemy on its nameplate have left, live in combat. Made for the WoW Forever client (1.60.1, also the 1.60.2 test server), no other addons needed.

### How do I see when a boss will die in WoW Forever?

Put the boss in your target or focus: Last Breath Forever shows its seconds next to the frame, and the last seconds turn red, so you can keep the cooldown, trinket or potion for the finish.

### Which mob of a pull dies first?

Switch on the enemy nameplates: Last Breath Forever shows the seconds at every enemy's nameplate that is being hit. When you switch targets to interrupt or to put a damage over time spell on another mob, every enemy keeps its own count, so its seconds are there at once.

### Does it work in raids?

It is made for every fight in WoW Forever, raids included. Tell us how the seconds did on your raid bosses: write in the comments and add the lines of `/lbf check`.

### Which addon helps me time Execute or a finisher in WoW Forever?

Last Breath Forever: a small line under the seconds of your target shows how long until it is down to 20 % ("to 20%: ~12 s"), the share for Execute and Hammer of Wrath; on for warriors and paladins, and any class can switch it on with its own share. The seconds to death turn yellow, then big and red, at the end: keep the trinket or the potion for the finish.

### Is it exact?

No addon can be exact here: the number is an estimate from the fight so far. It gets closer towards the end of a fight; on a boss it can still be several seconds off, and by a lot when the damage suddenly changes.

### Why is there no number at the start of a fight?

The first seconds of a pull say too little (the tank alone, then the group). A number that is three times too high would cost you a cooldown; the dim icon says the addon is counting.

### Does it work in WoW Classic Era, Hardcore or retail?

No. It is made for World of Warcraft: Forever (client 1.60.1 and the 1.60.2 test server) and its addon rules.

### I switched to an add and back to the boss in a dungeon, and the number took a moment.

Keep the enemy nameplates switched on (the addon then counts every enemy all fight long), or put the boss on your focus.

### No seconds on the nameplates?

Switch on the enemy nameplates in the game (the settings window says when they are off). The seconds show only above enemies that are being hit, and only for the last seconds (30 s by default; up to 1:30 in the settings).

### The numbers of a big pull sit on top of each other.

Every number stands at its own enemy's nameplate (by default over the left end of it; "Right" and "Above" are in the settings). When the game's nameplates themselves overlap in a big pull, their numbers overlap too: smaller seconds or "Show from: 30 s" help.

### Does it need other addons?

No libraries, nothing else.


## Tested so far

- **In the live game**: solo and in dungeon groups of two to five, on trash and on bosses, with the seconds on the target, the focus and the nameplates.
- **Raids:** open since 9 December. Playing one? Tell us how it went in the comments (the lines of `/lbf check` help a lot).

## More Forever addons

- [Full Mana Forever](https://www.curseforge.com/wow/addons/full-mana-forever): never waste a mana potion in WoW Forever: the right potion, rune, mana gem or mana spell lights up when it fits your missing mana.
- [VertiCrop](https://www.curseforge.com/wow/addons/verticrop): 9:16 crop frame with YouTube Shorts, TikTok and Instagram Reels safe zones in WoW Retail, every Classic and WoW Forever: lay out your UI for vertical video before you record.
- [Mooncloth Forever](https://www.curseforge.com/wow/addons/mooncloth-forever): Mooncloth cooldown reminder for WoW Forever: an icon with the tailor's name on any character when one of your tailors can make Mooncloth again.

## Bug reports

Please include the lines of `/lbf check` (they are also kept in `WTF\Account\ACCOUNTNAME\SavedVariables\LastBreathForever.lua`; no names), your class and level, and what you expected. Something broke after you changed a setting? `/lbf selftest` lists the setting it came from. Lua errors are easiest to read with BugGrabber + BugSack.

Source code and issues: [GitHub](https://github.com/KesaObscura/LastBreathForever).

Vollständig auf Deutsch · Totalmente en español · Entièrement en français · Полностью на русском · 한국어 완전 지원 · Totalmente em português · 完整简体中文 · 完整繁體中文 — the addon follows your game language.

- **Deutsch:** Zeigt, wie viele Sekunden dein Ziel ungefähr noch lebt, live im Kampf.
- **Español:** Muestra cuántos segundos le quedan más o menos a tu objetivo, en pleno combate.
- **Français :** Affiche combien de secondes il reste environ à ta cible, en plein combat.
- **Русский:** Показывает, сколько примерно секунд осталось жить твоей цели, прямо в бою.
- **한국어:** 전투 중 대상이 대략 몇 초 뒤에 죽는지 보여 줍니다.
- **Português:** Mostra quantos segundos mais ou menos restam ao seu alvo, em pleno combate.
- **简体中文：** 在战斗中显示你的目标大约还能活几秒。
- **繁體中文：** 在戰鬥中顯示你的目標大約還能活幾秒。
