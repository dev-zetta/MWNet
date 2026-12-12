1.1.0 (Linux x86_64 stable)
--------------------------

Published December 12, 2026 on OpenMW 0.52-rc2 (`6faeafe1b6`), retaining protocol 13. The [1.1.0 AI delta review](docs/release-evidence/2026-12-12-1.1.0-ai-review.md) and [1.1.0 release validation](docs/release-evidence/2026-12-12-1.1.0-release.md) record the audited changes, Docker-isolated acceptance runs, CI results and public download hashes. Windows and macOS remain experimental.

* Merge upstream `openmw/openmw-52` through `openmw-52-rc2` (`6faeafe1b6`, Lua API revision 166), adapting MWNet weather, class major/minor skill splits, weapon type `ESM::RefId` records, `GNUInstallDirs` target installation rules and launcher localization while preserving protocol 13 wire compatibility.
* Adopt upstream dependency pins from `ca74c2a0f3` (`VCPKG_TAG=2026-11-05` across Windows, Linux and macOS CI scripts, and OpenSceneGraph `e568aace1e62de021df9955c62429cbe55516fd3`).
* Harden account authentication, identity and rate limiting: enforce 1-to-1 filename-safe canonical account names, constant-time missing-account Argon2id verification, concurrent login rejection, IPv6 `/64` authentication and directory rate-limit normalization, stack-allocated `noexcept` handshake transcripts and atomic owner-only trust-store writes.
* Strengthen server authority and protocol decoding: pin player display names to the authenticated account, restrict character-creation mutations and pre-spawn broadcasts, enforce cumulative per-level attribute/modifier bounds, block `REPLY_TO_REQUEST` overwrites of seeded containers, add a 2-second cell-authority handoff grace window, wire `ChatRateLimiter` into chat processing and reset per-entry object/worldstate decode structs.
* Harden Lua native dispatchers and CoreScripts against non-string coercions, dangling timer string pointers, out-of-bounds equipment/index lookups, map-tile path traversal or persistence queue exhaustion, nil GUI actions and unvalidated dynamic record submissions.
* Improve transport, directory and client stability: serialize GameNetworkingSockets callbacks with weak-owner lifetime tracking, preserve `Disconnected` events under queue pressure, bound per-connection snapshot subjects, harden `mwnet-directory` probe/accept backoff and `X-Real-IP` proxy trust, fix client `PtrRegistry` content vs generated `RefNum` lifetimes and skip unindexed local refs in `ObjectList::addAllContainers`.
* Expand SPDX SBOM generation to 33 packages, fix Boost 1.89+/SQLite3/Windows CMake rules and helper scripts, and adopt Docker-first release validation without requiring live NUC hardware deployment.

1.0.0 (Linux x86_64 stable)
--------------------------

Published November 5, 2026 from runtime `a6868387dc80dcafd9b8ebad3d8c708511d9a615`, retaining protocol 13. The [stable release record](docs/release-evidence/2026-11-05-stable-release.md) binds the public tag and exact downloads; later deployment/documentation tooling is recorded separately. Windows/macOS remain experimental.

* Promote the tested Linux client/server package with `RELEASE.txt`, corresponding runtime source, SPDX SBOM, preserved upstream/third-party notices and checksums.
* Verify the new stable binaries with seven native suites, fourteen control cases and ten unattended rendered cases/130 positive assertions.
* Reuse the completed beta eight-hour synthetic transport/directory acceptance only after verifying the production version-string and generated commit-metadata changes, unchanged vendor/system-header inputs and byte-identical directory; the original run retains its beta hashes.
* Deploy the exact stable server and managed code to the NUC with isolated startup checks, quiescent private backups, tested rollback, preserved identity and independent public signed-heartbeat verification.

1.0.0-beta.1 (Linux)
-------------------

Published November 5, 2026 from runtime `adc751899eade2b04086a794753f9540124c5e05`. The [beta release record](docs/release-evidence/2026-11-05-beta-release.md) retains its exact package and public download hashes, separate Linux rendered checks, completed independent NUC eight-hour synthetic acceptance and verified beta deployment. Earlier failed/interrupted runs remain preserved.

