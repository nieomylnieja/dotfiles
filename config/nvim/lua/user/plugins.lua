return {
  {
    "nvim-lualine/lualine.nvim",
    opts = {
      options = {
        theme = require("user.colors.lualine"),
        icons_enabled = false,
        component_separators = "|",
        section_separators = "",
      },
      sections = {
        lualine_a = { "mode" },
        lualine_b = { "branch", "diff", "diagnostics" },
        lualine_c = {},
        lualine_x = {},
        lualine_y = { "progress" },
        lualine_z = { "location" },
      },
    },
  },
  {
    "folke/which-key.nvim",
    event = "VeryLazy",
    init = function()
      vim.o.timeout = true
      vim.o.timeoutlen = 1000
    end,
    opts = {
      win = {
        border = "none",
      },
    },
  },
  {
    "nvim-treesitter/nvim-treesitter",
    build = ":TSUpdate",
    branch = "main",
    dependencies = {
      "andymass/vim-matchup",
    },
    config = function()
      local ts = require("nvim-treesitter")
      ts.install({
        "lua",
        "vim",
        "vimdoc",
        "go",
        "bash",
        "awk",
        "jq",
        "regex",
        "markdown",
        "markdown_inline",
        "sql",
        "json",
        "yaml",
        "asm",
        "c",
        "html",
      })
      require("user.treesitter").install_and_start()
    end,
  },
  {
    "andymass/vim-matchup",
    config = function()
      vim.g.matchup_matchparen_enabled = 0
      vim.g.matchup_matchparen_offscreen = {}
    end,
  },
  {
    "nvim-treesitter/nvim-treesitter-textobjects",
    branch = "main",
    init = function()
      -- Disable entire built-in ftplugin mappings to avoid conflicts.
      -- See https://github.com/neovim/neovim/tree/master/runtime/ftplugin for built-in ftplugins.
      vim.g.no_plugin_maps = true
    end,
    config = function()
      require("nvim-treesitter-textobjects").setup({
        select = {
          lookahead = true,
          include_surrounding_whitespace = false,
        },
        move = {
          set_jumps = true,
        },
      })
    end,
  },
  {
    "nvim-treesitter/nvim-treesitter-context",
    opts = {
      enable = true,
      max_lines = 3,
      trim_scope = "outer",
      mode = "topline",
      separator = "-",
      on_attach = function(buf)
        return vim.bo[buf].filetype == "html"
      end,
    },
  },
  {
    "SmiteshP/nvim-navic",
    dependencies = { "neovim/nvim-lspconfig" },
    opts = {
      highlight = true,
      separator = " > ",
      depth_limit = 0,
      depth_limit_indicator = "..",
      icons = {
        enabled = false,
      },
    },
    config = function(_, opts)
      require("nvim-navic").setup(opts)
      -- Keybinding to show location on-demand for HTML files
      vim.api.nvim_create_autocmd("FileType", {
        pattern = "html",
        callback = function(ev)
          vim.keymap.set("n", "<leader>.", function()
            local navic = require("nvim-navic")
            if not navic.is_available() then
              return
            end

            local location = navic.get_location()
            if location == "" then
              return
            end

            -- Strip all statusline formatting codes and special characters
            local clean = location:gsub("%%#[^#]+#", ""):gsub("%%*", ""):gsub("%*", "")
            vim.notify(clean, vim.log.levels.INFO, { title = "HTML Context" })
          end, { buffer = ev.buf, desc = "Show HTML context" })
        end,
      })
    end,
  },
  {
    "neovim/nvim-lspconfig",
    dependencies = {
      "williamboman/mason.nvim",
    },
    config = function()
      require("user.lsp").setup()
    end,
  },
  {
    "nvimtools/none-ls.nvim",
    lazy = true,
    dependencies = {
      "nvim-lua/plenary.nvim",
      "davidmh/cspell.nvim",
      "nvimtools/none-ls-extras.nvim",
    },
  },
  {
    -- Autocompletion
    "hrsh7th/nvim-cmp",
    dependencies = {
      -- Snippet Engine & its associated nvim-cmp source
      "L3MON4D3/LuaSnip",
      "saadparwaiz1/cmp_luasnip",
      -- Adds LSP completion capabilities
      "hrsh7th/cmp-nvim-lsp",
      -- Adds a number of user-friendly snippets
      "rafamadriz/friendly-snippets",
      -- Ready to go LSP symbols
      "onsails/lspkind.nvim",
      -- Other
      "hrsh7th/cmp-path",
      "hrsh7th/cmp-cmdline",
      "hrsh7th/cmp-buffer",
      "rcarriga/cmp-dap",
    },
    config = function()
      require("user.cmp")
    end,
  },

  {
    "williamboman/mason.nvim",
    cmd = "Mason",
    build = ":MasonUpdate",
    opts = {
      ensure_installed = {
        -- LSP
        "lua-language-server",
        "gopls",
        "yaml-language-server",
        "json-lsp",
        "basedpyright",
        "typescript-language-server",
        "nil",
        "bash-language-server",
        "terraform-ls",
        "templ",
        "html-lsp",
        "css-lsp",
        "postgres-language-server",
        "ansible-language-server",
        "clangd",
        "marksman",
        -- Linters/formatters
        "actionlint",
        "stylua",
        "luacheck",
        "goimports",
        "ruff",   -- Serves ass an LSP too.
        "shfmt",
        "shellcheck", -- For bashls
        "gofumpt",
        "cspell",
        "golangci-lint",
        "markdownlint",
        -- Code Actions
        "gomodifytags",
        "impl",
        -- DAP
        -- "delve", WARNING: Sometimes I want to run it separately.
        -- "debugpy",
      },
      ui = { border = "rounded" },
    },
    ---@param opts MasonSettings | {ensure_installed: string[]}
    config = function(_, opts)
      require("mason").setup(opts)
      local mr = require("mason-registry")
      mr:on("package:install:success", function()
        vim.defer_fn(function()
          -- trigger FileType event to possibly load this newly installed programs.
          require("lazy.core.handler.event").trigger({
            event = "FileType",
            buf = vim.api.nvim_get_current_buf(),
          })
        end, 100)
      end)
      local function ensure_installed()
        for _, tool in ipairs(opts.ensure_installed) do
          local p = mr.get_package(tool)
          if not p:is_installed() then
            p:install()
          end
        end
      end
      if mr.refresh then
        mr.refresh(ensure_installed)
      else
        ensure_installed()
      end
    end,
  },
  {
    "nvim-telescope/telescope.nvim",
    branch = "master",
    dependencies = {
      "nvim-lua/plenary.nvim",
      {
        "nvim-telescope/telescope-fzf-native.nvim",
        build = "make",
        cond = function()
          return vim.fn.executable("make") == 1
        end,
      },
    },
    config = function()
      local ts = require("telescope")
      ts.load_extension("fzf")
      require("telescope._extensions.goimpl")
      require("telescope._extensions.gomethods")
      require("telescope._extensions.env")
      require("telescope._extensions.live_grep_dir")
      ts.load_extension("env")
      ts.load_extension("live_grep_dir")
      ts.setup({
        pickers = {
          find_files = {
            find_command = { "fd", "--type", "f", "--strip-cwd-prefix" },
          },
          live_grep = {
            show_line = false,
          },
          lsp_definitions = {
            show_line = false,
          },
          lsp_implementations = {
            show_line = false,
          },
          lsp_references = {
            include_declaration = false,
            show_line = false,
          },
          lsp_document_symbols = {
            show_line = false,
          },
        },
      })
    end,
  },
  {
    "folke/todo-comments.nvim",
    dependencies = { "nvim-lua/plenary.nvim" },
    opts = {},
  },
  {
    "nvim-pack/nvim-spectre",
    dependencies = { "nvim-lua/plenary.nvim" },
    config = function()
      require("spectre").setup({
        use_trouble_qf = true,
      })
    end,
  },
  {
    "stevearc/dressing.nvim",
    opts = {
      input = {
        win_options = {
          winblend = 10,
        },
      },
    },
  },
  {
    "folke/trouble.nvim",
    dependencies = { "nvim-tree/nvim-web-devicons" },
    cmd = { "TroubleToggle", "Trouble" },
    opts = {
      focus = true,
      warn_no_results = false,
      open_no_results = true,
    },
  },
  {
    "windwp/nvim-autopairs",
    event = "InsertEnter",
    dependencies = { "hrsh7th/nvim-cmp" },
    config = function()
      require("nvim-autopairs").setup({
        fast_wrap = {},
      })
    end,
  },
  {
    "lukas-reineke/indent-blankline.nvim",
    opts = {
      indent = {
        char = "▏",
        tab_char = "▏",
      },
      scope = {
        enabled = false,
        show_start = false,
        show_end = false,
      },
      exclude = {
        buftypes = {
          "terminal",
          "nofile",
        },
        filetypes = {
          "help",
          "alpha",
          "dashboard",
          "neo-tree",
          "Trouble",
          "lazy",
          "mason",
          "notify",
          "toggleterm",
        },
      },
    },
    main = "ibl",
  },
  {
    "RRethy/vim-illuminate",
    config = function()
      require("illuminate").configure({
        providers = {
          "lsp",
          "treesitter",
          "regex",
        },
        filetypes_denylist = {
          "alpha",
          "NvimTree",
          "neogitstatus",
          "Trouble",
          "Outline",
          "toggleterm",
          "DressingSelect",
          "TelescopePrompt",
        },
        under_cursor = false,
      })
    end,
  },
  {
    "kylechui/nvim-surround",
    version = "*",
    event = "VeryLazy",
    config = function()
      require("nvim-surround").setup({})
    end,
  },
  {
    "nvim-neotest/neotest",
    lazy = true,
    dependencies = {
      "nvim-neotest/nvim-nio",
      "nvim-lua/plenary.nvim",
      "nvim-treesitter/nvim-treesitter",
      "antoinemadec/FixCursorHold.nvim",
      -- Adapters
      {
        "fredrikaverpil/neotest-golang",
        dependencies = {
          "leoluz/nvim-dap-go",
          "uga-rosa/utf8.nvim", -- For sanitize_output option to work
        },
      },
    },
    config = function()
      require("user.neotest")
    end,
  },
  {
    "mfussenegger/nvim-dap",
    dependencies = {
      "rcarriga/nvim-dap-ui",
      {
        "theHamsta/nvim-dap-virtual-text",
        opts = {},
      },
      "leoluz/nvim-dap-go",
      "mfussenegger/nvim-dap-python",
    },
    config = function()
      require("user.dap")
    end,
  },
  -- {
  --   "leoluz/nvim-dap-go",
  --   config = function()
  --     require("dap-go").setup({
  --       dap_configurations = {
  --         {
  --           type = "go",
  --           name = "Debug (Build Flags & Arguments)",
  --           request = "launch",
  --           program = "${file}",
  --           args = require("dap-go").get_arguments,
  --         },
  --       },
  --     })
  --   end,
  -- },
  {
    "folke/noice.nvim",
    event = "VeryLazy",
    dependencies = {
      "MunifTanjim/nui.nvim",
    },
    opts = {
      presets = { lsp_doc_border = true },
      views = {
        hover = {
          size = { max_width = math.max(1, math.min(88, vim.o.columns - 4)) },
          border = { padding = { 0, 0 } },
        },
      },
      notify = {
        enabled = false,
      },
      messages = {
        enabled = false,
      },
      lsp = {
        hover = { enabled = false },
        override = {
          ["vim.lsp.util.convert_input_to_markdown_lines"] = true,
          ["vim.lsp.util.stylize_markdown"] = true,
          ["cmp.entry.get_documentation"] = true,
        },
      },
      routes = {
        {
          filter = {
            event = "msg_show",
            any = {
              { find = "%d+L, %d+B" },
              { find = "; after #%d+" },
              { find = "; before #%d+" },
              { find = "lines yanked" },
              { find = "fewer lines" },
              { find = "more lines" },
              { find = "line less" },
              { find = "Already at" },
              { find = "written" },
            },
          },
          opts = { skip = true },
        },
      },
    },
    keys = {
      {
        "<S-Enter>",
        function()
          require("noice").redirect(vim.fn.getcmdline())
        end,
        mode = "c",
        desc = "Redirect Cmdline",
      },
      {
        "<leader>snl",
        function()
          require("noice").cmd("last")
        end,
        desc = "Noice Last Message",
      },
      {
        "<leader>snh",
        function()
          require("noice").cmd("history")
        end,
        desc = "Noice History",
      },
      {
        "<leader>sna",
        function()
          require("noice").cmd("all")
        end,
        desc = "Noice All",
      },
      {
        "<leader>snd",
        function()
          require("noice").cmd("dismiss")
        end,
        desc = "Dismiss All",
      },
      {
        "<c-f>",
        function()
          if not require("user.hover").scroll(4) then
            return "<c-f>"
          end
        end,
        silent = true,
        expr = true,
        desc = "Scroll forward",
        mode = { "i", "n", "s" },
      },
      {
        "<c-b>",
        function()
          if not require("user.hover").scroll(-4) then
            return "<c-b>"
          end
        end,
        silent = true,
        expr = true,
        desc = "Scroll backward",
        mode = { "i", "n", "s" },
      },
    },
  },
  {
    "NvChad/nvim-colorizer.lua",
    config = function()
      require("colorizer").setup({
        filetypes = {
          "*",
          cmp_docs = { always_update = true },
        },
        user_default_options = {
          mode = "background",
          css = true,
          tailwind = true,
          sass = { enable = true, parsers = { "css" } },
        },
      })
    end,
  },
  {
    "DrKJeff16/project.nvim",
    dependencies = { "nvim-telescope/telescope.nvim", "nvim-lua/plenary.nvim" },
    config = function()
      require("project").setup({
        exclude_dirs = { "/tmp" },
      })
      require("telescope").load_extension("projects")
    end,
  },
  {
    "sindrets/diffview.nvim",
    config = function()
      require("diffview").setup({
        enhanced_diff_hl = true,
      })
    end,
  },
  {
    "akinsho/bufferline.nvim",
    version = "*",
    dependencies = "nvim-tree/nvim-web-devicons",
    opts = {
      highlights = require("user.colors.bufferline").highlights,
      options = {
        offsets = {
          {
            filetype = "NvimTree",
            text = "Tree",
            highlight = "NvimTreeNormal",
            text_align = "left",
          },
        },
      },
    },
  },
  {
    "akinsho/toggleterm.nvim",
    version = "*",
    config = function()
      local toggleterm = require("toggleterm")
      toggleterm.setup({
        size = 20,
        open_mapping = [[<c-\>]],
        direction = "float",
        shell = vim.o.shell,
        float_opts = {
          border = "curved",
          winblend = 0,
          highlights = {
            border = "Normal",
            background = "Normal",
          },
        },
      })

      function _G.set_terminal_keymaps()
        local opts = { noremap = true }
        vim.api.nvim_buf_set_keymap(0, "t", "<esc>", [[<C-\><C-n>]], opts)
        vim.api.nvim_buf_set_keymap(0, "t", "jk", [[<C-\><C-n>]], opts)
        vim.api.nvim_buf_set_keymap(0, "t", "<C-h>", [[<C-\><C-n><C-W>h]], opts)
        vim.api.nvim_buf_set_keymap(0, "t", "<C-j>", [[<C-\><C-n><C-W>j]], opts)
        vim.api.nvim_buf_set_keymap(0, "t", "<C-k>", [[<C-\><C-n><C-W>k]], opts)
        vim.api.nvim_buf_set_keymap(0, "t", "<C-l>", [[<C-\><C-n><C-W>l]], opts)
      end

      vim.cmd("autocmd! TermOpen term://* lua set_terminal_keymaps()")
    end,
  },
  {
    "nvim-tree/nvim-tree.lua",
    version = "*",
    dependencies = { "nvim-tree/nvim-web-devicons" },
    config = function()
      local api = require("nvim-tree.api")
      local function on_attach(bufnr)
        local function opts(desc)
          return { desc = "nvim-tree: " .. desc, buffer = bufnr, noremap = true, silent = true, nowait = true }
        end
        api.config.mappings.default_on_attach(bufnr)
        vim.keymap.set("n", "H", function()
          api.tree.toggle_hidden_filter()
          api.tree.toggle_gitignore_filter()
        end, opts("Toggle Hidden & Gitignored"))
        -- Replace C-X with C-H for horizontal split
        vim.keymap.del("n", "<C-x>", { buffer = bufnr })
        vim.keymap.set("n", "<C-h>", api.node.open.horizontal, opts("Open: Horizontal Split"))
      end
      require("nvim-tree").setup({
        sync_root_with_cwd = true,
        respect_buf_cwd = true,
        update_focused_file = {
          enable = true,
          update_root = true,
        },
        filters = {
          dotfiles = true,
          git_ignored = true,
        },
        on_attach = on_attach,
      })
    end,
  },
  {
    "tpope/vim-fugitive",
    dependencies = { "tpope/vim-rhubarb" },
  },
  {
    "lewis6991/gitsigns.nvim",
    config = function(_, opts)
      require("gitsigns").setup(opts)
      require("user.blame")
    end,
    opts = {
      signcolumn = false,
      current_line_blame = true,
      current_line_blame_opts = { delay = 0 },
      current_line_blame_formatter = function(name, info)
        if vim.fn.getline(info.final_lnum):match("^%s*$") then
          return {}
        end
        local text = require("gitsigns.blame_formatter").expand_string(
          "     <author>, <author_time:%R>", name, info, { self_author_text = "You" }
        )
        return { { text, "GitSignsCurrentLineBlame" } }
      end,
      current_line_blame_formatter_nc = "",
    },
  },
  {
    "iamcco/markdown-preview.nvim",
    cmd = { "MarkdownPreviewToggle", "MarkdownPreview", "MarkdownPreviewStop" },
    ft = { "markdown", "plantuml", "mermaid" },
    build = function()
      vim.fn["mkdp#util#install"]()
    end,
    config = function()
      require("user.markdown-preview")
    end,
  },
  {
    "windwp/nvim-ts-autotag",
    config = function()
      require("nvim-ts-autotag").setup({
        opts = {
          enable_close = true,
          enable_rename = true,
          enable_close_on_slash = true,
        },
      })
    end,
  },
  {
    "RRethy/nvim-treesitter-endwise",
  },
  {
    "bullets-vim/bullets.vim",
  },
  {
    "folke/lazydev.nvim",
    ft = "lua", -- only load on lua files
    opts = {
      library = {
        -- See the configuration section for more details
        -- Load luvit types when the `vim.uv` word is found
        { path = "${3rd}/luv/library", words = { "vim%.uv" } },
      },
    },
  },
  {
    "olimorris/codecompanion.nvim",
    version = "^19.0.0",
    dependencies = {
      "nvim-lua/plenary.nvim",
      "nvim-treesitter/nvim-treesitter",
    },
    config = function()
      require("codecompanion").setup({
        adapters = {
          acp = {
            codex = function()
              return require("codecompanion.adapters").extend("codex", {
                defaults = {
                  auth_method = "openai-api-key",
                },
                env = {
                  OPENAI_API_KEY = "OPENAI_API_KEY",
                },
              })
            end,
          },
        },
        interactions = {
          chat = {
            adapter = "codex",
          },
        },
      })

      local function visual_range()
        local mode = vim.fn.mode()
        local visual_modes = {
          v = true,
          V = true,
          ["\22"] = true,
        }

        local start_pos = visual_modes[mode] and vim.fn.getpos("v") or vim.fn.getpos("'<")
        local end_pos = visual_modes[mode] and vim.fn.getpos(".") or vim.fn.getpos("'>")
        local start_line, start_col = start_pos[2], start_pos[3]
        local end_line, end_col = end_pos[2], end_pos[3]

        if start_line > end_line or (start_line == end_line and start_col > end_col) then
          start_line, end_line = end_line, start_line
          start_col, end_col = end_col, start_col
        end

        return {
          start_line = start_line,
          start_col = start_col,
          end_line = end_line,
          end_col = end_col,
        }
      end

      local function explain_selection()
        local range = visual_range()
        vim.cmd("normal! \27")

        if range.start_line == 0 or range.end_line == 0 then
          vim.notify("No code selected", vim.log.levels.WARN)
          return
        end

        local file = vim.fn.expand("%:~:.")
        local prompt = table.concat({
          ("Explain the selected code in `%s` at lines %d-%d."):format(file, range.start_line, range.end_line),
          "",
          "Use the repository context and inspect the file directly. Focus on what it does, how control and data flow through it, and any assumptions, edge cases, or side effects that matter.",
        }, "\n")

        require("codecompanion").chat({
          user_prompt = prompt,
          auto_submit = false,
        })
      end

      vim.keymap.set({ "n", "v" }, "<leader>aa", "<cmd>CodeCompanionActions<cr>", {
        desc = "CodeCompanion actions",
      })
      vim.keymap.set("n", "<leader>ac", "<cmd>CodeCompanionChat Toggle<cr>", {
        desc = "Toggle CodeCompanion chat",
      })
      vim.keymap.set("v", "<leader>ae", explain_selection, {
        desc = "Explain selected code",
        silent = true,
      })
    end,
  },
  {
    "Jezda1337/nvim-html-css",
    dependencies = {
      "nvim-treesitter/nvim-treesitter",
      "nvim-lua/plenary.nvim",
    },
    config = function()
      require("html-css"):setup()
    end,
  },
  {
    "p00f/godbolt.nvim",
    config = function()
      require("godbolt").setup({
        quickfix = {
          enable = true,
          auto_open = true,
        },
      })
    end,
  },
  {
    "timantipov/md-table-tidy.nvim",
    opts = { padding = 1 },
  },
}
