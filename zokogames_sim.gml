#define __zoko_sim_init
/// ZokoGames SDK simulator for NON-HTML5 GameMaker targets (Windows, macOS, Linux, ...). Plugin version 1.8.1.
/// Add this file to the same extension as zokogames.js and mark it for every platform except HTML5.
/// It defines the same zoko_* functions and answers through the same Async - Social event layout, so a
/// game runs unchanged in the IDE. Edit global.zoko_sim_config before calling zoko_init() to tune it
/// (set __zoko_sim_init as this file's Init Function so the defaults exist before your first Create event).
/// Needs GameMaker 2023.1+ (call_later). GML closures do not capture locals, so arguments travel in structs.
/// Format: the GML extension format of the GameMaker manual, one `#define name` section per function, arguments read with
/// argument[i]. The IDE lists every section as an extension function; the __zoko_* ones are internal helpers.
/// Init Function of this file (set it in the extension's file properties): creates global.zoko_sim_config with the defaults
/// below unless the game already made one. Every simulator function also calls it, so a missing Init setting is harmless.
    if (variable_global_exists("zoko_sim_config")) return;
    global.zoko_sim_config = {
        disabled: false,
        account_available: true,
        logged_in: true,
        username: "SimPlayer",
        user_id: "sim-user-1",
        friend_count: 12,
        ad_behaviour: "fill", // "fill" | "no_fill" | "error"
        ad_duration: 1.5,     // seconds
        adblock: false,
        mute_audio: false,
        offline: false,
        disable_chat: false,
        kids_mode: false,     // SDK 1.5.0: settings.kidsMode; like the portal it also turns chat off
        store_available: true,
        verbose: true
    };

#define __zoko_cfg
/// global.zoko_sim_config, created with the defaults when the game has not made one yet.
    __zoko_sim_init();
    return global.zoko_sim_config;

#define __zoko_sim
/// Simulator state, created on first use (a global rather than a `static`, so it works in every extension function).
    __zoko_sim_init();
    if (!variable_global_exists("__zoko_sim_state")) {
        global.__zoko_sim_state = {
            next_id: 1, initialized: false, environment: "disabled", logged_in: false,
            ad_playing: false, auth_open: false, data: {}, inventory: {}, banners: {}, last_error: "", invite_params: {}, achievements: {}, room_state: {}, room_rev: 0, room_seq: 0
        };
    }
    return global.__zoko_sim_state;

#define __zoko_log
    var text = argument_count > 0 ? argument[0] : undefined;
    if (__zoko_cfg().verbose) show_debug_message("[ZokoGames simulator] " + text);

#define __zoko_send
/// Deliver one Async - Social event. `fields` is a struct of strings/numbers.
    var fields = argument_count > 0 ? argument[0] : undefined;
    var m = ds_map_create();
    m[? "type"] = "zoko";
    var names = variable_struct_get_names(fields);
    for (var i = 0; i < array_length(names); i++) m[? names[i]] = fields[$ names[i]];
    event_perform_async(ev_async_social, m); // the runtime destroys the map afterwards

#define __zoko_after
/// Run `fn` with `self` bound to `data` after `seconds`.
    var seconds = argument_count > 0 ? argument[0] : undefined;
    var fn = argument_count > 1 ? argument[1] : undefined;
    var data = argument_count > 2 ? argument[2] : undefined;
    call_later(max(seconds, 0.001), time_source_units_seconds, method(data, fn));

#define __zoko_reply
    var rid = argument_count > 0 ? argument[0] : undefined;
    var m = argument_count > 1 ? argument[1] : undefined;
    var ok = argument_count > 2 ? argument[2] : undefined;
    var result = argument_count > 3 ? argument[3] : undefined;
    var error_code = argument_count > 4 ? argument[4] : undefined;
    var error_message = argument_count > 5 ? argument[5] : undefined;
    var fields = { event: "response", request_id: rid, method: m, ok: ok ? 1 : 0 };
    if (ok) fields.result = is_undefined(result) ? "null" : json_stringify(result);
    else { fields.error_code = error_code; fields.error_message = error_message; }
    __zoko_send(fields);

#define __zoko_ok
    var rid = argument_count > 0 ? argument[0] : undefined;
    var m = argument_count > 1 ? argument[1] : undefined;
    var value = argument_count > 2 ? argument[2] : undefined;
    __zoko_reply(rid, m, true, value, "", "");

#define __zoko_fail
    var rid = argument_count > 0 ? argument[0] : undefined;
    var m = argument_count > 1 ? argument[1] : undefined;
    var code = argument_count > 2 ? argument[2] : undefined;
    var message = argument_count > 3 ? argument[3] : undefined;
    __zoko_reply(rid, m, false, undefined, code, message);

#define __zoko_async
/// Reserve a request id and run `work(rid, method, args)` one tick later (always asynchronous, like the browser).
    var _method = argument_count > 0 ? argument[0] : undefined;
    var _work = argument_count > 1 ? argument[1] : undefined;
    var _args = argument_count > 2 ? argument[2] : {};
    var job = { rid: __zoko_sim().next_id++, m: _method, w: _work, a: _args };
    __zoko_after(0.001, function() { w(rid, m, a); }, job);
    return job.rid;

#define __zoko_guard
    var rid = argument_count > 0 ? argument[0] : undefined;
    var m = argument_count > 1 ? argument[1] : undefined;
    if (__zoko_cfg().disabled) { __zoko_fail(rid, m, "sdkDisabled", "The SDK is disabled in this environment"); return false; }
    if (!__zoko_sim().initialized) { __zoko_fail(rid, m, "sdkNotInitialized", "Call zoko_init first"); return false; }
    return true;