1.0.0-alpha.3
-------------

Published October 30, 2026 as a development prerelease retaining protocol 13. The [release record](docs/release-evidence/2026-10-30-alpha3-release.md) identifies the tested source, independent QA procedure and downloadable package hashes; the version number does not close the remaining stable-release gates.

* Scope NPC movement sequences to the validated authority lease so a fresh client can reconnect without inheriting the previous authority's sequence counter, while retaining position, speed and replay checks.
* Add opt-in loopback gameplay automation and a repeatable client/server acceptance procedure with machine-readable results and isolated test state.
* Add private account-credential recovery using the native Argon2id implementation, consistent state backups and a controlled game restart to clear temporary authentication lockouts.
* Prepare persistent canonical-content deployment for the directory appliance, preserving server identity, accounts and world state with bounded resources and rollback.
* Accept the verified configuration, platform-manifest and image-index identities used by classic and containerd Docker image stores.
* Include virtual-display and recording tools in the isolated Linux build image for unattended gameplay validation.
* Derive and persist new-character statistics from canonical race, class and birthsign choices under server-owned one-shot creation admission, and initialize canonical inventory before requesting equipment.
* Correct additive resource modifier serialization for canonical players and NPCs so health, magicka and fatigue capacities are not doubled or inferred from depleted current values.
* Place server-directed exterior teleports without applying the client FixMe displacement, retaining the existing movement authorization bounds.
* Clear active and queued temporary casts on death/respawn while retaining racial, birthsign and equipment effects, and close stale NPC interaction windows before gameplay resumes.
* Read player spell attributes and school skills from base, modifier and damage values instead of the unrelated dynamic-current field.
* Reject invalid outbound actor/container models before transmission and retain actionable, bounded integrity diagnostics.

1.0.0-alpha.2
-------------

* Fix ARM architecture reporting to format the architecture number without reading past a string literal.
* Avoid GNU-only linker options with the Apple and Microsoft linkers.
* Preserve POSIX script paths on macOS so the packaged server can load CoreScripts.
* Bundle a LuaJIT reader for Windows UTF-8 JSON filenames, removing the missing external io2 module dependency.
* Invoke Lua API functions through their original C++ signatures, preserving Apple Silicon argument passing and narrow integer types.
* Fix Qt resource initialization and framework bundling, and enable the Windows preprocessor and timer declarations required by the networking code.
* Build Windows and Intel/Apple Silicon macOS packages from an explicit source tag, using a pinned Qt SDK and a C++20-capable macOS toolchain.
* Complete the upstream dependency SDK's Boost headers and use a full vcpkg checkout for additional Windows networking dependencies.
* Include initial server data and validate packaged client identity, CoreScripts startup, and clean shutdown before publication.

1.0.0-alpha.1 (source preview)
--------------------------

This is the first hardening milestone for the major OpenMW 0.52 compatibility and maintenance release. It includes all fork changes since 0.8.1 and now uses protocol 13; pre-rebrand clients and servers are unsupported.

### MWNet identity

* Rename executables, configuration files, build options, Docker images, scripts, resources, and documentation to MWNet.
* Expose server Lua functions under `mwnet` and migrate all bundled CoreScripts and their tests.
* Advance to protocol 13 and use MWNet authentication and discovery signature domains; rebuild clients, servers, and directories together.
* Preserve upstream authorship and license notices. See [migration notes](docs/mwnet-migration.md) before using existing profiles.

### Engine and build modernization

