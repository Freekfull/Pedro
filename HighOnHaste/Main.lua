local ADDON_NAME, ns = ...
local LibStub = LibStub

ns = ns or _G[ADDON_NAME .. "_NS"] or {}

local HOH = LibStub("AceAddon-3.0"):NewAddon(
  "HighOnHaste",
  "AceEvent-3.0",
  "AceConsole-3.0",
  "AceTimer-3.0"
)

-- =========================================================
-- Default Settings (AceDB)
-- =========================================================
HOH.defaults = {
  profile = {
    -- Detection thresholds
    START_RATIO_MIN = 1.27,
    END_RATIO_MAX   = 1.24,

    -- Polling fallback
    POLL_INTERVAL   = 0.20,

    -- Overlay placement / appearance
    STRATA          = "HIGH",
    POINT           = "CENTER",
    RELPOINT        = "CENTER",
    X               = 0,
    Y               = 300,
    SCALE           = 0.5,
    SIZE            = 256,
    UNLOCKED        = true, -- allow dragging

    -- Sprite sheet layout
    NUM_FRAMES      = 64,
    FRAME_W         = 256,
    FRAME_H         = 256,
    FRAMES_PER_ROW  = 8,

    -- Sheet dimensions (explicit)
    SHEET_W         = 2048,
    SHEET_H         = 2048,

    -- Animation
    ANIM_FPS        = 15,
    ANIM_FPS_RATIO  = 0.8,
    OVERRIDE_ANIM_FPS_RATIO = false,
    ANIM_FPS_RATIO_OVERRIDE = 1,
    LOOP_ANIMATION  = true,

    -- Sound
    USE_SOUND_FILE  = true,
    OVERRIDE_SOUND = false,
    RANDOMIZE_SOUNDS = false,
    SOUND_ONLY = false,
    SOUNDKIT_ID     = (SOUNDKIT and SOUNDKIT.RAID_WARNING) or nil,
    SOUND_CHANNEL   = "Master",
    LOOP_SOUND      = true,

    -- Minimap button
	  minimap = {
	    hide = false,
	    minimapPos = 220, -- degrees around the minimap
	  },

    -- Restric Detection
    INSTANCE_ONLY = false,
    USE_HASTE_APPROXIMATION = false,

    -- Files / Media
    FILE_PATH = "Interface\\AddOns\\HighOnHaste\\media\\",
    MEDIA_PRESET = "pedro",
    TEXTURE_FILE_NAME = "pedro.tga",
    SOUND_FILE_NAME = "pedro.mp3",
    SOUND_FILE_NAME_OVERRIDE = "pedro.mp3",
  },
  global = {
    lastSeenNoticeKey = nil,
  },
}

local defaults = HOH.defaults

local BLOODLUST_ACTIVE_SECONDS = 40

local BLOODLUST_DEBUFFS = {
  [57723]  = "Exhaustion",
  [390435] = "Exhaustion",
  [57724]  = "Sated",
  [80354]  = "Temporal Displacement",
  [95809]  = "Insanity",
  [160455] = "Fatigued",
  [264689] = "Fatigued",
}

-- =========================================================
-- Popup Dialogs
-- =========================================================

HOH.UPDATE_NOTICE_KEY = "0.5.2"

local POPUP_KEY = "HIGHONHASTE_UPDATED_NOTICE"

local UPDATE_NOTICE_TEXT = [[HighOnHaste minor Update

+ added option to randomize sounds
+ added option to play sound only]]

StaticPopupDialogs[POPUP_KEY] = {
  text = UPDATE_NOTICE_TEXT,
  button1 = OKAY,
  timeout = 0,
  whileDead = true,
  hideOnEscape = true,
  preferredIndex = 3,
}

function HOH:MaybeShowManualNotice()
  local g = self.db.global
  local key = self.UPDATE_NOTICE_KEY

  if not key or key == "" then return end
  if g.lastSeenNoticeKey == key then return end

  local dlg = StaticPopup_Show(POPUP_KEY)
  if dlg then
    -- mark as seen immediately so it won't re-show on /reload
    g.lastSeenNoticeKey = key
  end
