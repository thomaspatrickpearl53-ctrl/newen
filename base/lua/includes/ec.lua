-- EC, newen's simple mod language (docs/EC_LANGUAGE.md).
--
-- ec.Compile turns the text of an .ec file into Lua. Each step's Lua goes on the same line as the step, so
-- Lua's own errors point at the right .ec line. Everything that isn't a step (settings, holds, what starts
-- each action) is gathered into one table at the end, which ec.Finish turns into a SWEP, an ENT or hooks.
-- Each action runs as a coroutine so `wait:` can pause it in the middle of an `if`.

ec = {}
ec.classes = {}   -- class name -> record

local SCRIPT_STEPS = { message = true, caption = true, print = true, give = true, spawn = true, trigger = true,
	explode = true, shake = true, fade = true, teleport = true, changemap = true }
local BUILTIN_HOLDS = { health = 100, armor = 100, speed = 2000 }
local WEAPON_ACTIONS = { fire = true, fire2 = true, reload = true }
local SCRIPT_EVENTS = { mapstart = true, playerspawn = true, npckilled = true }
local ENTITY_EVENTS = { spawn = true, touch = true, use = true, damaged = true, destroyed = true, triggered = true }
local LINKS = { hudclip = true, hudammo = true, hudalt = true, zoom = true }

local SETTINGS = {
	weapon = { name = true, slot = true, slotpos = true, viewmodel = true, worldmodel = true },
	entity = { model = true, size = true, solid = true, physics = true, health = true },
	script = {},
}

---------------------------------------------------------------- compiler

local function trim(s) return s:match("^%s*(.-)%s*$") end

local function unquote(s)
	return s:match('^"(.*)"$') or s
end

