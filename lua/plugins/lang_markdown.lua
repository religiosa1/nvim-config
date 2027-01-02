-- SilverBullet's ```space-lua fences; nvim turns "-" into "_" before looking the name up
vim.treesitter.language.register("lua", "space_lua")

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
      -- LazyVim turns these off, and then [-] is drawn as a link, without its brackets.
      -- Icons are plain text, so that all three states look alike.
      checkbox = {
        enabled = true,
        bullet = true,
        unchecked = { icon = "[ ]" },
        checked = { icon = "[x]" },
        custom = {
          todo = { raw = "[-]", rendered = "[-]", highlight = "RenderMarkdownUnchecked" },
        },
      },
      win_options = {
        -- https://github.com/MeanderingProgrammer/render-markdown.nvim/blob/e41b0002fe4196825450ab5a6343300c40791d51/README.md?plain=1#L639-L644
        -- See :h 'conceallevel'
        conceallevel = {
          -- Defaults to getting conceallevel from opts, but its' set in autocmd, so overriding manually to 0
          default = 0, -- default is vim.api.nvim_get_option_value('conceallevel', {})
          -- Used when being rendered, concealed text is hidden unless it has a replacement:
          -- 3 would hide the brackets of [1/3], see queries/markdown_inline/highlights.scm
          rendered = 2,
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
  -- org-like editing: tables, headings, lists, links
  {
    "religiosa1/mdorg.nvim",
    -- dir = "~/Projects/mdorg.nvim",
    ft = { "markdown", "text", "plaintext" },
    opts = {
      filetypes = { markdown = true, text = { "table" }, plaintext = { "table" } },
      table = { align = { on_insert_leave = true } },
      subtree = { insert_heading_respect_content = false }, -- <M-C-CR> does that instead
      link = {
        goto_definition = function()
          vim.api.nvim_feedkeys("gd", "m", false)
        end,
      },
      keys = {
        -- M-hl are taken by tmux
        n = {
          ["<M-h>"] = false,
          ["<M-l>"] = false,
          ["<M-,>"] = "move_left",
          ["<M-.>"] = "move_right",
          ["<M-C-CR>"] = { "subtree", "insert_heading", { respect_content = true } },
        },
        i = {
          ["<M-h>"] = false,
          ["<M-l>"] = false,
          ["<M-,>"] = "move_left",
          ["<M-.>"] = "move_right",
          ["<M-C-CR>"] = { "subtree", "insert_heading", { respect_content = true } },
        },
        textobjects = false, -- mini.ai has them, see override_mini.lua
      },
    },
    config = function(_, opts)
      require("mdorg").setup(opts)
      local hydra = require("mdorg.hydra")
      hydra.start = require("util.langmap").with_latin_getcharstr(hydra.start)

      -- global and buffer-local, like LazyVim's <leader>uf/uF autoformat toggles
      for _, scope in ipairs { { "g", "<localleader>bu", "" }, { "b", "<localleader>bU", " (buffer)" } } do
        local var, lhs, suffix = unpack(scope)
        Snacks.toggle({
          name = "Table auto-align" .. suffix,
          get = function()
            return require("mdorg.table").auto_align_enabled()
          end,
          set = function(state)
            vim[var].mdorg_table_auto_align = state
          end,
        }):map(lhs)
      end
    end,
    keys = (function()
      local function heading(method)
        return function()
          require("nvim-treesitter-textobjects.move")[method]("@class.outer", "textobjects")
        end
      end
      local function sibling(method)
        return function()
          require("mdorg.subtree")[method]()
        end
      end
      local nxo = { "n", "x", "o" }
      return {
        -- ]c/[c is any heading here (treesitter-textobjects' class); multicursor jumps stay on ]Q/[Q
        -- ]h/[h as in doom markdown; git hunks moved to ]g/[g
        { "]h", heading("goto_next_start"), mode = nxo, ft = "markdown", desc = "Next heading" },
        { "[h", heading("goto_previous_start"), mode = nxo, ft = "markdown", desc = "Prev heading" },
        { "]C", sibling("next_sibling"), mode = nxo, ft = "markdown", desc = "Next sibling heading" },
        { "[C", sibling("prev_sibling"), mode = nxo, ft = "markdown", desc = "Prev sibling heading" },
      }
    end)(),
  },
}
