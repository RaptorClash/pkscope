-- =============================================================================
-- Unit Tests for tool/pkscope_tracker.lua (Issue #140)
-- Compatible with Lua 5.1 / LuaJIT / Lua 5.3 / Lua 5.4
-- Run via: lua5.4 tool/test_pkscope_tracker.lua  OR  python tool/run_lua_tests.py
-- =============================================================================

_G._PKSCOPE_TEST_MODE = true
local tracker = dofile("tool/pkscope_tracker.lua")

local passed = 0
local failed = 0
local failures = {}

-- -----------------------------------------------------------------------------
-- Minimal Test Harness & Bitwise Helpers (independent of module under test)
-- -----------------------------------------------------------------------------
local bitlib = bit32 or bit

local function t_bxor(a, b)
  if bitlib and bitlib.bxor then return bitlib.bxor(a, b) % 0x100000000 end
  local res, p = 0, 1
  a, b = math.floor(a) % 0x100000000, math.floor(b) % 0x100000000
  while a > 0 or b > 0 do
    if (a % 2) ~= (b % 2) then res = res + p end
    a, b, p = math.floor(a / 2), math.floor(b / 2), p * 2
  end
  return res
end

local function t_band(a, b)
  if bitlib and bitlib.band then return bitlib.band(a, b) % 0x100000000 end
  local res, p = 0, 1
  a, b = math.floor(a) % 0x100000000, math.floor(b) % 0x100000000
  while a > 0 and b > 0 do
    if (a % 2 == 1) and (b % 2 == 1) then res = res + p end
    a, b, p = math.floor(a / 2), math.floor(b / 2), p * 2
  end
  return res
end

local function t_rshift(a, n)
  if bitlib and bitlib.rshift then return bitlib.rshift(a, n) % 0x100000000 end
  return math.floor((math.floor(a) % 0x100000000) / (2 ^ n))
end

local function t_mul32(a, b)
  a = math.floor(a) % 0x100000000
  b = math.floor(b) % 0x100000000
  local aLo = a % 65536
  local aHi = math.floor(a / 65536)
  local bLo = b % 65536
  local bHi = math.floor(b / 65536)
  local lo = aLo * bLo
  local mid = ((aHi * bLo) + (aLo * bHi)) % 65536
  return (lo + mid * 65536) % 0x100000000
end

local function t_nextPrng(seed)
  return (t_mul32(seed, 0x41C64E6D) + 0x6073) % 0x100000000
end

local function assertEqual(actual, expected, msg)
  if actual ~= expected then
    error(string.format("%s (expected=%s, actual=%s)", msg or "assertEqual failed", tostring(expected), tostring(actual)), 2)
  end
end

local function assertTrue(cond, msg)
  if not cond then
    error(msg or "assertTrue failed", 2)
  end
end

local function assertNil(val, msg)
  if val ~= nil then
    error(string.format("%s (expected=nil, actual=%s)", msg or "assertNil failed", tostring(val)), 2)
  end
end

local function runTest(name, fn)
  local ok, err = pcall(fn)
  if ok then
    passed = passed + 1
    print("  [PASS] " .. name)
  else
    failed = failed + 1
    table.insert(failures, { name = name, err = tostring(err) })
    print("  [FAIL] " .. name .. "\n         " .. tostring(err))
  end
end

-- -----------------------------------------------------------------------------
-- Sparse RAM Mock & HTTP Recorder
-- -----------------------------------------------------------------------------
local ram = {}
local readLog = {}
local posts = {}

local function resetMocks()
  ram = {}
  readLog = {}
  posts = {}

  if not tracker or type(tracker) ~= "table" then
    error("pkscope_tracker.lua did not export test table when _G._PKSCOPE_TEST_MODE = true")
  end

  tracker.CONFIG.CUSTOM_PROFILE = nil
  tracker.CONFIG.HUNT_ID = "hunt_test"
  tracker.CONFIG.DEX_ID = "dex_test"
  tracker.CONFIG.INSTANCE_ID = "emu_test"
  tracker.CONFIG.AUTO_MARK_CAUGHT = true
  tracker.CONFIG.AUTO_LOG_PHASE = true
  tracker.CONFIG.PUSH_FOCUS = true
  tracker.CONFIG.TARGET_SPECIES_ID = 0
  tracker.CONFIG.DEBOUNCE_FRAMES = 45

  tracker.EmuAdapter.frameCount = 0
  tracker.EmuAdapter.kind = "unknown"
  tracker.EmuAdapter.read8 = function(addr)
    table.insert(readLog, addr)
    return ram[addr] or 0
  end
  tracker.EmuAdapter.read16 = function(addr)
    local b0 = tracker.EmuAdapter.read8(addr)
    local b1 = tracker.EmuAdapter.read8(addr + 1)
    return b0 + b1 * 256
  end
  tracker.EmuAdapter.read32 = function(addr)
    local b0 = tracker.EmuAdapter.read8(addr)
    local b1 = tracker.EmuAdapter.read8(addr + 1)
    local b2 = tracker.EmuAdapter.read8(addr + 2)
    local b3 = tracker.EmuAdapter.read8(addr + 3)
    return b0 + b1 * 256 + b2 * 65536 + b3 * 16777216
  end
  tracker.EmuAdapter.httpPost = function(path, payload)
    table.insert(posts, { path = path, payload = payload })
    return true
  end
  tracker.EmuAdapter.log = function() end
  tracker.EmuAdapter.banner = function() end

  tracker.state.profile = nil
  tracker.state.lastSpecies = 0
  tracker.state.lastPid = 0
  tracker.state.lastPartyCount = -1
  tracker.state.lastBoxCount = nil
  tracker.state.lastPokedexOwned = nil
  tracker.state.lastEncounterFrame = -999
  tracker.state.lastBanner = ""
  tracker.state.activeBattleShiny = false
  tracker.state.activeBattleSpecies = 0
  tracker.state.activeWildBattle = false
  tracker.state.caughtThisBattle = false
  tracker.state.seenBattlePids = {}
  tracker.state.lastFocusSignature = ""
end

local function write8(addr, val)
  ram[addr] = val % 256
end

local function write16(addr, val)
  val = math.floor(val) % 65536
  ram[addr] = val % 256
  ram[addr + 1] = math.floor(val / 256)
end

local function write32(addr, val)
  val = math.floor(val) % 0x100000000
  for i = 0, 3 do
    ram[addr + i] = val % 256
    val = math.floor(val / 256)
  end
end

local function writeString(addr, s)
  for i = 1, #s do
    ram[addr + i - 1] = string.byte(s, i)
  end
end

local function readLoggedAny(fromAddr, toAddr)
  for _, a in ipairs(readLog) do
    if a >= fromAddr and a <= toAddr then
      return true
    end
  end
  return false
end

local function stepTicks(ticks)
  for _ = 1, ticks do
    for _ = 1, 10 do
      tracker.onFrame()
    end
  end
end

local function countPosts(path)
  local c = 0
  for _, p in ipairs(posts) do
    if p.path == path then c = c + 1 end
  end
  return c
end

local function lastPost(path)
  for i = #posts, 1, -1 do
    if posts[i].path == path then return posts[i] end
  end
  return nil
end

-- -----------------------------------------------------------------------------
-- Real Encrypted & Shuffled Gen 4 / Gen 5 .pkm Builder
-- -----------------------------------------------------------------------------
local BLOCK_A_SLOT = {
  [0]=0,[1]=0,[2]=0,[3]=0,[4]=0,[5]=0,
  [6]=1,[7]=1,[8]=2,[9]=3,[10]=2,[11]=3,
  [12]=1,[13]=1,[14]=2,[15]=3,[16]=2,[17]=3,
  [18]=1,[19]=1,[20]=2,[21]=3,[22]=2,[23]=3,
}

local function writeGen45Mon(baseAddr, opts)
  local pid = opts.pid
  local species = opts.species
  local tid = opts.tid or 12345
  local sid = opts.sid or 54321
  local heldItem = opts.heldItem or 0
  local corruptChecksum = opts.corruptChecksum or false
  local hp = opts.hp -- optional: if set, writes Gen 5 encrypted battle stats (0x88..0xDB)

  local shift = t_band(t_rshift(pid, 13), 31) % 24
  local blockASlot = BLOCK_A_SLOT[shift]

  local plain = {}
  for i = 0, 63 do
    -- Deterministic non-zero filler in other blocks to prove checksum & unshuffle really work
    plain[i] = ((i * 37 + 0x123) % 0xFFFF)
  end

  local aStart = blockASlot * 16
  plain[aStart + 0] = species
  plain[aStart + 1] = heldItem
  plain[aStart + 2] = tid
  plain[aStart + 3] = sid

  local checksum = 0
  for i = 0, 63 do
    checksum = (checksum + plain[i]) % 0x10000
  end

  local storedChecksum = checksum
  if corruptChecksum then
    storedChecksum = (checksum + 1) % 0x10000
  end

  write32(baseAddr, pid)
  write16(baseAddr + 4, 0)
  write16(baseAddr + 6, storedChecksum)

  local seed = checksum
  for i = 0, 63 do
    seed = t_nextPrng(seed)
    local enc = t_bxor(plain[i], t_rshift(seed, 16))
    write16(baseAddr + 8 + i * 2, enc)
  end

  if hp ~= nil then
    local bSeed = pid
    local hpWordIdx = math.floor((0x8E - 0x88) / 2) -- word 3
    for i = 0, 41 do
      bSeed = t_nextPrng(bSeed)
      local val = (i == hpWordIdx) and hp or ((i * 19 + 7) % 0xFFFF)
      write16(baseAddr + 0x88 + i * 2, t_bxor(val, t_rshift(bSeed, 16)))
    end
  end

  return blockASlot, checksum
end

local function writeGen3Mon(baseAddr, pid, otid, rawSpecies)
  local slot = BLOCK_A_SLOT[pid % 24]
  local key = t_bxor(pid, otid)
  write32(baseAddr, pid)
  write32(baseAddr + 4, otid)
  write32(baseAddr + 32 + slot * 12, t_bxor(rawSpecies, key))
end

local function setPokedexBit(baseAddr, species)
  local byteOffset = math.floor((species - 1) / 8)
  local bitMask = 2 ^ ((species - 1) % 8)
  local cur = ram[baseAddr + byteOffset] or 0
  if math.floor(cur / bitMask) % 2 == 0 then
    ram[baseAddr + byteOffset] = cur + bitMask
  end
end

-- =============================================================================
-- Test Suite
-- =============================================================================
print("Running PKScope Lua Tracker Unit Tests (Issue #140)...")

-- 1. Gen 4 & Gen 5 PRNG Decryption & Block Unshuffle
runTest("Gen 4 decrypts & unshuffles Block A across all 4 slot positions (0..3)", function()
  resetMocks()
  local cases = {
    { pid = 0x00000001, expectedSlot = 0, species = 493, tid = 1000, sid = 2000 }, -- shift 0 -> slot 0
    { pid = 0x0000C001, expectedSlot = 1, species = 390, tid = 1111, sid = 2222 }, -- shift 6 -> slot 1
    { pid = 0x00010001, expectedSlot = 2, species = 445, tid = 3333, sid = 4444 }, -- shift 8 -> slot 2
    { pid = 0x00012001, expectedSlot = 3, species = 150, tid = 5555, sid = 6666 }, -- shift 9 -> slot 3
  }
  for idx, c in ipairs(cases) do
    local addr = 0x02200000 + idx * 0x100
    local actualSlot = writeGen45Mon(addr, c)
    assertEqual(actualSlot, c.expectedSlot, "test vector block A slot mismatch")
    local mon = tracker.decryptGen45Mon(addr, 493, nil, nil)
    assertTrue(mon ~= nil, "decryptGen45Mon returned nil for slot " .. tostring(c.expectedSlot))
    assertEqual(mon.species, c.species, "species mismatch for slot " .. tostring(c.expectedSlot))
    assertEqual(mon.pid, c.pid, "pid mismatch")
    assertEqual(mon.otid, c.tid + c.sid * 65536, "otid mismatch")
  end
end)

runTest("Gen 4 LCRNG precision with high 32-bit PID (no Lua 5.1 double truncation)", function()
  resetMocks()
  -- High PID exercises full 32-bit arithmetic in mul32 / nextGen45Prng
  local pid = 0xFEDCBA98
  local tid, sid = 0x1234, 0xECAC -- shinyVal = (0x1234^0xECAC)^(0xBA98^0xFEDC) = 0xFE98 ^ 0x4444 -> compute exact shiny SID
  local pidXor = t_bxor(t_band(pid, 0xFFFF), t_rshift(pid, 16))
  sid = t_bxor(t_bxor(tid, pidXor), 3) -- shinyVal == 3 (< 8 -> shiny!)
  local addr = 0x02210000
  writeGen45Mon(addr, { pid = pid, species = 487, tid = tid, sid = sid })
  local mon = tracker.decryptGen45Mon(addr, 493, nil, nil)
  assertTrue(mon ~= nil, "expected valid decrypted Giratina")
  assertEqual(mon.species, 487, "species should be Giratina (#487)")
  assertEqual(mon.shiny, true, "expected shiny=true when shinyVal == 3")

  -- Non-shiny (shinyVal == 8)
  local nonShinySid = t_bxor(t_bxor(tid, pidXor), 8)
  writeGen45Mon(addr + 0x100, { pid = pid, species = 487, tid = tid, sid = nonShinySid })
  local mon2 = tracker.decryptGen45Mon(addr + 0x100, 493, nil, nil)
  assertTrue(mon2 ~= nil, "expected valid non-shiny mon")
  assertEqual(mon2.shiny, false, "expected shiny=false when shinyVal == 8")
end)

runTest("Gen 4 rejects corrupted checksum, pid==0, pid==0xFFFFFFFF, and out-of-range species", function()
  resetMocks()
  local addr = 0x02220000
  writeGen45Mon(addr, { pid = 0x00010005, species = 25, corruptChecksum = true })
  assertNil(tracker.decryptGen45Mon(addr, 493, nil, nil), "corrupted checksum must return nil")

  writeGen45Mon(addr + 0x100, { pid = 0, species = 25 })
  assertNil(tracker.decryptGen45Mon(addr + 0x100, 493, nil, nil), "pid=0 must return nil")

  write32(addr + 0x200, 0xFFFFFFFF)
  assertNil(tracker.decryptGen45Mon(addr + 0x200, 493, nil, nil), "pid=0xFFFFFFFF must return nil")

  writeGen45Mon(addr + 0x300, { pid = 0x00012005, species = 494 })
  assertNil(tracker.decryptGen45Mon(addr + 0x300, 493, nil, nil), "species 494 > Gen 4 max 493 must return nil")

  writeGen45Mon(addr + 0x400, { pid = 0x00012005, species = 0 })
  assertNil(tracker.decryptGen45Mon(addr + 0x400, 493, nil, nil), "species 0 must return nil")
end)

runTest("Gen 4 readSnapshot decrypts enemy via basePtr + enemyOffset", function()
  resetMocks()
  local prof = tracker.GAME_PROFILES["CPU"]
  local base = 0x02250000
  write32(prof.basePtr, base)
  write8(base + prof.partyOffset, 3)
  writeGen45Mon(base + prof.enemyOffset, { pid = 0x00012007, species = 447, tid = 1234, sid = 5678 })
  local snap = tracker.readSnapshot(prof)
  assertEqual(snap.species, 447, "Gen 4 snapshot should decrypt Riolu (#447)")
  assertEqual(snap.partyCount, 3, "Gen 4 partyCount mismatch")
  assertEqual(#snap.enemies, 1, "Gen 4 should expose 1 enemy")
end)

runTest("Gen 5 decrypts species, Block-A OTID, encrypted HP, and Rotation/Triple slots", function()
  resetMocks()
  local prof = tracker.GAME_PROFILES["IRB"]
  write8(prof.partyCountAddr, 2)
  write32(prof.tidAddr, 0x00010002)

  -- Slot 0: fainted (HP == 0), shiny via Block-A OTID (not tidAddr!)
  local pid0 = 0x0000C001
  local tid0 = 0x2222
  local sid0 = t_bxor(t_bxor(tid0, t_bxor(t_band(pid0, 0xFFFF), t_rshift(pid0, 16))), 2)
  writeGen45Mon(prof.enemyAddr + 0 * prof.enemyStride, { pid = pid0, species = 643, tid = tid0, sid = sid0, hp = 0 })

  -- Slot 1: active (HP == 120), OTID == 0 -> falls back to profile.tidAddr
  local pid1 = 0x00012002
  writeGen45Mon(prof.enemyAddr + 1 * prof.enemyStride, { pid = pid1, species = 495, tid = 0, sid = 0, hp = 120 })

  -- Slot 2: corrupted checksum -> ignored
  writeGen45Mon(prof.enemyAddr + 2 * prof.enemyStride, { pid = 0x00010003, species = 501, hp = 80, corruptChecksum = true })

  local enemies = tracker.readGen5Enemies(prof)
  assertEqual(#enemies, 2, "expected 2 valid Gen 5 enemies (corrupt slot 2 skipped)")
  assertEqual(enemies[1].species, 643, "slot 0 should be Reshiram (#643)")
  assertEqual(enemies[1].shiny, true, "slot 0 shiny should use Block-A OTID")
  assertEqual(enemies[1].inactive, true, "slot 0 HP==0 must be marked inactive")
  assertEqual(enemies[2].species, 495, "slot 1 should be Snivy (#495)")
  assertEqual(enemies[2].inactive, false, "slot 1 HP==120 must be active")

  local snap = tracker.readSnapshot(prof)
  assertEqual(snap.species, 495, "primary species should prefer active slot 1 over fainted slot 0")
end)

runTest("Gen 5 rejects species 650 (out of range)", function()
  resetMocks()
  local prof = tracker.GAME_PROFILES["IRA"]
  writeGen45Mon(prof.enemyAddr, { pid = 0x00000002, species = 650, tid = 1, sid = 2, hp = 50 })
  local enemies = tracker.readGen5Enemies(prof)
  assertEqual(#enemies, 0, "species 650 > Gen 5 max 649 must be rejected")
end)

-- 2. Gen 3 Ruby & Sapphire IWRAM Addresses
runTest("Gen 3 Ruby (AXV) and Sapphire (AXP) use IWRAM addresses; Emerald (BPE) stays on EWRAM", function()
  resetMocks()
  for _, code in ipairs({ "AXV", "AXP" }) do
    local p = tracker.GAME_PROFILES[code]
    assertEqual(p.partyCountAddr, 0x03004350, code .. " partyCountAddr must be 0x03004350")
    assertEqual(p.partyAddr, 0x03004360, code .. " partyAddr must be 0x03004360")
    assertEqual(p.enemyAddr, 0x030045C0, code .. " enemyAddr must be 0x030045C0")
  end
  local eme = tracker.GAME_PROFILES["BPE"]
  assertEqual(eme.partyCountAddr, 0x020244E9, "BPE partyCountAddr must stay Emerald EWRAM")
  assertEqual(eme.partyAddr, 0x020244EC, "BPE partyAddr must stay Emerald EWRAM")
  assertEqual(eme.enemyAddr, 0x02024744, "BPE enemyAddr must stay Emerald EWRAM")

  -- End-to-end Ruby enemy read (Treecko internal 277 -> National Dex 252)
  local ruby = tracker.GAME_PROFILES["AXV"]
  write8(ruby.partyCountAddr, 1)
  writeGen3Mon(ruby.enemyAddr, 0x12345678, 0x00010002, 277)
  local snap = tracker.readSnapshot(ruby)
  assertEqual(snap.species, 252, "Ruby should decode Treecko (#252) from 0x030045C0")
  assertEqual(snap.partyCount, 1, "Ruby partyCount should read from 0x03004350")
end)

-- 3. Gen 2 Language-Independent Detection
runTest("Gen 2 Gold/Silver detect across EN/DE/FR/ES/IT/JP header titles", function()
  local titles = {
    { title = "POKEMON_GLDAAUE", expected = "Pokémon Gold" },
    { title = "POKEMON_GLDAAUD", expected = "Pokémon Gold" },
    { title = "POKEMON_GLDAAUF", expected = "Pokémon Gold" },
    { title = "POKEMON_GLDAAUS", expected = "Pokémon Gold" },
    { title = "POKEMON_GLDAAUI", expected = "Pokémon Gold" },
    { title = "POKEMON_GLDAAUJ", expected = "Pokémon Gold" },
    { title = "POKEMON_SLVAAXE", expected = "Pokémon Silver" },
    { title = "POKEMON_SLVAAXD", expected = "Pokémon Silver" },
    { title = "PM_CRYSTAL", expected = "Pokémon Crystal" },
  }
  local oldEmu = _G.emu
  for _, tc in ipairs(titles) do
    resetMocks()
    tracker.EmuAdapter.kind = "mgba"
    _G.emu = { platform = function() return 1 end } -- mGBA GB/GBC platform
    writeString(0x0134, tc.title)
    local prof = tracker.detectGameProfile()
    assertTrue(prof ~= nil, "failed to detect Gen 2 title: " .. tc.title)
    assertEqual(prof.name, tc.expected, "wrong profile for title: " .. tc.title)
  end
  _G.emu = oldEmu
end)

-- 4. Emulator-Core Guards before ROM-Header Reads
runTest("detectGameProfile guards header reads on DeSmuME (NDS only)", function()
  local oldEmu = _G.emu
  resetMocks()
  tracker.EmuAdapter.kind = "desmume"
  _G.emu = nil
  writeString(0x023FFE0C, "CPUE")
  local prof = tracker.detectGameProfile()
  assertTrue(prof ~= nil and prof.gen == 4, "DeSmuME should detect Platinum")
  assertEqual(readLoggedAny(0x080000AC, 0x080000AF), false, "DeSmuME must NEVER read GBA header")
  assertEqual(readLoggedAny(0x0134, 0x0142), false, "DeSmuME must NEVER read GB header")
  assertEqual(readLoggedAny(0x023FFE0C, 0x023FFE0F), true, "DeSmuME must read NDS header")
  _G.emu = oldEmu
end)

runTest("detectGameProfile guards header reads on mGBA (GBA vs GB)", function()
  local oldEmu = _G.emu
  -- mGBA GBA mode (platform 0)
  resetMocks()
  tracker.EmuAdapter.kind = "mgba"
  _G.emu = { platform = function() return 0 end }
  writeString(0x080000AC, "BPRE")
  local profGba = tracker.detectGameProfile()
  assertTrue(profGba ~= nil and profGba.gen == 3, "mGBA GBA should detect FireRed")
  assertEqual(readLoggedAny(0x023FFE0C, 0x023FFE0F), false, "mGBA GBA must NEVER read NDS header")
  assertEqual(readLoggedAny(0x0134, 0x0142), false, "mGBA GBA must NOT read GB header")

  -- mGBA GB/GBC mode (platform 1)
  resetMocks()
  tracker.EmuAdapter.kind = "mgba"
  _G.emu = { platform = function() return 1 end }
  writeString(0x0134, "POKEMON RED")
  local profGb = tracker.detectGameProfile()
  assertTrue(profGb ~= nil and profGb.gen == 1, "mGBA GB should detect Red")
  assertEqual(readLoggedAny(0x023FFE0C, 0x023FFE0F), false, "mGBA GB must NEVER read NDS header")
  assertEqual(readLoggedAny(0x080000AC, 0x080000AF), false, "mGBA GB must NOT read GBA header")
  _G.emu = oldEmu
end)

runTest("detectGameProfile guards header reads on BizHawk per getsystemid()", function()
  local oldEmu = _G.emu
  local cases = {
    { sysId = "NDS", addr = 0x023FFE0C, code = "IRBO", forbidden = { { 0x080000AC, 0x080000AF }, { 0x0134, 0x0142 } }, gen = 5 },
    { sysId = "GBA", addr = 0x080000AC, code = "AXVD", forbidden = { { 0x023FFE0C, 0x023FFE0F }, { 0x0134, 0x0142 } }, gen = 3 },
    { sysId = "GBC", addr = 0x0134, code = "POKEMON_GLDAAUD", forbidden = { { 0x023FFE0C, 0x023FFE0F }, { 0x080000AC, 0x080000AF } }, gen = 2 },
    { sysId = "GB",  addr = 0x0134, code = "POKEMON YELLOW", forbidden = { { 0x023FFE0C, 0x023FFE0F }, { 0x080000AC, 0x080000AF } }, gen = 1 },
  }
  for _, tc in ipairs(cases) do
    resetMocks()
    tracker.EmuAdapter.kind = "bizhawk"
    _G.emu = { getsystemid = function() return tc.sysId end }
    writeString(tc.addr, tc.code)
    local prof = tracker.detectGameProfile()
    assertTrue(prof ~= nil and prof.gen == tc.gen, "BizHawk " .. tc.sysId .. " detection failed")
    for _, rng in ipairs(tc.forbidden) do
      assertEqual(readLoggedAny(rng[1], rng[2]), false, "BizHawk " .. tc.sysId .. " must not read foreign header")
    end
  end
  _G.emu = oldEmu
end)

-- 5. Gen 1/2 wIsInBattle / wBattleMode & 6-Mon Catch Detection
runTest("Gen 1 wild battle tracks inc/focus; battleMode 0 and 0xFF clear stale enemySpeciesAddr", function()
  resetMocks()
  local prof = tracker.GAME_PROFILES["POKEMON RED"]
  tracker.state.profile = prof
  write8(prof.partyCountAddr, 3)
  write8(prof.boxCountAddr, 5)
  write8(prof.battleModeAddr, 0)
  write8(prof.enemySpeciesAddr, 0x54) -- stale Pikachu internal ID
  stepTicks(1)
  assertEqual(countPosts("/api/shiny/inc"), 0, "stale enemy with battleMode=0 must not count")

  -- Enter wild battle (Pikachu internal 0x54 -> National Dex 25)
  write8(prof.battleModeAddr, 1)
  stepTicks(5)
  assertEqual(countPosts("/api/shiny/inc"), 1, "wild battle must increment encounters once")
  local focus1 = lastPost("/api/tracker/focus")
  assertTrue(focus1 ~= nil and #focus1.payload.enemies == 1, "wild battle must push enemy focus")
  assertEqual(focus1.payload.enemies[1].pokemonId, 25, "focus pokemonId should be Pikachu (#25)")

  -- Battle ends (battleMode=0) while enemySpeciesAddr stays stale
  write8(prof.battleModeAddr, 0)
  stepTicks(2)
  local focusEnd = lastPost("/api/tracker/focus")
  assertTrue(focusEnd ~= nil and #focusEnd.payload.enemies == 0, "battleMode=0 must clear focus")

  -- Battle ends with 0xFF (lost battle in Gen 1)
  write8(prof.battleModeAddr, 1)
  stepTicks(5)
  write8(prof.battleModeAddr, 0xFF)
  stepTicks(2)
  local focusLost = lastPost("/api/tracker/focus")
  assertTrue(focusLost ~= nil and #focusLost.payload.enemies == 0, "battleMode=0xFF must clear focus")
end)

runTest("Gen 1/2 trainer battle (battleMode==2) pushes focus ONLY (no inc/phase/mark)", function()
  resetMocks()
  local prof = tracker.GAME_PROFILES["POKEMON RED"]
  tracker.state.profile = prof
  tracker.CONFIG.TARGET_SPECIES_ID = 1 -- non-matching target to verify no phase log
  write8(prof.partyCountAddr, 3)
  write8(prof.battleModeAddr, 2)
  write8(prof.enemySpeciesAddr, 0x54) -- Pikachu
  -- Shiny DVs: atk=0x2 (bit1=1), def=0xA, spd=0xA, spc=0xA
  write8(prof.enemyDvAddr, 0x2A)
  write8(prof.enemyDvAddr + 1, 0xAA)

  stepTicks(6)
  assertEqual(countPosts("/api/shiny/inc"), 0, "trainer battle must NOT call /api/shiny/inc")
  assertEqual(countPosts("/api/shiny/phase"), 0, "trainer battle must NOT call /api/shiny/phase")
  assertEqual(countPosts("/api/dex/mark"), 0, "trainer battle must NOT call /api/dex/mark")
  local focus = lastPost("/api/tracker/focus")
  assertTrue(focus ~= nil and #focus.payload.enemies == 1, "trainer battle MUST still push Live-Fokus")
  assertEqual(focus.payload.enemies[1].pokemonId, 25, "trainer focus should show Pikachu")
end)

runTest("Gen 1 6-mon party catch detects new species via wPokedexOwned bitfield", function()
  resetMocks()
  local prof = tracker.GAME_PROFILES["POKEMON RED"]
  tracker.state.profile = prof
  write8(prof.partyCountAddr, 6)
  write8(prof.boxCountAddr, 10)
  write8(prof.battleModeAddr, 1)
  write8(prof.enemySpeciesAddr, 0x54) -- Pikachu (#25)
  stepTicks(1) -- baseline

  -- Caught into PC box: partyCount stays 6, wPokedexOwned bit #25 flips 0->1
  setPokedexBit(prof.pokedexOwnedAddr, 25)
  stepTicks(2)
  assertEqual(countPosts("/api/dex/mark"), 1, "wPokedexOwned flip at 6-mon party must fire /api/dex/mark once")
  local mark = lastPost("/api/dex/mark")
  assertEqual(mark.payload.pokemonId, 25, "caught species should be Pikachu (#25)")
  assertEqual(mark.payload.caught, true, "caught flag must be true")
end)

runTest("Gen 1 6-mon party duplicate/shiny catch detects via wBoxCount increment", function()
  resetMocks()
  local prof = tracker.GAME_PROFILES["POKEMON RED"]
  tracker.state.profile = prof
  write8(prof.partyCountAddr, 6)
  write8(prof.boxCountAddr, 10)
  setPokedexBit(prof.pokedexOwnedAddr, 25) -- already owned!
  write8(prof.battleModeAddr, 1)
  write8(prof.enemySpeciesAddr, 0x54) -- Pikachu (#25)
  stepTicks(1)

  -- Duplicate caught on exact frame battle ends -> boxCount increments 10 -> 11
  write8(prof.boxCountAddr, 11)
  write8(prof.battleModeAddr, 0)
  stepTicks(1)
  assertEqual(countPosts("/api/dex/mark"), 1, "wBoxCount increment on battle-end frame must fire /api/dex/mark once")
  local mark = lastPost("/api/dex/mark")
  assertEqual(mark.payload.pokemonId, 25, "duplicate caught species should remain activeBattleSpecies (#25)")
end)

runTest("Gen 1 catch with partyCount < 6 deduplicates partyCount + wPokedexOwned flip", function()
  resetMocks()
  local prof = tracker.GAME_PROFILES["POKEMON RED"]
  tracker.state.profile = prof
  write8(prof.partyCountAddr, 2)
  write8(prof.boxCountAddr, 0)
  write8(prof.battleModeAddr, 1)
  write8(prof.enemySpeciesAddr, 0xB0) -- Charmander internal 0xB0 -> National Dex 4
  stepTicks(1)

  -- Both partyCount (2->3) AND wPokedexOwned (#4) change
  write8(prof.partyCountAddr, 3)
  setPokedexBit(prof.pokedexOwnedAddr, 4)
  stepTicks(3)
  assertEqual(countPosts("/api/dex/mark"), 1, "partyCount + wPokedexOwned must be deduplicated to 1 mark")
end)

runTest("Gen 2 Crystal wild/trainer gating and 6-mon wPokedexOwned catch (no SRAM boxCountAddr)", function()
  resetMocks()
  local prof = tracker.GAME_PROFILES["PM_CRYSTAL"]
  tracker.state.profile = prof
  assertNil(prof.boxCountAddr, "Gen 2 must NOT read SRAM boxCountAddr")
  write8(prof.partyCountAddr, 6)
  write8(prof.battleModeAddr, 2) -- trainer battle
  write8(prof.enemySpeciesAddr, 249) -- Lugia
  stepTicks(1)
  assertEqual(countPosts("/api/shiny/inc"), 0, "Gen 2 trainer battle must not increment")
  assertEqual(#lastPost("/api/tracker/focus").payload.enemies, 1, "Gen 2 trainer battle must push focus")

  -- Transition to wild Celebi (#251)
  write8(prof.battleModeAddr, 0)
  stepTicks(1)
  write8(prof.battleModeAddr, 1)
  write8(prof.enemySpeciesAddr, 251)
  stepTicks(5)
  assertEqual(countPosts("/api/shiny/inc"), 1, "Gen 2 wild Celebi must increment once")

  -- Catch Celebi into PC Box (byte 31, bit 2 of 0xDE99)
  setPokedexBit(prof.pokedexOwnedAddr, 251)
  write8(prof.battleModeAddr, 0)
  stepTicks(1)
  assertEqual(countPosts("/api/dex/mark"), 1, "Gen 2 6-mon catch must mark Celebi (#251)")
  assertEqual(lastPost("/api/dex/mark").payload.pokemonId, 251, "caught species must be Celebi (#251)")
end)

-- -----------------------------------------------------------------------------
-- Summary
-- -----------------------------------------------------------------------------
print(string.format("\nResults: %d passed, %d failed", passed, failed))
if failed > 0 then
  error(string.format("%d Lua unit test(s) failed", failed))
end