#define __zoko_user
    var c = __zoko_cfg();
    return { username: c.username, profilePictureUrl: "", __dangerousUserId: c.user_id };

#define __zoko_ack
    var _method = argument_count > 0 ? argument[0] : undefined;
    return __zoko_async(_method, function(rid, m, a) {
        if (__zoko_guard(rid, m)) { __zoko_log(m); __zoko_ok(rid, m); }
    });

#define zoko_init
// ---------------------------------------------------------------- init / state
    return __zoko_async("init", function(rid, m, a) {
        var c = __zoko_cfg(), s = __zoko_sim();
        s.initialized = true;
        s.environment = c.disabled ? "disabled" : "local";
        s.logged_in = c.logged_in && c.account_available;
        __zoko_log("init (environment " + s.environment + ")");
        __zoko_ok(rid, m, {
            environment: s.environment, isQaTool: false,
            settings: { disableChat: c.disable_chat || c.kids_mode, kidsMode: c.kids_mode, muteAudio: c.mute_audio },
            systemInfo: {
                countryCode: "US", locale: "en-US", device: { type: "desktop" },
                os: { name: "simulator", version: "" }, browser: { name: "GameMaker", version: GM_runtime_version },
                applicationType: "web"
            },
            isUserAccountAvailable: c.account_available, isInstantMultiplayer: false, isOffline: c.offline,
            storeAvailable: c.store_available, gameId: "simulated-game"
        });
    });

#define zoko_is_initialized
    return __zoko_sim().initialized ? 1 : 0;

#define zoko_environment
    return __zoko_sim().environment;

#define zoko_version
    return "1.8.1";

#define zoko_is_qa_tool
    return 0;

#define zoko_ad_request_ad
// ---------------------------------------------------------------- ad
    var type = argument_count > 0 ? argument[0] : undefined;
    return __zoko_async("ad.requestAd", function(rid, m, a) {
        if (!__zoko_guard(rid, m)) return;
        var s = __zoko_sim(), cfg = __zoko_cfg();
        if (a.type != "midgame" && a.type != "rewarded") { __zoko_fail(rid, m, "invalidArgument", "ad type must be \"midgame\" or \"rewarded\""); return; }
        if (s.ad_playing || cfg.ad_behaviour == "no_fill") {
            __zoko_send({
                event: "ad_error", request_id: rid, ok: 0,
                error_code: s.ad_playing ? "other" : "unfilled",
                error_message: s.ad_playing ? "Another ad request is already in progress" : "No ad was available"
            });
            __zoko_ok(rid, m);
            return;
        }
        s.ad_playing = true;
        __zoko_send({ event: "ad_started", request_id: rid, ok: 1 });
        __zoko_log("ad started (" + a.type + ")");
        __zoko_after(cfg.ad_duration, function() {
            __zoko_sim().ad_playing = false;
            if (__zoko_cfg().ad_behaviour == "error") {
                __zoko_send({ event: "ad_error", request_id: rid, ok: 0, error_code: "other", error_message: "Simulated ad error" });
            } else {
                __zoko_send({ event: "ad_finished", request_id: rid, ok: 1 });
            }
            __zoko_ok(rid, m);
        }, { rid: rid, m: m });
    }, { type: type });

#define zoko_ad_has_adblock
    return __zoko_async("ad.hasAdblock", function(rid, m, a) {
        if (__zoko_guard(rid, m)) __zoko_ok(rid, m, __zoko_cfg().adblock);
    });

#define __zoko_banner
// ---------------------------------------------------------------- banner
    var rid = argument_count > 0 ? argument[0] : undefined;
    var m = argument_count > 1 ? argument[1] : undefined;
    var id = argument_count > 2 ? argument[2] : undefined;
    var size_ok = argument_count > 3 ? argument[3] : undefined;
    var size_text = argument_count > 4 ? argument[4] : undefined;
    var s = __zoko_sim();
    if (id == "") { __zoko_fail(rid, m, "missingId", "A container id is required"); return; }
    if (!size_ok) { __zoko_fail(rid, m, "invalidSize", size_text + " is not a supported banner size"); return; }
    if (s.ad_playing) { __zoko_fail(rid, m, "videoAdPlaying", "A video ad is playing"); return; }
    if (variable_struct_exists(s.banners, id) && current_time - s.banners[$ id] < 30000) {
        __zoko_fail(rid, m, "bannerCooldown", "Banners can refresh at most every 30 seconds");
        return;
    }
    s.banners[$ id] = current_time;
    __zoko_log("banner shown: " + id);
    __zoko_ok(rid, m);

#define zoko_banner_request_banner
    var id = argument_count > 0 ? argument[0] : undefined;
    var width = argument_count > 1 ? argument[1] : undefined;
    var height = argument_count > 2 ? argument[2] : undefined;
    var x = argument_count > 3 ? argument[3] : undefined;
    var y = argument_count > 4 ? argument[4] : undefined;
    var w = argument_count > 5 ? argument[5] : undefined;
    var h = argument_count > 6 ? argument[6] : undefined;
    var area_w = argument_count > 7 ? argument[7] : undefined;
    var area_h = argument_count > 8 ? argument[8] : undefined;
    return __zoko_async("banner.requestBanner", function(rid, m, a) {
        if (!__zoko_guard(rid, m)) return;
        var size = string(a.width) + "x" + string(a.height);
        __zoko_banner(rid, m, string(a.id), array_contains(["728x90", "300x250", "320x50", "468x60", "320x100"], size), size);
    }, { id: id, width: width, height: height });

