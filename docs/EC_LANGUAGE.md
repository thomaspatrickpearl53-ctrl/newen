# EC: a simple language for newen mods

EC is a small language for making newen mods without writing Lua. An `.ec` file compiles into Lua when the
engine loads it, so modders get no extra build step. This document is the spec as agreed with the owner on
2026-12-05. Nothing is built yet.

Each rule is marked:
- **Decided**: the owner chose it.
- **Proposed**: a suggestion that fills a gap. The owner hasn't confirmed it yet.
- **Open**: a question still to settle (listed again in section 9).

## 1. A whole weapon

```
include:weapon

viewmodel:"modname/models/gun.mdl"

actions:fire*fire2*reload*aim*quickmelee
hold:aimed(0-1)*ammo(7-7)*reserve(21-35)*altammo(3-3)
link:ammo(hudclip)*reserve(hudammo)*altammo(hudalt)*aimed(zoom:40)

fire
if(=0)ammo:
done
.
keybind:MOUSE1
sound:"modname/sounds/fire.wav"
animplay:fire
take(1)ammo
range:1000
damage:20
wait:0.2
done

fire2
if(=0)altammo:
done
.
keybind:MOUSE2
sound:"modname/sounds/fire2.wav"
animplay:altfire
take(1)altammo
range:10
damage:70
wait:0.5
done

reload
if(=7)ammo:
done
.
if(=0)reserve:
done
.
keybind:R
sound:"modname/sounds/reload.wav"
animplay:reload
wait:3
fill(ammo)reserve
done

aim
keybind:MOUSE3
add(1)aimed
release:
take(1)aimed
.
done

quickmelee
keybind:V
animplay:melee
range:1
damage:50
wait:1
done
```

This gun:
- fires with MOUSE1 every 0.2 seconds while it has ammo
- fires a short, strong shot with MOUSE2 while it has altammo
- reloads from `reserve` with R
- aims while MOUSE3 is held, zooming the view to 40 degrees
- shows `ammo`, `reserve` and `altammo` on Half-Life's ammo counter
- hits at close range with V, then can't shoot for a second

## 2. The file

- **Decided:** the extension is `.ec`.
- **Proposed:** files go where the matching Lua file would go, and the file name is the class name. For
  example `lua/weapons/weapon_mygun.ec` becomes the weapon `weapon_mygun`. They load at the same time as
  Lua files, and `lua_reload` picks up changes.
- **Decided:** the file starts with its settings (section 3), then a blank line before each action block
  (section 4).
- **Proposed:** a line starting with `//` is a comment, as in newen's console config files.
- **Proposed:** a mistake stops the file from loading and prints the file name, line number and what's
  wrong to the console. The compiled Lua keeps each step on the same line as in the `.ec` file, so a Lua
  error also points at the right `.ec` line.

## 3. Settings

Settings are `name:value` lines at the top of the file.

| Setting | Meaning | |
|---|---|---|
| `include:weapon*script` | the kinds of mod the file is, separated by `*`; they decide which commands it can use (section 7) | Decided |
| `viewmodel:"path"` | the model in the player's hands | Decided |
| `actions:a*b*c` | everything the mod can do, separated by `*`. Each one gets its own block | Decided |
| `hold:name(start-max)*...` | the mod's numbers, separated by `*` | Decided |
| `link:hold(thing)*...` | ties holds to things in the game, separated by `*` (below) | Decided |
| `name:"text"` | the name in the weapon menu | Proposed |
| `slot:2`, `slotpos:3` | the column (the number key) and place in the weapon menu | Proposed |
| `worldmodel:"path"` | the model lying on the floor | Proposed |

### Holds

**Decided:** a hold is a number that belongs to the mod. `ammo(7-7)` starts at 7 and can't go over 7, and
`aimed(0-1)` starts at 0 and can't go over 1. A hold used as on/off is 0 for off and 1 for on.

- **Decided:** every hold belongs to its own weapon. Two guns that both have `ammo` each have their own.
  Names like `ammo` and `reserve` are ordinary hold names chosen by the modder, not special words.
- **Proposed:** a hold can't go below 0, and `add`/`take` stop at 0 and at the max.
- **Proposed:** holds are saved with the game and kept through level changes, like a Lua weapon's own data.

### Links

**Decided:** the `link:` line, right under `hold:`, ties a hold to something in the game. The game follows
the hold: when the hold changes, the game thing changes with it.

| Link | What it does |
|---|---|
| `ammo(hudclip)` | the hold is the big number on Half-Life's ammo counter (rounds in the gun) |
| `reserve(hudammo)` | the hold is the number next to it (spare rounds) |
| `altammo(hudalt)` | the hold is the secondary ammo counter, like the MP5's grenades |
| `aimed(zoom:40)` | while the hold is above 0 the view zooms to a 40 degree field of view. **Decided:** the modder sets the number |

