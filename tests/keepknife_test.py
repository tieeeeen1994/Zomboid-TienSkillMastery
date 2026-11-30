"""Runs the real KeepKnife file against mocks: after vanilla's jaw-stab attach, a Knifework master gets the knife back
(zombie's JawStab slot emptied, knife in inventory and hand) at the mastery's chance; sure at 100, never at 0; in
multiplayer the roll is the same on every side (hash of zombie online ID and item ID) and matches the chance overall;
other weapons and a non-matching attached item are left alone.

Breaks: always (keeps at any chance), nohand (knife not put back in the hand), random (MP roll not shared)."""
import sys
from pathlib import Path

here = Path(__file__).resolve().parent
repo = here.parent
sys.path.insert(0, str(here / '.lupa'))
import lupa

src = (repo / 'Contents/mods/TienSkillMastery/42/media/lua/shared/TienSkillMastery_KeepKnife.lua') \
    .read_bytes().decode('utf-8').replace('\r\n', '\n')

m = sys.argv[1] if len(sys.argv) > 1 else ''
if m == 'always':
    src = src.replace('if chance <= 0 then return false end', 'do return true end')
if m == 'nohand':
    src = src.replace('    wielder:setPrimaryHandItem(item)\n', '')
if m == 'random':
    src = src.replace('if isClient() or isServer() then', 'if false then')

lua = lupa.LuaRuntime()
lua.globals().source = src
result = lua.execute(r'''
local out = {}
local mp = false
function require() end
function isClient() return mp end
function isServer() return false end
math.randomseed(3)
function ZombRandFloat(a, b) return a + math.random() * (b - a) end
function instanceof(o, c) return o and o.class == c end
local handler
Events = { OnWeaponHitCharacter = { Add = function(f) handler = f end } }

TienSkillMastery = {
    val = function(p, id) return id == "Knifework.KeepKnife" and p.keep or 0 end,
    weaponMastery = function(w) return w.mastery end,
}

local function item(id, mastery) return { id = id, mastery = mastery or "Knifework", getID = function(s) return s.id end } end

local function setup(keep, it, zid)
    local p = { class = "IsoPlayer", keep = keep, inv = {}, hand = nil }
    p.inventory = {
        contains = function(_, x) for _, v in ipairs(p.inv) do if v == x then return true end end return false end,
        AddItem = function(_, x) p.inv[#p.inv + 1] = x end,
    }
    function p.getInventory() return p.inventory end
    function p.setPrimaryHandItem(_, x) p.hand = x end
    local z = { class = "IsoZombie", jaw = true, slot = it, oid = zid or 7 }
    function z.isJawStabAttach() return z.jaw end
    function z.setJawStabAttach(_, b) z.jaw = b end
    function z.getAttachedItem(_, loc) return loc == "JawStab" and z.slot or nil end
    function z.setAttachedItem(_, loc, x) if loc == "JawStab" then z.slot = x end end
    function z.getOnlineID() return z.oid end
    return p, z
end

local function kept(p, z, it) return z.slot == nil and not z.jaw and p.inventory:contains(it) and p.hand == it end

assert(load(source))()

local k = item(101)
local p, z = setup(100, k)
handler(p, z, k, 1)
out[#out + 1] = "master10Keeps=" .. tostring(kept(p, z, k))

k = item(102)
p, z = setup(0, k)
handler(p, z, k, 1)
out[#out + 1] = "noMasteryStuck=" .. tostring(z.slot == k and z.jaw and p.hand == nil)

k = item(103, "Bludgeoning")
p, z = setup(100, k)
handler(p, z, k, 1)
out[#out + 1] = "otherWeaponLeft=" .. tostring(z.slot == k)

k = item(104)
local other = item(105)
p, z = setup(100, other)
handler(p, z, k, 1)
out[#out + 1] = "otherItemLeft=" .. tostring(z.slot == other)

mp = true
local same, n, hits = true, 0, 0
for zid = 1, 400 do
    local id = 5000 + zid * 13
    local a = item(id); local pa, za = setup(30, a, zid); handler(pa, za, a, 1)
    local b = item(id); local pb, zb = setup(30, b, zid); handler(pb, zb, b, 1)
    if kept(pa, za, a) ~= kept(pb, zb, b) then same = false end
    n = n + 1
    if kept(pa, za, a) then hits = hits + 1 end
end
out[#out + 1] = "mpSidesAgree=" .. tostring(same)
out[#out + 1] = "mpRateNearChance=" .. tostring(math.abs(100 * hits / n - 30) < 8)

return table.concat(out, "\n")
''')

print(result)
bad = [line for line in result.split('\n') if line.endswith('=false')]
if bad:
    print('FAILED:', bad)
    sys.exit(1)
print('OK')
