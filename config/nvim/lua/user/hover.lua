local M = {}
local ns = vim.api.nvim_create_namespace("user.hover")
local caps = { "", "", "", { "", "HoverCap" }, "", "", "", { "", "HoverCap" } }
local float = require("user.float")

local function symbol_start(win)
  local row, col = unpack(vim.api.nvim_win_get_cursor(win))
  local pos = { row - 1, col }
  local hover_ns = vim.api.nvim_get_namespaces()["nvim.lsp.hover_range"]
  if hover_ns then
    local mark = vim.api.nvim_buf_get_extmarks(0, hover_ns, pos, pos, { overlap = true, limit = 1 })[1]
    if mark then
      return vim.fn.screenpos(win, mark[2] + 1, mark[3] + 1)
    end
  end
  local start = vim.fn.match(vim.api.nvim_get_current_line(), ([[\k*\%%%dc\k]]):format(col + 1))
  return vim.fn.screenpos(win, row, start >= 0 and start + 1 or col + 1)
end

local function text_area()
  local win = vim.api.nvim_get_current_win()
  local info = vim.fn.getwininfo(win)[1]
  local start = symbol_start(win)
  local above = start.row > 0 and start.row - info.winrow - info.winbar or vim.fn.winline() - 1
  local below = info.height - above - 1
  local col = math.max(info.textoff, start.col - info.wincol)
  -- Wrap at the right edge before shifting the hover away from its symbol.
  local width = math.min(88, info.width - info.textoff - 2, math.max(32, info.width - col - 2))
  local available = math.max(above, below)
  local border, border_rows = caps, 0
  if vim.g.neovide then
    border_rows = available >= 3 and 2 or 0
    border = border_rows == 2 and float.border or float.sides
  end
  return {
    left = info.textoff, right = info.width, col = col,
    above = above, below = below,
    border = border, border_rows = border_rows,
    max_width = width,
    max_height = math.min(20, available - border_rows),
  }
end

function M.open()
  local area = text_area()
  if area.max_width < 1 or area.max_height < 1 then
    vim.notify("Window is too small for hover documentation")
    return
  end
  vim.lsp.buf.hover({ border = area.border, anchor_bias = "above", max_width = area.max_width, max_height = area.max_height })
end