- **Proposed:** a hold links to one thing, and each thing links to one hold.
- **Proposed:** links only work while the weapon is in hand. Putting the weapon away zooms back out.

## 4. Actions

**Decided:** an action block is:
1. a blank line
2. the action's name, as listed in `actions:`
3. one setting or step per line
4. `done`

**Decided:** every line in an action happens at once, unless a `wait:` comes between lines.

### Built-in and custom actions

- `fire`, `fire2` and `reload` are built in. They run from the player's own attack, secondary attack and
  reload keys.
- **Decided:** any other name (`aim`, `quickmelee`...) is a custom action. Its `keybind:` decides the key.
- **Decided:** `keybind:` is a default key the player can rebind. On `fire`, `fire2` and `reload` it does
  nothing extra, because those already follow the player's own attack and reload keys.

### Waiting

- **Decided:** `wait:3` makes the lines after it happen 3 seconds later.
- **Decided:** while any action is waiting, `fire` and `fire2` can't start. A `wait:` at the end of `fire`
  is the gun's fire rate, and the reload's `wait:3` stops shooting during the reload.
- **Decided:** other actions can still start while something is waiting. For example, the player can aim
  during a reload.
- **Proposed:** an action can't start again while it's still waiting itself, so pressing R twice doesn't
  start two reloads.
- **Open:** what happens to a waiting action when the weapon is put away? I'd suggest it's cancelled.

## 5. Steps and checks

| Line | Does | |
|---|---|---|
| `sound:"path"` | plays a sound from the player | Decided |
| `animplay:name` | plays the view model's animation of that name | Decided |
| `take(1)hold` | takes 1 from a hold | Decided |
| `add(1)hold` | adds 1 to a hold | Decided |
| `fill(hold)` / `fill(a*b)` | fills holds to their max for free | Decided |
| `fill(hold)source` | fills a hold to its max with what `source` has, taking it from `source` | Decided |
| `range:1000`, `damage:20` | the action shoots a bullet with this range (in feet) and damage | Decided |
| `wait:3` | the lines after it happen 3 seconds later | Decided |
| `command:"text"` | runs a console command, as if typed in the console | Decided |
| `done` | ends the action | Decided |

**Decided:** `range:` and `damage:` describe one shot, fired together with the rest of its part of the
action.
- **Decided:** `range:` is in feet. Half-Life's maps are built at about 1 unit to an inch (a player is 72
  units, 6 feet tall), so 1 foot is 12 units: `range:1` reaches 12 units, `range:1000` 12000.
- **Proposed:** decimals are allowed (`range:2.5`).
- **Open:** what happens if only one of them is given? I'd suggest a default range of 700 feet (8400
  units, across any map).
- **Open:** spread, more than one pellet (shotguns), and view kick.

### `command:`

**Decided:** `command:"impulse 101"` runs a game console command, the same as typing it in the console.
Several can go in one line separated by `;`, as in the console.

- **Proposed:** a command that needs cheats (`sv_cheats 1`) still needs them from a script.
- **Open:** whether some commands should be refused from a script (`quit`, `bind`, `exec`, ...), so a mod
  someone downloads can't quit the game or rebind their keys. Suggestion: refuse a short list of them.

### `if`

```
if(=0)ammo:
done
.
```

- **Decided:** `if(test)hold:` checks a hold. The lines after it, up to a line with only `.`, run only when
  the check is true.
- **Decided:** a test is `=`, `<`, `>` or `!=` followed by a number, for example `if(<3)ammo:`.
- **Decided:** `done` inside an `if` ends the whole action early. The lines after the `.` don't run. That
  gives an "else": the lines after the `.` run only when the `if` didn't end the action. A toggle:

```
aim
keybind:MOUSE3
if(=0)aimed:
add(1)aimed
done
.
take(1)aimed
done
```

- **Proposed:** an `if` can go inside another `if`. Each one ends with its own `.`.

### `release:`

```
aim
keybind:MOUSE3
add(1)aimed
release:
take(1)aimed
.
done
```

- **Decided:** in an action, the lines before `release:` run when the key is pressed. The lines between
  `release:` and `.` run when the key is let go. This lets a modder choose hold-to-aim (above) or a
  toggle (the `if` example).
- **Proposed:** `release:` only works in custom actions. `fire`, `fire2` and `reload` run for as long as
  their key is held, so they don't need it.

## 6. `lua:` blocks

**Decided:** plain Lua can go in a `lua:` block that ends with a line holding only `.`. It's for things EC
can't do yet.

```
lua:
self.Owner:ViewPunch(Angle(-2, 0, 0))
.
```