end

-- =========================================================
-- Helpers
-- =========================================================
local function FloorDiv(a, b)
  if type(a) ~= "number" or type(b) ~= "number" or b <= 0 then return 0 end
  return math.floor((a / b) + 1e-6)
end

function HOH:ComputeSheetMetrics(sheetW, sheetH)
  local p = self.db.profile
  local cols = FloorDiv(sheetW, p.FRAME_W)
  local rows = FloorDiv(sheetH, p.FRAME_H)

  -- capacity of the sheet
  local capacity = cols * rows

  -- if you still want to allow "NUM_FRAMES" to be smaller than capacity, keep it:
  local numFrames = (type(p.NUM_FRAMES) == "number" and p.NUM_FRAMES > 0)
      and math.min(p.NUM_FRAMES, capacity)
      or capacity

  return sheetW, sheetH, cols, rows, numFrames
end

function HOH:CalculateSpriteSheetLayout()
  local p = self.db.profile

  if self._sheetProbeTimer then return false end

  local path = self:BuildMediaPath(p.TEXTURE_FILE_NAME)
  local probe = UIParent:CreateTexture(nil, "BACKGROUND")
  probe:SetTexture(path)

  self._sheetProbeTimer = self:ScheduleRepeatingTimer(function()
    if probe.IsObjectLoaded and probe:IsObjectLoaded() then
      local w, h = probe:GetSize()

      -- cleanup
      probe:SetTexture(nil)
      if self._sheetProbeTimer then
        self:CancelTimer(self._sheetProbeTimer)
        self._sheetProbeTimer = nil
      end

      -- sanity
      if type(w) ~= "number" or type(h) ~= "number" or w <= 0 or h <= 0 then
        -- fall back to something safe; you can also Print an error here
        w, h = p.FRAME_W, p.FRAME_H
      end

      local sheetW, sheetH, cols, rows, numFrames = self:ComputeSheetMetrics(w, h)
      self.sheetW, self.sheetH = sheetW, sheetH
      self.framesPerRow = cols
      self.sheetRows = rows
      numFrames = math.max(1, numFrames)
      self.numFrames = numFrames

    end
  end, 0.05)
end

function HOH:GetAddonVersion()
  -- Retail has C_AddOns; classic-era variants may not
  if C_AddOns and C_AddOns.GetAddOnMetadata then
    return C_AddOns.GetAddOnMetadata(ADDON_NAME, "Version")
  end
  return GetAddOnMetadata(ADDON_NAME, "Version")
end

local function Trim(s)
  return (s and strtrim(s)) or ""
end

function HOH:BuildMediaPath(fileName)
  local p = self.db.profile
  local base = Trim(p.FILE_PATH)
  local name = Trim(fileName)

  if base == "" then return name end
  -- ensure trailing backslash
  if base:sub(-1) ~= "\\" then base = base .. "\\" end
  return base .. name
end

local function IsNumber(n) return type(n) == "number" and n == n end

function HOH:GetHasteFactor()
  local hastePct = UnitSpellHaste("player") or 0
  return 1 + (hastePct / 100)
end

function HOH:GetAvailableSoundFiles()
  return {
    "pedro.mp3",
    "chipi.mp3",
    "kpop_golden.mp3",
    "forthehorde.mp3",
    "oscar.mp3",
    "lizard.mp3",
  }
end

function HOH:GetRandomSoundFile()
  local soundFiles = self:GetAvailableSoundFiles()
  local count = #soundFiles

  if count == 0 then
    return nil
  end

  local index = math.random(count)

  if count > 1 and self.lastRandomSoundIndex == index then
    index = (index % count) + 1
  end

  self.lastRandomSoundIndex = index
  return soundFiles[index]
end

