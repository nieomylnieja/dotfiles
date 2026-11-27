if not vim.g.neovide then
  return { border = "rounded" }
end

-- The eighth blocks touch the popup on the inside of each transparent border cell.
local border = vim.tbl_map(function(char)
  return { char, "NeovidePopupBorder" }
end, { " ", "▁", " ", "▏", " ", "▔", " ", "▕" })

return {
  border = border,
  sides = { "", "", "", border[4], "", "", "", border[8] },
}