* Avoid rewriting already-migrated legacy credentials on every login; preserve soak disconnect reasons, phase timing and incomplete metrics when a scenario fails
* Bound soak-observer memory by journaling RSS samples to disk, preserving every sample and the existing 1% growth gate
* Require paired native RSS and ASan/LeakSanitizer/UBSan soaks, preserve both verdicts, reject insufficient container limits, and stop the sibling process on failure
* Restore the upstream OpenMW build and test options, remove duplicate target registration, add MWNet test and fuzz targets, and modernize vendored dependency CMake policies
* Make OpenMW and OpenMW-CS test-only builds resolve the same engine dependencies as their production targets, including the protocol 11 client endpoint
* Keep clean `MWNET_TESTS_ONLY` builds independent of the OpenMW client and Boost logging stack so protocol, persistence, mechanics and ownership tests can run in minimal GCC, Clang and sanitizer environments
* Bind new alpha servers to loopback, require an explicit `publicListen` opt-in for non-loopback addresses, and disable legacy public master announcements by default
* Restore a clean dedicated-server-only build and enforce it in CI alongside the full client/server build
* Add the fail-closed protocol 11 envelope and codec with fixed-width little-endian fields, sticky decode errors, UTF-8 validation, allocation limits, traffic limits, unit tests and a decoder fuzz target
* Cover every protocol-11 message and routable application packet, all exact field limits, signed-negative legacy lengths, byte-by-byte secure-handshake truncation and transactional decode failure in regression tests
* Add dedicated libFuzzer entry points for protocol fields, transport framing, authentication and encrypted handshakes plus a release-budget campaign that retains corpora, logs and discovered failures
* Add a lightweight libsodium-enabled test configuration and exercise all four protocol/security fuzz targets in routine CI instead of leaving authentication and handshake fuzzing compile-only
* Record the exact commit, sanitizer profile, duration and terminal status alongside retained release fuzz artifacts
* Complete and document the exact-commit four-target sanitizer fuzz campaign and 24-hour eight-client latency/loss soak, retaining the alpha.1 release-profile performance baseline and keeping sanitizer-soak and cross-platform gates explicit
* Add a reproducible ASan, LeakSanitizer and UBSan container target that must pass unit, persistence-fault and encrypted headless tests before running the 24-hour release soak
* Release both client and server connection metrics on headless-soak disconnect, and check for retained records after every lifecycle cycle and final scenario
* Retire local transport connections immediately on disconnect or timeout, reject sends on closed handles, and cover reconnects without destroying transport workers
* Reuse the eight soak clients across reconnects to bound sanitizer thread-history memory, and log live allocation and resident-memory progress
* Use GameNetworkingSockets' flat ABI at the sanitizer boundary and retain ASan-only coverage for pinned GNS sources whose callback and packet-buffer implementation is intentionally incompatible with UBSan, while keeping MWNet fully ASan/UBSan-instrumented
* Replace the legacy bidirectional packet `RW` API with direction-safe field and collection operations backed exclusively by the active protocol-11 `PacketReader` or `PacketWriter`
* Harden the packet boundary during the protocol-11 cutover with initialized state, checked collection and string limits, whole-model transactional decoding, exact pre-initialization sizing, malformed-message rejection and decode gates before gameplay or Lua processing
* Stop logging attempted server passwords and prevent partially encoded or oversized packets from being sent
* Replace the C varargs logger with typed formatting, bounded control-character escaping for string fields, thread-safe output and regression coverage against format-string injection
* Introduce the transport-neutral connection, message, delivery-mode and lane API with bounded event queues, 64-bit snapshot sequences and stale-update rejection
* Pin GameNetworkingSockets v1.5.1 for full MWNet builds and make libsodium a required identity, authentication and secret-handling dependency
* Add an owned GameNetworkingSockets backend with bounded queues, five traffic lanes, protocol-11 framing, connection/read deadlines, per-peer rate enforcement and loopback integration coverage
* Add persistent owner-only Ed25519 server identities, signed ephemeral key exchange, replay-protected XChaCha20-Poly1305 sessions and an atomic canonical-host TOFU fingerprint store
* Gate application traffic behind an identity-bound secure transport handshake with explicit first-use confirmation, automation fingerprints, hard mismatch failures and encrypted proof of key possession
* Define protocol-11 intent/result message identities and enforce side-aware packet allowlists across transport, content, account, spawn and disconnect session states
* Add protected password buffers, moderate-cost Argon2id account credentials, fail-safe legacy SHA-256 migration and account/IP plus pre-KDF authentication throttles
* Add a transport/session gate that disconnects peers whose inbound or outbound messages violate the authenticated lifecycle allowlist
* Add real encrypted headless integration scenarios for first trust, fingerprint mismatch, registration, legacy credential migration, lockout, duplicate initialization, reconnect, chat, movement, inventory, combat, jail, death and respawn
* Add a transport-independent application-packet bridge and bounded connection dispatcher with direction-specific intent/result routing, fixed lane assignment and sequenced unreliable movement snapshots for the live runtime cutover
* Update the multiplayer client, dedicated server and tools onto OpenMW 0.52, including its current rendering, input, Lua, navigation and content APIs
* Port MWNet-specific code to C++20, Qt 6 and the current `ESM::RefId`, settings, resource and world APIs
* Remove CrabNet, its packet adapter, legacy Lua type marker, build integration and vendored source after switching every runtime caller to GameNetworkingSockets
* Replace the server's LuaBridge binding layer with sol2 and retain the existing MWNet Lua API surface
* Bundle the MWNet CoreScripts with the source tree and update their server-version requirement to 1.0.0
* Add build, Docker, quick-start and OpenMW porting documentation plus convenience launch scripts

