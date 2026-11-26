/*
 * ZokoGames SDK for GameMaker (HTML5 target). Plugin version 1.8.1 (zoko_version() returns the JS SDK release it targets).
 *
 * Add this file to a GameMaker extension, set the SDK script as an extra file/include (see README) and
 * register the functions listed in README.md. Asynchronous functions return a request id (real) and
 * deliver their result through the Async - Social event:
 *
 *   async_load[? "type"]          always "zoko"
 *   async_load[? "event"]         response | ad_started | ad_finished | ad_error | settings_changed | auth_changed | join_room | achievement_unlocked | screenshot_requested | mirror_error (and the room_* events)
 *   async_load[? "request_id"]    the id the function returned (0 for settings_changed / auth_changed / join_room)
 *   async_load[? "ok"]            1 or 0 (response events)
 *   async_load[? "result"]        JSON string of the result (response / settings_changed / auth_changed / join_room)
 *   async_load[? "error_code"]    error code (ok == 0 and ad_error)
 *   async_load[? "error_message"] error message
 */

// <zoko-core>
/*
 * ZokoGames engine bridge core (ES5, no dependencies).
 *
 * Single source of truth. tools/sync-core.mjs copies this function between the
 * `zoko-core` markers of every bridge file (Unity jslib, Godot shell, GameMaker,
 * Defold). Do not edit the copies by hand.
 *
 * Wire protocol shared by those engines:
 *   call(method, args, onEvent) -> Promise<result>     (async methods)
 *   callSync(method, args)      -> { ok, result } | { ok:false, error }
 *   setGlobalHandler(fn(name, data))   names: settingsChange, offlineChange, auth, joinRoom, achievementUnlocked,
 *   roomMessage, roomState, roomMembers, roomHost, roomError (SDK 1.3.0 game.room), roomLeft (SDK 1.7.0), screenshotRequest, mirrorError (SDK 1.4.0)
 * SDK 1.4.0 calls: game.reportChat {report}; game.setScreenshotProvider {enabled} + the global event screenshotRequest, which the
 * engine answers with game.answerScreenshot {dataUrl} (a data:image/... URL, or null when it cannot capture; the SDK waits 3 s);
 * data.mirrorLocalStorage {keys?, prefix?, pattern?} (+ data.stopMirrorLocalStorage), failures arrive as the global event mirrorError.
 * SDK 1.7.0: data.mirrorIndexedDB {databases?} resolves after the restore (+ data.stopMirrorIndexedDB); init snapshot carries gameId.
 * Errors are always plain { code, message, containerId? } objects.
 * Banner rectangles arrive as normalised { nx, ny, nw, nh } (0..1, top-left origin,
 * relative to the game canvas) and are mapped to a fixed-position container <div>.
 * Calls that show portal UI over the game (ad.requestAd, user.showAuthPrompt, user.showAccountLinkPrompt, store.buyItem) give
 * keyboard focus back to the game frame and its canvas when they settle, so key presses reach the engine again.
 */
