-- prose filetypes: completion menu is manual-only (<C-n>) unless toggled with <leader>uj
-- (frontmatter tags and wiki links are the exception, see util.obsidian_tags, util.obsidian_links)
local prose_filetypes = { markdown = true, org = true, text = true }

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
            return { inherit_defaults = true }
          end,
        },
        providers = {
          obsidian_tags = { name = "Tags", module = "util.obsidian_tags" },
          obsidian_links = { name = "Notes", module = "util.obsidian_links" },
        },
      },
      completion = {
        menu = {
          auto_show = function()
            return not prose_filetypes[vim.bo.filetype]
              or vim.g.prose_cmp_auto_show == true
              or require("util.obsidian_tags").is_active()
              or require("util.obsidian_links").is_active()
          end,
        },
        trigger = {
          show_on_insert_on_trigger_character = false,
        },
        list = {
          selection = {
            preselect = true,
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
