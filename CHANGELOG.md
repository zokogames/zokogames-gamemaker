# Changelog

## 1.8.1 (2026-11-26)

- Written against JavaScript SDK 1.8.1 (scores sealed on the portal's clock); no API change.

## 1.8.0 (2026-11-25)

- Fix: the editor simulator rejected an empty `encryptedScore` in `submitScore` with `invalidArgument`; like the SDK, it now accepts it (the value for a leaderboard without an encryption key).
- New `zoko_banner_hide_all_banners()` and `zoko_banner_show_all_banners()` (`banner.hideAllBanners`, `banner.showAllBanners`): hide or show every banner without clearing it.
- New `zoko_user_encrypt_score(score, key, earned_at)` (`user.encryptScore`): the payload for `zoko_user_submit_score` arrives in Async - Social; guests get `userNotAuthenticated`, a bad score or key `invalidArgument`.
- New `zoko_game_get_game_id()` (`game.gameId`; simulator `simulated-game`), `zoko_data_mirror_indexeddb(databases_json)` and `zoko_data_stop_mirror_indexeddb()` (`data.mirrorIndexedDB`): the mirror is asynchronous (request id, result in Async - Social), so call it right after init and wait for its event before loading saves.
- The plugin now targets SDK 1.8.0 and the wrapper constant (`zoko_version()`) now reads "1.8.0".

## 1.7.0 (2026-11-23)

- New social event `room_left` (`game.room.addLeftListener`): `result` is JSON `{reason, roomId}`, `reason` is `left`, `kicked`, `closed` or `disconnected`.
- New `zoko_analytics_track(name, params_json)` (`analytics.track`), fire-and-forget; the simulator validates the name and logs the call.
- The plugin now targets SDK 1.7.0 and the wrapper constant (`zoko_version()`) now reads "1.7.0".
- `data.mirrorIndexedDB` is not bound yet: it must run before the engine boots.
- `game.gameId` is still not bound.

## 1.6.4 of the JavaScript SDK (source only, 2026-11-23)

- No plugin change: targets SDK 1.6.4 (delayed scores are not wrapped). The only SDK change a plugin can notice: in local mode the mock now refuses a midgame ad with `adCooldown` until the game has called gameplay start (or 30 seconds of visible page time have passed), so call `gameplayStart` when play begins, before the first midgame ad. The wrapper constant that reports the SDK version now reads `"1.6.4"` in this source; the published zips keep reporting the version they were built with until the next plugin release. Nothing to do for games already built with the plugin.

## 1.6.3 of the JavaScript SDK (source only, 2026-11-22)

- Targets the JavaScript SDK 1.6.3 (messages and console warnings only, plus one fix: `ad.requestAd` resolves when the callbacks object cannot be read; no wrapper API change and no wrapper change is needed). The wrapper constant that reports the SDK version now reads `"1.6.3"` in this source; the published zips keep reporting the version they were built with until the next plugin release. Nothing to do for games already built with the plugin.

## Unreleased — documentation

- Documentation only (no version bump, no source change): the supported export target is HTML5; the GX.games (WebAssembly) export is not supported because its runner has no `GMS_API`, so Async - Social events are not delivered (the plugin logs `(no GMS_API)`).

## Unreleased

- Targets the JavaScript SDK 1.6.2 (additive: one-time console notices, reserved host labels at any depth, read-only `SDK.game.gameId`, which the wrapper does not expose yet; no wrapper change is needed). The wrapper constant that reports the SDK version now reads `"1.6.2"` in this source; the published zips report `"1.6.1"` until the next plugin release. Nothing to do for games already built with this plugin.

## 1.6.2 (2026-11-21)

- Targets the JavaScript SDK 1.6.1 (a security hardening of the SDK itself: init is answered only by portal pages, a local page counts only for a local game; no wrapper API change). The constant that reports the SDK release now reads `"1.6.1"` (`zoko_version()`). Nothing to do for games already built with this plugin.
- The shared bridge core (`zokogames.js`) validates like the SDK: store page `limit` / `offset` reach the SDK unchanged (an invalid one is now `invalidArgument` instead of the default page), the user-token call passes the key type on (`""` keeps the default), a room send target must be a member id, a room state change refuses a `remove` that is not a list of keys and a `patch` that is not an object, and the store sandbox flag must be a boolean (the wrapper converts its own argument).
- Fix: in the GML simulator a store page `limit` or `offset` that is a fraction was accepted; like the SDK it is now `invalidArgument` (a left-out value still takes the default, 50 and 0).

## 1.6.1 (2026-11-20)

- Still targets the JavaScript SDK 1.6.0 (`zoko_version()` stays `"1.6.0"`); this release fixes extension code only. Checked against the GameMaker manual and the open-source HTML5 runner, not yet run in the IDE. The plugin version is now stated in the header of `zokogames.js` and `zokogames_sim.gml`.
- Fix: `zokogames_sim.gml` is now in the documented GML extension format: one `#define` section per function reading `argument[i]` (same 91 names and behaviour). Global code outside a `#define` never ran, so `global.zoko_sim_config` was undefined; the config now comes from `__zoko_sim_init` (set it as the extension's Init Function; it is also called lazily).
- Fix: Async - Social events are delivered on a microtask, in order, so an event raised while a `zoko_*` call is still running no longer clobbers the caller's `async_load`.
- Docs: install steps use the IDE's argument types (double / string), say where the SDK script tag goes, and name the simulator's Init Function.
- Docs fix: the README table of functions to declare in the extension missed 14 functions (`zoko_game_is_kids_mode`, `zoko_game_report_chat`, the screenshot and localStorage-mirror functions, the seven `zoko_room_*`) and gave "1 or 0" as the return of 14 functions that return a request id and answer with a `response` event. The table is now complete and correct, and `tools/engine-verify/gamemaker-static.mjs` checks it against `zokogames.js` and `zokogames_sim.gml` (names, argument lists, sync or async return), plus every call in `gml/examples.gml` and the README. `zoko_version()` is described as the JS SDK version it returns, not the wrapper version. No code change; not yet run in the IDE.

## 1.6.0 (2026-11-19)

- Matches the JavaScript SDK 1.6.0 (additive): `zoko_game_update_room` passes `isPublic` (true/false) in its JSON like every other key, so the host's friends can join from their friends list. Rooms stay private by default; only the room host's value counts, and kids mode keeps rooms private. No code change.

## 1.5.0 (2026-11-19)

- Matches the JavaScript SDK 1.5.0 (additive): `game.settings` carries `kidsMode` (true when the game runs in kids mode: no chat, rooms, sign-in prompts or personalised ads). A portal that predates it does not send the field; keep honouring `disableChat`. The simulator/editor mock reports `kidsMode: false` unless kids mode is switched on, and then also turns chat off, like the portal. The SDK's new `LeaderboardEntry` type (leaderboard rows: `isYou`, opaque per-game `userId`) is type only and has no wrapper binding, as the SDK has no leaderboard read call. No existing API changes.
- `zoko_game_is_kids_mode()` (1/0) in both the HTML5 extension and the GML simulator; `zoko_game_get_settings()` JSON carries `kidsMode`. Simulator config `kids_mode`.

## 1.4.1 (2026-11-19)

- Matches the JavaScript SDK 1.4.1 (a fix release with no API change: inside the portal the handshake waits up to 15 s instead of 1.5 s, per-key user tokens, game calls that resolve with a warning when the portal does not answer, cheaper cloud-save writes with retried syncs). No wrapper API change from the SDK side.

- After an ad, the sign-in or account-link prompt or a checkout, keyboard focus is handed back to the game frame and its canvas (shared bridge core), so keys work without a click.
- README: rows for the ad callbacks, `ERROR_CODE_DESCRIPTIONS`, `SDK_VERSION`. New `TESTING.md`.

## 1.4.0

- Matches the JavaScript SDK 1.4.0 (`game.reportChat`, `game.onScreenshotRequest`, `data.mirrorLocalStorage`, all additive). Real engine bindings for all three: chat reports, a screenshot provider (with a default end-of-frame capture) and the localStorage mirror, each with editor/mock behaviour and tests. The mirror only sees browser localStorage, not the IndexedDB saves most engines use. No existing API changes.

## 1.3.1

- Matches the JavaScript SDK 1.3.1 (a fix release: the ad request times out after 30 s when the host never answers, malformed host messages are ignored, `SDK.init()` is safe without `window`, loading the script twice keeps the first instance, and `ERROR_CODE_DESCRIPTIONS` is exported). No wrapper API change.

## 1.3.0

- Matches the JavaScript SDK 1.3.0: adds the room data channel (`game.room`): `zoko_room_send`, `zoko_room_send_to`, `zoko_room_set_state`, `zoko_room_get_state`, `zoko_room_get_members`, `zoko_room_is_host`, `zoko_room_self_id` in the HTML5 extension and the GML simulator (same names), and the social events `room_message`, `room_state`, `room_members`, `room_host_changed`, `room_error`. `zoko_error_codes` gains `room`.

## 1.2.0

- Matches the JavaScript SDK 1.2.0: adds offline awareness, a read-only offline flag plus a change notification (see the README coverage table for `game.isOffline`, `game.addOfflineListener`, `game.removeOfflineListener`).
- Adds the achievements module (additive): list, unlock and an unlock notification (see the README coverage table for `achievements.list`, `achievements.unlock`, `achievements.onUnlock`).

## 1.1.1

- Matches the JavaScript SDK 1.1.1: the banner refresh floor now holds across clear and request cycles, and local mode reads invite parameters from the page URL.

## 1.1.0

- Matches the JavaScript SDK 1.1.0: `store.getPurchaseToken` (`user.getXsollaUserToken` stays as a deprecated alias) and the `ERROR_CODES` tables, with a purchases example.

## 1.0.0

- Full coverage of the JavaScript SDK 1.0.0: ad, banner, game, user, data, store, analytics, events and error codes.
- New in this release: `game.loadingProgress`, `game.showInviteButton` / `hideInviteButton`, `game.isInstantJoin`,
  `store.getPurchaseToken` (`user.getXsollaUserToken` kept as a deprecated alias), the `ERROR_CODES` tables, the whole `store` module (catalogue, inventory, buy, consume, sandbox).
- Added `zoko_version()`, store and loading-progress functions, the payment token function, and parity checking between the JS and GML files.
- Coverage is enforced: `node tools/check-coverage.mjs` fails when this README's API table misses a JS SDK member.
