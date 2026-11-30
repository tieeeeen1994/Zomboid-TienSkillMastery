--[[
Tien's Skill Mastery: Knifework's Keep Knife, a chance (10% a mastery level, sure at 10) that a jaw stab does not
leave the knife stuck in the zombie's jaw (user, 2026-11-30).

How vanilla sticks it (42.22): `CombatManager.getHitDamage` (~968) runs `applyKnifeDeathEffect` for a local attacker
while the attacker's `ZombieHitReaction` is `KnifeDeath`: 1 in (8 + 2 (Short Blade + 1)), 1 in (3 + ...) when the
zombie was attacking (~4062), then `attachKnife` (~4082): the primary hand item leaves the inventory and both hands and
becomes the zombie's attached item "JawStab", `setJawStabAttach(true)`. The roll is Java's own `Rand`, so Lua cannot
change it; the result goes in the hit packet (`fields/hit/Hit.isRemoveKnife`), and the server's `Hit.process` (~153)
runs `attachKnife` on its copies before `target.Hit`. Both sides then fire `OnWeaponHitCharacter` from
`IsoGameCharacter.Hit` (~5919), so each side undoes the attach on its own copy right there: the zombie's "JawStab" slot
is emptied, the knife goes back into the wielder's inventory and primary hand. No packet is needed: the client and the
server each hold the knife again (the server's `setPrimaryHandItem` sends EquipPacket to the owner by itself).

Both sides must agree, so in multiplayer the roll is a hash of the zombie's online ID and the knife's item ID, which
are the same on every side (single player: a plain roll). At mastery 10 the chance is 100 and no roll is made.
Other clients run their own vanilla copy of the attach for the hit they relay; they see the knife in the jaw only when
they lack the attacker's mastery data (cosmetic).
Not restored: the off hand, when the knife was held in both hands (one-handed knives only, in practice).
]]

require "TienSkillMastery"
local M = TienSkillMastery

local function keeps(wielder, zombie, item)
    local chance = M.val(wielder, "Knifework.KeepKnife")
    if chance <= 0 then return false end
    if chance >= 100 then return true end
    if isClient() or isServer() then
        local h = (zombie:getOnlineID() * 7919 + (item:getID() % 100003) * 104729) % 100
        return h < chance
    end
    return ZombRandFloat(0, 100) < chance
end

local function onWeaponHitCharacter(wielder, target, weapon, damage)
    if not weapon or not instanceof(target, "IsoZombie") or not instanceof(wielder, "IsoPlayer") then return end
    if not target:isJawStabAttach() then return end
    local item = target:getAttachedItem("JawStab")
    if item ~= weapon or M.weaponMastery(weapon) ~= "Knifework" or not keeps(wielder, target, item) then return end
    target:setAttachedItem("JawStab", nil)
    target:setJawStabAttach(false)
    local inv = wielder:getInventory()
    if not inv:contains(item) then inv:AddItem(item) end
    wielder:setPrimaryHandItem(item)
end
Events.OnWeaponHitCharacter.Add(onWeaponHitCharacter)
