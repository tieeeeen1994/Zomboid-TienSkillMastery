--[[
Tien's Skill Mastery: combat bonuses computed on the attacker's own client (single player too).

Where 42.21 decides each thing (all on the attacking client; in MP the hit packet carries the results):
- Attack speed: `CombatManager.pressedAttack` (~3170) sets `setCombatSpeed(calculateCombatSpeed())` (vanilla: Fitness
  +0.02 and weapon level +0.03 per level, clamped 0.8..1.6, x1.1 on a crit), then `SwipeStatePlayer.enter` (~199)
  fires `OnWeaponSwing(player, weapon)`; the swing anim reads the `CombatSpeed` variable and the hit packet carries it
  (`fields/hit/Player` ~67). So `OnWeaponSwing` multiplies it. Melee only: firearm fire rate uses other variables.
- Melee crit reroll: vanilla rolls the crit in `pressedAttack` (~3254: `Rand.Next(100) < calculateCritChance(the
  closest target)` plus a from-behind extra), before any Lua event, and only when the swing has a target in
  `getHitInfoList()` (filled by `calculateHitInfoList` just before). In `OnWeaponSwing`, a swing that has a target but
  no crit gets, on a roll of the reroll chance, a second roll of vanilla's own crit chance. The target itself cannot be
  read (`HitInfo` is not exposed to Lua), so `calculateCritChance(nil)` is used: its melee branch only tests the target
  with instanceof (PVP strength / weight, zombie toughness); the zombie toughness +-6 is added back from the sandbox,
  clamped 10..90 like vanilla. The from-behind extra is not. Vanilla's exclusions are kept (shove, `NoCriticals` tag,
  knife swings, which only crit on close kills), and vanilla's x1.1 combat speed for a crit is applied with it.
  P(crit) = base + reroll x base.
- Firearm crit (Firearms.Crit, points; user, 2026-11-11: left out while guns felt too strong in 42.21, which turned
  out to be the 42.21 bug that let every failed hit roll on a zombie do full damage). 42.22 rolls a gun's crit once
  per trigger pull, in `pressedAttack` (`CombatManager.isCriticalHit` ~3185: `calculateCritChance(closest target)`,
  plus `ADDITIONAL_CRITICAL_HIT_CHANCE_DEFAULT` from behind, none with `NoCriticals`), before `OnWeaponSwing`. There a
  shot with a target and no crit becomes one with chance bonus / (100 - base), so P(crit) = base + bonus, base being
  vanilla's chance for its target: the zombie at the `TargetDist` that `pressedAttack` stored (~3353). When that is
  not found (a player or animal target), the chance is bonus / 100. Build 42.23 rolls every target again itself
  (`processHit` ~2928, the client's own player, with `calculateCritChance`, after this event), and Guns of Tien's Gun
  Critical Hits option (Default / Enhanced since its 3.34.0 relabel) rolls every target after the first again in
  `OnWeaponHitCharacter`, with `calculateCritChance`, which
  adds the gun's `getCriticalChance()`; so the gun's crit chance is also raised by the bonus for the shot at
  `OnWeaponSwingHitPoint`, like the other fields, and those targets get it too. Client only: a hit on a zombie is
  rolled by the shooter's client in 42.22, hits on players and animals by the server, which this file never reaches.
- `OnWeaponSwingHitPoint(owner, weapon)` (`CombatManager.attackCollisionCheck` ~670) fires before the hit list
  (`calculateHitInfoList`: range = `getMaxRange(owner) x getRangeMod(owner)`), the firearm hit chance
  (`calculateHitChanceData` ~2641: `hitChance + aimingPerkHitChanceModifier x Aiming`) and the damage roll (~783:
  `getMinDamage()` .. `getMaxDamage()`). The trigger pull's firearm crit (42.22) is rolled before it (see Firearm
  crit above); only Guns of Tien's per-target rolls come after it. Knockback is `pushBackMod x knockbackMod x
  shovingMod` (HandWeapon ~2492). So those weapon fields are raised on that weapon instance for the swing and put back
  on the next tick, only where nothing else changed them meanwhile (Gunworks also handles this event). The event
  also fires on the server for firearm hits (`fields/hit/Player` ~168); this file is client only and acts for local
  players only.
- Anti-cheats on the server (42.21): `AntiCheatHitWeapon` refuses a hit farther than the server copy's
  `getMaxRange()` + 5 tiles, `AntiCheatHitDamage` one over 100 damage. Firearm range is raised by at most what stays
  4.5 tiles inside that; melee reach is tiny.
- Aim-in: `updateAimingDelay` (IsoGameCharacter ~11052) drains `0.625 x multiplier x (1 + 0.05 x Aiming + Marksman
  0.1)` per update while aiming with the recoil settled; it runs after `OnPlayerUpdate` in the same update. The drain
  seen since the last update is extended by the bonus with `setAimingDelay`.
- Which mastery: the weapon's (M.weaponMastery: the melee category's mastery, or Firearms for an aimed firearm).
  Effects that a mastery does not define read 0 (Knifework has no crit reroll, Street Fighting no reach).
- Bludgeoning's extra targets (sandbox MultiHitZombies on): `calculateHitInfoList` caps a melee hit list at the
  weapon's `getMaxHitCount()` and builds the list that deals damage after `OnWeaponSwingHitPoint`, so the count is
  raised for the swing like the other fields. Each further target takes less damage (vanilla's split). With the
  option off the count is forced to 1, so the mastery gives reach instead (both steps at mastery 5 and 10).
- v1's Nimble strafe variable (MP only) is gone: Swordsmanship's strafe speed is a position nudge
  (client/TienSkillMastery_Movement.lua).

Phase 2 (2026-11-07):
- Fire rate (Firearms.FireRate), **single fire only** (user, 2026-11-23: no bonus for auto or burst). Single fire =
  `isSingleFire`: the gun's `getFireMode()` is anything but Auto / Burst in either naming (vanilla "Single", Gunworks'
  "RealSingle", no fire mode at all = a gun with one mode such as bolt, pump or semi-only, GoM's double-barrel "Bore").
  That is vanilla's own split: Java treats only "Auto" as automatic (`SwipeStatePlayer.enter` ~183,
  `AntiCheatHitWeapon` ~63, `CombatManager` ~1469), everything else as single shots.
  Vanilla (42.22): a single shot waits for the character's recoil delay (`IsoPlayer` ~2562 / ~4476 call
  `AttemptAttack` only at `getRecoilDelay() <= 0`; set from `HandWeapon.getRecoilDelay(owner)` in `DoAttack`) and
  for the shot animation (`attackStarted`, set in `pressedAttack`, cleared when `SwipeStatePlayer` exits ~444), which
  plays at the `singleShootSpeed` variable (`SwipeStatePlayer.enter` sets it right before `OnWeaponSwing`, which
  scales it; `autoShootSpeed` is left alone). The recoil delay drains 0.625 x multiplier per update (after
  `OnPlayerUpdate`), so the extra share is drained there like aim-in. Anti-cheat (`AntiCheatHitWeapon.isRateExceeded`):
  single-fire hits must average 150 ms or more, so the extra drain never lets a shot come sooner than 150 ms after
  the last one.
  Gunworks guns (`RateOfFire.IsWeaponRegistered`): Gunworks' `WeaponSystems/Utils/RateOfFire.lua` is a module
  (`local RateOfFire = {} ... return RateOfFire`), never a global, so it is reached with `require` (cached; before
  2026-11-23 this file read a global `RateOfFire` that never exists, so Gunworks guns got no bonus and took the
  vanilla path). Its attack hook (`CustomSystemHooks.lua` ~784, `ISReloadWeaponAction.RAFattackHook`, client) calls
  `RateOfFire.canFire` through the module table, which gates every shot by `60000 / getWeaponRPM(weapon)` ms and
  hands that interval to bursts; in RealSingle the trigger also latches (one shot per pull) and nothing fires while
  `isAttackStarted()` (the shot animation, sped up by `singleShootSpeed` as above), and Gunworks sets RecoilDelay to
  1 for its Real* modes (`RateOfFire.lua` ~410), so the vanilla recoil delay barely gates them. So while `canFire`
  runs for a local master holding a single-fire gun, `getWeaponRPM` returns the RPM x (1 + bonus), never pushing an
  interval of 150 ms or more under 150 ms; the recoil-delay drain runs for every single-fire firearm (it is the real
  gate for a registered gun without a Real* mode, e.g. "Bore"). Each gate is the slower of the two, so applying the
  bonus to both gives the bonus once. Bursts and full auto keep Gunworks' own RPM.
- Knifework's attack speed also drains the melee delay faster (`setMeleeDelay`, the stab's `SetMeleeDelay` 8 at
  its end, drained at the same rate as the recoil delay): CombatSpeed alone gives only about two thirds of it.
- Stomp (StreetFighting.StompDamage, any weapon): `CombatManager` ~1043 computes stomp damage after this event as
  rand(0.7, 1) + Strength x 0.2, x the worn shoes' `getStompPower()`; the shoes' stomp power is raised for the swing
  like the weapon fields.
- Executioner (Knifework): vanilla's close kill (a jaw stab) needs the target nearer than the knife's
  `getMinRange()`, at most one chasing zombie and a crit, which vanilla rolls in `pressedAttack` (certain from behind
  on an unaware zombie) before `OnWeaponSwing`. `AttackVars.closeKill` has no getter, so the close kill is found
  the same way: a standing zombie in front within the min range, `getNumChasingZombies() <= 1` and no crowd (see the lunge's "Safety"); then a roll makes
  the swing a crit. Setting it in `OnWeaponSwing` is before the swing anim is chosen (v1's crit reroll relies on it).
- Shove damage (StreetFighting.ShoveDamage) and Ambush (Knifework.Ambush, a zombie whose target is not the attacker)
  go through `OnWeaponHitCharacter` to the zombie's owner (shared/TienSkillMastery_Relay.lua).
]]

if isServer() then return end

require "TienSkillMastery"
require "TienSkillMastery_Relay"
local M = TienSkillMastery

local function isFirearm(weapon)
    return weapon and weapon:isAimedFirearm()
end

-- ---------------------------------------------------------------------------------------------------------------
-- OnWeaponSwing: attack speed and the melee crit roll
-- ---------------------------------------------------------------------------------------------------------------

--- True when pressedAttack found something to hit (vanilla rolls a crit only then).
local function hasTarget(player)
    local list = player:getHitInfoList()
    return list ~= nil and not list:isEmpty()
end

--- Vanilla's melee crit chance without the target: calculateCritChance(nil), plus zombie toughness.
local function meleeCritChance(player)
    local chance = player:calculateCritChance(nil)
    local lore = SandboxVars and SandboxVars.ZombieLore
    local toughness = lore and lore.Toughness
    if toughness == 1 then chance = chance - 6 elseif toughness == 3 then chance = chance + 6 end
    return math.max(10, math.min(90, chance))
end

local lastShot = {}   -- [player num] = getTimestampMs() of the last firearm swing
local startLunge      -- defined with the lunge below

--- Gunworks' RateOfFire module (a `require` module, not a global; see the header), or nil without Gunworks. Looked
--- up only once the game runs (every Lua file is loaded by then, whatever the mod order) and cached.
local rateOfFireModule = nil
local rateOfFireLooked = false
local function rateOfFire()
    if not rateOfFireLooked then
        rateOfFireLooked = true
        local ok, mod = pcall(require, "WeaponSystems/Utils/RateOfFire")
        if ok and type(mod) == "table" then rateOfFireModule = mod end
    end
    return rateOfFireModule
end

--- Single fire (the only mode Firearms.FireRate speeds up; see the header): anything but Auto / Burst, vanilla's
--- names or Gunworks' "Real" ones. No fire mode at all is a one-mode gun (bolt, pump, semi-only).
local MULTI_SHOT = { auto = true, burst = true, realauto = true, realburst = true }
local function isSingleFire(weapon)
    local mode = weapon and weapon:getFireMode()
    return mode == nil or not MULTI_SHOT[string.lower(tostring(mode))]
end

-- ---------------------------------------------------------------------------------------------------------------
-- Knifework's signature, the lunge (phase 3a; reach raised 2026-11-08). A jaw stab (close kill,
-- `CombatManager.calculateAttackVars` ~1400) happens when the best standing target is nearer than the knife's
-- `getMinRange()` (stabbing knives 0.61), there is no window between, the swing is a KNIFE one and at most one zombie
-- chases (`numChasingZombies`; with more, the same distance gives a shove). The target list itself only holds what
-- the knife reaches: `calcValidTargets` (~1439) drops targets past `isMeleeAttackRange` = `getMaxRange()` x
-- `getRangeMod()` (knives 0.8-1.0, mod 1), measured to the target's nearest bone. So the min range alone cannot go
-- past ~0.9 (the 1.5x min range of the first version already covered every reachable target, and the lunge only moved
-- the player for targets 0.61-0.9 away, which is why it felt random). While the conditions hold, min **and** max
-- range are raised to the signature's reach (`Knifework.SigLunge`, tiles). `setMinRange` is per instance and not
-- saved; `setMaxRange` is per instance but **saved** whenever it differs from 1.0 (`HandWeapon.save` ~1329), so both
-- are put back as soon as the conditions end or the knife leaves the hand, and on `OnSave` (GameWindow, before a
-- save; the next update raises them again). In MP only the client's copy changes; the server's `AntiCheatHitWeapon`
-- allows its own max range + 5 tiles.
-- The lunge follows vanilla's own target (2026-11-08; an own search of the zombie list disagreed with vanilla at the
-- edges, nearest-bone distance, swing cone, furniture on the way, so some far jaw stabs had no lunge):
-- `CombatManager.pressedAttack` (~3257) stores the centre distance to the first of its hit list in the player's
-- `TargetDist` variable right before `OnWeaponSwing`, and the standing zombie at that distance is the one. With the
-- signature on, min range = max range, so every standing target the knife can hit is a close kill.
-- No new animation: when a stab starts at a target beyond ~0.6 tiles, the player is moved toward it (real time, up to
-- LUNGE_SPEED tiles a second, slowing near the end, at most LUNGE_MS) until LUNGE_STOP away, over squares the step
-- check allows (orthogonal or diagonal, no wall, window or blocked square; a blocked step slides along one axis).
-- MP: the client owns its position; 5 tiles a second is far under the Speed anti-cheat's 20. The jaw stab itself
-- (`KnifeCrit*` anim nodes, `ZombieHitReaction=KnifeDeath`) hits at the widened max range whether the lunge got there
-- or not. (A purple outline on the target, 2026-11-08, was dropped the same day.)
-- Safety (2026-11-30, user: "jaw stabs can kill the player", bitten mid-stab and lunged into groups):
-- - The lunge runs only for a real jaw stab (the swing is a crit after Executioner's roll). Before, every stab in the
--   window lunged, and a closeKill swing without a crit is a plain stab (`KnifeDefault`, `ZombieHitReaction=Uppercut`):
--   the player was carried a tile into a zombie that survived, with no protection.
-- - The mastery's jaw stabs (this window and Executioner) need no other live zombie within CROWD_RADIUS tiles of the
--   player (user, same day: "it makes me do a jaw stab even when there's several zombies"). Vanilla's own gate,
--   `numChasingZombies <= 1`, counts only zombies whose `target` is the player (`IsoZombie.postUpdateInternal` ~3038),
--   so a group that has not noticed the player, or is after someone else, passed it. 4 tiles covers the lunge: the
--   target is at most 2 away (default reach since 2026-11-30, user; 1.5 before) plus 2 tiles around it. In a crowd the knife keeps its
--   vanilla ranges and only vanilla's own jaw stabs happen. While the player sneaks, a zombie that has not noticed
--   them (`getTarget()` not the player) does not count (user, same day: a sneaking master may lunge into an unaware
--   group; the jaw stab is the quietest attack, a 4-tile world sound against 8-16 for a plain stab, `CombatManager`
--   ~1165, and sneaking slows spotting during the animation).
-- - The Lunge (the widened window and the move) needs the player to sneak (user, same day). Executioner does not: at
--   the knife's own range it still makes close one-on-one stabs jaw stabs, under the crowd rule above.
-- - Vanilla skips a zombie's bite (`AttackState.animEvent` AttackCollisionCheck ~163) while the **player's**
--   `ZombieHitReaction` is `KnifeDeath`, for every zombie, never at Short Blade 4+ (`Rand.NextBool(max(0, 9 - 2 (L +
--   1)))`, `Next(0)` = 0); but `KnifeCrit` sets it at 10% of the animation (`KnifeDefault` event d32350a4, TimePc 0.1),
--   so bites from the side or behind (front ones return earlier while the player's `AttackType` is set) landed during
--   the start, which the lunge fills. A jaw stab now sets it in `OnWeaponSwing` (fired in `SwipeStatePlayer.enter`,
--   nothing clears it before the anim does; `exit` clears it ~442). Every reader sees the value it would have had at
--   10% (the hit at 35%, `CombatManager` ~794 / ~1165 / ~4064). MP: the bite check runs on the zombie owner's client,
--   normally the target's (this one); a zombie owned by another client never saw the variable in vanilla either.
-- ---------------------------------------------------------------------------------------------------------------

local knifeBase = {}    -- [player num] = { weapon, baseMin, baseMax, wideMin, wideMax }
local lunges = {}       -- [player num] = { target, untilMs, lastMs }
local LUNGE_STOP = 0.55
local LUNGE_SPEED = 5.0 -- tiles a second
local LUNGE_MS = 400
local CROWD_RADIUS = 4.0 -- no mastery jaw stab with another live zombie this near the player (tiles); ponytail: fixed, the reach option goes to 3

--- One step between neighbouring squares on one level: orthogonal, or diagonal through either side square.
local function canStep(from, to)
    if not from or not to then return false end
    if from == to then return true end
    if to:getZ() ~= from:getZ() then return false end
    local dx, dy = to:getX() - from:getX(), to:getY() - from:getY()
    if math.abs(dx) > 1 or math.abs(dy) > 1 then return false end
    if dx ~= 0 and dy ~= 0 then
        local cell = getCell()
        local z = from:getZ()
        local sx = cell:getGridSquare(from:getX() + dx, from:getY(), z)
        local sy = cell:getGridSquare(from:getX(), from:getY() + dy, z)
        return (canStep(from, sx) and canStep(sx, to)) or (canStep(from, sy) and canStep(sy, to))
    end
    return not from:isBlockedTo(to) and not from:isWindowTo(to) and to:isFree(false)
end

--- The zombie this swing is aimed at, as vanilla chose it: the standing zombie on this level whose centre distance
--- is the `TargetDist` that `pressedAttack` just stored (nearest match within 0.15, in front). Only while the swing has
--- a hit list (`TargetDist` keeps the last swing's value otherwise).
local function swingTarget(player)
    if not hasTarget(player) then return nil end
    local want = player:getVariableFloat("TargetDist", -1)
    if not want or want <= 0 then return nil end
    local list = getCell() and getCell():getZombieList()
    if not list then return nil end
    local px, py = player:getX(), player:getY()
    local fx, fy = player:getForwardDirectionX(), player:getForwardDirectionY()
    local best, bestDiff = nil, 0.15
    for i = 0, list:size() - 1 do
        local z = list:get(i)
        if z and not z:isDead() and not z:isOnFloor() and math.abs(z:getZ() - player:getZ()) < 0.5 then
            local dx, dy = z:getX() - px, z:getY() - py
            local d = math.sqrt(dx * dx + dy * dy)
            local diff = math.abs(d - want)
            if diff < bestDiff and dx * fx + dy * fy > 0 then
                best, bestDiff = z, diff
            end
        end
    end
    return best
end

--- The zombie a knife stab jaw-stabs: vanilla's target when its centre is nearer than the knife's current min range
--- (vanilla measures to the nearest bone, a little nearer, so this never claims a close kill vanilla does not make).
local function closeKillTarget(player, weapon)
    local z = swingTarget(player)
    if not z then return nil end
    local range = weapon:getMinRange()
    local dx, dy = z:getX() - player:getX(), z:getY() - player:getY()
    if dx * dx + dy * dy < range * range then return z end
    return nil
end

local function isStabbingKnife(player, weapon)
    return weapon and M.weaponMastery(weapon) == "Knifework" and WeaponType.getWeaponType(player) == WeaponType.KNIFE
end

local function restoreKnife(num)
    local k = knifeBase[num]
    if k and k.weapon then
        if math.abs(k.weapon:getMinRange() - k.wideMin) < 0.0001 then k.weapon:setMinRange(k.baseMin) end
        if math.abs(k.weapon:getMaxRange() - k.wideMax) < 0.0001 then k.weapon:setMaxRange(k.baseMax) end
    end
    knifeBase[num] = nil
end

--- True when a live zombie on the player's level other than the would-be target (the nearest one in front) is within
--- CROWD_RADIUS tiles. While sneaking, only zombies whose target is the player count. The target is not known yet when
--- the window opens (vanilla picks the close kill in `pressedAttack`, before `OnWeaponSwing`), hence the nearest in front.
local function crowded(player)
    local list = getCell():getZombieList()
    local px, py, pz = player:getX(), player:getY(), player:getZ()
    local fx, fy = player:getForwardDirectionX(), player:getForwardDirectionY()
    local sneaking = player:isSneaking()
    local near, front, frontD = {}, nil, nil
    for i = 0, list:size() - 1 do
        local z = list:get(i)
        if z and not z:isDead() and not z:isReanimatedForGrappleOnly() and math.abs(z:getZ() - pz) < 0.5 then
            local dx, dy = z:getX() - px, z:getY() - py
            local d = dx * dx + dy * dy
            if d < CROWD_RADIUS * CROWD_RADIUS then
                near[#near + 1] = z
                if dx * fx + dy * fy > 0 and (not frontD or d < frontD) then front, frontD = z, d end
            end
        end
    end
    for _, z in ipairs(near) do
        if z ~= front and (not sneaking or z:getTarget() == player) then return true end
    end
    return false
end

local function updateKnifeWindow(player)
    local num = player:getPlayerNum()
    local weapon = player:getPrimaryHandItem()
    local k = knifeBase[num]
    local reach = weapon and instanceof(weapon, "HandWeapon") and isStabbingKnife(player, weapon)
        and player:isSneaking() and player:getStats():getNumChasingZombies() <= 1 and not crowded(player)
        and M.val(player, "Knifework.SigLunge") or 0
    if k and (reach <= 0 or k.weapon ~= weapon) then
        restoreKnife(num)
        k = nil
    end
    if reach > 0 and not k then
        local baseMin, baseMax = weapon:getMinRange(), weapon:getMaxRange()
        weapon:setMinRange(math.max(baseMin, reach))
        weapon:setMaxRange(math.max(baseMax, reach))
        knifeBase[num] = { weapon = weapon, baseMin = baseMin, baseMax = baseMax,
            wideMin = weapon:getMinRange(), wideMax = weapon:getMaxRange() }
    end
end

-- The widened max range is saved with the item: never let a save see it.
Events.OnSave.Add(function()
    local nums = {}
    for num in pairs(knifeBase) do nums[#nums + 1] = num end
    for _, num in ipairs(nums) do restoreKnife(num) end
end)

startLunge = function(player, weapon)
    local k = knifeBase[player:getPlayerNum()]
    if not k or player:isDoShove() or not player:isCriticalHit() then return end
    local target = swingTarget(player)
    if not target then return end
    local dx, dy = target:getX() - player:getX(), target:getY() - player:getY()
    if math.sqrt(dx * dx + dy * dy) <= LUNGE_STOP + 0.05 then return end
    local now = getTimestampMs()
    lunges[player:getPlayerNum()] = { target = target, untilMs = now + LUNGE_MS, lastMs = now }
end

local function updateLunge(player)
    local num = player:getPlayerNum()
    local l = lunges[num]
    if not l then return end
    local target = l.target
    local now = getTimestampMs()
    if now > l.untilMs or not target or target:isDead() then
        lunges[num] = nil
        return
    end
    local dt = math.min((now - l.lastMs) / 1000, 0.05)
    l.lastMs = now
    local dx, dy = target:getX() - player:getX(), target:getY() - player:getY()
    local d = math.sqrt(dx * dx + dy * dy)
    local left = d - LUNGE_STOP
    if left <= 0.005 then
        lunges[num] = nil
        return
    end
    local speed = LUNGE_SPEED * math.max(0.35, math.min(1, left / 0.3))
    local step = math.min(left, speed * dt)
    if step <= 0 then return end
    local px, py = player:getX(), player:getY()
    local nx, ny = px + dx / d * step, py + dy / d * step
    local cell, z, cur = getCell(), math.floor(player:getZ()), player:getCurrentSquare()
    if canStep(cur, cell:getGridSquare(math.floor(nx), math.floor(ny), z)) then
        player:setX(nx)
        player:setY(ny)
    elseif canStep(cur, cell:getGridSquare(math.floor(nx), math.floor(py), z)) then
        player:setX(nx)
    elseif canStep(cur, cell:getGridSquare(math.floor(px), math.floor(ny), z)) then
        player:setY(ny)
    else
        lunges[num] = nil
    end
end

--- The zombie a shot was aimed at, as vanilla chose it in `pressedAttack`: the live zombie on this level, in front,
--- whose centre distance is the `TargetDist` it stored (within 0.15; on the floor too, unlike `swingTarget`).
local function shotTarget(player)
    if not hasTarget(player) then return nil end
    local want = player:getVariableFloat("TargetDist", -1)
    if not want or want <= 0 then return nil end
    local list = getCell() and getCell():getZombieList()
    if not list then return nil end
    local px, py = player:getX(), player:getY()
    local fx, fy = player:getForwardDirectionX(), player:getForwardDirectionY()
    local best, bestDiff = nil, 0.15
    for i = 0, list:size() - 1 do
        local z = list:get(i)
        if z and not z:isDead() and not z:isReanimatedForGrappleOnly() and math.abs(z:getZ() - player:getZ()) < 0.5 then
            local dx, dy = z:getX() - px, z:getY() - py
            local diff = math.abs(math.sqrt(dx * dx + dy * dy) - want)
            if diff < bestDiff and dx * fx + dy * fy > 0 then
                best, bestDiff = z, diff
            end
        end
    end
    return best
end

--- Vanilla's trigger-pull crit chance for this shot (`CombatManager.isCriticalHit`), or nil when its target is unknown.
local function shotCritChance(player)
    local target = shotTarget(player)
    if not target then return nil end
    local chance = player:calculateCritChance(target)
    if player:isAttackFromBehind() then
        local ok, extra = pcall(function()
            return getCombatConfig():get(CombatConfigKey.ADDITIONAL_CRITICAL_HIT_CHANCE_DEFAULT)
        end)
        if ok and type(extra) == "number" then chance = chance + extra end
    end
    return math.max(0, math.min(100, chance))
end

--- Firearms.Crit on the trigger pull: a shot vanilla did not make a crit becomes one with bonus / (100 - base).
local function firearmCrit(player, weapon)
    local bonus = M.val(player, "Firearms.Crit")
    if bonus <= 0 or player:isCriticalHit() or player:isDoShove() or not hasTarget(player) then return end
    if weapon:hasTag(ItemTag.NO_CRITICALS) then return end
    local base = shotCritChance(player)
    local chance = bonus
    if base then
        if base >= 100 then return end
        chance = 100 * bonus / (100 - base)
    end
    if ZombRandFloat(0, 100) < chance then
        player:setCriticalHit(true)
        player:setCombatSpeed(player:getCombatSpeed() * 1.1)
    end
end

local function onFirearmSwing(player, weapon)
    lastShot[player:getPlayerNum()] = getTimestampMs()
    firearmCrit(player, weapon)
    -- Fire rate: single fire only (user, 2026-11-23), so only the single-shot animation is sped up.
    local rate = M.val(player, "Firearms.FireRate")
    if rate <= 0 or not isSingleFire(weapon) then return end
    local v = player:getVariableFloat("singleShootSpeed", 0)
    if v > 0 then player:setVariable("singleShootSpeed", v * (1 + rate / 100)) end
end

local function onWeaponSwing(player, weapon)
    if not player or not player:isLocalPlayer() or not weapon then return end
    if isFirearm(weapon) then
        onFirearmSwing(player, weapon)
        return
    end
    -- (Conditioning's signature, Heavy Load one level lower, lowers the moodle itself: shared/TienSkillMastery_HeavyLoad.lua.
    -- Vanilla's -0.07 combat speed a level in `calculateCombatSpeed` then follows on its own.)
    local mastery = M.weaponMastery(weapon)
    if not mastery then return end
    local speed = M.val(player, mastery .. ".AttackSpeed")

    -- Vanilla writes the crit flag only for a swing with a target (`CombatManager.pressedAttack` ~3373, the one
    -- `setCriticalHit` caller); a swing at nothing keeps the last swing's, and the `CriticalHit` anim variable reads
    -- it, so after a jaw stab every miss played the jaw stab again (2026-11-30; Executioner and the crit reroll make
    -- crits common). A master's swing at nothing is no crit.
    if player:isCriticalHit() and not hasTarget(player) and M.hasSignature(player, mastery) then
        player:setCriticalHit(false)
    end

    if mastery == "Knifework" and not player:isDoShove() and not player:isCriticalHit()
        and WeaponType.getWeaponType(player) == WeaponType.KNIFE
        and not weapon:hasTag(ItemTag.NO_CRITICALS) and M.roll(player, "Knifework.Executioner")
        and player:getStats():getNumChasingZombies() <= 1 and not crowded(player)
        and closeKillTarget(player, weapon) then
        player:setCriticalHit(true)
    end
    if mastery == "Knifework" then
        -- A crit knife swing is a jaw stab (vanilla clears a knife crit that is no close kill): protected from the
        -- first frame, not from 10% of the animation (see "Safety" above the lunge).
        if player:isCriticalHit() and not player:isDoShove() and WeaponType.getWeaponType(player) == WeaponType.KNIFE
            and M.hasSignature(player, "Knifework") then
            player:setVariable("ZombieHitReaction", "KnifeDeath")
        end
        startLunge(player, weapon)
    end

    if not player:isDoShove() and not player:isCriticalHit() then
        local reroll = M.val(player, mastery .. ".CritReroll")
        if reroll > 0 and ZombRandFloat(0, 100) < reroll and hasTarget(player)
            and not weapon:hasTag(ItemTag.NO_CRITICALS) and WeaponType.getWeaponType(player) ~= WeaponType.KNIFE
            and ZombRand(100) < meleeCritChance(player) then
            player:setCriticalHit(true)
            player:setCombatSpeed(player:getCombatSpeed() * 1.1)
        end
    end

    if speed > 0 then
        player:setCombatSpeed(player:getCombatSpeed() * (1 + speed / 100))
    end
end
Events.OnWeaponSwing.Add(onWeaponSwing)

-- ---------------------------------------------------------------------------------------------------------------
-- OnWeaponSwingHitPoint: per-swing weapon boosts, put back next tick
-- ---------------------------------------------------------------------------------------------------------------

-- Max damage has no plain getter: getMaxDamage() = (raw - min) x sharpness multiplier + min for a sharp weapon
-- whose raw max is above its min (InventoryItem.getSharpnessMultiplier = (sharpness + 1) / 2), else raw.
local function getRawMaxDamage(weapon)
    local shown = weapon:getMaxDamage()
    local min = weapon:getMinDamage()
    if weapon:hasSharpness() and shown > min then
        local s = weapon:getSharpnessMultiplier()
        if s > 0 then return (shown - min) / s + min end
    end
    return shown
end

-- Each field: how to read and write the raw value.
local FIELDS = {
    minDamage = { get = function(w) return w:getMinDamage() end, set = function(w, v) w:setMinDamage(v) end },
    maxDamage = { get = getRawMaxDamage, set = function(w, v) w:setMaxDamage(v) end },
    pushBack = { get = function(w) return w:getPushBackMod() end, set = function(w, v) w:setPushBackMod(v) end },
    maxRange = { get = function(w) return w:getMaxRange() end, set = function(w, v) w:setMaxRange(v) end },
    crit = { get = function(w) return w:getCriticalChance() end, set = function(w, v) w:setCriticalChance(v) end },
    stomp = { get = function(c) return c:getStompPower() end, set = function(c, v) c:setStompPower(v) end },
    maxHit = { get = function(w) return w:getMaxHitCount() end, set = function(w, v) w:setMaxHitCount(v) end },
    aimHit = {
        get = function(w) return w:getAimingPerkHitChanceModifier() end,
        set = function(w, v) w:setAimingPerkHitChanceModifier(v) end,
    },
}

local pending = {}   -- { weapon = w, changes = { { field, before, after } } }

local function change(entry, name, value)
    local f = FIELDS[name]
    local w = entry.weapon
    local before = f.get(w)
    if math.abs(value - before) < 0.00001 then return end
    f.set(w, value)
    table.insert(entry.changes, { field = f, before = before, after = f.get(w) })
end

local function restoreAll()
    for i = #pending, 1, -1 do
        local entry = pending[i]
        for j = #entry.changes, 1, -1 do
            local c = entry.changes[j]
            -- Only undo what is still ours: another mod may have set the field since.
            if math.abs(c.field.get(entry.weapon) - c.after) < 0.0001 then
                c.field.set(entry.weapon, c.before)
            end
        end
        pending[i] = nil
    end
end

local notePush   -- push back (defined below)

local function onHitPoint(owner, weapon)
    if not owner or not instanceof(owner, "IsoPlayer") or not owner:isLocalPlayer() or not weapon then return end
    restoreAll()
    local entry = { weapon = weapon, changes = {} }

    -- Stomp: the worn shoes' stomp power, whatever the weapon.
    if owner:isAimAtFloor() and owner:isDoShove() then
        local stomp = M.val(owner, "StreetFighting.StompDamage")
        local ok, shoes = pcall(function() return owner:getWornItem(ItemBodyLocation.SHOES) end)
        if stomp > 0 and ok and shoes and instanceof(shoes, "Clothing") then
            local shoeEntry = { weapon = shoes, changes = {} }
            change(shoeEntry, "stomp", shoes:getStompPower() * (1 + stomp / 100))
            if #shoeEntry.changes > 0 then table.insert(pending, shoeEntry) end
        end
    end

    if isFirearm(weapon) then
        local aiming = owner:getPerkLevel(Perks.Aiming)
        local hit = M.val(owner, "Firearms.HitChance")
        if hit > 0 and aiming > 0 then
            change(entry, "aimHit", weapon:getAimingPerkHitChanceModifier() + hit / aiming)
        end
        -- For per-target crit rolls after this event (Build 42.23's own in processHit, Guns of Tien's Default / Enhanced);
        -- see Firearm crit above.
        local crit = M.val(owner, "Firearms.Crit")
        if crit > 0 and not weapon:hasTag(ItemTag.NO_CRITICALS) then
            change(entry, "crit", weapon:getCriticalChance() + crit)
        end
        local dmg = M.val(owner, "Firearms.Damage")
        if dmg > 0 then
            -- The firearm damage roll (~783) comes after this event too; the hit packet carries the damage and
            -- AntiCheatHitDamage only refuses > 100.
            local f = 1 + dmg / 100
            change(entry, "maxDamage", getRawMaxDamage(weapon) * f)
            change(entry, "minDamage", weapon:getMinDamage() * f)
        end
        local range = M.val(owner, "Firearms.Range")
        if range > 0 then
            local full = weapon:getMaxRange(owner)
            local room = weapon:getMaxRange() + 4.5 - full
            local add = math.min(full * range / 100, math.max(0, room))
            if add > 0 then change(entry, "maxRange", weapon:getMaxRange() + add) end
        end
    else
        local mastery = M.weaponMastery(weapon)
        local dmg, knock = 0, 0
        if mastery then
            dmg = M.val(owner, mastery .. ".Damage")
            knock = M.val(owner, mastery .. ".Knockback")
            local reach = M.val(owner, mastery .. ".Reach")
            if reach > 0 then change(entry, "maxRange", weapon:getMaxRange() * (1 + reach / 100)) end
            local extra = math.floor(M.val(owner, mastery .. ".ExtraTarget") + 0.0001)
            if extra > 0 then change(entry, "maxHit", weapon:getMaxHitCount() + extra) end
        end
        if dmg > 0 then
            local f = 1 + dmg / 100
            -- Raw max first: it is derived from the current min.
            change(entry, "maxDamage", getRawMaxDamage(weapon) * f)
            change(entry, "minDamage", weapon:getMinDamage() * f)
        end
        if knock > 0 then
            change(entry, "pushBack", weapon:getPushBackMod() * (1 + knock / 100))
        end
    end

    if #entry.changes > 0 then table.insert(pending, entry) end
    notePush(owner, weapon)   -- after the boosts: the cone reaches as far as this swing (Reach included)
end
Events.OnWeaponSwingHitPoint.Add(onHitPoint)

-- Bludgeoning's signature, push back (phase 3b): every swing with a long blunt weapon also staggers back the zombies
-- in a cone in front (120 degrees, `getForwardDirection`) other than the swing's first hit, at 0.01
-- endurance each (taken by the server; no push without the endurance). Noted at `OnWeaponSwingHitPoint`; the hits
-- come right after in the same frame (`OnWeaponHitCharacter` per zombie hit), so the rest are pushed next tick
-- through the relay (shared/TienSkillMastery_Relay.lua). Zombies on the floor and dragged corpses are skipped.
-- Extra targets (2026-11-28): before, every hit zombie was spared, so once the mastery's extra targets hit the
-- zombies that used to be pushed, they only took split damage and flinched. A zombie in its hit reaction still takes
-- the push next tick (actiongroup hitreaction `to_staggerback`: just `bStaggerBack`).
-- Depth = the swing's reach, vanilla's melee test (`IsoGameCharacter.isMeleeAttackRange`: `getMaxRange(owner) x
-- getRangeMod(owner)`, rangeMod 1.2 at Blunt 7+), read after this file's boosts (mastery Reach), + PUSH_REACH
-- (user, 2026-11-28; was a fixed 1.5 tiles; PUSH_REACH 0.5 -> 1, user 2026-11-30). The hits, extra targets
-- included, all use the plain reach. A miss pushes too: `OnWeaponSwingHitPoint` fires on every swing
-- (`SwipeStatePlayer` AttackCollisionCheck -> `CombatManager.attackCollisionCheck`, before the hit list), and a zombie
-- that was not hit takes the stagger from its own state (idle / walktoward / pathfind / lunge `to_staggerback`: just
-- `bStaggerBack`).
local pushes = {}   -- [player num] = { player, zombies = { [zombie] = true }, hit = { [zombie] = true } }
local PUSH_DOT, PUSH_REACH = 0.5, 1.0

notePush = function(owner, weapon)
    if M.weaponMastery(weapon) ~= "Bludgeoning" or owner:isDoShove() or not M.sig(owner, "Bludgeoning.SigPushBack") then
        return
    end
    local list = getCell() and getCell():getZombieList()
    if not list then return end
    local px, py = owner:getX(), owner:getY()
    local fx, fy = owner:getForwardDirectionX(), owner:getForwardDirectionY()
    local depth = weapon:getMaxRange(owner) * weapon:getRangeMod(owner) + PUSH_REACH
    local found = {}
    for i = 0, list:size() - 1 do
        local z = list:get(i)
        if z and not z:isDead() and not z:isOnFloor() and not z:isReanimatedForGrappleOnly()
            and math.abs(z:getZ() - owner:getZ()) < 0.5 then
            local dx, dy = z:getX() - px, z:getY() - py
            local d = math.sqrt(dx * dx + dy * dy)
            if d > 0.001 and d <= depth and (dx * fx + dy * fy) / d > PUSH_DOT then found[z] = true end
        end
    end
    pushes[owner:getPlayerNum()] = { player = owner, zombies = found, hit = {} }
end

Events.OnTick.Add(function()
    for num, p in pairs(pushes) do
        pushes[num] = nil
        local list = {}
        for z in pairs(p.zombies) do
            if not p.hit[z] and not z:isDead() then list[#list + 1] = z end
        end
        if #list > 0 then M.Relay.act(p.player, "pushback", list) end
    end
end)

-- Hamstring falls inside the hit (user, 2026-11-08: the zombie froze in its hit reaction, then fell). Applied a tick
-- later through the relay, the knockdown waited for the flinch to end: the zombie actiongroup takes the knockdown
-- transition only with no hit reaction playing. Vanilla's own knockdowns are decided in the hit itself, right after
-- this event: `IsoZombie` (~4238) `setKnockedDown(wielder.isCriticalHit() || isOnFloor() || isAlwaysKnockedDown())`
-- (only for a zombie this client owns, or in single player; the hit packet carries it to the others), then
-- `shouldBecomeCrawler`, which keeps a `becomeCrawler` already set. So the zombie is made `alwaysKnockedDown` (with
-- become crawler and cannot walk) for this hit, and the flag is put back on the next tick.
local knockRestore = {}   -- [zombie] = its alwaysKnockedDown before the hit
Events.OnTick.Add(function()
    for z, was in pairs(knockRestore) do
        pcall(function() z:setAlwaysKnockedDown(was) end)
        knockRestore[z] = nil
    end
end)

local function hamstringNow(zombie)
    if knockRestore[zombie] == nil then knockRestore[zombie] = zombie:isAlwaysKnockedDown() end
    zombie:setAlwaysKnockedDown(true)
    zombie:setBecomeCrawler(true)
    zombie:setCanWalk(false)
end

local function onWeaponHitCharacter(wielder, target, weapon, damage)
    if not wielder or not instanceof(wielder, "IsoPlayer") or not wielder:isLocalPlayer() then return end
    if not target or not instanceof(target, "IsoZombie") then return end
    -- Only the swing's first hit is spared the push: the extra targets (Bludgeoning.ExtraTarget) take a damage
    -- split (`getHitDamage` by hit index) that rarely staggers them, so they are pushed like the zombies not hit.
    local push = pushes[wielder:getPlayerNum()]
    if push and not push.first then push.first = true; push.hit[target] = true end
    -- Swordsmanship's signature, hamstring (phase 3b): sneaking and aiming with a long blade, every hit goes for the
    -- legs and the zombie gets up crawling (applied on its owner through the relay).
    if not wielder:isDoShove() and weapon and M.weaponMastery(weapon) == "Swordsmanship" and wielder:isSneaking()
        and wielder:isAiming() and not target:isCrawling() and M.sig(wielder, "Swordsmanship.SigHamstring") then
        pcall(hamstringNow, target)
        M.Relay.act(wielder, "hamstring", target)
    end
    if wielder:isDoShove() then
        if not wielder:isAimAtFloor() then M.Relay.hit(wielder, target, "shove") end
        return
    end
    if weapon and M.weaponMastery(weapon) == "Knifework" and target:getTarget() ~= wielder then
        M.Relay.hit(wielder, target, "ambush", damage)
    end
end
Events.OnWeaponHitCharacter.Add(onWeaponHitCharacter)
Events.OnTick.Add(function()
    if #pending > 0 then restoreAll() end
end)

-- ---------------------------------------------------------------------------------------------------------------
-- OnPlayerUpdate: aim-in speed (owner only)
-- ---------------------------------------------------------------------------------------------------------------

local lastDelay = {}
local lastRecoil = {}
local lastMelee = {}
local MIN_SHOT_MS = 150

--- Extends whatever vanilla drained from a delay since the last update by `bonus` percent. `floorFn(now)` may
--- return a minimum the result must keep. Returns the value to remember.
local function drain(prev, now, bonus, setter, minimum)
    if prev and now < prev and now > 0 and bonus > 0 then
        local v = math.max(0, now - (prev - now) * bonus / 100)
        if minimum and v < minimum then v = math.min(now, minimum) end
        if v < now then
            setter(v)
            return v
        end
    end
    return now
end

local function onPlayerUpdate(player)
    if not player or not player:isLocalPlayer() then return end
    local num = player:getPlayerNum()
    local aiming = player:isAiming()

    -- Aim-in speed: extend whatever vanilla drained since our last look.
    local weapon = player:getPrimaryHandItem()
    if aiming and weapon and instanceof(weapon, "HandWeapon") and weapon:isAimedFirearm() then
        local now = player:getAimingDelay()
        local prev = lastDelay[num]
        local bonus = M.val(player, "Firearms.AimSpeed")
        if prev and now < prev and now > 0 and bonus > 0 then
            now = math.max(0, now - (prev - now) * bonus / 100)
            player:setAimingDelay(now)
        end
        lastDelay[num] = now
    else
        lastDelay[num] = nil
    end

    -- Fire rate, single fire only: the recoil delay, never letting a shot come sooner than MIN_SHOT_MS after the
    -- last. Gunworks guns too (their RPM gate is the wrap below; a Real* mode's recoil delay is only 1).
    if weapon and instanceof(weapon, "HandWeapon") and weapon:isAimedFirearm() and isSingleFire(weapon) then
        local bonus = M.val(player, "Firearms.FireRate")
        local now = player:getRecoilDelay()
        local shot = lastShot[num]
        local minimum = nil
        if shot and getTimestampMs() - shot < MIN_SHOT_MS then minimum = 0.001 end
        lastRecoil[num] = drain(lastRecoil[num], now, bonus, function(v) player:setRecoilDelay(v) end, minimum)
    else
        lastRecoil[num] = nil
    end

    -- Knifework's lunge: the jaw-stab window and the lunge itself.
    updateKnifeWindow(player)
    updateLunge(player)

    -- Knifework: the melee delay after a stab.
    if weapon and M.weaponMastery(weapon) == "Knifework" then
        local now = player:getMeleeDelay()
        lastMelee[num] = drain(lastMelee[num], now, M.val(player, "Knifework.AttackSpeed"),
            function(v) player:setMeleeDelay(v) end)
    else
        lastMelee[num] = nil
    end
end
Events.OnPlayerUpdate.Add(onPlayerUpdate)

-- ---------------------------------------------------------------------------------------------------------------
-- Gunworks: its RPM gate, single fire only (see the header). Wrapped at game start, when its module exists.
-- ---------------------------------------------------------------------------------------------------------------

local rpmPlayer = nil   -- the local player whose canFire is running

local function wrapGunworks()
    local rof = rateOfFire()
    if type(rof) ~= "table" or rof.__tsmWrapped then return end
    if type(rof.canFire) ~= "function" or type(rof.getWeaponRPM) ~= "function" then return end
    rof.__tsmWrapped = true
    local canFire, getRPM = rof.canFire, rof.getWeaponRPM
    rof.getWeaponRPM = function(weapon, ...)
        local rpm = getRPM(weapon, ...)
        local player = rpmPlayer
        if player and type(rpm) == "number" and rpm > 0 and weapon == player:getPrimaryHandItem()
            and isSingleFire(weapon) then
            local bonus = M.val(player, "Firearms.FireRate")
            if bonus > 0 then
                local interval = 60000 / rpm
                local faster = math.max(interval / (1 + bonus / 100), math.min(interval, MIN_SHOT_MS))
                rpm = 60000 / faster
            end
        end
        return rpm
    end
    rof.canFire = function(player, weapon, ...)
        local was = rpmPlayer
        rpmPlayer = (player and player.isLocalPlayer and player:isLocalPlayer()) and player or nil
        local results = { pcall(canFire, player, weapon, ...) }
        rpmPlayer = was
        if not results[1] then error(results[2], 0) end
        return unpack(results, 2)
    end
end
Events.OnGameStart.Add(wrapGunworks)
