local api = vim.api
local blame = require("gitsigns.current_line_blame")
local group = "gitsigns.current_line_blame"

local function refresh_visible()
  if vim.b.gitsigns_blame_line_dict then blame.update(api.nvim_get_current_buf()) end
end

local function configure()
  local moves = { group = group, event = "CursorMoved" }
  local handler = api.nvim_get_autocmds(moves)[1]
  if not handler then return end

  -- Gitsigns clears the visible hint before its asynchronous lookup on every
  -- CursorMoved. Keep its normal handler for a new line.
  api.nvim_clear_autocmds(moves)
  api.nvim_create_autocmd("CursorMoved", {
    group = group,
    callback = function(event)
      local shown = vim.b[event.buf].gitsigns_blame_line_dict
      local row = api.nvim_win_get_cursor(0)[1]
      if shown and shown.final_lnum == row and vim.fn.foldclosed(row) == -1 then return end
      handler.callback(event)
    end,
  })

  -- Replace the mark in place when the relative time or Git state changes.
  api.nvim_create_autocmd("CursorHold", { group = group, callback = refresh_visible })
  api.nvim_create_autocmd("User", {
    group = group,
    pattern = "GitSignsUpdate",
    callback = function(event)
      if not event.data or event.data.buffer == api.nvim_get_current_buf() then refresh_visible() end
    end,
  })
end

configure()
-- Toggling blame recreates its autocmd group.
require("gitsigns.config").subscribe({ "current_line_blame", "current_line_blame_opts" }, configure)
