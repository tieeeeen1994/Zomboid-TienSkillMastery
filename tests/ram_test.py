"""Runs the real Movement file against mocks: Street Fighting's Battering Ram knocks down a zombie on contact (0.65), and
a zombie attacking the master within its bite reach (1.0), but not a zombie that is merely passed at that distance or
one attacking someone else.

Breaks: noattack (attacking zombies only on contact, the old behaviour)."""
import sys
from pathlib import Path

here = Path(__file__).resolve().parent
repo = here.parent
sys.path.insert(0, str(here / '.lupa'))
import lupa

src = (repo / 'Contents/mods/TienSkillMastery/42/media/lua/client/TienSkillMastery_Movement.lua') \
    .read_bytes().decode('utf-8').replace('\r\n', '\n')

m = sys.argv[1] if len(sys.argv) > 1 else ''
if m == 'noattack':
    src = src.replace('d <= BOWL_CONTACT or (d <= ATTACK_REACH and', 'd <= BOWL_CONTACT or (false and')

lua = lupa.LuaRuntime()
lua.globals().source = src
result = lua.execute(r'''
local out = {}
function require() end
function isServer() return false end
function getTimestampMs() return 100000 end
MoodleType = { ENDURANCE = "endurance" }
local handlers = {}
Events = setmetatable({}, { __index = function(t, name)
    local e = { Add = function(f) handlers[name] = f end }
    rawset(t, name, e)
    return e
end })
local acted
TienSkillMastery = {
    sig = function() return true end,
    val = function() return 0 end,
    weaponMastery = function() return nil end,
    Relay = { act = function(p, kind, list) acted = list end },
}
local zlist = {}
function getCell()
    return { getZombieList = function() return {
        size = function() return #zlist end, get = function(_, i) return zlist[i + 1] end } end }
end

local player = {}
function player.isLocalPlayer() return true end
function player.isSprinting() return true end
function player.getMoodles() return { getMoodleLevel = function() return 0 end } end
function player.getX() return 10 end
function player.getY() return 10 end
function player.getZ() return 0 end
function player.setBumpedChr() end
function player.isPlayerMoving() return false end

local function zombie(d, attacking, target)
    local z = { x = 10 + d, y = 10, attacking = attacking, target = target }
    function z.isDead() return false end
    function z.isOnFloor() return false end
    function z.isReanimatedForGrappleOnly() return false end
    function z.getX() return z.x end
    function z.getY() return z.y end
    function z.getZ() return 0 end
    function z.setSolid() end
    function z.getTarget() return z.target end
    function z.isZombieAttacking() return z.attacking end
    return z
end

assert(load(source))()

local function knocked(z)
    zlist, acted = { z }, nil
    handlers.OnPlayerUpdate(player)
    if not acted then return false end
    for _, x in ipairs(acted) do if x == z then return true end end
    return false
end

out[#out + 1] = "contactKnocked=" .. tostring(knocked(zombie(0.5, false, nil)))
out[#out + 1] = "attackerAtBiteReachKnocked=" .. tostring(knocked(zombie(0.95, true, player)))
out[#out + 1] = "passedNotKnocked=" .. tostring(not knocked(zombie(0.95, false, player)))
out[#out + 1] = "otherTargetNotKnocked=" .. tostring(not knocked(zombie(0.95, true, {})))
out[#out + 1] = "beyondReachNotKnocked=" .. tostring(not knocked(zombie(1.2, true, player)))

return table.concat(out, "\n")
''')

print(result)
bad = [line for line in result.split('\n') if line.endswith('=false')]
if bad:
    print('FAILED:', bad)
    sys.exit(1)
print('OK')
