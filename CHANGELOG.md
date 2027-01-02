# Changelog

New, changed or removed capabilities, one line each, brief and direct. The section of a release becomes the notes of that release.

## Next

- New: `api.ui.keyboard(opts)` is an on-screen keyboard for menus of the ship, for players on a gamepad. It has numbers, letters, some marks, and icon keys for caps lock, erase, clear, cancel and confirm, each with the symbol of its gamepad button. A player on mouse and keyboard gets none.
- New: `api.player.scale_stamina(fn)` changes how fast sprinting uses up the stamina of a Helldiver.
- New: `api.weapons.define` takes a `first_person` table, which `api.weapons.get` gives back. A first person mod reads from it how to hold, aim and reload the weapon.
- Changed: The hit that the functions of `api.player.scale_damage` get also has an `angle`: how far from where the Helldiver faces it comes from, in degrees.
- Changed: The functions of `api.player.scale_slow` also get the name of the slow, such as `difficult_snow` or `carry_burden`.
- Changed: The answer of `api.player.scale_slow` is followed while a slow lasts, as with a Helldiver who lands in deep snow.
- Changed: A factor function that fails once stays in use. Only one that fails 20 times in a row is left out.
- Fixed: A shield pack dropped during `api.player.bubble` no longer leaves its shield on the Helldiver.

## 1.65.0

- New: `api.weapons.dress(unit, name)` makes a weapon that a mod spawned itself a custom weapon, with the look and the numbers of the definition.
- Fixed: Custom weapons with a model are now hidden during emotes and at the extraction, as other weapons are.

## 1.64.0

- New: `api.player.scale_slow(fn)`, `api.player.add_regen(fn)` and `api.player.scale_detection(fn)` change how much of a slow a Helldiver feels, the health they get back each second, and from how far enemies on patrol raise the alarm.
- New: `api.gear.scale_reload(fn)` and `api.gear.scale_swap(fn)` change how fast a Helldiver reloads each weapon and changes weapons. `api.stratagems.scale_cooldown(fn)` changes cooldowns by stratagem. As with the other factors, those of all mods count together.
- New: `api.player.bubble(points, seconds, unit)` puts a shield around a player for some seconds.
- New: `api.world.ground(material, picture, pos, radius, opts)` draws a picture flat on the ground, such as a ring around a place.
- New: `api.vehicles.driver_of(v)` is the Helldiver who drives a vehicle.
- Changed: The functions of `api.player.scale_damage` also get the hit: who is behind it, whether it is melee, an explosion, a flame or a status, and the element.
- Changed: `api.vehicles.driven(unit)` takes any Helldiver, on any machine.

## 1.63.0

- New: `api.combat.scale_hits(fn)` changes what a hit costs by who lands it and on whom, shields included, and works together across mods: all factors multiply. `api.combat.unscale_hits(fn)` stops one.
- New: Effects can be set for any player of a computer, not only the main one: `api.effects.set(id, value, pad)`, with a pad number, and `api.player.immune(name, on, pad)`. An effect of a mod takes part with `per_player = true`.
- New: Custom weapons take `fire`, which makes a weapon automatic, semi-automatic or both, and `upgrades = {}` for a weapon without upgrades.
- New: `api.weapons.model_of(unit)` is the model drawn over a custom weapon, for mods that change the colors of that model.
- New: `api.encyclopedia` adds pages and entries to the Encyclopedia on the ship, with titles, texts, facts and pictures. Entries can stay unknown until `api.encyclopedia.discover(name)`. Pictures of mods get the same screen lines as the pictures of the game.

## 1.62.0

- New: `api.units.define` makes the units a mod ships known to the game, so weapons, crates, projectiles and grenades of mods can be spawned in missions. The network numbers are the same on every machine, whatever order the mods load in.
- New: Custom weapons take `unit`, a unit of the mod in place of the base, and `upgrades`, the upgrades the Arsenal sells for the weapon. Where not every player runs the mod, the weapon is the base.
- New: Custom perks take `sidearm` and `grenade`, which the Helldiver gets with the perk.
- New: Each upgrade of a custom stratagem takes a `unit`.
- New: Custom armors take `with_helmet`, other models to wear with certain helmets.
- New: `set_unlock(name, rule)` of `api.stratagems`, `api.weapons`, `api.perks` and `api.cosmetics` changes how a custom item is unlocked, so a mod can sell items that are free without that mod.

## 1.61.0

- New: `api.player.scale_speed(fn)` and `api.player.scale_damage(fn)` change how fast a Helldiver moves and what a hit costs them, and work together across mods: all factors multiply. `api.player.unscale(fn)` stops one.
- New: `api.cosmetics.worn_by(unit)` lists the helmet, armor and cape any player wears, custom ones included.
- New: `bot:visit(unit, opts, on_done)` sends a bot to a unit and holds it still there for as long as a mod wants, and `api.bots.nearest(pos, radius, want)` finds the free bot closest to a place.
- New: `api.events` has `on_weapon_fired` and `on_reload_started` for the weapon in hand.
- New: `api.gear.give_magazines(count, slot, unit)` adds magazines to one weapon, and `api.gear.held(unit)` says which weapon a player holds.
- New: `prop:attach(unit, node, opts)` ties a prop to a unit, so it follows that unit, and `prop:detach()` lets go.
- New: Custom weapons and perks take `icon_material`, as custom stratagems do, for icons a mod ships.
- New: `stats.num_uses = false` gives a custom stratagem unlimited uses.
- Changed: The lists of the in-game window and of panels scroll smoothly, and the scroll bar follows the mouse without steps.
- Fixed: Opening the Arsenal with a custom weapon, stratagem or perk made from a DLC item no longer closes the game.
- Fixed: A custom item with a separate unlock made from a DLC item stays locked until that unlock opens, also for players who have the DLC.
- Changed: A part of the library that keeps failing no longer stops the parts after it or switches the library off, and each error is logged once.
- Changed: Steps of `api.game.after` due on the same frame run in the order they were asked for.
- Fixed: `bot:armored` and `bot:heavy` failed on every call, which stopped fight orders limited to armored or heavy enemies. Now they answer.
- Fixed: One bot with an error stopped every bot. Now only that bot stands still.
- Fixed: `api.enemies.near`, `api.enemies.nearest`, `api.player.teleport` and `api.world.camera.place` closed the game when given a position as a plain table. Now a table works, and anything else is refused.
- Fixed: A listener that takes itself off during a hit no longer makes the next listener miss that hit.
- Fixed: Refilling ammunition no longer takes unlimited magazines away from a weapon that has them.
- Fixed: `api.world.part_visible` works from client mods, as it only changes what this player sees.

