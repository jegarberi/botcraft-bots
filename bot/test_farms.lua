-- Offline check of plugins/farms.lua: the farms' mechanics hold in the plans (lua5.4 test_farms.lua)
local tools = {}
bot = { call = function() return {} end, tool = function(t) tools[t.name] = t end, every = function() end }
NN = { serialize = function() return "{}" end }
dofile((arg[0]:match("^(.*)/") or ".") .. "/plugins/farms.lua")
local farms = tools.farms
assert(farms, "no farms tool")

local list = farms.run({})
local function at(blocks)
    local m = {}
    for _, e in ipairs(blocks) do m[e[1] .. "," .. e[2] .. "," .. e[3]] = e[4] end
    return function(x, y, z) return m[x .. "," .. y .. "," .. z] end
end
local PLANS
for i = 1, math.huge do
    local name, v = debug.getupvalue(farms.run, i)
    if not name then break end
    if name == "PLANS" then PLANS = v end
end
if not PLANS then
    -- reached through build()
    for i = 1, math.huge do
        local name, v = debug.getupvalue(farms.run, i)
        if not name then break end
        if name == "build" then
            for j = 1, math.huge do
                local n2, v2 = debug.getupvalue(v, j)
                if not n2 then break end
                if n2 == "PLANS" then PLANS = v2 end
            end
        end
    end
end
assert(PLANS, "PLANS not found")
local O = { x = 0, y = 0, z = 0 }

