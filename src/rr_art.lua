-- rr_art.lua — the cards. Each is one SVG in a label, sent as a utf8 data URI (the pattern that renders on HC3 with useUiView=false).
RR = RR or {}
local A = {}
RR.art = A
local ESC = { ['"'] = "%22", ["!"] = "%21", ["#"] = "%23", ["$"] = "%24", ["%"] = "%25", ["&"] = "%26", ["'"] = "%27", [","] = "%2C", ["="] = "%3D", ["?"] = "%3F", ["@"] = "%40", ["\n"] = "", ["\r"] = "" }
local function img(svg) return '<img alt="Roborock" style="width:100%;max-width:640px;height:auto;" src="data:image/svg+xml;utf8,' .. svg:gsub(".", ESC) .. '">' end
local function x(s) return (tostring(s or ""):gsub("[&<>\"']", { ["&"] = "&amp;", ["<"] = "&lt;", [">"] = "&gt;", ['"'] = "&quot;", ["'"] = "&apos;" })) end
-- text that shrinks to stay inside w
local function txt(px, py, size, color, s, o)
  o = o or {}
  s = tostring(s or "")
  local n = utf8.len(s) or #s
  if o.w and n * size * 0.56 > o.w then size = math.max(11, o.w / (n * 0.56)) end
  return string.format('<text x="%g" y="%g" font-size="%.1f" fill="%s" font-weight="%s" text-anchor="%s">%s</text>', px, py, size, color, o.b and "700" or "400", o.a or "start", x(s))
end
local COLOR = { cleaning = "#2dd4bf", mopping = "#38bdf8", starting = "#2dd4bf", mapping = "#2dd4bf", returning = "#a78bfa", gowash = "#a78bfa", washing = "#38bdf8", emptying = "#fbbf24", drying = "#fb923c", charging = "#4ade80", charged = "#4ade80",
  ready = "#94a3b8", paused = "#fbbf24", error = "#f87171", chargeerr = "#f87171", offline = "#64748b", connecting = "#94a3b8" }
function A.color(act) return COLOR[act] or "#94a3b8" end

local function frame(h, accent, body)
  return '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 640 ' .. h .. '" width="640" height="' .. h .. '" font-family="Helvetica, Arial, sans-serif"><defs><linearGradient id="g" x1="0" y1="0" x2="1" y2="1"><stop offset="0" stop-color="#1e293b"/><stop offset="1" stop-color="#0b1220"/></linearGradient>'
    .. '<radialGradient id="h"><stop offset="0" stop-color="' .. accent .. '" stop-opacity=".38"/><stop offset="1" stop-color="' .. accent .. '" stop-opacity="0"/></radialGradient></defs><rect width="640" height="' .. h .. '" rx="22" fill="url(#g)"/>' .. body .. "</svg>"
end

-- robot seen from above; the ring is the battery
local function robot(cx, cy, accent, pct, moving)
  local len = 2 * math.pi * 92
  local spin = moving and '<animateTransform attributeName="transform" type="rotate" from="0 ' .. cx .. " " .. cy .. '" to="360 ' .. cx .. " " .. cy .. '" dur="4s" repeatCount="indefinite"/>' or ""
  return string.format('<circle cx="%d" cy="%d" r="128" fill="url(#h)"/><circle cx="%d" cy="%d" r="92" fill="none" stroke="#334155" stroke-width="9"/>', cx, cy, cx, cy)
    .. (pct and string.format('<circle cx="%d" cy="%d" r="92" fill="none" stroke="%s" stroke-width="9" stroke-linecap="round" stroke-dasharray="%.1f %.1f" transform="rotate(-90 %d %d)"/>', cx, cy, pct <= 20 and "#f87171" or accent, len * pct / 100, len, cx, cy) or "")
    .. string.format('<circle cx="%d" cy="%d" r="76" fill="#0f172a" stroke="#475569" stroke-width="2"/><path d="M%d %d a68 68 0 0 1 116 0" fill="none" stroke="#475569" stroke-width="5" stroke-linecap="round"/>', cx, cy, cx - 58, cy - 34)
    .. string.format('<circle cx="%d" cy="%d" r="27" fill="#1e293b" stroke="#64748b" stroke-width="2"/><circle cx="%d" cy="%d" r="9" fill="%s"/>', cx, cy - 6, cx, cy - 6, accent)
    .. string.format('<g><path d="M%d %d L%d %d A58 58 0 0 1 %d %d Z" fill="%s" fill-opacity="%s"/>%s</g>', cx, cy - 6, cx + 58, cy - 6, cx + 29, cy + 44, accent, moving and ".28" or "0", spin)
    .. string.format('<rect x="%d" y="%d" width="36" height="8" rx="4" fill="%s"/>', cx - 18, cy + 50, accent)
end

