# EC: making mods without Lua

EC is newen's simple mod language. You write a text file ending in `.ec`, put it in the right folder, and
the game turns it into Lua when it loads. You don't need to build or compile anything yourself.

The full rules are in `docs/EC_LANGUAGE.md`. This page is the friendly version.

## The examples in this folder

| File | What it is | Copy it into |
|---|---|---|
| `weapon_burstrifle.ec` | a rifle: 3-shot bursts, a scope, a melee hit (explained line by line in `weapon_burstrifle.md`) | `lua/weapons/` |
| `weapon_ec_pistol.ec` | a pistol with hold-to-aim and quick melee | `lua/weapons/` |
| `ec_ammobox.ec` | an ammo box for the pistol | `lua/entities/` |
| `ec_medkit.ec` | a script: a medkit key and a heal command | `lua/autorun/` |

`lua/` means your own Lua folder, for example `bin/userdata/valve/lua/`. Make the folders if they're not
there. The file's name becomes the thing's name: `weapon_burstrifle.ec` is the weapon
`weapon_burstrifle`. Get a weapon with `sv_cheats 1; give weapon_burstrifle` in the console.

## What a file looks like

Every file has two parts: **settings** at the top, then **actions**.

```
include:weapon                          <- what kind of mod this is

name:"Burst rifle"                      <- settings
viewmodel:"models/v_9mmar.mdl"

actions:fire*reload                     <- everything it can do
hold:ammo(30-30)*reserve(60-120)        <- its numbers

fire                                    <- an action: its name...
sound:"weapons/hks1.wav"                <- ...then one step per line...
take(1)ammo
done                                    <- ...then done
```

- A line starting with `//` is a note for people. The game skips it.
- Blank lines don't matter. Put one before each action so the file is easy to read.
- Capitals don't matter (`Fire` is `fire`), except inside quotes.

## include: what kind of mod

The first line says what the file makes:

| Line | Makes | Goes in |
|---|---|---|
| `include:weapon` | a weapon | `lua/weapons/` |
| `include:entity` | a thing in the world: a pickup, a crate | `lua/entities/` |
| `include:script` | game scripting: keys, events, timers | `lua/autorun/` |

Add `*script` to a weapon or entity to give it the script commands too: `include:weapon*script`. A file
can be only one weapon or entity, so `include:weapon*entity` isn't allowed.

## Holds: the numbers

```
hold:ammo(30-30)*reserve(60-120)*scoped(0-1)
```

A hold is a number with a name, written `name(start-max)`. `reserve(60-120)` starts at 60 and can never go
above 120 or below 0. Use a `(0-1)` hold as an on/off switch: 0 is off, 1 is on.

Each weapon has its own holds. Two guns that both have `ammo` don't share it.

The player's `health`, `armor` and `speed` are holds you can always use: `add(25)health`.

Another weapon's hold is the weapon's name, a dot, and the hold: `weapon_ec_pistol.reserve`.

## Changing holds

| Step | Does |
|---|---|
| `take(1)ammo` | takes 1 |
| `add(1)ammo` | adds 1 |
| `set(5)ammo` | makes it 5 |
| `random(1-6)roll` | a random number from 1 to 6 |
| `fill(ammo)` | fills it to its max, for free |
| `fill(ammo*altammo)` | fills several |
| `fill(ammo)reserve` | fills `ammo` by taking from `reserve`, only as much as fits |

## Links: holds the game shows (weapons)

```
link:ammo(hudclip)*reserve(hudammo)*scoped(zoom:30)
```

A link ties a hold to the game. When the hold changes, the game changes with it:

