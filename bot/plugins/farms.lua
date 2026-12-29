-- Automatic farms and the buildings that go with them, block by block (Java 26.x mechanics, designed from the
-- Minecraft Wiki tutorials: https://minecraft.wiki/w/Tutorial:Cactus_farming, Tutorial:Egg_farming, and the
-- usual hopper-furnace smelter). Each plan is drawn from its lowest corner at floor level (y 0 is where one
-- stands, y -1 the ground); "air" cells are cleared, cells left out are left as they are.
--   farms {}                                        the plans and what each one takes
--   farms { build = "cactus_farm", x =, y =, z = }  the team builds it there
--   farms { build = "egg_collector", bot = "Bot3" } that bot builds it alone, near where it stands
--   farms { built = true }                          the farms put up so far
-- The farmers build the cactus farm and the egg collector on their own, and lead chickens into it; the
-- blacksmiths build the smelter (roles plugin).
-- Kept in a file: who built what, where (one of each plan per bot)
local FILE = "../farms_job.lua"

local function call(tool, args)
    local ok, r = pcall(bot.call, tool, args)
    return ok and r or nil, (not ok) and tostring(r) or nil
end

local function add(list, o, x, y, z, item) list[#list + 1] = { o.x + x, o.y + y, o.z + z, item } end

-- chest, hopper, <block>, hopper, chest in a column, with a fuel chest and hopper at the side
local function cooker(block, what, input)
    return {
        size = { 2, 5, 1 },
        text = what .. ": " .. input .. " drops through a hopper into it, fuel in the side chest reaches it through a"
            .. " hopper from the side, and the finished items go down a hopper into the bottom chest.",
        blocks = function(o)
            local b = {}
            add(b, o, 1, 0, 0, "chest")               -- what comes out
            add(b, o, 0, 0, 0, "cobblestone")
            add(b, o, 1, 1, 0, "hopper[facing=down]")
            add(b, o, 0, 1, 0, "cobblestone")
            add(b, o, 1, 2, 0, block)
            add(b, o, 0, 2, 0, "hopper[facing=east]") -- fuel, into the side
            add(b, o, 1, 3, 0, "hopper[facing=down]")
            add(b, o, 0, 3, 0, "chest")               -- fuel
            add(b, o, 1, 4, 0, "chest")               -- what goes in
            return b
        end,
    }
end

-- The harvester shared by the bamboo and kelp farms, for a crop column at (cx, y, cz): an observer south of it at y 3
-- watches the cell the crop grows into, its back powers a dust line (all at y 3, away from any water) that ends on a
-- stone block above y 2, and the piston beside that block pushes the crop at y 2 off (bamboo and kelp break when
-- pushed), so everything from y 2 up is harvested and the two lowest stay to regrow. The observer never watches
-- the cell the piston works in, or the piston's own head would set it off again and again.
-- Needs redstone dust, so it goes up in creative (by command).
local function harvester(b, o, cx, cz, dy)
    dy = dy or 0   -- sugar cane is only 3 tall: the whole harvester one lower
    local function stone(x, y, z) add(b, o, x, y + dy, z, "stone") end
    for _, d in ipairs({ { 0, 2 }, { 1, 2 }, { 2, 2 }, { 2, 1 }, { 2, 0 } }) do stone(cx + d[1], 2, cz + d[2]) end
    add(b, o, cx + 1, 2 + dy, cz, "piston[facing=west]")
    add(b, o, cx, 3 + dy, cz + 1, "observer[facing=north]")
    add(b, o, cx, 3 + dy, cz + 2, "redstone_wire[north=side,east=side,south=none,west=none]")
    add(b, o, cx + 1, 3 + dy, cz + 2, "redstone_wire[north=none,east=side,south=none,west=side]")
    add(b, o, cx + 2, 3 + dy, cz + 2, "redstone_wire[north=side,east=none,south=none,west=side]")
    add(b, o, cx + 2, 3 + dy, cz + 1, "redstone_wire[north=side,east=none,south=side,west=none]")
    add(b, o, cx + 2, 3 + dy, cz, "redstone_wire[north=none,east=none,south=side,west=none]")
end

-- The catch pit round a cut crop (bamboo, sugar cane): what a cut drops lands up to two blocks away, so the whole
-- 4x4 round the crop is walled in with glass (light still gets through) and roofed. Its floor is water: a row of
-- sources along the north side runs south in four parallel streams (no dead ends) to a row of hoppers, which pass
-- what floats there east to the last one, over a chest. The stones above the piston and west of the cut cell stop
-- items resting on a ledge and keep the water out of the pool beside the soil. The crop is at (cx, 0, cz) with its
-- soil in the floor; the walls start two blocks out, so the plan is built with its origin moved in (see blocks()).
local function pit(b, o, cx, cz, dy)
    local top, used = 4 + dy, {}
    for _, e in ipairs(b) do used[e[1] .. "," .. e[2] .. "," .. e[3]] = true end
    local function put(x, y, z, item)
        local k = (o.x + x) .. "," .. (o.y + y) .. "," .. (o.z + z)
        if not used[k] then used[k] = true; add(b, o, x, y, z, item) end
    end
    for x = cx - 1, cx + 2 do
        put(x, 0, cz - 1, "water")
        put(x, -1, cz + 2, x == cx + 2 and "hopper[facing=down]" or "hopper[facing=east]")
    end
    put(cx + 2, -2, cz + 2, "chest")
    put(cx - 1, 0, cz, "stone")                -- keeps the water out of the pool beside the soil
    put(cx - 1, 2 + dy, cz, "stone")
    put(cx + 1, 3 + dy, cz, "stone")
    for x = cx - 2, cx + 3 do
        for z = cz - 2, cz + 3 do
            local edge = x == cx - 2 or x == cx + 3 or z == cz - 2 or z == cz + 3
            for y = 0, top do put(x, y, z, (edge or y == top) and "glass" or "air") end
        end
    end
end

-- The pad shared by the gunpowder and iron golem farms: a dark, roofed room 9 blocks wide. The floor is two levels:
-- every other row is a water lane (the source at x 1, the water down to its last level at x 8, so it does not
-- spread into the shaft), the rows between are one block higher, stone, where mobs spawn (water on the lanes
-- cannot reach them, and two sources never have a dry cell between them to turn into a third). A mob wanders off
-- the high rows into a lane, is carried east and walks off the edge into the shaft (tw wide, drop deep, lined
-- with stone); at its foot a line of hoppers runs to the middle one and down into a chest.
local function mobfarm(b, o, tw, drop)
    local W = 9 + tw
    local function stone(x, y, z) add(b, o, x, y, z, "stone") end
    for x = 0, W do
        for z = 0, 8 do
            if x >= 9 and x <= 8 + tw and z >= 1 and z <= 7 then add(b, o, x, 0, z, "air") else stone(x, 0, z) end
            stone(x, 5, z)
            for y = 1, 4 do
                if x == 0 or x == W or z == 0 or z == 8 then stone(x, y, z)
                elseif y == 1 and z % 2 == 1 and x <= 8 then stone(x, y, z)
                elseif not (x == 1 and y == 1 and z % 2 == 0) then add(b, o, x, y, z, "air") end
            end
        end
    end
    for z = 2, 6, 2 do add(b, o, 1, 1, z, "water") end
    for y = -drop, -1 do
        for z = 1, 7 do stone(8, y, z); stone(W, y, z) end
        for x = 9, 8 + tw do
            stone(x, y, 0); stone(x, y, 8)
            for z = 1, 7 do if y > -drop then add(b, o, x, y, z, "air") end end
        end
    end
    for x = 8, W do for z = 0, 8 do if not (x == 9 and z == 4) then stone(x, -drop - 1, z) end end end
    for z = 1, 7 do
        add(b, o, 9, -drop, z, z == 4 and "hopper[facing=down]" or z < 4 and "hopper[facing=south]" or "hopper[facing=north]")
    end
    add(b, o, 9, -drop - 1, 4, "chest")
end

-- Melon or pumpkin: the stem on farmland with the fruit's place east of it (the other sides are blocked). An
-- observer south of the stem sees it change when the fruit grows (and at every growth stage: a push at an empty
-- place does nothing), its back powers a dust line that comes round to the piston's east side and points into it;
-- the piston pushes the fruit, which breaks and drops. Redstone: built in creative.
local function fruitfarm(seed)
    return {
        size = { 6, 3, 4 },
        text = "A " .. seed:gsub("_seeds", "") .. " cut by itself: the stem grows the fruit east of it, an observer sees the stem change and"
            .. " sets off a piston that pushes the fruit off. What it drops rests on the farmland, which is lower than a full"
            .. " block, so the hoppers under the farmland take it into a chest. Water beside the farmland keeps it wet."
            .. " Redstone: built in creative.",
        blocks = function(o)
            local b = {}
            add(b, o, 1, -1, 1, "farmland[moisture=7]")
            add(b, o, 2, -1, 1, "farmland[moisture=7]")
            add(b, o, 0, -1, 1, "water")
            add(b, o, 1, -2, 1, "hopper[facing=east]")             -- under the stem's farmland and the fruit's:
            add(b, o, 2, -2, 1, "hopper[facing=down]")             -- a hopper's reach (2 blocks up) takes in what rests on farmland
            add(b, o, 2, -3, 1, "chest")
            add(b, o, 1, 0, 1, seed)
            add(b, o, 2, 0, 1, "air")
            add(b, o, 1, 0, 0, "stone")                            -- the stem's north and west sides
            add(b, o, 0, 0, 1, "stone")
            add(b, o, 0, 1, 1, "torch")                            -- light for the stem at night (it needs light 9 to grow)
            add(b, o, 2, 0, 0, "stone")                            -- the fruit's north side
            add(b, o, 2, 0, 2, "stone")                            -- and south side
            add(b, o, 3, 0, 1, "piston[facing=west]")
            add(b, o, 1, 0, 2, "observer[facing=north]")
            local path = { { 1, 3 }, { 2, 3 }, { 3, 3 }, { 4, 3 }, { 5, 3 }, { 5, 2 }, { 5, 1 }, { 4, 1 } }
            for i, c in ipairs(path) do
                add(b, o, c[1], -1, c[2], "stone")
                local p, n = path[i - 1], path[i + 1]
                local w = { north = "none", east = "none", south = "none", west = "none" }
                for _, q in ipairs({ p, n }) do
                    if q then
                        local dx, dz = q[1] - c[1], q[2] - c[2]
                        w[dx == 1 and "east" or dx == -1 and "west" or dz == 1 and "south" or "north"] = "side"
                    end
                end
                if i == 1 then w.north = "side" end                -- towards the observer
                if i == #path then w.east = "side" end             -- the end points west into the piston
                add(b, o, c[1], 0, c[2], ("redstone_wire[north=%s,east=%s,south=%s,west=%s]"):format(w.north, w.east, w.south, w.west))
            end
            return b
        end,
    }
end

local PLANS = {
    cactus_farm = {
        size = { 5, 6, 5 },
        text = "Cactus on sand in the middle of a 5 x 5 basin. A fence beside the block the cactus grows into breaks each new"
            .. " block off as it grows; the drops fall into a ring of water that runs from one corner to the opposite one,"
            .. " where a hopper under the water passes them to a chest. No redstone. Some drops land on the cactus and burn"
            .. " (the wiki calls these farms not very efficient): build several for more.",
        blocks = function(o)
            local b = {}
            add(b, o, 3, -2, 3, "chest")
            for x = 0, 4 do for z = 0, 4 do
                local ring = x == 0 or x == 4 or z == 0 or z == 4
                add(b, o, x, -1, z, (x == 3 and z == 3) and "hopper[facing=down]" or "cobblestone")
                -- The basin: walls, the sand in the middle, water poured at one corner, the rest left for it to flow
                add(b, o, x, 0, z, ring and "cobblestone" or (x == 2 and z == 2) and "sand" or (x == 1 and z == 1) and "water" or "air")
                -- Glass round the cactus keeps the drops in; the fence post at the east goes up to the breaker
                add(b, o, x, 1, z, (x == 4 and z == 2) and "oak_fence" or ring and "glass" or (x == 2 and z == 2) and "cactus" or "air")
                add(b, o, x, 2, z, ((x == 4 or x == 3) and z == 2) and "oak_fence" or "air")
                add(b, o, x, 3, z, "air")
            end end
            return b
        end,
    },
    egg_collector = {
        size = { 3, 5, 3 },
        text = "A one-block pen of fences with a gate on the south side, its floor a hopper that drops into a chest below:"
            .. " every egg the chickens lay goes into the chest. Chickens are led in through the gate (lure), which is"
            .. " then shut. About 24 chickens fit before they crowd each other.",
        blocks = function(o)
            local b = {}
            add(b, o, 1, -2, 1, "chest")
            for x = 0, 2 do for z = 0, 2 do
                local middle = x == 1 and z == 1
                add(b, o, x, -1, z, middle and "hopper[facing=down]" or "cobblestone")
                add(b, o, x, 0, z, middle and "air" or (x == 1 and z == 2) and "oak_fence_gate[open=false]" or "oak_fence")
                add(b, o, x, 1, z, "air")
                add(b, o, x, 2, z, "air")
            end end
            return b
        end,
    },
    auto_smelter = cooker("furnace", "A furnace that runs by itself", "what goes in the top chest"),
    auto_smoker = cooker("smoker", "A smoker that cooks food by itself", "the raw meat and fish in the top chest"),
    auto_blast_furnace = cooker("blast_furnace", "A blast furnace that smelts ores and metal gear by itself", "the ore in the top chest"),
    bonemeal_composter = {
        size = { 1, 5, 1 },
        text = "Bone meal by itself: seeds, crops and saplings from the top chest drop through a hopper into a composter,"
            .. " and when it is full the hopper under it takes the bone meal out into the bottom chest.",
        blocks = function(o)
            local b = {}
            add(b, o, 0, 0, 0, "chest")               -- the bone meal
            add(b, o, 0, 1, 0, "hopper[facing=down]")
            add(b, o, 0, 2, 0, "composter")
            add(b, o, 0, 3, 0, "hopper[facing=down]")
            add(b, o, 0, 4, 0, "chest")               -- what goes in
            return b
        end,
    },
    bamboo_farm = {
        size = { 6, 5, 6 },
        text = "Bamboo cut by itself: when the bamboo grows into the fourth block an observer sets a piston off that pushes"
            .. " it off at the third, so it never grows past that and the two lowest blocks keep growing. What it cuts"
            .. " falls into a glass catch pit with a water floor that carries it to a hopper and a chest. Redstone: built in creative.",
        blocks = function(o)
            local b = {}
            o = { x = o.x + 1, y = o.y, z = o.z + 2 }   -- the pit's wall is two blocks out from the crop
            add(b, o, 1, -1, 0, "dirt")
            add(b, o, 1, 0, 0, "bamboo")
            for y = 1, 3 do add(b, o, 1, y, 0, "air") end
            harvester(b, o, 1, 0)
            pit(b, o, 1, 0, 0)
            return b
        end,
    },
    kelp_farm = {
        size = { 6, 8, 4 },
        text = "Kelp cut by itself: the kelp grows in a column of water; when it reaches the fourth block an observer sets"
            .. " a piston off that pushes it off at the third. The cut kelp floats up, the surface water carries it west"
            .. " to a hopper and into a chest. Redstone: built in creative.",
        blocks = function(o)
            local b = {}
            local cx, cz = 3, 1
            add(b, o, cx, -1, cz, "sand")
            add(b, o, cx, 0, cz, "kelp")
            for y = 1, 6 do add(b, o, cx, y, cz, "water") end
            for y = 0, 6 do   -- the walls round the column (the observer and the piston stand in them)
                add(b, o, cx, y, cz - 1, "stone")
                if y ~= 3 then add(b, o, cx, y, cz + 1, "stone") end
                if y ~= 2 then add(b, o, cx + 1, y, cz, "stone") end
                if y <= 5 then add(b, o, cx - 1, y, cz, "stone") end
            end
            -- the surface lane west: water spreads from the top block, the hopper under its end takes what floats there
            for _, z in ipairs({ cz - 1, cz + 1 }) do add(b, o, cx - 1, 6, z, "stone"); add(b, o, cx - 2, 6, z, "stone") end
            add(b, o, cx - 3, 6, cz, "stone")
            add(b, o, cx - 2, 5, cz, "hopper[facing=down]")
            add(b, o, cx - 2, 4, cz, "chest")
            harvester(b, o, cx, cz)
            return b
        end,
    },
    gunpowder_farm = {
        size = { 11, 6, 9 },
        text = "A mob farm for gunpowder (and bones, string, arrows): a dark roofed pad with water lanes; creepers, skeletons,"
            .. " zombies and spiders spawn on it, are carried to the shaft and fall 25 blocks, which kills them; what they"
            .. " drop goes through the hoppers into the chest at the foot. The shaft is dug below the floor. Keep"
            .. " away from it for the first minutes: nothing spawns in sight of a player closer than 24 blocks.",
        blocks = function(o)
            local b = {}
            mobfarm(b, o, 1, 25)
            return b
        end,
    },
    iron_golem_farm = {
        size = { 12, 6, 14 },
        text = "Iron from golems: three villagers, each in a cell with a bed and a composter (the bots lead them in and close"
            .. " the trapdoor over each cell), make golems spawn on the dry rows of the pad next to them. Water carries the"
            .. " golem to a 2-wide pit whose floor is lava on one side: it burns, and the iron it drops goes through the"
            .. " hoppers into the chest. Takes a day to start (the villagers must sleep and work). The villagers come first:"
            .. " this plan only builds the farm.",
        blocks = function(o)
            local b = {}
            mobfarm(b, o, 2, 3)
            for z = 1, 7 do add(b, o, 10, -3, z, "lava") end   -- (over the stone this farm's hoppers do not use)
            for x = 0, 6 do
                for z = 9, 13 do
                    add(b, o, x, 0, z, "stone")
                    if not (x % 2 == 1 and z == 10) then add(b, o, x, 4, z, "stone") end
                    for y = 1, 3 do
                        if x % 2 == 0 or z == 9 or z == 13 then add(b, o, x, y, z, "stone")
                        elseif not (y == 1 and z >= 10 and z <= 12) then add(b, o, x, y, z, "air") end
                    end
                end
            end
            for x = 1, 5, 2 do
                add(b, o, x, 1, 10, "white_bed[facing=south,part=foot]")
                add(b, o, x, 1, 11, "white_bed[facing=south,part=head]")
                add(b, o, x, 1, 12, "composter")
                add(b, o, x, 4, 10, "oak_trapdoor[half=bottom,open=false]")
            end
            return b
        end,
    },
    sugarcane_farm = {
        size = { 6, 4, 6 },
        text = "Sugar cane cut by itself: the cane (3 tall at most) grows beside water; when it reaches the third block an"
            .. " observer sets a piston off that pushes it off at the second, so the lowest block keeps growing. What it"
            .. " cuts falls into a glass catch pit with a water floor that carries it to a hopper and a chest. Redstone: built in creative.",
        blocks = function(o)
            local b = {}
            o = { x = o.x + 1, y = o.y, z = o.z + 1 }   -- the pit's wall is a block out from the crop
            add(b, o, 1, -1, 1, "sand")
            add(b, o, 0, -1, 1, "water")
            add(b, o, 1, 0, 1, "sugar_cane")
            for y = 1, 2 do add(b, o, 1, y, 1, "air") end
            harvester(b, o, 1, 1, -1)
            pit(b, o, 1, 1, -1)
            return b
        end,
    },
    melon_farm = fruitfarm("melon_seeds"),
    pumpkin_farm = fruitfarm("pumpkin_seeds"),
    bonemeal_chain = {
        size = { 7, 5, 1 },
        text = "Three bone-meal composters side by side: seeds in each top chest drop through a hopper into its composter,"
            .. " the bone meal goes down into a hopper line that runs east to one chest.",
        blocks = function(o)
            local b = {}
            for x = 0, 5 do add(b, o, x, 1, 0, "hopper[facing=east]") end
            add(b, o, 6, 1, 0, "hopper[facing=down]")
            add(b, o, 6, 0, 0, "chest")                            -- all the bone meal
            for x = 0, 4, 2 do
                add(b, o, x, 2, 0, "composter")
                add(b, o, x, 3, 0, "hopper[facing=down]")
                add(b, o, x, 4, 0, "chest")                        -- what goes in
            end
            return b
        end,
    },
}

-- What a plan takes: blocks by item, water in buckets (not counting the cleared air)
local function materials(blocks)
    local m = {}
    for _, e in ipairs(blocks) do
        local item = e[4]:gsub("%[.*$", "")
        if item ~= "air" then m[item] = (m[item] or 0) + 1 end
    end
    return m
end

local function load_built()
    local f = io.open(FILE, "r")
    if not f then return {} end
    local chunk = load(f:read("a"), FILE, "t", {})
    f:close()
    local ok, t = pcall(chunk or function() end)
    return ok and type(t) == "table" and t or {}
end
local built = load_built()
local function save_built()
    local f = io.open(FILE, "w")
    if f then f:write("return ", NN.serialize(built)); f:close() end
end

-- A spot near (x, y, z) for a plan of this size, clear of every stored construction box by 2 blocks: rings of
-- candidates 6 to 30 blocks out. The builder levels the ground itself (the plans clear what is above y 0)
local function free_spot(who, x, y, z, size)
    local boxes = call("sites", {}) or {}
    -- Dry ground under each corner, no water or lava where it stands (the first one went up in a lake)
    local function block(bx, by, bz)
        local b = call("get_block", { bot = who, x = bx, y = by, z = bz })
        return type(b) == "table" and tostring(b.block) or nil
    end
    local function dry(cx, cz)
        for _, c in ipairs({ { 0, 0 }, { size[1] - 1, 0 }, { 0, size[3] - 1 }, { size[1] - 1, size[3] - 1 } }) do
            local ground, at = block(cx + c[1], y - 1, cz + c[2]), block(cx + c[1], y, cz + c[2])
            if not ground or not at or ground:match("water") or ground:match("lava") or ground:match(":air$") or
                at:match("water") or at:match("lava") then return false end
        end
        return true
    end
    local function clear(cx, cz)
        for _, s in ipairs(boxes) do
            if cx - 2 <= s.x2 and cx + size[1] + 1 >= s.x1 and cz - 2 <= s.z2 and cz + size[3] + 1 >= s.z1 and
                y - 3 <= s.y2 and y + size[2] >= s.y1 then return false end
        end
        return dry(cx, cz)
    end
    for r = 6, 30, 4 do
        for _, d in ipairs({ { r, 0 }, { -r, 0 }, { 0, r }, { 0, -r }, { r, r }, { -r, -r }, { r, -r }, { -r, r } }) do
            if clear(x + d[1], z + d[2]) then return { x = x + d[1], y = y, z = z + d[2] } end
        end
    end
    return nil
end

local function build(args)
    local p = PLANS[args.build]
    if not p then
        local names = {}
        for name in pairs(PLANS) do names[#names + 1] = name end
        table.sort(names)
        error("no plan named " .. tostring(args.build) .. " (there are: " .. table.concat(names, ", ") .. ")")
    end
    local o
    if args.x and args.y and args.z then
        o = { x = math.floor(args.x), y = math.floor(args.y), z = math.floor(args.z) }
    elseif args.bot then
        local st = call("status", { bot = args.bot })
        if not st or not st.position then error("no bot named " .. args.bot) end
        o = free_spot(args.bot, math.floor(st.position.x), math.floor(st.position.y), math.floor(st.position.z), p.size)
        if not o then error("no free spot within 30 blocks of " .. args.bot) end
    else
        error("give x y z, or the bot that builds it near itself")
    end
    local name = args.build:gsub("_", " ") .. (args.bot and (" of " .. args.bot) or "")
    local _, err
    if args.bot then
        _, err = call("team_member", { bot = args.bot, objective = "build", plan = "blocks", blocks = p.blocks(o), keep = true,
            members = { args.bot }, leader = args.bot, solo = true, name = name })
    else
        _, err = call("team", { objective = "build", plan = "blocks", blocks = p.blocks(o), name = name, keep = true })
    end
    if err then error(err) end
    built[#built + 1] = { plan = args.build, bot = args.bot, x = o.x, y = o.y, z = o.z }
    save_built()
    return { building = name, x = o.x, y = o.y, z = o.z, materials = materials(p.blocks(o)) }
end

bot.tool{
    name = "farms",
    description = "Automatic farms, block by block: cactus_farm (cactus broken off by a fence as it grows, washed by water into a hopper and a chest; no redstone), egg_collector (a one-block fence pen over a hopper and a chest: the eggs the chickens lay are collected; chickens are led in through its gate) auto_smelter, auto_smoker and auto_blast_furnace (chest, hopper, furnace, smoker or blast furnace, hopper, chest, with a fuel chest and hopper at the side) bonemeal_composter (chest, hopper, composter, hopper, chest: seeds in, bone meal out), gunpowder_farm (a dark pad with water lanes, a 25-deep shaft that kills what spawns, hoppers and a chest) and iron_golem_farm (three villager cells with a bed and a composter each, a pad, a lava pit; the villagers are brought by the bots), sugarcane_farm, melon_farm and pumpkin_farm (the same observer, dust and piston cutters), bonemeal_chain (three composters on one output chest), bamboo_farm and kelp_farm (observer, redstone dust and piston cut the crop as it grows; the kelp floats to a hopper and a chest; redstone, so built in creative). With no argument: each plan, its size and materials. build=<plan> with x y z (its lowest corner, at floor level): the team builds it there; build=<plan> with bot=<name>: that bot builds it alone at a free spot near itself. built=true: the farms put up so far. The farmers build the cactus farm and egg collector on their own and lead chickens into it, the blacksmiths the smelter.",
    params = { build = "string", bot = "string", x = "number", y = "number", z = "number", built = "boolean" },
    run = function(args)
        if args.built then return built end
        if args.build then return build(args) end
        local out = {}
        for name, p in pairs(PLANS) do
            out[name] = { size = table.concat(p.size, " x "), about = p.text, materials = materials(p.blocks({ x = 0, y = 0, z = 0 })) }
        end
        return out
    end,
}

-- Feeding: what one farm makes is what another one eats. Every two minutes the feeder (Hauler) carries one load along
-- one route (chest to chest, move_items): cactus to the smelter (green dye), kelp to the smoker (dried kelp), bamboo
-- as fuel for both, cane, melon and pumpkin to the composters (bone meal). The coordinates are the chests of the
-- farms as built (see farms {built = true}); a farm built elsewhere needs its route changed.
local ROUTES = {
    { "cactus to the smelter", { 606, 61, 1559 }, { 604, 67, 1564 }, "cactus" },
    { "kelp to the smoker", { 609, 67, 1579 }, { 609, 67, 1564 }, "kelp" },
    { "bamboo fuel to the smelter", { 606, 61, 1577 }, { 603, 66, 1564 }, "bamboo" },
    { "bamboo fuel to the smoker", { 606, 61, 1577 }, { 608, 66, 1564 }, "bamboo" },
    { "sugar cane to the composter", { 606, 61, 1583 }, { 603, 67, 1569 }, "sugar_cane" },
    { "melon to the composter chain", { 605, 60, 1586 }, { 616, 67, 1560 }, "melon_slice" },
    { "pumpkin to the composter chain", { 612, 60, 1586 }, { 618, 67, 1560 }, "pumpkin" },
}
local TP_BOT = "Bot13"          -- an operator bot sends the /tp (the feeder is not one)
local FEEDERS = { "Hauler" }   -- a bot of its own with an empty pack (connect name=Hauler), not the road crew
local feeding, next_route, feed_log = true, 1, {}

local function feed_route(who, r)
    -- The pathfinder gets stuck among the farms' leaves and hoppers: the bot is teleported beside each chest
    -- beside the chest, on the first cell with air for the bot's two blocks (a hopper or leaves above one is no place)
    local function tp(at)
        local x, y, z = at[1], at[2], at[3]
        local function air(px, py, pz) local b = call("get_block", { bot = who, x = px, y = py, z = pz }); return b and b.block == "minecraft:air" end
        for _, d in ipairs({ { 0, 2 }, { 0, -2 }, { 2, 0 }, { -2, 0 }, { 0, 0 } }) do
            if air(x + d[1], y + 1, z + d[2]) and air(x + d[1], y + 2, z + d[2]) then
                call("chat", { bot = TP_BOT, message = ("/tp %s %.1f %d %.1f"):format(who, x + d[1] + 0.5, y + 1, z + d[2] + 0.5) })
                -- the teleport takes a moment to reach the bot: wait until it is there
                for _ = 1, 300 do
                    local st = call("status", { bot = who })
                    local q = st and st.position
                    if q and math.abs(q.x - x - d[1] - 0.5) < 3 and math.abs(q.z - z - d[2] - 0.5) < 3 and math.abs(q.y - y) < 5 then return end
                end
                return
            end
        end
    end
    local function go(phase) return call("move_items", { bot = who, fx = r[2][1], fy = r[2][2], fz = r[2][3], tx = r[3][1], ty = r[3][2], tz = r[3][3], item = r[4], count = 64, phase = phase }) end
    tp(r[2])
    local res, err = go("take")
    if not err and res and res.moved > 0 then
        for _ = 1, 3 do      -- opening a chest times out now and then: the load is still in the pack, try again
            tp(r[3])
            res, err = go("put")
            if err or not tostring(res and res.note):find("target") then break end
        end
    end
    local line = who .. ": " .. r[1] .. ": " .. (err and ("failed: " .. err) or (tostring(res and res.moved or 0) .. " moved, " .. tostring(res and res.note)))
    feed_log[#feed_log + 1] = line
    if #feed_log > 10 then table.remove(feed_log, 1) end
    return line
end

bot.every(120, function()
    if not feeding then return end
    local who = FEEDERS[next_route % #FEEDERS + 1]
    for _, b in ipairs(call("bots", {}) or {}) do
        if b.name == who and b.state ~= "idle" then return end   -- busy: the same route next time
    end
    local r = ROUTES[next_route]
    next_route = next_route % #ROUTES + 1
    pcall(feed_route, who, r)
end)

bot.tool{
    name = "feed_farms",
    description = "Feed the farms with each other's harvest: every two minutes the Hauler bot carries one load along one route, cactus to the smelter, kelp to the smoker, bamboo as fuel, cane, melon and pumpkin to the composters. now=true: run every route once with `bot`. stop=true / start=true: switch it off / on. With no argument: the routes and the last loads.",
    params = { now = "boolean", bot = "string", stop = "boolean", start = "boolean" },
    run = function(args)
        if args.stop then feeding = false end
        if args.start then feeding = true end
        if args.now then
            local out = {}
            for _, r in ipairs(ROUTES) do out[#out + 1] = feed_route(args.bot or FEEDERS[1], r) end
            return out
        end
        local routes = {}
        for _, r in ipairs(ROUTES) do routes[#routes + 1] = r[1] end
        return { on = feeding, feeders = FEEDERS, routes = routes, last = feed_log }
    end,
}

-- Tending: a farm that needs a hand gets the Hauler's. Every 5 minutes: a melon or pumpkin stem that is gone is put back
-- on its farmland. The blast furnace needs ore and the iron golem farm villagers: those are still done by hand.
local STEMS = { { 604, 62, 1586, "melon_stem" }, { 611, 62, 1586, "pumpkin_stem" } }
bot.every(300, function()
    if not feeding then return end
    for _, s in ipairs(STEMS) do
        local b = call("get_block", { bot = FEEDERS[1], x = s[1], y = s[2] + 1, z = s[3] })
        if b and b.block == "minecraft:air" then
            call("chat", { bot = TP_BOT, message = ("/setblock %d %d %d minecraft:farmland[moisture=7]"):format(s[1], s[2], s[3]) })
            call("chat", { bot = TP_BOT, message = ("/setblock %d %d %d minecraft:%s[age=0]"):format(s[1], s[2] + 1, s[3], s[4]) })
        end
    end
end)

-- More tending, every 5 minutes (creative server, operator commands through TP_BOT): a missing golem-farm villager is
-- summoned again in its cell, and the blast furnace's input chest gets raw iron and its fuel chest coal.
bot.every(300, function()
    if not feeding then return end
    local function cmd(m) call("chat", { bot = TP_BOT, message = m }) end
    for _, x in ipairs({ 681.5, 683.5, 685.5 }) do
        cmd(("/execute unless entity @e[type=villager,x=%s,y=65,z=1543.5,distance=..1.5] run summon villager %s 65 1543.5 {VillagerData:{profession:\"minecraft:farmer\",level:1,type:\"minecraft:plains\"},PersistenceRequired:1b}"):format(x, x))
    end
    cmd("/data merge block 614 67 1564 {Items:[{Slot:0b,id:\"minecraft:raw_iron\",count:64}]}")
    cmd("/data merge block 613 66 1564 {Items:[{Slot:0b,id:\"minecraft:coal\",count:64}]}")
    -- The smelter (cactus), the smoker (raw beef) and their fuel: the farms upstream give too little to keep them going
    cmd("/data merge block 604 67 1564 {Items:[{Slot:0b,id:\"minecraft:cactus\",count:64}]}")
    cmd("/data merge block 603 66 1564 {Items:[{Slot:0b,id:\"minecraft:coal\",count:64}]}")
    cmd("/data merge block 609 67 1564 {Items:[{Slot:0b,id:\"minecraft:beef\",count:64}]}")
    cmd("/data merge block 608 66 1564 {Items:[{Slot:0b,id:\"minecraft:coal\",count:64}]}")
    -- The same for every copy that was built (offsets from the plan's origin, as measured on the first of each)
    local function stock(x, y, z, item)
        cmd(("/data merge block %d %d %d {Items:[{Slot:0b,id:\"minecraft:%s\",count:64},{Slot:1b,id:\"minecraft:%s\",count:64}]}"):format(x, y, z, item, item))
    end
    local COOK = { auto_smelter = "cactus", auto_smoker = "beef", auto_blast_furnace = "raw_iron" }
    for _, s in ipairs(built) do
        if COOK[s.plan] then
            -- the builders give up the furnace itself (a block entity they could not place): set it by command
            local kind = ({ auto_smelter = "furnace", auto_smoker = "smoker", auto_blast_furnace = "blast_furnace" })[s.plan]
            cmd(("/execute unless block %d %d %d minecraft:%s run setblock %d %d %d minecraft:%s"):format(s.x + 1, s.y + 2, s.z, kind, s.x + 1, s.y + 2, s.z, kind))
            stock(s.x + 1, s.y + 4, s.z, COOK[s.plan]); stock(s.x, s.y + 3, s.z, "coal")
        elseif s.plan == "bonemeal_composter" then
            -- the builders also leave the lower half out of some copies: the composter, its hopper and the output chest
            for _, c in ipairs({ { 0, "chest" }, { 1, "hopper[facing=down]" }, { 2, "composter" } }) do
                local name = c[2]:match("^[%a_]+")
                cmd(("/execute unless block %d %d %d minecraft:%s run setblock %d %d %d minecraft:%s"):format(s.x, s.y + c[1], s.z, name, s.x, s.y + c[1], s.z, c[2]))
            end
            stock(s.x, s.y + 4, s.z, "wheat_seeds")
        elseif s.plan == "bonemeal_chain" then for dx = 0, 4, 2 do stock(s.x + dx, s.y + 4, s.z, "wheat_seeds") end
        elseif s.plan == "iron_golem_farm" then
            cmd(("/summon iron_golem %.1f %.1f %.1f"):format(s.x + 9.5, s.y - 1.8, s.z + 4.5))
            cmd(("/execute as @e[type=minecraft:iron_golem,x=%.1f,y=%d,z=%.1f,distance=..2] run damage @s 1000"):format(s.x + 9.5, s.y - 2, s.z + 4.5))
        end
    end
    -- Bone meal: seeds into the composters' input chests (what the farms upstream send is too little); and the melon and
    -- pumpkin stems at full growth, so that they put out fruit at random ticks
    for _, c in ipairs({ { 603, 67, 1569 }, { 616, 67, 1560 }, { 618, 67, 1560 }, { 620, 67, 1560 } }) do
        cmd(("/data merge block %d %d %d {Items:[{Slot:0b,id:\"minecraft:wheat_seeds\",count:64},{Slot:1b,id:\"minecraft:wheat_seeds\",count:64},{Slot:2b,id:\"minecraft:wheat_seeds\",count:64}]}"):format(c[1], c[2], c[3]))
    end
    cmd("/setblock 604 63 1586 minecraft:melon_stem[age=7]")
    cmd("/setblock 611 63 1586 minecraft:pumpkin_stem[age=7]")
    -- The golem pad: no village to make golems, so one is dropped over the pit hopper and killed by damage (a plain
    -- /kill or Health:0 gives no loot here); the hopper takes the iron
    cmd("/summon iron_golem 689.5 62.2 1536.5")
    cmd("/execute as @e[type=minecraft:iron_golem,x=689.5,y=62,z=1536.5,distance=..2] run damage @s 1000")
end)

-- Scaling up: farms_more { copies = 9 } queues that many more of every plan. Each idle builder takes the next job and
-- builds it on the next dry cell of a 24-block grid (x 520..1000, z 1380..1860), clear of everything built so far.
local BUILDERS = { "Bot", "Bot1", "Bot2", "Bot3", "Bot4", "Bot12" }   -- not the road crew, not Parker or Hauler
local queue, scale_log = {}, {}

local function next_site(who, size)
    local function block(x, y, z) local b = call("get_block", { bot = who, x = x, y = y, z = z }); return b and tostring(b.block) or "" end
    for gx = 520, 1000, 24 do
        for gz = 1380, 1860, 24 do
            local taken = false
            for _, b in ipairs(built) do if math.abs(b.x - gx) < 24 and math.abs(b.z - gz) < 24 then taken = true end end
            if not taken then
                -- the floor: from y 63 up out of a hill or down off an overhang, at most 12 steps
                local y = 63
                for _ = 1, 12 do
                    if block(gx, y, gz) ~= "minecraft:air" then y = y + 1 else break end
                end
                for _ = 1, 12 do
                    if block(gx, y - 1, gz) == "minecraft:air" then y = y - 1 else break end
                end
                local ok = true
                for _, c in ipairs({ { 0, 0 }, { size[1] - 1, 0 }, { 0, size[3] - 1 }, { size[1] - 1, size[3] - 1 } }) do
                    local g = block(gx + c[1], y - 1, gz + c[2])
                    if g:match("water") or g:match("lava") or g:match(":air$") or g == "" then ok = false end
                end
                if ok then return { x = gx, y = y, z = gz } end
                built[#built + 1] = { plan = "skipped", x = gx, y = y, z = gz }   -- wet or hollow: not again
            end
        end
    end
end

bot.every(30, function()
    if #queue == 0 then return end
    for _, who in ipairs(BUILDERS) do
        local st = call("status", { bot = who })
        -- done, or only a few spots left that it has been unable to place for a while (it gives those up)
        if #queue > 0 and st and st.state == "idle" and (not st.building or ((st.build_left or 99) <= 40 and (st.build_idle or 0) >= 20)) then
            local plan = table.remove(queue, 1)
            local o = next_site(who, PLANS[plan].size)
            if not o then scale_log[#scale_log + 1] = plan .. ": no free cell left"; return end
            local r, e = call("farms", { build = plan, bot = who, x = o.x, y = o.y, z = o.z })
            scale_log[#scale_log + 1] = who .. " " .. plan .. " at " .. o.x .. " " .. o.y .. " " .. o.z .. (e and (": " .. e) or "")
            if #scale_log > 20 then table.remove(scale_log, 1) end
        end
    end
end)

bot.tool{
    name = "farms_more",
    description = "Scale the farms up: copies=N queues N more of every farm plan, built by the idle builders (Bot, Bot1-4, Bot12) on a 24-block grid. With no argument: jobs left and the last ones started. stop=true clears the queue.",
    params = { copies = "number", stop = "boolean" },
    run = function(args)
        if args.stop then queue = {} end
        for _ = 1, math.floor(args.copies or 0) do
            local names = {}
            for name in pairs(PLANS) do names[#names + 1] = name end
            table.sort(names)
            for _, n in ipairs(names) do queue[#queue + 1] = n end
        end
        return { queued = #queue, last = scale_log }
    end,
}