### Multiplayer and user interface

* Retire the standalone browser and legacy master service, move server selection into an in-game direct-connect flow, and make returning from a server possible without restarting the executable
* Add bounded saved and recent endpoint history, canonical IPv4/IPv6 address handling, stored fingerprint display and a non-authenticating encrypted reachability probe
* Use the configured destination address in the direct-connect field instead of a hardcoded public server; the default is now `localhost:25565`
* Fix the standalone server browser startup order for the current OpenMW settings system
* Restore MWNet chat bindings after the OpenMW 0.52 input changes; F2 and Y are now handled before MyGUI or conflicting OpenMW actions can consume them
* Restore chat text focus and SDL text input, keep the chat state consistent when it becomes visible, and allow Y to focus chat while ordinary in-game windows such as the inventory are open
* Register the MWNet chat edit skin in OpenMW's current MyGUI resource list and use its supported monospace font so typed text and the caret render correctly
* Keep keyboard and SDL text-input focus on chat across OpenMW game-mode visibility refreshes until the message is sent or cancelled, route text directly to the focused edit box without requiring a mouse click, prevent chat keystrokes from triggering gameplay controls, let function keys retain their bindings, and make Escape cancel chat
* Keep multiplayer simulation, NPC AI, physics, scripts and rendering time running while local menus, dialogue windows, consoles or message boxes are open
* Restore server-driven death and respawn without opening OpenMW's single-player Return/New/Load/Options/Exit menu, and prevent the death animation from visibly replaying after the player is teleported
* Add one-command local multiplayer test launchers that synchronize CoreScripts, create persistent client/server test state, seed display/input/camera settings from an existing OpenMW profile, bypass the single-player intro and chargen state, remember the Morrowind data path, manage the localhost server lifetime, and start the game
* Fix the launcher OpenSceneGraph plugin path and the client/server connection-password hash used by matching builds
* Remove duplicate NPC greetings in the dialogue window
* Respawn a multiplayer player after death instead of ending the game as in single-player OpenMW
* Restore the five-day CoreScripts death penalty after resurrection without teleporting the player or opening the single-player menu; show its revival notice and skill-change dialog, preserve server-controlled skill reductions, and clear the paid bounty
* Restore post-death guard forgiveness by keeping the MWNet crime-witness branch separate from OpenMW's already-paid-crime path

### Synchronization and gameplay fixes

