-- =========================================================
-- AceConfig Options Panel
-- =========================================================

local ADDON_NAME, ns = ...
local LibStub = LibStub
local HOH = LibStub("AceAddon-3.0"):GetAddon("HighOnHaste")

ns = ns or _G[ADDON_NAME .. "_NS"] or {}

local points = {
  CENTER="CENTER",
  TOP="TOP", BOTTOM="BOTTOM", LEFT="LEFT", RIGHT="RIGHT",
  TOPLEFT="TOPLEFT", TOPRIGHT="TOPRIGHT", BOTTOMLEFT="BOTTOMLEFT", BOTTOMRIGHT="BOTTOMRIGHT",
}

local strata = {
  BACKGROUND="BACKGROUND",
  LOW="LOW",
  MEDIUM="MEDIUM",
  HIGH="HIGH",
  DIALOG="DIALOG",
  FULLSCREEN="FULLSCREEN",
  FULLSCREEN_DIALOG="FULLSCREEN_DIALOG",
  TOOLTIP="TOOLTIP",
}

local channels = {
  Master="Master",
  SFX="SFX",
  Music="Music",
  Ambience="Ambience",
  Dialog="Dialog",
}

local TEXTURE_FILES = {
  ["pedro.tga"] = "PEDRO",
  ["chipi.tga"] = "CHIPI",
  ["kpop_golden.tga"] = "KPOP (GOLDEN)",
  ["forthehorde.tga"] = "FOR THE HORDE",
  ["oscar.tga"] = "OSCAR",
  ["lizard.tga"] = "LIZARD",
}

local SOUND_FILES = {
  ["pedro.mp3"] = "PEDRO",
  ["chipi.mp3"] = "CHIPI",
  ["kpop_golden.mp3"] = "KPOP (GOLDEN)",
  ["forthehorde.mp3"] = "FOR THE HORDE",
  ["oscar.mp3"] = "OSCAR",
  ["lizard.mp3"] = "LIZARD",
}


local function GetPresetValues()
  local values = {}
  local presets = HOH:GetMediaPresets()

  for id, preset in pairs(presets) do
    values[id] = preset.label or id
  end

  return values
end

function HOH:ResetPosition()
  local p = self.db.profile
  local d = HOH.defaults.profile
  p.POINT = d.POINT
  p.RELPOINT = d.RELPOINT
  p.X = d.X
  p.Y = d.Y
  self:ApplyOverlayLayout()
end

function HOH:OnOptionChanged(key)
  -- keep changes immediate and predictable
  if key == "POLL_INTERVAL" then
    self:ReschedulePollTimer()
    return
  end

  if key == "INSTANCE_ONLY" or key == "USE_HASTE_APPROXIMATION" then
    self:ReschedulePollTimer()
    self:RefreshDetectionState()
    return
  end

  if key == "SCALE" or key == "SIZE" or key == "STRATA"
     or key == "POINT" or key == "RELPOINT" or key == "X" or key == "Y"
     or key == "UNLOCKED" then
    self:ApplyOverlayLayout()
    return
  end

  if key == "ANIM_FPS_RATIO" or key == "NUM_FRAMES" or key == "FRAME_W" or key == "FRAME_H"
     or key == "FRAMES_PER_ROW" or key == "SHEET_W" or key == "SHEET_H" or key == "ANIM_FPS_RATIO_OVERRIDE" or key == "OVERRIDE_ANIM_FPS_RATIO" then
    if self.lustActive then self:StartAnim() end
    return
  end

  if key == "MEDIA_PRESET" then
    self:ApplyMediaPreset(self.db.profile.MEDIA_PRESET)
    self:CalculateSpriteSheetLayout()
    self:ApplyTexture()

    if self.lustActive then
      self:StartAnim()
      if self.frameIndex then
        self:SetSpriteFrame(self.frameIndex)
      end
      self:StartSoundLoop()
    end
    return
  end

  if key == "SOUND_FILE_NAME"
  or key == "SOUND_FILE_NAME_OVERRIDE"
  or key == "USE_SOUND_FILE"
  or key == "OVERRIDE_SOUND"
  or key == "SOUND_CHANNEL"
  or key == "RANDOMIZE_SOUNDS"
  or key == "SOUND_ONLY" then
    if self.lustActive then
      self:StartSoundLoop()
    end
    return
  end
