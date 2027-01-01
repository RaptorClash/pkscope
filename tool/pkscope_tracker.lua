-- =============================================================================
-- PKScope Language-Independent Emulator Lua Tracker (Gen 1 - Gen 5)
-- Supports: mGBA (GBA/GB/GBC), BizHawk (GB/GBC/GBA/NDS), DeSmuME (NDS)
-- Documentation: docs/LUA_TRACKER_GUIDE.md
-- =============================================================================

local CONFIG = {
  API_HOST = "127.0.0.1",
  API_PORT = 59123,

  -- Optional override path to server_session.json.
  -- When empty, automatically checks PKSCOPE_DB_DIR and ./database/.runtime/server_session.json
  SESSION_FILE = "",

  -- Manual Bearer token fallback (required in LAN mode or when session file is unreachable)
  AUTH_TOKEN = "",

  -- Transport mode: "auto" | "socket" | "spool" | "http_bridge"
  -- "auto": uses socket.tcp (mGBA/LuaSocket) -> HTTP_BRIDGE_URL (if set) -> authenticated file spool (BizHawk/DeSmuME)
  TRANSPORT = "auto",

  -- Optional override directory for the authenticated file-spool bridge (.runtime/lua_spool).
  -- When empty, automatically derived next to server_session.json (or database/.runtime/lua_spool).
  SPOOL_DIR = "",

  -- Optional opt-in URL for an external HTTP bridge that injects Authorization headers (BizHawk comm.httpPost).
  -- Leave empty for standard local PKScope setups (which use the built-in file spool).
  HTTP_BRIDGE_URL = "",

  -- Unique identifier per emulator window for multi-instance hunting (e.g. emu_1 .. emu_4)
  INSTANCE_ID = "emu_1",

  -- Optional Hunt ID (leave empty to target the single active hunt in PKScope)
  HUNT_ID = "",

  -- Optional Dex ID for automatic caught/shiny sync (e.g. "dex_kanto"). Leave empty to skip /api/dex/mark.
  DEX_ID = "",

  -- Event automation toggles
  AUTO_MARK_CAUGHT = true,
  AUTO_LOG_PHASE = true,
  -- Push active enemy slots (incl. Gen 5 Rotation/Triple battles) to PKScope Live-Fokus & Floating HUD
  PUSH_FOCUS = true,

  -- Target National Dex species ID (e.g. 4 for Charmander, 150 for Mewtwo). 0 = ignore phase distinction.
  TARGET_SPECIES_ID = 0,

  -- Minimum frames between duplicate encounter triggers
  DEBOUNCE_FRAMES = 45,

  -- Optional override profile for ROM hacks / unlisted revisions:
  -- CUSTOM_PROFILE = {
  --   gen = 3, name = "My ROM Hack",
  --   partyCountAddr = 0x02024029, partyAddr = 0x02024284, enemyAddr = 0x0202402C
  -- }
  CUSTOM_PROFILE = nil,
}

-- =============================================================================
-- Cross-Lua Bitwise Helpers (Lua 5.1 / LuaJIT / Lua 5.3 / Lua 5.4 safe)
-- =============================================================================
local bitlib = bit32 or bit

local function bxor(a, b)
  if bitlib and bitlib.bxor then return bitlib.bxor(a, b) % 0x100000000 end
  local res, p = 0, 1
  a, b = math.floor(a) % 0x100000000, math.floor(b) % 0x100000000
  while a > 0 or b > 0 do
    local ra, rb = a % 2, b % 2
    if ra ~= rb then res = res + p end
    a, b, p = math.floor(a / 2), math.floor(b / 2), p * 2
  end
  return res
end

local function band(a, b)
  if bitlib and bitlib.band then return bitlib.band(a, b) % 0x100000000 end
  local res, p = 0, 1
  a, b = math.floor(a) % 0x100000000, math.floor(b) % 0x100000000
  while a > 0 and b > 0 do
    if (a % 2 == 1) and (b % 2 == 1) then res = res + p end
    a, b, p = math.floor(a / 2), math.floor(b / 2), p * 2
  end
  return res
end

local function rshift(a, n)
  if bitlib and bitlib.rshift then return bitlib.rshift(a, n) % 0x100000000 end
  return math.floor((math.floor(a) % 0x100000000) / (2 ^ n))
end

-- 16-bit split multiplication so 32-bit LCRNG stays exact in Lua 5.1 / LuaJIT IEEE-754 doubles
local function mul32(a, b)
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

local function nextGen45Prng(seed)
  return (mul32(seed, 0x41C64E6D) + 0x6073) % 0x100000000
end

-- =============================================================================
-- Minimal JSON Encoder / String Field Extractor
-- =============================================================================
local function jsonEscape(s)
  return tostring(s)
    :gsub("\\", "\\\\")
    :gsub('"', '\\"')
    :gsub("\n", "\\n")
    :gsub("\r", "\\r")
    :gsub("\t", "\\t")
end

local JSON_ARRAY_MT = {}

local function jsonArray(tbl)
  return setmetatable(tbl or {}, JSON_ARRAY_MT)
end

local function isJsonArray(tbl)
  if getmetatable(tbl) == JSON_ARRAY_MT then return true end
  local count = 0
  for k, _ in pairs(tbl) do
    if type(k) ~= "number" or k < 1 or k ~= math.floor(k) then
      return false
    end
    count = count + 1
  end
  return count > 0 and count == #tbl
end

local function jsonEncode(val)
  local t = type(val)
  if t == "boolean" then
    return val and "true" or "false"
  elseif t == "number" then
    return tostring(math.floor(val))
  elseif val == nil then
    return "null"
  elseif t == "table" then
    if isJsonArray(val) then
      local arrParts = {}
      for i = 1, #val do
        table.insert(arrParts, jsonEncode(val[i]))
      end
      return "[" .. table.concat(arrParts, ",") .. "]"
    end
    local parts = {}
    for k, v in pairs(val) do
      if v ~= nil then
        table.insert(parts, '"' .. jsonEscape(k) .. '":' .. jsonEncode(v))
      end
    end
    return "{" .. table.concat(parts, ",") .. "}"
  else
    return '"' .. jsonEscape(val) .. '"'
  end
end

local function readFileText(path)
  if not path or path == "" then return nil end
  local f = io.open(path, "r")
  if not f then return nil end
  local content = f:read("*a")
  f:close()
  return content
end

local function extractJsonString(jsonText, key)
  if not jsonText then return nil end
  local pattern = '"' .. key .. '"%s*:%s*"([^"]+)"'
  return jsonText:match(pattern)
end

local function extractJsonNumber(jsonText, key)
  if not jsonText then return nil end
  local pattern = '"' .. key .. '"%s*:%s*(%d+)'
  local n = jsonText:match(pattern)
  return n and tonumber(n) or nil
end

-- =============================================================================
-- Emulator Abstraction Layer (mGBA / BizHawk / DeSmuME)
-- =============================================================================
local EmuAdapter = {
  kind = "unknown",
  frameCount = 0,
}