* Restore stable interior and exterior cell identifiers throughout client, server, script and packet processing
* Harden cell and actor lookup paths against missing cells, late packets, absent local authority and null actors instead of crashing on `map::at` or null dereferences
* Replace active dynamic-record references from a stable snapshot, use cell-owned copies of temporary `ManualRef` templates, and defer cell mutation until reference discovery completes
* Fix animation and blend-controller lookup crashes when synchronized actors or animation sources disappear
* Initialize loaded cells with local actor authority so NPC AI can run and synchronize
* Correct humanoid NPC attack-type selection and improve AI sequence diagnostics
* Correct melee, ranged and hand-to-hand hit propagation so successful attacks carry authoritative health or fatigue damage to remote clients
* Preserve attack targets and outcomes across failed-hit and successful-hit paths, including on-strike enchantment state and knockdown state
* Improve actor, object, container, door, script, console, video and cell-change processor compatibility with the OpenMW 0.52 cell-store APIs
* Fix runtime startup and resource loading regressions introduced by the OpenMW 0.50 and 0.52 migrations

### Maintenance

* Update MWNet addition blocks and fork-specific code to the current OpenMW formatting conventions
* Add Gabriel Max (dev-zetta) as project maintainer and contributor for the OpenMW 0.52 port, modernization and stability work
* Add a security policy, threat model, responsible-disclosure process, Code of Conduct and audited Lua 0.8.1 compatibility table
* Move the bundled prohibited-name policy into an operator-editable moderation file without logging its contents
* Replace raw-owned Lua timer and public-function registries with bounded `unique_ptr` ownership, safe slot reuse and deferred timer deletion during callbacks
* Make the server cell controller own loaded cells with `unique_ptr` while retaining non-owning player indexes and deferred removal after iteration
* Make client cells and actor wrappers explicitly owned, transfer ownership during cross-cell moves, and avoid iterator invalidation when actors disappear
* Make script language runtimes RAII-owned and their native/Lua cleanup idempotent across load failures and shutdown
* Make packet processor registration take ownership immediately and reject null or duplicate registrations without leaking processors
* Validate player inventory transactionally, let Lua allow, deny or modify intents before canonical commit, and preserve `OnPlayerInventory` as the post-commit callback
* Seed player health from the first valid stats snapshot, reconcile later client reports to canonical health, and make explicit server/Lua stat sends authoritative
* Scope canonical actor combat identities to their cells so identical reference numbers cannot alias across cells
* Seed actor health from the first valid authority snapshot, reconcile later health reports, and make server/Lua actor-stat sends authoritative
* Treat player attack packets as sanitized intents, resolve hit chance and damage against canonical server state, publish authoritative health/death results, and expose allow/deny/strength-modification Lua hooks
* Treat authority-leased actor attacks as sanitized intents, reject client outcome claims, and resolve actor-to-player and actor-to-actor damage on the server with per-actor Lua policy hooks
* Publish player death directly from canonical combat resolution and treat the victim client's follow-up death packet as an idempotent acknowledgement
* Reject actor death outcomes submitted by authority clients while silently ignoring acknowledgements of an already canonical server death
* Scope canonical container inventory identities to their cells so identical reference numbers cannot alias across the world
* Apply multi-container inventory changes transactionally so a failed operation cannot leave only part of a packet committed
* Validate container mutations natively, run Lua policy before commit, and preserve legacy `OnContainer` handlers as post-commit persistence notifications
* Restore canonical container inventories from persisted cell data before accepting client deltas after a server restart
* Add a bounded, transactional canonical active-effect model for players and cell-scoped actors
* Apply multi-actor active-effect changes atomically so invalid entries cannot partially update a packet
* Validate player and actor active-effect changes before Lua, persistence, or relay and keep legacy callbacks as post-commit notifications
* Add a rendering-independent cast-intent validator for canonical caster/target identities, bounded source IDs and finite projectile geometry
* Validate player and authority-leased actor cast presentation intents before relay, including reported player transforms, and expose allow/deny Lua hooks
* Add a deterministic server-side spell outcome resolver with canonical sequence, magicka or item charge, per-effect self/touch/target range, success, health/death and timed-effect results
* Extract Morrowind's effective-school cast chance and enchant-skill charge calculations into the rendering-independent server mechanics path, including fatigue, silence and sound penalties
* Extend the override-aware ESM loader with spells, magic effects, enchantments and enchanted-item bindings for the dedicated server's canonical magic registry
* Build the canonical spell and enchanted-item registry from the server's configured ESM load order at startup, and configure local test servers from the client's detected Morrowind data path
* Validate player spellbook changes through a bounded transactional canonical ledger so clients cannot cast arbitrary registry entries
* Resolve player spell intents transactionally on the server, including canonical success, magicka, enchanted-item charge or consumption, health, active effects, equipment reconciliation and death publication
* Extend the canonical ESM registry with potion and ingredient definitions from the configured load order
* Treat potion and ingredient use as server-validated intents, atomically commit inventory consumption and canonical magic outcomes, and keep the client path presentation-only
* Expose item-use intent/rejection hooks and `IsUsedItemServerResolved` while preserving the legacy post-commit `OnPlayerItemUse` callback
* Record bounded server tick and serialization p99 samples, persistence queue depth, per-connection traffic and resident memory, with periodic typed metric reports
* Add deterministic connect/death cycle and eight-client latency/loss soak profiles, bounded queue and memory-growth checks, retained JSON metrics and a five-percent performance-regression comparator
* Fault-inject process termination at every atomic-persistence stage, verify old-or-new record recovery, and make temporary file names collision-resistant across crashed process restarts
* Add a canonical justice ledger with server-owned bounty reductions and bounded, ID-tracked jail sentences
* Treat player bounty packets as increase-only intents, preserve legacy validators before canonical commit, and reserve bounty reductions for server scripts
* Require clients to acknowledge server-issued jail sentence IDs only after the asynchronous jail flow completes, rejecting stale or forged completions
* Add a bounded transactional canonical object-state ledger with world and per-player dynamic-object quotas
* Seed persisted dynamic placements into canonical object state before synchronizing them to clients
* Validate and commit object state, movement, rotation, scale, lock and deletion batches against canonical state before Lua persistence or relay
* Bind object activations to the sending transport identity and reject deleted or unknown dynamic targets before Lua policy runs
* Give spawned references server-issued identities and validate bounded summon metadata plus player or actor authority before canonical creation
* Assign dynamic object IDs on the server and commit object placement batches canonically before legacy Lua persistence or relay handlers run
* Make Lua intent validation fail closed: retain read access, enforcement actions and explicitly scoped intent modifiers while rejecting direct canonical mutation, cross-player edits, packet relay and persistence writes