#define zoko_banner_request_responsive_banner
    var id = argument_count > 0 ? argument[0] : undefined;
    var x = argument_count > 1 ? argument[1] : undefined;
    var y = argument_count > 2 ? argument[2] : undefined;
    var w = argument_count > 3 ? argument[3] : undefined;
    var h = argument_count > 4 ? argument[4] : undefined;
    var area_w = argument_count > 5 ? argument[5] : undefined;
    var area_h = argument_count > 6 ? argument[6] : undefined;
    return __zoko_async("banner.requestResponsiveBanner", function(rid, m, a) {
        if (!__zoko_guard(rid, m)) return;
        __zoko_banner(rid, m, string(a.id), true, "");
    }, { id: id });

#define zoko_banner_clear_banner
    var id = argument_count > 0 ? argument[0] : undefined;
    return __zoko_async("banner.clearBanner", function(rid, m, a) {
        if (!__zoko_guard(rid, m)) return;
        variable_struct_remove(__zoko_sim().banners, string(a.id));
        __zoko_ok(rid, m);
    }, { id: id });

#define zoko_banner_clear_all_banners
    return __zoko_async("banner.clearAllBanners", function(rid, m, a) {
        if (!__zoko_guard(rid, m)) return;
        __zoko_sim().banners = {};
        __zoko_ok(rid, m);
    });

#define zoko_banner_hide_all_banners
    return __zoko_async("banner.hideAllBanners", function(rid, m, a) {
        if (!__zoko_guard(rid, m)) return;
        __zoko_ok(rid, m);
    });

#define zoko_banner_show_all_banners
    return __zoko_async("banner.showAllBanners", function(rid, m, a) {
        if (!__zoko_guard(rid, m)) return;
        __zoko_ok(rid, m);
    });

#define zoko_game_gameplay_start
// ---------------------------------------------------------------- game
    return __zoko_ack("game.gameplayStart");

#define zoko_game_gameplay_stop
    return __zoko_ack("game.gameplayStop");

#define zoko_game_loading_start
    return __zoko_ack("game.loadingStart");

#define zoko_game_loading_stop
    return __zoko_ack("game.loadingStop");

#define zoko_game_hide_invite_button
    return __zoko_ack("game.hideInviteButton");

#define zoko_game_is_instant_join
    return zoko_game_is_instant_multiplayer();

#define zoko_game_loading_progress
    var percentage = argument_count > 0 ? argument[0] : undefined;
    return __zoko_async("game.loadingProgress", function(rid, m, a) {
        if (!__zoko_guard(rid, m)) return;
        if (!is_numeric(a.p) || a.p < 0 || a.p > 100) __zoko_fail(rid, m, "invalidArgument", "percentage must be a number between 0 and 100");
        else __zoko_ok(rid, m);
    }, { p: percentage });

#define zoko_game_show_invite_button
    var params_json = argument_count > 0 ? argument[0] : undefined;
    return zoko_game_invite_link(params_json);

#define zoko_game_happytime
    return __zoko_ack("game.happytime");

#define zoko_game_left_room
    return __zoko_ack("game.leftRoom");

#define zoko_game_clear_game_context
    return __zoko_ack("game.clearGameContext");

#define zoko_game_report_game_completed_percentage
    var percentage = argument_count > 0 ? argument[0] : undefined;
    return __zoko_async("game.reportGameCompletedPercentage", function(rid, m, a) {
        if (!__zoko_guard(rid, m)) return;
        if (!is_numeric(a.p) || a.p < 0 || a.p > 100) __zoko_fail(rid, m, "invalidArgument", "percentage must be a number between 0 and 100");
        else __zoko_ok(rid, m);
    }, { p: percentage });

#define zoko_game_set_game_context
    var context_json = argument_count > 0 ? argument[0] : undefined;
    return __zoko_async("game.setGameContext", function(rid, m, a) {
        if (!__zoko_guard(rid, m)) return;
        try { if (!is_struct(json_parse(a.j))) throw "not an object"; __zoko_ok(rid, m); }
        catch (e) { __zoko_fail(rid, m, "invalidArgument", "context must be an object of string, number or boolean values"); }
    }, { j: context_json });

#define zoko_game_update_room
    var update_json = argument_count > 0 ? argument[0] : undefined;
    return __zoko_async("game.updateRoom", function(rid, m, a) {
        if (!__zoko_guard(rid, m)) return;
        try { if (!is_struct(json_parse(a.j))) throw "not an object"; __zoko_ok(rid, m); }
        catch (e) { __zoko_fail(rid, m, "invalidArgument", "update must be an object"); }
    }, { j: update_json });

#define zoko_game_invite_link
    var params_json = argument_count > 0 ? argument[0] : undefined;
    return __zoko_async("game.inviteLink", function(rid, m, a) {
        if (!__zoko_guard(rid, m)) return;
        try {
            var p = json_parse(a.j), names = variable_struct_get_names(p), q = "";
            array_sort(names, true);
            for (var i = 0; i < array_length(names); i++) {
                q += (i == 0 ? "?" : "&") + names[i] + "=" + string(p[$ names[i]]);
            }
            __zoko_ok(rid, m, "https://zokogames.com/play/simulated" + q);
        } catch (e) { __zoko_fail(rid, m, "invalidArgument", "params must be a flat object of strings"); }
    }, { j: params_json });

