-- =========================================================
-- Presets for Animations and Sounds
-- =========================================================
local ADDON_NAME, ns = ...

ns = ns or {}
_G[ADDON_NAME .. "_NS"] = ns

ns.BuiltinPresets = {
  pedro = {
    label = "PEDRO",
    texture = "pedro.tga",
    sound = "pedro.mp3",
    settings = {
      ANIM_FPS = 15,
      ANIM_FPS_RATIO = 0.8,
      FRAME_W = 256,
      FRAME_H = 256,
      NUM_FRAMES = 64,
      LOOP_SOUND = false,
      LOOP_ANIMATION = true,
    },
  },
  chipi = {
    label = "CHIPI",
    texture = "chipi.tga",
    sound = "chipi.mp3",
    settings = {
      ANIM_FPS = 15,
      ANIM_FPS_RATIO = 1.1,
      FRAME_W = 256,
      FRAME_H = 256,
      NUM_FRAMES = 14,
      LOOP_SOUND = false,
      LOOP_ANIMATION = true,
    },
  },
  kpop_golden = {
    label = "KPOP (GOLDEN)",
    texture = "kpop_golden.tga",
    sound = "kpop_golden.mp3",
    settings = {
      ANIM_FPS = 15,
      ANIM_FPS_RATIO = 0.9,
      FRAME_W = 256,
      FRAME_H = 256,
      NUM_FRAMES = 64,
      LOOP_SOUND = false,
      LOOP_ANIMATION = true,
    },
  },
  forthehorde = {
    label = "FOR THE HORDE",
    texture = "forthehorde.tga",
    sound = "forthehorde.mp3",
    settings = {
      ANIM_FPS = 15,
      ANIM_FPS_RATIO = 1.2,
      FRAME_W = 256,
      FRAME_H = 256,
      NUM_FRAMES = 50,
      LOOP_SOUND = false,
      LOOP_ANIMATION = false,
    },
  },
  oscar = {
    label = "OSCAR",
    texture = "oscar.tga",
    sound = "oscar.mp3",
    settings = {
      ANIM_FPS = 15,
      ANIM_FPS_RATIO = 0.8,
      FRAME_W = 256,
      FRAME_H = 256,
      NUM_FRAMES = 64,
      LOOP_SOUND = false,
      LOOP_ANIMATION = true,
    },
  },
  lizard = {
    label = "LIZARD",
    texture = "lizard.tga",
    sound = "lizard.mp3",
    settings = {
      ANIM_FPS = 15,
      ANIM_FPS_RATIO = 1.0,
      FRAME_W = 256,
      FRAME_H = 256,
      NUM_FRAMES = 64,
      LOOP_SOUND = false,
      LOOP_ANIMATION = true,
    },
  },
}

ns.CustomPresets = ns.CustomPresets or {}