function EmuAdapter.detect()
  if emu and emu.read8 and emu.read32 then
    EmuAdapter.kind = "mgba"
  elseif memory and memory.read_u8 and memory.read_u32_le then
    EmuAdapter.kind = "bizhawk"
  elseif memory and memory.readbyte and memory.readdword then
    EmuAdapter.kind = "desmume"
  else
    EmuAdapter.kind = "unknown"
  end
  return EmuAdapter.kind
end

function EmuAdapter.log(msg)
  local line = string.format("[PKScope:%s] %s", CONFIG.INSTANCE_ID, tostring(msg))
  if console and console.log then
    console.log(line)
  elseif print then
    print(line)
  end
end

function EmuAdapter.banner(msg)
  if gui and gui.text then
    gui.text(8, 8, msg)
  end
  EmuAdapter.log(msg)
end

function EmuAdapter.read8(addr)
  if EmuAdapter.kind == "mgba" then
    return emu:read8(addr)
  elseif EmuAdapter.kind == "bizhawk" then
    return memory.read_u8(addr, "System Bus")
  elseif EmuAdapter.kind == "desmume" then
    return memory.readbyte(addr)
  end
  return 0
end

function EmuAdapter.read16(addr)
  if EmuAdapter.kind == "mgba" then
    return emu:read16(addr)
  elseif EmuAdapter.kind == "bizhawk" then
    return memory.read_u16_le(addr, "System Bus")
  elseif EmuAdapter.kind == "desmume" then
    return memory.readword(addr)
  end
  return 0
end

function EmuAdapter.read32(addr)
  if EmuAdapter.kind == "mgba" then
    return emu:read32(addr)
  elseif EmuAdapter.kind == "bizhawk" then
    return memory.read_u32_le(addr, "System Bus")
  elseif EmuAdapter.kind == "desmume" then
    return memory.readdword(addr)
  end
  return 0
end

function EmuAdapter.getSystem()
  if EmuAdapter.kind == "desmume" then
    return "nds"
  elseif EmuAdapter.kind == "bizhawk" then
    if emu and emu.getsystemid then
      local ok, sysId = pcall(function() return emu.getsystemid() end)
      if ok and sysId ~= nil then
        local upper = tostring(sysId):upper()
        if upper == "NDS" then return "nds" end
        if upper == "GBA" then return "gba" end
        if upper == "GB" or upper == "GBC" or upper == "SGB" or upper == "GBL" then
          return "gb"
        end
      end
    end
    return "unknown"
  elseif EmuAdapter.kind == "mgba" then
    if emu and emu.platform then
      local ok, plat = pcall(function() return emu:platform() end)
      if ok and plat ~= nil then
        if plat == 0 or tostring(plat):upper() == "GBA" then return "gba" end
        if plat == 1 or tostring(plat):upper() == "GB" or tostring(plat):upper() == "GBC" then
          return "gb"
        end
      end
    end
    return "gba_or_gb"
  end
  return "unknown"
end

function EmuAdapter.readString(addr, len)
  local chars = {}
  for i = 0, len - 1 do
    local b = EmuAdapter.read8(addr + i)
    if b >= 32 and b <= 126 then
      table.insert(chars, string.char(b))
    else
      table.insert(chars, "\0")
    end
  end
  return table.concat(chars)
end

function EmuAdapter.safeReadString(addr, len)
  local ok, result = pcall(function()
    return EmuAdapter.readString(addr, len)
  end)
  if ok and type(result) == "string" then
    return result
  end
  return ""
end

-- =============================================================================
-- Session Token Cache & Multi-Transport Client (Socket / File-Spool / Bridge)
-- =============================================================================
local sessionCache = {
  loaded = false,
  loadedAt = 0,
  loadedFrame = 0,
  host = CONFIG.API_HOST,
  port = CONFIG.API_PORT,
  token = CONFIG.AUTH_TOKEN,
  sourcePath = nil,
  spoolDir = nil,
}

local pendingSockets = {}
local spoolSeq = 0
local ASYNC_SOCKET_TIMEOUT_FRAMES = 180
local SESSION_CACHE_TTL_SECONDS = 30
local SESSION_CACHE_TTL_FRAMES = 1800

local function dirname(path)
  if not path or path == "" then return "" end
  local dir = path:match("^(.*)[/\\][^/\\]+$")
  return dir or ""
end

local function joinPath(base, leaf)
  if not base or base == "" then return leaf end
  local cleanBase = base:gsub("[/\\]+$", "")
  return cleanBase .. "/" .. leaf
end

local function deriveSpoolDir(sessionPath)
  if CONFIG.SPOOL_DIR and CONFIG.SPOOL_DIR ~= "" then
    return CONFIG.SPOOL_DIR
  end
  if sessionPath and sessionPath ~= "" then
    local sessionDir = dirname(sessionPath)
    if sessionDir ~= "" then
      return joinPath(sessionDir, "lua_spool")
    end
  end
  local envDir = os.getenv("PKSCOPE_DB_DIR")
  if envDir and envDir ~= "" then
    return joinPath(joinPath(envDir, ".runtime"), "lua_spool")
  end
  return "database/.runtime/lua_spool"
end

local function resolveSessionCandidates()
  local candidates = {}
  if CONFIG.SESSION_FILE and CONFIG.SESSION_FILE ~= "" then
    table.insert(candidates, CONFIG.SESSION_FILE)
  end
  local envDir = os.getenv("PKSCOPE_DB_DIR")
  if envDir and envDir ~= "" then
    table.insert(candidates, joinPath(joinPath(envDir, ".runtime"), "server_session.json"))
  end
  table.insert(candidates, "database/.runtime/server_session.json")
  table.insert(candidates, "../database/.runtime/server_session.json")
  table.insert(candidates, "../../database/.runtime/server_session.json")
  return candidates
end

local function invalidateSessionCache()
  sessionCache.loaded = false
  sessionCache.loadedAt = 0
  sessionCache.loadedFrame = 0
end

