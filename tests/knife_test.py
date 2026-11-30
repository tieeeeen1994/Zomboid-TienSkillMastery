"""Runs the real Combat file against mocks: a Knifework master's jaw stab (crit knife swing) is protected from its
first frame (`ZombieHitReaction=KnifeDeath` set in OnWeaponSwing). The Lunge (2-tile window and the move) needs
sneaking, a jaw stab and no other zombie within 4 tiles that has noticed the player; Executioner works without
sneaking at the knife's own range, but not with a second live zombie within 4 tiles. A swing at nothing drops the
crit vanilla left from the last swing (it played the jaw stab again). A plain stab and a non-master are left alone.

Breaks: noguard (protection variable never set), nocrowd (mastery jaw stabs in a group), nocrit (lunge on a plain stab), stale (a miss keeps the last crit),
nosneak (sneaking changes nothing), sneakall (sneaking ignores aware zombies too),
walklunge (the Lunge without sneaking)."""
import sys
from pathlib import Path

here = Path(__file__).resolve().parent
repo = here.parent
sys.path.insert(0, str(here / '.lupa'))
import lupa

src = (repo / 'Contents/mods/TienSkillMastery/42/media/lua/client/TienSkillMastery_Combat.lua') \
    .read_bytes().decode('utf-8').replace('\r\n', '\n')

m = sys.argv[1] if len(sys.argv) > 1 else ''
if m == 'noguard':
    src = src.replace('player:setVariable("ZombieHitReaction", "KnifeDeath")', '')
if m == 'nocrowd':
    src = src.replace('local function crowded(player)', 'local function crowded(player) do return false end', 1)
if m == 'stale':
    src = src.replace('and M.hasSignature(player, mastery) then', 'and false then', 1)
if m == 'nosneak':
    src = src.replace('if z ~= front and (not sneaking or z:getTarget() == player) then', 'if z ~= front then', 1)
if m == 'sneakall':
    src = src.replace('if z ~= front and (not sneaking or z:getTarget() == player) then', 'if z ~= front and not sneaking then', 1)
if m == 'walklunge':
    src = src.replace('and player:isSneaking() and player:getStats()', 'and player:getStats()', 1)
if m == 'nocrit':
    src = src.replace(' or not player:isCriticalHit() then return end', ' then return end')

