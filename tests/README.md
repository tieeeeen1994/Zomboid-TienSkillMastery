# Tests

No game needed: these load the real mod Lua in a real Lua (lupa, 5.5) against mocks of the game's objects. They cover what
the mod does with what the game gives it, not how the game behaves: `docs/test-checklist.md` is for that.

Setup, once per computer (`py` is the Python launcher on Windows; use `python3` on a Mac):

    py -m pip install --target tests/.lupa lupa

Run:

    py tests/run_all.py            every test
    py tests/run_all.py --release  every test, then the release checks; read that report before an upload

Each test also takes the name of a deliberate break, to prove its checks can fail (`py tests/spear_test.py nosend`; the names
are at the top of each file). A break should print FAILED.

| File | Covers |
|---|---|
| `sync_test.py` | Battering Ram shown on other clients, throw flinches, zombie posture on a server |
| `spear_test.py` | Carved spear bonus, and that it stays near but under forged at mastery 10 |
| `torch_test.py` | Torch Fuel on builds, Handicraft tool wear by category |
| `weld_test.py` | Smithing's tool wear and Masterwork on welding and metalworking recipes |
| `partcount_test.py` | Butchering part count: no extra feet or whole birds |
| `parking_test.py` | Only picked masteries' skills are parked: no XP halo for unpicked level-10 skills, anti-cheat-safe moves, the per-skill pace on gains and decay |
| `evasion_test.py` | Evasion: zombie swings made toothless on a dodge and given back, who owns the attack on each side, the server's list of masters, 0-damage player hits |
| `unfazed_test.py` | Unfazed Runner: sprint held off among trees and hedges (not bushes), a bump into a zombie, animal or player a stagger and never a fall, nobody else bumped into mid-stagger and put back after, Toggle to Sprint put back after the stagger while a movement key is held (not after a stop, not for hold to sprint, at most 1.5 s), only for masters, never against the tutorial's sprint setting |
| `falls_test.py` | Safe falls on a port of `updateFalling` at 1x and 5x: safe drops harmless, higher drops one floor lower, non-masters vanilla |
| `stealth_test.py` | Stealth: own-square work noise cut, admin noises and non-masters left alone, a master's melee weapon quieter while held and put back after, guns left alone |
| `distraction_test.py` | Distraction Throw: what is throwable, only from the hand and for a master, the server's checks, the arc (walls, low fences), glass breaking, landing noise and sound by material |
| `knife_test.py` | Knifework safety: a jaw stab protected from its first frame, the lunge only on a jaw stab and never into a group |
| `keepknife_test.py` | Knifework's Keep Knife: the knife given back after vanilla sticks it in the jaw, sure at mastery 10, the same roll on client and server |
| `ram_test.py` | Battering Ram: contact knockdowns, and a zombie attacking the master knocked down within its bite reach |
| `losethem_test.py` | Stealth's Lose Them and Unseen: the server's list of masters, Lose Them timed on the master's game (crouched, out of sight, 3 s) and applied on the zombie's owner, here or through the server, Unseen dropping only new targets of a crouched and still master and walking them on or away, the cleared "last spotted" |
| `crit_test.py` | Firearms crit: a trigger pull with a target crits at vanilla's chance plus the bonus, never for non-masters or NoCriticals guns; the gun's crit chance raised for the shot (Guns of Tien's per-target rolls) and put back |
| `firerate_test.py` | Firearms fire rate for single fire only (vanilla Single, Gunworks RealSingle, no fire mode), never auto or burst: the shot animation, the recoil-delay drain with its 150 ms floor, Gunworks' RPM gate reached through `require` and wrapped at game start; nothing breaks without Gunworks |
| `runreload_test.py` | Running Reload's animation: the hand mask set on a master reloading in the run or sprint state only, set again after the game clears it, cleared after (never someone else's value), remote masters from the server's list; the generated maskingright nodes (mask in every OR group, no `x_extends`, transitions only to generated nodes), and a fresh run of `scripts/make_run_reload.py` into a temporary folder matching them file for file (needs the game and the gun mods installed) |
| `runtransfer_test.py` | Running Reload and the magazine or rounds a reload takes out of a bag: a master's transfer inside their own inventory created without the stop on running (not a non-master's, one to or from outside, or another class), kept while a reload action waits behind it, stopped once when the master runs with none behind it |
| `skillodds_test.py` | Skills tab "1 in N" lines (wall climbing, bumping, weapon wear) shown as what the level changes plus the chance now, from skills, traits, moodles, pain and the weapon in hand; chance lines in % |
| `options_test.py` | Sandbox options: one per effect with the def's default and type (none left over), effect values following them (passives by level, signature amounts, on / off signatures, step levels and values, 0 = off), the defaults while the options are unknown; mastery costs and each skill's contribution to each mastery |
| `preflight.py` | Release report: Lua compiles, translations and labels, scripts, leftovers, values, mod.info |

Lua 5.5 is stricter than the game's Kahlua in places, and it has things Kahlua lacks, so passing here is not proof the
code runs in game. Mocks are plain Lua tables with methods.