local function getSessionConfig(forceReload)
  local now = (os and os.time and os.time()) or 0
  local expiredByTime = (now > 0 and sessionCache.loadedAt > 0 and (now - sessionCache.loadedAt) >= SESSION_CACHE_TTL_SECONDS)
  local expiredByFrames = (now == 0 and (EmuAdapter.frameCount - sessionCache.loadedFrame) >= SESSION_CACHE_TTL_FRAMES)
  if sessionCache.loaded and not forceReload and not expiredByTime and not expiredByFrames then
    return sessionCache.host, sessionCache.port, sessionCache.token, sessionCache.spoolDir
  end

  local prevSource = sessionCache.sourcePath
  local prevToken = sessionCache.token

  local token = CONFIG.AUTH_TOKEN
  local host = CONFIG.API_HOST
  local port = CONFIG.API_PORT
  local foundSource = nil

  for _, candidate in ipairs(resolveSessionCandidates()) do
    local raw = readFileText(candidate)
    if raw then
      local foundToken = extractJsonString(raw, "token")
      local foundHost = extractJsonString(raw, "host")
      local foundPort = extractJsonNumber(raw, "port")
      if (not token or token == "") and foundToken then
        token = foundToken
      end
      if foundHost and foundHost ~= "" then host = foundHost end
      if foundPort then port = foundPort end
      if token and token ~= "" then
        foundSource = candidate
        break
      end
    end
  end

  local spoolDir = deriveSpoolDir(foundSource)
  if foundSource and (foundSource ~= prevSource or token ~= prevToken or not sessionCache.loaded) then
    EmuAdapter.log("Loaded API session from " .. foundSource)
  end

  sessionCache.loaded = true
  sessionCache.loadedAt = now
  sessionCache.loadedFrame = EmuAdapter.frameCount
  sessionCache.host = host
  sessionCache.port = port
  sessionCache.token = token
  sessionCache.sourcePath = foundSource
  sessionCache.spoolDir = spoolDir

  return host, port, token, spoolDir
end

local function closeSocketEntry(entry)
  if not entry or entry.closed then return end
  entry.closed = true
  if entry.sock and entry.sock.close then
    pcall(function() entry.sock:close() end)
  end
end

local function cleanupPendingSockets()
  if #pendingSockets == 0 then return end
  for i = #pendingSockets, 1, -1 do
    local entry = pendingSockets[i]
    if entry.closed then
      table.remove(pendingSockets, i)
    elseif (EmuAdapter.frameCount - entry.createdFrame) >= ASYNC_SOCKET_TIMEOUT_FRAMES then
      EmuAdapter.log("API socket response timeout: " .. tostring(entry.path))
      closeSocketEntry(entry)
      table.remove(pendingSockets, i)
    end
  end
end

