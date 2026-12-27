local langmap = require("util.langmap")

-- languages where " right after a letter can open a string: f"", rb"". mini.pairs itself never pairs ' there
local string_prefix_filetypes = { python = true, rust = true }

--- Whether a quote typed after this text closes or continues something, rather than opens a pair
---@param before string line up to the cursor
---@param quote string
---@return boolean
local function is_lone_quote(before, quote)
  before = before:gsub("\\.", "") -- drop escaped chars
  local _, count = before:gsub(vim.pesc(quote), "")
  if count % 2 == 1 then
    return true
  end
  if quote == '"' and string_prefix_filetypes[vim.bo.filetype] and before:match("%f[%w_][bBfFrRuU][bBfFrR]?$") then
    return false
  end
  -- \128-\255: non-ascii letters, %w doesn't know them
  return before:match("[%w_\128-\255]$") ~= nil
end

return {
  {
    "nvim-mini/mini.pairs",
    opts = {
      -- Whitelist, like vscode's autoCloseBefore: pair only before whitespace, closers and some punctuation.
      -- "<" is for typing between tags.
      skip_next = "[^%s%)%]}<>;:,=]",
    },
    config = function(_, opts)
      LazyVim.mini.pairs(opts)
      -- mini.pairs skips its global <CR> when the current buffer has one, as markdown does
      vim.keymap.set(
        "i",
        "<CR>",
        "v:lua.MiniPairs.cr()",
        { expr = true, replace_keycodes = false, desc = "MiniPairs <CR>" }
      )

      local pairs = require("mini.pairs")
      local open = pairs.open
      -- overriding open to account for unbalanced quotes and quotes next to words
      pairs.open = function(pair, neigh_pattern)
        local o, c = pair:sub(1, 1), pair:sub(2, 2)
        -- the buffer line says nothing about what's typed in the cmdline
        if o == c and vim.fn.mode() ~= "c" then
          local col = vim.api.nvim_win_get_cursor(0)[2]
          if is_lone_quote(vim.api.nvim_get_current_line():sub(1, col), o) then
            return o
          end
        end
        return open(pair, neigh_pattern)
      end
    end,
  },
  {
    "nvim-mini/mini.surround",
    opts = function(_, opts)
      opts.custom_surroundings = opts.custom_surroundings or {}
      -- "j" for generic: identifier (word/./:: chars) followed by balanced <>
      -- e.g. Array<string>, Map<K, V>, Vec::<i32>
      opts.custom_surroundings.j = {
        input = { "%f[%w_%.:][%w_%.:]+%b<>", "^.-<().*()>$" },
        output = function()
          local name = MiniSurround.user_input("Generic name")
          if name == nil then
            return nil
          end
          return { left = name .. "<", right = ">" }
        end,
      }
    end,
    config = function(_, opts)
      local surround = require("mini.surround")
      surround.setup(opts)
      -- ids are read inside these (via operatorfunc / <Cmd>), not in the mappings
      for _, name in ipairs { "add", "delete", "replace", "find", "highlight" } do
        surround[name] = langmap.with_latin_getcharstr(surround[name])
      end
    end,
  },
  {
    "nvim-mini/mini.ai",
    opts = function(_, opts)
      opts.custom_textobjects = opts.custom_textobjects or {}
      -- "m" for method-chain link, incl. the leading '.' or ':' -- and potentially trailing . for go
      -- %s between . and the word is for capturing trailing . syntax, as in golang
      opts.custom_textobjects.m = {
        "[.:]%s*[%w_]+%b()", -- around
        "^[.:]%s*[%w_]+%(().*()%)$", -- inner
      }
      -- "j" for generic: identifier (word/./:: chars) followed by balanced <>
      -- e.g. Array<string>, Map<K, V>, Vec::<i32>
      -- "a" is just "<...>" (name kept), "i" is content inside <>
      opts.custom_textobjects.j = {
        "%f[%w_%.:][%w_%.:]+%b<>",
        "^.-()<().-()>()$",
      }
      -- for markdown fenced Code block, linewise
      -- "i" is content lines only (no fences, no ```lang), "a" includes fences
      opts.custom_textobjects.O = function(ai_type)
        local parser = vim.treesitter.get_parser(0, nil, { error = false })
        if not parser or parser:lang() ~= "markdown" then
          return {}
        end
        local root = parser:parse()[1]:root()
        local query = vim.treesitter.query.parse("markdown", "(fenced_code_block) @block")
        local regions = {}
        for _, block in query:iter_captures(root, 0) do
          local open_row = block:range()
          local close_row, content_end_row
          for child in block:iter_children() do
            if child:type() == "fenced_code_block_delimiter" and child:range() ~= open_row then
              close_row = child:range()
            elseif child:type() == "code_fence_content" then
              local _, _, end_row, end_col = child:range()
              -- content range usually ends at col 0 of the next line
              content_end_row = end_col == 0 and end_row - 1 or end_row
            end
          end
          local from_row, to_row
          if ai_type == "a" then
            from_row, to_row = open_row, close_row or content_end_row or open_row
          elseif content_end_row then
            from_row, to_row = open_row + 1, close_row and close_row - 1 or content_end_row
          end
          if from_row and to_row >= from_row then
            local last_line = vim.fn.getline(to_row + 1)
            table.insert(regions, {
              from = { line = from_row + 1, col = 1 },
              to = { line = to_row + 1, col = math.max(#last_line, 1) },
              vis_mode = "V",
            })
          end
        end
        return regions
      end
      -- mdorg's evil-org objects: e is inline markup or a table cell, E a block or table row,
      -- r a table, list item or subtree, R a subtree. Repeating them selects what's around.
      -- Elsewhere "e" stays LazyVim's word part.
      local function org_object(id, fallback)
        return function(...)
          if not package.loaded["mdorg"] then -- it loads with the first markdown buffer
            return fallback or {}
          end
          return require("mdorg.textobj").mini_ai_spec(id, fallback)(...)
        end
      end
      opts.custom_textobjects.e = org_object("e", opts.custom_textobjects.e)
      opts.custom_textobjects.E = org_object("E")
      opts.custom_textobjects.r = org_object("r")
      opts.custom_textobjects.R = org_object("R")
    end,
    config = function(_, opts)
      -- LazyVim's config, repeated as this one replaces it
      require("mini.ai").setup(opts)
      LazyVim.on_load("which-key.nvim", function()
        vim.schedule(function()
          LazyVim.mini.ai_whichkey(opts)
          -- after LazyVim's own description of "e"
          require("which-key").add {
            mode = { "x", "o" },
            { "ae", desc = "CamelCase / snake_case, markdown markup or cell" },
            { "ie", desc = "CamelCase / snake_case, markdown markup or cell" },
          }
        end)
      end)

      -- textobject id is read in the mapping callbacks themselves
      local mappings = require("mini.ai").config.mappings
      langmap.wrap_getcharstr_mappings({ "o", "x" }, {
        mappings.around,
        mappings.inside,
        mappings.around_next,
        mappings.inside_next,
        mappings.around_last,
        mappings.inside_last,
      })
      langmap.wrap_getcharstr_mappings({ "n", "o", "x" }, { mappings.goto_left, mappings.goto_right })
    end,
  },
  -- which-key helper to go with it
  {
    "folke/which-key.nvim",
    opts = function(_, opts)
      vim.list_extend(opts.spec, {
        {
          mode = { "x", "o" }, -- visual + operator-pending, same as mini.ai's objects
          { "am", desc = "method chain link" },
          { "im", desc = "method chain args" },
          { "aj", desc = "generic <...> with name" },
          { "ij", desc = "generic <...> contents" },
          { "aO", desc = "markdown code block with fences" },
          { "iO", desc = "markdown code block contents" },
          { "aE", desc = "markdown block or table row" },
          { "iE", desc = "markdown block, heading text, code lines" },
          { "ar", desc = "markdown table, list item or subtree" },
          { "ir", desc = "markdown table, list item text or subtree body" },
          { "aR", desc = "markdown subtree" },
          { "iR", desc = "markdown subtree body" },
        },
      })
    end,
  },
}