0.8.1
-----

* Allow GameSettings packet to override clientside VR settings
* Include projectile origins in packets for attacking and casting, necessary for VR compatibility

0.8.0
-----

* Synchronization of custom records for interior cells, allowing for on-the-fly creation of entirely new interiors or ones based on existing interiors
* Synchronization of custom records for clientside scripts, allowing for on-the-fly creation or overriding of MWScripts
* Synchronization of custom records for containers, doors, activators, statics, ingredients, apparatuses, lockpicks, probes, repair tools, lights, body parts, sounds and record-based game settings
* Synchronization of clientside local variables based on which clientside scripts are set to be synchronized by the server
* Synchronization of clientside global variables based on rules defined for each one in the server scripts, with the possibility of also creating new clientside globals on-the-fly
* Synchronization of active spell effects for players and actors that no longer relies on players witnessing the spellcasting associated with the effects
* Synchronization of death animations for players and actors
* Synchronization of merchant inventories and gold pools
* Synchronization of environmental sounds made by players, e.g. when picking up or dropping items, when opening or closing chests and doors
* Synchronization of plant harvesting from herbalism mods
* Reworked attack synchronization with more precision, fixing skipped attacks for creatures with fast attack animations and making melee attack animations not depend on the direction a player or actor is moving in on the current client
* Reworked spellcasting synchronization, fixing improper failed spellcasting for actors with fast casting animations and reducing desyncs by not tying spellcasting for non-local actors and players to their animations on the current client
* Reworked equipment synchronization for players with less spammy packets
* Packet for resetting interior and exterior cells on-the-fly
* Packet for setting players as allies so they don't break each other's stealth and so their companions don't fight back when attacked by mistake
* Packet for overriding cell destinations, useful for moving players to instances of interiors instead of regular interiors
* Packet for tracking hits received by objects
* Packet for tracking dialogue choices selected by players
* Packet for tracking the cooldowns of powers used by players
* Allow GameSettings packet to override clientside game settings
* Allow custom records to override AI services for NPCs, alarm and flee values for NPCs and creatures, as well as scales, blood types, soul values and attack damage for creatures
* Fix freezes related to having too many players in a single interior cell
* Fix packet spam from some situations where actors start fights with players during dialogue
* Fix ObjectActivate packets not being sent when picking up items from inventory screen
* Fix ObjectDelete packets not being sent when non-container items are purchased from merchants who own them
* Fix PlayerItemUse packets not being sent when using quick keys
* Fix ConsoleCommand packets being ignored when sent by the server without a cell being associated with them
* Fix desyncs caused by late-arriving ActorAuthority packets by sending the packets to everyone on the server instead of only the players who have the associated cell loaded
* Fix indexes used when synchronizing the unassigning of quick keys
* Fix stealing being ignored when using Take All on owned containers
* Fix guards ignoring fights between players and other guards
* Prevent players from attacking while in persuasion dialogues with NPCs
* Prevent players from sending DoorState packets when not logged in
* Prevent NPCs from saying their dying words if they have been loaded up as dead from the server
* Prevent players and actors from playing their equipping sounds when they are first encountered
* Alleviate actor-related desyncs by not ignoring an entire packet when one of the actors referenced in it cannot be found
* Track kills caused through spell effects that do damage over time
* Track uses of the console by players
* Add serverside script functions for saving the identities of summoners
* Implement hashing for player passwords

