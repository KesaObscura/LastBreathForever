**Last Breath Forever 1.1.4**

- In dungeons the seconds are closer: on bosses and on the enemies of a pull they read too high less often, and on bosses the last seconds turn red in better time. The price: a dungeon boss whose health falls evenly from start to end now reads about a third too low, early in a long fight by more.
- Two bosses at once: when one dies, the seconds of the other no longer drop for no reason.
- The red "~0 s" no longer stands over an enemy that is still alive: the shortest is "~1 s".
- In big pulls the seconds at the nameplates are renewed more often while some of the enemies have hardly been hit.
- Fixed: with a friend as your target, a change of the friend's health could hold up the seconds of your focus for a moment.

**Last Breath Forever 1.1.3**

- Also loads on the WoW Forever 1.60.2 test server (PTR) without being marked out of date
- The name *Last Breath Forever* in the addon list and the addon menu is now purple, like the name in the chat

**Last Breath Forever 1.1.2**

- Solo: the seconds rarely jump up for a moment after your hits any more, and with a wand they no longer dip at each shot.

**Last Breath Forever 1.1.1**

- In dungeons the seconds are closer: on bosses and on the enemies of a pull they no longer read too high for most of the fight.
- A pause in the fight (crowd control, an enemy out of reach, everyone on another enemy) no longer pushes the seconds up: after a few seconds without a hit they stand still, and when the hits come back they go on from there.
- Solo: the seconds no longer jump up for a moment at each hit, and when your next hit is late they stand still instead of running down and jumping back up.
- The frames of your target and your focus are no longer empty in a fight: a dim sign shows while more than "Show from" is left, and for an enemy first hit below 20 % of its health.
- An enemy that can be attacked only later (it talks first) is now followed from the moment it can be, without targeting it again; with more than 20 enemies in view, new ones are picked up as soon as there is room.
- Fixed: an enemy you looked at before the pull and came back to when others had hurt it showed seconds far too low.
- Fixed: making the same enemy your focus again started its count anew; a fight starting while you drag a frame left the frame on the cursor; a frame switched off could flash its number once more; the focus frame went empty for a moment at every change of target.
- `/lbf log on` writes down what the addon counts in your fights, for bug reports about a number that looked wrong: `/lbf log off` stops it, `/lbf log clear` empties it. Off by default; no names: besides the counts and your settings it holds your class, level, game language, group size, the bosses you fight and the times of your fights; when it gets long, the newest part is kept. It is saved with your settings (`WTF\Account\ACCOUNTNAME\SavedVariables\LastBreathForever.lua`) when you log out or `/reload`.

**Last Breath Forever 1.1.0**

- Time to execute: a small line under the seconds of your target and your focus, "to 20%: ~12 s", says how long until the enemy is down to 20 % of its health, for Execute and Hammer of Wrath. On for warriors and paladins; every class can choose off or a share from 10 to 35 % in the settings ("Time to execute"). It shows together with the seconds and goes once the enemy is below the share.
- Hide the target's seconds: untick "Show seconds" in the Target column to keep only the nameplates (and the focus). The target is still counted, so its nameplate shows its seconds.
- Show: Solo, In a party, In a raid, for the target, the focus and the nameplates each on their own. Any combination; elsewhere they stay hidden.
- Settings: the three columns start with the same switches on the same lines ("Show seconds", then "Same settings as the target"); "Count every enemy with a nameplate" now stands at the bottom of the Nameplates column; while it is off, the column says so. "Yellow before the red" and "Time to execute" are now set per column (yellow for target, focus and nameplates; execute for target and focus); your values carry over. A yellow that is not set above the red is greyed, and its tooltip says why there is no yellow. Tooltips open beside the settings window.
- Unlocking from the settings window closes the window, so the frames to drag are not under it; the Lock and Settings buttons are there also while the target's seconds are hidden.
- `/lbf` with a word that is no command lists the commands. `/lbf selftest` asks you to lock the frames first and now takes about 75 seconds.
- An enemy that is first hit below 20 % of its health gets no seconds: the settings window and the description now say so.
- Fixed: with the addon in a language other than the game's (for example Russian on an English client), the letter after the red seconds showed as an empty box.
- While the frames are unlocked, they show where the "Time to execute" line will stand; the line stands under the seconds.
- Plain numbers: untick "Show "s" after the seconds" for "6" instead of "6 s" (target, focus and nameplates each on their own). "2:30" and "12 min" stay as they are.

**Last Breath Forever 1.0.2**

- Your target or focus that nobody has hit for 10 seconds (crowd control, kiting, everyone on another mob) shows the dim "counting" icon instead of a number, so no red seconds on a mob that is not dying. The number comes back with the next hit.

**Last Breath Forever 1.0.1**

- New place for the seconds at the nameplates: over the left end of the game's own nameplates, just above the health bar, clear of the name, the level and your debuffs. New installs get it, and so does everyone who never changed the place at the nameplate; your own choice stays as it is.

Fixed:
- Solo: an enemy that is no longer being hit (your focus, a feared or crowd-controlled mob, a target you come back to) or that takes a burst of hits at once no longer shows a false "~1 s" in red.
- Switching "Count enemies that are not your target" off and on (also `/lbf selftest`) no longer stops the seconds on the nameplates already in view.
- After a new target or focus, the previous enemy's number no longer flashes for a moment on the new one.
- An enemy that resets while its nameplate is out of view starts its seconds anew instead of showing a far too high number.
- Target frame and nameplate show the same seconds also when their "Show from" differ.
- A boss fight left through a loading screen no longer makes later enemies count as bosses.

**Last Breath Forever 1.0.0**

