# EventHorizon Forever

EventHorizon for **World of Warcraft: Forever**.

EventHorizon shows your DoTs, HoTs, buffs, debuffs, cooldowns and casts as bars on one shared timeline. Every spell runs at the same speed, so you can see at a glance what runs out next and what to refresh. It is most useful for DoT classes.

This is a port of [EventHorizon Continued](https://github.com/Brusalk/EventHorizon_Continued) by Brusalk (MIT). It has been updated for the WoW Forever client and its addon restrictions, and has new in-game settings.

## Install

1. Download this repository (Code > Download ZIP) and unpack it.
2. Copy the `EventHorizon` folder and your class folder (for example `EventHorizon_Warlock`) into `World of Warcraft\_forever_\Interface\AddOns`.
3. Start the game, or type `/reload`.

Classes: Druid, Hunter, Mage, Paladin, Priest, Rogue, Shaman, Warlock, Warrior. The Death Knight, Demon Hunter, Monk and Evoker folders come from the original addon; WoW Forever does not have those classes.

## Use

| Command | What it does |
|---|---|
| `/eh` | Opens the settings window |
| `/eh off` / `/eh on` | Turns EventHorizon off or on (remembered across logins; also the "EventHorizon on" switch in `/eh`) |
| `/eh toggle` | Turns EventHorizon on or off |
| `/eh lock` | Locks or unlocks the position |
| `/eh check` | Lists spell IDs in your class config that the game does not know |
| `/eh cdm` | Shows which Cooldown Manager bars EventHorizon uses |
| `/eh objectives` | Hides or shows Blizzard's "All Objectives" tracker (`/eh objectives hide`, `/eh objectives show`) |
| `/eh errors` | Shows recent errors |
| `/eh clearerrors` | Clears the saved errors |

The settings window is also under Options > AddOns > EventHorizon.

- **Move:** hold **Alt** and drag the frame with the left mouse button. It snaps to the screen centre lines, the screen edges and other UI frames, and shows guide lines while you drag. Hold **Shift** while dragging to place it without snapping.
- **Size:** bar width, bar height, spacing, scale, seconds shown before and after "now", a fixed total height, and background opacity.
- **Choose bars:** tick the bars you want to see. Bars appear once your character knows the spell.
- **Exact cooldowns in combat:** the game hides cooldown numbers from addons in combat, but it can still draw a hidden timer itself. EventHorizon hands each cooldown's timer to the game, so cooldown bars stay exact in combat instead of being estimated.
- **Exact DoTs and buffs in combat (optional, off by default):** turn on "Exact DoTs and buffs from the Cooldown Manager" in `/eh`. Then add your DoTs and buffs to Blizzard's Cooldown Manager under "Tracked Bars" (Options > Gameplay > Cooldown Manager on; that viewer must not be set to Hidden, but it can be made small or see-through). EventHorizon draws the same exact remaining time on its own bars. `/eh cdm` shows what is tracked. Not yet tested in game: please report how it works.
- **Hide the "All Objectives" tracker (optional, off by default):** a switch in `/eh`, or `/eh objectives`. It stays hidden across logins and quest updates until you turn it off.
- **Refresh zone:** the end of each DoT, HoT and buff is highlighted. For spells with a cast time it is as long as the cast plus your ping, so starting the cast when "now" enters it lands the new one as the old one runs out. For instant spells it is one GCD long.
- **Cooldown pulse:** a bar's icon pulses when its cooldown is ready.
- **Hidden bars explained:** Choose bars also lists the bars not shown yet and why (level, spell not learned, talent tree).
- **Lag zone:** a shaded strip just before the end of your cast and of the GCD, as wide as your ping (or the spell queue window). Press your next spell inside it and it goes out on time. In combat the GCD is predicted from the moment you press the key, so lag does not delay it.
- **Idle fade:** a bar with nothing going on fades out after 3 seconds. It can keep its place or let the other bars close the gap. When every bar is idle, the whole frame fades too. Hold **Alt** to see everything.

## How it works on WoW Forever

WoW Forever is a modern client with the newer addon restrictions:

- Addons get no combat log.
- In combat, aura and cooldown numbers are hidden from addons.

To keep working with those restrictions, EventHorizon Forever:

- reads the real values whenever the game allows it;
- in combat, predicts DoTs, buffs and cooldowns from your own casts;
- learns each spell's duration and cooldown out of combat and remembers it for each class;
- matches spells by name, so every rank of a spell works.

Spell IDs that may need checking are noted in the class `config.lua` files. Corrections are welcome.

## Licence

MIT, see [LICENSE](LICENSE). Anyone may use, change and share it.