local function buildHttpPostRequest(path, host, port, token, body)
  return table.concat({
    string.format("POST %s HTTP/1.1", path),
    string.format("Host: %s:%d", host, port),
    "Authorization: Bearer " .. token,
    "Content-Type: application/json",
    string.format("Content-Length: %d", #body),
    "Connection: close",
    "",
    body,
  }, "\r\n")
end

local function sendViaSocket(path, body, host, port, token, allowRetry)
  if not (socket and socket.tcp) then
    return false
  end

  local sock = socket.tcp()
  if not sock then
    return false
  end

  local isAsyncMgba = (sock.add ~= nil) and (sock.settimeout == nil)
  if sock.settimeout then
    sock:settimeout(1.5)
  end

  local ok, err = sock:connect(host, port)
  if not ok then
    EmuAdapter.log("Socket connect failed: " .. tostring(err))
    invalidateSessionCache()
    if sock.close then
      pcall(function() sock:close() end)
    end
    return false
  end

  local req = buildHttpPostRequest(path, host, port, token, body)
  local sentOk, bytesSent, sendErr = pcall(function()
    return sock:send(req)
  end)
  if not sentOk or not bytesSent then
    local errMsg = not sentOk and bytesSent or sendErr
    EmuAdapter.log("Socket send failed: " .. tostring(errMsg))
    invalidateSessionCache()
    if sock.close then
      pcall(function() sock:close() end)
    end
    return false
  end

  -- mGBA non-blocking socket API: handle response asynchronously via callbacks
  if isAsyncMgba then
    local entry = {
      sock = sock,
      createdFrame = EmuAdapter.frameCount,
      buffer = "",
      path = path,
      body = body,
      allowRetry = allowRetry,
      closed = false,
    }
    table.insert(pendingSockets, entry)

    sock:add("received", function()
      if entry.closed then return end
      local okRecv, chunk, recvErr = pcall(function()
        return sock:receive(1024)
      end)
      if not okRecv then
        EmuAdapter.log("Socket receive error: " .. tostring(chunk))
        closeSocketEntry(entry)
        return
      end
      if chunk and #chunk > 0 then
        entry.buffer = entry.buffer .. chunk
      elseif recvErr and recvErr ~= "AGAIN" and recvErr ~= "timeout" then
        closeSocketEntry(entry)
        return
      end

      if entry.buffer:find("\r\n", 1, true) then
        local statusLine = entry.buffer:match("^([^\r\n]+)") or ""
        closeSocketEntry(entry)
        if statusLine:match("HTTP/1%.[01] 2%d%d") then
          return
        end
        if statusLine:match("HTTP/1%.[01] 401") then
          EmuAdapter.log("API returned 401 Unauthorized; reloading session cache.")
          invalidateSessionCache()
          if entry.allowRetry then
            local newHost, newPort, newToken = getSessionConfig(true)
            if newToken and newToken ~= "" then
              sendViaSocket(entry.path, entry.body, newHost, newPort, newToken, false)
            end
          end
          return
        end
        EmuAdapter.log("API response: " .. tostring(statusLine ~= "" and statusLine or "empty"))
      end
    end)

    sock:add("error", function(sockErr)
      if entry.closed then return end
      EmuAdapter.log("API socket error: " .. tostring(sockErr))
      invalidateSessionCache()
      closeSocketEntry(entry)
    end)

    return true
  end

  -- Blocking LuaSocket path
  local resp = nil
  local okRecv, first, _, partial = pcall(function()
    return sock:receive("*a")
  end)
  if okRecv then
    resp = first or partial
  end
  if sock.close then
    pcall(function() sock:close() end)
  end

  local statusLine = resp and resp:match("^([^\r\n]+)") or ""
  if statusLine:match("HTTP/1%.[01] 2%d%d") then
    return true
  end
  if statusLine:match("HTTP/1%.[01] 401") then
    EmuAdapter.log("API returned 401 Unauthorized; reloading session cache.")
    invalidateSessionCache()
    if allowRetry then
      local newHost, newPort, newToken = getSessionConfig(true)
      if newToken and newToken ~= "" then
        return sendViaSocket(path, body, newHost, newPort, newToken, false)
      end
    end
    return false
  end

  EmuAdapter.log("API response: " .. tostring(statusLine ~= "" and statusLine or "empty"))
  return false
end

local function sendViaSpool(path, payloadTable, token, spoolDir)
  if not spoolDir or spoolDir == "" then
    EmuAdapter.log("WARN: Spool directory unavailable; set CONFIG.SPOOL_DIR or start PKScope Desktop.")
    return false
  end

  spoolSeq = spoolSeq + 1
  local safeId = tostring(CONFIG.INSTANCE_ID or "emu"):gsub("[^%w_%-]", "_")
  local ts = os and os.time and os.time() or 0
  local baseName = string.format("%010d_%06d_%s", ts, spoolSeq, safeId)
  local tmpPath = joinPath(spoolDir, baseName .. ".tmp")
  local jsonPath = joinPath(spoolDir, baseName .. ".json")

  local envelope = jsonEncode({
    token = token,
    path = path,
    payload = payloadTable,
  })

  local f, openErr = io.open(tmpPath, "w")
  if not f then
    EmuAdapter.log("Spool write failed (" .. tostring(tmpPath) .. "): " .. tostring(openErr))
    invalidateSessionCache()
    return false
  end

  local writeOk, writeErr = pcall(function()
    f:write(envelope)
    f:close()
  end)
  if not writeOk then
    pcall(function() f:close() end)
    pcall(function() os.remove(tmpPath) end)
    EmuAdapter.log("Spool write error: " .. tostring(writeErr))
    return false
  end

  local renamed, renameErr = os.rename(tmpPath, jsonPath)
  if not renamed then
    pcall(function() os.remove(tmpPath) end)
    EmuAdapter.log("Spool rename failed (" .. tostring(jsonPath) .. "): " .. tostring(renameErr))
    return false
  end

  return true
end

local function sendViaHttpBridge(path, body)
  if not (comm and comm.httpPost) then
    EmuAdapter.log("BizHawk comm.httpPost is not available in this emulator build.")
    return false
  end
  if not CONFIG.HTTP_BRIDGE_URL or CONFIG.HTTP_BRIDGE_URL == "" then
    EmuAdapter.log("WARN: HTTP bridge requested without CONFIG.HTTP_BRIDGE_URL.")
    return false
  end

  local baseUrl = CONFIG.HTTP_BRIDGE_URL:gsub("/+$", "")
  local url = baseUrl .. path
  if comm.httpSetPostUrl then
    pcall(function() comm.httpSetPostUrl(url) end)
  end

  local ok, resp = pcall(function()
    return comm.httpPost(url, body)
  end)
  if not ok then
    EmuAdapter.log("BizHawk comm.httpPost failed: " .. tostring(resp))
    return false
  end

  if type(resp) ~= "string" or resp == "" then
    EmuAdapter.log("BizHawk HTTP bridge returned empty response for " .. path)
    return false
  end

  if resp:match("HTTP/1%.[01] 401") or resp:match("Unauthorized") then
    EmuAdapter.log("BizHawk HTTP bridge returned 401 Unauthorized; reloading session cache.")
    invalidateSessionCache()
    return false
  end

  if resp:match("HTTP/1%.[01] [45]%d%d") or resp:match('"error"%s*:') then
    local firstLine = resp:match("^([^\r\n]+)") or resp
    EmuAdapter.log("BizHawk HTTP bridge error response: " .. tostring(firstLine))
    return false
  end

  return true
end

local function resolveTransport()
  local mode = tostring(CONFIG.TRANSPORT or "auto"):lower()
  if mode == "socket" or mode == "spool" or mode == "http_bridge" then
    return mode
  end
  if socket and socket.tcp then
    return "socket"
  end
  if CONFIG.HTTP_BRIDGE_URL and CONFIG.HTTP_BRIDGE_URL ~= "" and comm and comm.httpPost then
    return "http_bridge"
  end
  return "spool"
end

function EmuAdapter.httpPost(path, payloadTable)
  local host, port, token, spoolDir = getSessionConfig(false)
  if not token or token == "" then
    host, port, token, spoolDir = getSessionConfig(true)
  end
  if not token or token == "" then
    EmuAdapter.log("WARN: No API token found (start PKScope Desktop or set CONFIG.AUTH_TOKEN).")
    return false
  end

  local transport = resolveTransport()
  local body = jsonEncode(payloadTable)

  if transport == "socket" then
    return sendViaSocket(path, body, host, port, token, true)
  elseif transport == "http_bridge" then
    return sendViaHttpBridge(path, body)
  elseif transport == "spool" then
    return sendViaSpool(path, payloadTable, token, spoolDir)
  end

  EmuAdapter.log("No supported HTTP transport available in this emulator build.")
  return false
end

-- =============================================================================
-- Gen 1-5 ROM Profiles & Species Helpers
-- =============================================================================
local GEN1_INTERNAL_TO_DEX = {
  [0x01]=112,[0x02]=115,[0x03]=32,[0x04]=35,[0x05]=21,[0x06]=100,[0x07]=34,[0x08]=80,
  [0x09]=2,[0x0A]=103,[0x0B]=108,[0x0C]=102,[0x0D]=88,[0x0E]=94,[0x0F]=29,[0x10]=31,
  [0x11]=104,[0x12]=111,[0x13]=131,[0x14]=59,[0x15]=151,[0x16]=130,[0x17]=90,[0x18]=72,
  [0x19]=92,[0x1A]=123,[0x1B]=120,[0x1C]=9,[0x1D]=127,[0x1E]=114,[0x21]=58,[0x22]=95,
  [0x23]=22,[0x24]=16,[0x25]=79,[0x26]=64,[0x27]=75,[0x28]=113,[0x29]=67,[0x2A]=122,
  [0x2B]=106,[0x2C]=107,[0x2D]=24,[0x2E]=47,[0x2F]=54,[0x30]=96,[0x31]=76,[0x33]=126,
  [0x35]=125,[0x36]=82,[0x37]=109,[0x39]=56,[0x3A]=86,[0x3B]=50,[0x3C]=128,[0x40]=83,
  [0x41]=48,[0x42]=149,[0x46]=84,[0x47]=60,[0x48]=124,[0x49]=146,[0x4A]=144,[0x4B]=145,
  [0x4C]=132,[0x4D]=52,[0x4E]=98,[0x52]=37,[0x53]=38,[0x54]=25,[0x55]=26,[0x58]=147,
  [0x59]=148,[0x5A]=140,[0x5B]=141,[0x5C]=116,[0x5D]=117,[0x60]=27,[0x61]=28,[0x62]=138,
  [0x63]=139,[0x64]=39,[0x65]=40,[0x66]=133,[0x67]=136,[0x68]=135,[0x69]=134,[0x6A]=66,
  [0x6B]=41,[0x6C]=23,[0x6D]=46,[0x6E]=61,[0x6F]=62,[0x70]=13,[0x71]=14,[0x72]=15,
  [0x74]=85,[0x75]=57,[0x76]=51,[0x77]=49,[0x78]=87,[0x7B]=10,[0x7C]=11,[0x7D]=12,
  [0x7E]=68,[0x80]=55,[0x81]=97,[0x82]=42,[0x83]=150,[0x84]=143,[0x85]=129,[0x88]=89,
  [0x8A]=99,[0x8B]=91,[0x8D]=101,[0x8E]=36,[0x8F]=110,[0x90]=53,[0x91]=105,[0x93]=93,
  [0x94]=63,[0x95]=65,[0x96]=17,[0x97]=18,[0x98]=121,[0x99]=1,[0x9A]=3,[0x9B]=73,
  [0x9D]=118,[0x9E]=119,[0xA3]=77,[0xA4]=78,[0xA5]=19,[0xA6]=20,[0xA7]=33,[0xA8]=30,
  [0xA9]=74,[0xAA]=137,[0xAB]=142,[0xAD]=81,[0xB0]=4,[0xB1]=7,[0xB2]=5,[0xB3]=8,
  [0xB4]=6,[0xB9]=43,[0xBA]=44,[0xBB]=45,[0xBC]=69,[0xBD]=70,[0xBE]=71,
}

-- Gen 3 Hoenn internal IDs (277..411) -> National Dex (252..386)
local GEN3_HOENN_TO_DEX = {
  [277]=252,[278]=253,[279]=254,[280]=255,[281]=256,[282]=257,[283]=258,[284]=259,[285]=260,
  [286]=261,[287]=262,[288]=263,[289]=264,[290]=265,[291]=266,[292]=267,[293]=268,[294]=269,
  [295]=270,[296]=271,[297]=272,[298]=273,[299]=274,[300]=275,[301]=290,[302]=291,[303]=292,
  [304]=276,[305]=277,[306]=285,[307]=286,[308]=327,[309]=278,[310]=279,[311]=283,[312]=284,
  [313]=320,[314]=321,[315]=300,[316]=301,[317]=352,[318]=343,[319]=344,[320]=299,[321]=324,
  [322]=302,[323]=339,[324]=340,[325]=370,[326]=341,[327]=342,[328]=349,[329]=350,[330]=318,
  [331]=319,[332]=328,[333]=329,[334]=330,[335]=296,[336]=297,[337]=309,[338]=310,[339]=322,
  [340]=323,[341]=363,[342]=364,[343]=365,[344]=331,[345]=332,[346]=361,[347]=362,[348]=337,
  [349]=338,[350]=298,[351]=325,[352]=326,[353]=311,[354]=312,[355]=303,[356]=307,[357]=308,
  [358]=333,[359]=334,[360]=360,[361]=355,[362]=356,[363]=315,[364]=287,[365]=288,[366]=289,
  [367]=316,[368]=317,[369]=357,[370]=293,[371]=294,[372]=295,[373]=366,[374]=367,[375]=368,
  [376]=359,[377]=353,[378]=354,[379]=336,[380]=335,[381]=369,[382]=304,[383]=305,[384]=306,
  [385]=351,[386]=313,[387]=314,[388]=345,[389]=346,[390]=347,[391]=348,[392]=280,[393]=281,
  [394]=282,[395]=371,[396]=372,[397]=373,[398]=374,[399]=375,[400]=376,[401]=377,[402]=378,
  [403]=379,[404]=382,[405]=383,[406]=384,[407]=380,[408]=381,[409]=385,[410]=386,[411]=358,
}

local function gbaSpeciesToNationalDex(rawId)
  if rawId >= 1 and rawId <= 251 then return rawId end
  return GEN3_HOENN_TO_DEX[rawId] or 0
end

local GAME_PROFILES = {
  -- Gen 1 (GB) - wIsInBattle: 0=none, 1=wild, 2=trainer, 0xFF=lost; wBoxCount lives in WRAM
  ["POKEMON RED"]    = { gen = 1, name = "Pokémon Red", partyCountAddr = 0xD163, enemySpeciesAddr = 0xCFE5, enemyDvAddr = 0xCFF1, battleModeAddr = 0xD057, pokedexOwnedAddr = 0xD2F7, pokedexOwnedBytes = 19, boxCountAddr = 0xDA80 },
  ["POKEMON BLUE"]   = { gen = 1, name = "Pokémon Blue", partyCountAddr = 0xD163, enemySpeciesAddr = 0xCFE5, enemyDvAddr = 0xCFF1, battleModeAddr = 0xD057, pokedexOwnedAddr = 0xD2F7, pokedexOwnedBytes = 19, boxCountAddr = 0xDA80 },
  ["POKEMON YELLOW"] = { gen = 1, name = "Pokémon Yellow", partyCountAddr = 0xD162, enemySpeciesAddr = 0xCFE4, enemyDvAddr = 0xCFF0, battleModeAddr = 0xD056, pokedexOwnedAddr = 0xD2F6, pokedexOwnedBytes = 19, boxCountAddr = 0xDA7F },

  -- Gen 2 (GBC) - region-agnostic prefixes cover EN/DE/FR/ES/IT/JP ROM headers; box count is in disabled SRAM
  ["POKEMON_GLD"]    = { gen = 2, name = "Pokémon Gold", partyCountAddr = 0xDA22, enemySpeciesAddr = 0xD206, enemyDvAddr = 0xD20C, battleModeAddr = 0xD116, pokedexOwnedAddr = 0xDBE4, pokedexOwnedBytes = 32 },
  ["POKEMON_SLV"]    = { gen = 2, name = "Pokémon Silver", partyCountAddr = 0xDA22, enemySpeciesAddr = 0xD206, enemyDvAddr = 0xD20C, battleModeAddr = 0xD116, pokedexOwnedAddr = 0xDBE4, pokedexOwnedBytes = 32 },
  ["PM_CRYSTAL"]     = { gen = 2, name = "Pokémon Crystal", partyCountAddr = 0xDCD7, enemySpeciesAddr = 0xD206, enemyDvAddr = 0xD20C, battleModeAddr = 0xD22D, pokedexOwnedAddr = 0xDE99, pokedexOwnedBytes = 32 },

  -- Gen 3 (GBA - 4-byte game codes at 0x080000AC; region-agnostic 3-char prefix match supported)
  ["BPR"] = { gen = 3, name = "Pokémon FireRed (BPR*)", partyCountAddr = 0x02024029, partyAddr = 0x02024284, enemyAddr = 0x0202402C },
  ["BPG"] = { gen = 3, name = "Pokémon LeafGreen (BPG*)", partyCountAddr = 0x02024029, partyAddr = 0x02024284, enemyAddr = 0x0202402C },
  ["BPE"] = { gen = 3, name = "Pokémon Emerald (BPE*)", partyCountAddr = 0x020244E9, partyAddr = 0x020244EC, enemyAddr = 0x02024744 },
  ["AXV"] = { gen = 3, name = "Pokémon Ruby (AXV*)", partyCountAddr = 0x03004350, partyAddr = 0x03004360, enemyAddr = 0x030045C0 },
  ["AXP"] = { gen = 3, name = "Pokémon Sapphire (AXP*)", partyCountAddr = 0x03004350, partyAddr = 0x03004360, enemyAddr = 0x030045C0 },

  -- Gen 4 (NDS - Pointer-chain profiles)
  ["ADA"] = { gen = 4, name = "Pokémon Diamond (ADA*)", basePtr = 0x02106FAC, partyOffset = 0xD094, enemyOffset = 0x36690 },
  ["APA"] = { gen = 4, name = "Pokémon Pearl (APA*)", basePtr = 0x02106FAC, partyOffset = 0xD094, enemyOffset = 0x36690 },
  ["CPU"] = { gen = 4, name = "Pokémon Platinum (CPU*)", basePtr = 0x02101D40, partyOffset = 0xD094, enemyOffset = 0x35AC0 },
  ["IPK"] = { gen = 4, name = "Pokémon HeartGold (IPK*)", basePtr = 0x02111880, partyOffset = 0xD088, enemyOffset = 0x38540 },
  ["IPG"] = { gen = 4, name = "Pokémon SoulSilver (IPG*)", basePtr = 0x02111880, partyOffset = 0xD088, enemyOffset = 0x38540 },

  -- Gen 5 (NDS - Black/White & B2/W2)
  ["IRB"] = { gen = 5, name = "Pokémon Black (IRB*)", enemyAddr = 0x0226ACF4, enemyStride = 0xDC, hpOffset = 0x8E, partyCountAddr = 0x022349B0, tidAddr = 0x02234F94 },
  ["IRA"] = { gen = 5, name = "Pokémon White (IRA*)", enemyAddr = 0x0226AD14, enemyStride = 0xDC, hpOffset = 0x8E, partyCountAddr = 0x022349D0, tidAddr = 0x02234FB4 },
  ["IRE"] = { gen = 5, name = "Pokémon Black 2 (IRE*)", enemyAddr = 0x02259B74, enemyStride = 0xDC, hpOffset = 0x8E, partyCountAddr = 0x0221E2AC, tidAddr = 0x0221E8BC },
  ["IRD"] = { gen = 5, name = "Pokémon White 2 (IRD*)", enemyAddr = 0x02259B94, enemyStride = 0xDC, hpOffset = 0x8E, partyCountAddr = 0x0221E2CC, tidAddr = 0x0221E8DC },
}

local function detectGameProfile()
  if CONFIG.CUSTOM_PROFILE then
    return CONFIG.CUSTOM_PROFILE
  end

  local sys = EmuAdapter.getSystem()

  -- Check GBA ROM header code at 0x080000AC only on GBA cores
  if sys == "gba" or sys == "gba_or_gb" then
    local gbaCode = EmuAdapter.safeReadString(0x080000AC, 4):gsub("%z", "")
    if #gbaCode >= 3 and GAME_PROFILES[gbaCode:sub(1, 3)] then
      return GAME_PROFILES[gbaCode:sub(1, 3)]
    end
  end

  -- Check NDS header game code at 0x023FFE0C only on NDS cores
  if sys == "nds" then
    local ndsCode = EmuAdapter.safeReadString(0x023FFE0C, 4):gsub("%z", "")
    if #ndsCode >= 3 and GAME_PROFILES[ndsCode:sub(1, 3)] then
      return GAME_PROFILES[ndsCode:sub(1, 3)]
    end
  end

  -- Check GB/GBC header title at 0x0134 only on GB/GBC cores
  if sys == "gb" or sys == "gba_or_gb" then
    local gbTitle = EmuAdapter.safeReadString(0x0134, 15):gsub("%z.*$", ""):gsub("%s+$", "")
    for key, prof in pairs(GAME_PROFILES) do
      if (prof.gen == 1 or prof.gen == 2) and gbTitle:find(key, 1, true) then
        return prof
      end
    end
  end

  return nil
end

-- =============================================================================
-- Substructure Decryption & Shiny Calculation
-- =============================================================================
local GEN3_GROWTH_SUBSTRUCTURE_POS = {
  [0]=0,[1]=0,[2]=0,[3]=0,[4]=0,[5]=0,
  [6]=1,[7]=1,[8]=2,[9]=3,[10]=2,[11]=3,
  [12]=1,[13]=1,[14]=2,[15]=3,[16]=2,[17]=3,
  [18]=1,[19]=1,[20]=2,[21]=3,[22]=2,[23]=3,
}

local function readGen3Mon(baseAddr)
  local pid = EmuAdapter.read32(baseAddr)
  if pid == 0 or pid == 0xFFFFFFFF then
    return 0, 0, false
  end
  local otid = EmuAdapter.read32(baseAddr + 4)
  local key = bxor(pid, otid)
  local slot = GEN3_GROWTH_SUBSTRUCTURE_POS[pid % 24] or 0
  local growthWord = bxor(EmuAdapter.read32(baseAddr + 32 + slot * 12), key)
  local rawSpecies = band(growthWord, 0xFFFF)
  local species = gbaSpeciesToNationalDex(rawSpecies)
  if species <= 0 or species > 1025 then
    return 0, 0, false
  end

  local tid = band(otid, 0xFFFF)
  local sid = rshift(otid, 16)
  local pidLow = band(pid, 0xFFFF)
  local pidHigh = rshift(pid, 16)
  local shinyVal = bxor(bxor(tid, sid), bxor(pidLow, pidHigh))
  return species, pid, shinyVal < 8
end

local function isGen12DvShiny(dv1, dv2)
  local atk = rshift(dv1, 4)
  local def = band(dv1, 0x0F)
  local spd = rshift(dv2, 4)
  local spc = band(dv2, 0x0F)
  return def == 10 and spd == 10 and spc == 10 and (band(atk, 2) == 2)
end

local GEN45_BLOCK_A_POS = GEN3_GROWTH_SUBSTRUCTURE_POS

-- Decrypts and unshuffles a Gen 4 (136-byte) or Gen 5 (220-byte) Pokémon structure.
-- Enforces strict 16-bit checksum validation and extracts Block-A OTID (with optional fallback).
local function decryptGen45Mon(baseAddr, maxSpecies, decryptHpOffset, fallbackTidAddr)
  local pid = EmuAdapter.read32(baseAddr)
  if pid == 0 or pid == 0xFFFFFFFF then
    return nil
  end
  local checksum = band(EmuAdapter.read16(baseAddr + 6), 0xFFFF)

  local words = {}
  local seed = checksum
  local sum = 0
  for i = 0, 63 do
    seed = nextGen45Prng(seed)
    local enc = band(EmuAdapter.read16(baseAddr + 8 + i * 2), 0xFFFF)
    local word = bxor(enc, rshift(seed, 16))
    words[i] = word
    sum = (sum + word) % 0x10000
  end

  if sum ~= checksum then
    return nil
  end

  local shift = band(rshift(pid, 13), 31) % 24
  local blockASlot = GEN45_BLOCK_A_POS[shift] or 0
  local blockAStart = blockASlot * 16

  local species = words[blockAStart]
  if not species or species < 1 or species > maxSpecies then
    return nil
  end

  local otidLow = words[blockAStart + 2] or 0
  local otidHigh = words[blockAStart + 3] or 0
  local otid = otidLow + otidHigh * 65536
  if otid == 0 and fallbackTidAddr then
    otid = EmuAdapter.read32(fallbackTidAddr)
  end

  local tid = band(otid, 0xFFFF)
  local sid = rshift(otid, 16)
  local shinyVal = bxor(bxor(tid, sid), bxor(band(pid, 0xFFFF), rshift(pid, 16)))

  local hp = nil
  if decryptHpOffset and decryptHpOffset >= 0x88 then
    local bSeed = pid
    local hpWordIdx = math.floor((decryptHpOffset - 0x88) / 2)
    for _ = 0, hpWordIdx do
      bSeed = nextGen45Prng(bSeed)
    end
    hp = bxor(band(EmuAdapter.read16(baseAddr + decryptHpOffset), 0xFFFF), rshift(bSeed, 16))
  end

  return {
    species = species,
    pid = pid,
    otid = otid,
    shiny = (shinyVal < 8),
    hp = hp,
  }
end

local function readPokedexOwned(addr, byteCount)
  if not addr or not byteCount or byteCount <= 0 then
    return nil
  end
  local bytes = {}
  for i = 1, byteCount do
    bytes[i] = band(EmuAdapter.read8(addr + i - 1), 0xFF)
  end
  return bytes
end

local function findNewlyOwnedSpecies(prevBytes, currBytes)
  if not prevBytes or not currBytes then
    return nil
  end
  local limit = math.min(#prevBytes, #currBytes)
  for i = 1, limit do
    local prev = prevBytes[i] or 0
    local curr = currBytes[i] or 0
    local newlySet = band(bxor(curr, prev), curr)
    if newlySet ~= 0 then
      for b = 0, 7 do
        if band(rshift(newlySet, b), 1) == 1 then
          return (i - 1) * 8 + b + 1
        end
      end
    end
  end
  return nil
end

local function readGen5Enemies(profile)
  local stride = profile.enemyStride or 0xDC
  local hpOffset = profile.hpOffset or 0x8E
  local enemies = {}
  for slot = 0, 2 do
    local addr = profile.enemyAddr + slot * stride
    local mon = decryptGen45Mon(addr, 649, hpOffset, profile.tidAddr)
    if mon then
      table.insert(enemies, {
        slot = slot,
        species = mon.species,
        pid = mon.pid,
        shiny = mon.shiny,
        inactive = (mon.hp == 0),
      })
    end
  end
  return enemies
end

local function readSnapshot(profile)
  if profile.gen == 1 or profile.gen == 2 then
    local raw = EmuAdapter.read8(profile.enemySpeciesAddr)
    local species = 0
    if profile.gen == 1 then
      species = GEN1_INTERNAL_TO_DEX[raw] or 0
    else
      species = (raw <= 251) and raw or 0
    end
    local battleMode = 1
    if profile.battleModeAddr then
      battleMode = band(EmuAdapter.read8(profile.battleModeAddr), 0xFF)
    end
    local inBattle = (battleMode == 1 or battleMode == 2)
    local isWild = (battleMode == 1)
    if not inBattle then
      species = 0
    end
    local dv1 = EmuAdapter.read8(profile.enemyDvAddr)
    local dv2 = EmuAdapter.read8(profile.enemyDvAddr + 1)
    local partyCount = EmuAdapter.read8(profile.partyCountAddr)
    if partyCount > 6 then partyCount = 0 end
    local boxCount = nil
    if profile.boxCountAddr then
      local rawBox = EmuAdapter.read8(profile.boxCountAddr)
      if rawBox <= 20 then boxCount = rawBox end
    end
    local pokedexOwned = readPokedexOwned(profile.pokedexOwnedAddr, profile.pokedexOwnedBytes)
    local shiny = (species > 0) and isGen12DvShiny(dv1, dv2)
    local pid = species * 65536 + dv1 * 256 + dv2
    local enemies = species > 0 and { { slot = 0, species = species, pid = pid, shiny = shiny, inactive = false } } or {}
    return {
      species = species,
      pid = pid,
      shiny = shiny,
      partyCount = partyCount,
      boxCount = boxCount,
      pokedexOwned = pokedexOwned,
      enemies = enemies,
      battleMode = battleMode,
      isWild = isWild,
    }
  elseif profile.gen == 3 then
    local species, pid, shiny = readGen3Mon(profile.enemyAddr)
    local partyCount = EmuAdapter.read8(profile.partyCountAddr)
    if partyCount > 6 then partyCount = 0 end
    local enemies = species > 0 and { { slot = 0, species = species, pid = pid, shiny = shiny, inactive = false } } or {}
    return { species = species, pid = pid, shiny = shiny, partyCount = partyCount, enemies = enemies, isWild = true }
  elseif profile.gen == 4 then
    local base = EmuAdapter.read32(profile.basePtr)
    if base == 0 then return { species = 0, pid = 0, shiny = false, partyCount = 0, enemies = {}, isWild = true } end
    local partyCount = EmuAdapter.read8(base + profile.partyOffset)
    if partyCount > 6 then partyCount = 0 end
    local mon = decryptGen45Mon(base + profile.enemyOffset, 493, nil, nil)
    if mon then
      local enemies = { { slot = 0, species = mon.species, pid = mon.pid, shiny = mon.shiny, inactive = false } }
      return { species = mon.species, pid = mon.pid, shiny = mon.shiny, partyCount = partyCount, enemies = enemies, isWild = true }
    end
    return { species = 0, pid = 0, shiny = false, partyCount = partyCount, enemies = {}, isWild = true }
  elseif profile.gen == 5 then
    local enemies = readGen5Enemies(profile)
    local partyCount = EmuAdapter.read8(profile.partyCountAddr)
    if partyCount > 6 then partyCount = 0 end
    local primary = enemies[1]
    if primary then
      for _, e in ipairs(enemies) do
        if not e.inactive then
          primary = e
          break
        end
      end
      return { species = primary.species, pid = primary.pid, shiny = primary.shiny, partyCount = partyCount, enemies = enemies, isWild = true }
    end
    return { species = 0, pid = 0, shiny = false, partyCount = partyCount, enemies = {}, isWild = true }
  end
  return { species = 0, pid = 0, shiny = false, partyCount = 0, enemies = {}, isWild = true }
end

-- =============================================================================
-- Debounced Frame State Machine
-- =============================================================================
local state = {
  profile = nil,
  lastSpecies = 0,
  lastPid = 0,
  lastPartyCount = -1,
  lastBoxCount = nil,
  lastPokedexOwned = nil,
  lastEncounterFrame = -999,
  lastBanner = "Waiting for encounter...",
  activeBattleShiny = false,
  activeBattleSpecies = 0,
  activeWildBattle = false,
  caughtThisBattle = false,
  seenBattlePids = {},
  lastFocusSignature = "",
}

local function buildFocusSignature(enemies)
  if not enemies or #enemies == 0 then return "" end
  local parts = {}
  for _, e in ipairs(enemies) do
    table.insert(parts, string.format("%d:%d:%d", e.species, e.shiny and 1 or 0, e.inactive and 1 or 0))
  end
  return table.concat(parts, ",")
end

local function onFrame()
  EmuAdapter.frameCount = EmuAdapter.frameCount + 1
  cleanupPendingSockets()
  if EmuAdapter.frameCount % 10 ~= 0 then return end

  if not state.profile then
    state.profile = detectGameProfile()
    if state.profile then
      EmuAdapter.log("Detected profile: " .. state.profile.name .. " (Gen " .. tostring(state.profile.gen) .. ")")
    end
    return
  end

  local snap = readSnapshot(state.profile)
  local enemies = snap.enemies or {}
  local isFirstFrame = (state.lastPartyCount < 0)
  if isFirstFrame then
    state.lastPartyCount = snap.partyCount
    state.lastBoxCount = snap.boxCount
    state.lastPokedexOwned = snap.pokedexOwned
  end

  local isWild = (snap.isWild ~= false)
  if snap.battleMode == 2 then
    state.activeWildBattle = false
  end

  -- 1) Encounter detection (wild battles only for Gen 1/2; per-PID dedup for Rotation/Triple swaps)
  local newlySeen = {}
  if isWild then
    for _, e in ipairs(enemies) do
      if e.species > 0 and e.pid ~= 0 and not state.seenBattlePids[e.pid] then
        table.insert(newlySeen, e)
      end
    end
  end

  if #newlySeen > 0 and (EmuAdapter.frameCount - state.lastEncounterFrame) >= CONFIG.DEBOUNCE_FRAMES then
    state.lastEncounterFrame = EmuAdapter.frameCount
    state.activeBattleSpecies = snap.species
    state.activeBattleShiny = snap.shiny
    state.activeWildBattle = true
    state.caughtThisBattle = false

    local bannerIds = {}
    local anyShiny = false
    EmuAdapter.httpPost("/api/shiny/inc", {
      huntId = CONFIG.HUNT_ID ~= "" and CONFIG.HUNT_ID or nil,
      instanceId = CONFIG.INSTANCE_ID,
      step = #newlySeen,
    })
    for _, e in ipairs(newlySeen) do
      state.seenBattlePids[e.pid] = true
      table.insert(bannerIds, "#" .. tostring(e.species))
      if e.shiny then
        anyShiny = true
        state.activeBattleShiny = true
        state.activeBattleSpecies = e.species
        state.lastBanner = string.format("SHINY #%d detected!", e.species)
        EmuAdapter.banner(state.lastBanner)
        if CONFIG.AUTO_LOG_PHASE and CONFIG.TARGET_SPECIES_ID > 0 and e.species ~= CONFIG.TARGET_SPECIES_ID then
          EmuAdapter.httpPost("/api/shiny/phase", {
            huntId = CONFIG.HUNT_ID ~= "" and CONFIG.HUNT_ID or nil,
            caughtPokemonId = e.species,
            caught = false,
          })
        end
      end
    end

    if not anyShiny then
      if #enemies > 1 then
        local allIds = {}
        for _, e in ipairs(enemies) do
          table.insert(allIds, "#" .. tostring(e.species))
        end
        state.lastBanner = string.format("Rotation/Multi: %s (%s)", table.concat(allIds, ", "), CONFIG.INSTANCE_ID)
      else
        state.lastBanner = string.format("Encounter %s (%s)", table.concat(bannerIds, ", "), CONFIG.INSTANCE_ID)
      end
    end
  end

  -- 1b) Live-Fokus HUD push (wild & trainer battles; cleared with empty array on battle end)
  if CONFIG.PUSH_FOCUS then
    local focusSig = buildFocusSignature(enemies)
    if focusSig ~= state.lastFocusSignature then
      state.lastFocusSignature = focusSig
      local focusPayload = {}
      for _, e in ipairs(enemies) do
        table.insert(focusPayload, {
          pokemonId = e.species,
          shiny = e.shiny,
          inactive = e.inactive,
        })
      end
      EmuAdapter.httpPost("/api/tracker/focus", {
        instanceId = CONFIG.INSTANCE_ID,
        battleType = (#enemies > 1) and "rotation" or "single",
        enemies = jsonArray(focusPayload),
      })
    end
  end

  -- 2) Catch detection (evaluated BEFORE clearing battle state so same-frame battle-end catches sync)
  local canCheckCatch = CONFIG.AUTO_MARK_CAUGHT and CONFIG.DEX_ID ~= "" and not isFirstFrame
    and not state.caughtThisBattle and (isWild or (snap.battleMode ~= 2 and state.activeWildBattle))
  if canCheckCatch then
    local newlyOwnedSpecies = findNewlyOwnedSpecies(state.lastPokedexOwned, snap.pokedexOwned)
    local partyIncreased = (snap.partyCount > state.lastPartyCount)
    local boxIncreased = (snap.boxCount ~= nil and state.lastBoxCount ~= nil and snap.boxCount > state.lastBoxCount)
    if newlyOwnedSpecies or partyIncreased or boxIncreased then
      local caughtSpecies = newlyOwnedSpecies or (snap.species > 0 and snap.species or state.activeBattleSpecies)
      if caughtSpecies > 0 then
        state.caughtThisBattle = true
        EmuAdapter.httpPost("/api/dex/mark", {
          dexId = CONFIG.DEX_ID,
          pokemonId = caughtSpecies,
          shiny = state.activeBattleShiny or snap.shiny,
          caught = true,
        })
        state.lastBanner = string.format("Caught #%d synced to %s", caughtSpecies, CONFIG.DEX_ID)
        EmuAdapter.banner(state.lastBanner)
      end
    end
  end

  -- Clear battle tracking after catch detection once battle ends (no enemy slots active)
  if #enemies == 0 then
    state.seenBattlePids = {}
    state.activeWildBattle = false
    state.activeBattleSpecies = 0
    state.activeBattleShiny = false
    state.caughtThisBattle = false
  end

  state.lastSpecies = snap.species
  state.lastPid = snap.pid
  state.lastPartyCount = snap.partyCount
  state.lastBoxCount = snap.boxCount
  state.lastPokedexOwned = snap.pokedexOwned
