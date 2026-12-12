-- mod_abaqera_presence.lua
--
-- Tells the Abaqera API who entered and left each lecture room, and when, so attendance records itself.
-- Loaded on the MUC component (XMPP_MUC_MODULES). It sends one request when someone enters and another,
-- with the leaving time, when they go; coming back is a new stay.
--
-- Needs RECORDER_API_URL and RECORDER_SECRET (the same pair the recorder uses). Empty = off.
-- Only users who signed in with a token carry an account id, so the recorder and jicofo are never reported.
-- The API keeps learners of the lecture's cohort and ignores everyone else.

local http = require "net.http";
local json = require "util.json";
local jid = require "util.jid";
local uuid = require "util.uuid";
local timer = require "util.timer";

local util = module:require "util";
local is_admin = util.is_admin;
local is_healthcheck_room = util.is_healthcheck_room;

local api = (os.getenv("RECORDER_API_URL") or ""):gsub("/+$", "");
local secret = os.getenv("RECORDER_SECRET") or "";

if api == "" or secret == "" then
    module:log("warn", "lecture presence is off: set RECORDER_API_URL and RECORDER_SECRET");
    return;
end

local url = api .. "/api/v1/internal/lecture-presence";
-- Seconds before each new try when the API does not answer (a deploy takes about a minute).
local RETRIES = { 5, 30, 120 };

-- Who is in which room now, by the occupant's room address.
local stays = {};

local function send(body, attempt)
    http.request(url, {
        method = "POST";
        headers = { ["Content-Type"] = "application/json"; ["X-Recorder-Secret"] = secret };
        body = body;
    }, function(response, code)
        if code >= 200 and code < 300 then
            return;
        end
        local worth_retrying = code == 0 or code == 429 or code >= 500;
        if worth_retrying and RETRIES[attempt] then
            timer.add_task(RETRIES[attempt], function() send(body, attempt + 1); end);
            return;
        end
        module:log("warn", "lecture presence was not saved: HTTP %s %s", tostring(code), tostring(response):sub(1, 200));
    end);
end

local function report(stay, left_at)
    send(json.encode({
        room = stay.room;
        userId = stay.user_id;
        connection = stay.connection;
        joinedAt = stay.joined_at;
        leftAt = left_at;
    }), 1);
end

module:hook("muc-occupant-joined", function(event)
    local room, occupant, session = event.room, event.occupant, event.origin;
    if is_healthcheck_room(room.jid) or is_admin(occupant.bare_jid) then
        return;
    end
    local user = session and session.jitsi_meet_context_user;
    if not user or type(user.id) ~= "string" then
        return;
    end
    local stay = { room = jid.node(room.jid); user_id = user.id; connection = uuid.generate(); joined_at = os.time() };
    stays[occupant.nick] = stay;
    report(stay, nil);
end, -10);

module:hook("muc-occupant-left", function(event)
    local nick = event.occupant and event.occupant.nick or event.nick;
    local stay = nick and stays[nick];
    if not stay then
        return;
    end
    stays[nick] = nil;
    report(stay, os.time());
end, -10);

module:log("info", "lecture presence is reported to %s", url);
