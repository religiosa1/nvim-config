-- Hydra-style edit mode: hjkl keep calling action(direction) until any other key,
-- which exits and then runs as usual (<Esc> just exits).
-- All  because M-hl is taken by tmux, and M-HL by buffer line moves for me.
local function hydra(label, action)
  -- render-markdown's decorations lag behind the edits: show raw text meanwhile
  local render = package.loaded["render-markdown"] and require("render-markdown")
  if render then
    render.buf_disable()
  end

  local directions = { h = "left", j = "down", k = "up", l = "right" }
  local start_tick = vim.b.changedtick
  local ok, err = pcall(function()
    while true do
      vim.api.nvim_echo({ { label .. ": hjkl, any other key exits", "ModeMsg" } }, false, {})
      -- plain :redraw leaves the terminal cursor where it was while getcharstr waits
      vim.api.nvim__redraw { cursor = true, valid = true, flush = true }
      local got_key, key = pcall(vim.fn.getcharstr)
      if not got_key then -- <C-c>
        return
      end
      -- getcharstr bypasses 'langmap'
      local direction = directions[require("util.langmap").to_latin(key) or key]
      if not direction then
        if key ~= vim.keycode("<Esc>") then
          vim.api.nvim_feedkeys(key, "m", false)
        end
        return
      end
      -- whole session is one undo step; only join once we've changed something,
      -- or the first edit would merge into the user's previous change
      if vim.b.changedtick ~= start_tick then
        vim.cmd.undojoin()
      end
      action(direction)
    end
  end)

  vim.api.nvim_echo({ { "" } }, false, {})
  if render then
    render.buf_enable()
  end
  if not ok then
    error(err, 0)
  end
end

local function table_hydra(label, action)
  local mt = require("markdown-table")
  if not mt.in_table() then
    return vim.notify("Not in a markdown table", vim.log.levels.WARN)
  end
  hydra(label, function(direction)
    action(mt, direction)
  end)
end

-- hl promote/demote, jk move: org's M-S-left/right and M-S-up/down
local function subtree_hydra()
  local ms = require("markdown-subtree")
  if not ms.in_subtree() then
    return vim.notify("Not in a markdown subtree", vim.log.levels.WARN)
  end
  local actions = { left = ms.promote, right = ms.demote, up = ms.move_up, down = ms.move_down }
  hydra("Subtree", function(direction)
    actions[direction]()
  end)
end

-- insert mode has no count of its own, v:count1 may be stale there
---@param ctx multikey.Ctx
local function get_count(ctx)
  return ctx.mode == "n" and vim.v.count1 or 1
end