function HOH:PlayLustSoundOnce()
  local p = self.db.profile
  local willPlay, handle

  if p.RANDOMIZE_SOUNDS then
    local randomSoundFile = self:GetRandomSoundFile()
    local soundPath = randomSoundFile and self:BuildMediaPath(randomSoundFile) or nil

    if soundPath and soundPath ~= "" then
      willPlay, handle = PlaySoundFile(soundPath, p.SOUND_CHANNEL)
    end
  elseif p.OVERRIDE_SOUND then
    local soundPath = self:BuildMediaPath(p.SOUND_FILE_NAME_OVERRIDE)
    if soundPath ~= "" then
      willPlay, handle = PlaySoundFile(soundPath, p.SOUND_CHANNEL)
    end
  elseif p.USE_SOUND_FILE then
    local soundPath = self:BuildMediaPath(p.SOUND_FILE_NAME)
    if soundPath ~= "" then
      willPlay, handle = PlaySoundFile(soundPath, p.SOUND_CHANNEL)
    end
  elseif p.SOUNDKIT_ID then
    willPlay, handle = PlaySound(p.SOUNDKIT_ID, p.SOUND_CHANNEL)
  end

  if willPlay and handle then
    self.soundHandle = handle
  end

  return willPlay, handle
end

function HOH:StartSoundLoop()
  if self.soundLoopTimer then
    self:CancelTimer(self.soundLoopTimer)
    self.soundLoopTimer = nil
  end

  if self.soundEndTimer then
    self:CancelTimer(self.soundEndTimer)
    self.soundEndTimer = nil
  end

  self:PlayLustSoundOnce()

  if not self.db.profile.LOOP_SOUND then
    self.soundEndTimer = self:ScheduleRepeatingTimer(function()
      local handle = self.soundHandle
      local playing = false

      if handle and C_Sound and C_Sound.IsPlaying then
        playing = C_Sound.IsPlaying(handle)
      end

      if not playing then
        self:CancelTimer(self.soundEndTimer)
        self.soundEndTimer = nil
        self.soundHandle = nil

        if self.testMode then
          self:SetTestMode(false)
        end
      end
    end, 0.05)

    return
  end

  self.soundLoopTimer = self:ScheduleRepeatingTimer(function()
    if not self.lustActive then
      self:StopSoundLoop()
      return
    end

    local handle = self.soundHandle
    local playing = false

    if handle and C_Sound and C_Sound.IsPlaying then
      playing = C_Sound.IsPlaying(handle)
    end

    if not playing then
      self:PlayLustSoundOnce()
    end
  end, 0.10)
end

function HOH:StopSoundLoop()
  if self.soundLoopTimer then
    self:CancelTimer(self.soundLoopTimer)
    self.soundLoopTimer = nil
  end

  if self.soundEndTimer then
    self:CancelTimer(self.soundEndTimer)
    self.soundEndTimer = nil
  end

  if self.soundHandle then
    StopSound(self.soundHandle, 150)
    self.soundHandle = nil
  end
end
-- =========================================================
-- Media Preset Helpers
-- =========================================================
function HOH:GetMediaPresets()
  local presets = {}

  if ns.BuiltinPresets then
    for id, preset in pairs(ns.BuiltinPresets) do
      presets[id] = preset
    end
  end
  return presets
end

function HOH:GetMediaPreset(presetId)
  local presets = self:GetMediaPresets()
  return presetId and presets[presetId]
end

function HOH:ApplyMediaPreset(presetId)
  local preset = self:GetMediaPreset(presetId)
  if not preset then return false end

  local p = self.db.profile
  p.MEDIA_PRESET = presetId

  if preset.texture then
    p.TEXTURE_FILE_NAME = preset.texture
  end

  if preset.sound then
    p.SOUND_FILE_NAME = preset.sound
  end

  if preset.settings then
    for key, value in pairs(preset.settings) do
      p[key] = value
    end
  end

  return true
end

function HOH:GuessPresetFromLegacyValues()
  local p = self.db.profile
  local presets = self:GetMediaPresets()

  for id, preset in pairs(presets) do
    if preset.texture == p.TEXTURE_FILE_NAME and preset.sound == p.SOUND_FILE_NAME then
      p.MEDIA_PRESET = id
      return id
    end
  end

  return nil
end