Ready for the raids (they open on 9 December):
- Everything of the 0.2 updates in one stable version: the seconds on your target, your focus and every enemy's nameplate show one number for one enemy; white, then yellow, then big and red in the last seconds; the seconds beside the nameplates; more accurate solo and on trash; a warning when the game's enemy nameplates are off.
- Tested in dungeon groups of two to five. Raids could not be tested before they open: tell us how your first raid goes (the lines of `/lbf check` help).
- `/lbf selftest` lists only this addon's errors: other addons' errors still reach BugSack and the like while it runs.
- `/lbf help` says the self-test takes about 45 seconds.

**Last Breath Forever 0.2.7**

Also new:
- **Yellow before the red:** the seconds turn yellow once the enemy has about 20 s left (15 s to 1 min, or off), then red at the end. One setting for all frames, so an enemy has the same colour on its frame and on its nameplate.
- The red last seconds are also bigger, so they stand out at a glance (also for colour-blind players).

**Last Breath Forever 0.2.6**

Easier to use:
- New installs: the seconds stand right of the nameplates (each number in its own enemy's row, also in stacked pulls), turn red at 10 s like the target frame, are a bit bigger and come without the "~". Your own settings stay as they are.
- The settings window says when the game's enemy nameplates are off (then nothing can show on them).
- "Unlock" is greyed out during a fight (unlocked frames hide the seconds); `/lbf unlock` in a fight says so.
- The mouse wheel over a value in the settings changes it step by step.
- Nameplates that follow the target's settings show what really applies to them ("Show from" at most 1:30).
- A short line in the chat on the first login says where the seconds show and how to reach the settings.

**Last Breath Forever 0.2.5**

More accurate seconds:
- Solo: the seconds count down between your hits instead of creeping up until the next one, and are closer to the real kill time.
- Group trash: the first seconds of a pull (the tank alone) count less, so the number is less often too high early on.
- `/lbf check` also notes how often a boss was hit in each 3 s of the fight (for bug reports about the seconds on bosses).

**Last Breath Forever 0.2.4**

Fixed:
- Your target's frame and its nameplate (and the focus's) now always show the same seconds and change at the same moment; before, they could be 1 s apart for a moment.

**Last Breath Forever 0.2.3**

Asked for by players:
- The seconds on the nameplates can stand above, to the right or to the left of the nameplate, and be moved up, down, left or right from there: fit them to your nameplate addon. Beside the nameplate, each number stays in the row of its own enemy, also when the nameplates of a big pull are stacked.
- The "~" before the seconds can be switched off, for the target, the focus and the nameplates each (it is on by default: the seconds are an estimate).

**Last Breath Forever 0.2.2**

Also new:
- The settings show times the way you read them: "Show from" as 1 min, 1:30, 2 min, 5 min or 10 min instead of 60 s, 90 s, 120 s, 300 s or 600 s; "Last seconds in red" as 1 min instead of 60 s. In all 9 languages.

**Last Breath Forever 0.2.1**

Also new:
- `/lbf selftest`: tries every setting for about 40 seconds and lists any error with the setting it came from; your settings come back at the end (also after a /reload in the middle). `/lbf selftest stop` ends it early. Paste those lines in a bug report.

**Last Breath Forever 0.2.0**

- **Time to die on nameplates:** small seconds above every enemy that is being hit, also above your target and your focus: see which mob of a pull goes down first. From the last 30 s by default (1 min or 1:30 in the settings), above the enemy's debuffs, with their own size and rules or the target's; the height above the nameplate can be set.
- **Boss and adds at the same time:** every enemy with a nameplate is counted from its first hit, also while it is not your target. Switch from an add to the boss and back, and its seconds are there at once, also in dungeons. Needs the enemy nameplates switched on (the addon's part is on by default and can be switched off).

Also new:
- Target, focus and nameplate can be the same enemy: it shows the same number everywhere, also when its nameplate goes out of view for a moment.
- Enemies that are neither target nor focus show their seconds only while they are being hit, and nothing once they die.
- In a group, enemies other than bosses wait until they have lost 8 % (10 % if already hurt): the first hits of a pull come all at once.
- Smoother in big pulls with many enemies.
- Settings in three columns: target, focus, nameplates.
- New icon, sharper and clearer at every size, in one style with the other Forever addons.

Fixed:
- An enemy that resets (evades) while you fight on starts its seconds anew instead of keeping the old ones.

**Last Breath Forever 0.1.1**

- The icon now matches the other addons of the Forever series: the same circle, glow and infinity sign.

**Last Breath Forever 0.1.0**

First release: time to die for WoW Forever.

- Shows about how many seconds your current target has left ("~12 s"; longer times as "~2:30" or "~12 min"), live in combat: solo, in a group, in dungeons and on bosses.
- The seconds appear after a few hits. For a target that was already hurt when you joined (a boss at 50 %, the next mob of a pull), they show a little later: once it has lost some more health.
- In the open world a target you come back to in the same fight keeps its seconds.
- A second frame with the seconds of your focus (off by default), with the target frame's settings or its own. Healers: put the boss in your focus, and its seconds stay on screen while an ally is your target.
- The language of the addon follows your game, or choose one in the settings.
- The seconds wait until the target has lost a few percent, in a group or on a boss also about 10 s: the first seconds of a pull say too little. Meanwhile a dim icon shows that the addon is counting.
- Settings (`/lbf`, also in the addon menu at the minimap) in two columns, target and focus: size, "Show from" (only once about 30 s to 10 min or less are left, or always), last seconds in red (from 5 s up to a minute before the end, 10 s by default), the icon, only elites and bosses, position; the window opens where you left it.
- 9 languages: English, Deutsch, Español (EU and AL), Français, Русский, 한국어, Português, 简体中文, 繁體中文.
- `/lbf check` shows what the game answered in the last fights, for bug reports.