- **Proposed:** inside an action, a `lua:` block runs as a step. `self` is the weapon, and holds are
  `self.ec.<name>`. At the top of the file, it runs once when the file loads.
- **Open:** Lua uses `.` in its code (`self.Owner`), and a line with only `.` ends the block. That's
  never valid Lua, so it can't clash, but a modder can't write a `lua:` block that needs a line holding only
  `.`.

## 7. Types

| Type | Becomes | |
|---|---|---|
| `weapon` | a Lua weapon (`SWEP`, see `docs/SWEP_PLAN.md`) | Decided, first |
| `visual` | things drawn on screen (HUD) | Decided, after weapon |
| `entity` | a scripted entity (`ENT`): pickups, chargers, buttons | Decided, after weapon |
| `gamerules` | game rules | Decided, after weapon |
| `script` | general scripting: things that happen on keys, game events and timers (below) | Decided |

Each type has its own settings and commands. This spec covers `weapon`, `script` and `entity` so far.

**Decided:** the first line of a file is `include:` with the types it uses, separated by `*`. A file gets
the commands of every type it includes. `script` can be added to any type, so a weapon can also react to
game events:

```
include:weapon*script
...
announce
when:mapstart
message:"Find the gun!"
done
```

- **Decided:** a file includes at most one of `weapon`, `entity`, `visual` and `gamerules`, because each
  of those makes one thing in the game. `script` can go with any of them, or on its own.
