// The example gun from docs/EC_LANGUAGE.md, with Half-Life's own pistol model and sounds.
// To try it, copy this file into lua/weapons/ (for example bin/userdata/valve/lua/weapons/),
// then in the console: sv_cheats 1; give weapon_ec_pistol

include:weapon

name:"EC pistol"
slot:2
viewmodel:"models/v_9mmhandgun.mdl"
worldmodel:"models/w_9mmhandgun.mdl"

actions:fire*fire2*reload*aim*quickmelee
hold:aimed(0-1)*ammo(7-7)*reserve(21-35)*altammo(3-3)
link:ammo(hudclip)*reserve(hudammo)*altammo(hudalt)*aimed(zoom:40)

fire
if(=0)ammo:
done
.
sound:"weapons/pl_gun3.wav"
animplay:shoot
take(1)ammo
range:1000
damage:20
wait:0.2
done

fire2
if(=0)altammo:
done
.
sound:"weapons/357_shot1.wav"
animplay:shoot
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
sound:"items/9mmclip1.wav"
animplay:reload
wait:1.5
fill(ammo)reserve
done

// hold MOUSE3 to aim
aim
keybind:MOUSE3
add(1)aimed
release:
take(1)aimed
.
done

quickmelee
keybind:v
sound:"weapons/cbar_hitbod1.wav"
range:2
damage:50
wait:1
done