#define zoko_game_get_settings
    var c = __zoko_cfg();
    return json_stringify({ disableChat: c.disable_chat || c.kids_mode, kidsMode: c.kids_mode, muteAudio: c.mute_audio });

#define zoko_game_is_kids_mode
/// 1 in kids mode (SDK 1.5.0), otherwise 0.
    return __zoko_cfg().kids_mode ? 1 : 0;

#define zoko_game_is_instant_multiplayer
    return 0;

#define zoko_game_get_game_id
    return "simulated-game";

#define zoko_game_is_offline
    return __zoko_cfg().offline ? 1 : 0;

#define zoko_game_get_invite_params
    return json_stringify(__zoko_sim().invite_params);

#define zoko_game_get_invite_param
    var key = argument_count > 0 ? argument[0] : undefined;
    var p = __zoko_sim().invite_params;
    return variable_struct_exists(p, key) ? string(p[$ key]) : "";

#define __zoko_chat_report_problem
// ---------------------------------------------------------------- chat reports, screenshots, localStorage mirror (SDK 1.4.0)
/// The limits the JS SDK enforces on game.reportChat; returns the problem text, or "" when the report is fine.
    var r = argument_count > 0 ? argument[0] : undefined;
    if (!is_struct(r)) return "report must be an object";
    var n = variable_struct_exists(r, "reportedName") ? string(r[$ "reportedName"]) : "";
    if (string_length(n) < 1 || string_length(n) > 40) return "reportedName must be 1 to 40 characters";
    var t = variable_struct_exists(r, "message") ? string(r[$ "message"]) : "";
    if (string_length(t) < 1 || string_length(t) > 500) return "message must be 1 to 500 characters";
    var why = variable_struct_exists(r, "reason") ? string(r[$ "reason"]) : "";
    if (why != "abuse" && why != "spam" && why != "cheating" && why != "other") return "reason must be one of abuse, spam, cheating, other";
    if (variable_struct_exists(r, "roomId")) {
        var room = string(r[$ "roomId"]);
        if (string_length(room) < 1 || string_length(room) > 64) return "roomId must be 1 to 64 characters";
    }
    return "";

#define zoko_game_report_chat
    var report_json = argument_count > 0 ? argument[0] : undefined;
    return __zoko_async("game.reportChat", function(rid, m, a) {
        if (!__zoko_guard(rid, m)) return;
        var report = undefined;
        try { report = json_parse(a.j); } catch (e) { report = undefined; }
        var problem = __zoko_chat_report_problem(report);
        if (problem != "") __zoko_fail(rid, m, "invalidArgument", problem);
        else { __zoko_log("game.reportChat " + a.j); __zoko_ok(rid, m); }
    }, { j: report_json });

#define zoko_game_set_screenshot_provider
/// There is no portal to ask outside the browser: the screenshot calls are accepted and do nothing.
    var enabled = argument_count > 0 ? argument[0] : true;
    __zoko_log("zoko_game_set_screenshot_provider " + string(enabled));
    return (__zoko_sim().initialized && !__zoko_cfg().disabled) ? 1 : 0;

#define zoko_game_answer_screenshot
    var data_url = argument_count > 0 ? argument[0] : undefined;
    return 1;

#define zoko_game_screenshot_tick
    return 0;

#define __zoko_room_self
// ---------------------------------------------------------------- room data channel (SDK 1.3.0)
// One simulated room with one member ("sim-player", the host). Messages and state changes loop back to the same
// instance as the room_message / room_state social events (a real portal never echoes your own messages).
    return "sim-player";

#define __zoko_is_json_null
    var v = argument_count > 0 ? argument[0] : undefined;
    return is_undefined(v) || (is_ptr(v) && v == pointer_null);

#define __zoko_room_key_ok
    var k = argument_count > 0 ? argument[0] : undefined;
    var n = string_length(k);
    if (n < 1 || n > 40) return false;
    for (var i = 1; i <= n; i++) {
        if (string_pos(string_char_at(k, i), "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789_.:-") == 0) return false;
    }
    return true;

#define __zoko_room_send_now
    var rid = argument_count > 0 ? argument[0] : undefined;
    var m = argument_count > 1 ? argument[1] : undefined;
    var data_json = argument_count > 2 ? argument[2] : undefined;
    var member = argument_count > 3 ? argument[3] : undefined;
    var data;
    try { data = json_parse(data_json); }
    catch (e) { __zoko_fail(rid, m, "invalidArgument", "data must be valid JSON"); return; }
    var size = string_byte_length(json_stringify(data));
    if (size > 8192) { __zoko_fail(rid, m, "payloadTooLarge", "data is " + string(size) + " bytes; the limit is 8192"); return; }
    if (member != "" && member != __zoko_room_self()) { __zoko_fail(rid, m, "unknownMember", "No member " + member + " in the simulated room"); return; }
    __zoko_ok(rid, m);
    var s = __zoko_sim();
    s.room_seq += 1;
    __zoko_send({
        event: "room_message", request_id: 0, ok: 1,
        result: json_stringify({ data: data, direct: (member != ""), from: __zoko_room_self(), seq: s.room_seq, ts: floor((date_current_datetime() - 25569) * 86400000) })
    });

#define zoko_room_send
    var data_json = argument_count > 0 ? argument[0] : undefined;
    return __zoko_async("room.send", function(rid, m, a) {
        if (!__zoko_guard(rid, m)) return;
        __zoko_room_send_now(rid, m, a.j, "");
    }, { j: data_json });