function A.hero(r, demo)
  local s, t = r.st, RR.t
  local c = A.color(s.act)
  local title = t("a_" .. s.act)
  if s.room and RR.CLEANING[s.act] then title = title .. " · " .. s.room end
  local sub
  if s.act == "error" or (s.dockError or 0) > 0 then
    local dock = (s.error or 0) == 0
    sub = t(RR.errorKey(dock and s.dockError or s.error, dock)) .. " (" .. math.floor(dock and s.dockError or s.error) .. ")"
  elseif s.act == "drying" and s.dryMinutes then sub = t("remaining", s.dryMinutes)
  elseif s.waterShort then sub = t("err_clean")
  else sub = r.product or r.model end
  local b = robot(138, 130, c, s.battery, RR.CLEANING[s.act])
    .. txt(276, 54, 19, "#94a3b8", r.name, { w = demo and 250 or 330 }) .. txt(276, 98, 32, "#f8fafc", title, { b = true, w = 335 }) .. txt(276, 128, 18, (s.act == "error" or (s.dockError or 0) > 0) and "#fca5a5" or "#94a3b8", sub, { w = 335 })
  if demo then b = b .. '<rect x="552" y="34" width="62" height="26" rx="13" fill="#fbbf24"/>' .. txt(583, 52, 14, "#1e293b", "DEMO", { b = true, a = "middle" }) end
  if RR.JOB[s.act] and s.percent and s.percent > 0 then
    b = b .. '<rect x="276" y="146" width="336" height="8" rx="4" fill="#334155"/>' .. string.format('<rect x="276" y="146" width="%.0f" height="8" rx="4" fill="%s"/>', 336 * math.min(100, s.percent) / 100, c)
  end
  local function tile(i, big, small) local px = 276 + (i - 1) * 116 return string.format('<rect x="%d" y="174" width="104" height="62" rx="14" fill="#ffffff" fill-opacity=".06"/>', px) .. txt(px + 52, 203, 22, "#f8fafc", big, { b = true, a = "middle", w = 94 }) .. txt(px + 52, 224, 13, "#94a3b8", small, { a = "middle", w = 94 }) end
  b = b .. tile(1, s.battery and (math.floor(s.battery) .. "%") or "–", t("battery")) .. tile(2, s.area and string.format("%g", s.area) or "–", "m²") .. tile(3, s.minutes or "–", t("minutes"))
  return img(frame(260, c, b))
end

-- onboarding: step 1..3, optional code digits
function A.steps(step, title, sub, code)
  local t, b = RR.t, ""
  for i, k in ipairs({ "step_account", "step_code", "step_done" }) do
    local px = 110 + (i - 1) * 210
    if i < 3 then b = b .. string.format('<rect x="%d" y="44" width="166" height="4" rx="2" fill="%s"/>', px + 22, i < step and "#2dd4bf" or "#334155") end
    b = b .. string.format('<circle cx="%d" cy="46" r="20" fill="%s"/>', px, i <= step and "#2dd4bf" or "#334155") .. txt(px, 53, 19, i <= step and "#0b1220" or "#94a3b8", i < step and "✓" or i, { b = true, a = "middle" }) .. txt(px, 88, 15, i <= step and "#e2e8f0" or "#64748b", t(k), { a = "middle" })
  end
  b = b .. txt(320, 142, 32, "#f8fafc", title, { b = true, a = "middle", w = 580 }) .. txt(320, 172, 18, "#94a3b8", sub, { a = "middle", w = 580 })
  if code then
    for i = 1, 6 do
      local px, d = 143 + (i - 1) * 60, code:sub(i, i)
      b = b .. string.format('<rect x="%d" y="192" width="50" height="58" rx="12" fill="#0b1220" stroke="%s" stroke-width="2"/>', px, i == #code + 1 and "#2dd4bf" or "#475569") .. txt(px + 25, 231, 30, "#f8fafc", d, { b = true, a = "middle" })
    end
  end
  return img(frame(code and 270 or 200, "#2dd4bf", b))
end

function A.info(s) return img(frame(56, "#4ade80", txt(320, 35, 18, "#94a3b8", s, { a = "middle", w = 590 }))) end

function A.care(r)
  local t, b, y = RR.t, "", 84
  b = txt(30, 44, 24, "#f8fafc", t("care"), { b = true }) .. txt(610, 44, 16, "#94a3b8", r.name, { a = "end", w = 300 })
  for _, k in ipairs({ { "main_brush_work_time", "c_main" }, { "side_brush_work_time", "c_side" }, { "filter_work_time", "c_filter" }, { "sensor_dirty_time", "c_sensor" } }) do
    local c = r.care and r.care[k[1]]
    local col = not c and "#475569" or c.pct <= 10 and "#f87171" or c.pct <= 30 and "#fbbf24" or "#4ade80"
    b = b .. txt(30, y, 18, "#e2e8f0", t(k[2]), { w = 280 }) .. txt(610, y, 16, "#94a3b8", c and (c.pct .. "% · " .. t("hours_left", c.left)) or t("no_data"), { a = "end" })
      .. string.format('<rect x="30" y="%d" width="580" height="10" rx="5" fill="#334155"/><rect x="30" y="%d" width="%.0f" height="10" rx="5" fill="%s"/>', y + 10, y + 10, c and math.max(10, 5.8 * c.pct) or 0, col)
    y = y + 48
  end
  if r.total then b = b .. txt(320, y + 4, 16, "#94a3b8", t("total", r.total.count, r.total.area, r.total.hours), { a = "middle", w = 580 }) end
  return img(frame(300, "#4ade80", b))
end