-- =========================================================
-- Overlay + Animation
-- =========================================================
function HOH:CreateOverlay()
  if self.overlay then return end

  local overlay = CreateFrame("Frame", nil, UIParent)
  overlay:Hide()

  local tex = overlay:CreateTexture(nil, "ARTWORK")
  tex:SetAllPoints()

  self.overlay = overlay
  self.tex = tex

  -- Drag handlers (enabled/disabled via UNLOCKED)
  overlay:SetMovable(true)
  overlay:RegisterForDrag("LeftButton")
  overlay:SetScript("OnDragStart", function(frame)
    if not self.db.profile.UNLOCKED then return end
    frame:StartMoving()
  end)
  overlay:SetScript("OnDragStop", function(frame)
    frame:StopMovingOrSizing()
    if not self.db.profile.UNLOCKED then return end

    local point, _, relPoint, x, y = frame:GetPoint(1)
    local p = self.db.profile
    p.POINT = point or p.POINT
    p.RELPOINT = relPoint or p.RELPOINT
    p.X = x or p.X
    p.Y = y or p.Y
  end)

  self:ApplyOverlayLayout()
  self:ApplyTexture()
end

function HOH:ApplyOverlayLayout()
  local p = self.db.profile
  local overlay = self.overlay
  if not overlay then return end

  overlay:SetFrameStrata(p.STRATA)
  overlay:SetScale(p.SCALE)
  overlay:SetSize(p.SIZE, p.SIZE)

  overlay:ClearAllPoints()
  overlay:SetPoint(p.POINT, UIParent, p.RELPOINT, p.X, p.Y)

  overlay:EnableMouse(p.UNLOCKED)
end

function HOH:ApplyTexture()
  local p = self.db.profile
  if self.tex then
    local path = self:BuildMediaPath(p.TEXTURE_FILE_NAME)
    self.tex:SetTexture(path)
    self.tex:SetTexCoord(0, 1, 0, 1)
  end
end

function HOH:SetSpriteFrame(i)
  local p = self.db.profile
  local tex = self.tex
  if not tex or not self.framesPerRow or not self.sheetW or not self.sheetH or not self.numFrames then return end

  i = i % self.numFrames

  local col = i % self.framesPerRow
  local row = math.floor(i / self.framesPerRow)

  local left   = (col * p.FRAME_W) / self.sheetW
  local right  = ((col + 1) * p.FRAME_W) / self.sheetW
  local top    = (row * p.FRAME_H) / self.sheetH
  local bottom = ((row + 1) * p.FRAME_H) / self.sheetH

  tex:SetTexCoord(left, right, top, bottom)
end

function HOH:AnimOnUpdate(_, elapsed)
  self.animAccum = self.animAccum + elapsed

  local p = self.db.profile
  local frameCount = self.numFrames or p.NUM_FRAMES or 1
  local lastFrame = frameCount - 1

  while self.animAccum >= self.secondsPerFrame do
    self.animAccum = self.animAccum - self.secondsPerFrame

    if p.LOOP_ANIMATION then
      self.frameIndex = (self.frameIndex + 1) % frameCount
      self:SetSpriteFrame(self.frameIndex)
    else
      if self.frameIndex < lastFrame then
        self.frameIndex = self.frameIndex + 1
        self:SetSpriteFrame(self.frameIndex)
      else
        self:StopAnim()
        self.overlay:Hide()
        break
      end
    end
  end
end

function HOH:StartAnim()
  local p = self.db.profile

  if p.OVERRIDE_ANIM_FPS_RATIO then
    self.secondsPerFrame = 1 / math.max(1, (p.ANIM_FPS * p.ANIM_FPS_RATIO_OVERRIDE))
  else
    self.secondsPerFrame = 1 / math.max(1, (p.ANIM_FPS * p.ANIM_FPS_RATIO))
  end
  self.animAccum = 0
  self.frameIndex = 0

  self:SetSpriteFrame(self.frameIndex)
  self.overlay:SetScript("OnUpdate", function(frame, elapsed)
    self:AnimOnUpdate(frame, elapsed)
  end)
end

function HOH:StopAnim()
  if self.overlay then
    self.overlay:SetScript("OnUpdate", nil)
  end