#define zoko_room_send_to
    var member_id = argument_count > 0 ? argument[0] : undefined;
    var data_json = argument_count > 1 ? argument[1] : undefined;
    return __zoko_async("room.send", function(rid, m, a) {
        if (!__zoko_guard(rid, m)) return;
        __zoko_room_send_now(rid, m, a.j, a.member);
    }, { j: data_json, member: string(member_id) });

#define zoko_room_set_state
    var patch_json = argument_count > 0 ? argument[0] : undefined;
    return __zoko_async("room.setState", function(rid, m, a) {
        if (!__zoko_guard(rid, m)) return;
        var patch;
        try { patch = json_parse(a.j); }
        catch (e) { __zoko_fail(rid, m, "invalidArgument", "patch must be valid JSON"); return; }
        if (!is_struct(patch) || variable_struct_names_count(patch) == 0) { __zoko_fail(rid, m, "invalidArgument", "patch needs at least one key"); return; }
        var keys = variable_struct_get_names(patch);
        for (var i = 0; i < array_length(keys); i++) {
            if (!__zoko_room_key_ok(keys[i])) { __zoko_fail(rid, m, "invalidArgument", "keys are 1-40 characters of A-Z a-z 0-9 _ . : -"); return; }
        }
        if (string_byte_length(json_stringify(patch)) > 8192) { __zoko_fail(rid, m, "payloadTooLarge", "patch is larger than 8192 bytes"); return; }
        var s = __zoko_sim();
        var next = variable_clone(s.room_state);
        for (var j = 0; j < array_length(keys); j++) {
            var v = patch[$ keys[j]];
            if (__zoko_is_json_null(v)) variable_struct_remove(next, keys[j]);
            else next[$ keys[j]] = v;
        }
        if (string_byte_length(json_stringify(next)) > 65536) { __zoko_fail(rid, m, "stateTooLarge", "The shared state would exceed 65536 bytes"); return; }
        s.room_state = next;
        s.room_rev += 1;
        __zoko_ok(rid, m);
        __zoko_send({
            event: "room_state", request_id: 0, ok: 1,
            result: json_stringify({ state: next, change: { by: __zoko_room_self(), keys: keys, rev: s.room_rev } })
        });
    }, { j: patch_json });

#define zoko_room_get_state
    if (!__zoko_sim().initialized || __zoko_cfg().disabled) return "{}";
    return json_stringify(__zoko_sim().room_state);

#define zoko_room_get_members
    if (!__zoko_sim().initialized || __zoko_cfg().disabled) return "[]";
    return json_stringify([{ id: __zoko_room_self(), username: __zoko_cfg().username, profilePictureUrl: "" }]);

#define zoko_room_is_host
    return (__zoko_sim().initialized && !__zoko_cfg().disabled) ? 1 : 0;

#define zoko_room_self_id
    return (__zoko_sim().initialized && !__zoko_cfg().disabled) ? __zoko_room_self() : "";

#define zoko_user_is_account_available
// ---------------------------------------------------------------- user
    return __zoko_cfg().account_available ? 1 : 0;

#define zoko_user_get_system_info
    return json_stringify({
        countryCode: "US", locale: "en-US", device: { type: "desktop" }, os: { name: "simulator", version: "" },
        browser: { name: "GameMaker", version: GM_runtime_version }, applicationType: "web"
    });

#define zoko_user_get_user
    return __zoko_async("user.getUser", function(rid, m, a) {
        if (__zoko_guard(rid, m)) __zoko_ok(rid, m, __zoko_sim().logged_in ? __zoko_user() : undefined);
    });

#define zoko_user_list_friends
    var page = argument_count > 0 ? argument[0] : undefined;
    var size = argument_count > 1 ? argument[1] : undefined;
    return __zoko_async("user.listFriends", function(rid, m, a) {
        if (!__zoko_guard(rid, m)) return;
        var total = __zoko_cfg().friend_count;
        if (a.page < 1) { __zoko_fail(rid, m, "invalidArgument", "page must be an integer >= 1"); return; }
        if (a.size < 1 || a.size > 50) { __zoko_fail(rid, m, "invalidArgument", "size must be an integer between 1 and 50"); return; }
        var friends = [], start = (a.page - 1) * a.size;
        for (var i = start; i < min(start + a.size, total); i++) {
            array_push(friends, { id: "sim-friend-" + string(i + 1), username: "Friend " + string(i + 1), profilePictureUrl: "" });
        }
        __zoko_ok(rid, m, { friends: friends, page: a.page, size: a.size, hasMore: start + a.size < total, total: total });
    }, { page: page, size: size });

#define zoko_user_get_user_token
    var signing_key_type = argument_count > 0 ? argument[0] : undefined;
    return __zoko_async("user.getUserToken", function(rid, m, a) {
        if (!__zoko_guard(rid, m)) return;
        if (!__zoko_sim().logged_in) __zoko_fail(rid, m, "userNotAuthenticated", "No user is signed in");
        else __zoko_ok(rid, m, "simulated." + base64_encode(__zoko_cfg().user_id) + ".unsigned");
    });

#define zoko_user_get_xsolla_user_token
    // Deprecated: use zoko_store_get_purchase_token.
    return zoko_store_get_purchase_token();

#define zoko_store_get_purchase_token
    return __zoko_async("store.getPurchaseToken", function(rid, m, a) {
        if (!__zoko_guard(rid, m)) return;
        if (!__zoko_sim().logged_in) __zoko_fail(rid, m, "userNotAuthenticated", "No user is signed in");
        else __zoko_ok(rid, m, "simulated-purchase." + base64_encode(__zoko_cfg().user_id));
    });