## 1.60.0

- Changed: Rows of the in-game window now give names 70% of the width and line values up in one column, so steppers, sliders and fields have the same width on every row.
- Changed: Text too long for the space now scrolls back and forth instead of being cut with dots: row names, values, headings, page titles and the page list.

## 1.59.0

- Fixed: `api.stratagems.drop` with a plain `{ x, y, z }` position no longer closes the game.
- Fixed: `api.enemies.spawn_entity`, `api.enemies.force_wave`, `api.world.explode` and `api.audio.play` turn a plain `{ x, y, z }` position into the game's vector, as the other calls do.
- New: `api.game.vector(pos)` turns a plain `{ x, y, z }` table into the game's vector, and answers a vector as it is.

## 1.58.2

- Fixed: The reference for `api.world.shading` said a value goes on again in each new mission. It goes on again at every change of screen, the ship and the title screen included.

## 1.58.1

- New: `page:group(title)` in `api.mod_settings` adds a row that opens a separate page, to split a long page of settings.
- Fixed: A page of settings with more than 12 rows no longer runs off the screen. The rows go on numbered screens with a Page row on top.

## 1.57.0

- New: `api.ui.speech(unit, text, seconds)` shows text from a mod over a Helldiver, in the look of the quick messages (Yes, No, Wait, Move).

## 1.56.0

- New: Memory Bridge option, off by default. While it is on, Lua sent by a developer tool runs in the running game, and the answer goes back to the tool, so a mod can be tried without a restart. The tool is `tools/bridge.py` of the HD1 Lua Modding Skill, and `REFERENCE.md` has the details.
- New: Memory Bridge code runs only alone or in a lobby that isn't public. When a lobby turns public, everything the code left running is undone.
- New: Galactic War and leaderboard results aren't sent from a launch with the Memory Bridge on.
- Fixed: `api.capture` no longer saves a shot while another window is in front of the game. The shot held that window instead of the game.

## 1.55.1

- Fixed: `api.world.pickups` failed when another mod called it, and `api.world.shoot` with `power` left enemies unhurt.

## 1.55.0

- New: `api.ui.chat(text)` says a line in the text chat of the game as this player. Every player sees it, players without the mod too. Free to client mods.
- New: `api.catalog.stratagem_of(unit_path)` finds the stratagem whose crate holds a weapon or a backpack, from the path of the weapon, the pack or the pickup.
- New: `api.world.pickups` gives the `backpack` path and the `stratagem` name of each pickup, and is free to client mods.

## 1.54.0

- New: `api.weapons.define(def)` makes a custom primary or sidearm from a game weapon (the base), with a new name, numbers, icon and model. The network always carries the base, so players without the mod see and play against the base.
- New: teammates with the same mod see the custom model on a custom weapon; everyone else sees the base.
- New: `api.weapons.list`, `get`, `of`, `unlock`, `lock` and `is_unlocked`.
- New: `api.cosmetics.define(def)` makes a custom helmet, armour or cape from a game cosmetic, with a new model. Other players see the base unless they have the same mod. The game save keeps the base, so the save stays good without the mod.
- New: `api.cosmetics.worn`, `list`, `get`, `unlock`, `lock` and `is_unlocked`.
- New: `api.perks.define(def)` makes a custom perk from a game perk: the base effect runs, then the `on_setup`, `on_update` and `on_remove` functions of the mod, on the machine of the owner. Other players see the base.

## 1.53.0

- Fixed: a hidden stratagem that nothing can replace in a loadout stays in the slot. Taking it out moved the later picks up and left the last slot empty, which other players saw as a missing stratagem.

## 1.52.0

- New: `api.mission.board(unit, reach)` takes a Helldiver aboard the landed shuttle from up to 4 metres off the door (the game alone asks for 1.9), through the boarding code of the game.
- New: `bot:board` takes bots aboard from 4 metres by default, set with `opts.reach`.
- New: `bot:fight` takes `secondary.only = "armored"` or `"heavy"`, for mech rockets kept for armored or heavy targets; `bot:armored(enemy)` and `bot:heavy(enemy)` answer the same test.
- New: `bot:throw_satchel(pos)` throws one satchel charge at a point, charged to the distance.
- New: `bot:fight` options for satchel charges: `satchel.every`, `satchel.max`, `satchel.distance` and `satchel.min`.
- Fixed: a grenade order for a bot in a vehicle seat held the second trigger and fired the whole rocket rack of a Walker at once. A bot in a seat no longer throws grenades (`bot:throw_at` answers "seated").
- Fixed: a bot fighting with a satchel charge threw every charge at once, straight down at the feet of the bot; each one now goes to the target, one at a time, never at a target nearer than 6 metres.

## 1.51.0

- New: the Script Profiler option, off by default. Off, the Script Profiler has no page and measures nothing; on, the Script Profiler page still has Hidden.
- New: the in-game window and the Script Profiler in Russian and Simplified Chinese; the Script Profiler texts come from the locales in every language.
- Changed: the value field of a choice or number row takes the width of the widest value it can show, at most half the row, so the arrows stay put as the value changes.
- Changed: `api.catalog.text` answers the name the game has in every language, Cyrillic and Chinese included.