return {
  -- don't forget to install lang.markdown from lazy-extras for render-markdown.nvim and toc
  -- also prettier for formatter
  -- Overriding conceallevel settings for render-markdown
  {
    "MeanderingProgrammer/render-markdown.nvim",
    opts = {
      code = {
        -- Let snacks own mermaid blocks: render-markdown's code-block decoration
        -- (conceal + padding) breaks snacks' inline image placement, leaving
        -- mermaid stuck in float-only and ignoring the <leader>ui inline/float
        -- toggle. Disabling render here lets snacks render + switch it like math.
        disable = { "mermaid" },
        conceal_delimiters = false,
        border = "none", -- to show backticks, otherwise we can always use "thick"
      },
      win_options = {
        -- https://github.com/MeanderingProgrammer/render-markdown.nvim/blob/e41b0002fe4196825450ab5a6343300c40791d51/README.md?plain=1#L639-L644
        -- See :h 'conceallevel'
        conceallevel = {
          -- Defaults to getting conceallevel from opts, but its' set in autocmd, so overriding manually to 0
          default = 0, -- default is vim.api.nvim_get_option_value('conceallevel', {})
          -- Used when being rendered, concealed text is completely hidden
          rendered = 3,
        },
      },
    },
  },
  -- `latex` parser drives both math highlight and snacks image rendering of
  -- $$...$$ / $...$ (```math ... ``` would still work though). But also give a nive
  -- syntax highlight
  { "nvim-treesitter/nvim-treesitter", opts = { ensure_installed = { "latex" } } },
  {
    "mfussenegger/nvim-lint",
    opts = {
      linters_by_ft = {
        -- Default linter is markdownlint-cli2, which sucks a bag of dicks,
        -- disabling it
        markdown = {},
      },
    },
  },
  {
    "stevearc/conform.nvim",
    opts = {
      formatters = {
        ["markdown-toc"] = {
          condition = function(_, ctx)
            for _, line in ipairs(vim.api.nvim_buf_get_lines(ctx.buf, 0, -1, false)) do
              if line:find("<!%-%- toc %-%->") then
                return true
              end
            end
          end,
        },
      },
    },
  },
  -- default iamcco/markdown-preview.nvim is basically abandonware at this point,
  -- it has an old mermaid version, which doesn't render half of things I need
  -- instead using this previewer which uses the same naming
  -- markdown-preview was renamed to mdkite to avoid conflicts, but we're still
  -- fine with command only
  {
    "selimacerbas/mdkite.nvim",
    dependencies = { "selimacerbas/kitehost.nvim" },
    lazy = true,
    keys = false, -- disabling any keybindings, need to call the command explicitly
  },
  -- Changing lsp for markdown from marskman to markdown_oxide
  {
    "neovim/nvim-lspconfig",
    opts = function(_, opts)
      opts.servers = opts.servers or {}
      opts.servers.marksman = { enabled = false }
      -- markdown-oxide
      opts.servers.markdown_oxide = {
        -- Ensure that dynamicRegistration is enabled
        -- This allows the LS to take into account actions like Create Unresolved File, etc
        capabilities = vim.tbl_deep_extend(
          "force",
          vim.lsp.protocol.make_client_capabilities(),
          require("blink.cmp").get_lsp_capabilities(),
          {
            workspace = {
              didChangeWatchedFiles = {
                dynamicRegistration = true,
              },
            },
          }
        ),
        -- skip nameless buffers (e.g. :enew): oxide panics on a URI
        -- without a file stem ("file should have file stem").
        -- <leader>fm opens a temp-file-backed scratch, which does get LSP.
        root_dir = function(bufnr, on_dir)
          if vim.api.nvim_buf_get_name(bufnr) ~= "" then
            on_dir(vim.fs.root(bufnr, { ".git", ".obsidian", ".moxide.toml" }))
          end
        end,
        on_attach = function(client, bufnr)
          -- markdown_oxide's semantic tokens deadlock nvim: typing inside a
          -- partial link like `[x](` triggers a semanticTokens/full request that
          -- races the edit, server answers -32801 "Content modified", nvim
          -- re-requests, races again -> infinite loop on the main thread (editor
          -- hangs at 100% CPU). The tokens add nothing for a notes LSP, so drop
          -- the capability entirely.
          client.server_capabilities.semanticTokensProvider = nil
          -- normalize vim.NIL scheme values so mini.files doesn't crash on sync
          local file_ops = vim.tbl_get(client, "server_capabilities", "workspace", "fileOperations")
          if file_ops then
            for _, method_filters in pairs(file_ops) do
              if type(method_filters) == "table" and method_filters.filters then
                for _, fc in ipairs(method_filters.filters) do
                  if fc.scheme == vim.NIL then
                    fc.scheme = nil
                  end
                end
              end
            end
          end

          if client.name == "markdown_oxide" then
            -- natural language daily notes, e.g. `:Daily today`, `:Daily two days ago`, `:Daily -3`, etc.
            vim.api.nvim_create_user_command("Daily", function(args)
              local input = args.args
              client:exec_cmd { command = "jump", arguments = { input } }
            end, { desc = "Open daily note", nargs = "*" })
          end

          local function codelens_supported(bufn)
            for _, c in ipairs(vim.lsp.get_clients { bufnr = bufn }) do
              if c.server_capabilities and c.server_capabilities.codeLensProvider then
                return true
              end
            end
            return false
          end

          vim.api.nvim_create_autocmd({ "TextChanged", "InsertLeave", "CursorHold", "BufEnter" }, {
            desc = "enabling codelens for markdow_oxide backreference count",
            buffer = bufnr,
            callback = function()
              if codelens_supported(bufnr) then
                vim.lsp.codelens.enable(true, { bufnr = bufnr })
              end
            end,
          })

          if codelens_supported(bufnr) then
            vim.lsp.codelens.enable(true, { bufnr = bufnr })
          end
        end,
      } -- end opts.servers.markdown_oxide
    end, -- end opts func
  },
  {
    "religiosa1/markdown-subtree.nvim",
    -- dev = true,
    -- dir = "~/Projects/markdown-subtree.nvim",
    lazy = true,
    ft = { "markdown" },
    opts = {},
    init = function()
      require("which-key").add {
        { "<localleader>s", group = "Markdown subtree" },
      }
      require("util.multikey").set("n", "<CR>", function(ctx)
        if vim.bo[ctx.buf].filetype ~= "markdown" then
          return false
        end
        return require("util.markdown_links").follow()
      end, { desc = "Follow markdown link" })
      -- doom's C-RET / C-S-RET; in tables markdown-table's handler below takes them
      for lhs, direction in pairs { ["<C-CR>"] = "below", ["<C-S-CR>"] = "above" } do
        require("util.multikey").set({ "n", "i" }, lhs, function(ctx)
          if vim.bo[ctx.buf].filetype ~= "markdown" then
            return false
          end
          return require("util.markdown_lists").insert_item(direction, get_count(ctx))
        end, { desc = "Insert markdown list item " .. direction })
      end
      -- doom's M-RET: a list item in lists, else org-insert-heading respecting content
      require("util.multikey").set({ "n", "i" }, "<M-CR>", function(ctx)
        if vim.bo[ctx.buf].filetype ~= "markdown" then
          return false
        end
        if require("util.markdown_lists").insert_item_at_cursor(get_count(ctx)) == false then
          require("markdown-subtree").insert_heading()
        end
      end, { desc = "Insert markdown list item or heading" })
      -- org's M-left/right on list items; on headings the subtree handlers below come first
      for lhs, direction in pairs { ["<M-.>"] = "indent", ["<M-,>"] = "outdent" } do
        require("util.multikey").set({ "n", "i" }, lhs, function(ctx)
          if vim.bo[ctx.buf].filetype ~= "markdown" then
            return false
          end
          return require("util.markdown_lists").change_level(direction)
        end, { desc = "Markdown heading or list item " .. direction })
      end
      -- On a heading line M-jk move the subtree (org's M-up/down); >>/<< and M-,/M-. (insert mode
      -- too) change that heading's level only (org's M-left/right; M-hl are taken by tmux).
      -- Elsewhere the usual keys.
      -- LazyVim maps M-jk on VeryLazy after this hook runs, schedule past it so multikey
      -- falls back to its line move.
      vim.api.nvim_create_autocmd("User", {
        pattern = "VeryLazy",
        once = true,
        callback = vim.schedule_wrap(function()
          local bindings = {
            { "n", "<M-j>", "move_down" },
            { "n", "<M-k>", "move_up" },
            { "n", ">>", "demote_heading" },
            { "n", "<<", "promote_heading" },
            { { "n", "i" }, "<M-.>", "demote_heading" },
            { { "n", "i" }, "<M-,>", "promote_heading" },
          }
          for _, binding in ipairs(bindings) do
            local mode, lhs, method = unpack(binding)
            require("util.multikey").set(mode, lhs, function(ctx)
              if vim.bo[ctx.buf].filetype ~= "markdown" then
                return false
              end
              local ms = require("markdown-subtree")
              if not ms.is_heading() then
                return false
              end
              ms[method]()
            end, { priority = 10, desc = "Markdown subtree " .. method })
          end
        end),
      })
    end,
    keys = (function()
      local function ms(method, args)
        return function()
          require("markdown-subtree")[method](args)
        end
      end
      local function heading(method)
        return function()
          require("nvim-treesitter-textobjects.move")[method]("@class.outer", "textobjects")
        end
      end
      return {
        { "<localleader>sh", ms("promote"), ft = "markdown", desc = "Promote subtree" },
        { "<localleader>sl", ms("demote"), ft = "markdown", desc = "Demote subtree" },
        { "<localleader>sk", ms("move_up"), ft = "markdown", desc = "Move subtree up" },
        { "<localleader>sj", ms("move_down"), ft = "markdown", desc = "Move subtree down" },
        -- ]c/[c is any heading here (treesitter-textobjects' class); multicursor jumps stay on ]Q/[Q
        -- ]h/[h as in doom markdown; git hunks moved to ]g/[g
        { "]h", heading("goto_next_start"), mode = { "n", "x", "o" }, ft = "markdown", desc = "Next heading" },
        { "[h", heading("goto_previous_start"), mode = { "n", "x", "o" }, ft = "markdown", desc = "Prev heading" },
        { "]C", ms("next_sibling"), mode = { "n", "x", "o" }, ft = "markdown", desc = "Next sibling heading" },
        { "[C", ms("prev_sibling"), mode = { "n", "x", "o" }, ft = "markdown", desc = "Prev sibling heading" },
        -- evil-markdown's gj/gk; j/k still do display lines (LazyVim maps them to native gj/gk)
        { "gj", ms("next_sibling"), mode = { "n", "x", "o" }, ft = "markdown", desc = "Next sibling heading" },
        { "gk", ms("prev_sibling"), mode = { "n", "x", "o" }, ft = "markdown", desc = "Prev sibling heading" },
        { "<localleader>sm", subtree_hydra, ft = "markdown", desc = "Subtree promote/demote/move mode (hjkl)" },
        { "<localleader>sd", ms("delete"), ft = "markdown", desc = "Delete subtree" },
        {
          "<localleader>sx",
          ms("delete", { register = "_" }),
          ft = "markdown",
          desc = "Delete subtree into a black hole",
        },
        { "<localleader>sr", ms("refile"), ft = "markdown", desc = "Refile subtree in buffer" },
        { "<localleader>sR", ms("refile", { scope = "dir" }), ft = "markdown", desc = "Refile subtree in project" },
      }
    end)(),
    -- see also the subtree aR/iR textobjects for nvim-mini/mini.ai in lua/plugins/override_mini.lua
  },
  {
    "religiosa1/markdown-table.nvim",
    -- dev = true,
    -- dir = "~/Projects/markdown-table.nvim",
    lazy = true,
    ft = { "markdown", "text", "plaintext" },
    opts = {
      align = { on_insert_leave = true },
    },
    config = function(_, opts)
      local mt = require("markdown-table")
      mt.setup(opts)
      -- global and buffer-local, like LazyVim's <leader>uf/uF autoformat toggles
      for _, scope in ipairs { { "g", "<localleader>bu", "" }, { "b", "<localleader>bU", " (buffer)" } } do
        local var, lhs, suffix = unpack(scope)
        Snacks.toggle({
          name = "Table auto-align" .. suffix,
          get = function()
            return mt.auto_align_enabled()
          end,
          set = function(state)
            vim[var].markdown_table_auto_align = state
          end,
        }):map(lhs)
      end
    end,
    init = function()
      local table_ft = { markdown = true, text = true, plaintext = true }
      -- { modes, lhs, markdown-table action }; the key is handed on when the action didn't act
      -- (not in a table), down to the <Tab> fold cycle, mini.pairs <CR>, plain o/O
      -- with auto-align off, nav keys only move the cursor, leaving the text alone,
      -- and edit keys fall back to their usual action
      local table_keys = {
        { { "n", "i" }, "<Tab>", "next_cell", nav = true },
        { { "n", "i" }, "<S-Tab>", "prev_cell", nav = true },
        { "i", "<CR>", "next_row", nav = true },
        -- doom's RET; below the default priority, so links in cells are still followed
        { "n", "<CR>", "blank_cell", args = { insert = true }, edit = true, priority = 4 },
        { "n", "o", "insert_row", args = { insert = true }, edit = true },
        { "n", "O", "insert_row", args = { position = "before", insert = true }, edit = true },
        -- not `edit`: there's no usual action to fall back to
        { { "n", "i" }, "<C-CR>", "insert_row", args = { insert = true }, count = true },
        { { "n", "i" }, "<C-S-CR>", "insert_row", args = { position = "before", insert = true }, count = true },
      }
      for _, spec in ipairs(table_keys) do
        local modes, lhs, action = unpack(spec)
        ---@cast lhs string
        require("util.multikey").set(modes, lhs, function(ctx)
          if not table_ft[vim.bo[ctx.buf].filetype] then
            return false
          end
          local mt = require("markdown-table")
          local align = mt.auto_align_enabled(ctx.buf)
          if spec.edit and not align then
            return false
          end
          local args = spec.nav and { align = align } or spec.args
          local count = spec.count and get_count(ctx) or 1
          if not mt[action](args) then
            return false
          end
          for _ = 2, count do
            mt[action](args)
          end
        end, { priority = spec.priority or 10, desc = "Markdown table " .. action })
      end

      require("which-key").add {
        { "<localleader>b", group = "Markdown table" },
        { "<localleader>bi", group = "md table insert" },
        { "<localleader>bd", group = "md table delete" },
        { "<localleader>bx", group = "md table delete into _" },
        { "<localleader>bs", group = "md table sort" },
        { "<localleader>be", group = "md table export" },
      }
    end,
    keys = (function()
      local function mt(method, args)
        return function()
          require("markdown-table")[method](args)
        end
      end
      local nx = { "n", "x" }
      return {
        {
          "<localleader>bdc",
          mt("delete_column", { to_reg = true }),
          mode = nx,
          desc = "Delete a markdown table column",
        },
        {
          "<localleader>bxc",
          mt("delete_column"),
          mode = nx,
          desc = "Delete a markdown table column into a black hole",
        },
        {
          "<localleader>biC",
          mt("paste_column", { paste_mode = "before" }),
          desc = "Insert a markdown table column before",
        },
        {
          "<localleader>bic",
          mt("paste_column", { paste_mode = "after" }),
          desc = "Add a markdown table column after",
        },
        { "<localleader>biR", mt("insert_row", { position = "before" }), desc = "Insert a markdown table row before" },
        { "<localleader>bir", mt("insert_row", { position = "after" }), desc = "Insert a markdown table row after" },
        {
          "<localleader>bP",
          mt("paste_column", { paste_mode = "before", from_reg = true }),
          desc = "Paste a markdown table column before",
        },
        {
          "<localleader>bp",
          mt("paste_column", { paste_mode = "after", from_reg = true }),
          desc = "Paste a markdown table column after",
        },
        {
          "<localleader>by",
          mt("yank_converted", { direction = "to_tsv" }),
          mode = nx,
          desc = "Yank TSV representation",
        },
        {
          "<localleader>bY",
          mt("yank_converted", { direction = "to_tsv", skip_header = true }),
          mode = nx,
          desc = "Yank TSV without header",
        },
        { "<localleader>bsa", mt("sort", { method = "alpha" }), mode = nx, desc = "Sort column ALPHA" },
        {
          "<localleader>bsA",
          mt("sort", { method = "alpha", reverse = true }),
          mode = nx,
          desc = "Sort column REV ALPHA",
        },
        { "<localleader>bsn", mt("sort", { method = "numeric" }), mode = nx, desc = "Sort column NUMERIC" },
        {
          "<localleader>bsN",
          mt("sort", { method = "numeric", reverse = true }),
          mode = nx,
          desc = "Sort column REV NUMERIC",
        },
        { "<localleader>bst", mt("sort", { method = "time" }), mode = nx, desc = "Sort column TIME" },
        {
          "<localleader>bsT",
          mt("sort", { method = "time", reverse = true }),
          mode = nx,
          desc = "Sort column REV TIME",
        },
        { "<localleader>bb", mt("blank_cell"), mode = nx, desc = "Blank cell" },
        {
          "<localleader>bm",
          function()
            table_hydra("Move row/column", function(mt, dir)
              if dir == "up" or dir == "down" then
                return mt.move_row(dir)
              end
              return mt.move_column(dir)
            end)
          end,
          desc = "Move row/column mode (hjkl)",
        },
        {
          "<localleader>bM",
          function()
            -- carry the cell: the table ends up with just origin and target swapped
            local carry = {} -- shared by every move of this session
            table_hydra("Move cell", function(mt, dir)
              return mt.move_cell(dir, carry)
            end)
          end,
          desc = "Move cell mode (hjkl)",
        },
        {
          "<localleader>bii",
          function()
            -- org's M-S-arrows, M-J/M-L in Doom, but in all four directions
            table_hydra("Insert row/column", function(mt, dir)
              if dir == "up" or dir == "down" then
                return mt.insert_row { position = dir == "up" and "before" or "after", keep_cursor = true }
              end
              return mt.paste_column { paste_mode = dir == "left" and "before" or "after", keep_cursor = true }
            end)
          end,
          desc = "Insert row/column mode (hjkl)",
        },
        { "<localleader>ba", mt("align"), desc = "Align table" },
        -- as in doom: convert the selection, or create a table without one
        { "<localleader>bc", mt("create_or_convert"), mode = nx, desc = "Create or convert to a markdown table" },
        -- no selection needed: paste a TSV, CSV or a box table drawn by claude or duckdb, then convert
        { "<localleader>bj", mt("convert_under_cursor"), mode = nx, desc = "Convert table under cursor" },
        {
          "<localleader>bJ",
          mt("convert_under_cursor", { blank_header = true }),
          mode = nx,
          desc = "Convert table under cursor, blank header",
        },
        { "<localleader>bet", mt("convert_table", { direction = "to_tsv" }), mode = nx, desc = "Table to TSV" },
        {
          "<localleader>beT",
          mt("convert_table", { direction = "to_tsv", skip_header = true }),
          mode = nx,
          desc = "Table to TSV without header",
        },
        {
          "<localleader>beb",
          mt("convert_table", { direction = "to_box" }),
          mode = nx,
          desc = "Table to box-drawing table",
        },
      }
    end)(),
  },
}