#define zoko_user_show_auth_prompt
    return __zoko_async("user.showAuthPrompt", function(rid, m, a) {
        if (!__zoko_guard(rid, m)) return;
        var s = __zoko_sim();
        if (s.auth_open) { __zoko_fail(rid, m, "showAuthPromptInProgress", "The auth prompt is already open"); return; }
        if (s.logged_in) { __zoko_fail(rid, m, "userAlreadySignedIn", "A user is already signed in"); return; }
        s.auth_open = true;
        __zoko_after(0.4, function() {
            var st = __zoko_sim();
            st.auth_open = false;
            st.logged_in = true;
            __zoko_send({ event: "auth_changed", request_id: 0, ok: 1, result: json_stringify(__zoko_user()) });
            __zoko_ok(rid, m, __zoko_user());
        }, { rid: rid, m: m });
    });

#define zoko_user_show_account_link_prompt
    return __zoko_async("user.showAccountLinkPrompt", function(rid, m, a) {
        if (__zoko_guard(rid, m)) __zoko_ok(rid, m, { response: __zoko_sim().logged_in ? "yes" : "no" });
    });

#define zoko_user_submit_score
    var encrypted_score = argument_count > 0 ? argument[0] : undefined;
    var score = argument_count > 1 ? argument[1] : undefined;
    return __zoko_async("user.submitScore", function(rid, m, a) {
        if (!__zoko_guard(rid, m)) return;
        if (!is_string(a.e) || !is_numeric(a.s)) __zoko_fail(rid, m, "invalidArgument", "submitScore needs { encryptedScore: string, score: number }");
        else __zoko_ok(rid, m);
    }, { e: encrypted_score, s: score });

#define zoko_user_encrypt_score
    var score = argument_count > 0 ? argument[0] : undefined;
    var key = argument_count > 1 ? argument[1] : undefined;
    var earned_at = argument_count > 2 ? argument[2] : 0;
    return __zoko_async("user.encryptScore", function(rid, m, a) {
        if (!__zoko_guard(rid, m)) return;
        if (!__zoko_sim().logged_in) __zoko_fail(rid, m, "userNotAuthenticated", "No user is signed in");
        else if (!is_numeric(a.s) || !is_string(a.k) || a.k == "") __zoko_fail(rid, m, "invalidArgument", "encryptScore needs { score: number, key: non-empty string }");
        else {
            var at = (is_numeric(a.t) && a.t > 0) ? a.t : floor((date_current_datetime() - 25569) * 86400000);
            __zoko_ok(rid, m, "simulated-score." + base64_encode(string(a.s) + "|" + string(at)));
        }
    }, { s: score, k: key, t: earned_at });

#define __zoko_data_ready
// ---------------------------------------------------------------- data (synchronous, in memory)
    var s = __zoko_sim();
    if (!s.initialized) {
        s.last_error = json_stringify({ code: "sdkNotInitialized", message: "Call zoko_init first" });
        return false;
    }
    s.last_error = "";
    return true;

#define zoko_data_get_item
    var key = argument_count > 0 ? argument[0] : undefined;
    if (!__zoko_data_ready()) return "";
    var d = __zoko_sim().data;
    return variable_struct_exists(d, key) ? d[$ key] : "";

#define zoko_data_has_key
    var key = argument_count > 0 ? argument[0] : undefined;
    return (__zoko_data_ready() && variable_struct_exists(__zoko_sim().data, key)) ? 1 : 0;

#define zoko_data_set_item
    var key = argument_count > 0 ? argument[0] : undefined;
    var value = argument_count > 1 ? argument[1] : undefined;
    if (!__zoko_data_ready()) return 0;
    var s = __zoko_sim();
    var next = variable_clone(s.data);
    next[$ key] = string(value);
    if (string_byte_length(json_stringify(next)) > 1048576) {
        s.last_error = json_stringify({ code: "dataLimitExceeded", message: "Saved data would exceed 1048576 bytes" });
        return 0;
    }
    s.data = next;
    return 1;

#define zoko_data_remove_item
    var key = argument_count > 0 ? argument[0] : undefined;
    if (!__zoko_data_ready()) return 0;
    variable_struct_remove(__zoko_sim().data, key);
    return 1;

#define zoko_data_clear
    if (!__zoko_data_ready()) return 0;
    __zoko_sim().data = {};
    return 1;

#define zoko_data_mirror_local_storage
/// No browser localStorage outside HTML5: accepted (after checking the JSON) and ignored.
    var options_json = argument_count > 0 ? argument[0] : undefined;
    if (!__zoko_data_ready()) return 0;
    if (options_json != "") {
        try { json_parse(options_json); }
        catch (e) { __zoko_sim().last_error = json_stringify({ code: "invalidArgument", message: "Argument is not valid JSON" }); return 0; }
    }
    __zoko_log("zoko_data_mirror_local_storage ignored (no localStorage on this target)");
    return 1;

#define zoko_data_stop_mirror_local_storage
    return __zoko_data_ready() ? 1 : 0;