## 1.50.0

- New: Script Profiler, a page of the F6 window. A panel in the top left corner, on a 20% black background, lists every running mod with the time the scripts of the mod take each frame and the FPS that costs; a name too long for the column scrolls. The page sets where it shows (hidden, pause menu only, always), the detail (basic, or with the slowest frame, calls a frame and the total), how many mods it lists, the corner and the text size. Needs Obsidian Launcher 2.0 or later; earlier versions show no page.
- New: while the Script Profiler is not hidden, a report goes to the log of Obsidian API every 10 seconds: the frame time, and for each mod the time, slowest frame, calls and the hooks and parts the time goes to. The parts of the frame of Obsidian API are measured one by one.
- Changed: the folder of Obsidian API in the F6 window comes after the folders of the mods.
- Changed: with Obsidian Launcher 2.0 or later, the controller buttons that open the F6 window follow the input mode chosen for the "Open in-game menu" bind (tap, double tap, press, long press or release).
- Fixed: `catalog.stratagem` and the item lists checked every item against the paid packs on each call, which cost several milliseconds a frame for a mod that looks stratagems up every frame. The answers are now kept for 5 seconds, and `catalog.stratagem` looks up one name.

## 1.50.0-beta.2

- Fixed: `catalog.stratagem` and the item lists checked every item against the paid packs on each call, which cost several milliseconds a frame for a mod that looks stratagems up every frame. The answers are now kept for 5 seconds, and `catalog.stratagem` looks up one name.
- Changed: wider gaps between the columns of the Script Profiler panel.

## 1.50.0-beta.1

- New: Script Profiler, a page of the F6 window. A panel in the top left corner, on a 20% black background, lists every running mod with the time the scripts of the mod take each frame and the FPS that costs; a name too long for the column scrolls. The page sets where it shows (hidden, pause menu only, always), the detail (basic, or with the slowest frame, calls a frame and the total), how many mods it lists, the corner and the text size. Needs a loader with `obsidian.profiler`.
- New: while the Script Profiler is not hidden, a report goes to the log of Obsidian API every 10 seconds: the frame time, and for each mod the time, slowest frame, calls and the hooks and parts the time goes to. The parts of the frame of Obsidian API are measured one by one.
- Changed: the folder of Obsidian API in the F6 window comes after the folders of the mods.

## 1.49.0

- Fixed: a client mod listening through `api.events` hears events in any lobby, also while a session or hybrid mod has the API wait for a cleared lobby. Listeners of session mods still wait.
- Changed: with a session or hybrid mod requiring the API, Mod Settings in the pause menu, screenshots, the map, music and `api.lobby` keep working in a lobby that isn't cleared; effects, edits, bots and the rest of what changes the shared game still wait for a cleared lobby.

## 1.48.0

- New: `api.world.pickups` lists the weapons, backpacks and ammo lying on the ground and `api.world.remove_pickup` deletes one for every machine the way the game itself destroys one. The owner removes at once, the host asks the owner, any other client is refused.
- New: effects `aim_move_speed` and `reload_move_speed` set how fast the player moves while aiming or reloading, and let a weapon that holds the player in place be walked with.
- Fixed: a bot holds the aim for a moment before the first shot of a weapon, longer and until the barrel is level with a heavy weapon, so a recoilless rifle no longer fires at the ground.
- Fixed: `bot:deliver` drops the thing once the game counts the drop-off as near and the bot can get no closer, and walks to a spot beside a collection point it cannot enter.
- Fixed: nil results of a game function survive the hooks of the API, so a hooked function that answers nil still answers nil.
- Fixed: with the Third Person Camera mod, a bot behind the camera gets the off-screen arrow on the side where it stands, not a name mirrored onto the screen.
- Fixed: with the Third Person Camera mod, bots no longer pass as a player at a pad, so the camera stays on the player and bots keep their own aim and buttons.
- Fixed: with the Third Person Camera mod, `api.world.cursor` answers the point under the crosshair.
- Changed: manual stratagem unlocks stay in `obsidian.storage` on a loader without `obsidian.save_data`.
- Changed: manual unlocks of custom stratagems (`api.stratagems.unlock`) go with the save through `obsidian.save_data`. Unlocks kept before this move to the Official save only.

## 1.46.0

- New: bare bots show the off-screen arrow of the game, on every machine; the HUD card stays away.
- New: `bot:add_ammo` adds magazines or rounds through the command of the game.
- New: `api.brain` `engages` and `burst`; a "threat" fight leaves far enemies that haven't noticed the squad alone, holds fire on anything behind cover and fires automatic rifles in short bursts.
- Changed: navigating bots keep a body-width off pit rims, stand rather than walk on with no route, look further ahead with speed, are checked last of every walk source, and return to the last solid spot when knocked over an edge.
- Changed: a bot whose follow spot is across a pit or a long way round takes a spot on the near side of the leader.

## 1.45.0

- New: `api.nav` finds walking routes around walls, pits, lava, deep water and danger zones with rays over a grid: `path`, `walkable`, `walk_clear`, `zones`, `available`, `search_grid`.
- New: `api.brain`, the pure decisions bots use: weapon choice by threat, target commitment, aim window, blast and line-of-fire checks, formation spots, sprinting, grenades.
- New: `bot:navigate` routes and guards the walking of a bot; `bot:movement` adds smooth turning, spacing, varied spots, strafing and sprinting to catch up; `bot:auto_grenades` throws grenades by rule.
- New: `fight` weapon "threat" saves support and heavy weapons for what deserves them, commits to one target, and never fires a blast that would catch a friend.
- New: `api.gear.blast` gives the blast radius of what a weapon fires; `api.enemies.tentacles` lists the tentacles of the Impaler, and they count in `api.bots.hazards` and in the close attacks of `avoid_shots`.
- Changed: bare bots start out of the camera framing and the screen leash, and can spawn off the screen.

