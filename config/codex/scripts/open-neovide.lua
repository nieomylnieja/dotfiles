local socket, input = arg[1], arg[2]
local request = vim.json.decode(input)
assert(type(request.path) == "string" and request.path:sub(1, 1) == "/", "Expected an absolute file path")

local ok, channel = pcall(vim.fn.sockconnect, "pipe", socket, { rpc = true })
assert(ok and channel ~= 0, "Start nvim-codex before opening a file link")

vim.rpcrequest(channel, "nvim_exec_lua", [[
  local path, location = ...
  vim.cmd.edit({ args = { path }, magic = { file = false, bar = false }, mods = { hide = true } })
  if location ~= vim.NIL then
    local row = math.min(location.line, vim.api.nvim_buf_line_count(0))
    local line = vim.api.nvim_buf_get_lines(0, row - 1, row, false)[1]
    local column = vim.str_byteindex(line, "utf-16", (location.column or 1) - 1, false)
    vim.api.nvim_win_set_cursor(0, { row, column })
    vim.cmd.normal({ args = { "zv" }, bang = true })
  end
  if vim.fn.exists(":NeovideFocus") == 2 then
    vim.cmd.NeovideFocus()
  end
]], { request.path, request.location or vim.NIL })