#define zoko_data_mirror_indexeddb
/// No IndexedDB outside HTML5: the restore has nothing to do, so the request completes at once.
    var databases_json = argument_count > 0 ? argument[0] : undefined;
    return __zoko_async("data.mirrorIndexedDB", function(rid, m, a) {
        if (!__zoko_guard(rid, m)) return;
        if (a.j != "") {
            try { json_parse(a.j); }
            catch (e) { __zoko_fail(rid, m, "invalidArgument", "Argument is not valid JSON"); return; }
        }
        __zoko_log("data.mirrorIndexedDB ignored (no IndexedDB on this target)");
        __zoko_ok(rid, m);
    }, { j: databases_json });

#define zoko_data_stop_mirror_indexeddb
    return __zoko_data_ready() ? 1 : 0;

#define zoko_data_get_last_error
    return __zoko_sim().last_error;

#define __zoko_catalog
// ---------------------------------------------------------------- store (simulated catalogue, in memory)
    return [
        { sku: "sim_coins_100", name: "100 Coins", description: "A small pile of coins", imageUrl: "", price: { amount: 0.99, currency: "USD" }, consumable: true },
        { sku: "sim_coins_500", name: "500 Coins", description: "A big pile of coins", imageUrl: "", price: { amount: 1.99, currency: "USD" }, consumable: true },
        { sku: "sim_no_ads", name: "Remove Ads", description: "One-time purchase", imageUrl: "", price: { amount: 2.99, currency: "USD" }, consumable: false }
    ];

#define __zoko_store_guard
    var rid = argument_count > 0 ? argument[0] : undefined;
    var m = argument_count > 1 ? argument[1] : undefined;
    var a = argument_count > 2 ? argument[2] : undefined;
    if (!__zoko_guard(rid, m)) return false;
    if (!__zoko_cfg().store_available) { __zoko_fail(rid, m, "other", "The store is not available"); return false; }
    // A left-out argument takes the SDK default; any value given is checked the way the SDK checks it (no rounding, no clamping).
    if (!variable_struct_exists(a, "lim") || is_undefined(a.lim)) a.lim = 50;
    if (!variable_struct_exists(a, "off") || is_undefined(a.off)) a.off = 0;
    if (!is_numeric(a.lim) || frac(a.lim) != 0 || a.lim < 1 || a.lim > 50) {
        __zoko_fail(rid, m, "invalidArgument", "limit must be an integer between 1 and 50"); return false;
    }
    if (!is_numeric(a.off) || frac(a.off) != 0 || a.off < 0) {
        __zoko_fail(rid, m, "invalidArgument", "offset must be an integer >= 0"); return false;
    }
    return true;

#define zoko_store_is_available
    return __zoko_cfg().store_available ? 1 : 0;

#define zoko_store_set_sandbox
    var sandbox = argument_count > 0 ? argument[0] : undefined;
    return __zoko_cfg().store_available ? 1 : 0;

#define zoko_store_get_catalog_items
    var limit = argument_count > 0 ? argument[0] : undefined;
    var offset = argument_count > 1 ? argument[1] : undefined;
    return __zoko_async("store.getCatalogItems", function(rid, m, a) {
        if (!__zoko_store_guard(rid, m, a)) return;
        var all = __zoko_catalog(), out = [];
        for (var i = a.off; i < min(a.off + a.lim, array_length(all)); i++) array_push(out, all[i]);
        __zoko_ok(rid, m, out);
    }, { lim: limit, off: offset });

#define zoko_store_get_player_inventory
    var limit = argument_count > 0 ? argument[0] : undefined;
    var offset = argument_count > 1 ? argument[1] : undefined;
    return __zoko_async("store.getPlayerInventory", function(rid, m, a) {
        if (!__zoko_store_guard(rid, m, a)) return;
        var all = __zoko_catalog(), inv = __zoko_sim().inventory, owned = [];
        for (var i = 0; i < array_length(all); i++) {
            var c = all[i];
            if (variable_struct_exists(inv, c.sku)) array_push(owned, { sku: c.sku, name: c.name, description: c.description, imageUrl: "", quantity: inv[$ c.sku] });
        }
        var out = [];
        for (var j = a.off; j < min(a.off + a.lim, array_length(owned)); j++) array_push(out, owned[j]);
        __zoko_ok(rid, m, out);
    }, { lim: limit, off: offset });

#define zoko_store_buy_item
    var item_id = argument_count > 0 ? argument[0] : undefined;
    return __zoko_async("store.buyItem", function(rid, m, a) {
        if (!__zoko_store_guard(rid, m, a)) return;
        if (a.id == "") { __zoko_fail(rid, m, "invalidArgument", "itemId must be a non-empty string"); return; }
        var all = __zoko_catalog();
        for (var i = 0; i < array_length(all); i++) {
            if (all[i].sku == a.id) {
                var inv = __zoko_sim().inventory;
                inv[$ a.id] = (variable_struct_exists(inv, a.id) ? inv[$ a.id] : 0) + 1;
                __zoko_log("simulated purchase of " + a.id);
                __zoko_ok(rid, m, { itemId: a.id });
                return;
            }
        }
        __zoko_fail(rid, m, "purchaseInitFailed", "No catalogue item " + a.id);
    }, { id: string(item_id) });

#define zoko_store_consume_item
    var sku = argument_count > 0 ? argument[0] : undefined;
    var quantity = argument_count > 1 ? argument[1] : undefined;
    return __zoko_async("store.consumeItem", function(rid, m, a) {
        if (!__zoko_store_guard(rid, m, a)) return;
        var inv = __zoko_sim().inventory;
        if (a.sku == "") { __zoko_fail(rid, m, "invalidArgument", "sku must be a non-empty string"); return; }
        if (!is_numeric(a.q) || a.q < 1) { __zoko_fail(rid, m, "invalidArgument", "quantity must be an integer >= 1"); return; }
        if (!variable_struct_exists(inv, a.sku) || inv[$ a.sku] < a.q) { __zoko_fail(rid, m, "insufficientItemQuantity", "Not enough of " + a.sku); return; }
        inv[$ a.sku] -= a.q;
        if (inv[$ a.sku] <= 0) variable_struct_remove(inv, a.sku);
        __zoko_ok(rid, m);
    }, { sku: string(sku), q: quantity });