## 1.40.0

- New: `api.stratagems.hide(name)` takes a game stratagem out of the Arsenal, the Loadout screen, the default and saved loadouts and the mission inventory; `unhide` and `is_hidden` go with it.
- New: `api.stratagems.carry(name)` gives every player a stratagem as an extra entry in missions, beyond the 8 loadout slots, and the HUDs of other players show it; `uncarry` and `is_carried` go with it.
- New: `api.stratagems.share_cooldown(name)` puts the whole squad on one cooldown for a stratagem; `unshare_cooldown` and `is_shared` go with it.
- Changed: when several stratagems share an arrow code, the one the player holds and can use wins.
- Changed: the Loadout screen filters and orders the lists the game reads, so a custom stratagem sits beside the base there too.

## 1.39.1

- Changed: the label of the F6 key says "Open in-game menu" in French, Spanish, Portuguese and Chinese too, as in English since 1.36.2.

## 1.39.0

- New: `bot:operate(unit, opts, on_done)` works a terminal to the end: objective terminals, the extraction beacon and hidden objects. Arrows go in one frame each, checked before the next, and presses come at a set rate. `bot:operating()` and `bot:cancel_operate()` go with it.
- New: `bot:deliver(unit, pos, opts, on_done)` carries a thing an objective asks for to the drop-off and puts it down there. `bot:delivering()` goes with it.
- New: `api.mission.drop_offs(thing)` lists where carried things count as delivered.
- New: `bot:load(unit, opts, on_done)` loads the recoilless rifle or missile launcher of a teammate from the backpack of the bot.
- New: `bot:take_ammo(unit, opts, on_done)` takes ammo from the ammo backpack of a teammate, or from the one the bot wears.
- New: `api.bots.dead()` lists the players the next reinforcement brings back, and `bot:reinforce(pos, on_done)` calls it.
- New: `api.mission.extraction()` reads the beacon and the shuttle, `api.mission.aboard(unit)` says who got in, and `bot:board(opts, on_done)` walks a bot into the shuttle. A bare bot aboard leaves the level.
- New: `bot:detonate()` sets off the satchel charges the bot threw, and `bot:charges_out()` counts them.
- New: `api.bots.hazards(pos, radius, kinds)` lists mines, burning areas and armed hellbombs near a point.
- New: `api.mission.areas()` lists the hold and fortify areas with their radius and progress.
- New: `bot:camera(false)`, or `api.bots.add({ free_camera = true })`, takes a player bot out of the camera framing and the screen edge, so it walks anywhere on the map. `bot:in_camera()` goes with it.
- New: `use_weapon` takes `move`, to keep walking on the orders of the bot while it fires, and `rest`, seconds the weapon stays put away afterwards. `bot:resting(slot)` says how long.
- New: `bot:use` takes `force`, to have the game use the thing with no wait for the game to offer it.
- Changed: a bot sent to use something stops a little short when the body of the thing keeps it from getting closer, as with the extraction beacon.

## 1.38.1

- Changed: a fighting bot fires only once it faces the target and has held on it a moment, so a shot doesn't leave on the way round, where a teammate may stand.
- Changed: in a mech, the bot lines up the gun on the arm of the mech with the target, not the middle of the mech.
- Changed: a driving bot eases off near the point it drives to and stops within 4 meters of it, or when the point ends up close behind, instead of circling it.
- Changed: a dead body in the way no longer stops the shot of a bot.
- Changed: `bot:use` takes out the primary when the game offers the bot a reload first (an empty recoilless with the recoilless backpack), so the thing it was sent to use comes through.
- Changed: a new `fight` order looks for a target at once.
- Changed: `bot:use_weapon` reloads an empty launcher that the backpack of the bot reloads before taking back the weapon from before, so the reload plays and the launcher comes out loaded next time.
- Fixed: with `freeze` on, a killed enemy falls and despawns while the rest stay frozen.
- Fixed: effects no longer log an error each time they're switched on outside a mission.

## 1.38.0

- New: `bot:hurts(target, slot)` and `api.gear.hurts(weapon, target)` answer the damage one hit does to a target after armor: square, glancing and on the weak spot, launchers included. An enemy the rifle gets 0 against is one for the anti-tank weapon.
- New: `api.enemies.charging(unit)` reads an enemy about to shoot (the beam of the Hunter, the laser sight of the Cyborg IFV, the wind-up of the Hulk): when it fires and where the aim line runs.
- New: `bot:avoid_shots(true)` gets the bot out of that line, with a dive just before the shot. `bot:avoiding()` goes with it.
- New: `fight`'s `secondary` takes `only` and `every`.
- New: `bot:position()` answers where the bot stands.
- New: `bot:mech_friendly_fire(false)` keeps the mech a bot pilots from hurting Helldivers. Enemies still take the hits.
- Changed: a bot in an exosuit fires the rockets one each second, and only while it faces the target. Before, it emptied the rack at once.
- Changed: `bot:throw()` does nothing in a vehicle seat, where the button fires the second weapon of the vehicle.
- Fixed: bots stand still while session mods are off. Before, each one kept the last buttons and sticks it was given, and the game went on reading those every frame.

## 1.37.0

- New: `bot:use(unit, opts, on_done)` uses a thing the way a player does: samples, ammo boxes, weapons and backpacks lying about, hellbombs, the first press on a terminal, things to carry, and a team reload on a teammate. `bot:using()` and `bot:cancel_use()` go with it.
- New: `api.bots.usables(pos, radius, kinds)` lists the things around a point that a Helldiver can use.
- New: `bot:carrying()` and `bot:drop()` for what the bot carries.
- New: `bot:say(word)` plays a voice line: yes, no, stay, move or a taunt.
- New: `bot:jump(dir, on_done)` jumps with a jump pack, and `bot:jumping()` says whether a jump is under way.
- Changed: `bot:stop_helping()` ends a help up or a heal only.

