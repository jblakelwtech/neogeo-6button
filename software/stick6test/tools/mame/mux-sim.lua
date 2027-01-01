-- Emulated 74HCT157 on P1: OUT0 (REG_POUTPUT bit 0) selects bank 1, where
-- the A/B lines carry MK/HK and C/D are tied high.
local f, out0 = 0, 0
local virt_mk, virt_hk = false, false
local function set(tag, name, v) manager.machine.ioport.ports[tag].fields[name]:set_value(v) end
local mem = manager.machine.devices[":maincpu"].spaces["program"]
wtap = mem:install_write_tap(0x380000, 0x380001, "out", function(o, d, m)
  if (m & 0x00ff) ~= 0 then out0 = d & 1 end
  return d
end)
rtap = mem:install_read_tap(0x300000, 0x300001, "mux", function(o, d, m)
  if out0 == 1 and (m & 0xff00) ~= 0 then
    local hi = (d >> 8) & 0xff
    local b = 0xf0
    if virt_mk then b = b & ~0x10 end
    if virt_hk then b = b & ~0x20 end
    hi = (hi & 0x0f) | b
    d = (d & 0x00ff) | (hi << 8)
  end
  return d
end)
emu.register_frame_done(function()
  f = f + 1
  if f == 200 then
    -- LP + MP + HP + LK on the real lines, MK + HK on the virtual bank-1 buttons,
    -- plus down-right and select: 9 inputs at once
    for _, n in ipairs({"P1 A","P1 B","P1 C","P1 D","P1 Down","P1 Right"}) do set(":ctrl1:joy:JOY", n, 1) end
    set(":ctrl1:joy:START_SELECT", "P1 Select", 1)
    virt_mk, virt_hk = true, true
  end
  if f == 220 then manager.machine.video:snapshot() end
  if f == 225 then manager.machine:exit() end
end)