| Link | The hold is... |
|---|---|
| `hudclip` | the big number on the ammo counter |
| `hudammo` | the number next to it |
| `hudalt` | the secondary ammo counter (like the MP5's grenades) |
| `zoom:30` | a zoom: while it's above 0, the view zooms to 30 degrees |

## Actions

An action is the name, the steps, and `done`. What starts it:

| | Started by |
|---|---|
| `fire`, `fire2`, `reload` in a weapon | the player's own attack, secondary attack and reload keys |
| `keybind:q` | the Q key |
| `when:mapstart`, `when:playerspawn`, `when:npckilled` | game events (scripts) |
| `every:20` | every 20 seconds (scripts and entities) |
| `consolecmd:"heal"` | typing `heal` in the console (scripts) |
| `when:touch`, `when:use`, `when:spawn`, `when:damaged`, `when:destroyed`, `when:triggered` | things happening to an entity |

Players can change a `keybind:` key in the console. Each key has a setting named
`ec_key_<file name>_<action>`, for example `ec_key_weapon_burstrifle_scope e`.

## Everything happens at once, until a wait

All the lines of an action happen at the same moment. `wait:` splits them:

```
sound:"items/9mmclip1.wav"    <- now
animplay:reload               <- now
wait:1.5
fill(ammo)reserve             <- 1.5 seconds later
```

While any action of a weapon is waiting, `fire` and `fire2` can't start. That's how you set a fire rate:
put a `wait:` at the end of `fire`. Other actions, like a scope key, still work during a wait. An action
can't start again while it's still waiting itself, and putting the weapon away cancels its waits.

## if, the dot, and done

```
if(=0)ammo:          <- is ammo 0?
sound:"click.wav"    <-   then click...
done                 <-   ...and stop the action here
.                    <- the dot ends the if
take(1)ammo          <- only reached when ammo wasn't 0
```

- `if(test)hold:` runs the lines below it, up to the `.`, only when the test is true.
- Tests: `=0` equal, `<3` less than, `>1` more than, `!=0` not equal.
- `done` inside an `if` stops the whole action. The lines after the `.` then act as the "otherwise".
- An `if` can go inside another `if`. Each one gets its own `.`.

A toggle is an `if` with a `done`:

```
if(=0)scoped:
add(1)scoped    <- off? turn it on
done
.
take(1)scoped   <- on? turn it off
```

## release: when the key is let go

```
aim
keybind:MOUSE3
add(1)aimed         <- when MOUSE3 goes down
release:
take(1)aimed        <- when MOUSE3 comes up
.
done
```

## Shooting (weapons)

```
range:1000
damage:20
```

`range:` (in feet) and `damage:` make one shot. It fires with everything else before the next `wait:`.
Without a range it's 700 feet. A range of 4 feet or less is a melee hit: it hurts what's right in front of
you, with blood but no bullet hole.

## All the steps

| Step | Does | In |
|---|---|---|
| `sound:"path.wav"` | plays a sound | all |
| `animplay:name` | plays an animation of the model (a wrong name only prints a warning) | weapon, entity |
| `range:` / `damage:` | a shot | weapon |
| `take` `add` `set` `random` `fill` | change holds | all |
| `wait:2` | waits | all |
| `command:"impulse 101"` | runs a console command (not `quit`, `bind`, `exec` and other risky ones) | all |
| `message:"text"` | text in the middle of the screen | script, entity |
| `caption:"text"` | a caption at the bottom | script, entity |
| `print:"text"` | text in the console, for testing | script, entity |
| `give:weapon_shotgun` | gives the player a weapon | script, entity |
| `give(14)weapon_x.reserve` | adds to another weapon's hold | script, entity |
| `spawn:monster_zombie` | spawns something in front of the player | script, entity |
| `trigger:"door1"` | fires map entities with that name, like a button | script, entity |
| `teleport:"spot"` | moves the player to the map entity with that name | script, entity |
| `teleport(10*20*5)` | moves the player to a place, in feet | script, entity |
| `explode(100*10)` | an explosion where the player looks: damage, radius in feet | script, entity |
| `shake:5` | shakes the screen | script, entity |
| `fade:red` | flashes a color: red, green, blue, white, black, yellow, orange, purple | script, entity |
| `changemap:c1a1` | changes the map | script, entity |
| `remove` | the entity disappears | entity |
| `lua:` ... `.` | plain Lua, for anything EC can't do yet | all |

## Entity settings

```
include:entity
model:"models/w_9mmclip.mdl"
size:1*1*1          <- width*length*height in feet
solid:off           <- the player walks through it (on by default)
physics:on          <- it falls and gets knocked around
health:50           <- it can be shot, and breaks at 0
```

## Weapon settings

```
name:"My Gun"           <- name in the weapon menu
slot:3                  <- the number key it's under
slotpos:1               <- its place under that key
viewmodel:"..."         <- the model in your hands
worldmodel:"..."        <- the model on the floor
```

## When something's wrong

A mistake stops the file from loading, and the console says where:

```
[Lua] load: lua/weapons/weapon_burstrifle.ec:24: unknown command "damge"
```

Fix the line and type `lua_reload` to load it again without restarting.

## Not there yet

- `include:visual` (HUD) and `include:gamerules`.
- Spread, shotgun pellets and view kick.
- A script's own holds aren't kept in saved games (a weapon's and an entity's are).
- An action that's waiting when you save doesn't carry on after loading.
