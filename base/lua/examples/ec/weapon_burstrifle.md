# How weapon_burstrifle.ec works

`weapon_burstrifle.ec` is a rifle that fires 3-shot bursts, has a scope with a strong single shot, and can
hit with its butt. It uses Half-Life's own MP5 model and sounds, so it works without any files of your own.

## Trying it

1. Copy `weapon_burstrifle.ec` into `bin/userdata/valve/lua/weapons/`. The file's name is the weapon's name.
2. Start a map and type `sv_cheats 1; give weapon_burstrifle` in the console.
3. Left click fires a burst, Q scopes in and out, right click fires a scoped shot, F hits with the butt,
   and R reloads.

## The top: what the weapon is

```
include:weapon
```
This file is a weapon, so it can use the weapon commands.

```
name:"Burst rifle"
slot:3
viewmodel:"models/v_9mmar.mdl"
worldmodel:"models/w_9mmar.mdl"
```
It appears in the weapon menu as "Burst rifle" under the 3 key. You hold the MP5 model, and the MP5 model
lies on the floor.

```
actions:fire*fire2*reload*scope*bash
```
These are the five things the rifle can do. Each one gets its own block further down.

```
hold:ammo(30-30)*reserve(60-120)*scoped(0-1)
```
These are the rifle's numbers, written `name(start-max)`:
- `ammo`: rounds in the gun. It starts full at 30.
- `reserve`: spare rounds. It starts at 60 and can hold up to 120.
- `scoped`: 0 means not scoped, 1 means scoped.

```
link:ammo(hudclip)*reserve(hudammo)*scoped(zoom:30)
```
This ties the holds to the game:
- `ammo` is the big number on the HUD's ammo counter.
- `reserve` is the number beside it.
- While `scoped` is 1, the view zooms in to 30 degrees.

You never update the HUD or the zoom yourself. Changing the hold is enough.

## fire: the burst

```
fire
if(<3)ammo:
sound:"weapons/357_cock1.wav"
wait:0.3
done
.
```
If there are fewer than 3 rounds, the gun clicks and stops. The `done` inside the `if` ends the action
early, so the burst never happens. The `wait:0.3` keeps the click from playing every frame while the
button is held. The `.` ends the `if`.

```
sound:"weapons/hks1.wav"
animplay:fire1
take(1)ammo
range:1000
damage:12
wait:0.08
```
This is the first shot. Every line before a `wait:` happens at the same moment: the sound plays, the
animation starts, one round comes off the clip, and a bullet flies 1000 feet for 12 damage. Then the
action pauses for 0.08 seconds.

```
sound:"weapons/hks2.wav"
take(1)ammo
range:1000
damage:12
wait:0.08
sound:"weapons/hks3.wav"
take(1)ammo
range:1000
damage:12
wait:0.4
done
```
The second and third shots work the same way, each with its own sound so the burst doesn't sound flat.
The `wait:0.4` at the end is the pause between bursts. While an action is waiting, `fire` can't start
again, so holding the button fires one burst about every 0.56 seconds.

## fire2: the scoped shot

```
fire2
if(=0)scoped:
done
.
if(=0)ammo:
done
.
```
These are two checks in a row. Right click does nothing unless you're scoped, and nothing if the gun is
empty.

```
sound:"weapons/357_shot1.wav"
animplay:fire2
take(1)ammo
range:2000
damage:40
wait:1
done
```
This is one strong shot: 40 damage, reaching 2000 feet. Then there's a full second before you can shoot
again, with either button.

## reload

```
reload
if(=30)ammo:
done
.
if(=0)reserve:
done
.
```
The rifle doesn't reload when the gun is already full or when there's no spare ammo.

```
set(0)scoped
sound:"items/9mmclip1.wav"
animplay:reload
wait:1.5
fill(ammo)reserve
done
```
Reloading takes you out of the scope straight away. The clip fills 1.5 seconds later, taking only what it
needs from `reserve`: with 12 rounds left in the gun, 18 come out of the reserve. You can't fire during
those 1.5 seconds. If you switch weapons before they're up, the reload is cancelled.

## scope: a toggle on Q

```
scope
keybind:q
if(=0)scoped:
add(1)scoped
done
.
take(1)scoped
done
```
`keybind:q` makes Q start this action. If you're not scoped, it scopes in, and the `done` stops the
action there. If you are scoped, the `if` is skipped, so it goes straight to `take(1)scoped` and scopes
out. The zoom follows `scoped` by itself because of the `link:` line.

Players can move it to another key in the console: `ec_key_weapon_burstrifle_scope e`.

## bash: a melee hit on F

```
bash
keybind:f
sound:"weapons/cbar_hitbod2.wav"
range:2
damage:35
wait:0.8
done
```
A range of 4 feet or less is a melee hit instead of a bullet. It hits whatever is right in front of you
for 35 damage, with blood but no bullet hole. The `wait:0.8` is the swing's recovery: the gun can't fire
until it's over.

## Ideas to change

- **Faster bursts:** lower the `wait:0.08` lines.
- **Full auto:** keep only the first shot in `fire` and end it with `wait:0.1`.
- **Hold to scope:** in `scope`, use `add(1)scoped`, then `release:`, `take(1)scoped`, `.` (see
  `weapon_ec_pistol.ec`'s `aim`).
- **More ammo:** raise the numbers in `reserve(60-120)`.
