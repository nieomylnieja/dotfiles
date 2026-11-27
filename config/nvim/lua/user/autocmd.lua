local function augroup(name)
  return vim.api.nvim_create_augroup("nieomylnieja_" .. name, { clear = true })
end

-- Check if we need to reload the file when it changed
vim.api.nvim_create_autocmd({ "FocusGained", "TermClose", "TermLeave" }, {
  group = augroup("checktime"),
  command = "checktime",
})

-- Highlight on yank
vim.api.nvim_create_autocmd("TextYankPost", {
  group = augroup("highlight_yank"),
  callback = function()
    vim.hl.on_yank()
  end,
})

-- resize splits if window got resized
vim.api.nvim_create_autocmd({ "VimResized" }, {
  group = augroup("resize_splits"),
  callback = function()
    local current_tab = vim.fn.tabpagenr()
    vim.cmd("tabdo wincmd =")
    vim.cmd("tabnext " .. current_tab)
  end,
})

-- go to last loc when opening a buffer
vim.api.nvim_create_autocmd("BufReadPost", {
  group = augroup("last_loc"),
  callback = function(event)
    local exclude = { "gitcommit" }
    local buf = event.buf
    if vim.tbl_contains(exclude, vim.bo[buf].filetype) or vim.b[buf].user_last_loc then
      return
    end
    vim.b[buf].user_last_loc = true
    local mark = vim.api.nvim_buf_get_mark(buf, '"')
    local lcount = vim.api.nvim_buf_line_count(buf)
    if mark[1] > 0 and mark[1] <= lcount then
      pcall(vim.api.nvim_win_set_cursor, 0, mark)
    end
  end,
})

-- close some filetypes with <q>
vim.api.nvim_create_autocmd("FileType", {
  group = augroup("close_with_q"),
  pattern = {
    "PlenaryTestPopup",
    "help",
    "lspinfo",
    "man",
    "notify",
    "qf",
    "query",
    "startuptime",
    "tsplayground",
    "neotest-output",
    "checkhealth",
    "neotest-summary",
    "neotest-output-panel",
    "toggleterm",
    "fugitiveblame",
  },
  callback = function(event)
    vim.bo[event.buf].buflisted = false
    vim.keymap.set("n", "q", "<cmd>close<cr>", { buffer = event.buf, silent = true })
  end,
})

-- wrap and check for spell in text filetypes
vim.api.nvim_create_autocmd("FileType", {
  group = augroup("wrap_spell"),
  pattern = { "gitcommit", "markdown" },
  callback = function()
    vim.opt_local.wrap = true
    vim.opt_local.spell = true
  end,
})

local hover_docs = augroup("hover_docs")
vim.api.nvim_create_autocmd("WinNew", {
  group = hover_docs,
  callback = function()
    local win = vim.api.nvim_get_current_win()
    if vim.api.nvim_win_get_config(win).relative == "win" then
      -- The LSP tags the hover and sizes its contents after WinNew.
      vim.schedule(function()
        if vim.api.nvim_win_is_valid(win) and vim.w[win]["textDocument/hover"] then
          require("user.hover").place(win)
        end
      end)
    end
  end,
})

vim.api.nvim_create_autocmd("FileType", {
  group = hover_docs,
  pattern = "markdown",
  callback = function(event)
    local win = vim.fn.bufwinid(event.buf)
    if win ~= -1 and vim.w[win]["textDocument/hover"] then
      vim.wo[win].spell = false
      require("user.hover").format(event.buf, win)
    end
  end,
})

vim.api.nvim_create_autocmd("WinResized", {
  group = hover_docs,
  callback = function()
    for _, source in ipairs(vim.v.event.windows) do
      local win = vim.b[vim.api.nvim_win_get_buf(source)].lsp_floating_preview
      if win and vim.api.nvim_win_is_valid(win) and vim.w[win]["textDocument/hover"]
          and vim.api.nvim_win_get_config(win).win == source then
        require("user.hover").place(win)
      end
    end
  end,
})

-- Auto create dir when saving a file, in case some intermediate directory does not exist
vim.api.nvim_create_autocmd({ "BufWritePre" }, {
  group = augroup("auto_create_dir"),
  callback = function(event)
    if event.match:match("^%w%w+://") then
      return
    end
    local file = vim.loop.fs_realpath(event.match) or event.match
    vim.fn.mkdir(vim.fn.fnamemodify(file, ":p:h"), "p")
  end,
})

local lorem = "Lorem ipsum dolor sit amet, consectetur adipiscing elit, sed do eiusmod tempor incididunt ut labore et dolore magna aliqua. Ut enim ad minim veniam, quis nostrud exercitation ullamco laboris nisi ut aliquip ex ea commodo consequat. Duis aute irure dolor in reprehenderit in voluptate velit esse cillum dolore eu fugiat nulla pariatur. Excepteur sint occaecat cupidatat non proident, sunt in culpa qui officia deserunt mollit anim id est laborum."

vim.api.nvim_create_user_command("LoremIpsum", function(opts)
  local count = tonumber(opts.args) or 40
  local words = {}
  for word in lorem:gmatch("%S+") do
    table.insert(words, word)
  end
  local result = {}
  for i = 1, count do
    table.insert(result, words[((i - 1) % #words) + 1])
  end
  local text = table.concat(result, " ")
  local row, col = unpack(vim.api.nvim_win_get_cursor(0))
  local line = vim.api.nvim_get_current_line()
  local new_line = line:sub(1, col + 1) .. text .. line:sub(col + 2)
  vim.api.nvim_set_current_line(new_line)
  vim.api.nvim_win_set_cursor(0, { row, col + #text })
end, { nargs = "?" })