function zokoCreateCore(root, getCanvas) {
  var globalHandler = function () {};
  var hooked = false;
  var noop = function () {};

  function sdk() {
    var z = root.ZokoGames;
    return z && z.SDK ? z.SDK : null;
  }
  function need() {
    var s = sdk();
    if (!s) throw { code: 'sdkNotLoaded', message: 'The ZokoGames SDK script is not loaded' };
    return s;
  }
  function plainError(e) {
    if (e && typeof e.code === 'string') {
      var o = { code: e.code, message: String(e.message || e.code) };
      if (typeof e.containerId === 'string') o.containerId = e.containerId;
      return o;
    }
    return { code: 'other', message: e && e.message ? String(e.message) : String(e) };
  }
  /** Portal overlays (ads, prompts, checkout) take keyboard focus; hand it back to this frame and the game canvas. */
  function regainFocus() {
    try {
      if (typeof root.focus === 'function') root.focus();
      var c = getCanvas && getCanvas();
      if (c && typeof c.focus === 'function') {
        if (!c.hasAttribute || !c.hasAttribute('tabindex')) c.setAttribute('tabindex', '-1');
        c.focus({ preventScroll: true });
      }
    } catch (e) { /* focus is best effort */ }
  }
  function refocus(p) {
    return p.then(function (v) { regainFocus(); return v; }, function (e) { regainFocus(); throw e; });
  }
  function bad(message) {
    return { code: 'invalidArgument', message: message };
  }
  function snapshot(s) {
    var out = {
      environment: s.environment,
      isQaTool: !!s.isQaTool,
      settings: { disableChat: false, kidsMode: false, muteAudio: false },
      systemInfo: null,
      isUserAccountAvailable: false,
      isInstantMultiplayer: false,
      isOffline: false,
      inviteParams: null,
      storeAvailable: false,
      gameId: '',
      sdkVersion: s.version || (root.ZokoGames && root.ZokoGames.SDK_VERSION) || ''
    };
    if (s.environment === 'disabled') return out;
    out.settings = s.game.settings;
    out.systemInfo = s.user.systemInfo;
    out.isUserAccountAvailable = s.user.isUserAccountAvailable;
    out.isInstantMultiplayer = s.game.isInstantMultiplayer;
    out.isOffline = !!s.game.isOffline;
    out.inviteParams = s.game.inviteParams;
    out.storeAvailable = !!(s.store && s.store.isAvailable);
    // JS SDK 1.6.2+: the read-only game id the portal sends at init ('' on older SDKs and portals).
    try { out.gameId = typeof s.game.gameId === 'string' ? s.game.gameId : ''; } catch (e) { out.gameId = ''; }
    return out;
  }
  /** getPurchaseToken is the primary name; older SDK builds only have the deprecated getXsollaUserToken. */
  function purchaseToken(s) {
    if (s.store && typeof s.store.getPurchaseToken === 'function') return s.store.getPurchaseToken();
    return s.user.getXsollaUserToken();
  }
  function hook(s) {
    if (hooked || s.environment === 'disabled') return;
    hooked = true;
    s.game.addSettingsChangeListener(function (v) { globalHandler('settingsChange', v); });
    // SDK 1.2.0+; older builds have no offline members and the flag stays false.
    if (typeof s.game.addOfflineListener === 'function') s.game.addOfflineListener(function (v) { globalHandler('offlineChange', !!v); });
    s.game.addJoinRoomListener(function (v) { globalHandler('joinRoom', v); });
    s.user.addAuthListener(function (v) { globalHandler('auth', v); });
    // Achievements module (SDK builds that have it); the event carries the achievement object.
    if (s.achievements && typeof s.achievements.onUnlock === 'function') s.achievements.onUnlock(function (v) { globalHandler('achievementUnlocked', v); });
    // Room data channel (SDK 1.3.0+). Events: roomMessage {data,direct,from,seq,ts}, roomState {state,change:{by?,keys,rev}},
    // roomMembers [member], roomHost {hostId,isHost}, roomError {code,message}.
    var r = s.game.room;
    if (r && typeof r.onMessage === 'function') {
      r.onMessage(function (m) { globalHandler('roomMessage', m); });
      r.onState(function (st, change) { globalHandler('roomState', { state: st, change: change }); });
      r.onMembers(function (m) { globalHandler('roomMembers', m); });
      r.onHostChange(function (hostId, isHost) { globalHandler('roomHost', { hostId: hostId, isHost: !!isHost }); });
      r.onError(function (e) { globalHandler('roomError', plainError(e)); });
      // SDK 1.7.0+: the portal ended our membership without the game asking. roomLeft {reason, roomId?}.
      if (typeof r.addLeftListener === 'function') r.addLeftListener(function (e) { globalHandler('roomLeft', { reason: e && e.reason, roomId: e && e.roomId }); });
    }
  }

  /* ---- banner containers ---- */
  function place(id, rect) {
    if (typeof id !== 'string' || id === '') throw { code: 'missingId', message: 'A container id is required' };
    if (!rect || typeof rect.nx !== 'number') throw bad('A banner rectangle is required');
    var doc = root.document;
    var el = doc.getElementById(id);
    if (!el) {
      el = doc.createElement('div');
      el.id = id;
      el.setAttribute('data-zoko-banner', '1');
      el.style.cssText = 'position:fixed;margin:0;padding:0;background:transparent;pointer-events:none;z-index:2147483000;';
      doc.body.appendChild(el);
    }
    var c = getCanvas && getCanvas();
    var b = c ? c.getBoundingClientRect() : { left: 0, top: 0, width: root.innerWidth, height: root.innerHeight };
    el.style.left = b.left + rect.nx * b.width + 'px';
    el.style.top = b.top + rect.ny * b.height + 'px';
    el.style.width = rect.nw * b.width + 'px';
    el.style.height = rect.nh * b.height + 'px';
    return el;
  }
  function removeContainer(id) {
    var el = root.document.getElementById(id);
    if (el && el.getAttribute('data-zoko-banner')) el.parentNode.removeChild(el);
  }
  function hasElement(id) {
    return typeof id === 'string' && id !== '' && !!root.document.getElementById(id);
  }
  /** A container this call created is removed again when the banner request fails, so no empty overlay stays behind. */
  function dropOnFailure(id, fresh) {
    return function (e) {
      if (fresh) removeContainer(id);
      throw e;
    };
  }
  function removeAllContainers() {
    var list = root.document.querySelectorAll('[data-zoko-banner]');
    for (var i = 0; i < list.length; i++) list[i].parentNode.removeChild(list[i]);
  }

  /* ---- SDK 1.4.0: screenshot provider and localStorage mirror ---- */
  var shotStop = null;
  var shotPending = null;
  var mirrorStop = null;
  function settleShot(v) {
    var p = shotPending;
    shotPending = null;
    if (p) p(v);
  }
  function setScreenshotProvider(s, enabled) {
    if (shotStop) { shotStop(); shotStop = null; settleShot(null); }
    if (!enabled) return;
    shotStop = s.game.onScreenshotRequest(function () {
      settleShot(null);
      return new Promise(function (resolve) {
        shotPending = resolve;
        globalHandler('screenshotRequest', null);
      });
    });
  }
  function stopMirror() {
    if (mirrorStop) { mirrorStop(); mirrorStop = null; }
  }
  var idbStop = null;
  function stopIdbMirror() {
    if (idbStop) { idbStop(); idbStop = null; }
    // The Unity template and the Godot shells start the mirror themselves and keep its stop function here.
    if (typeof window.zokoStopMirrorIndexedDB === 'function') {
      window.zokoStopMirrorIndexedDB();
      window.zokoStopMirrorIndexedDB = null;
    }
  }

  function simple(mod, fn) {
    return function (a, ev, s) { return s[mod][fn](); };
  }

  function since180(mod, name) {
    if (typeof mod[name] !== 'function') throw { code: 'other', message: name + ' needs ZokoGames SDK 1.8.0 or newer' };
    return function () { return mod[name].apply(mod, arguments); };
  }
  function storeOf(s) {
    if (!s.store) throw { code: 'other', message: 'This SDK build has no store module' };
    return s.store;
  }
  function achOf(s) {
    if (!s.achievements) throw { code: 'other', message: 'This SDK build has no achievements module' };
    return s.achievements;
  }
  function roomOf(s) {
    if (!s.game.room) throw { code: 'other', message: 'This SDK build has no game.room module (needs SDK 1.3.0)' };
    return s.game.room;
  }
  function dataKey(a) {
    if (typeof a.key !== 'string') throw bad('A text key is required');
    return a.key;
  }
  /** True when an engine left the argument out (Lua nil, GML undefined, JSON null). */
  function absent(v) {
    return v === undefined || v === null;
  }
  function isArray(v) {
    return Object.prototype.toString.call(v) === '[object Array]';
  }
  function emptyTable(v) {
    if (!v || typeof v !== 'object') return false;
    for (var k in v) if (Object.prototype.hasOwnProperty.call(v, k)) return false;
    return true;
  }
  /**
   * Store page options. A value the engine sends is passed on unchanged, so the SDK rejects a limit of 0 or below, above 50,
   * a fraction or a negative offset with invalidArgument (until 1.6.2 such a value was dropped and the default page came back).
   */
  function pageOf(a) {
    var p = {};
    if (!absent(a.limit)) p.limit = a.limit;
    if (!absent(a.offset)) p.offset = a.offset;
    return p;
  }

  /* ---- async methods ---- */
  var T = {
    'init': function (a, ev) {
      var s = need();
      return s.init().then(function () { hook(s); return snapshot(s); });
    },
    'ad.requestAd': function (a, ev, s) {
      return refocus(s.ad.requestAd(a.type, {
        adStarted: function () { ev('adStarted', null); },
        adFinished: function () { regainFocus(); ev('adFinished', null); },
        adError: function (e) { regainFocus(); ev('adError', plainError(e)); }
      })).then(noop);
    },
    'ad.hasAdblock': simple('ad', 'hasAdblock'),
    'banner.requestBanner': function (a, ev, s) {
      var fresh = !hasElement(a.id);
      place(a.id, a.rect);
      return s.banner.requestBanner({ id: a.id, width: a.width, height: a.height }).then(noop, dropOnFailure(a.id, fresh));
    },
    'banner.requestResponsiveBanner': function (a, ev, s) {
      var fresh = !hasElement(a.id);
      place(a.id, a.rect);
      return s.banner.requestResponsiveBanner(a.id).then(noop, dropOnFailure(a.id, fresh));
    },
    'banner.clearBanner': function (a, ev, s) {
      return s.banner.clearBanner(a.id).then(function () { removeContainer(a.id); });
    },
    'banner.clearAllBanners': function (a, ev, s) {
      return s.banner.clearAllBanners().then(removeAllContainers);
    },
    // SDK 1.8.0: hide / show every banner without clearing it (the containers stay where they are).
    'banner.hideAllBanners': function (a, ev, s) { return since180(s.banner, 'hideAllBanners')(); },
    'banner.showAllBanners': function (a, ev, s) { return since180(s.banner, 'showAllBanners')(); },
    'game.gameplayStart': simple('game', 'gameplayStart'),
    'game.gameplayStop': simple('game', 'gameplayStop'),
    'game.loadingStart': simple('game', 'loadingStart'),
    'game.loadingStop': simple('game', 'loadingStop'),
    'game.loadingProgress': function (a, ev, s) { return s.game.loadingProgress(a.percentage); },
    'game.happytime': simple('game', 'happytime'),
    'game.leftRoom': simple('game', 'leftRoom'),
    'game.reportGameCompletedPercentage': function (a, ev, s) { return s.game.reportGameCompletedPercentage(a.percentage); },
    'game.setGameContext': function (a, ev, s) { return s.game.setGameContext(a.context); },
    'game.clearGameContext': simple('game', 'clearGameContext'),
    'game.showInviteButton': function (a, ev, s) { return s.game.showInviteButton(a.params); },
    'game.hideInviteButton': simple('game', 'hideInviteButton'),
    'game.reportChat': function (a, ev, s) { return s.game.reportChat(a.report).then(noop); },
    'game.updateRoom': function (a, ev, s) { return s.game.updateRoom(a.update); },
    'game.inviteLink': function (a, ev, s) { return s.game.inviteLink(a.params); },
    'user.getUser': simple('user', 'getUser'),
    'user.listFriends': function (a, ev, s) { return s.user.listFriends({ page: a.page, size: a.size }); },
    'user.getUserToken': function (a, ev, s) {
      // '' is the engines' "default key" value; anything else goes to the SDK, which rejects an unknown type.
      return s.user.getUserToken(absent(a.signingKeyType) || a.signingKeyType === '' ? undefined : { signingKeyType: a.signingKeyType });
    },
    'store.getPurchaseToken': function (a, ev, s) { return purchaseToken(s); },
    'user.getXsollaUserToken': function (a, ev, s) { return purchaseToken(s); },
    'user.showAuthPrompt': function (a, ev, s) { return refocus(s.user.showAuthPrompt()); },
    'user.showAccountLinkPrompt': function (a, ev, s) { return refocus(s.user.showAccountLinkPrompt()); },
    'user.submitScore': function (a, ev, s) {
      return s.user.submitScore({ encryptedScore: a.encryptedScore, score: a.score });
    },
    // SDK 1.7.0: mirror IndexedDB databases into the cloud save; resolves once the restore finished (await it before the game
    // reads its saves). Unity and Godot mount their file system at startup: their HTML shells call the SDK before the engine starts.
    'data.mirrorIndexedDB': function (a, ev, s) {
      if (typeof s.data.mirrorIndexedDB !== 'function') throw { code: 'other', message: 'data.mirrorIndexedDB needs ZokoGames SDK 1.7.0 or newer' };
      stopIdbMirror();
      var o = { onError: function (e) { globalHandler('mirrorError', plainError(e)); } };
      if (a.databases && a.databases.length) o.databases = a.databases;
      return s.data.mirrorIndexedDB(o).then(function (stop) { idbStop = stop; return null; });
    },
    // SDK 1.8.0: seal a score with the board key; resolves the base64 payload for submitScore. earnedAt 0 / absent = a live run.
    'user.encryptScore': function (a, ev, s) {
      return since180(s.user, 'encryptScore')(a.score, a.key, absent(a.earnedAt) || a.earnedAt === 0 ? undefined : { earnedAt: a.earnedAt });
    },
    // SDK 1.7.0: fire-and-forget; resolves with nothing.
    'analytics.track': function (a, ev, s) { s.analytics.track(a.name, absent(a.params) ? undefined : a.params); return Promise.resolve(); },
    'analytics.trackOrder': function (a, ev, s) { return s.analytics.trackOrder(a.provider, a.order); },
    'store.getCatalogItems': function (a, ev, s) { return storeOf(s).getCatalogItems(pageOf(a)); },
    'store.getPlayerInventory': function (a, ev, s) { return storeOf(s).getPlayerInventory(pageOf(a)); },
    'store.buyItem': function (a, ev, s) { return refocus(storeOf(s).buyItem(a.itemId)); },
    'store.consumeItem': function (a, ev, s) { return storeOf(s).consumeItem(a.sku, a.quantity).then(noop); },
    'room.send': function (a, ev, s) {
      // No `to` (or the engines' '' default) sends to every other member; a `to` that is not a string fails like the SDK.
      if (!absent(a.to) && typeof a.to !== 'string') throw bad('to must be a member id');
      return roomOf(s).send(a.data, typeof a.to === 'string' && a.to !== '' ? { to: a.to } : undefined).then(noop);
    },
    'room.setState': function (a, ev, s) {
      // `remove` is a list of keys to delete (engines whose tables cannot hold null, such as Lua, send it next to `patch`).
      var patch = a.patch;
      var k, i;
      // An empty Lua table arrives as {} or [] whichever it stands for, so an empty one counts as "nothing" in both places.
      if (!absent(a.remove) && !emptyTable(a.remove)) {
        // A string here used to be walked character by character, deleting one-letter keys.
        if (!isArray(a.remove)) throw bad('remove must be an array of keys');
        for (i = 0; i < a.remove.length; i++) if (typeof a.remove[i] !== 'string' && typeof a.remove[i] !== 'number') throw bad('remove must be an array of keys');
      }
      if (isArray(a.remove) && a.remove.length) {
        if (!absent(a.patch) && !emptyTable(a.patch) && (typeof a.patch !== 'object' || isArray(a.patch))) throw bad('patch must be an object');
        patch = {};
        if (a.patch && typeof a.patch === 'object') for (k in a.patch) if (Object.prototype.hasOwnProperty.call(a.patch, k)) patch[k] = a.patch[k];
        for (i = 0; i < a.remove.length; i++) patch[a.remove[i]] = null;
      }
      return roomOf(s).setState(patch).then(noop);
    },
    'achievements.list': function (a, ev, s) { return achOf(s).list(); },
    'achievements.unlock': function (a, ev, s) { return achOf(s).unlock(a.key); }
  };

  /* ---- synchronous methods ---- */
  var S = {
    'game.getSettings': function (a, s) { return s.game.settings; },
    'game.isOffline': function (a, s) { return !!s.game.isOffline; },
    'game.getInviteParams': function (a, s) { return s.game.inviteParams; },
    'game.getInviteParam': function (a, s) { return s.game.getInviteParam(a.key); },
    // The SDK turns any key into text, so a missing key (malformed argument JSON) would silently address the key "undefined".
    'data.getItem': function (a, s) { return s.data.getItem(dataKey(a)); },
    'data.setItem': function (a, s) {
      if (a.value === undefined || a.value === null) throw bad('A value is required');
      s.data.setItem(dataKey(a), a.value);
      return null;
    },
    'data.removeItem': function (a, s) { s.data.removeItem(dataKey(a)); return null; },
    'data.clear': function (a, s) { s.data.clear(); return null; },
    'game.setScreenshotProvider': function (a, s) { setScreenshotProvider(s, a.enabled !== false); return null; },
    'game.answerScreenshot': function (a, s) {
      settleShot(typeof a.dataUrl === 'string' && /^data:image\//i.test(a.dataUrl) ? a.dataUrl : null);
      return null;
    },
    'data.mirrorLocalStorage': function (a, s) {
      stopMirror();
      var o = { onError: function (e) { globalHandler('mirrorError', plainError(e)); } };
      if (a.keys && a.keys.length) o.keys = a.keys;
      else if (typeof a.pattern === 'string' && a.pattern !== '') {
        try { o.keys = new RegExp(a.pattern); } catch (e) { throw bad('pattern is not a valid regular expression'); }
      }
      if (typeof a.prefix === 'string' && a.prefix !== '') o.prefix = a.prefix;
      mirrorStop = s.data.mirrorLocalStorage(o);
      return null;
    },
    'data.stopMirrorLocalStorage': function (a, s) { stopMirror(); return null; },
    'data.stopMirrorIndexedDB': function (a, s) { stopIdbMirror(); return null; },
    'room.members': function (a, s) { return roomOf(s).members(); },
    'room.getState': function (a, s) { return roomOf(s).getState(); },
    'room.isHost': function (a, s) { return !!roomOf(s).isHost(); },
    'room.selfId': function (a, s) { return roomOf(s).selfId; },
    'store.isAvailable': function (a, s) { return !!(s.store && s.store.isAvailable); },
    // Like the SDK: only a boolean (0/1, "true" or a missing flag used to be turned into one).
    'store.setSandbox': function (a, s) {
      if (typeof a.sandbox !== 'boolean') throw bad('sandbox must be a boolean');
      storeOf(s).setSandbox(a.sandbox);
      return null;
    }
  };

  return {
    setGlobalHandler: function (fn) { globalHandler = typeof fn === 'function' ? fn : noop; },
    call: function (method, args, onEvent) {
      try {
        var s = need();
        var f = T[method];
        if (f) return Promise.resolve(f(args || {}, onEvent || noop, s)).then(function (v) { return v === undefined ? null : v; });
        var g = S[method];
        if (g) return Promise.resolve(g(args || {}, s));
        return Promise.reject({ code: 'unknownMethod', message: 'Unknown bridge method ' + method });
      } catch (e) {
        return Promise.reject(plainError(e));
      }
    },
    callSync: function (method, args) {
      try {
        var g = S[method];
        if (!g) throw { code: 'unknownMethod', message: 'Unknown sync bridge method ' + method };
        var v = g(args || {}, need());
        return { ok: true, result: v === undefined ? null : v };
      } catch (e) {
        return { ok: false, error: plainError(e) };
      }
    },
    errorOf: plainError
  };
}
// </zoko-core>

var zokoState = { core: null, nextId: 1, snapshot: null, lastError: null, initialized: false, shotWanted: false, shotTimer: null };

function zokoGetCore() {
  if (!zokoState.core) {
    zokoState.core = zokoCreateCore(window, function () {
      return document.getElementById('canvas') || document.querySelector('canvas');
    });
    zokoState.core.setGlobalHandler(function (name, data) {
      var map = { settingsChange: 'settings_changed', auth: 'auth_changed', joinRoom: 'join_room', offlineChange: 'offline_changed', achievementUnlocked: 'achievement_unlocked',
        roomMessage: 'room_message', roomState: 'room_state', roomMembers: 'room_members', roomHost: 'room_host_changed', roomLeft: 'room_left', roomError: 'room_error',
        screenshotRequest: 'screenshot_requested', mirrorError: 'mirror_error' };
      if (name === 'settingsChange' && zokoState.snapshot) zokoState.snapshot.settings = data;
      if (name === 'offlineChange' && zokoState.snapshot) zokoState.snapshot.isOffline = !!data;
      if (name === 'joinRoom' && zokoState.snapshot) zokoState.snapshot.inviteParams = data;
      if (name === 'screenshotRequest') zokoWantScreenshot();
      zokoSend({ event: map[name] || name, request_id: 0, ok: 1, result: JSON.stringify(data === undefined ? null : data) });
    });
  }
  return zokoState.core;
}

/**
 * Deliver one Async - Social event. The HTML5 runner's GMS_API.send_async_event_social(obj) JSON-encodes obj into a ds_map,
 * sets async_load, runs every Social event at once and then destroys the map. Called while GML is still running (the SDK fires
 * adStarted while zoko_ad_request_ad is on the stack, possibly from inside another Social event), it would replace and destroy
 * the async_load the caller is still reading. So delivery waits for a microtask: after the current GML call has returned, in order.
 */
function zokoSend(fields) {
  var m = { type: 'zoko' };
  for (var k in fields) if (Object.prototype.hasOwnProperty.call(fields, k)) m[k] = fields[k];
  Promise.resolve().then(function () {
    if (typeof GMS_API !== 'undefined' && GMS_API && GMS_API.send_async_event_social) GMS_API.send_async_event_social(m);
    else if (typeof console !== 'undefined') console.log('[ZokoGames] (no GMS_API)', m);
  });
}

function zokoParse(text, fallback) {
  if (text === undefined || text === null || text === '') return fallback;
  try { return JSON.parse(text); } catch (e) { throw { code: 'invalidArgument', message: 'Argument is not valid JSON' }; }
}

/** Run a bridge method, answer through the Social event, return the request id. */
function zokoRun(method, argsBuilder, onEvent) {
  var id = zokoState.nextId++;
  var core = zokoGetCore();
  var args;
  try { args = argsBuilder ? argsBuilder() : {}; } catch (e) {
    var pe = core.errorOf(e);
    Promise.resolve().then(function () {
      zokoSend({ event: 'response', request_id: id, method: method, ok: 0, error_code: pe.code, error_message: pe.message });
    });
    return id;
  }
  // The id is known before the SDK can raise its first event (adStarted fires while core.call is still on the stack).
  var forward = onEvent ? function (name, data) { onEvent(name, data, id); } : undefined;
  core.call(method, args, forward).then(function (result) {
    zokoSend({ event: 'response', request_id: id, method: method, ok: 1, result: JSON.stringify(result === undefined ? null : result) });
  }, function (error) {
    var e = core.errorOf(error);
    zokoSend({ event: 'response', request_id: id, method: method, ok: 0, error_code: e.code, error_message: e.message });
  });
  return id;
}

function zokoRect(x, y, w, h, aw, ah) {
  var W = aw > 0 ? aw : window.innerWidth;
  var H = ah > 0 ? ah : window.innerHeight;
  return { nx: x / W, ny: y / H, nw: w / W, nh: h / H };
}

function zokoSync(method, args) {
  var r = zokoGetCore().callSync(method, args);
  zokoState.lastError = r.ok ? null : r.error;
  return r;
}

/* ---------------------------------------------------------------- init / state */

function zoko_init() {
  var id = zokoState.nextId++;
  var core = zokoGetCore();
  core.call('init', {}).then(function (snap) {
    zokoState.snapshot = snap;
    zokoState.initialized = true;
    zokoSend({ event: 'response', request_id: id, method: 'init', ok: 1, result: JSON.stringify(snap) });
  }, function (error) {
    var e = core.errorOf(error);
    zokoSend({ event: 'response', request_id: id, method: 'init', ok: 0, error_code: e.code, error_message: e.message });
  });
  return id;
}

function zoko_is_initialized() { return zokoState.initialized ? 1 : 0; }
function zoko_environment() { return zokoState.snapshot ? zokoState.snapshot.environment : 'disabled'; }
function zoko_version() { return '1.8.1'; }
function zoko_is_qa_tool() { return zokoState.snapshot && zokoState.snapshot.isQaTool ? 1 : 0; }

/* ---------------------------------------------------------------- ad */

function zoko_ad_request_ad(type) {
  return zokoRun('ad.requestAd', function () { return { type: String(type) }; }, function (name, data, id) {
    if (name === 'adStarted') zokoSend({ event: 'ad_started', request_id: id, ok: 1 });
    else if (name === 'adFinished') zokoSend({ event: 'ad_finished', request_id: id, ok: 1 });
    else if (name === 'adError') {
      var e = data || {};
      zokoSend({ event: 'ad_error', request_id: id, ok: 0, error_code: e.code || 'other', error_message: e.message || '' });
    }
  });
}
function zoko_ad_has_adblock() { return zokoRun('ad.hasAdblock'); }

/* ---------------------------------------------------------------- banner */

function zoko_banner_request_banner(id, width, height, x, y, w, h, area_w, area_h) {
  return zokoRun('banner.requestBanner', function () {
    return { id: String(id), width: width, height: height, rect: zokoRect(x, y, w, h, area_w, area_h) };
  });
}
function zoko_banner_request_responsive_banner(id, x, y, w, h, area_w, area_h) {
  return zokoRun('banner.requestResponsiveBanner', function () {
    return { id: String(id), rect: zokoRect(x, y, w, h, area_w, area_h) };
  });
}
function zoko_banner_clear_banner(id) { return zokoRun('banner.clearBanner', function () { return { id: String(id) }; }); }
function zoko_banner_clear_all_banners() { return zokoRun('banner.clearAllBanners'); }
/** SDK 1.8.0: hide or show every banner without clearing it. */
function zoko_banner_hide_all_banners() { return zokoRun('banner.hideAllBanners'); }
function zoko_banner_show_all_banners() { return zokoRun('banner.showAllBanners'); }

/* ---------------------------------------------------------------- game */

function zoko_game_gameplay_start() { return zokoRun('game.gameplayStart'); }
function zoko_game_gameplay_stop() { return zokoRun('game.gameplayStop'); }
function zoko_game_loading_start() { return zokoRun('game.loadingStart'); }
function zoko_game_loading_stop() { return zokoRun('game.loadingStop'); }
function zoko_game_loading_progress(percentage) {
  return zokoRun('game.loadingProgress', function () { return { percentage: percentage }; });
}
function zoko_game_happytime() { return zokoRun('game.happytime'); }
function zoko_game_left_room() { return zokoRun('game.leftRoom'); }
function zoko_game_report_game_completed_percentage(percentage) {
  return zokoRun('game.reportGameCompletedPercentage', function () { return { percentage: percentage }; });
}
function zoko_game_set_game_context(context_json) {
  return zokoRun('game.setGameContext', function () { return { context: zokoParse(context_json, null) }; });
}
function zoko_game_clear_game_context() { return zokoRun('game.clearGameContext'); }
function zoko_game_update_room(update_json) {
  return zokoRun('game.updateRoom', function () { return { update: zokoParse(update_json, null) }; });
}
function zoko_game_invite_link(params_json) {
  return zokoRun('game.inviteLink', function () { return { params: zokoParse(params_json, null) }; });
}
function zoko_game_show_invite_button(params_json) {
  return zokoRun('game.showInviteButton', function () { return { params: zokoParse(params_json, null) }; });
}
function zoko_game_hide_invite_button() { return zokoRun('game.hideInviteButton'); }
function zoko_game_get_settings() {
  var r = zokoSync('game.getSettings', {});
  return JSON.stringify(r.ok ? r.result : (zokoState.snapshot ? zokoState.snapshot.settings : { disableChat: false, kidsMode: false, muteAudio: false }));
}
/** 1 in kids mode (SDK 1.5.0), otherwise 0; also 0 on a portal that predates `settings.kidsMode` (keep checking disableChat). */
function zoko_game_is_kids_mode() {
  var r = zokoSync('game.getSettings', {});
  var s = r.ok ? r.result : (zokoState.snapshot ? zokoState.snapshot.settings : null);
  return s && s.kidsMode === true ? 1 : 0;
}
function zoko_game_is_instant_multiplayer() { return zokoState.snapshot && zokoState.snapshot.isInstantMultiplayer ? 1 : 0; }
function zoko_game_is_instant_join() { return zoko_game_is_instant_multiplayer(); }
/** The read-only game id the portal sends at init (JS: game.gameId); "" before init or when absent. */
function zoko_game_get_game_id() { return zokoState.snapshot && typeof zokoState.snapshot.gameId === 'string' ? zokoState.snapshot.gameId : ''; }
/** 1 while the player has no connection (SDK 1.2.0+); the `offline_changed` Social event carries true or false as JSON. */
function zoko_game_is_offline() { return zokoState.snapshot && zokoState.snapshot.isOffline ? 1 : 0; }
function zoko_game_get_invite_params() {
  var r = zokoSync('game.getInviteParams', {});
  return JSON.stringify(r.ok && r.result ? r.result : {});
}
function zoko_game_get_invite_param(key) {
  var r = zokoSync('game.getInviteParam', { key: String(key) });
  return r.ok && typeof r.result === 'string' ? r.result : '';
}

/* ---------------------------------------------------------------- chat reports, screenshots, localStorage mirror (SDK 1.4.0) */

/** Report a chat message. `report_json`: {reportedName, message, reason: "abuse"|"spam"|"cheating"|"other", reportedUserId?, roomId?, context?: [{name, text}]}. */
function zoko_game_report_chat(report_json) {
  return zokoRun('game.reportChat', function () { return { report: zokoParse(report_json, null) }; });
}

/** Draw the game canvas into a scaled copy and return a JPG data URL, or '' when the canvas cannot be read. */
function zokoCaptureCanvas() {
  try {
    var c = document.getElementById('canvas') || document.querySelector('canvas');
    if (!c || !c.width || !c.height) return '';
    var k = Math.min(1, 1280 / Math.max(c.width, c.height));
    var t = document.createElement('canvas');
    t.width = Math.max(1, Math.round(c.width * k));
    t.height = Math.max(1, Math.round(c.height * k));
    var g = t.getContext('2d');
    if (!g) return '';
    g.drawImage(c, 0, 0, t.width, t.height);
    var url = t.toDataURL('image/jpeg', 0.8);
    return /^data:image\//.test(url) ? url : '';
  } catch (e) { return ''; }
}

function zokoWantScreenshot() {
  zokoState.shotWanted = true;
  if (zokoState.shotTimer) clearTimeout(zokoState.shotTimer);
  // The SDK waits 3 s. When the game never calls zoko_game_screenshot_tick(), read the canvas anyway (it may be blank on WebGL).
  zokoState.shotTimer = setTimeout(function () {
    if (zokoState.shotWanted) zoko_game_answer_screenshot(zokoCaptureCanvas());
  }, 1500);
}

/**
 * Take over the portal's feedback-form screenshot (JS: game.onScreenshotRequest). Pass 1 to register, 0 to go back to the SDK's own canvas capture.
 * When the portal asks, the social event `screenshot_requested` arrives and the picture is taken by the next zoko_game_screenshot_tick()
 * (call it in the Post Draw event, where the canvas still holds the finished frame). To use your own picture, answer the event with
 * zoko_game_answer_screenshot(data_url). Returns 1 on success.
 */
function zoko_game_set_screenshot_provider(enabled) {
  var on = enabled === undefined ? true : !!enabled;
  return zokoSync('game.setScreenshotProvider', { enabled: on }).ok ? 1 : 0;
}
/** Answer a pending screenshot request with a `data:image/...;base64,` URL; '' means "no picture". Returns 1 when accepted. */
function zoko_game_answer_screenshot(data_url) {
  zokoState.shotWanted = false;
  if (zokoState.shotTimer) { clearTimeout(zokoState.shotTimer); zokoState.shotTimer = null; }
  var url = data_url ? String(data_url) : null;
  return zokoSync('game.answerScreenshot', { dataUrl: url }).ok ? 1 : 0;
}
/** Call every frame in Post Draw: when a screenshot is pending it reads the finished frame from the canvas and answers. Returns 1 when it answered with a picture. */
function zoko_game_screenshot_tick() {
  if (!zokoState.shotWanted) return 0;
  var url = zokoCaptureCanvas();
  zoko_game_answer_screenshot(url);
  return url ? 1 : 0;
}

/* ---------------------------------------------------------------- room data channel (SDK 1.3.0) */

/** Send a JSON value (`json_stringify` of a struct, array, string or number) to every other player; at most 8 KB. */
function zoko_room_send(data_json) {
  return zokoRun('room.send', function () { return { data: zokoParse(data_json, null) }; });
}
/** Send to one member (an id from zoko_room_get_members); an empty id sends to every other member. */
function zoko_room_send_to(member_id, data_json) {
  return zokoRun('room.send', function () { return { data: zokoParse(data_json, null), to: String(member_id) }; });
}
/** Host only. `patch_json` is a JSON object merged into the shared state; a null value removes the key. */
function zoko_room_set_state(patch_json) {
  return zokoRun('room.setState', function () { return { patch: zokoParse(patch_json, null) }; });
}
/** JSON text of the shared state ("{}" when not in a room). Changes also arrive as the social event `room_state`. */
function zoko_room_get_state() {
  var r = zokoSync('room.getState', {});
  return JSON.stringify(r.ok && r.result ? r.result : {});
}
/** JSON array of {id, username, profilePictureUrl}, including this player ("[]" when not in a room). */
function zoko_room_get_members() {
  var r = zokoSync('room.members', {});
  return JSON.stringify(r.ok && Array.isArray(r.result) ? r.result : []);
}
function zoko_room_is_host() {
  var r = zokoSync('room.isHost', {});
  return r.ok && r.result ? 1 : 0;
}
/** This player's platform id, or "" when not in a room. */
function zoko_room_self_id() {
  var r = zokoSync('room.selfId', {});
  return r.ok && typeof r.result === 'string' ? r.result : '';
}

/* ---------------------------------------------------------------- user */

function zoko_user_is_account_available() { return zokoState.snapshot && zokoState.snapshot.isUserAccountAvailable ? 1 : 0; }
function zoko_user_get_system_info() { return JSON.stringify(zokoState.snapshot && zokoState.snapshot.systemInfo ? zokoState.snapshot.systemInfo : {}); }
function zoko_user_get_user() { return zokoRun('user.getUser'); }
function zoko_user_list_friends(page, size) { return zokoRun('user.listFriends', function () { return { page: page, size: size }; }); }
function zoko_user_get_user_token(signing_key_type) {
  return zokoRun('user.getUserToken', function () { return { signingKeyType: signing_key_type ? String(signing_key_type) : '' }; });
}
/** Deprecated: use zoko_store_get_purchase_token. */
function zoko_user_get_xsolla_user_token() { return zokoRun('store.getPurchaseToken'); }
function zoko_user_show_auth_prompt() { return zokoRun('user.showAuthPrompt'); }
function zoko_user_show_account_link_prompt() { return zokoRun('user.showAccountLinkPrompt'); }
function zoko_user_submit_score(encrypted_score, score) {
  return zokoRun('user.submitScore', function () { return { encryptedScore: String(encrypted_score), score: score }; });
}
/** SDK 1.8.0: base64 payload for zoko_user_submit_score, delivered in Async - Social. earned_at is Unix ms of a delayed copy; 0 means a live run. */
function zoko_user_encrypt_score(score, key, earned_at) {
  return zokoRun('user.encryptScore', function () { return { score: score, key: String(key), earnedAt: earned_at ? Number(earned_at) : 0 }; });
}

/* ---------------------------------------------------------------- data (synchronous) */

function zoko_data_get_item(key) {
  var r = zokoSync('data.getItem', { key: String(key) });
  return r.ok && typeof r.result === 'string' ? r.result : '';
}
function zoko_data_has_key(key) {
  var r = zokoSync('data.getItem', { key: String(key) });
  return r.ok && typeof r.result === 'string' ? 1 : 0;
}
function zoko_data_set_item(key, value) { return zokoSync('data.setItem', { key: String(key), value: String(value) }).ok ? 1 : 0; }
function zoko_data_remove_item(key) { return zokoSync('data.removeItem', { key: String(key) }).ok ? 1 : 0; }
function zoko_data_clear() { return zokoSync('data.clear', {}).ok ? 1 : 0; }
/**
 * Copy the page's localStorage writes into the cloud save and restore newer cloud values (JS: data.mirrorLocalStorage). `options_json`:
 * {keys?: [names], prefix?: "text", pattern?: "regular expression source"} ("" or "{}" mirrors every key; a keys list wins over a pattern).
 * Only for keys the browser keeps in localStorage. Call it right after init completes. Returns 1 on success; failures later arrive as the social event `mirror_error`.
 */
function zoko_data_mirror_local_storage(options_json) {
  var o;
  try { o = zokoParse(options_json, {}) || {}; } catch (e) { zokoState.lastError = zokoGetCore().errorOf(e); return 0; }
  return zokoSync('data.mirrorLocalStorage', { keys: o.keys, prefix: o.prefix, pattern: o.pattern }).ok ? 1 : 0;
}
function zoko_data_stop_mirror_local_storage() { return zokoSync('data.stopMirrorLocalStorage', {}).ok ? 1 : 0; }
/**
 * Restore IndexedDB databases from the cloud save and keep copying their writes into it (JS: data.mirrorIndexedDB, SDK 1.7.0).
 * `databases_json`: a JSON array of database names, "" or "[]" for all. Returns a request id; the Async - Social event arrives once
 * the restore finished, so wait for it before loading saves. Later failures arrive as the social event `mirror_error`.
 */
function zoko_data_mirror_indexeddb(databases_json) {
  return zokoRun('data.mirrorIndexedDB', function () {
    var list = zokoParse(databases_json, null);
    return Array.isArray(list) && list.length ? { databases: list.map(String) } : {};
  });
}
function zoko_data_stop_mirror_indexeddb() { return zokoSync('data.stopMirrorIndexedDB', {}).ok ? 1 : 0; }
/** JSON {code,message} of the last failed synchronous call, or "" */
function zoko_data_get_last_error() { return zokoState.lastError ? JSON.stringify(zokoState.lastError) : ''; }

/* ---------------------------------------------------------------- store */

function zoko_store_is_available() { return zokoState.snapshot && zokoState.snapshot.storeAvailable ? 1 : 0; }
function zoko_store_set_sandbox(sandbox) {
  var r = zokoSync('store.setSandbox', { sandbox: !!sandbox });
  return r.ok ? 1 : 0; // on failure read zoko_data_get_last_error()
}
function zoko_store_get_catalog_items(limit, offset) {
  return zokoRun('store.getCatalogItems', function () { return { limit: limit, offset: offset }; });
}
function zoko_store_get_player_inventory(limit, offset) {
  return zokoRun('store.getPlayerInventory', function () { return { limit: limit, offset: offset }; });
}
function zoko_store_buy_item(item_id) { return zokoRun('store.buyItem', function () { return { itemId: String(item_id) }; }); }
/** Signed token listing what the player owns, for your server to verify (userNotAuthenticated for guests). */
function zoko_store_get_purchase_token() { return zokoRun('store.getPurchaseToken'); }
function zoko_store_consume_item(sku, quantity) {
  return zokoRun('store.consumeItem', function () { return { sku: String(sku), quantity: quantity }; });
}

/* ---------------------------------------------------------------- achievements */

/** Every achievement of the game; `result` is a JSON array. New unlocks also arrive as the social event `achievement_unlocked`. */
function zoko_achievements_list() { return zokoRun('achievements.list'); }
/** `result` is {ok:true,unlocked,achievement} or {ok:false,reason}; guests and unknown keys do not fail. */
function zoko_achievements_unlock(key) { return zokoRun('achievements.unlock', function () { return { key: String(key) }; }); }

/* ---------------------------------------------------------------- analytics */

function zoko_analytics_track_order(provider, order_json) {
  return zokoRun('analytics.trackOrder', function () { return { provider: String(provider), order: zokoParse(order_json, null) }; });
}

/** Fire-and-forget custom event (SDK 1.7.0): name matches ^[a-z][a-z0-9_]{0,39}$, params_json is a flat JSON object (max 10 string, number or boolean values) or "". */
function zoko_analytics_track(name, params_json) {
  return zokoRun('analytics.track', function () { var a = { name: String(name) }; var p = zokoParse(params_json, null); if (p !== null && p !== undefined) a.params = p; return a; });
}

/* ---------------------------------------------------------------- error codes */

var ZOKO_ERROR_CODES = {
  ad: ['adsDisabled', 'unfilled', 'adblock', 'adCooldown', 'other'],
  banner: ['bannersDisabled', 'unfilled', 'missingId', 'notVisible', 'noAvailableSizes', 'notCreated', 'videoAdPlaying', 'invalidSize', 'bannerCooldown', 'maxRefreshReached', 'other'],
  user: ['userNotAuthenticated', 'userAlreadySignedIn', 'userCancelled', 'showAuthPromptInProgress', 'showAccountLinkPromptInProgress', 'rateLimited', 'requestInProgress', 'unexpectedError'],
  data: ['dataLimitExceeded', 'dataModuleDisabled', 'other'],
  store: ['catalogFetchFailed', 'inventoryFetchFailed', 'purchaseInitFailed', 'purchaseInProgress', 'purchaseCancelled', 'consumeItemFailed', 'itemNotConsumable', 'itemNotInInventory', 'insufficientItemQuantity', 'userNotAuthenticated', 'invalidArgument', 'requestInProgress', 'unexpectedError', 'other'],
  room: ['notInRoom', 'notHost', 'payloadTooLarge', 'stateTooLarge', 'unknownMember', 'rateLimited', 'roomUnavailable', 'invalidArgument'],
  general: ['sdkNotInitialized', 'sdkNotLoaded', 'sdkDisabled', 'invalidArgument', 'timeout']
};
/** Comma separated error codes of a module: ad, banner, user, data, store, room or general ("" for an unknown module). */
function zoko_error_codes(module_name) { return (ZOKO_ERROR_CODES[String(module_name)] || []).join(','); }
