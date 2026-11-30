local _, ns = ...
local texturePrefix = "Interface\\AddOns\\GrindingForever\\Media\\DungeonMap"

local registry
local function getArt(floor)
    if not registry then
        local manifest = ns.ClientDungeonMapArt
        local maps = ns.BundledDungeonMaps
        if not manifest or not maps then return end
        local ok, _, build = pcall(GetBuildInfo)
        registry = {}
        if ok and tonumber(build) == manifest.build then
            -- Use each registration's table identity. Upper and Lower Spire
            -- share filenames but have separate, deliberately different views.
            for name, floors in pairs(manifest.byFloor) do
                local current = maps[name]
                for index, art in pairs(floors) do
                    local registered = current and current[index]
                    if registered and registered.file == art.file then
                        registry[registered] = art
                    end
                end
            end
        end
    end
    return registry[floor]
end

function ns.ClearClientDungeonMap(parent)
    local state = parent.gfClientDungeonMap
    if not state then return end
    for i = 1, state.visible do state.tiles[i]:Hide() end
    state.visible = 0
    state.art = nil
end

local function drawNative(parent, anchor, art, layer)
    local width, height = anchor:GetWidth(), anchor:GetHeight()
    if width <= 0 or height <= 0 then return false end
    local state = parent.gfClientDungeonMap
    if not state then
        state = { tiles = {}, visible = 0 }
        parent.gfClientDungeonMap = state
    end
    if state.art == art and state.anchor == anchor
        and state.width == width and state.height == height then return true end

    for i, piece in ipairs(art.tiles) do
        local id, x, y, w, h, u0, u1, v0, v1 = unpack(piece)
        local tile = state.tiles[i]
        if not tile then
            tile = parent:CreateTexture(nil, layer)
            tile:Hide()
            state.tiles[i] = tile
        end
        if tile.gfClientFileID ~= id then
            local ok, loaded = pcall(tile.SetTexture, tile, id)
            if not ok or loaded == false then
                tile.gfClientFileID = nil
                return false
            end
            tile.gfClientFileID = id
        end
        tile:ClearAllPoints()
        tile:SetPoint("TOPLEFT", anchor, "TOPLEFT", x * width, -y * height)
        tile:SetSize(w * width, h * height)
        tile:SetTexCoord(u0, u1, v0, v1)
    end
    for i = #art.tiles + 1, state.visible do state.tiles[i]:Hide() end
    for i = 1, #art.tiles do state.tiles[i]:Show() end
    state.visible = #art.tiles
    state.art, state.anchor, state.width, state.height = art, anchor, width, height
    anchor:SetTexture(nil)
    anchor.gfBundledDungeonFloor = nil
    return true
end

function ns.DrawDungeonFloorArt(parent, anchor, floor, layer)
    local art = getArt(floor)
    if art and drawNative(parent, anchor, art, layer or "BACKGROUND") then
        anchor:Show()
        return true
    end
    ns.ClearClientDungeonMap(parent)
    if anchor.gfBundledDungeonFloor ~= floor then
        anchor:SetTexture(texturePrefix .. floor.file)
        anchor:SetTexCoord(floor.u0, floor.u1, floor.v0, floor.v1)
        anchor.gfBundledDungeonFloor = floor
    end
    anchor:Show()
    return false
end
