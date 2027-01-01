-- rr_crypto.lua — MD5, SHA-256, HMAC, Base64, CRC32 and AES-128-ECB in plain Lua 5.4.
-- Written from the public specifications (RFC 1321, FIPS 180-4, RFC 2104, FIPS 197).
RR = RR or {}
local C = {}
RR.crypto = C
local char, byte, rep, pack, unpack_ = string.char, string.byte, string.rep, string.pack, string.unpack

function C.hex(s) return (s:gsub(".", function(c) return string.format("%02x", byte(c)) end)) end
function C.unhex(h) return (h:gsub("%x%x", function(x) return char(tonumber(x, 16)) end)) end

-- MD5 ---------------------------------------------------------------------
local MK, MS = {}, { 7, 12, 17, 22, 5, 9, 14, 20, 4, 11, 16, 23, 6, 10, 15, 21 }
for i = 0, 63 do MK[i] = math.floor(math.abs(math.sin(i + 1)) * 4294967296) & 0xffffffff end
function C.md5(msg)
  local a0, b0, c0, d0 = 0x67452301, 0xefcdab89, 0x98badcfe, 0x10325476
  local data = msg .. "\128" .. rep("\0", (55 - #msg) % 64) .. pack("<I8", #msg * 8)
  for pos = 1, #data, 64 do
    local w = { unpack_("<I4I4I4I4I4I4I4I4I4I4I4I4I4I4I4I4", data, pos) }
    local a, b, c, d = a0, b0, c0, d0
    for i = 0, 63 do
      local f, g
      if i < 16 then f, g = (b & c) | (~b & d), i
      elseif i < 32 then f, g = (d & b) | (~d & c), (5 * i + 1) % 16
      elseif i < 48 then f, g = b ~ c ~ d, (3 * i + 5) % 16
      else f, g = c ~ (b | (~d & 0xffffffff)), (7 * i) % 16 end
      f = (f + a + MK[i] + w[g + 1]) & 0xffffffff
      a, d, c = d, c, b
      local s = MS[(i // 16) * 4 + i % 4 + 1]
      b = (b + ((f << s) | (f >> (32 - s)))) & 0xffffffff
    end
    a0, b0, c0, d0 = (a0 + a) & 0xffffffff, (b0 + b) & 0xffffffff, (c0 + c) & 0xffffffff, (d0 + d) & 0xffffffff
  end
  return pack("<I4I4I4I4", a0, b0, c0, d0)
end
function C.md5hex(s) return C.hex(C.md5(s)) end

-- SHA-256 -----------------------------------------------------------------
local SK = {}
do -- first 32 fractional bits of the cube roots of the first 64 primes (integer arithmetic)
  local n, count = 2, 0
  while count < 64 do
    local prime = true
    for d = 2, math.floor(math.sqrt(n)) do if n % d == 0 then prime = false break end end
    if prime then
      count = count + 1
      SK[count] = math.floor((n ^ (1 / 3) % 1) * 4294967296) & 0xffffffff
    end
    n = n + 1
  end
end
local function rr32(x, n) return ((x >> n) | (x << (32 - n))) & 0xffffffff end
function C.sha256(msg)
  local h = { 0x6a09e667, 0xbb67ae85, 0x3c6ef372, 0xa54ff53a, 0x510e527f, 0x9b05688c, 0x1f83d9ab, 0x5be0cd19 }
  local data = msg .. "\128" .. rep("\0", (55 - #msg) % 64) .. pack(">I8", #msg * 8)
  for pos = 1, #data, 64 do
    local w = { unpack_(">I4I4I4I4I4I4I4I4I4I4I4I4I4I4I4I4", data, pos) }
    for i = 17, 64 do
      local x, y = w[i - 15], w[i - 2]
      w[i] = (w[i - 16] + w[i - 7] + (rr32(x, 7) ~ rr32(x, 18) ~ (x >> 3)) + (rr32(y, 17) ~ rr32(y, 19) ~ (y >> 10))) & 0xffffffff
    end
    local a, b, c, d, e, f, g, hh = table.unpack(h)
    for i = 1, 64 do
      local t1 = hh + (rr32(e, 6) ~ rr32(e, 11) ~ rr32(e, 25)) + ((e & f) ~ (~e & g)) + SK[i] + w[i]
      local t2 = (rr32(a, 2) ~ rr32(a, 13) ~ rr32(a, 22)) + ((a & b) ~ (a & c) ~ (b & c))
      hh, g, f, e, d, c, b, a = g, f, e, (d + t1) & 0xffffffff, c, b, a, (t1 + t2) & 0xffffffff
    end
    local v = { a, b, c, d, e, f, g, hh }
    for i = 1, 8 do h[i] = (h[i] + v[i]) & 0xffffffff end
  end
  return pack(">I4I4I4I4I4I4I4I4", table.unpack(h))
end
local function xorpad(key, v) return (key:gsub(".", function(c) return char(byte(c) ~ v) end)) end
function C.hmac(key, msg)
  if #key > 64 then key = C.sha256(key) end
  key = key .. rep("\0", 64 - #key)
  return C.sha256(xorpad(key, 0x5c) .. C.sha256(xorpad(key, 0x36) .. msg))
end

-- Base64 ------------------------------------------------------------------
local B = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
function C.b64(s)
  local out = {}
  for i = 1, #s, 3 do
    local a, b, c = byte(s, i, i + 2)
    local n = (a << 16) | ((b or 0) << 8) | (c or 0)
    local function ch(shift) local k = ((n >> shift) & 63) + 1 return B:sub(k, k) end
    out[#out + 1] = ch(18) .. ch(12) .. (b and ch(6) or "=") .. (c and ch(0) or "=")
  end
  return table.concat(out)
end

-- CRC32 -------------------------------------------------------------------
local CT = {}
for i = 0, 255 do
  local c = i
  for _ = 1, 8 do c = (c & 1) == 1 and ((c >> 1) ~ 0xedb88320) or (c >> 1) end
  CT[i] = c
end
function C.crc32(s)
  local c = 0xffffffff
  for i = 1, #s do c = (c >> 8) ~ CT[(c ~ byte(s, i)) & 255] end
  return c ~ 0xffffffff
end

-- AES-128-ECB with PKCS#7 padding -----------------------------------------
local S, IS = {}, {}
local function xt(a) a = a << 1 return a > 255 and (a ~ 0x11b) or a end
local function mul(a, b) local r = 0 while b > 0 do if b & 1 == 1 then r = r ~ a end a = xt(a) b = b >> 1 end return r end
do
  local p, q = 1, 1
  repeat
    p = p ~ xt(p)
    q = q ~ (q << 1) q = q ~ (q << 2) q = (q ~ (q << 4)) & 255
    if q & 0x80 ~= 0 then q = q ~ 0x09 end
    local x = q ~ ((q << 1) | (q >> 7)) ~ ((q << 2) | (q >> 6)) ~ ((q << 3) | (q >> 5)) ~ ((q << 4) | (q >> 4))
    S[p] = (x ~ 0x63) & 255
  until p == 1
  S[0] = 0x63
  for i = 0, 255 do IS[S[i]] = i end
end
local M2, M3, M9, M11, M13, M14 = {}, {}, {}, {}, {}, {}
for i = 0, 255 do M2[i], M3[i], M9[i], M11[i], M13[i], M14[i] = mul(i, 2), mul(i, 3), mul(i, 9), mul(i, 11), mul(i, 13), mul(i, 14) end
local function expand(key)
  local k, rc = { byte(key, 1, 16) }, 1
  for i = 17, 176, 4 do
    local a, b, c, d = k[i - 4], k[i - 3], k[i - 2], k[i - 1]
    if (i - 1) % 16 == 0 then a, b, c, d = S[b] ~ rc, S[c], S[d], S[a] rc = xt(rc) end
    k[i], k[i + 1], k[i + 2], k[i + 3] = k[i - 16] ~ a, k[i - 15] ~ b, k[i - 14] ~ c, k[i - 13] ~ d
  end
  return k
end
local function encBlock(k, s)
  for i = 1, 16 do s[i] = s[i] ~ k[i] end
  for r = 1, 10 do
    local t, o = {}, r * 16
    for c = 0, 3 do
      local a, b, d, e = S[s[c * 4 + 1]], S[s[(c * 4 + 5) % 16 + 1]], S[s[(c * 4 + 10) % 16 + 1]], S[s[(c * 4 + 15) % 16 + 1]]
      if r < 10 then a, b, d, e = M2[a] ~ M3[b] ~ d ~ e, a ~ M2[b] ~ M3[d] ~ e, a ~ b ~ M2[d] ~ M3[e], M3[a] ~ b ~ d ~ M2[e] end
      local i = c * 4
      t[i + 1], t[i + 2], t[i + 3], t[i + 4] = a ~ k[o + i + 1], b ~ k[o + i + 2], d ~ k[o + i + 3], e ~ k[o + i + 4]
    end
    s = t
  end
  return char(table.unpack(s))
end
local function decBlock(k, s)
  for i = 1, 16 do s[i] = s[i] ~ k[160 + i] end
  for r = 9, 0, -1 do
    local t, o = {}, r * 16
    for c = 0, 3 do
      local i = c * 4
      local a = IS[s[i + 1]] ~ k[o + i + 1]
      local b = IS[s[(i + 13) % 16 + 1]] ~ k[o + i + 2]
      local d = IS[s[(i + 10) % 16 + 1]] ~ k[o + i + 3]
      local e = IS[s[(i + 7) % 16 + 1]] ~ k[o + i + 4]
      if r > 0 then
        a, b, d, e = M14[a] ~ M11[b] ~ M13[d] ~ M9[e], M9[a] ~ M14[b] ~ M11[d] ~ M13[e],
          M13[a] ~ M9[b] ~ M14[d] ~ M11[e], M11[a] ~ M13[b] ~ M9[d] ~ M14[e]
      end
      t[i + 1], t[i + 2], t[i + 3], t[i + 4] = a, b, d, e
    end
    s = t
  end
  return char(table.unpack(s))
end
function C.aesEncrypt(data, key)
  local k, pad, out = expand(key), 16 - #data % 16, {}
  data = data .. rep(char(pad), pad)
  for i = 1, #data, 16 do out[#out + 1] = encBlock(k, { byte(data, i, i + 15) }) end
  return table.concat(out)
end
function C.aesDecrypt(data, key)
  if #data == 0 or #data % 16 ~= 0 then error("aes length") end
  local k, out = expand(key), {}
  for i = 1, #data, 16 do out[#out + 1] = decBlock(k, { byte(data, i, i + 15) }) end
  local s = table.concat(out)
  local pad = byte(s, -1)
  if pad < 1 or pad > 16 or s:sub(-pad) ~= rep(char(pad), pad) then error("aes padding") end
  return s:sub(1, -pad - 1)
end

-- Known-answer test; run once at start so a broken platform never sends garbage to a robot.
function C.selfTest()
  return C.md5hex("abc") == "900150983cd24fb0d6963f7d28e17f72"
    and C.hex(C.hmac("key", "The quick brown fox jumps over the lazy dog")) == "f7bc83f430538424b13298e6aa6fb143ef4d59a14946175997479dbc2d1a3cd8"
    and C.crc32("123456789") == 0xcbf43926 and C.b64("hello") == "aGVsbG8="
    and C.hex(C.aesEncrypt(C.unhex("00112233445566778899aabbccddeeff"), C.unhex("000102030405060708090a0b0c0d0e0f"))):sub(1, 32) == "69c4e0d86a7b0430d8cdb78070b4c55a"
    and C.aesDecrypt(C.aesEncrypt("Roborock on HC3 \1\255", "0123456789abcdef"), "0123456789abcdef") == "Roborock on HC3 \1\255"
end