end

-- =========================================================
-- Detection
-- =========================================================
function HOH:IsDetectionAllowed()
  local p = self.db.profile

  -- restriction disabled -> always allow
  if not p.INSTANCE_ONLY then
    return true
  end

  local inInstance, instanceType = IsInInstance()

  -- only allow in dungeon/raid style PvE instances
  return inInstance and (instanceType == "party" or instanceType == "raid")
end

function HOH:SetActive(active)
  if not active and self.lustTimer then
    self:CancelTimer(self.lustTimer)
    self.lustTimer = nil
  end

  if active == self.lustActive then return end
  self.lustActive = active

  if active then
    self:StartSoundLoop()
    if not self.db.profile.SOUND_ONLY then
      self.overlay:Show()
      self:StartAnim()
    end
  else
    self:StopSoundLoop()
    self:StopAnim()
    self.overlay:Hide()
  end
end

function HOH:IsUsingHasteApproximation()
  return self.db and self.db.profile and self.db.profile.USE_HASTE_APPROXIMATION
end

function HOH:GetPlayerDebuffBySpellID(spellID)
  if C_UnitAuras and C_UnitAuras.GetPlayerAuraBySpellID then
    return C_UnitAuras.GetPlayerAuraBySpellID(spellID)
  end

  if AuraUtil and AuraUtil.FindAuraBySpellID then
    local name, icon, applications, debuffType, duration, expirationTime, sourceUnit, isStealable,
      nameplateShowPersonal, foundSpellID, canApplyAura, isBossDebuff, castByPlayer,
      nameplateShowAll, timeMod, value1, value2, value3 =
      AuraUtil.FindAuraBySpellID(spellID, "player", "HARMFUL")

    if name then
      return {
        name = name,
        icon = icon,
        applications = applications,
        debuffType = debuffType,
        duration = duration,
        expirationTime = expirationTime,
        sourceUnit = sourceUnit,
        spellId = foundSpellID or spellID,
        isBossAura = isBossDebuff,
        isFromPlayerOrPlayerPet = castByPlayer,
        timeMod = timeMod,
        points = { value1, value2, value3 },
      }
    end
  end
end

function HOH:FindLustLockoutAura()
  for spellID in pairs(BLOODLUST_DEBUFFS) do
    local aura = self:GetPlayerDebuffBySpellID(spellID)
    if aura then
      aura.spellId = aura.spellId or spellID
      return aura
    end
  end
end

function HOH:StartTimedLust(duration)
  duration = tonumber(duration) or BLOODLUST_ACTIVE_SECONDS
  if duration <= 0 then
    self:SetActive(false)
    return
  end

  if self.lustTimer then
    self:CancelTimer(self.lustTimer)
    self.lustTimer = nil
  end

  self:SetActive(true)

  self.lustTimer = self:ScheduleTimer(function()
    self.lustTimer = nil
    if not self.testMode then
      self:SetActive(false)
    end
  end, duration)
end

function HOH:ResetDetectionState()
  self.lastFactor = nil
  self.preLustFactor = nil
  self.hadLustDebuff = nil

  if self.lustTimer then
    self:CancelTimer(self.lustTimer)
    self.lustTimer = nil
  end

  if not self.testMode then
    self:SetActive(false)
  end
end

function HOH:UpdateHasteApproxDetection()
  local p = self.db.profile

  -- manual test mode overrides automatic detection rules
  if self.testMode then
    -- keep haste baseline fresh so detection resumes cleanly after test mode ends
    self.lastFactor = self:GetHasteFactor()
    return
  end

  -- block automatic detection outside instances if enabled
  if not self:IsDetectionAllowed() then
    self.lastFactor = nil
    self.preLustFactor = nil
    self:SetActive(false)
    return
  end

  local cur = self:GetHasteFactor()

  if not self.lastFactor then
    self.lastFactor = cur
    return
  end

  local ratio = cur / self.lastFactor

  if not self.lustActive then
    if ratio >= p.START_RATIO_MIN then
      self.preLustFactor = self.lastFactor
      self:SetActive(true)
    end
  else
    if self.preLustFactor and cur <= (self.preLustFactor * p.END_RATIO_MAX) then
      self.preLustFactor = nil
      self:SetActive(false)
    end
  end

  self.lastFactor = cur