-- A native top or bottom border costs a whole text row. Draw the two edges
-- behind the content so the bevels share its first and last rows.
local function draw_edges(win, width, height)
  local edge = vim.w[win].hover_edge
  if height == 1 then
    if edge and vim.api.nvim_win_is_valid(edge) then
      vim.api.nvim_win_close(edge, true)
      vim.w[win].hover_edge = nil
    end
    return
  end
  local config = {
    relative = "win", win = win, row = 0, col = -1, width = width + 2, height = height,
    focusable = false, mouse = false, style = "minimal", border = "none",
    zindex = vim.api.nvim_win_get_config(win).zindex - 1,
  }
  local buf
  if edge and vim.api.nvim_win_is_valid(edge) then
    if vim.api.nvim_win_get_width(edge) == width + 2 and vim.api.nvim_win_get_height(edge) == height then
      return
    end
    vim.api.nvim_win_set_config(edge, config)
    buf = vim.api.nvim_win_get_buf(edge)
  else
    buf = vim.api.nvim_create_buf(false, true)
    vim.bo[buf].bufhidden = "wipe"
    config.noautocmd = true
    edge = vim.api.nvim_open_win(buf, false, config)
    vim.w[win].hover_edge = edge
    vim.wo[edge].winhighlight = "Normal:HoverCap,NormalFloat:HoverCap"
    vim.api.nvim_create_autocmd("WinClosed", { pattern = tostring(win), once = true, callback = function()
      if vim.api.nvim_win_is_valid(edge) then vim.api.nvim_win_close(edge, true) end
    end })
  end
  local gap = string.rep(" ", width)
  local rows = { "🭁" .. gap .. "🭌" }
  for _ = 2, height - 1 do rows[#rows + 1] = "█" .. gap .. "█" end
  rows[height] = "🭒" .. gap .. "🭝"
  vim.api.nvim_buf_set_lines(buf, 0, -1, false, rows)
end

function M.place(win)
  local cfg = vim.api.nvim_win_get_config(win)
  local area = vim.api.nvim_win_call(cfg.win, text_area)
  if area.max_width < 1 or area.max_height < 1 then
    vim.api.nvim_win_close(win, true)
    return
  end
  local width = math.min(cfg.width, area.max_width)
  if width ~= cfg.width then vim.api.nvim_win_set_width(win, width) end
  local wanted = vim.api.nvim_win_text_height(win, { max_height = 20 }).all
  local above = area.above >= math.min(wanted, 3) + area.border_rows or area.above >= area.below
  local height = math.max(1, math.min(wanted, (above and area.above or area.below) - area.border_rows))
  local col = math.max(area.left, math.min(area.col, area.right - width - 2))
  local bevels = not vim.g.neovide and height > 1
  vim.api.nvim_win_set_config(win, {
    relative = "win", win = cfg.win, anchor = above and "SW" or "NW",
    row = above and area.above or area.above + 1, col = bevels and col + 1 or col,
    width = width, height = height, border = bevels and "none" or area.border,
  })
  if not vim.g.neovide then draw_edges(win, width, height) end
end

function M.scroll(delta)
  local win = vim.b.lsp_floating_preview
  if win and vim.api.nvim_win_is_valid(win) and vim.w[win]["textDocument/hover"] then
    require("noice.util.nui").scroll(win, delta)
    return true
  end
  return require("noice.lsp").scroll(delta)
end

local function highlight_go_field(buf, root)
  local row, col, end_row = root:range()
  local line = vim.api.nvim_buf_get_lines(buf, row, row + 1, false)[1]
  if not line or line:sub(col + 1, col + 6) ~= "field " then return end
  local query = vim.treesitter.query.get("go", "highlights")
  if not query then return end

  -- gopls prefixes field signatures with a word outside the Go grammar.
  -- Parse a struct body with matching byte columns for the hover highlights.
  local signature = vim.treesitter.get_node_text(root, buf)
  local source = "type _ struct {\n" .. string.rep(" ", col + 5) .. signature:sub(6) .. "\n}"
  local tree = vim.treesitter.get_string_parser(source, "go"):parse()[1]
  local priority = vim.hl.priorities.treesitter + 2
  vim.api.nvim_buf_set_extmark(buf, ns, row, col, { end_col = col + 5, hl_group = "@keyword.go", priority = priority })
  for id, node in query:iter_captures(tree:root(), source, 1, end_row - row + 1) do
    local capture = query.captures[id]
    if capture == "type" or capture == "type.builtin" or capture == "variable.member" then
      local sr, sc, er, ec = node:range()
      vim.api.nvim_buf_set_extmark(buf, ns, row + sr - 1, sc, {
        end_row = row + er - 1, end_col = ec,
        hl_group = "@" .. capture .. ".go",
        priority = capture == "type.builtin" and priority + 1 or priority,
      })
    end
  end
end

function M.format(buf, win)
  vim.fn.matchadd("HoverSeparator", [[^─\+$]], 10, -1, { window = win })
  local parser = vim.treesitter.get_parser(buf, "markdown")
  parser:parse(true)
  local go = parser:children().go
  if go then
    for _, tree in pairs(go:trees()) do highlight_go_field(buf, tree:root()) end
  end
  local headings = vim.treesitter.query.parse("markdown", [[
    (atx_heading . (_) @marker (inline) @title)
  ]])
  local links = vim.treesitter.query.parse("markdown_inline", [[
    (inline_link (link_text) @label (link_destination) @url) @link
  ]])
  local edits = {}
  local function remove(sr, sc, er, ec)
    edits[#edits + 1] = {
      range = { start = { line = sr, character = sc }, ["end"] = { line = er, character = ec } },
      newText = "",
    }
  end

  for _, tree in pairs(parser:trees()) do
    for _, match in headings:iter_matches(tree:root(), buf) do
      local row, col = match[1][1]:start()
      local _, title_col = match[2][1]:start()
      vim.api.nvim_buf_set_extmark(buf, ns, row, col, { end_col = title_col, conceal = "" })
    end
  end

  local inline = parser:children().markdown_inline
  if not inline then
    return
  end

  -- Neovim 0.12 counts concealed URLs when wrapping. Store the target on the label for gx.
  for _, tree in pairs(inline:trees()) do
    for _, match in links:iter_matches(tree:root(), buf) do
      local label, url, link = match[1][1], match[2][1], match[3][1]
      local row, col, end_row, end_col = label:range()
      local link_row, link_col, last_row, last_col = link:range()
      vim.api.nvim_buf_set_extmark(buf, ns, row, col, {
        end_row = end_row, end_col = end_col, hl_group = "@markup.link.label",
        url = vim.treesitter.get_node_text(url, buf):gsub("^<(.*)>$", "%1"),
      })
      remove(link_row, link_col, row, col)
      remove(end_row, end_col, last_row, last_col)
    end
  end

  if #edits > 0 then
    vim.bo[buf].modifiable = true
    vim.lsp.util.apply_text_edits(edits, buf, "utf-8")
    vim.bo[buf].modifiable = false
  end
end

return M
