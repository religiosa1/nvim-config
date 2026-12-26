local langmap = require("util.langmap")

return {
  {
    "nvim-mini/mini.pairs",
    config = function(_, opts)
      LazyVim.mini.pairs(opts)
      -- mini.pairs doesn't map <CR> when one already exists, and multikey owns <CR>
      -- (markdown tables): pair-aware <CR> becomes its last handler.
      require("util.multikey").set("i", "<CR>", function()
        vim.api.nvim_feedkeys(MiniPairs.cr(), "in", false)
      end, { priority = 0, desc = "MiniPairs <CR>" })

      local pairs = require("mini.pairs")
      local open = pairs.open
      -- overriding open to account for unbalanced quotes
      pairs.open = function(pair, neigh_pattern)
        local o, c = pair:sub(1, 1), pair:sub(2, 2)
        if o == c then
          local line = vim.api.nvim_get_current_line()
          local col = vim.api.nvim_win_get_cursor(0)[2]
          local before = line:sub(1, col):gsub("\\.", "") -- drop escaped chars
          local _, count = before:gsub(vim.pesc(o), "")
          if count % 2 == 1 then
            return o -- odd quote already open on line -> just close, don't pair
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
      -- markdown heading subtree, "i" is its body
      opts.custom_textobjects.R = function(ai_type)
        if vim.bo.filetype ~= "markdown" or not package.loaded["markdown-subtree"] then
          return {}
        end
        return require("markdown-subtree").mini_ai_regions(ai_type)
      end
      -- evil-org's ae/ie and ar/ir; outside markdown objects "e" stays LazyVim's word part
      local word_part = opts.custom_textobjects.e
      opts.custom_textobjects.e = function(...)
        return require("util.markdown_textobjects").object(...) or word_part
      end
      opts.custom_textobjects.r = function(...)
        return require("util.markdown_textobjects").greater_element(...)
      end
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
            { "ae", desc = "CamelCase / snake_case, markdown table cell" },
            { "ie", desc = "CamelCase / snake_case, markdown table cell" },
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
          { "ar", desc = "markdown table with blank lines below" },
          { "ir", desc = "markdown table" },
          { "aR", desc = "markdown subtree" },
          { "iR", desc = "markdown subtree body" },
        },
      })
    end,
  },
}