- **Proposed:** when two types have a command with the same name, it does what the main type (the one that
  isn't `script`) says. For example `sound:` in a weapon plays from the player holding it.

### `include:script`

**Decided:** a script works like a weapon, except an action is started by a key, a game event, a timer or
a console command. It needs no weapon in hand.

```
include:script

actions:welcome*medkit*zombies
hold:used(0-1)*kills(0-100)

welcome
when:mapstart
caption:"Welcome to my map"
done

medkit
keybind:H
if(=1)used:
message:"Already used"
done
.
add(25)health
sound:"items/smallmedkit1.wav"
add(1)used
done

zombies
when:npckilled
add(1)kills
if(=10)kills:
trigger:"secret_door"
.
done
```

**Decided:** what starts an action. Each action has one of these:

| Line | Runs the action |
|---|---|
| `keybind:H` | when the key is pressed (and its `release:` part when it's let go) |
| `when:mapstart` | when a map has loaded |
| `when:playerspawn` | when the player spawns |
| `when:npckilled` | when a monster dies |
| `every:5` | every 5 seconds |
| `consolecmd:"heal"` | when `heal` is typed in the console (it becomes a new console command) |

**Decided:** these steps, along with `sound:`, `command:`, `if`, `wait:`, `done`, `add`, `take`, `fill` and
`lua:` from the weapon type:

| Line | Does |
|---|---|
| `message:"text"` | text in the middle of the screen |
| `caption:"text"` | a caption at the bottom of the screen |
| `print:"text"` | text in the console, for testing |
| `give:weapon_mygun` | gives the player a weapon (Half-Life's own or an `.ec` one) |
| `spawn:monster_zombie` | spawns something a few feet in front of the player |
| `trigger:"name"` | fires the map entities with that name, as a button would |
| `explode(damage*radius)` | an explosion where the player is looking. Radius in feet |
| `shake:strength` | shakes the screen |
| `fade:red` | flashes the screen a color |
| `random(1-6)hold` | puts a random number from 1 to 6 in a hold |
| `set(5)hold` | sets a hold to a number |
| `teleport:"name"` | moves the player to the map entity with that name (for example an `info_target`) |
| `changemap:c1a1` | changes to that map |

- **Decided:** the player's `health`, `armor` and `speed` are built-in holds that every type can use, for
  example `add(25)health` or `if(<20)health:`.
- **Proposed:** `set(...)` and `random(...)` also work in the weapon type.
- **Proposed:** `teleport:` can also take a place in feet, `teleport(10*20*5)`, but a named spot is easier
  because the modder doesn't need to look up numbers.
- **Proposed:** `changemap:` works like Half-Life's `changelevel`: the player keeps their weapons and
  health, and the `.ec` holds of weapons go with them.
- **Open:** whether a script's holds reset on a new map or carry over. Suggestion: they carry over
  through level changes and saved games, and reset on a new game.

### `include:entity`

**Decided:** an entity is a thing in the world: a pickup, a health charger, a button, a breakable crate.
Mappers place it in Hammer by its class (the file name), and `spawn:` puts one in the game.

```
include:entity

model:"modname/models/ammobox.mdl"
size:2*2*1
physics:on

actions:pickup
hold:amount(14-100)

pickup
when:touch
give(amount)weapon_mygun.reserve
sound:"items/9mmclip1.wav"
remove
done
```

**Decided:** settings:

| Line | Means |
|---|---|
| `model:"path"` | how it looks |
| `size:w*l*h` | its box, in feet |
| `solid:on` / `solid:off` | whether the player bumps into it |
| `physics:on` | it falls and gets knocked around, like newen's physics props |
| `health:50` | it can be damaged and breaks at 0. Without it, it can't be damaged |

**Decided:** what starts an action:

| Line | When |
|---|---|
| `when:spawn` | it appears |
| `when:touch` | the player walks into it |
| `when:use` | the player presses use on it |
| `when:damaged` | it gets hit |
| `when:destroyed` | its health runs out |
| `when:triggered` | something in the map fires its name (a button or a trigger) |
| `every:5` | every 5 seconds |

**Decided:** steps: those of the script type, plus:

| Line | Does |
|---|---|
| `remove` | the entity disappears |
| `animplay:name` | plays the model's animation |
| `sound:"path"` | plays from the entity, not the player |
| `give(14)weapon_mygun.reserve` | adds 14 to the `reserve` hold of the weapon `weapon_mygun`, if the player has it |

- **Decided:** mappers can change an entity's holds for each one they place: a key named after the hold
  (`amount` = `28`) sets the hold's start for that one entity.
- **Proposed:** a hold's name can go where a number goes, as in `give(amount)`, so the number the mapper set
  is the one given.
- **Proposed:** if the player doesn't have the weapon, or its hold is full, `give(...)` does nothing. An
  `if` can check it first: `if(=0)weapon_mygun.reserve:` reads another weapon's hold the same way.
- **Proposed:** entities don't follow the player to the next map (newen's Lua entities don't).
- **Decided:** no moving entities (doors, lifts) or monsters for now.
- **Open:** an FGD file, so Hammer lists the entity and its holds. The compiler could write one.

## 8. How it compiles (for whoever builds it)

- **Proposed:** the compiler is written in Lua, in `base/lua/includes/`, and hooks into the loader. A `.ec`
  file is read, turned into Lua text and run like any Lua file. It's clean-room work: no code from other
  projects.
- `include:weapon` makes a `SWEP` table. `fire` becomes `SWEP:PrimaryAttack()`, `fire2` becomes
  `SWEP:SecondaryAttack()` and `reload` becomes `SWEP:Reload()`.
- Holds live in the weapon's own table (`self.ec`), which newen already saves with the game.
- `sound:` becomes `self:EmitSound`, `animplay:` becomes `self:SendWeaponAnim`, and `range:`/`damage:`
  become `self:ShootBullet{ distance, damage }`, with the range turned from feet into units (x 12).
- `link:` is checked every frame while the weapon is in hand: the HUD clip and ammo go to the client's
  ammo counter, and `zoom` sets the field of view through the `CalcView` hook.
- `command:` becomes `RunConsoleCommand`.
- `wait:` becomes a timer on the map's clock (`ServerTime`). The waiting state blocks `PrimaryAttack` and
  `SecondaryAttack` through `SetNextPrimaryFire`/`SetNextSecondaryFire`.
- A custom action with a `keybind:` becomes a pair of console commands, `+<class>_<action>` and
  `-<class>_<action>`, like Half-Life's `+attack`. The key is bound to it unless the player already bound
  that key. The press runs the action, and the release runs its `release:` part. They only do something
  while the weapon is in hand.
- **Example:** the `fire` block from section 1 becomes roughly:

```lua
function SWEP:PrimaryAttack()
	if self.ec.ammo == 0 then return end
	self:EmitSound("modname/sounds/fire.wav")
	self:SendWeaponAnim("fire")
	ec.take(self, "ammo", 1)
	self:ShootBullet{ distance = 12000, damage = 20 }
	ec.wait(self, 0.2)
end
```

## 9. Open questions

1. Which commands `command:` refuses (section 5). Suggestion: `quit`, `bind`, `unbind`, `exec`, `alias`
   and anything that writes files.
2. What the "click" on an empty gun is. Suggestion: nothing unless the modder adds `sound:` in the `if`.
3. Defaults for range, plus spread, pellets and view kick (section 5).
4. Whether a weapon being put away cancels its waiting actions (section 4).
5. Whether the compiler writes an FGD file for Hammer (section 7).
6. Whether a short-range hit (like `quickmelee`) should leave bullet holes and blood like a shot does.
   Suggestion: yes for blood, no bullet hole when the range is short.
7. How the proposed rules (`name:`, `slot:`, comments, nested `if`, errors) should look.
8. Whether names are case-sensitive (`Fire` vs `fire`). Suggestion: they aren't.