-- a Lua literal for plain data
local function literal(v)
	local t = type(v)
	if t == "string" then return string.format("%q", v) end
	if t ~= "table" then return tostring(v) end
	local parts = {}
	for k, x in pairs(v) do
		local key = type(k) == "string" and k:match("^[%a_][%w_]*$") and k or "[" .. literal(k) .. "]"
		parts[#parts + 1] = key .. "=" .. literal(x)
	end
	table.sort(parts)
	return "{" .. table.concat(parts, ",") .. "}"
end

-- ec.Compile(text, chunkname): the Lua for an .ec file, or an error "file:line: what's wrong"
function ec.Compile(src, chunk)
	chunk = chunk or "?"
	local lines = {}
	for l in (src .. "\n"):gmatch("(.-)\r?\n") do lines[#lines + 1] = l end

	local info = { include = {}, settings = {}, holds = {}, links = {}, actions = {}, order = {} }
	local out = {}
	local n   -- the line being read

	local function fail(msg, at) error(chunk .. ":" .. (at or n) .. ": " .. msg, 0) end
	local function emit(code) out[n] = out[n] and out[n] .. " " .. code or code end
	local function num(s, what)
		local v = tonumber(trim(s))
		if not v then fail(what .. " must be a number, not \"" .. trim(s) .. "\"") end
		return v
	end
	local function has(t) return info.include[t] end
	local function needs(t, cmd)
		if not has(t) then fail(cmd .. " needs include:" .. t) end
	end
	local function scriptish(cmd)
		if not (has("script") or has("entity")) then fail(cmd .. " needs include:script") end
	end
	-- a hold this file can read or change: its own, the player's, or another weapon's (weapon_x.reserve)
	local function ref(s)
		s = trim(s):lower()
		if s == "" then fail("missing the hold's name") end
		if info.holds[s] or BUILTIN_HOLDS[s] then return s end
		local cls, h = s:match("^([%w_]+)%.([%w_]+)$")
		if cls then return s end
		fail("unknown hold \"" .. s .. "\" (add it to hold:)")
	end

	local main     -- weapon, entity or script
	local action   -- the action being read
	local stack    -- open blocks inside the action: "if", "release"
	local raw      -- inside a lua: block
	local released -- the action's release: part has ended; only its done is left

	local function step(line, low)
		-- name(...)rest steps
		local cmd, args, rest = low:match("^([%a]+)%((.-)%)(.*)$")
		if cmd then
			local rawrest = line:match("%)(.*)$")
			if cmd == "take" or cmd == "add" or cmd == "set" then
				emit(string.format("ec.%s(c,%q,%s)", cmd, ref(rest), num(args, cmd)))
			elseif cmd == "give" then
				scriptish("give(...)")
				local r = ref(rest)
				if not r:find("%.") then fail("give(...) needs a weapon's hold, like give(14)weapon_mygun.reserve") end
				emit(string.format("ec.add(c,%q,%s)", r, num(args, "give")))
			elseif cmd == "random" then
				local a, b = args:match("^%s*(-?[%d%.]+)%s*%-%s*(-?[%d%.]+)%s*$")
				if not a then fail("random needs a range, like random(1-6)roll") end
				emit(string.format("ec.random(c,%q,%s,%s)", ref(rest), a, b))
			elseif cmd == "fill" then
				local names = {}
				for h in args:gmatch("[^*]+") do names[#names + 1] = ref(h) end
				if #names == 0 then fail("fill needs a hold, like fill(ammo)") end
				if trim(rest) ~= "" then
					if #names > 1 then fail("fill from another hold takes one hold, like fill(ammo)reserve") end
					emit(string.format("ec.fillfrom(c,%q,%q)", names[1], ref(rest)))
				else
					emit("ec.fill(c," .. literal(names) .. ")")
				end
			elseif cmd == "explode" then
				scriptish("explode")
				local d, r = args:match("^%s*([%d%.]+)%s*%*%s*([%d%.]+)%s*$")
				if not d then fail("explode needs damage and radius, like explode(100*10)") end
				emit(string.format("ec.explode(c,%s,%s)", d, r))
			elseif cmd == "teleport" then
				scriptish("teleport")
				local x, y, z = args:match("^%s*(-?[%d%.]+)%s*%*%s*(-?[%d%.]+)%s*%*%s*(-?[%d%.]+)%s*$")
				if not x then fail("teleport(...) needs a place in feet, like teleport(10*20*5)") end
				emit(string.format("ec.teleportto(c,%s,%s,%s)", x, y, z))
			else
				fail("unknown command \"" .. cmd .. "\"")
			end
			if trim(rawrest or "") ~= "" and (cmd == "explode" or cmd == "teleport") then
				fail("nothing goes after " .. cmd .. "(...)")
			end
			return
		end

		if low == "remove" then
			needs("entity", "remove")
			emit("ec.remove(c) do return end")
			return
		end

		local key, value = line:match("^([%a%d]+)%s*:%s*(.-)$")
		if not key then fail("don't know what \"" .. line .. "\" means") end
		key = key:lower()
		local text = unquote(value)
		local q = string.format("%q", text)
		if key == "sound" then emit("ec.sound(c," .. q .. ")")
		elseif key == "animplay" then
			if not (has("weapon") or has("entity")) then fail("animplay needs include:weapon or include:entity") end
			emit("ec.anim(c," .. q .. ")")
		elseif key == "range" then needs("weapon", "range"); emit("c.range=" .. num(value, "range"))
		elseif key == "damage" then needs("weapon", "damage"); emit("c.damage=" .. num(value, "damage"))
		elseif key == "command" then emit("ec.command(c," .. q .. ")")
		elseif key == "message" or key == "caption" or key == "print" or key == "trigger" or key == "teleport"
			or key == "changemap" or key == "spawn" or key == "fade" then
			scriptish(key)
			emit("ec." .. key .. "(c," .. q .. ")")
		elseif key == "give" then scriptish("give"); emit("ec.giveweapon(c," .. q:lower() .. ")")
		elseif key == "shake" then scriptish("shake"); emit("ec.shake(c," .. num(value, "shake") .. ")")
		else fail("unknown command \"" .. key .. "\"") end
	end

	local function trigger(key, value)
		if #stack > 0 then fail(key .. ": goes in the action itself, not inside an if or release") end
		local a = info.actions[action]
		local t = a.triggers
		if key == "keybind" then
			t.keybind = unquote(value)
		elseif key == "when" then
			local ev = unquote(value):lower()
			if SCRIPT_EVENTS[ev] then
				scriptish("when:" .. ev)
				if has("entity") and not has("script") then fail("when:" .. ev .. " needs include:script") end
			elseif ENTITY_EVENTS[ev] then
				needs("entity", "when:" .. ev)
			else
				fail("unknown event \"" .. ev .. "\"")
			end
			t.when = t.when or {}
			t.when[#t.when + 1] = ev
		elseif key == "every" then
			if not (has("script") or has("entity")) then fail("every: needs include:script") end
			t.every = num(value, "every")
			if t.every <= 0 then fail("every: needs a time above 0") end
		elseif key == "consolecmd" then
			needs("script", "consolecmd")
			t.consolecmd = unquote(value)
			if not t.consolecmd:match("^[%w_]+$") then fail("consolecmd: takes one word, like consolecmd:\"heal\"") end
		end
	end

	local function startaction(name)
		action = name
		stack = {}
		info.actions[name].line = n
		emit(string.format("D.actions[%q]=function(c) local self=c.obj", name))
	end

	for i, line in ipairs(lines) do
		n = i
		line = trim(line)
		local low = line:lower()
		if raw then
			if line == "." then
				raw = nil
			else
				emit(lines[i])
			end
		elseif line == "" or line:sub(1, 2) == "//" then
			-- nothing
		elseif not main then
			local inc = low:match("^include%s*:%s*(.+)$")
			if not inc then fail("the file must start with include: (like include:weapon)") end
			for t in inc:gmatch("[^*]+") do
				t = trim(t)
				if not SETTINGS[t] then
					if t == "visual" or t == "gamerules" then fail("include:" .. t .. " isn't made yet") end
					fail("unknown type \"" .. t .. "\"")
				end
				if t ~= "script" then
					if main and main ~= "script" then fail("a file can have one of weapon or entity, plus script") end
					main = t
				end
				main = main or t
				info.include[t] = true
			end
			info.main = main
		elseif not action then
			if low == "lua:" then
				raw = true
			elseif info.actions[low] then
				startaction(low)
			else
				local key, value = line:match("^([%a]+)%s*:%s*(.-)$")
				if not key then fail("don't know what \"" .. line .. "\" means") end
				key = key:lower()
				if key == "actions" then
					for a in value:lower():gmatch("[^*]+") do
						a = trim(a)
						if not a:match("^[%a_][%w_]*$") then fail("\"" .. a .. "\" can't be an action name") end
						if info.actions[a] then fail("action \"" .. a .. "\" is listed twice") end
						info.actions[a] = { triggers = {} }
						info.order[#info.order + 1] = a
					end
				elseif key == "hold" then
					for h in value:lower():gmatch("[^*]+") do
						local name, s, m = trim(h):match("^([%a_][%w_]*)%s*%(%s*(-?[%d%.]+)%s*%-%s*([%d%.]+)%s*%)$")
						if not name then fail("a hold is name(start-max), like ammo(7-7)") end
						if BUILTIN_HOLDS[name] then fail("\"" .. name .. "\" is the player's own hold already") end
						if tonumber(s) > tonumber(m) then fail(name .. " starts above its max") end
						info.holds[name] = { start = tonumber(s), max = tonumber(m) }
					end
				elseif key == "link" then
					needs("weapon", "link")
					for l in value:lower():gmatch("[^*]+") do
						local name, thing, arg = trim(l):match("^([%a_][%w_]*)%s*%(%s*(%a+)%s*:?%s*([%d%.]*)%s*%)$")
						if not name then fail("a link is hold(thing), like ammo(hudclip)") end
						if not info.holds[name] then fail("unknown hold \"" .. name .. "\" (add it to hold: first)") end
						if not LINKS[thing] then fail("unknown link \"" .. thing .. "\"") end
						for h, ln in pairs(info.links) do
							if ln.thing == thing then fail(thing .. " is already linked to " .. h) end
						end
						if thing == "zoom" and arg == "" then fail("zoom needs a field of view, like aimed(zoom:40)") end
						info.links[name] = { thing = thing, arg = tonumber(arg) }
					end
				elseif SETTINGS[main][key] then
					if key == "slot" or key == "slotpos" or key == "health" then
						info.settings[key] = num(value, key)
					elseif key == "size" then
						local w, l, h = value:match("^%s*([%d%.]+)%s*%*%s*([%d%.]+)%s*%*%s*([%d%.]+)%s*$")
						if not w then fail("size is width*length*height in feet, like size:2*2*1") end
						info.settings.size = { tonumber(w), tonumber(l), tonumber(h) }
					elseif key == "solid" or key == "physics" then
						local v = value:lower()
						if v ~= "on" and v ~= "off" then fail(key .. ": is on or off") end
						info.settings[key] = v == "on"
					else
						info.settings[key] = unquote(value)
					end
				elseif SETTINGS.weapon[key] or SETTINGS.entity[key] then
					fail(key .. ": isn't a setting for include:" .. main)
				elseif info.actions[key] == nil and (key == "keybind" or key == "when" or key == "sound") then
					fail(key .. ": goes inside an action")
				else
					fail("unknown setting \"" .. key .. "\"")
				end
			end
		else
			-- inside an action
			local key, value = line:match("^([%a]+)%s*:%s*(.-)$")
			local kl = key and key:lower()
			local test, hold = low:match("^if%s*%((.-)%)(.-):$")
			if released and low ~= "done" then
				fail("only done goes after the end of release:")
			elseif line == "." then
				local top = table.remove(stack)
				if not top then fail("a . with no if, release: or lua: to end") end
				emit(top == "release" and "ec.shoot(c) end" or "end")
				released = top == "release"
			elseif low == "done" then
				if #stack == 0 then
					if not released then emit("ec.shoot(c) end") end
					action, released = nil, nil
				else
					emit("ec.shoot(c) do return end")
				end
			elseif low == "lua:" then
				raw = true
			elseif low == "release:" then
				if #stack > 0 then fail("release: goes in the action itself, not inside an if") end
				if not info.actions[action].triggers.keybind then fail("release: needs a keybind: before it") end
				if info.actions[action].release then fail("release: is here twice") end
				info.actions[action].release = true
				stack[1] = "release"
				emit(string.format("ec.shoot(c) end D.release[%q]=function(c) local self=c.obj", action))
			elseif test then
				local op, v = test:match("^%s*([<>=!]=?)%s*(-?[%d%.]+)%s*$")
				local lua_op = ({ ["="] = "==", ["=="] = "==", ["<"] = "<", [">"] = ">", ["!="] = "~=",
					["<="] = "<=", [">="] = ">=" })[op or ""]
				if not lua_op then fail("an if checks like if(=0)ammo: (= < > or !=)") end
				stack[#stack + 1] = "if"
				emit(string.format("if ec.get(c,%q) %s %s then", ref(hold), lua_op, v))
			elseif low:match("^if") then
				fail("an if looks like if(=0)ammo: with a : at the end")
			elseif kl == "wait" then
				local s = num(value, "wait")
				emit("ec.shoot(c) ec.wait(c," .. s .. ")")
			elseif kl == "keybind" or kl == "when" or kl == "every" or kl == "consolecmd" then
				if stack[1] == "release" then fail(kl .. ": goes before release:") end
				trigger(kl, value)
			else
				step(line, low)
			end
		end
	end
	n = #lines
	if raw then fail("a lua: block has no . at its end") end
	if not main then fail("the file is empty: it must start with include:") end
	if action then fail("action \"" .. action .. "\" has no done at its end", info.actions[action].line) end

	for _, a in ipairs(info.order) do
		local act = info.actions[a]
		if not act.line then fail("action \"" .. a .. "\" is listed in actions: but has no block", 1) end
		local t = act.triggers
		local started = t.keybind or t.when or t.every or t.consolecmd
		if not started and not (main == "weapon" and WEAPON_ACTIONS[a]) then
			fail("nothing starts action \"" .. a .. "\" (give it a keybind: or when:)", act.line)
		end
		if main == "weapon" and WEAPON_ACTIONS[a] then
			t.keybind = nil   -- these follow the player's own attack and reload keys
		end
	end

	local first = "local ec,D=ec,{actions={},release={}}"
	out[1] = out[1] and first .. " " .. out[1] or first
	out[n] = (out[n] and out[n] .. " " or "") .. "return ec.Finish(D," .. literal(info) .. "," .. string.format("%q", chunk) .. ")"
	local code = {}
	for i = 1, n do code[i] = out[i] or "" end
	return table.concat(code, "\n")
end

---------------------------------------------------------------- holds

local function player() return LocalPlayer() end
local function valid(o)
	if type(o) == "table" and not o.IsValid then return true end   -- a script's own state
	local ok, v = pcall(function() return o:IsValid() end)
	return ok and v
end

local function ammoname(rec, hold) return "ec_" .. rec.cls .. "_" .. hold end

local function clamp(v, max)
	if v < 0 then return 0 end
	if max and v > max then return max end
	return v
end

local function holdvals(obj, rec)
	local v = obj.ecv
	if type(v) ~= "table" then
		v = {}
		obj.ecv = v
	end
	return v
end

local function gethold(obj, rec, name)
	local h = rec.info.holds[name]
	local link = rec.info.links[name]
	local isweapon = rec.kind == "weapon" and obj.Clip1
	if isweapon and link then
		if link.thing == "hudclip" then return math.max(obj:Clip1(), 0) end
		if link.thing == "hudammo" or link.thing == "hudalt" then
			local ply = player()
			return IsValid(ply) and ply:GetAmmoCount(ammoname(rec, name)) or 0
		end
	end
	local v = holdvals(obj, rec)[name]
	if v == nil then v = h.start end
	return v
end

local function sethold(obj, rec, name, v)
	local h = rec.info.holds[name]
	v = clamp(v, h.max)
	local link = rec.info.links[name]
	if rec.kind == "weapon" and obj.Clip1 and link then
		if link.thing == "hudclip" then obj:SetClip1(math.floor(v)) return end
		if link.thing == "hudammo" or link.thing == "hudalt" then
			local ply = player()
			if IsValid(ply) then ply:SetAmmo(math.floor(v), ammoname(rec, name)) end
			return
		end
	end
	holdvals(obj, rec)[name] = v
end

-- where a hold name points: (object, record, hold) or the player's own hold's name
local function resolve(c, name)
	if c.rec.info.holds[name] then return c.obj, c.rec, name end
	if BUILTIN_HOLDS[name] then return nil, nil, name end
	local cls, h = name:match("^(.-)%.(.+)$")
	local rec = ec.classes[cls]
	local ply = player()
	if not rec or not rec.info.holds[h] or not IsValid(ply) then return end
	local w = ply:GetWeapon(cls)
	if not w then return end
	return w, rec, h
end

local function getbuiltin(name)
	local ply = player()
	if not IsValid(ply) then return 0 end
	if name == "health" then return ply:Health() end
	if name == "armor" then return ply:Armor() end
	if name == "speed" then return ply:GetMaxSpeed() end
	return 0
end

local function setbuiltin(name, v)
	local ply = player()
	if not IsValid(ply) then return end
	v = math.floor(clamp(v, BUILTIN_HOLDS[name]))
	if name == "health" then
		if v <= 0 then ply:Kill() else ply:SetHealth(v) end
	elseif name == "armor" then ply:SetArmor(v)
	elseif name == "speed" then ply:SetMaxSpeed(v) end
end

function ec.get(c, name)
	local obj, rec, h = resolve(c, name)
	if obj then return gethold(obj, rec, h) end
	if BUILTIN_HOLDS[h or ""] and not rec then return getbuiltin(h) end
	return 0
end

function ec.set(c, name, v)
	local obj, rec, h = resolve(c, name)
	if obj then sethold(obj, rec, h, v)
	elseif BUILTIN_HOLDS[h or ""] and not rec then setbuiltin(h, v) end
end

function ec.add(c, name, v) ec.set(c, name, ec.get(c, name) + v) end
function ec.take(c, name, v) ec.set(c, name, ec.get(c, name) - v) end
function ec.random(c, name, a, b) ec.set(c, name, math.random(math.floor(a), math.floor(b))) end

local function holdmax(c, name)
	local obj, rec, h = resolve(c, name)
	if obj then return rec.info.holds[h].max end
	return BUILTIN_HOLDS[name] or 0
end

function ec.fill(c, names)
	for _, h in ipairs(names) do ec.set(c, h, holdmax(c, h)) end
end

-- fill(ammo)reserve: as much as fits, taken from the other hold
function ec.fillfrom(c, name, from)
	local want = holdmax(c, name) - ec.get(c, name)
	local got = math.min(want, ec.get(c, from))
	if got <= 0 then return end
	ec.set(c, name, ec.get(c, name) + got)
	ec.set(c, from, ec.get(c, from) - got)
end

---------------------------------------------------------------- running actions

-- running[obj][action] = the action's coroutine while it waits; sleeping = the waits
local running = setmetatable({}, { __mode = "k" })
local sleeping = {}

local function now() return ServerTime() end

local function report(co, err)
	print("[EC] " .. debug.traceback(co, tostring(err)))
end

local function resume(entry, ...)
	local c, co = entry.c, entry.co
	local ok, delay = coroutine.resume(co, ...)
	local r = running[c.obj]
	if not ok then
		report(co, delay)
	elseif coroutine.status(co) ~= "dead" then
		running[c.obj] = r or {}
		running[c.obj][c.act] = co
		entry.wake = now() + (tonumber(delay) or 0)
		sleeping[#sleeping + 1] = entry
		return
	end
	if r then
		r[c.act] = nil
		if next(r) == nil then running[c.obj] = nil end
	end
end

-- ec.run(rec, obj, action): starts an action unless it's already waiting
function ec.run(rec, obj, act, extra)
	local fn = act:sub(-8) == ":release" and rec.D.release[act:sub(1, -9)] or rec.D.actions[act]
	if not fn then return end
	local r = running[obj]
	if r and r[act] then return end
	local c = { obj = obj, rec = rec, act = act }
	if extra then for k, v in pairs(extra) do c[k] = v end end
	resume({ c = c, co = coroutine.create(fn) }, c)
end

-- true while any of the object's actions waits (fire and fire2 don't start then)
function ec.busy(obj) return running[obj] ~= nil end

-- stops every waiting action of an object (a weapon put away)
function ec.cancel(obj)
	running[obj] = nil
	for i = #sleeping, 1, -1 do
		if sleeping[i].c.obj == obj then table.remove(sleeping, i) end
	end
end

function ec.wait(c, seconds)
	coroutine.yield(seconds)
end

local function wakeup()
	if #sleeping == 0 then return end
	local t = now()
	local due = {}
	for i = #sleeping, 1, -1 do
		local e = sleeping[i]
		if t >= e.wake then
			table.remove(sleeping, i)
			due[#due + 1] = e
		end
	end
	for i = #due, 1, -1 do
		local e = due[i]
		local r = running[e.c.obj]
		if r then r[e.c.act] = nil end
		if r and next(r) == nil then running[e.c.obj] = nil end
		if valid(e.c.obj) then resume(e) end
	end
end

---------------------------------------------------------------- steps

local function ownerpos(c)
	local ply = player()
	if c.rec.kind == "entity" and valid(c.obj) then return c.obj:GetPos() end
	return IsValid(ply) and ply:GetPos() or Vector(0, 0, 0)
end

function ec.sound(c, name)
	if c.rec.kind ~= "script" and valid(c.obj) and c.obj.EmitSound then
		c.obj:EmitSound(name)
	elseif IsValid(player()) then
		player():EmitSound(name)
	end
end

-- a wrong animation name is a warning (once per name), so the rest of the action still runs
local warned_anim = {}
local function badanim(c, name)
	local key = c.rec.cls .. "/" .. name
	if warned_anim[key] then return end
	warned_anim[key] = true
	print("[EC] " .. c.rec.chunk .. ": animplay: the model has no animation named \"" .. name .. "\"")
end

function ec.anim(c, name)
	local o = c.obj
	if c.rec.kind == "weapon" and o.SendWeaponAnim then
		if not pcall(o.SendWeaponAnim, o, name) then badanim(c, name) end
	elseif c.rec.kind == "entity" and valid(o) then
		local seq = o:LookupSequence(name)
		if seq and seq >= 0 then o:SetSequence(seq) else badanim(c, name) end
	end
end

-- range and damage gathered since the last wait make one shot; short ranges are a melee hit
local MELEE_FEET = 4
function ec.shoot(c)
	if not c.range and not c.damage then return end
	local feet, damage = c.range or 700, c.damage or 10
	c.range, c.damage = nil, nil
	local ply = player()
	if c.rec.kind ~= "weapon" or not IsValid(ply) or not c.obj.ShootBullet then return end
	if feet > MELEE_FEET then
		c.obj:ShootBullet{ distance = feet * 12, damage = damage }
		return
	end
	-- a hit at arm's length: blood, no bullet hole
	local start = ply:EyePos()
	local dir = ply:GetAimVector()
	local tr = util.TraceLine{ start = start, endpos = start + dir * (feet * 12 + 16), filter = ply }
	local hit = tr.Entity
	if tr.Hit and IsValid(hit) and not tr.HitWorld then
		hit:TakeDamage(damage, ply, ply, DMG_CLUB)
		if hit:IsNPC() or hit:IsPlayer() then effects.Blood(tr.HitPos, dir * -1) end
	end
end

-- console commands a downloaded mod may not run: they quit, change keys or write files
local REFUSED = { quit = true, exit = true, bind = true, unbind = true, unbindall = true, exec = true,
	alias = true, writecfg = true, host_writeconfig = true, condump = true, lua_run = true, lua_openscript = true }

function ec.command(c, text)
	for part in text:gmatch("[^;]+") do
		local words = {}
		for w in part:gmatch("%S+") do words[#words + 1] = w end
		local name = words[1] and words[1]:lower()
		if name then
			if REFUSED[name] then
				print("[EC] " .. c.rec.chunk .. ": command: \"" .. name .. "\" isn't allowed from a script")
			else
				RunConsoleCommand(name, select(2, table.unpack(words)))
			end
		end
	end
end

function ec.message(c, text)
	local ply = player()
	if IsValid(ply) then ply:PrintMessage(HUD_PRINTCENTER, text) end
end

function ec.caption(c, text) captions.Add(text) end
function ec.print(c, text) print(text) end
function ec.trigger(c, name) ents.FireTargets(name) end
function ec.changemap(c, map) RunConsoleCommand("changelevel", map) end
function ec.remove(c) if valid(c.obj) then c.obj:Remove() end end

function ec.giveweapon(c, cls)
	local ply = player()
	if IsValid(ply) then ply:Give(cls) end
end

-- where the player is looking, up to the given distance
local function aimpoint(dist)
	local ply = player()
	local start = ply:EyePos()
	return util.TraceLine{ start = start, endpos = start + ply:GetAimVector() * dist, filter = ply }
end

function ec.spawn(c, cls)
	local ply = player()
	if not IsValid(ply) then return end
	local fwd = ply:GetAimVector()
	fwd.z = 0
	fwd:Normalize()
	local start = ply:EyePos()
	local ahead = util.TraceLine{ start = start, endpos = start + fwd * 96, filter = ply }
	local spot = ahead.HitPos - fwd * 32   -- clear of a wall
	local down = util.TraceLine{ start = spot, endpos = spot - Vector(0, 0, 256), filter = ply }
	local e = ents.Create(cls)
	if not IsValid(e) then
		print("[EC] " .. c.rec.chunk .. ": spawn: no such thing \"" .. cls .. "\"")
		return
	end
	e:SetPos(down.HitPos + Vector(0, 0, 4))
	e:Spawn()
end

function ec.explode(c, damage, radius)
	local ply = player()
	if not IsValid(ply) then return end
	local pos = aimpoint(8192).HitPos
	util.BlastDamage(ply, ply, pos, radius * 12, damage)
	effects.Explosion(pos)
end

function ec.shake(c, strength)
	util.ScreenShake(ownerpos(c), strength, 5, 1)
end

local COLORS = { red = { 255, 0, 0 }, green = { 0, 255, 0 }, blue = { 0, 0, 255 }, white = { 255, 255, 255 },
	black = { 0, 0, 0 }, yellow = { 255, 255, 0 }, orange = { 255, 128, 0 }, purple = { 160, 0, 255 } }

function ec.fade(c, name)
	local ply = player()
	local col = COLORS[name:lower()]
	if not col then
		print("[EC] " .. c.rec.chunk .. ": fade: unknown color \"" .. name .. "\"")
		return
	end
	if IsValid(ply) then ply:ScreenFade(SCREENFADE.IN, Color(col[1], col[2], col[3], 160), 0.6, 0.1) end
end

function ec.teleport(c, name)
	local ply = player()
	local spot = ents.FindByName(name)[1]
	if not IsValid(spot) then
		print("[EC] " .. c.rec.chunk .. ": teleport: nothing in the map is named \"" .. name .. "\"")
		return
	end
	if IsValid(ply) then ply:SetPos(spot:GetPos()) end
end

function ec.teleportto(c, x, y, z)
	local ply = player()
	if IsValid(ply) then ply:SetPos(Vector(x * 12, y * 12, z * 12)) end
end

---------------------------------------------------------------- what starts actions

local events = {}     -- event -> list of { rec, act }
local repeats = {}    -- { rec, act, every, next }
local keys = {}       -- { rec, act, cvar }
local held = {}       -- key binding -> the object its press ran on

-- the objects an event runs an action on: a script's state, the player's weapon, every entity of the class
local function targets(rec)
	if rec.kind == "script" then return { rec.state } end
	if rec.kind == "weapon" then
		local ply = player()
		local w = IsValid(ply) and ply:GetWeapon(rec.cls)
		return { w or rec.state }
	end
	return ents.FindByClass(rec.cls)
end

local function fire(event, ...)
	for _, e in ipairs(events[event] or {}) do
		for _, obj in ipairs(targets(e.rec)) do ec.run(e.rec, obj, e.act) end
	end
end

hook.Add("Tick", "ec", function()
	wakeup()
	local t = now()
	for _, r in ipairs(repeats) do
		if not r.next or r.next > t + r.every then r.next = t + r.every end
		if t >= r.next then
			r.next = t + r.every
			for _, obj in ipairs(targets(r.rec)) do ec.run(r.rec, obj, r.act) end
		end
	end
end)

hook.Add("InitPostEntity", "ec", function()
	-- a new map: its clock starts again, so waits from the last one end here
	sleeping = {}
	running = setmetatable({}, { __mode = "k" })
	for _, r in ipairs(repeats) do r.next = nil end
	fire("mapstart")
end)

hook.Add("PlayerSpawn", "ec", function() fire("playerspawn") end)
hook.Add("OnNPCKilled", "ec", function() fire("npckilled") end)

hook.Add("KeyEvent", "ec", function(name, down)
	name = name:lower()
	local ply = player()
	if not IsValid(ply) then return end
	for i, k in ipairs(keys) do
		local bound = k.cvar:GetString():lower()
		if bound == name then
			if down then
				if held[i] then return true end   -- the key repeating
				local obj
				if k.rec.kind == "weapon" then
					local w = ply:GetActiveWeapon()
					if w and w:GetClass() == k.rec.cls then obj = w end
				else
					obj = targets(k.rec)[1]
				end
				if obj then
					held[i] = obj
					ec.run(k.rec, obj, k.act)
					return true
				end
			elseif held[i] then
				local obj = held[i]
				held[i] = nil
				if valid(obj) then ec.run(k.rec, obj, k.act .. ":release") end
				return true
			end
		end
	end
end)

-- zoom: while a linked hold is above 0 and the weapon is in hand
hook.Add("CalcView", "ec", function(ply)
	local w = ply.GetActiveWeapon and ply:GetActiveWeapon()
	local rec = w and ec.classes[w:GetClass()]
	if not rec or not rec.zoom then return end
	if gethold(w, rec, rec.zoom) > 0 then return { fov = rec.info.links[rec.zoom].arg } end
end)

local function register(rec)
	-- a class loaded again (lua_reload or a later file) replaces the old one's triggers
	for _, list in pairs(events) do
		for i = #list, 1, -1 do if list[i].rec.cls == rec.cls then table.remove(list, i) end end
	end
	for i = #repeats, 1, -1 do if repeats[i].rec.cls == rec.cls then table.remove(repeats, i) end end
	for i = #keys, 1, -1 do if keys[i].rec.cls == rec.cls then table.remove(keys, i) end end

	for _, a in ipairs(rec.info.order) do
		local t = rec.info.actions[a].triggers
		for _, ev in ipairs(t.when or {}) do
			if SCRIPT_EVENTS[ev] then
				events[ev] = events[ev] or {}
				table.insert(events[ev], { rec = rec, act = a })
			end
		end
		if t.every then repeats[#repeats + 1] = { rec = rec, act = a, every = t.every } end
		if t.keybind then
			local name = "ec_key_" .. rec.cls .. "_" .. a
			keys[#keys + 1] = { rec = rec, act = a, cvar = CreateConVar(name, t.keybind, FCVAR_ARCHIVE,
				"the key for " .. a .. " in " .. rec.chunk) }
		end
		if t.consolecmd then
			concommand.Add(t.consolecmd, function()
				if not IsValid(player()) then print(t.consolecmd .. ": start a map first") return end
				for _, obj in ipairs(targets(rec)) do ec.run(rec, obj, a) end
			end)
		end
	end
end

---------------------------------------------------------------- the three types

local function initholds(obj, rec)
	local v = holdvals(obj, rec)
	for name, h in pairs(rec.info.holds) do
		if not rec.info.links[name] or rec.info.links[name].thing == "zoom" then
			if v[name] == nil then v[name] = h.start end
		end
	end
end

local function hasevent(rec, ev)
	for _, a in ipairs(rec.info.order) do
		for _, e in ipairs(rec.info.actions[a].triggers.when or {}) do
			if e == ev then return a end
		end
	end
end

local function runevent(rec, obj, ev, extra)
	for _, a in ipairs(rec.info.order) do
		for _, e in ipairs(rec.info.actions[a].triggers.when or {}) do
			if e == ev then ec.run(rec, obj, a, extra) end
		end
	end
end

local function finishweapon(rec)
	local S = SWEP
	if type(S) ~= "table" then error(rec.chunk .. ": a weapon file goes in lua/weapons/", 0) end
	rec.cls = S.ClassName
	local s, info = rec.info.settings, rec.info
	S.PrintName = s.name or rec.cls
	if s.slot then S.Slot = math.max(s.slot - 1, 0) end   -- slot:2 is the 2 key; SWEP counts from 0
	if s.slotpos then S.SlotPos = s.slotpos end
	S.ViewModel = s.viewmodel
	S.WorldModel = s.worldmodel
	S.Primary = S.Primary or {}
	S.Secondary = S.Secondary or {}
	S.Primary.Automatic = true   -- fire runs while the key is held; a wait: at its end is the fire rate
	S.Secondary.Automatic = true

	local clip, ammo, alt
	for name, l in pairs(info.links) do
		if l.thing == "hudclip" then clip = name
		elseif l.thing == "hudammo" then ammo = name
		elseif l.thing == "hudalt" then alt = name
		elseif l.thing == "zoom" then rec.zoom = name end
	end
	S.Primary.ClipSize = clip and info.holds[clip].max or -1
	S.Primary.Ammo = "none"
	if ammo then
		S.Primary.Ammo = ammoname(rec, ammo)
		game.AddAmmoType{ name = S.Primary.Ammo, max = info.holds[ammo].max }
	end
	S.Primary.DefaultClip = (clip and info.holds[clip].start or 0) + (ammo and info.holds[ammo].start or 0)
	S.Secondary.ClipSize = -1
	S.Secondary.Ammo = "none"
	if alt then
		S.Secondary.Ammo = ammoname(rec, alt)
		S.Secondary.DefaultClip = info.holds[alt].start
		game.AddAmmoType{ name = S.Secondary.Ammo, max = info.holds[alt].max }
	end

	function S:Initialize() initholds(self, rec) end
	function S:PrimaryAttack()
		if not ec.busy(self) then ec.run(rec, self, "fire") end
	end
	function S:SecondaryAttack()
		if not ec.busy(self) then ec.run(rec, self, "fire2") end
	end
	function S:Reload() ec.run(rec, self, "reload") end   -- without a reload action, nothing happens
	function S:Holster()
		ec.cancel(self)
		return true
	end
end

local function finishentity(rec)
	local E = ENT
	if type(E) ~= "table" then error(rec.chunk .. ": an entity file goes in lua/entities/", 0) end
	rec.cls = E.ClassName
	local s = rec.info.settings
	E.PrintName = rec.cls
	local size = s.size or { 2, 2, 2 }
	local mins = Vector(-size[1] * 6, -size[2] * 6, 0)
	local maxs = Vector(size[1] * 6, size[2] * 6, size[3] * 12)

	function E:Initialize()
		if s.model then
			util.PrecacheModel(s.model)
			self:SetModel(s.model)
		end
		self:SetSolid(s.solid == false and SOLID_TRIGGER or SOLID_BBOX)
		self:SetSize(mins, maxs)
		if s.physics then self:PhysicsInitBox(mins, maxs) end
		if s.health then
			self.takedamage = DAMAGE_YES
			self:SetHealth(s.health)
		end
		if self.SetUseType then self:SetUseType(SIMPLE_USE) end
		initholds(self, rec)
		runevent(rec, self, "spawn")
	end
	if hasevent(rec, "touch") then
		function E:Touch(other)
			if IsValid(other) and other:IsPlayer() then runevent(rec, self, "touch") end
		end
	end
	-- the player pressing use calls Use with themselves; a map's button or trigger with something else
	if hasevent(rec, "use") or hasevent(rec, "triggered") then
		function E:Use(activator, caller)
			if IsValid(caller) and caller:IsPlayer() then runevent(rec, self, "use")
			else runevent(rec, self, "triggered") end
		end
	end
	if s.health then
		function E:OnTakeDamage()
			runevent(rec, self, "damaged")
			if self:Health() <= 0 and not self.ec_destroyed then
				self.ec_destroyed = true
				runevent(rec, self, "destroyed")
			end
		end
	end
end

-- called by the compiled file: builds the weapon, entity or script and what starts its actions
function ec.Finish(D, info, chunk)
	local rec = { D = D, info = info, kind = info.main, chunk = chunk, state = { ecv = {} } }
	if info.main == "weapon" then
		finishweapon(rec)
	elseif info.main == "entity" then
		finishentity(rec)
	else
		rec.cls = chunk:match("([^/\\]+)%.ec$") or chunk
	end
	initholds(rec.state, rec)
	ec.classes[rec.cls] = rec
	register(rec)
	return rec
end
