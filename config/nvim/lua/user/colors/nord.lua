local nord = {
  -- Polar Night
  black = "#2E3440", -- nord0
  dark_gray = "#3B4252", -- nord1
  gray = "#434C5E", -- nord2
  light_gray = "#4C566A", -- nord3
  light_gray_bright = "#616E88",
  -- Snow Storm
  darkest_white = "#D8DEE9", -- nord4
  darker_white = "#E5E9F0", -- nord5
  white = "#ECEFF4", -- nord6
  -- Frost
  teal = "#8FBCBB", -- nord7
  off_blue = "#88C0D0", -- nord8
  glacier = "#81A1C1", -- nord9
  blue = "#5E81AC", -- nord10
  -- Aurora
  red = "#BF616A", -- nord11
  orange = "#D08770", -- nord12
  yellow = "#EBCB8B", -- nord13
  green = "#A3BE8C", -- nord14
  purple = "#B48EAD", -- nord15
  none = "NONE",
}

-- Enable contrast sidebars, floating windows and popup menus
nord.sidebar = nord.dark_gray
nord.float = vim.g.neovide and "#202530" or "#343B48"

nord.cursorlinefg = nord.dark_gray

return nord