-- Cactus farm: cactus on sand, nothing solid beside it, a fence beside the cell it grows into, water over the hopper's ring
do
    local b = at(PLANS.cactus_farm.blocks(O))
    assert(b(2, 1, 2) == "cactus" and b(2, 0, 2) == "sand")
    for _, d in ipairs({ { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }) do
        assert(b(2 + d[1], 1, 2 + d[2]) == "air", "a block beside the cactus")
    end
    assert(b(2, 2, 2) == "air", "the cactus can't grow")
    local breakers = 0
    for _, d in ipairs({ { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }) do
        if tostring(b(2 + d[1], 2, 2 + d[2])):match("fence") then breakers = breakers + 1 end
    end
    assert(breakers == 1, "one fence beside the growth cell")
    assert(b(3, -1, 3) == "hopper[facing=down]" and b(3, -2, 3) == "chest" and b(3, 0, 3) == "air")
    assert(b(1, 0, 1) == "water")
    -- Water reaches the hopper along both arms within 7 blocks
    assert(list.cactus_farm.materials.hopper == 1 and list.cactus_farm.materials.cactus == 1)
end

-- Egg collector: the pen's one cell is over a hopper into a chest, fenced in with a gate
do
    local b = at(PLANS.egg_collector.blocks(O))
    assert(b(1, 0, 1) == "air" and b(1, -1, 1) == "hopper[facing=down]" and b(1, -2, 1) == "chest")
    assert(b(1, 0, 2):match("fence_gate"))
    for _, p in ipairs({ { 0, 0 }, { 2, 0 }, { 0, 2 }, { 2, 2 }, { 1, 0 }, { 0, 1 }, { 2, 1 } }) do
        assert(b(p[1], 0, p[2]) == "oak_fence")
    end
end

-- Smelter, smoker, blast furnace: every hopper points into the cooker or a chest
for name, cooker in pairs({ auto_smelter = "furnace", auto_smoker = "smoker", auto_blast_furnace = "blast_furnace" }) do
    local b = at(PLANS[name].blocks(O))
    local ways = { down = { 0, -1, 0 }, east = { 1, 0, 0 }, west = { -1, 0, 0 }, north = { 0, 0, -1 }, south = { 0, 0, 1 } }
    local hoppers = 0
    for _, e in ipairs(PLANS[name].blocks(O)) do
        local facing = e[4]:match("^hopper%[facing=(%a+)%]")
        if facing then
            hoppers = hoppers + 1
            local w = ways[facing]
            local into = b(e[1] + w[1], e[2] + w[2], e[3] + w[3])
            assert(into == cooker or into == "chest", name .. ": hopper at " .. e[1] .. " " .. e[2] .. " points into " .. tostring(into))
        end
    end
    assert(hoppers == 3 and b(1, 2, 0) == cooker, name)
    assert(b(1, 3, 0) == "hopper[facing=down]" and b(1, 4, 0) == "chest", "input chest over the top hopper")
    assert(b(0, 3, 0) == "chest" and b(0, 2, 0) == "hopper[facing=east]", "fuel chest over the side hopper")
end

-- Composter: chest, hopper, composter, hopper, chest, top to bottom
do
    local b = at(PLANS.bonemeal_composter.blocks(O))
    assert(b(0, 4, 0) == "chest" and b(0, 3, 0) == "hopper[facing=down]" and b(0, 2, 0) == "composter"
        and b(0, 1, 0) == "hopper[facing=down]" and b(0, 0, 0) == "chest")
end

-- Bamboo and kelp: the observer watches the cell above the one the piston pushes, its back is the dust line, the
-- dust is one chain of neighbours on stone that ends on the block beside the piston
for name, c in pairs({ bamboo_farm = { "bamboo", 1, 0, 0 }, kelp_farm = { "kelp", 3, 1, 0 }, sugarcane_farm = { "sugar_cane", 1, 1, -1 } }) do
    local crop, cx, cz, dy = c[1], c[2], c[3], c[4]
    local list = PLANS[name].blocks(O)
    local b = at(list)
    if name ~= "kelp_farm" then   -- the catch pit shifts these two in (bamboo's crop is on its edge: two)
        local raw, sz = b, name == "bamboo_farm" and 2 or 1
        b = function(x, y, z) return raw(x + 1, y, z + sz) end
        local w0 = list
        list = {}
        for _, e in ipairs(w0) do list[#list + 1] = { e[1] - 1, e[2], e[3] - sz, e[4] } end
    end
    assert(b(cx, 0, cz) == crop, name)
    assert(b(cx, 3 + dy, cz + 1) == "observer[facing=north]", "observer faces the crop cell above the piston's (" .. name .. ")")
    assert(b(cx + 1, 2 + dy, cz) == "piston[facing=west]", "piston pushes the crop cell (" .. name .. ")")
    local wire = {}
    for _, e in ipairs(list) do
        if e[4]:match("^redstone_wire") then
            wire[#wire + 1] = { e[1] - O.x, e[2] - O.y, e[3] - O.z }
            assert(b(e[1] - O.x, e[2] - O.y - 1, e[3] - O.z) == "stone", name .. ": dust on stone")
        end
    end
    assert(#wire == 5 and wire[1][1] == cx and wire[1][3] == cz + 2, "the first dust is behind the observer (" .. name .. ")")
    for i = 2, #wire do
        assert(math.abs(wire[i][1] - wire[i - 1][1]) + math.abs(wire[i][3] - wire[i - 1][3]) == 1 and wire[i][2] == 3 + dy, "dust chain")
    end
    local last = wire[#wire]
    assert(last[1] == cx + 2 and last[3] == cz and b(last[1], 2 + dy, last[3]) == "stone", "the last dust powers the block beside the piston")
    assert(not b(cx, 2 + dy, cz):match("piston"))
end
-- The catch pit: glass all round and over the crop, a water source in one corner, the hopper over the chest in the other
for name, c in pairs({ bamboo_farm = { 4, 2 }, sugarcane_farm = { 3, 2 } }) do   -- roof height, crop z
    local b = at(PLANS[name].blocks(O))
    local top = c[1]
    for x = 0, 5 do for z = 0, 5 do
        assert(b(x, top, z) == "glass", name .. ": roof")
        if x == 0 or x == 5 or z == 0 or z == 5 then for y = 0, top do assert(b(x, y, z) == "glass", name .. ": wall") end end
    end end
    local src, east, down = 0, 0, 0
    for _, e in ipairs(PLANS[name].blocks(O)) do
        local x, y, z = e[1] - O.x, e[2] - O.y, e[3] - O.z
        if e[4] == "water" and y == 0 then src = src + 1 end
        if e[4] == "hopper[facing=east]" then east = east + 1; assert(b(x + 1, y, z):match("^hopper"), name .. ": the line runs east") end
        if e[4] == "hopper[facing=down]" then down = down + 1; assert(b(x, y - 1, z) == "chest", name .. ": the line ends over a chest") end
    end
    assert(src == 4 and east == 3 and down == 1, name .. ": four sources, a line of four hoppers")
end
-- Melon and pumpkin: the observer sees the stem, the dust ends pointing west into the piston beside the fruit's place
for _, name in ipairs({ "melon_farm", "pumpkin_farm" }) do
    local list = PLANS[name].blocks(O)
    local b = at(list)
    assert(b(1, 0, 1):match("_seeds$") and b(1, -1, 1):match("^farmland") and b(0, -1, 1) == "water", name)
    assert(b(1, 0, 2) == "observer[facing=north]" and b(3, 0, 1) == "piston[facing=west]" and b(2, 0, 1) == "air", name)
    assert(b(1, -2, 1) == "hopper[facing=east]" and b(2, -2, 1) == "hopper[facing=down]" and b(2, -3, 1) == "chest", name .. ": hoppers under the farmland")
    for _, w in ipairs({ { 1, 0, 0 }, { 0, 0, 1 }, { 2, 0, 0 }, { 2, 0, 2 } }) do assert(b(w[1], w[2], w[3]) == "stone", name .. ": the fruit has one way to grow") end
    local wire = {}
    for _, e in ipairs(list) do if e[4]:match("^redstone_wire") then wire[#wire + 1] = e end end
    assert(#wire == 8 and wire[1][1] - O.x == 1 and wire[1][3] - O.z == 3 and wire[8][1] - O.x == 4 and wire[8][3] - O.z == 1 and wire[8][4]:match("east=side"), name .. ": dust")
    for i = 2, 8 do assert(math.abs(wire[i][1] - wire[i - 1][1]) + math.abs(wire[i][3] - wire[i - 1][3]) == 1, name .. ": dust chain") end
end
-- Composter chain: the hopper line runs east to the chest, each composter drains into it
do
    local b = at(PLANS.bonemeal_chain.blocks(O))
    for x = 0, 5 do assert(b(x, 1, 0) == "hopper[facing=east]") end
    assert(b(6, 1, 0) == "hopper[facing=down]" and b(6, 0, 0) == "chest")
    for x = 0, 4, 2 do assert(b(x, 2, 0) == "composter" and b(x, 3, 0) == "hopper[facing=down]" and b(x, 4, 0) == "chest") end
end
do
    local b = at(PLANS.kelp_farm.blocks(O))
    for y = 1, 6 do assert(b(3, y, 1) == "water") end
    assert(b(1, 5, 1) == "hopper[facing=down]" and b(1, 4, 1) == "chest" and b(1, 6, 1) == nil, "the lane ends over the hopper")
    for _, w in ipairs({ { 2, 6, 0 }, { 2, 6, 2 }, { 1, 6, 0 }, { 1, 6, 2 }, { 0, 6, 1 } }) do assert(b(w[1], w[2], w[3]) == "stone", "lane wall") end
end

-- No plan lists a cell twice
for name, plan in pairs(PLANS) do
    local seen = {}
    for _, e in ipairs(plan.blocks(O)) do
        local k = e[1] .. "," .. e[2] .. "," .. e[3]
        assert(not seen[k], name .. " lists " .. k .. " twice")
        seen[k] = true
    end
end

-- Mob farms: the water stops one block short of the shaft, every hopper points into a hopper or the chest, the
-- shaft is open from the pad to the hoppers and the fall is long enough
for name, fall in pairs({ gunpowder_farm = 25, iron_golem_farm = 3 }) do
    local list = PLANS[name].blocks(O)
    local b = at(list)
    for z = 2, 6, 2 do
        assert(b(1, 1, z) == "water" and b(0, 1, z) == "stone", name .. ": water source")
        for x = 2, 8 do assert(b(x, 1, z) == "air" and b(x, 0, z) == "stone", name .. ": lane over stone") end
    end
    for z = 1, 7, 2 do   -- the dry rows: stone a block higher, so no water reaches them and no source forms between two
        for x = 1, 8 do assert(b(x, 1, z) == "stone" and b(x, 2, z) == "air" and b(x, 4, z) == "air", name .. ": dry rows") end
    end
    for z = 1, 7 do
        assert(b(9, 0, z) == "air" and b(9, 4, z) == "air", name .. ": shaft opens from the pad")
        for y = -fall + 1, 0 do assert(b(9, y, z) == "air", name .. ": open shaft") end
        assert(b(9, -fall, z):match("^hopper"), name .. ": hoppers at the foot")
    end
    assert(b(9, -fall, 4) == "hopper[facing=down]" and b(9, -fall - 1, 4) == "chest" and b(9, -fall, 3) == "hopper[facing=south]"
        and b(9, -fall, 5) == "hopper[facing=north]", name .. ": the line runs to the middle")
    assert(b(1, 5, 1) == "stone" and b(5, 5, 5) == "stone", name .. ": roofed, so dark")
end
do
    local b = at(PLANS.iron_golem_farm.blocks(O))
    for z = 1, 7 do assert(b(10, -3, z) == "lava" and b(10, -2, z) == "air" and b(10, -4, z) == "stone") end
    for x = 1, 5, 2 do
        assert(b(x, 1, 10) == "white_bed[facing=south,part=foot]" and b(x, 1, 11) == "white_bed[facing=south,part=head]")
        assert(b(x, 1, 12) == "composter" and b(x, 4, 10):match("trapdoor") and b(x - 1, 2, 11) == "stone" and b(x + 1, 2, 11) == "stone")
    end
end

print("farms: ok (" .. #PLANS.cactus_farm.blocks(O) .. ", " .. #PLANS.egg_collector.blocks(O) .. ", " .. #PLANS.auto_smelter.blocks(O) .. ", " .. #PLANS.bonemeal_composter.blocks(O) .. " blocks)")