## 1.36.2

- Changed: the label of the F6 key in the Keys tab reads **Open in-game menu**.

## 1.36.1

- New: `bot:wield(slot)` takes out the weapon in a chosen slot, and `bot:wielding()` answers the slot in hand. A bot that heals with the REP-80 takes back the weapon it held, with no swaps in between.
- New: `bot:use_weapon(slot, target, opts, on_done)` takes out one weapon, fires it at one target and takes back the weapon from before: an EAT or a recoilless rifle for a heavy enemy while the bot fights with the rifle. `bot:using_weapon()` and `bot:cancel_weapon()` go with it.
- New: `bot:fight(radius, opts)` takes `weapon` (the slot to fight with), `only` (a function that picks the enemies to shoot) and `secondary` (fire the second gun of a vehicle seat too).
- New: `bot:sees(unit)` and `bot:enemies_in_sight(radius, only)` tell which enemies a straight line from the bot reaches. `api.enemies.info` gives `armor_min`, `armor_max` and `large`.
- New: bots get into vehicles: `bot:enter_vehicle(vehicle, seat, on_done)` walks to the door of a seat and gets in, `bot:leave_vehicle()` gets out, and `bot:ride_along(true)` follows the player into the vehicle and out again. In a seat, `fight` works the guns of the seat and walking orders drive. `bot:seat()`, `bot:boarding()` and `bot:fire_secondary(on)` go with them.
- New: `api.vehicles.near`, `nearest`, `kind`, `seats` and `seat_of` list vehicles, exosuits and turrets, and who sits where.
- New: `bot:auto_heal(radius, opts)` takes `below`, the share of health under which the bot starts healing someone (0.8). `retry` sets how long it waits before trying someone again, for `auto_revive` too.
- New: `bot:refill_backpack()`, and `api.gear.refill_backpack(unit)` for any player on this machine.
- Changed: a launcher with an assisted reload, such as the recoilless rifle, reloads by itself in the hands of a bot that wears the backpack for it.
- Changed: a fighting bot pulls and lets go of the trigger for a semi-automatic weapon, which fires once per pull.
- Fixed: `bot:switch()` held the switch button, which the game reads as a hold that swaps the sidearm and the support weapon back and forth. It now taps it.
- Changed: the label of the F6 key in the Keys tab reads **Open in-game overlay menu**, and a manager that shows a controller column puts the **Open the menu with a controller** choice in the same row.

## 1.35.0

- New: `bot:throw_at(pos, on_done)` throws a grenade at a point as a player does: the bot faces it, charges the throw to the distance and lets go. `bot:throwing()` and `bot:cancel_throw()` go with it.
- Changed: a bot lets go of the trigger while it throws a grenade. Fire held during a throw sent the grenade at once at the feet of the bot, and kept a fighting bot stuck in the throw afterwards.
- New: bots reload by themselves, the radiator of an overheated laser included (the Sickle and the other heat weapons), with the trigger let go for a moment. `bot:auto_reload(false)` leaves reloads to `bot:reload()`.
- Fixed: `api.world.blast` with `spare_players` spared nobody. The hits of the explosion come in a moment after the call, and are now filtered then too.

## 1.34.0

- Changed: no press or button of a bot outlasts the order, call or help that used it. A press of interact left held after a bot got up made the bot pick an item up, drop it and pick it up again without end, and broke into the get-up.
- Changed: a downed bot lies still instead of crawling where the orders lead, holds interact without extra presses, and waits while another bot comes to help it up. Left down for a teammate, it stops fighting from the ground once one stands close.
- Changed: of the bots that help by themselves, only the free one nearest to a downed or hurt Helldiver goes. `revive()` and `heal_target()` with no unit pick someone no other bot is helping, or answer `"already_helped"`.
- Changed: a bot changes weapons only standing calm. A heal walks into range before the REP-80 comes out, and the weapon held before comes back once the bot stands, never while downed or knocked down.
- Changed: on the way to help, a fighting bot shoots back at enemies within 10 metres, and presses interact on a downed body only once the game picks the body, never an item lying by it.
- Changed: `fight` holds fire while a Helldiver stands in the line of fire, picks an enemy a straight line reaches before one behind a wall, and reloads an empty magazine.
- Changed: a bot that walks into something and gets nowhere for a second steps aside and goes on.
- New: `bot:pickup_cooldown(seconds)` and `bot:next_pickup()`. After picking up a weapon or a backpack, a bot picks up neither for 20 seconds, so it can't swap the same two back and forth.

## 1.33.1

- New: `api.world.time_scale(scale, { lobby = true })` stops or slows the game with other players in the lobby too, for a mod that does the same on every machine at once.
- New: `api.player.damage(unit, power, opts)` damages any Helldiver, a teammate on another machine included: the hit goes to the machine that plays the body and lands there. `opts.through_armor`, `opts.statuses` and `opts.owner` shape the hit.
- New: `api.world.attach_effect` also takes `"fire"`, `"poison"`, `"confuse"` and `"stun"`, the look of burning, poison, confusion and stun in the game.
- New: bots get up from downed by themselves, pressing interact as a player does (`bot:auto_get_up(false)` leaves one down for a teammate).
- New: `bot:revive(unit)` walks a bot to a downed Helldiver and helps them up with interact, and `bot:heal_target(unit)` heals a hurt one with the beam of the REP-80, then takes back the weapon the bot held. With no unit, each picks the nearest Helldiver who needs it. `bot:auto_revive(radius)` and `bot:auto_heal(radius)` do both by themselves while the bot follows or fights.
- New: the F6 window works with a controller. Both sticks pressed in open and close it, the D-pad or the left stick moves and changes values, A selects, B goes back, Y resets a row, and LB and RB switch pages. The guide at the foot shows the buttons of the pad while a pad is in use, and the **Open the menu with a controller** option picks other buttons or none.
- Changed: in the F6 window, the mouse drags the edge of the page list to make the list wider or narrower, and the line over the help to give the help more or fewer lines. Both sizes stay within bounds that keep names, rows and help readable, and are remembered with the place of the window.