end

function HOH:UpdateDebuffDetection(isStartupSync)
  -- manual test mode overrides automatic detection rules
  if self.testMode then
    return
  end

  if not self:IsDetectionAllowed() then
    self.hadLustDebuff = nil
    self:SetActive(false)
    return
  end

  local aura = self:FindLustLockoutAura()
  local hasDebuff = aura ~= nil

  if aura and aura.duration and aura.duration > 0 and aura.expirationTime and aura.expirationTime > 0 then
    local startedAt = aura.expirationTime - aura.duration
    local remaining = (startedAt + BLOODLUST_ACTIVE_SECONDS) - GetTime()

    self.hadLustDebuff = true

    if remaining > 0 then
      self:StartTimedLust(remaining)
    else
      self:SetActive(false)
    end
    return
  end

  if isStartupSync then
    self.hadLustDebuff = hasDebuff
    return
  end

  if hasDebuff and not self.hadLustDebuff then
    self:StartTimedLust(BLOODLUST_ACTIVE_SECONDS)
  end

  self.hadLustDebuff = hasDebuff
end

function HOH:UpdateDetection()
  if self:IsUsingHasteApproximation() then
    self:UpdateHasteApproxDetection()
  else
    self:UpdateDebuffDetection(false)
  end
end

function HOH:RefreshDetectionState()
  self:ResetDetectionState()

  if self:IsUsingHasteApproximation() then
    self:UpdateHasteApproxDetection()
  else
    self:UpdateDebuffDetection(true)
  end
end

-- =========================================================
-- AceEvent handlers
-- =========================================================
function HOH:ZONE_CHANGED_NEW_AREA()
  self:RefreshDetectionState()
end

function HOH:UNIT_AURA(_, unit)
  if unit ~= "player" or self:IsUsingHasteApproximation() then return end
  self:UpdateDebuffDetection(false)
end

function HOH:UNIT_SPELL_HASTE(_, unit)
  if unit ~= "player" then return end
  self:UpdateDetection()
end

function HOH:COMBAT_RATING_UPDATE()
  self:UpdateDetection()
end

function HOH:PLAYER_ENTERING_WORLD()
  self.lustActive = false
  self:RefreshDetectionState()
end

-- =========================================================
-- Poll Timer
-- =========================================================
function HOH:ReschedulePollTimer()
  if self.pollTimer then
    self:CancelTimer(self.pollTimer)
    self.pollTimer = nil
  end

  if not self:IsUsingHasteApproximation() then
    return
  end

  local interval = self.db.profile.POLL_INTERVAL
  interval = (IsNumber(interval) and interval > 0) and interval or 0.10
  self.pollTimer = self:ScheduleRepeatingTimer("UpdateHasteApproxDetection", interval)
end

-- =========================================================
-- Slash command (AceConsole)
-- =========================================================
function HOH:ChatCommand(input)
  local msg = (input or ""):lower()
  local cmd, arg = msg:match("^(%S+)%s*(.-)$")

  if cmd == "options" or cmd == "config" then
    self:OpenOptions()
    return
  end

  if cmd == "test" then
    self:ToggleTestMode()
    self:Print(self.testMode and "test mode on" or "test mode off")
    return
  end

  if cmd == "notice" then
    StaticPopup_Show(POPUP_KEY)
    return
  end

  if cmd == "noticereset" then
    self.db.global.lastSeenNoticeKey = nil
    self:Print("Notice reset.")
    return
  end

  if cmd == "minimap" then
    if arg == "hide" then
      self:SetMinimapButtonShown(false)
      self:Print("Minimap button hidden.")
    elseif arg == "show" then
      self:SetMinimapButtonShown(true)
      self:Print("Minimap button shown.")
    else
      self:ToggleMinimapButton()
      self:Print("Minimap button toggled.")
    end
    return
  end

  self:Print("HighOnHaste commands:")
  self:Print("  /hoh options - open options panel")
  self:Print("  /hoh test    - toggle overlay and play sound (for testing)")
  self:Print("  /hoh minimap - toggle minimap button on or off")
