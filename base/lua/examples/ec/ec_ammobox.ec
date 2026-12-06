// An example entity: walk into it for 14 rounds of the EC pistol's reserve ammo.
// To try it, copy this file into lua/entities/ (for example bin/userdata/valve/lua/entities/),
// start a map and type: newen_spawn ec_ammobox

include:entity

model:"models/w_9mmclip.mdl"
size:1*1*1

actions:pickup

pickup
when:touch
if(=35)weapon_ec_pistol.reserve:
done
.
give(14)weapon_ec_pistol.reserve
sound:"items/9mmclip1.wav"
remove
done
