// ---- Create event of a persistent controller object -------------------------------------------------
zoko_pending = ds_map_create();      // request_id -> callback name
zoko_user = undefined;
zoko_user_request = -1;
zoko_friends_request = -1;
zoko_ready = false;
zoko_init_request = zoko_init();

// ---- Async - Social event ---------------------------------------------------------------------------
if (async_load[? "type"] != "zoko") exit;

var _event = async_load[? "event"];
var _rid = async_load[? "request_id"];

switch (_event) {
    case "response":
        var _ok = async_load[? "ok"] == 1;
        var _result = _ok ? json_parse(async_load[? "result"]) : undefined;
        if (_rid == zoko_init_request) {
            if (_ok) { zoko_ready = true; show_debug_message("ZokoGames ready in " + zoko_environment()); }
            else show_debug_message("init failed: " + async_load[? "error_code"]);
        } else if (_rid == zoko_user_request) {
            zoko_user = _result; // undefined when logged out
        } else if (_rid == zoko_friends_request && _ok) {
            show_debug_message("friends: " + string(array_length(_result.friends)) + " of " + string(_result.total));
        } else if (!_ok) {
            show_debug_message("request " + string(_rid) + " failed: " + async_load[? "error_code"] + " " + async_load[? "error_message"]);
        }
        break;

    // Pause and mute in ad_started, resume in ad_finished / ad_error.
    case "ad_started":  global.paused = true; audio_pause_all(); break;
    case "ad_finished": global.paused = false; audio_resume_all(); global.coins += 50; break; // rewarded ad: grant reward here
    case "ad_error":    global.paused = false; audio_resume_all(); show_debug_message("ad error: " + async_load[? "error_code"]); break;

    case "settings_changed":
        var _s = json_parse(async_load[? "result"]);
        if (_s.muteAudio) audio_master_gain(0); else audio_master_gain(1);
        break;
    case "auth_changed": zoko_user = json_parse(async_load[? "result"]); break;
    case "join_room":    show_debug_message("join room params: " + async_load[? "result"]); break;

    // Room data channel (SDK 1.3.0): messages between players and a host-written shared state.
    case "room_message":
        var _rm = json_parse(async_load[? "result"]);      // { from, data, direct, seq, ts }
        show_debug_message("room message from " + _rm.from + ": " + json_stringify(_rm.data));
        break;
    case "room_state":
        var _rs = json_parse(async_load[? "result"]);      // { state, change: { by, keys, rev } }
        show_debug_message("room state: " + json_stringify(_rs.state));
        break;
    case "room_members":      show_debug_message("members: " + async_load[? "result"]); break;
    case "room_host_changed": if (json_parse(async_load[? "result"]).isHost) zoko_room_set_state(json_stringify({ turn: "X" })); break;
    case "room_error":        show_debug_message("room error: " + json_parse(async_load[? "result"]).code); break;

    // SDK 1.4.0: the portal's feedback form asks for a picture; zoko_game_screenshot_tick() in Post Draw answers it.
    case "screenshot_requested": break;
    case "mirror_error":      show_debug_message("mirror error: " + json_parse(async_load[? "result"]).code); break;
}

// ---- anywhere in the game ---------------------------------------------------------------------------
zoko_ad_request_ad("midgame");                 // or "rewarded"
zoko_ad_request_ad("rewarded");

zoko_game_gameplay_start();                    // player is in a level
zoko_game_gameplay_stop();                     // back in the menu
zoko_game_happytime();

zoko_user_request = zoko_user_get_user();      // answer arrives in the Social event
zoko_friends_request = zoko_user_list_friends(1, 20);

// banner at the bottom of a 960x540 window: responsive size fitting 728x90
zoko_banner_request_responsive_banner("bottom", 116, 450, 728, 90, window_get_width(), window_get_height());

zoko_banner_hide_all_banners();                // e.g. while a cutscene plays; zoko_banner_show_all_banners() brings them back

// score: encrypt first (answer arrives in the Social event), then submit the payload
zoko_score_request = zoko_user_encrypt_score(1200, "my-board-key", 0);   // earned_at 0 = live run

// cloud save is synchronous
zoko_data_set_item("level", string(7));
var _level = real(zoko_data_get_item("level"));
if (zoko_data_has_key("name")) show_debug_message(zoko_data_get_item("name"));

// structured arguments travel as JSON strings
zoko_game_set_game_context(json_stringify({ level: 7, hard: true }));
zoko_analytics_track_order("xsolla", json_stringify({ sku: "gems_100", price: 0.99 }));

// ---- Store, loading progress and payment token -----------------------------------------------------
// Call after the "init" response arrived.
if (zoko_store_is_available()) {
    zoko_store_request = zoko_store_get_catalog_items(50, 0);   // response.result: [{ sku, name, price: { amount, currency }, consumable, ... }]
}
// buy:     zoko_store_buy_item("sku");                 // response.result: { itemId } once paid; verify on your server
// consume: zoko_store_consume_item("sku", 1);
// inventory: zoko_store_get_player_inventory(50, 0);
// loading room: zoko_game_loading_start(); ... zoko_game_loading_progress(40); ... zoko_game_loading_stop();
// payment provider token: zoko_store_get_purchase_token();   (zoko_user_get_xsolla_user_token is the deprecated name)

// ---- Purchase example --------------------------------------------------------------------------------
// Create:        shop_cat = -1; shop_buy = -1; if (zoko_store_is_available()) shop_cat = zoko_store_get_catalog_items(50, 0);
// Press "buy":   shop_buy = zoko_store_buy_item("gems_100");
// Async - Social (event "response"):
//   var _rid = async_load[? "request_id"], _ok = async_load[? "ok"] == 1;
//   if (_rid == shop_cat && _ok) shop_items = json_parse(async_load[? "result"]);        // array of { sku, name, price, consumable }
//   if (_rid == shop_buy) {
//       if (_ok) show_debug_message("paid: " + json_parse(async_load[? "result"]).itemId);   // verify ownership on your server
//       else if (async_load[? "error_code"] == "purchaseCancelled") show_debug_message("closed the checkout");
//       else if (async_load[? "error_code"] == "userNotAuthenticated") zoko_user_show_auth_prompt();
//       else show_debug_message(async_load[? "error_code"] + ": " + async_load[? "error_message"]);
//   }
// All store codes: zoko_error_codes("store")

// room data channel: join a room first, then send to the others (never to yourself on the portal)
zoko_game_update_room(json_stringify({ roomId: "match-1", isJoinable: true }));
zoko_room_send(json_stringify({ type: "move", cell: 4 }));
if (zoko_room_is_host()) zoko_room_set_state(json_stringify({ turn: "O" }));   // host only; null removes a key
var _members = json_parse(zoko_room_get_members());                             // array of { id, username, profilePictureUrl }

// ---- SDK 1.4.0: chat reports, screenshot provider, localStorage mirror ---------------------------------
zoko_game_report_chat(json_stringify({ reportedName: "Trixie", message: "buy gold at example", reason: "spam", roomId: "match-1",
    context: [{ name: "Trixie", text: "hi" }] }));      // reason: abuse | spam | cheating | other
zoko_game_set_screenshot_provider(1);                  // once, after init; Post Draw event of the controller: zoko_game_screenshot_tick();
zoko_data_mirror_local_storage(json_stringify({ prefix: "save_" })); // only for keys the browser keeps in localStorage