0.7.0
-----

* Synchronization of custom records for spells, potions, enchantments, creatures, NPCs, armor, books, clothing, miscellaneous items and weapons
* Synchronization of weather
* Synchronization of world map exploration
* Synchronization of spells cast through items
* Synchronization of player reputations
* Reworked attack synchronization now accounts for "cast on strike" enchantments, knockdowns and projectile speeds
* Reworked container synchronization that relies on server approval of every container change
* Reworked object synchronization that relies on server approval of every action on objects and tracks whether actions originated from regular gameplay, the console or from ingame scripts
* Reworked time synchronization that preserves ingame date and does not allow for any unilateral clientside time changes
* Reworked summoning synchronization that prevents duplicate summons and retains summon durations
* Reworked inventory, equipment, attribute, skill and dynamic stat packets that are sent more often while containing minimal instead of maximal data
* Packet for activation of objects
* Packet for using items in inventory
* Packet for actor AI
* Packet for actor deaths, used to track their killers
* Packet for overriding collision on objects
* Packet for setting momentum of players
* Packet for saving and loading marked locations and selected spells
* Player scales and disguises as creatures are now included in shapeshift packets
* Soulgem souls are now included in item and object placement packets
* Physics framerate caps and enforced log levels are now included in game settings packets
* Journal entry timestamps are now included in journal packets
* The value of the OnPCDrop variable for player-placed objects is now preserved by being included in object placement packets
* Video play packets no longer have hardcoded synchronization
* Death packets now include clear information about the killers, and deaths through spells are no longer treated as suicides
* Inventory packets no longer include bound items, preventing them from becoming persistent upon quitting
* Fix broken check in equipment synchronization that was preventing throwing weapon synchronization from working
* Fix rare inability to start up game caused by use of potentially invalid pointer for storing cell unloads
* Death as a werewolf now removes status as known werewolf, to prevent infinite aggression from NPCs
* Death as a criminal now prevents witnesses to previous crimes from continuing combat
* Players are now kicked from the server when failing to reply to its handshake
* Players can no longer open up their rest menu before logging in
* NPC followers now follow players correctly from interiors to exteriors and vice versa, and are able to follow non-authority players
* NPCs can now start combat through dialogue with non-authority players
* The console window now displays the unique index of a selected object

0.6.2
-----

