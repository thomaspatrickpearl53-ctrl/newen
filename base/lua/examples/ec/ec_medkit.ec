// An example script. To try it, copy this file into lua/autorun/ (for example
// bin/userdata/valve/lua/autorun/), start a map, then press H, or type heal in the console.

include:script

actions:welcome*medkit*heal*zombies
hold:used(0-1)*kills(0-100)

welcome
when:mapstart
caption:"EC is running"
done

// one medkit per map
medkit
keybind:h
if(=1)used:
message:"Already used"
done
.
add(25)health
sound:"items/smallmedkit1.wav"
fade:green
add(1)used
done

heal
consolecmd:"heal"
fill(health)
done

zombies
when:npckilled
add(1)kills
if(=10)kills:
message:"Ten down!"
.
done