#define zoko_achievements_list
// ---------------------------------------------------------------- achievements
    return __zoko_async("achievements.list", function(rid, m, a) {
        if (!__zoko_guard(rid, m)) return;
        var all = __zoko_sim().achievements, names = variable_struct_get_names(all), out = [];
        for (var i = 0; i < array_length(names); i++) array_push(out, all[$ names[i]]);
        __zoko_ok(rid, m, out);
    });

#define zoko_achievements_unlock
    var key = argument_count > 0 ? argument[0] : undefined;
    return __zoko_async("achievements.unlock", function(rid, m, a) {
        if (!__zoko_guard(rid, m)) return;
        var valid = string_length(a.key) >= 1 && string_length(a.key) <= 40 && string_lettersdigits(string_replace_all(string_replace_all(a.key, "_", ""), "-", "")) == string_replace_all(string_replace_all(a.key, "_", ""), "-", "") && string_lower(a.key) == a.key;
        if (!valid) { __zoko_fail(rid, m, "invalidArgument", "key must match ^[a-z0-9_-]{1,40}$"); return; }
        var s = __zoko_sim();
        if (!s.logged_in) { __zoko_ok(rid, m, { ok: false, reason: "guest" }); return; }
        if (variable_struct_exists(s.achievements, a.key)) { __zoko_ok(rid, m, { ok: true, unlocked: false, achievement: s.achievements[$ a.key] }); return; }
        var ach = { key: a.key, name: a.key, description: "", iconUrl: undefined, points: 0, hidden: false, unlocked: true, unlockedAt: date_datetime_string(date_current_datetime()) };
        s.achievements[$ a.key] = ach;
        __zoko_log("simulated achievement unlocked: " + a.key);
        __zoko_send({ event: "achievement_unlocked", request_id: 0, ok: 1, result: json_stringify(ach) });
        __zoko_ok(rid, m, { ok: true, unlocked: true, achievement: ach });
    }, { key: string(key) });

#define zoko_analytics_track_order
// ---------------------------------------------------------------- analytics
    var provider = argument_count > 0 ? argument[0] : undefined;
    var order_json = argument_count > 1 ? argument[1] : undefined;
    return __zoko_async("analytics.trackOrder", function(rid, m, a) {
        if (!__zoko_guard(rid, m)) return;
        if (a.p == "") __zoko_fail(rid, m, "invalidArgument", "provider must be a non-empty string");
        else __zoko_ok(rid, m);
    }, { p: provider });

#define zoko_analytics_track
/// Fire-and-forget custom event (SDK 1.7.0): name matches ^[a-z][a-z0-9_]{0,39}$, params_json is a flat JSON object (max 10 values) or "".
    var name = argument_count > 0 ? argument[0] : undefined;
    var params_json = argument_count > 1 ? argument[1] : undefined;
    return __zoko_async("analytics.track", function(rid, m, a) {
        if (!__zoko_guard(rid, m)) return;
        var _n = string(a.n);
        var _ok = string_length(_n) >= 1 and string_length(_n) <= 40 and string_lower(_n) == _n
            and string_pos(string_char_at(_n, 1), "abcdefghijklmnopqrstuvwxyz") > 0
            and string_length(string_digits(_n)) + string_length(string_letters(_n)) + string_count("_", _n) == string_length(_n);
        if (!_ok) __zoko_fail(rid, m, "invalidArgument", "name must match ^[a-z][a-z0-9_]{0,39}$");
        else { __zoko_log("simulated analytics.track: " + _n); __zoko_ok(rid, m); }
    }, { n: name, p: params_json });

#define zoko_error_codes
// ---------------------------------------------------------------- error codes
/// Comma separated error codes of a module: ad, banner, user, data, store, room or general ("" for an unknown module).
    var module_name = argument_count > 0 ? argument[0] : undefined;
    var _t = {
        ad: "adsDisabled,unfilled,adblock,adCooldown,other",
        banner: "bannersDisabled,unfilled,missingId,notVisible,noAvailableSizes,notCreated,videoAdPlaying,invalidSize,bannerCooldown,maxRefreshReached,other",
        user: "userNotAuthenticated,userAlreadySignedIn,userCancelled,showAuthPromptInProgress,showAccountLinkPromptInProgress,rateLimited,requestInProgress,unexpectedError",
        data: "dataLimitExceeded,dataModuleDisabled,other",
        store: "catalogFetchFailed,inventoryFetchFailed,purchaseInitFailed,purchaseInProgress,purchaseCancelled,consumeItemFailed,itemNotConsumable,itemNotInInventory,insufficientItemQuantity,userNotAuthenticated,invalidArgument,requestInProgress,unexpectedError,other",
        room: "notInRoom,notHost,payloadTooLarge,stateTooLarge,unknownMember,rateLimited,roomUnavailable,invalidArgument",
        general: "sdkNotInitialized,sdkNotLoaded,sdkDisabled,invalidArgument,timeout"
    };
    var _k = string(module_name);
    return variable_struct_exists(_t, _k) ? _t[$ _k] : "";