* Packet for quick keys
* Packet for player sounds
* Packet for player animations
* Packet for console commands
* Enchantment charge values are now included in item and object placement packets
* Settings packet can now be used to separately enable or disable resting in beds, resting in the wilderness and waiting
* Changes in attribute and skill modifiers now send their respective packets
* Attribute and skill packets using 0 as a modifier can now remove all attribute or skill fortification effects from a player
* Completion of vendor trades and skill training now sends inventory packets
* Item drag and dropping is now finished when arrested or when moved to another cell by the server
* Window minimization no longer pauses the game
* Actor speech captions are now searched for in dialogues instead of being sent in packets

0.6.1
-----

* Record player positions before their last cell change
* Remove inertia from players who are teleported via a packet
* Fix data loss caused by server packets attempting to add invalid items, spells and quests
* Fix client crashes caused by items with state disabling scripts, as well as their side effects of making players disappear to others
* Fix server crashes caused by improper interior initialization when exterior 0, 0 is loaded
* Fix server freezes caused by infinite topic packet spam from local scripts
* Fix spell casting probability synchronization
* Prevent players from using excessively long names

0.6.0
-----

* Synchronization of NPC & creature positions, stats, equipment, speech, attacks, spells & animations
* Reworked server browser with major stability fixes and additional information about servers
* Synchronization of client & server plugins (non-automated)
* Synchronization of leveled & summoned creature spawns
* Synchronization of rotation animations
* Synchronization of journal entries
* Synchronization of faction ranks, reputation and expulsion states
* Synchronization of dialogue topics
* Synchronization of kill counts checked in quest progression
* Synchronization of trap states
* Synchronization of object states (i.e. whether they are enabled or disabled)
* Synchronization of player werewolf states
* Synchronization of time of day
* Packet for saving and loading of read skill books
* Fix to messagebox buttons for client scripts
* Fix to synchronization of object locking/unlocking
* Packet for jailing players
* Packet for setting the difficulty for each player
* Bandwidth optimization for all packet types
* Various fixes to client & server crashes

0.5.2
-----

* Fix to server crash caused by not deleting empty cells upon players disconnecting
* Fix to client freezes caused by invalid spells and races
* Fix to players not being spawned when using other base master files
* Fix to visual glitch where flying players bounced up and down continuously

0.5.1
-----

* Fix to server crash caused by incorrect cell comparison added by bandwidth optimization changes
* Fix to server browser freeze caused by connection failures and incomplete data received from master server

0.5.0
-----

* Server browser
* Synchronization of containers
* Reworked world packets allowing for the saving and loading of world state, including container state
* Bandwidth optimization by forwarding the most frequent player packets only to other players in the same loaded cells

0.4.1
-----

* Packet for saving and loading spellbooks

0.4.0
-----

* Synchronization of spells
* Packet for saving and loading inventories
* Being in a menu no longer prevents you from sending packets about your client
* Fixes to freezes and problems caused by players moving around in cells from expansions/plugins that are not loaded by others

0.3.0
-----

* Synchronization of world object removal, placement, scaling, locking and unlocking
* Synchronization of local, global and member script variables for specific scripts
* Synchronization for the setdelete, placeat, setscale, lock and unlock console commands
* Player markers on minimap
* Death reasons in chat
* Fix to client freeze related to players logging in at the same time
* Fix to server crash related to sending information about invalid players

0.2.0
-----

* Packets for saving and loading classes, birthsigns, dynamic stats, levels, level progress, attribute bonuses from skill increases and progress towards skill increases
* Version checking to prevent mismatches between clients and servers

0.0.1b
------

* Synchronization of attributes and skills
* Fix to memory leaks related to player initialization on Windows servers
* Fix to various graphical glitches
* Main menu buttons for starting, saving and loading games are now disabled

0.0.1a
------

* Combat animation
* Synchronization of melee and ranged (bow, crossbow, throwable weapons) combat
* Synchronization of health, magicka, fatigue and death
* Synchronization of cell changes
* Server-side Lua scripting
* Chat

0.0.1
-----

* Initial networking and packet architecture
* Synchronization of player character generation
* Synchronization of player position
* Synchronization of player attack states (unarmed, armed with a weapon, using a spell)
* Synchronization of movement and jump animations