lua = lupa.LuaRuntime()
lua.globals().source = src
result = lua.execute(r'''
local out = {}
local clock = 0
function require() end
function isServer() return false end
function getTimestampMs() return clock end
function ZombRandFloat(a, b) return a end
function ZombRand(n) return 0 end
function instanceof(o, c) return o and o.class == c end
ItemTag = { NO_CRITICALS = "nocrit" }
WeaponType = { KNIFE = "knife", getWeaponType = function() return "knife" end }
local handlers = {}
Events = setmetatable({}, { __index = function(t, name)
    local e = { Add = function(f) handlers[name] = handlers[name] or {}; table.insert(handlers[name], f) end }
    rawset(t, name, e)
    return e
end })
local function fire(name, ...) for _, f in ipairs(handlers[name] or {}) do f(...) end end

local function zombie(x, y)
    local z = { x = x, y = y }
    function z.isDead() return false end
    function z.isOnFloor() return false end
    function z.isReanimatedForGrappleOnly() return false end
    function z.getTarget() return z.target end
    function z.getX() return z.x end
    function z.getY() return z.y end
    function z.getZ() return 0 end
    return z
end
local zlist = {}
local square = { getZ = function() return 0 end, isBlockedTo = function() return false end,
    isWindowTo = function() return false end, isFree = function() return true end,
    getX = function() return 0 end, getY = function() return 0 end }
function getCell()
    return { getZombieList = function() return {
                 size = function() return #zlist end, get = function(_, i) return zlist[i + 1] end } end,
             getGridSquare = function() return square end }
end

TienSkillMastery = {
    val = function(p, id) return p.vals[id] or 0 end,
    level = function(p, id) return p.master and 10 or 0 end,
    hasSignature = function(p, id) return p.master == true end,
    roll = function(p, id) return (p.vals[id] or 0) >= 100 end,
    weaponMastery = function(w) return "Knifework" end,
    Relay = {},
}

local function knife()
    local w = { class = "HandWeapon", minR = 0.61, maxR = 0.9 }
    function w.isAimedFirearm() return false end
    function w.hasTag() return false end
    function w.getMinRange() return w.minR end
    function w.getMaxRange() return w.maxR end
    function w.setMinRange(_, v) w.minR = v end
    function w.setMaxRange(_, v) w.maxR = v end
    return w
end

local function player(master, executioner)
    local p = { x = 10, y = 20, crit = false, sneak = true, vars = {}, master = master, w = knife(),
        vals = master and { ["Knifework.SigLunge"] = 2, ["Knifework.Executioner"] = executioner and 100 or 0 } or {} }
    function p.getPlayerNum() return 0 end
    function p.isLocalPlayer() return true end
    function p.isAiming() return false end
    function p.getPrimaryHandItem() return p.w end
    function p.getStats() return { getNumChasingZombies = function() return 1 end } end
    function p.isCriticalHit() return p.crit end
    function p.setCriticalHit(_, b) p.crit = b end
    function p.isDoShove() return false end
    function p.isSneaking() return p.sneak == true end
    function p.getHitInfoList() return { isEmpty = function() return p.miss == true end } end
    function p.getVariableFloat(_, name, def)
        if name == "TargetDist" then return math.sqrt((zlist[1].x - p.x) ^ 2 + (zlist[1].y - p.y) ^ 2) end
        return def
    end
    function p.setVariable(_, k, v) p.vars[k] = v end
    function p.getX() return p.x end
    function p.getY() return p.y end
    function p.setX(_, v) p.x = v end
    function p.setY(_, v) p.y = v end
    function p.getZ() return 0 end
    function p.getCurrentSquare() return square end
    function p.getForwardDirectionX() return 1 end
    function p.getForwardDirectionY() return 0 end
    function p.getCombatSpeed() return 1 end
    function p.setCombatSpeed() end
    function p.getMeleeDelay() return 0 end
    function p.setMeleeDelay() end
    return p
end

assert(load(source))()

-- One swing at a target 1.4 tiles ahead; returns how far the player moved and the protection variable.
local function swing(p, crit, others, dist)
    zlist = { zombie(p.x + (dist or 1.4), p.y) }
    for _, o in ipairs(others or {}) do
        local z = zombie(zlist[1].x + o[1], zlist[1].y + o[2])
        if o[3] then z.target = p end
        zlist[#zlist + 1] = z
    end
    fire("OnPlayerUpdate", p)          -- opens the window
    p.crit, p.vars = crit, {}
    local x0 = p.x
    fire("OnWeaponSwing", p, p.w)
    for i = 1, 20 do clock = clock + 20; fire("OnPlayerUpdate", p) end
    return p.x - x0, p.vars.ZombieHitReaction
end

local moved, var = swing(player(true, false), true)
out[#out + 1] = "jawStabProtected=" .. tostring(var == "KnifeDeath")
out[#out + 1] = "jawStabLunges=" .. tostring(moved > 0.5)
moved = swing(player(true, false), true, nil, 1.95)
out[#out + 1] = "twoTileLungeArrives=" .. tostring(1.95 - moved < 0.62)
moved, var = swing(player(true, true), false)
out[#out + 1] = "executionerProtected=" .. tostring(var == "KnifeDeath" and moved > 0.5)
moved, var = swing(player(true, false), false)
out[#out + 1] = "plainStabNoLunge=" .. tostring(moved == 0 and var == nil)
local p = player(true, false)
p.sneak = false
moved = swing(p, true)
out[#out + 1] = "walkingNoLunge=" .. tostring(moved == 0 and p.w.minR == 0.61)
p = player(true, true)
p.sneak = false
moved, var = swing(p, false, nil, 0.5)
out[#out + 1] = "walkingExecutionerClose=" .. tostring(p.crit and var == "KnifeDeath" and moved == 0)
p = player(true, true)
p.sneak = false
moved, var = swing(p, false, { { 0.5, -2.5 } }, 0.5)
out[#out + 1] = "crowdNoExecutioner=" .. tostring(not p.crit and var == nil)
p = player(true, false)
p.sneak = true
moved = swing(p, true, { { 1.2, 0.8 }, { -0.5, 1.5 } })
out[#out + 1] = "sneakUnawareGroupLunges=" .. tostring(moved > 0.5)
p = player(true, false)
p.sneak = true
moved = swing(p, true, { { 1.2, 0.8, true } })
out[#out + 1] = "sneakAwareZombieNoLunge=" .. tostring(moved == 0 and p.w.minR == 0.61)
moved = swing(player(true, false), true, { { 3, 0 } })
out[#out + 1] = "farZombieLunges=" .. tostring(moved > 0.5)
moved, var = swing(player(false, false), true)
out[#out + 1] = "nonMasterVanilla=" .. tostring(moved == 0 and var == nil)
p = player(true, true)
p.miss = true
moved, var = swing(p, true)
out[#out + 1] = "missDropsStaleCrit=" .. tostring(not p.crit and var == nil and moved == 0)

return table.concat(out, "\n")
''')

print(result)
bad = [line for line in result.split('\n') if line.endswith('=false')]
if bad:
    print('FAILED:', bad)
    sys.exit(1)
print('OK')