## 1.32.0

- New: `api.world.blast(pos, path, opts)` sets off the explosion of an item from `equipment/*` (a grenade, the shot of the plasma rifle, a rocket) with the look, sound and damage of that item, as an explosion of this player. `opts.scale` multiplies the power, and `opts.spare_players` keeps the damage off Helldivers.
- New: `api.world.shoot(from, to, opts)` fires a ray the way the shot of a weapon goes and answers where it landed and what it hit. `opts.power` damages an enemy it hits, `opts.explosion` adds the explosion of an item where it lands (the plasma weapons are shots with an explosion, not projectiles), and `opts.spare_players` lets the shot pass through Helldivers.

## 1.31.0

- New: `api.world.arc(points, opts)` draws a bolt along a path of points, using the lightning of the arc weapons or, with `effect = "tesla"`, that of the Tesla Tower. It does no damage and only this player sees it.
- New: `api.world.attach_effect(unit, effect, node)` puts the shock crackle (`"shock"` for a Helldiver, `"enemy_shock"` for an enemy) on a unit until `api.world.detach_effect(handle)` takes it off. It's only an effect: no status and no slow.
- New: `api.enemies.chain(pos, count, first, jump)` lists enemies the way an arc jumps: the nearest within `first` metres of a position, then the nearest new one within `jump` metres of the last.
- New: `api.world.EFFECTS` names the effects a mod may draw. Each one is in a package every mission loads.

## 1.30.0

- New: `api.mission.drop(choice)` starts a solo mission from the ship with chosen parts, as a real mission. XP, samples and unlocks count. The campaign is put back as it was at the drop, with no planet progress and no Galactic War or leaderboard report from the mission. `api.mission.practice` still starts a training mission that pays nothing.

## 1.29.2

- Changed: `panel:typing()` also answers `"number"` while a number is typed into a row, and `"text"` for other rows. A number entry takes no letters, so a mod can keep reading the letter keys.

## 1.29.1

- Changed: client mods can call `api.world.to_screen`, `api.world.placement`, `api.world.part_units` and `api.world.part_hidden`, which only read. They answered `false, "needs_session"` before, so the enemy health bars of Better HUD, damage numbers and reload and ammo circles drew nothing unless a session mod was deployed and the lobby cleared.

## 1.29.0

- New: `api.world.place(unit, pos, angle, floor)` and `api.world.placement(unit)` move and turn a Helldiver in a stopped game, by the mover and character states the game places it from each frame. The physics mover stays above `floor`, so a Helldiver sunk into the ground doesn't fall out of the level.
- New: `api.world.pose(unit, event)` and `api.world.end_pose(unit)` play an animation event of a Helldiver as a pose and end it, so held poses such as at_ease and radio_activate don't stay.
- New: `api.world.part_visible(unit, part, on)`, `api.world.part_hidden(unit, part)` and `api.world.part_units(unit, part)` hide one part of a Helldiver, such as the helmet or the weapon in hand, mesh by mesh.
- New: panels take `headings = true`, which shows the title of the open tab over the rows of the tab, with a reset button for a tab that has `reset`.
- Changed: `api.world.flashlight()` answers `false, "no_flashlight"` for a Helldiver without one. Only the night armour carries a flashlight.
- Changed: tab icons drawn from shapes have the hard edges of 1.27.0 again.

## 1.28.0

- Added: `api.world.detail(multiplier)` keeps the most detailed models farther from the camera, so a camera far from the one of the game doesn't see units drop their models or vanish.
- Added: `api.world.planet_shading(name)` reads a value of the look of the planet as the mission set it.
- Added: `api.world.cape_of(unit)` and `api.world.hidden(unit)`.
- Changed: `api.world.visible()` hides a Helldiver by shrinking it to nothing and gives back the size it had. Showing it no longer reveals meshes the game keeps hidden, such as the stratagem radio. The cape, which is cloth, hides by itself.
- Changed: tab icons drawn from shapes have softer edges.
- Fixed: screenshots with Windows display scaling above 100% came out as the top left of the frame, enlarged.
- Fixed: a pause menu row on the ship left the pause menu open.

## 1.27.0

- Added: `api.world.sun()`, the direction toward the sun in the view of this player, from a set `sun_direction` or the one of the planet.
- Added: `api.world.parts_of(unit)`, the unit with every unit linked to it, and for a Helldiver the armour parts and what it carries.
- Added: the icon of a panel tab can be shapes the mod makes, convex polygons on a grid of 16, as the glyphs are made.
- Fixed: `api.world.visible()` hid nothing on a Helldiver, whose own unit is never drawn. It now hides the armour, helmet, cape, boots, weapons and backpack with it.
- Fixed: a light from `api.world.light()` stayed away from where it was placed until it was first moved, in a stopped game.

## 1.26.0

- Changed: `api.world.camera.take()` and `api.world.camera.photo()` work on the ship as well as in missions. The camera goes back to the state it had, on the ship, the camera of the ship.

## 1.25.0

- Changed: the `camera_fov`, `camera_distance` and `camera_angle` effects give back the camera the game set on the current screen when they come off. They gave back the 60 degrees, 17 m and 65 degrees of a mission, which is wrong on the ship.
- New: `api.world.camera.defaults()` answers the field of view, distance and angle the game sets for the current screen.

## 1.24.0

