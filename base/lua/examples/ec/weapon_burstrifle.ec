// A burst rifle: 3 shots per click, a scope, and a rifle butt hit.
// To try it, copy this file into lua/weapons/ (for example bin/userdata/valve/lua/weapons/),
// then in the console: sv_cheats 1; give weapon_burstrifle

include:weapon

name:"Burst rifle"
slot:3
viewmodel:"models/v_9mmar.mdl"
worldmodel:"models/w_9mmar.mdl"

actions:fire*fire2*reload*scope*bash
hold:ammo(30-30)*reserve(60-120)*scoped(0-1)
link:ammo(hudclip)*reserve(hudammo)*scoped(zoom:30)

// three shots, then a short pause
fire
if(<3)ammo:
sound:"weapons/357_cock1.wav"
wait:0.3
done
.
sound:"weapons/hks1.wav"
animplay:fire1
take(1)ammo
range:1000
damage:12
wait:0.08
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

// one strong single shot, only while scoped
fire2
if(=0)scoped:
done
.
if(=0)ammo:
done
.
sound:"weapons/357_shot1.wav"
animplay:fire2
take(1)ammo
range:2000
damage:40
wait:1
done

reload
if(=30)ammo:
done
.
if(=0)reserve:
done
.
set(0)scoped
sound:"items/9mmclip1.wav"
animplay:reload
wait:1.5
fill(ammo)reserve
done

// press Q to scope in, press again to scope out
scope
keybind:q
if(=0)scoped:
add(1)scoped
done
.
take(1)scoped
done

// hit with the rifle butt
bash
keybind:f
sound:"weapons/cbar_hitbod2.wav"
range:2
damage:35
wait:0.8
done
