-- QuestSentinel — Angry Goose Inc. (AGI)
-- QuestSocial.lua: opt-in party/guild quest presence, alt lookup and addon bridges.
local _, QA = ...;
local Social = { peers = {}, integrations = {}, prefix = "QuestSentinel" };
QA:Register("Social", Social);

-- MARK: Throttled, bounded addon messages; disabled until enabled in settings
function Social:Publish()
    if not QA.db.social or not C_ChatInfo or not C_ChatInfo.SendAddonMessage then return; end
    local clock = GetTime and GetTime() or time();
    if self.lastSent and clock - self.lastSent < 5 then return; end
    self.lastSent = clock;
    local ids = {};
    for _, quest in ipairs(QA.Data.quests) do
        ids[#ids + 1] = tostring(quest.id);
        if #ids == 30 then break; end
    end
    local payload = "1:" .. table.concat(ids, ",");
    if #payload > 250 then return; end
    if IsInGroup and IsInGroup() then
        local instance = IsInGroup(LE_PARTY_CATEGORY_INSTANCE);
        local channel = instance and "INSTANCE_CHAT" or (IsInRaid and IsInRaid() and "RAID" or "PARTY");
        C_ChatInfo.SendAddonMessage(self.prefix, payload, channel);
    end
    if IsInGuild and IsInGuild() then C_ChatInfo.SendAddonMessage(self.prefix, payload, "GUILD"); end
end

function Social:Receive(prefix, payload, channel, sender)
    if not QA.db.social or prefix ~= self.prefix or not QA:IsPublic(payload) or type(payload) ~= "string" or #payload > 250 then return; end
    if channel ~= "PARTY" and channel ~= "RAID" and channel ~= "INSTANCE_CHAT" and channel ~= "GUILD" then return; end
    local body = payload:match("^1:([%d,]*)$");
    if not body then return; end
    local quests, count = {}, 0;
    for text in body:gmatch("%d+") do
        local id = tonumber(text); count = count + 1;
        if count > 30 or id <= 0 or id > 10000000 then return; end
        quests[id] = true;
    end
    self.peers[sender] = { quests = quests, channel = channel, seen = time() };
    QA:Emit("QUESTSENTINEL_SOCIAL_CHANGED");
end

function Social:Summary(questID)
    local lines = {};
    if QA.db.social then
        for sender, peer in pairs(self.peers) do
            if time() - peer.seen < 300 and peer.quests[questID] then lines[#lines + 1] = peer.channel .. ": " .. sender; end
        end
    end
    return #lines > 0 and table.concat(lines, "\n") or "No party or guild matches.";
end
function Social:RegisterIntegration(name, callbacks)
    assert(type(name) == "string" and type(callbacks) == "table", "Invalid QuestSentinel integration");
    self.integrations[name] = callbacks;
    if callbacks.Attach then QA:Run("Integration/" .. name, callbacks.Attach, callbacks, QA.Log.frame, QuestSentinelAPI); end
end

function Social:Initialize()
    if C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix then C_ChatInfo.RegisterAddonMessagePrefix(self.prefix); end
    QA:On("CHAT_MSG_ADDON", "Social", function(...) self:Receive(...); end);
    for _, event in ipairs({ "GROUP_ROSTER_UPDATE", "PLAYER_GUILD_UPDATE", "QUESTSENTINEL_DATA_CHANGED", "QUESTSENTINEL_SETTINGS_CHANGED" }) do
        QA:On(event, "Social", function() self:Publish(); end);
    end
    if LibStub then
        local broker = LibStub("LibDataBroker-1.1", true);
        if broker then
            self.broker = broker:NewDataObject("QuestSentinel", { type = "launcher", text = "QuestSentinel",
                icon = "Interface\\Icons\\INV_Misc_Map_01", OnClick = function(_, button)
                    if button == "RightButton" then QA.Settings:Toggle(); else QA.Log:Toggle(); end
                end, OnTooltipShow = function(tooltip)
                    tooltip:AddLine("QuestSentinel — Angry Goose Inc.");
                    tooltip:AddLine("Left-click: quest log. Right-click: settings.");
                end });
        end
    end
    QA:On("QUESTSENTINEL_SOCIAL_CHANGED", "Social", function() QA.Log:Render(); end);
end
