-- QuestSentinel — Angry Goose Inc. (AGI)
-- QuestVendor.lua: vendor prompts for verified item objectives; purchases require confirmation.
local _, QA = ...;
local Vendor = {};
QA:Register("Vendor", Vendor);

-- MARK: Only exact objective item IDs qualify; shared objectives use the largest deficit
function Vendor:Needed()
    local needed = {};
    for _, quest in ipairs(QA.Data.quests) do
        local rows, ready = QA.Progression:GetObjectives(quest.id);
        if ready then
            for _, row in ipairs(rows) do
                local id = QA:IsPublic(row.itemID) and QA:Number(row.itemID) or 0;
                if row.kind == "item" and id > 0 then
                    local target, done = QA:Number(row.numNeeded), QA:Number(row.numDone);
                    local counter = C_Item and C_Item.GetItemCount or GetItemCount;
                    local owned = counter and QA:Number(counter(id, false)) or 0;
                    local missing = math.max(0, target - math.max(done, owned));
                    needed[id] = math.max(needed[id] or 0, missing);
                end
            end
        end
    end
    -- MARK: Ordinary quest materials and verified prerequisite exchanges also qualify
    for id, target in pairs(QA.Items:Requirements()) do
        local counter = C_Item and C_Item.GetItemCount or GetItemCount;
        local owned = counter and QA:Number(counter(id, false)) or 0;
        if needed[id] == nil then needed[id] = math.max(0, target - owned); end
    end
    return needed;
end

function Vendor:Read(index, needed)
    if not GetMerchantItemLink then return; end
    local link = GetMerchantItemLink(index);
    local id = QA.Items:ItemID(link);
    if not id or not needed[id] or needed[id] <= 0 then return; end
    local info;
    if C_MerchantFrame and C_MerchantFrame.GetItemInfo then info = C_MerchantFrame.GetItemInfo(index);
    elseif GetMerchantItemInfo then
        local name, texture, price, stack, stock, usable, extended = GetMerchantItemInfo(index);
        info = { name = name, texture = texture, price = price, stackCount = stack,
            numAvailable = stock, isUsable = usable, hasExtendedCost = extended };
    end
    if not info or not QA:IsPublic(info.hasExtendedCost)
        or not QA:IsPublic(info.isPurchasable) or info.isPurchasable == false then return; end
    for _, key in ipairs({ "price", "stackCount", "numAvailable" }) do
        if not QA:IsPublic(info[key]) or type(info[key]) ~= "number" then return; end
    end
    local bundle = math.max(1, QA:Number(info.stackCount, 1));
    local stock = QA:Number(info.numAvailable, -1);
    local maximum = GetMerchantItemMaxStack and QA:Number(GetMerchantItemMaxStack(index), bundle) or bundle;
    if stock >= 0 then maximum = math.min(maximum, stock); end
    local quantity = math.min(math.ceil(needed[id] / bundle) * bundle, math.floor(maximum / bundle) * bundle);
    if quantity <= 0 then return; end
    return { index = index, id = id, link = link, name = QA:Text(info.name, link), quantity = quantity,
        price = QA:Number(info.price), bundle = bundle, cost = QA:Number(info.price) * quantity / bundle,
        extended = info.hasExtendedCost == true, session = self.session };
end

-- MARK: Revalidate the current vendor, price and deficit at the confirmation click
function Vendor:Buy(request)
    if not self.open or request.session ~= self.session or not QA.db.vendorPrompts or InCombatLockdown() then return; end
    local current = self:Read(request.index, self:Needed());
    if not current or current.extended or current.id ~= request.id or current.quantity ~= request.quantity or current.cost ~= request.cost then
        QA:Print("The offer or required quantity changed. Review the item in Blizzard's vendor window."); self:Scan(); return;
    end
    if GetMoney and GetMoney() < current.cost then QA:Print("Not enough money for these quest items."); return; end
    if BuyMerchantItem then BuyMerchantItem(current.index, current.quantity); end
end

-- MARK: Prompts use Blizzard's standard confirmation dialog, not a vendor replacement
function Vendor:Scan()
    if not self.open or self.prompt or not QA.db.vendorPrompts or InCombatLockdown() then return; end
    local needed = self:Needed();
    for index = 1, math.min(500, GetMerchantNumItems and QA:Number(GetMerchantNumItems()) or 0) do
        local offer = self:Read(index, needed);
        if offer and not self.seen[offer.id] then
            self.seen[offer.id] = true;
            if offer.extended then QA:Print("This vendor stocks " .. offer.link .. " for a quest. Review its item/currency cost in the vendor window.");
            elseif StaticPopup_Show then
                self.prompt = StaticPopup_Show("QUESTSENTINEL_VENDOR_BUY", offer.name .. " x " .. offer.quantity, QA.Rewards:Money(offer.cost), offer) ~= nil;
                return;
            end
        end
    end
end

function Vendor:Initialize()
    self.seen = {};
    if StaticPopupDialogs then
        StaticPopupDialogs.QUESTSENTINEL_VENDOR_BUY = { text = "This vendor stocks required quest items.\nBuy %s for %s?", button1 = BUY or "Buy", button2 = CANCEL or "Cancel",
            timeout = 0, whileDead = false, hideOnEscape = true,
            OnAccept = function(_, request) self.prompt = false; self:Buy(request); end,
            OnCancel = function() self.prompt = false; end };
    end
    QA:On("MERCHANT_SHOW", "Vendor", function()
        self.session = (self.session or 0) + 1; self.open, self.prompt, self.seen = true, false, {};
        C_Timer.After(0, function() self:Scan(); end);
    end);
    QA:On("MERCHANT_CLOSED", "Vendor", function()
        self.open, self.prompt = false, false;
        if StaticPopup_Hide then StaticPopup_Hide("QUESTSENTINEL_VENDOR_BUY"); end
    end);
    for _, event in ipairs({ "MERCHANT_UPDATE", "BAG_UPDATE_DELAYED", "QUESTSENTINEL_SETTINGS_CHANGED", "PLAYER_REGEN_ENABLED" }) do
        QA:On(event, "Vendor", function() if self.open then self:Scan(); end end);
    end
end