end

-- =============================================================================
-- Startup & Frame Hook Registration (skipped in headless unit test mode)
-- =============================================================================
if _G and _G._PKSCOPE_TEST_MODE then
  return {
    CONFIG = CONFIG,
    EmuAdapter = EmuAdapter,
    GAME_PROFILES = GAME_PROFILES,
    state = state,
    mul32 = mul32,
    nextGen45Prng = nextGen45Prng,
    decryptGen45Mon = decryptGen45Mon,
    readGen3Mon = readGen3Mon,
    readGen5Enemies = readGen5Enemies,
    readSnapshot = readSnapshot,
    detectGameProfile = detectGameProfile,
    onFrame = onFrame,
    readPokedexOwned = readPokedexOwned,
    findNewlyOwnedSpecies = findNewlyOwnedSpecies,
  }
end

local detectedKind = EmuAdapter.detect()
EmuAdapter.log("Initialized PKScope Lua Tracker (emulator=" .. detectedKind .. ")")

if detectedKind == "mgba" and callbacks and callbacks.add then
  callbacks:add("frame", onFrame)
elseif detectedKind == "bizhawk" and event and event.onframeend then
  event.onframeend(onFrame)
elseif detectedKind == "desmume" and gui and gui.register then
  gui.register(onFrame)
else
  EmuAdapter.log("Unknown emulator callback API; call onFrame() manually in loop.")
end
