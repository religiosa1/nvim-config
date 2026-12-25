-- prose filetypes: completion menu is manual-only (<C-n>)
-- markdown isn't here: it has no buffer words source, so the menu stays quiet in plain text
local prose_filetypes = { org = true, text = true }

--- Text between the last whitespace and the cursor
---@param ctx blink.cmp.Context
---@return string
local function typed_word(ctx)
  return ctx.line:sub(1, ctx.cursor[2]):match("%S*$")
end

return {
  {
    "saghen/blink.cmp",
    opts = {
      sources = {
        per_filetype = {
          -- only tags in the frontmatter tags field and notes in wiki links, no buffer words or snippets
          markdown = function()
            if require("util.obsidian_tags").is_active() then
              return { "obsidian_tags" }
            end
            local links = require("util.obsidian_links")
            if links.is_active() then
              return { links.is_bang_link() and "obsidian_links" or "lsp" }
            end
            return { "lsp", "path", "snippets" }
          end,
        },
        providers = {
          snippets = {
            -- blink matches keyword characters only, so `<s` would pop up on every word with an "s"
            transform_items = function(ctx, items)
              if vim.bo[ctx.bufnr].filetype ~= "markdown" then
                return items
              end
              local typed = typed_word(ctx)
              return vim.tbl_filter(function(item)
                return vim.startswith(item.label, typed)
              end, items)
            end,
          },
          obsidian_tags = { name = "Tags", module = "util.obsidian_tags" },
          obsidian_links = { name = "Notes", module = "util.obsidian_links" },
        },
      },
      fuzzy = {
        sorts = { "exact", "score", "sort_text" },
      },
      completion = {
        menu = {
          auto_show = function()
            return not prose_filetypes[vim.bo.filetype]
          end,
        },
        ghost_text = {
          -- enter accepts visible ghost text, which eats newlines in prose where the menu is hidden
          show_without_menu = false,
        },
        trigger = {
          show_on_insert_on_trigger_character = false,
        },
        list = {
          selection = {
            -- markdown: enter is a newline unless an item was picked, otherwise it turns quotes into
            -- callouts and new tags into existing ones. Org-style snippets (`<s`) are typed on purpose.
            preselect = function(ctx)
              return vim.bo.filetype ~= "markdown" or vim.startswith(typed_word(ctx), "<")
            end,
            auto_insert = true,
          },
        },
        accept = {
          -- not entirely sure I like it, keeping it here for maybe disabling later
          auto_brackets = {
            enabled = true,
            -- fall back to semantic-token resolution instead of blindly adding ()
            -- for any Function/Method-kind item: fixes svelte css pseudo-class
            -- completions (::after etc.) and reduces spurious () when passing
            -- a function as a callback arg
            kind_resolution = {
              blocked_filetypes = {
                "typescriptreact",
                "javascriptreact",
                "vue",
                "typescript",
                "javascript",
                "svelte",
              },
            },
          },
        },
      },

      -- mimicking vscode -- both tab (from super-tab) and enter accepts
      -- keymap = {
      --   preset = "super-tab",
      --   ["<CR>"] = { "select_and_accept", "fallback" },
      -- },

      -- https://cmp.saghen.dev/configuration/keymap.html#enter
      keymap = {
        preset = "enter",
        ["<C-space>"] = {}, -- show documentation -- remapped bellow
        ["<A-m>"] = { "show_documentation", "hide_documentation" },
        ["<C-p>"] = { "select_prev", "fallback_to_mappings" },
        ["<C-n>"] = { "show", "select_next", "fallback_to_mappings" },
        ["<Tab>"] = { "snippet_forward", "select_next", "fallback" },
        ["<S-Tab>"] = { "snippet_backward", "select_prev", "fallback" },
        -- close the menu without leaving insert mode -- InsertLeave moves the
        -- cursor off the tabstop, which kills the vim.snippet session
        -- ["<Esc>"] = { "cancel", "fallback" },

        -- ["<Up>"] = { "snippet_forward", "fallback" },
        -- ["<Down>"] = { "snippet_backward", "fallback" },

        ["<Up>"] = { "select_prev", "fallback" },
        ["<Down>"] = { "select_next", "fallback" },
        ["<C-k>"] = { "select_prev", "fallback" },
        ["<C-j>"] = { "select_next", "fallback" },
      },
    },
  },
}