- New: a panel drags by the title bar, resizes from a corner grip and stays on screen. The place and size are kept for the next launch, per mod and `spec.id`.
- New: `spec.anchor` keeps a panel at a corner of the screen, `"bottom_right"` by default, 540 by 360 (`spec.width`, `spec.height`). `"right"` and `"left"` keep the full height down that side, and `side` still works.
- New: `panel:set_opacity(a)` sets the strength of the background, 0.5 by default, and `panel:set_scale(s)` draws the whole panel from 0.6 to 1.6 times as big. Both are kept with the place.
- New: the `icon` of a tab shows in place of the title of the tab, which then shows over the help.
- New: `spec.buttons` adds buttons to the title bar of a panel, left of the close button, which run as the mod.
- New: `panel:set_cursor_hidden(on)` hides the cursor and leaves the mouse to the mod while the panel stays drawn, for looking around with a held button.
- New: `panel:reset_place()` puts a panel back where it first opened.
- New: the F6 window and panels play the menu sounds of the game, quietly, for moving, changing a value, choosing and going back. `spec.sounds = false` turns them off for a panel.
- Changed: the help of a panel has room for four lines, and players drag the line above the help for more or less.
- Changed: a new panel opens at the bottom right of the screen, three wide by two high, at half opacity.
- Removed: the shield in the title bars of the F6 window and panels.

## 1.23.0

- New: `api.world.camera.take()`, `set(pose)`, `get()` and `release()`: a mod holds the camera and places it every frame by position, yaw, pitch, roll and field of view, with or without perspective. Client mods, any lobby.
- New: `api.world.light(pos, opts)` puts a light in the level that only this player sees, all-round or a spotlight, with color, intensity, range and shadows.
- New: `api.world.time_scale(scale)` stops or slows the game of this player, alone in the lobby only. A new screen sets it back.
- New: `api.world.time_of_day(name, towards, blend)` sets the time of day of the mission, mixing two of them.
- New: `api.world.visible(unit, on)` hides or shows a unit, and `api.world.flashlight(unit, on)` lights the flashlight of a Helldiver.
- New: `api.world.shading` takes 14 more names from the shaders of the game: dust, cloud shadows, glow, reflections and the shape of the vignette.
- New: `api.capture` saves the picture of the game as a PNG or JPEG in the Pictures folder of the player, with the drawing of every mod held back, cut to an aspect ratio or a crop.
- New: `api.menu.panel(spec)`, a window of the mod with tabs down one side of the screen, which leaves W A S D, Q, E and the right mouse button to the mod.
- New: `page:slider(label, opts)`, a number on a bar the mouse drags. A choice can show a color swatch, and `format` can be a function.
- New: `api.mod_settings.pause_row(id, label, fn, opts)` adds a row to the pause menu under Mods, which closes the pause menu and runs `fn`.
- Changed: `api.music.play(track, opts)` loads the music of the ship and of the main menu in a mission, and takes `opts.db` for the level of the track.

## 1.22.1

- Changed: a new image beside the mod in the mod list of Obsidian.

## 1.22.0

- New: the `icon_material` of a custom stratagem names a material the mod ships in the boot bundle, holding the sub-material `icon`. Every gui that lists `hud/hud` lists it too, the one of the loader included. Without that material in the deploy, the icon of the base.
- Changed: the Arsenal and the Loadout screen list a custom stratagem right after the base, not at the end.

## 1.21.0

- New: `bot:use_stratagem(name, pos, on_done)` calls a stratagem from the slots of the bot the way a player does: the stratagem button held, the code entered one arrow at a time, and the flare thrown at `pos`. Cooldowns and uses count.
- New: `bot:stratagems()` lists the stratagems a bot carries, with cooldowns and uses left. `bot:using_stratagem()` and `bot:cancel_stratagem()` read and stop a call.
- Changed: the `any_arrow` effect leaves the code of a bot alone.

## 1.20.0

- Changed: `api.stratagems.define` called before the game has the stratagem list, as in the main chunk of a mod, answers `{ name, pending = true }` and makes the stratagem before the loadout of the save is read. It answered `not_ready` before, and a mod that stopped trying never got the stratagem.

## 1.19.0

- New: an image of the mod, shown beside it in the mod list of Obsidian.

## 1.18.0

- New: the `auto_respawn` effect drops a dead player back in after 3 seconds, or the seconds given, with no reinforcements left and with other players in the lobby.
- New: `api.mission.seed(choice)` makes a mission seed from chosen parts, for a mod that starts missions by itself.
- New: `api.mission.practice` takes a `look` (one of the three terrain sets, or the bug, cyborg or illuminate world on the planet type of that world) and a `layout` from 1 to 215. `api.mission.LOOKS` and `api.mission.LAYOUTS` list them.
- Changed: a practice mission picks the layout from all 215 a seed holds. It always drew the same one before.
- Changed: `api.mission.params()` also gives the `layout` of the mission.

## 1.17.0

- Changed: the pages of an expansion in the F6 window show before the content of the expansion starts, as the pages of a client mod do, since they are the way in. The guarded calls of the expansion still wait for the content (Obsidian 1.2.0).

## 1.16.0

- New: a Mods page row made with `option = true` is the `obsidian.json` option of the mod with the same id. It starts from the value set in Obsidian, and a change in game goes back to the mod details in Obsidian once the game closes. `api.mod_settings.BINDS` is `true` from this version on.
- New: page titles, labels, help lines and choice labels can be tables by language, shown in the language of the game.
- Fixed: accented letters on Mods pages show as capitals, as the rest of the label.

## 1.15.0

- New: `api.menu`, the in-game window, moved here from the loader of Obsidian so it changes with the releases of the API. It takes the same calls and pages as `obsidian.menu`, which hands every call here on the next Obsidian.
- New: the pages of each mod sit in a folder named after the mod, opened and closed with Enter or a click and kept that way for the next launch. The title bar names the mod whose page is open, and reads Obsidian on a folder.
- New: the F6 key that opens the window, in the Keys tab of Obsidian API, moved from Obsidian Trainer. It opens the window once a page is listed. On the next Obsidian it also works in a lobby that isn't cleared, so the pages of a client mod are always at hand.
- New: `api.menu.toast(text, seconds)`, a short message beside the window.

