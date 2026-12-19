return {
  {
    "nvim-treesitter/nvim-treesitter",
    opts = function(_, opts)
      vim.list_extend(opts.ensure_installed, { "commonlisp" })
    end,
  },
  {
    "HiPhish/rainbow-delimiters.nvim",
    lazy = false,
    init = function()
      vim.g.rainbow_delimiters = {
        condition = function(bufnr)
          local ft = vim.bo[bufnr].filetype
          return ft == "janet" or ft == "lisp"
        end,
        -- outermost level uncoloured, then rainbow order, so nesting depth can be named by colour
        highlight = {
          "RainbowDelimiterPlain",
          "RainbowDelimiterRed",
          "RainbowDelimiterOrange",
          "RainbowDelimiterYellow",
          "RainbowDelimiterGreen",
          "RainbowDelimiterCyan",
          "RainbowDelimiterBlue",
          "RainbowDelimiterViolet",
        },
      }
      -- plugin's Cyan is actually grey; Plain is Normal's fg only (Normal's bg would cover cursorline).
      -- Re-set on ColorScheme since `:colorscheme` clears them.
      local function set_colors()
        vim.api.nvim_set_hl(0, "RainbowDelimiterCyan", { fg = "#56b6c2" })
        vim.api.nvim_set_hl(0, "RainbowDelimiterPlain", { fg = vim.api.nvim_get_hl(0, { name = "Normal" }).fg })
      end
      set_colors()
      vim.api.nvim_create_autocmd("ColorScheme", { callback = set_colors })

      -- Enclosing group marker: no fg, so it combines with the rainbow colour underneath.
      vim.api.nvim_set_hl(0, "RainbowDelimiterScope", { bold = true, underline = true, default = true })
      local scope_ns = vim.api.nvim_create_namespace("rainbow_scope")
      local function mark_scope(ev)
        vim.api.nvim_buf_clear_namespace(ev.buf, scope_ns, 0, -1)
        local ok, node = pcall(vim.treesitter.get_node, { bufnr = ev.buf })
        if not ok then
          return
        end
        -- nearest ancestor opened/closed by a delimiter token ("(", "@[", "}" ...)
        while node do
          local first, last = node:child(0), node:child(node:child_count() - 1)
          if first and not first:named() and first:type():match("[%(%[{]$")
              and not last:named() and last:type():match("^[%)%]}]") then
            for _, delim in ipairs({ first, last }) do
              local sr, sc, er, ec = delim:range()
              vim.api.nvim_buf_set_extmark(ev.buf, scope_ns, sr, sc,
                { end_row = er, end_col = ec, hl_group = "RainbowDelimiterScope", priority = 250 })
            end
            return
          end
          node = node:parent()
        end
      end
      vim.api.nvim_create_autocmd("FileType", {
        pattern = { "janet", "lisp" },
        callback = function(ev)
          vim.api.nvim_create_autocmd({ "CursorMoved", "CursorMovedI", "BufEnter" }, {
            buffer = ev.buf,
            callback = mark_scope,
          })
        end,
      })
    end,
    keys = {
      {
        "<leader>uP",
        function()
          local rd = require("rainbow-delimiters")
          local buf = vim.api.nvim_get_current_buf()
          rd.toggle(buf)
          local state = rd.is_enabled(buf) and "enabled" or "disabled"
          Snacks.notify.info("Rainbow delimiters " .. state, { title = "Toggle" })
        end,
        desc = "Toggle Rainbow Delimiters",
      },
    },
  },
}