end

-- =========================================================
-- Minimap Button (LibDataBroker + LibDBIcon)
-- =========================================================
function HOH:SetupMinimapButton()
  local LDB = LibStub("LibDataBroker-1.1", true)
  local DBIcon = LibStub("LibDBIcon-1.0", true)
  if not LDB or not DBIcon then
    -- libs not present; safely do nothing
    return
  end

  local iconPath = "Interface\\AddOns\\HighOnHaste\\media\\hoh_icon.tga"

  self.ldbObject = LDB:NewDataObject("HighOnHaste", {
    type = "data source",
    text = "HOH",
    icon = iconPath,

    OnClick = function(_, button)
      if button == "LeftButton" then
        -- open options if you have it, otherwise fall back to test toggle
        if self.OpenOptions then
          self:OpenOptions()
        else
          self:SetActive(not self.lustActive)
        end
      elseif button == "RightButton" then
        -- handy: right click = test toggle
        self:ToggleTestMode()
      end
    end,

    OnTooltipShow = function(tooltip)
      tooltip:AddLine("HighOnHaste")
      tooltip:AddLine("Left-Click: Options", 1, 1, 1)
      tooltip:AddLine("Right-Click: Test toggle", 1, 1, 1)
    end,
  })

  self.dbIcon = DBIcon
  DBIcon:Register("HighOnHaste", self.ldbObject, self.db.profile.minimap)
end

function HOH:SetMinimapButtonShown(shown)
  if not self.dbIcon then return end
  self.db.profile.minimap.hide = not shown

  if shown then
    self.dbIcon:Show("HighOnHaste")
  else
    self.dbIcon:Hide("HighOnHaste")
  end
end

function HOH:ToggleMinimapButton()
  self:SetMinimapButtonShown(self.db.profile.minimap.hide)
end

function HOH:SetTestMode(enabled)
  enabled = not not enabled

  if enabled == self.testMode then return end
  self.testMode = enabled

  if enabled then
    self:SetActive(true)
  else
    self:SetActive(false)
    self.lastFactor = self:GetHasteFactor()
    self.preLustFactor = nil
  end

  LibStub("AceConfigRegistry-3.0"):NotifyChange("HighOnHaste")
end

function HOH:ToggleTestMode()
  self:SetTestMode(not self.testMode)
end

-- =========================================================
-- AceAddon lifecycle
-- =========================================================
function HOH:OnInitialize()
  self.db = LibStub("AceDB-3.0"):New("HighOnHasteDB", defaults, true)

  local p = self.db.profile

  -- migrate older saved variables if needed
  if not p.MEDIA_PRESET then
    self:GuessPresetFromLegacyValues()
  end

  if p.MEDIA_PRESET then
    self:ApplyMediaPreset(p.MEDIA_PRESET)
  end

  self:SetupMinimapButton()
  self:CalculateSpriteSheetLayout()

  self.lastFactor = nil
  self.lustActive = false
  self.preLustFactor = nil
  self.testMode = false

  self:CreateOverlay()
  self:RegisterChatCommand("hoh", "ChatCommand")
  self:SetupOptions()
end

function HOH:OnEnable()
  self:RegisterEvent("ZONE_CHANGED_NEW_AREA")
  self:RegisterEvent("PLAYER_ENTERING_WORLD")
  self:RegisterEvent("UNIT_AURA")
  self:RegisterEvent("UNIT_SPELL_HASTE")
  self:RegisterEvent("COMBAT_RATING_UPDATE")

  self:ReschedulePollTimer()
  self:RefreshDetectionState()

  self:MaybeShowManualNotice()
end

function HOH:OnDisable()
  if self.pollTimer then
    self:CancelTimer(self.pollTimer)
    self.pollTimer = nil
  end
  if self.lustTimer then
    self:CancelTimer(self.lustTimer)
    self.lustTimer = nil
  end
  self:SetActive(false)
end
