# GameMaker wrapper: manual smoke test

The engines cannot run in CI. Run this list before a release and after any change to the wrapper, the bridge core
(`shared/zoko-core.js`) or the JS SDK. Tick every box; note the engine version you used.

## What is verified without the engine

- `tests/gamemaker.test.ts` runs `zokogames.js` against a fake `GMS_API.send_async_event_social` and checks that the GML simulator
  (`zokogames_sim.gml`) has the same function names (also enforced by `tools/check-coverage.mjs`).
- GML is not compiled here. The extension cannot reach GameMaker audio: pause and mute in your Async - Social event (`ad_started`).
- `node tools/check-coverage.mjs` (from `packages/sdk-engines`): every JS SDK member has a README row, the wrapper name in each row
  exists in the source, the error-code table is complete, versions match.

## IDE (simulator, non-HTML5 targets)

- [ ] Import the extension, register the functions from README.md; run on Windows/macOS: `zoko_init()` answers through Async - Social
      with `ok` 1 from the GML simulator.
- [ ] `gml/examples.gml`: `ad_started` pauses (`audio_pause_all()`), `ad_finished` resumes.

## HTML5 target

- [ ] Game Options > HTML5 > Included file / index.html: the `<script src="https://sdk.zokogames.com/zokogames-sdk-v1.js">` tag is present.
- [ ] Every Async - Social event carries `type` = `"zoko"`; `request_id` matches the id the function returned.
- [ ] `zoko_game_screenshot_tick()` in Post Draw: the feedback screenshot shows the frame.

## Web build against the portal

Serve the export locally (`npx serve <folder>`) and open it on `http://localhost:<port>/`: the SDK runs in local mode (environment
`local`). Then upload the zip on the developer console and open it in the [Preview tool](/preview) (environment `zokogames`). In both:

- [ ] Init finishes; environment is `local` (localhost) or `zokogames` (Preview). The browser console shows no exception from the wrapper.
- [ ] The portal loading bar moves while the engine downloads and disappears when the game calls loading stop.
- [ ] Midgame ad: on *ad started* the game is paused and silent; on *ad finished* it resumes with sound, and **the keyboard works
      without clicking the game first** (focus is handed back to the canvas).
- [ ] Rewarded ad: the reward is granted only after *ad finished*. In Preview switch ads off: *ad error* arrives with `adsDisabled`
      and the game resumes.
- [ ] Two ads requested at once: the second fails with `other` at once; the first still finishes.
- [ ] Toggle **Mute** in Preview: the game's audio follows (through your `settings_changed` handler). Toggle it during an ad: sound stays off until the ad ends,
      then follows the setting.
- [ ] Banner: request one over a marked area, it appears there; resize the window and request again; clear it. A refused request
      (`notVisible`, `bannersDisabled`) leaves no empty overlay. `zoko_banner_hide_all_banners` hides every banner, `zoko_banner_show_all_banners` brings them back.
- [ ] Score: signed in, `zoko_user_encrypt_score(10, key, 0)` delivers a payload in Social that `zoko_user_submit_score` accepts; a guest gets `userNotAuthenticated`, an empty key `invalidArgument`.
- [ ] Sign-in prompt and account-link prompt: cancel gives `userCancelled`; afterwards the keyboard reaches the game again.
- [ ] Cloud save: set an item, reload the page, read it back. A value over 1 MiB fails with `dataLimitExceeded`.
- [ ] Store in sandbox: catalogue, buy (checkout opens, closing it gives `purchaseCancelled`, keyboard works afterwards), inventory,
      consume, purchase token.
- [ ] Room: open the game in two signed-in tabs, `updateRoom` in one, join from the invite in the other, send a message both ways,
      set state as host, leave. A guest gets `roomUnavailable`.
- [ ] Feedback form (portal menu > Report a problem): the attached screenshot shows the game, not a black frame.
- [ ] Preview **kids mode**: init works, the user is null, `isUserAccountAvailable` and the store are false, room calls fail with
      `roomUnavailable`, achievements list is empty, ads fail with `adsDisabled`; the game never stops on any of these.
- [ ] Game id (1.8.0): after `zoko_init()` completes, `zoko_game_get_game_id()` returns the portal's id (`simulated-game` in the simulator).
- [ ] Mirror IndexedDB (1.8.0): call `zoko_data_mirror_indexeddb("")` right after init; its Async - Social event arrives before the first file/ini load, and saves written before clearing site data come back after a reload.
- [ ] Preview **offline**: the offline flag and event change both ways.
- [ ] Block `sdk.zokogames.com` in the browser devtools (request blocking) and reload: `zoko_init()` answers `ok` 0 with `error_code` `sdkNotLoaded`; the game still starts.
