-- Wild: Buy missing vendor stock for exact item IDs
local ADDON_NAME, Wild = ...

local CONFIRMATION_TIMEOUT = 5
local MAX_PURCHASES = 50
local frame = CreateFrame("Frame")
local active
local advancing, advanceRequested

function Wild.GetRestockTargets()
    local targets, order = {}, {}
    for _, intent in ipairs(Wild.db and Wild.db.intents or {}) do
        if intent.action == "restock" and intent.enabled ~= false and Wild.ValidateIntent(intent)
            and Wild.IntentMatchesActor(intent) then
            local itemID = intent.itemID
            if not targets[itemID] then order[#order + 1] = itemID end
            targets[itemID] = math.max(targets[itemID] or 0, intent.count)
        end
    end
    return targets, order
end

local function PurchaseQuantity(index, info, missing, money)
    if not info or not info.stackCount or info.stackCount <= 0 then
        return nil, "the vendor's item data is not available"
    end
    if info.hasExtendedCost or info.currencyID or not info.price or info.price <= 0 then
        return nil, "this offer is not gold-only"
    end
    if not MERCHANT_HIGH_PRICE_COST or info.price >= MERCHANT_HIGH_PRICE_COST then
        return nil, "this offer needs a purchase confirmation"
    end
    if info.numAvailable == 0 then return nil, "the vendor is out of stock" end
    if not info.isPurchasable then return nil, "this item is not available to buy" end
    if money < info.price then return nil, "you do not have enough gold" end
    if missing < info.stackCount then return nil, "a full vendor pack would exceed the bag target" end
    local maximum = GetMerchantItemMaxStack(index) or 0
    if info.numAvailable >= 0 then maximum = math.min(maximum, info.numAvailable) end
    if maximum < info.stackCount then return nil, "the vendor cannot sell a full pack" end
    local packs = math.min(math.floor(math.min(maximum, missing) / info.stackCount), math.floor(money / info.price))
    return packs * info.stackCount
end

local function FindPurchase(itemID, missing, money, numOffers)
    local blockedReason, blockedLink
    for index = 1, numOffers do
        if GetMerchantItemID(index) == itemID then
            local info = C_MerchantFrame.GetItemInfo(index)
            local quantity, reason = PurchaseQuantity(index, info, missing, money)
            local link = GetMerchantItemLink(index)
            if quantity then
                return {
                    index = index, itemID = itemID, link = link, count = quantity,
                    packSize = info.stackCount, packPrice = info.price, confirmed = 0,
                }
            end
            if not blockedReason then blockedReason, blockedLink = reason, link end
        end
    end
    return nil, blockedReason, blockedLink
end

local function CollectPurchase(run)
    local request = run.pending
    local spent = request.moneyBefore - GetMoney()
    if spent <= 0 or spent % request.packPrice ~= 0 then return false end
    local counts = Wild.CapturePlayerItemCounts(true)
    local packsReceived = math.floor(((counts[request.itemID] or 0) - request.bagBefore) / request.packSize)
    local packsPaid = spent / request.packPrice
    local total = math.min(request.count, math.min(packsReceived, packsPaid) * request.packSize)
    local count = total - request.confirmed
    if count > 0 then
        request.confirmed = total
        local result = {
            key = request.link or request.itemID, itemID = request.itemID, link = request.link,
            count = count, copper = count / request.packSize * request.packPrice,
            source = "vendor", target = "bags",
        }
        Wild.LogAction("Vendor", "buy", result)
        Wild.MergeItemActionEntries(run.results, { result })
    end
    return request.confirmed == request.count
end

local function FinishRestock(run)
    active = nil
    frame:UnregisterAllEvents()
    if run.pending then run.pending.timer:Cancel() end
    for _, result in ipairs(run.results) do
        Wild.Print("|cff00ccffWild:|r " .. Wild.FormatActionResult("buy", result))
    end
end

local function WarnPurchase(itemID, link, count, reason, status, message)
    Wild.Warn("Vendor", (link or ("Item " .. itemID)) .. ": " .. message .. ".", {
        action = "buy", itemID = itemID, link = link, unconfirmedCount = count,
        source = "vendor", target = "bags", status = status, reason = reason,
    })
end

local function StopUnconfirmed(run)
    local request = run.pending
    if request and not CollectPurchase(run) then
        WarnPurchase(request.itemID, request.link, request.count - request.confirmed, "purchase_not_confirmed",
            "unconfirmed", "purchase not confirmed; restock stopped")
    end
    FinishRestock(run)
end

local function RestockPass(run)
    if run.pending then
        if not run.pending.observedBagUpdate or not CollectPurchase(run) then return end
        run.pending.timer:Cancel()
        run.pending = nil
    end
    if run.visit.closed or not MerchantFrame or not MerchantFrame:IsShown() or MerchantFrame.selectedTab ~= 1 then
        FinishRestock(run)
        return
    end
    local targets, order = Wild.GetRestockTargets()
    if #order == 0 then FinishRestock(run); return end
    if GetCursorInfo() or InCombatLockdown() then
        Wild.Warn("Vendor", "Restock stopped. Clear the cursor and open the vendor again out of combat.")
        FinishRestock(run)
        return
    end
    local numOffers = GetMerchantNumItems()
    if numOffers == 0 then
        if run.requests > 0 then FinishRestock(run) end
        return
    end
    local counts = Wild.CapturePlayerItemCounts(true)
    local money = GetMoney()
    for _, itemID in ipairs(order) do
        local before = counts[itemID] or 0
        local missing = targets[itemID] - before
        if missing > 0 and not run.skipped[itemID] then
            local request, reason, link = FindPurchase(itemID, missing, money, numOffers)
            if request then
                if run.requests >= MAX_PURCHASES then
                    Wild.Warn("Vendor", ("Restock stopped after %d purchase requests."):format(MAX_PURCHASES))
                    FinishRestock(run)
                    return
                end
                run.requests = run.requests + 1
                request.bagBefore, request.moneyBefore = before, money
                run.pending = request
                request.timer = C_Timer.NewTimer(CONFIRMATION_TIMEOUT, function()
                    if active == run and run.pending == request then StopUnconfirmed(run) end
                end)
                BuyMerchantItem(request.index, request.count)
                return
            end
            if reason then
                WarnPurchase(itemID, link, missing, "purchase_skipped", "skipped", reason)
            end
            run.skipped[itemID] = true
        end
    end
    FinishRestock(run)
end

local function AdvanceRestock()
    if advancing then advanceRequested = true; return end
    advancing = true
    -- A purchase can fire bag and money events before the API call returns.
    local ok, err = pcall(function()
        repeat
            advanceRequested = false
            if active then RestockPass(active) end
        until not advanceRequested
    end)
    advancing = false
    if not ok then error(err, 0) end
end

function Wild.StartVendorRestock(visit)
    if active or visit.closed or visit.bypassed or visit.restockStarted then return end
    local targets = Wild.GetRestockTargets()
    if not next(targets) then return end
    visit.restockStarted = true
    active = { visit = visit, results = {}, skipped = {}, requests = 0 }
    for _, event in ipairs({
        "BAG_UPDATE_DELAYED", "PLAYER_MONEY", "MERCHANT_UPDATE", "UI_ERROR_MESSAGE", "PLAYER_LEAVING_WORLD",
    }) do
        frame:RegisterEvent(event)
    end
    AdvanceRestock()
end

function Wild.CloseVendorRestock()
    if active then AdvanceRestock() end
end

frame:SetScript("OnEvent", function(_, event, ...)
    if not active then return end
    if event == "UI_ERROR_MESSAGE" then
        if active.pending then Wild.LogClientError("Vendor", ...) end
    elseif event == "PLAYER_LEAVING_WORLD" then
        StopUnconfirmed(active)
    else
        if event == "BAG_UPDATE_DELAYED" and active.pending then active.pending.observedBagUpdate = true end
        AdvanceRestock()
    end
end)