end

function HOH:SetupOptions()
  local AceConfig = LibStub("AceConfig-3.0")
  local AceConfigDialog = LibStub("AceConfigDialog-3.0")
  local AceDBOptions = LibStub("AceDBOptions-3.0")

  local function optGet(info)
    return HOH.db.profile[info[#info]]
  end

  local function optSet(info, value)
    local key = info[#info]
    HOH.db.profile[key] = value
    HOH:OnOptionChanged(key)
  end

  local function LineBreak(order)
    return { type = "description", name = "", order = order, width = "full" }
  end

local function StopCurrentTestAndApplyPreset(presetId)
  HOH.testMode = false
  HOH.lustActive = false

  if HOH.lustTimer then
    HOH:CancelTimer(HOH.lustTimer)
    HOH.lustTimer = nil
  end

  HOH:StopSoundLoop()
  HOH:StopAnim()

  if HOH.overlay then
    HOH.overlay:Hide()
  end

  HOH.lastFactor = HOH:GetHasteFactor()
  HOH.preLustFactor = nil

  HOH.db.profile.MEDIA_PRESET = presetId
  HOH:ApplyMediaPreset(presetId)
  HOH:CalculateSpriteSheetLayout()
  HOH:ApplyTexture()
  HOH:ApplyOverlayLayout()

  LibStub("AceConfigRegistry-3.0"):NotifyChange("HighOnHaste")
end


  local options = {
    type = "group",
    name = "HighOnHaste",
    args = {
      general = {
        type = "group",
        name = "General",
        order = 1,
        args = {
          selection = {
            type = "group",
            name = "Select & Test",
            inline = true,
            order = 1,
            args = {
              br0 = LineBreak(1.1), 
              preset = {
                type = "select",
                name = "",
                desc = "Select an animation + sound.",
                order = 2,
                values = GetPresetValues,
                get = function() return HOH.db.profile.MEDIA_PRESET end,
                set = function(_, v)
                StopCurrentTestAndApplyPreset(v)
                end,
              },
              test = {
                type = "execute",
                name = "Test overlay (toggle)",
                order = 3,
                func = function() HOH:ToggleTestMode() end,
              },
              br1 = LineBreak(3.4),
              randomize_sounds = {
                name = "Randomize sounds",
                desc = "Pick a random sound each time audio plays.",
                order = 3.5,
                type = "toggle",
                set = function(info, val)
                  HOH.db.profile.RANDOMIZE_SOUNDS = val
                  HOH:StopSoundLoop()
                  HOH:OnOptionChanged("RANDOMIZE_SOUNDS")
                end,
                get = function(info) return HOH.db.profile.RANDOMIZE_SOUNDS end
              },
              sound_only = {
                name = "Play sound only",
                desc = "Only play sound and not the animation on activation.",
                order = 3.6,
                type = "toggle",
                set = function(info, val)
                  HOH.db.profile.SOUND_ONLY = val
                  HOH:StopSoundLoop()
                  HOH:OnOptionChanged("SOUND_ONLY")
                end,
                get = function(info) return HOH.db.profile.SOUND_ONLY end
              },
              test_active_notice = {
                type = "description",
                name = "Test mode is ACTIVE",
                fontSize = "large",
                order = 4,
                width = "full",
                hidden = function() return not HOH.testMode end,
              },
            },
          },
          br11 = LineBreak(1.5), 
          size_position = {
            type = "group",
            name = "Size & Position",
            inline = true,
            order = 2,
            args = {
              size = {
                type = "range",
                name = "Size",
                order = 4,
                min = 0.1, max = 5, step = 0.1,
                get = function() return HOH.db.profile.SIZE / 256 end,
                set = function(_, v) HOH.db.profile.SIZE = v * 256; HOH:OnOptionChanged("SIZE") end,
              },
              br4 = LineBreak(4.1),
              br41 = LineBreak(4.2),
              position_description = {
                type = "description",
                name = "Position (from center of screen):",
                fontSize = "large",
                order = 5,
                width = "full",
              },
              x = {
                type = "range",
                name = "X offset",
                order = 6,
                min = -2000, max = 2000, step = 1,
                get = function() return HOH.db.profile.X end,
                set = function(_, v) HOH.db.profile.X = v; HOH:OnOptionChanged("X") end,
              },
              y = {
                type = "range",
                name = "Y offset",
                order = 7,
                min = -1000, max = 1000, step = 1,
                get = function() return HOH.db.profile.Y end,
                set = function(_, v) HOH.db.profile.Y = v; HOH:OnOptionChanged("Y") end,
              },
              drag_description = {
                type = "description",
                name = "You can also drag the overlay with your mouse when displayed.",
                fontSize = "medium",
                order = 8,
                width = "full",
              },
              resetpos = {
                type = "execute",
                name = "Reset position",
                order = 9,
                func = function() HOH:ResetPosition() end,
              },
              br41 = LineBreak(10),
            },
          },
          other = {
            type = "group",
            name = "Other",
            inline = true,
            order = 3,
            args = {
              toggleminimapbutton = {
                type = "execute",
                name = "Toggle minimap button",
                order = 11,
                func = function() HOH:ToggleMinimapButton() end,
              },
            },
          },
        },
      },
      advanced = {
        type = "group",
        name = "Advanced",
        order = 2,
        args = {
          detection = {
            type = "group",
            name = "Detection",
            inline = true,
            order = 2,
            args = {
              detect_instance_only = {
                name = "Instance Only",
                desc = "Only detect Bloodlust in instances.",
                order = 1,
                type = "toggle",
                set = function(info, val)
                  HOH.db.profile.INSTANCE_ONLY = val
                  HOH:OnOptionChanged("INSTANCE_ONLY")
                end,
                get = function(info) return HOH.db.profile.INSTANCE_ONLY end
              },
              br1 = LineBreak(1.1),
              use_haste_approximation = {
                name = "Use detection based on haste spikes",
                desc = "Use haste based detection.",
                order = 2,
                type = "toggle",
                width = "full",
                set = function(info, val)
                HOH.db.profile.USE_HASTE_APPROXIMATION = val
                HOH:OnOptionChanged("USE_HASTE_APPROXIMATION")
                end,
                get = function(info) return HOH.db.profile.USE_HASTE_APPROXIMATION end
              },
              haste_detection_info = {
                type = "description",
                name = "The detection of haste spikes to track Bloodlust is less reliable but can be used as a fallback if debuff-based detection fails for some reason.",
                fontSize = "medium",
                order = 2.1,
                width = "full",
                hidden = function() return HOH.db.profile.USE_HASTE_APPROXIMATION end,
              },
              br15 = LineBreak(2.1),
              startMin = {
                type = "range",
                name = "Haste increase min %",
                desc = "Minimum increase in haste to start detection.",
                order = 3,
                min = 0.1, max = 1, step = 0.01,
                isPercent = true,
                hidden = function() return not HOH.db.profile.USE_HASTE_APPROXIMATION end,
                get = function() return HOH.db.profile.START_RATIO_MIN - 1 end,
                set = function(_, v) HOH.db.profile.START_RATIO_MIN = 1 + v end,
              },
              br2 = LineBreak(3.1),
              endMax = {
                type = "range",
                name = "End %",
                desc = "End when your haste falls below this ratio of pre activation haste.",
                order = 4,
                min = 0.1, max = 1, step = 0.01,
                isPercent = true,
                hidden = function() return not HOH.db.profile.USE_HASTE_APPROXIMATION end,
                get = function() return HOH.db.profile.END_RATIO_MAX - 1 end,
                set = function(_, v) HOH.db.profile.END_RATIO_MAX = 1 + v end,
              },
              br3 = LineBreak(4.1),
              poll = {
                type = "range",
                name = "Poll interval (seconds)",
                desc = "Lower = more responsive, more CPU usage.",
                order = 5,
                min = 0.05, max = 1.00, step = 0.01,
                hidden = function() return not HOH.db.profile.USE_HASTE_APPROXIMATION end,
                get = function() return HOH.db.profile.POLL_INTERVAL end,
                set = function(_, v) HOH.db.profile.POLL_INTERVAL = v; HOH:OnOptionChanged("POLL_INTERVAL") end,
              },
            }
          },

          animation = {
            type = "group",
            name = "Animation",
            inline = true,
            order = 3,
            args = {
              override_speed = {
                name = "Override animation speed",
                desc = "Override the animation speed.",
                order = 1,
                type = "toggle",
                set = function(info, val)
                  HOH.db.profile.OVERRIDE_ANIM_FPS_RATIO = val
                  HOH:OnOptionChanged("OVERRIDE_ANIM_FPS_RATIO")
                end,
                get = function(info) return HOH.db.profile.OVERRIDE_ANIM_FPS_RATIO end
              },
              fps = {
                type = "range",
                name = "Animation Speed override",
                order = 2,
                min = 0.1, max = 3, step = 0.1,
                disabled = function() return not HOH.db.profile.OVERRIDE_ANIM_FPS_RATIO end,
                get = function() return HOH.db.profile.ANIM_FPS_RATIO_OVERRIDE end,
                set = function(_, v) HOH.db.profile.ANIM_FPS_RATIO_OVERRIDE = v; HOH:OnOptionChanged("ANIM_FPS_RATIO_OVERRIDE") end,
              },
            }
          },

          sound = {
            type = "group",
            name = "Sound",
            inline = true,
            order = 4,
            args = {
              override_sound = {
                name = "Override sound",
                desc = "Override the default sound.",
                order = 1,
                type = "toggle",
                set = function(info, val)
                  HOH.db.profile.OVERRIDE_SOUND = val
                  HOH:StopSoundLoop() 
                  HOH:OnOptionChanged("OVERRIDE_SOUND")
                end,
                get = function(info) return HOH.db.profile.OVERRIDE_SOUND end
              },
              select_sound = {
                type = "select",
                name = "Select Sound:",
                desc = "Select the sound file.",
                order = 4,
                disabled = function() return HOH.db.profile.RANDOMIZE_SOUNDS or not HOH.db.profile.OVERRIDE_SOUND end,
                values = SOUND_FILES,
                get = function() return HOH.db.profile.SOUND_FILE_NAME_OVERRIDE end,
                set = function(_, v)
                  HOH.db.profile.SOUND_FILE_NAME_OVERRIDE = strtrim(v or "")
                  HOH:StopSoundLoop()
                  HOH:OnOptionChanged("SOUND_FILE_NAME_OVERRIDE")
                end,
	            },
              channel = {
                type = "select",
                name = "Audio Channel",
                order = 5,
                values = channels,
                get = function() return HOH.db.profile.SOUND_CHANNEL end,
                set = function(_, v)
                  HOH.db.profile.SOUND_CHANNEL = v
                  HOH:OnOptionChanged("SOUND_CHANNEL")
                end,
              }
            }
          }
        }
      }
    }
  }

  AceConfig:RegisterOptionsTable("HighOnHaste", options)
  AceConfigDialog:AddToBlizOptions("HighOnHaste", "HighOnHaste")
end

function HOH:OpenOptions()
  local ACD = LibStub("AceConfigDialog-3.0")
  ACD:SetDefaultSize("HighOnHaste", 700, 520)
  ACD:Open("HighOnHaste")
end