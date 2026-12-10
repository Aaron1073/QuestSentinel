-- QuestSentinel — Angry Goose Inc. (AGI)
-- QuestLog.lua: searchable current and available quest log.
local _, QA = ...;
local Log = { tab = "active", query = "", sort = "zone", filter = "all", selectedID = nil };
QA:Register("Log", Log);

-- MARK: Display helpers
local function ObservationText(observation)
    if not observation then return "Not recorded"; end
    local parts = {};
    if observation.timestamp then parts[#parts + 1] = date("%Y-%m-%d %H:%M", observation.timestamp); end
    if observation.npc and observation.npc ~= "" then parts[#parts + 1] = observation.npc; end
    if observation.level then parts[#parts + 1] = "Level " .. observation.level; end
    if observation.x and observation.y then
        parts[#parts + 1] = string.format("Interaction position: %.1f, %.1f (map %s)",
            observation.x * 100, observation.y * 100, tostring(observation.mapID));
    end
    return table.concat(parts, "\n");
end

local function PaperText(text)
    return QA:Text(text):gsub("|cff(%x%x%x%x%x%x)", function(hex)
        local r, g, b = tonumber(hex:sub(1, 2), 16), tonumber(hex:sub(3, 4), 16), tonumber(hex:sub(5, 6), 16);
        if (r + g + b) / 3 > 125 then r, g, b = r * 0.5, g * 0.5, b * 0.5; end
        return string.format("|cff%02x%02x%02x", r, g, b);
    end);
end

function Log:SelectTab(key)
    self.tab = key; self.selectedID = nil;
    self.list:SetVerticalScroll(0); self.details:SetVerticalScroll(0); self:Render();
end

function Log:UpdateTabs()
    local totals = { active = #QA.Data.quests };
    for key, button in pairs(self.tabs) do
        button:SetText(button.caption .. " (" .. (totals[key] or 0) .. ")");
        if PanelTemplates_TabResize then PanelTemplates_TabResize(button, 0, 132); end
        if PanelTemplates_SelectTab and PanelTemplates_DeselectTab then
            if self.tab == key then PanelTemplates_SelectTab(button); else PanelTemplates_DeselectTab(button); end
        end
    end
    local maximum = C_QuestLog.GetMaxNumQuestsCanAccept and QA:Number(C_QuestLog.GetMaxNumQuestsCanAccept()) or QA:Number(MAX_QUESTLOG_QUESTS);
    self.count:SetText("Quests: " .. totals.active .. (maximum > 0 and (" / " .. maximum) or ""));
end

function Log:GetRecords()
    local result = {};
    local source = QA.Data.quests;
    if self.tab == "available" then
        source = {};
        for _, point in ipairs(QA.Maps:GetAvailable()) do
            source[#source + 1] = { id = point.questID, title = point.title, group = "Available in this area", point = point };
        end
    end
    for _, quest in pairs(source) do
        local haystack = (quest.title .. " " .. (quest.group or "") .. " " .. quest.id):lower();
        local matches = self.tab ~= "active" or self.filter == "all"
            or (self.filter == "tracked" and QA.Data:IsTracked(quest.id))
            or (self.filter == "ready" and QA.Progression:GetStatus(quest.id) == "ready")
            or (self.filter == "daily" and quest.frequency == 2)
            or (self.filter == "dungeon" and quest.tagID == 81);
        if matches and (self.query == "" or haystack:find(self.query, 1, true)) then result[#result + 1] = quest; end
    end
    table.sort(result, function(a, b)
        if self.sort == "zone" and a.group ~= b.group then return (a.group or "") < (b.group or ""); end
        if a.title == b.title then return a.id < b.id; end
        return a.title < b.title;
    end);
    return result;
end
function Log:Render()
    if not self.frame or not self.frame:IsShown() then return; end
    self:Layout(); self:UpdateTabs();
    local records = self:GetRecords();
    local counts, trackedCounts = {}, {};
    for _, quest in ipairs(records) do
        local zone = quest.group or "Other quests";
        counts[zone] = (counts[zone] or 0) + 1;
        if QA.Data:IsTracked(quest.id) then trackedCounts[zone] = (trackedCounts[zone] or 0) + 1; end
    end
    local entries, group = {}, nil;
    for _, quest in ipairs(records) do
        local questID = quest.id;
        local questGroup = quest.group or "Other quests";
        if self.sort == "zone" and questGroup ~= group then
            group = questGroup;
            local headerGroup = group;
            local collapseKey = self.tab .. ":" .. group;
            entries[#entries + 1] = { text = (self.collapsed[collapseKey] and "+ " or "− ") .. group .. " (" .. counts[group] .. ")", header = true,
                checked = trackedCounts[group] == counts[group],
                tooltip = "Click: fold zone. Shift-click: track zone. Right-click: untrack zone.",
                onCheck = self.tab == "active" and function(value) QA.Data:TrackGroup(headerGroup, value); end or nil,
                onClick = function()
                    if self.tab == "active" and IsShiftKeyDown() then QA.Data:TrackGroup(headerGroup, true);
                    else self.collapsed[collapseKey] = not self.collapsed[collapseKey]; self:Render(); end
                end,
                onRight = self.tab == "active" and function() QA.Data:TrackGroup(headerGroup, false); end or nil };
        end
        if self.sort ~= "zone" or not self.collapsed[self.tab .. ":" .. questGroup] then
        local selectionKey = quest.key or questID;
        entries[#entries + 1] = {
            text = QA.Appearance:QuestTitle(quest),
            selected = self.selectedID == selectionKey,
            checked = self.tab == "active" and QA.Data:IsTracked(questID),
            onCheck = self.tab == "active" and function(value) QA.Data:Track(questID, value); end or nil,
            tooltip = self.tab == "active" and "Click: details. Shift-click: toggle Blizzard tracking. Right-click: toggle tracking." or "Click to view quest details.",
            onClick = function()
                if self.tab == "active" and IsShiftKeyDown() then
                    local link = GetQuestLink and GetQuestLink(questID);
                    if link and ChatEdit_InsertLink and ChatEdit_InsertLink(link) then return; end
                    QA.Data:Track(questID, not QA.Data:IsTracked(questID)); return;
                end
                self.selectedID = selectionKey; self.details:SetVerticalScroll(0); self:Render();
            end,
            onRight = self.tab == "active" and function() QA.Data:Track(questID, not QA.Data:IsTracked(questID)); end or nil,
        };
        end
    end
    if #entries == 0 then entries[1] = { text = self.tab == "active" and "No matching active quests." or "No matching available quests." }; end
    QA.UI:Render(self.list, entries);
    self.listStatus:SetText(#records .. " shown" .. (self.tab == "available" and " - Available" or ""));
    local selected;
    for _, quest in ipairs(records) do if (quest.key or quest.id) == self.selectedID then selected = quest; break; end end
    self:Details(selected);
end

-- MARK: A quest page, rather than a diagnostic text dump
function Log:Details(quest)
    self.selectedRecord = quest;
    self.pageRewards = nil;
    local description, objectives, progressText, context = "", "", "", "";
    local accepted;
    if quest then
        self.pageTitle:SetText((QA.db.showLevels and quest.level and quest.level > 0 and ("[" .. quest.level .. "] ") or "") .. quest.title);
        self.subtitle:SetText(quest.group or "");
        accepted = self.tab == "active" and QA.char.accepted[quest.id] or nil;

        if self.tab == "active" then
            local text = QA.Data:WithQuest(quest.id, function()
                if GetQuestLogQuestText then local first, second = GetQuestLogQuestText(); return { first, second }; end
            end);

            description = QA:Text(text and text[1], "Quest description is not available yet.");
            objectives = QA:Text(text and text[2], "");
            local rows, available = QA.Progression:GetObjectives(quest.id);
            local lines = {};
            if available then
                for _, row in ipairs(rows) do
                    local complete = QA:IsPublic(row.complete) and row.complete == true;
                    lines[#lines + 1] = (complete and "|cff236435" or "|cff332718") .. "• " .. QA:Text(row.text) .. "|r";
                end
            else lines[1] = "Objective data is loading."; end
            progressText = table.concat(lines, "\n");
            self.pageRewards = QA.Rewards:Read(quest.id, false);

            if QA.Social then
                local summary = QA.Social:Summary(quest.id);
                if summary ~= "No party or guild matches." then context = summary; end
            end
        elseif self.tab == "available" then
            description = "Blizzard reports an available quest at this location. Select Navigate for directions.";
            objectives = string.format("Map %d · %.1f, %.1f", quest.point.mapID, quest.point.x * 100, quest.point.y * 100);
        end
        self.metaTooltipText = "Quest #" .. quest.id .. "\n\nQuest start details\n" .. ObservationText(accepted);

        local caption;
        if accepted and accepted.npc and accepted.npc ~= "" then
            caption = "Started by: " .. accepted.npc;
            if accepted.x and accepted.y then caption = caption .. string.format(" (%.1f, %.1f)", accepted.x * 100, accepted.y * 100); end
        elseif accepted and accepted.timestamp then caption = "Accepted: " .. date("%Y-%m-%d %H:%M", accepted.timestamp);

        else caption = "Start details not recorded"; end
        self.metaText:SetText(caption .. "  (details)");
    else
        self.pageTitle:SetText("QuestSentinel");
        self.subtitle:SetText("Your quest journal");
        self.metaText:SetText(""); self.metaTooltipText = "";
        description = "Select a quest from the list to read its objectives, story and rewards.\n\n"
            .. "Check a quest or zone to track it. Click a zone heading to expand or collapse it.\n\n"
    end
    self.timerText:SetText(quest and self.tab == "active" and PaperText(QA.Timers:Text(quest.id)) or "");
    self.objectivesHeader:SetText((objectives ~= "" or progressText ~= "") and "Objectives" or "");
    self.objectiveText:SetText(PaperText(objectives));
    self.progressText:SetText(PaperText(progressText));
    self.descriptionHeader:SetText(quest and "Description" or "");
    self.detailText:SetText(PaperText(QA.Appearance:Highlight(description)));
    self.rewardsHeader:SetText(self.pageRewards and "Rewards" or "");
    local rewardSummary = self.pageRewards and QA.Rewards:Summary(self.pageRewards) or "";
    for _, item in ipairs(self.pageRewards and self.pageRewards.items or {}) do
        if item.kind == "choice" then rewardSummary = "You will be able to choose one of these rewards.\n" .. rewardSummary; break; end
    end
    self.rewardSummary:SetText(rewardSummary);
    
    
    self.contextHeader:SetText(context ~= "" and "Party and guild matches" or "");
    self.contextText:SetText(context);
    self:LayoutDetails();
    local active = quest ~= nil and self.tab == "active";
    self.native:SetEnabled(active); self.track:SetEnabled(active);
    self.share:SetEnabled(active); self.abandon:SetEnabled(active);
    self.navigate:SetEnabled(not not (quest and (active or quest.point)));
    self.track:SetText(active and QA.Data:IsTracked(quest.id) and "Untrack" or "Track");
end

function Log:LayoutDetails()
    if not self.pageReady then return; end
    local width = math.max(140, self.details:GetWidth() - 20);
    self.details.content:SetWidth(math.max(160, self.details:GetWidth()));
    local y = 10;
    local function Place(label, gap)
        if label:GetText() and label:GetText() ~= "" then
            label:ClearAllPoints(); label:SetPoint("TOPLEFT", 8, -y); label:SetWidth(width); label:Show();
            y = y + label:GetStringHeight() + (gap or 9);
        else label:Hide(); end
    end
    Place(self.pageTitle, 6); Place(self.subtitle, 8);
    if self.metaText:GetText() ~= "" then
        self.metaButton:ClearAllPoints(); self.metaButton:SetPoint("TOPLEFT", 4, -y);
        self.metaButton:SetWidth(width + 8); self.metaText:SetWidth(width);
        self.metaButton:SetHeight(self.metaText:GetStringHeight() + 8); self.metaButton:Show();
        y = y + self.metaButton:GetHeight() + 10;
    else self.metaButton:Hide(); end
    Place(self.timerText, 10);
    Place(self.objectivesHeader, 6); Place(self.objectiveText, 8); Place(self.progressText, 16);
    Place(self.descriptionHeader, 6); Place(self.detailText, 20);
    Place(self.rewardsHeader, 6); Place(self.rewardSummary, 10);
    y = QA.Rewards:Render(self.details.content, self.pageRewards, y);


    Place(self.contextHeader, 6); Place(self.contextText, 12);
    self.details.content:SetHeight(math.max(1, y + 12));
end

function Log:Layout()
     if ( not self.leftPane ) then return; end
     local leftWidth = math.floor( self.frame:GetWidth() * 0.44 ) - 14;
     self.leftPane:SetWidth( leftWidth );
     self.search:SetWidth( math.max( 90, leftWidth - 186 ) );
end

-- MARK: Window construction
function Log:Initialize()
     local UI = QA.UI;
     QA.char.logCollapsed = type( QA.char.logCollapsed ) == "table" and QA.char.logCollapsed or {};
     self.collapsed = QA.char.logCollapsed;
     local frame = UI:Window( "QuestSentinelLogFrame", "QuestSentinel", 684, 448, "log", true );
     self.frame = frame;
     UI:RestorePosition( frame );
     frame.minTabWidth, frame.maxTabWidth = 132, 132;
     self.tabs = {};
     for index, tab in ipairs( { { "Current", "active" } } ) do
          local key = tab[ 2 ];
          local button = CreateFrame( "Button", nil, frame, "PanelTopTabButtonTemplate" );
          button.caption = tab[ 1 ];
          button:SetText( tab[ 1 ] );
          button:SetSize( 132, 30 );
          button:SetPoint( "TOPLEFT", 16 + ( index - 1 ) * 136, -36 );
          button:SetScript( "OnClick", function() self:SelectTab( key ); end );
          self.tabs[ key ] = button;
     end

     self.count = UI:Label( frame, "", "GameFontNormalSmall" );
     self.count:SetPoint( "TOPRIGHT", -20, -45 );

     self.leftPane = UI:QuestPane( frame, false );
     self.leftPane:SetPoint( "TOPLEFT", 14, -70 );
     self.leftPane:SetPoint( "BOTTOMLEFT", 14, 44 );

     self.search = UI:Search( self.leftPane, 120, function( query )
          self.query = query:lower();
          if ( self.searchLabel ) then self.searchLabel:SetShown( query == "" ); end
          self:Render();
     end );
     self.search:SetPoint( "TOPLEFT", 10, -7 );

     self.searchLabel = UI:Label( self.leftPane, "Search quests", "GameFontDisableSmall" );
     self.searchLabel:SetPoint( "LEFT", self.search, "LEFT", 6, 0 );

     local sort = UI:Button( self.leftPane, "Sort: zone", 78, function( button )
          self.sort = self.sort == "zone" and "title" or "zone";
          button:SetText( "Sort: " .. self.sort );
          self:Render();
     end );
     sort:SetPoint( "TOPRIGHT", -8, -8 );

     local filters = { "all", "tracked", "ready", "daily", "dungeon" };
     self.filterButton = UI:Button( self.leftPane, "Filter: all", 82, function( button )
          local nextIndex = 1;
          for index, value in ipairs( filters ) do
               if ( value == self.filter ) then nextIndex = index % #filters + 1; break; end
          end
          self.filter = filters[ nextIndex ];
          button:SetText( "Filter: " .. self.filter );
          self:Render();
     end );
     self.filterButton:SetPoint( "RIGHT", sort, "LEFT", -4, 0 );

     self.list = UI:Scroll( self.leftPane );
     self.list.qaCompact = true;
     self.list:SetPoint( "TOPLEFT", 6, -40 );
     self.list:SetPoint( "BOTTOMRIGHT", -28, 38 );

     for index, tab in ipairs( { { "Available", "available" } } ) do
          local key = tab[ 2 ];
          local button = UI:Button( self.leftPane, tab[ 1 ], 96, function() self:SelectTab( key ); end );
          button:SetPoint( "BOTTOMLEFT", 8 + ( index - 1 ) * 102, 8 );
     end

     self.listStatus = UI:Label( self.leftPane, "", "GameFontDisableSmall" );
     self.listStatus:SetPoint( "BOTTOMRIGHT", -10, 14 );

     self.rightPane = UI:QuestPane( frame, true );
     self.rightPane:SetPoint( "TOPLEFT", self.leftPane, "TOPRIGHT", 10, 0 );
     self.rightPane:SetPoint( "BOTTOMRIGHT", frame, "BOTTOMRIGHT", -14, 44 );

     self.details = UI:Scroll( self.rightPane );
     self.details:SetPoint( "TOPLEFT", 10, -40 );
     self.details:SetPoint( "BOTTOMRIGHT", -28, 10 );
     self.details.content.qaPaper = true;
     self.details.content.qaRewardColumns = 2;

     for _, key in ipairs( { "pageTitle", "subtitle", "timerText", "objectivesHeader", "objectiveText", "progressText",
          "descriptionHeader", "detailText", "rewardsHeader", "rewardSummary", "contextHeader", "contextText" } ) do
          local heading = key == "pageTitle" or key:find( "Header", 1, true );
          self[ key ] = UI:Label( self.details.content, "", heading and "GameFontNormalLarge" or "GameFontHighlight" );
          self[ key ]:SetTextColor( heading and 0.27 or 0.18, heading and 0.16 or 0.13, 0.07 );
     end

     self.metaButton = CreateFrame( "Button", nil, self.details.content );
     self.metaText = UI:Label( self.metaButton, "", "GameFontNormalSmall" );
     self.metaText:SetPoint( "LEFT", 6, 0 );
     self.metaText:SetTextColor( 0.05, 0.35, 0.3 );
     self.metaButton:SetScript( "OnEnter", function( button )
          GameTooltip:SetOwner( button, "ANCHOR_RIGHT" );
          GameTooltip:SetText( "Quest start details" );
          GameTooltip:AddLine( self.metaTooltipText or "", 1, 1, 1, true );
          GameTooltip:Show();
     end );
     self.metaButton:SetScript( "OnLeave", function() GameTooltip:Hide(); end );
     self.pageReady = true;

     self.track = UI:Button( self.rightPane, "Track", 76, function()
          if ( self.selectedID ) then QA.Data:Track( self.selectedID, not QA.Data:IsTracked( self.selectedID ) ); end
     end );
     self.track:SetPoint( "TOPLEFT", 8, -8 );

     self.navigate = UI:Button( self.rightPane, "Navigate", 84, function()
          local quest = self.selectedRecord;
          if ( not quest ) then return; end
          if ( self.tab == "active" ) then QA.Data:Navigate( quest.id );
          elseif ( quest.point ) then QA.Navigation:SetTarget( quest.point ); end
     end );
     self.navigate:SetPoint( "LEFT", self.track, "RIGHT", 6, 0 );

     self.native = UI:Button( self.rightPane, "Blizzard details", 112, function() QA.Data:OpenNative( self.selectedID ); end );
     self.native:SetPoint( "LEFT", self.navigate, "RIGHT", 6, 0 );

     self.abandon = UI:Button( frame, "Abandon Quest", 118, function() QA.Data:Abandon( self.selectedID ); end );
     self.abandon:SetPoint( "BOTTOMLEFT", 14, 12 );

     self.share = UI:Button( frame, "Share Quest", 108, function() QA.Data:Share( self.selectedID ); end );
     self.share:SetPoint( "LEFT", self.abandon, "RIGHT", 6, 0 );

     local exit = UI:Button( frame, "Exit", 74, function() frame:Hide(); end );
     exit:SetPoint( "BOTTOMRIGHT", -14, 12 );

     local settings = UI:Button( frame, "Options", 86, function() QA.Settings:Toggle(); end );
     settings:SetPoint( "RIGHT", exit, "LEFT", -6, 0 );

     self:Layout();
     self.details:HookScript( "OnSizeChanged", function() self:LayoutDetails(); end );
     UI:Resizable( frame, 640, 420, function() self:Render(); end );
     frame:SetScript( "OnShow", function()
          if ( QA.Settings and QA.Settings.frame ) then QA.Settings.frame:Hide(); end
          self:Render();
     end );
     QA:On( "QUESTSENTINEL_DATA_CHANGED", "Log", function() self:Render(); end );
     QA:On( "QUESTSENTINEL_PROGRESSION_CHANGED", "Log", function() self:Render(); end );
     QA:On( "GET_ITEM_INFO_RECEIVED", "Log", function() self:Render(); end );
     QA:On( "QUESTSENTINEL_TIMERS_CHANGED", "Log", function()
          if ( self.frame:IsShown() and self.tab == "active" ) then
               self.timerText:SetText( self.selectedRecord and PaperText( QA.Timers:Text( self.selectedRecord.id ) ) or "" );
               self:LayoutDetails();
          end
     end );
     QA:On( "QUESTSENTINEL_SETTINGS_CHANGED", "Log", function()
          frame:SetScale( QA.db.scale );
          if ( not QA.db.log ) then frame:Hide(); end
     end );
end

function Log:Toggle()
    self.frame:SetShown(not self.frame:IsShown());
end