## 1.14.0

- Changed: `api.combat.on_hit` works for client mods and in any lobby, and each hit carries the `position` where it landed.
- Changed: the pause menu row is **Mods**, in every language.

## 1.13.0

- New: `api.enemies.damage(unit, power, statuses, { through_armor = true })` deals a hit that no armor stops.

## 1.12.0

- New: `api.combat.on_hit(fn)` hears every hit the players of this machine land, on the enemies of any machine, with the damage and the weapon slot that fired.
- New: `api.combat.on_fatal(fn)` can spare a player of this machine from a hit that would kill them.
- New: `api.world.raycast(from, to, filter)` finds the first thing between two points.
- New: the `unlock` of a custom stratagem can make it free from the start, open from a rank, or open when a mod calls `api.stratagems.unlock(name)`, kept outside the save of the game. `lock(name)` and `is_unlocked(name)` go with it.

## 1.11.0

- New: `api.mod_settings.page(title)` gives a mod a page of settings in the new **Mod Settings** of the pause menu: toggles, choices, numbers and buttons, drawn by the Settings screen of the game and kept for the next launch.

## 1.10.3

- Changed: the `heavy_armor_look` effect waits for a mission. The model isn't loaded on the ship, and turning it on there crashed the game.

## 1.10.2

- New: `REFERENCE.md`, inside the folder of the API: a guide to every part of the API, recipes, the rules that keep the game running, and every call and effect, generated from the source at each release.

## 1.10.1

- Changed: the gear and help of a bot (`give_weapon`, `heal`, `teleport`, `call` and the rest) work when another mod calls them. In 1.10.0 they answered an error, looking for the files of the API in that mod.
- Changed: `api.catalog.unlocked(name)` answers for a custom stratagem as for the base.

## 1.10.0

- New: `api.music` picks the soundtrack: the tracks a screen has, playing one in place of the music of the game and holding it across screens, silence, pause and resume, volume, and giving the music back.
- New: `api.stratagems.define(def)` makes a custom stratagem from one of the game, with a name, words, code, icon, type, numbers and upgrades of the mod, and a function that runs when it's called down. Other players see the base, and the ids on the wire are always those of the base. `api.stratagems.custom()` lists them.
- New: bot orders `go_to(pos)`, `hold()` and `aim_at(pos)`, and `fighting()` and `firing()` to read them back.
- New: the gear and help of a bot: `give_weapon`, `give_backpack`, `give_perk`, `remove_perk`, `refill`, `give_stratagem`, `call`, `heal`, `teleport` and `weapons`.
- Changed: `api.gear.give_weapon`, `give_backpack`, `give_perk` and `remove_perk`, and `api.player.teleport`, take an optional unit, for another player on this machine.
- Changed: `api.bots.add` answers `nil, "not_in_mission"` where the game can't spawn a bare Helldiver, instead of an error.

## 1.9.2

- Changed: the names `api.bots` draws over bare bots go when the HUD does: under `hide_hud` and the full-screen menu of a mod, they no longer show through.

## 1.9.1

- Changed: `api.stratagems.call` takes a plain `{ x, y, z }` position too. Before, it counted down and nothing landed.

## 1.9.0

- New: `api.gear.add_perk(name, unit)`, `remove_extra_perk(name, unit)` and `extra_perks(unit)` put perks on a player on top of the main one.

## 1.8.0

- New: `api.map` reads and steers the mission map: open or closed, opening and closing it, zoom, the view, the ping of every player, and conversions to and from map units.
- New: `api.map.marker(pos, opts)` puts a marker of the mod on the map, at a position or following a unit.
- New: `api.bots.add(opts)` makes Helldivers this machine plays: local players on free pads with a HUD slot, then bare Helldivers past the player records, with their name over their head. They move, aim, shoot, reload, throw, follow and fight, and go before the results of a mission.

## 1.7.1

- Changed: Steam achievements are no longer held back while Obsidian API is on.
- Changed: `api.mission.win`, `finish_objectives` and the `fast_extract` effect no longer stop the mission from adding to the save.
- Changed: the `upgrade_all` console command of the game is allowed. Commands that unlock paid content or wipe a save or achievements stay refused.

## 1.7.0

- New: `api.gear.add_drone(path, unit, upgrade)` gives a player the drones of a drone pack without taking their backpack slot. Every game running Obsidian API hides the station they fly from.
- Changed: `api.gear.tune(unit, "melee", changes)` tunes the melee attack of a weapon: `power`, and `duration` and `delay` for how fast it swings.
- Changed: `api.stratagems.call(name, pos, delay, unit)` takes an optional unit, for another player on this machine: the call-in is theirs, at their upgrade level.

## 1.6.0

- New: `api.gear.weapons_of(owner)` lists the weapons a player holds.
- New: `api.gear.tune(unit, component, changes)` changes the stats and attributes of one weapon without touching other weapons of the same type.
- Changed: `api.gear.refill`, `api.gear.refill_grenades` and `api.player.heal` take an optional unit, for another player on this machine.
- Changed: `api.stratagems.give(name, unit)` gives to that one player, the main player by default, and no longer to every player on this machine.

## 1.5.1

- New: `prop:flow(event)` runs one of the flow events of a prop, such as `on_picked_up` of a research sample.
- Changed: the `freeze` effect keeps commands queued for frozen enemies intact, which stops a crash when enemies take damage while frozen and then resume.

## 1.5.0

- New: `api.lobby.share(name, value)` and `api.lobby.shared(name)` share short texts between machines.
- New: `api.world.to_screen(pos)` finds a point of the level on the screen.
- New: `api.world.prop(unit, pos, opts)` places a unit in the level on this machine only, with `move`, `scale` and `remove`.
- New: `api.ui.with_texts(texts, fn, ...)` runs a function with some text keys of the game showing other words.
- Changed: `api.enemies.spawn(key, count, pos)` takes a position.
