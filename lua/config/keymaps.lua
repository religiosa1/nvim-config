-- Keymaps are automatically loaded on the VeryLazy event
-- Default keymaps that are always set: https://github.com/LazyVim/LazyVim/blob/main/lua/lazyvim/config/keymaps.lua
-- Add any additional keymaps here

local langmap = require("util.langmap")

-- mapping <C-space> to noop, so we can switch keyboard layouts with it not affecting anything else
-- incremental treesitter is on S, see ../plugins/override_flash.lua:11
vim.keymap.set({ "n", "o", "x", "i" }, "<C-space>", "<nop>", { noremap = true })
-- insert mode: the terminal sends <C-space> as <C-@>, which triggers the
-- builtin i_CTRL-@ ("insert last inserted text + stop insert")
vim.keymap.set("i", "<C-@>", "<nop>", { noremap = true })

-- helix-like combinations for start-end of the line on the home row
local hidden = { desc = "which_key_ignore" }
vim.keymap.set({ "n", "o", "x" }, "gh", "^", hidden)
vim.keymap.set({ "n", "o", "x" }, "gH", "0", hidden)
vim.keymap.set({ "n", "o", "x" }, "gl", "g_", hidden)
vim.keymap.set({ "n", "o", "x" }, "gL", "$", hidden)

vim.keymap.set("n", "<A-J>", "<cmd>keeppatterns s/\\s*$/,/<cr>J", {
  desc = "Join lines with comma",
})
vim.keymap.set({ "n", "i" }, "<C-;>", function()
  local col = vim.api.nvim_win_get_cursor(0)[2]
  local is_insert = vim.api.nvim_get_mode().mode:match("^[iR]")
  if is_insert then
    col = math.max(col - 1, 0) -- <Esc> moves cursor one left
  end
  local at_word_start = col == 0 or vim.api.nvim_get_current_line():sub(col, col):match("%s")
  local keys = (is_insert and "<Esc>" or "")
    .. (at_word_start and "" or "B")
    .. "i<CR><Esc>"
    .. (is_insert and "A" or "l")
  vim.api.nvim_feedkeys(vim.keycode(keys), "ni", false)
end, { desc = "Move WORD to next line" })

-- move record macro to <C-q> from just q, as I apparently constantly hit q by accident
vim.keymap.set("n", "<C-q>", "q", { noremap = true, desc = "Record macro" })
vim.keymap.set("n", "q", "<nop>", { noremap = true })
-- keep cmdline-window history reachable
vim.keymap.set("n", "q:", "q:", { noremap = true, desc = "Command history window" })
vim.keymap.set("n", "q/", "q/", { noremap = true, desc = "Search history window" })
vim.keymap.set("n", "q?", "q?", { noremap = true, desc = "Search history window (backward)" })

-- native multicursor: builtin <C-l> clear is taken by tmux navigation
if vim.fn.has("nvim-0.13") == 1 then
  local mc_ns = vim.api.nvim_create_namespace("nvim.multicursor")
  vim.keymap.set("n", "ql", function()
    vim.api.nvim_buf_clear_namespace(0, mc_ns, 0, -1)
  end, { desc = "Clear multicursors" })
  -- q is <Nop>'d, so builtin q= needs a passthrough like q:
  vim.keymap.set("n", "q=", "q=", { noremap = true, desc = "Toggle multicursor follow" })
  -- zq is a finger twister, and search motions are the most common use
  vim.keymap.set({ "n", "x" }, "q*", "zq*", { noremap = true, desc = "Cursor at each word match" })
  vim.keymap.set({ "n", "x" }, "qn", "zqn", { noremap = true, desc = "Cursor at each search match" })
  -- built-in is ]C, but I'm pretty sure I'll never remember it and "the last quicklist item" is BS
  vim.keymap.set({ "n", "x", "o" }, "]Q", "]C", { noremap = true, desc = "Next multicursor" })
  vim.keymap.set({ "n", "x", "o" }, "[Q", "[C", { noremap = true, desc = "Prev multicursor" })
  -- zq can't use flash's Lua f/t mappings as a motion; noremap feeds the builtin ones
  -- F/T left out: zq only repeats forward, builtin zqF places nothing either
  for _, motion in ipairs { "f", "t" } do
    vim.keymap.set({ "n", "x" }, "zq" .. motion, "zq" .. motion, { noremap = true, desc = "Cursor at each " .. motion })
  end

  -- FIXME: temporary workaround for https://github.com/neovim/neovim/issues/42850
  -- 0.13 drops the modifier when 'langmap' translates a multibyte key, so
  -- <C-ц> mappings never fire. Feed the latin chord instead (<C-ц> -> <C-w>).
  -- Ctrl only: nvim translates Alt chords itself, and refeeding those kills the mapping it found.
  -- Remove once the issue is fixed.
  vim.on_key(function(_, typed)
    -- terminal mode: leave chords for the program in it
    if typed == "" or vim.fn.mode() == "t" then
      return
    end
    local mods, char = vim.fn.keytrans(typed):match("^<(%a%-[%a%-]*)(.+)>$")
    local latin = char and mods:find("C-", 1, true) and langmap.to_latin(char)
    if not latin then
      return
    end
    vim.api.nvim_feedkeys(vim.keycode("<" .. mods .. latin .. ">"), "mi", false)
    return ""
  end, vim.api.nvim_create_namespace("langmap_chord_workaround"))
end

vim.keymap.set("i", "<C-d>", "<Delete>", { desc = "Delete forward" })
vim.keymap.set("i", "<C-s>", "<C-o>dw", { desc = "Delete forward word" })

-- Vim normally uses C-d in insert mode to decrease indent, but this conflicts with our delete binding
-- So let's switch that to <A-t>. <C-T> is already taken by ghostty and such
vim.keymap.set("i", "<A-t>", "<C-o><<", { silent = true })
-- for consistency with shell cursor jumps ctrl-a/ctrl-e in insert mode vim.keymap.set("i", "<C-a>", "<C-o>I", { silent = true })
vim.keymap.set("i", "<C-e>", "<C-o>A", { silent = true })
vim.keymap.set("i", "<A-f>", "<C-o>w", { silent = true })
vim.keymap.set("i", "<A-b>", "<C-o>b", { silent = true })

-- Go To definition in a vertical split
vim.keymap.set("n", "g<C-v>", "<C-w>v:lua Snacks.picker.lsp_definitions()<CR>", { desc = "Go to definition in Vsplit" })

-- tmux-style zoom toggle
-- NOTE: <C-w>f shadows the native "open file under cursor in a split"
for _, lhs in ipairs { "<C-w>z", "<C-w>f" } do
  vim.keymap.set("n", lhs, function()
    Snacks.zen.zoom()
  end, { desc = "Zoom window" })
end

---Absolute path of the current buffer, or nil (with a warning) if it isn't a file.
---@return string?
local function current_file_path()
  local path = vim.fn.expand("%:p")
  if path == "" or vim.bo.buftype ~= "" then
    vim.notify("Current buffer is not a file", vim.log.levels.WARN)
    return nil
  end
  return path
end

-- Global fallback: filetype-specific buffer-local <localleader>r maps (Run Lua, janet, openscad) win over it.
vim.keymap.set("n", "<localleader>r", function()
  local run = require("util.run")
  local interpreter = run.shebang(0)
  if not interpreter then
    vim.notify("No shebang to run this file with", vim.log.levels.WARN, { title = "Run" })
    return
  end
  if current_file_path() then
    run.file(0, interpreter)
  end
end, { desc = "Run file via shebang" })

require("which-key").add {
  {
    "<leader>y",
    group = "Yank file",
    mode = { "n" },
  },
}
vim.keymap.set("n", "<leader>yy", function()
  local path = current_file_path()
  if not path then
    return
  end
  require("util.files").yank_relative_path(path)
end, { desc = "Yank relative path" })

vim.keymap.set("n", "<leader>yY", function()
  local path = current_file_path()
  if not path then
    return
  end
  require("util.files").yank_absolute_path(path)
end, { desc = "Yank absolute path" })

vim.keymap.set("n", "<leader>yn", function()
  local path = current_file_path()
  if not path then
    return
  end
  require("util.files").yank_file_name(path)
end, { desc = "Yank file name" })

vim.keymap.set("n", "<leader>yf", function()
  local path = current_file_path()
  if not path then
    return
  end
  require("util.files").copy_files_to_clipboard { path }
end, { desc = "Copy file into system clipboard" })

-- Copy relative filename and pos
vim.keymap.set({ "n", "x" }, "<leader>l", function()
  local relative_path = vim.fn.expand("%:.")
  local mode = vim.fn.mode()
  local output = relative_path
  if mode ~= "v" and mode ~= "V" then
    local pos = vim.api.nvim_win_get_cursor(0)
    output = relative_path .. ":" .. pos[1]
  else
    local pos = vim.fn.getregionpos(vim.fn.getpos("v"), vim.fn.getpos("."), { type = mode })

    ---@type [integer, integer, integer, integer] | nil, [integer, integer, integer, integer] | nil
    local start_pos, end_pos
    if #pos > 0 then
      start_pos = pos[1][1]
      end_pos = pos[#pos][2]
    end
    local range = ""
    if start_pos ~= nil and end_pos ~= nil then
      if mode == "V" then
        if start_pos[2] ~= end_pos[2] then
          range = string.format("%d-%d", start_pos[2], end_pos[2])
        else
          range = string.format("%d", start_pos[2])
        end
      elseif mode == "v" then
        if start_pos[2] ~= end_pos[2] or start_pos[3] ~= end_pos[3] then
          range = string.format("%d:%d-%d:%d", start_pos[2], start_pos[3], end_pos[2], end_pos[3])
        else
          range = string.format("%d:%d", start_pos[2], end_pos[3])
        end
      end
    end
    output = range ~= "" and (relative_path .. ":" .. range) or relative_path
  end
  vim.fn.setreg("+", output)
  vim.notify(output, vim.log.levels.INFO, { title = "Copied position", ft = "text" })
  -- deselecting visual selection if it's there
  local keys = vim.api.nvim_replace_termcodes("<Esc>", true, false, true)
  vim.api.nvim_feedkeys(keys, "nx", false)
end, {
  desc = "Copy filename:linenumber",
})

-- selecting previously pasted text, aka easier "`[v`]"
vim.keymap.set("n", "gp", function()
  return "`[" .. vim.fn.getregtype():sub(1, 1) .. "`]"
end, { expr = true, desc = "select last pasted text" })

-- delete/paste without a register
-- Paste without clipboard isn't really needed since nvim v0.8, where P in x
-- mode was introduced. I'm commenting it out to remember the "right way"
-- vim.keymap.set("x", "<leader>p", "P", { desc = "Paste w/o clipboard" })

vim.keymap.set("x", "x", '"_d', { desc = "Delete to blackhole" })

-- More sane exit terminal mode -- resembles Snacks terminal on <C-/ but
-- a single <Esc> now reaches programs after a timeoutlen outside of Snacks
vim.keymap.set("t", "<Esc><Esc>", "<C-\\><C-n>", { desc = "Exit terminal mode" })

-- scroll and center (defer zz until after animate scroll animation)
local function scroll_center(key)
  return function()
    local keys = vim.api.nvim_replace_termcodes(key, true, false, true)
    vim.api.nvim_feedkeys(keys, "nx", false)
    vim.defer_fn(function()
      vim.cmd("normal! zz")
    end, 150)
  end
end

vim.keymap.set("n", "<C-u>", scroll_center("<C-u>"))
vim.keymap.set("n", "<C-d>", scroll_center("<C-d>"))

-- compatibility with vim-surround for mini.surrounding plugin -- for cyrillic as well
vim.keymap.set("n", "ys", "gsa", { remap = true, desc = "Add surrounding" })
vim.keymap.set("x", "S", "gsa", { remap = true, desc = "Add surrounding" })
vim.keymap.set("n", "ds", "gsd", { remap = true, desc = "Delete surrounding" })
vim.keymap.set("n", "cs", "gsr", { remap = true, desc = "Replace surrounding" })

-- Bufferline move buffers around and a shorter "pick buffer"
vim.keymap.set("n", "<A-H>", "<cmd>BufferLineMovePrev<cr>")
vim.keymap.set("n", "<A-L>", "<cmd>BufferLineMoveNext<cr>")
-- bufferline shorter keymaps for buffer selection:
vim.keymap.set("n", "gb", "<cmd>BufferLinePick<cr>", { desc = "Pick Buffer" })
-- and "hydra" buffer pick close
local function hydra_pick_close()
  repeat
    local before = #vim.fn.getbufinfo { buflisted = 1 }
    vim.cmd("BufferLinePickClose")
    local after = #vim.fn.getbufinfo { buflisted = 1 }
  until after <= 1 or before == after
end
vim.keymap.set("n", "gB", hydra_pick_close, { desc = "Pick Close Buffer" })
vim.keymap.set("n", "<Leader>bJ", hydra_pick_close, { desc = "Pick Close Buffer" })

-- Fake group to be filled in with our inline "Editing actions" plugins
require("which-key").add {
  {
    "<leader>j",
    group = "Editing actions",
    mode = { "n", "x" },
    icon = { cat = "extension", name = "txt" },
  },
}

vim.keymap.set("x", "<Leader>jw", ":<C-u>" .. table.concat({
  -- whitespace marker:
  [['<,'>s/·/ /ge]],
  -- leading tabs in ye olde vim (»···):
  [['<,'>s/^ *\zs\%(» *\)\+/\=repeat("\t", count(submatch(0), '»'))/e]],
  -- leading tabs in neovim (--->):
  [['<,'>s/^\%( *-*>\)\+/\=repeat("\t", count(submatch(0), '>'))/e]],
}, " | ") .. "<CR>", {
  desc = "replace ghost whitespaces copied in tmux",
  silent = true,
})

--------------------------------------------------------------------------------
-- Extra <leader>u? stuff

vim.keymap.set("n", "<leader>uW", function()
  vim.o.list = not vim.o.list
end, { desc = "Toggle whitespace display" })

-- Cookbook spell checks toggle
vim.keymap.set("n", "<leader>ue", function()
  if vim.lsp.is_enabled("codebook") then
    vim.lsp.enable("codebook", false)
    for i, v in pairs(vim.diagnostic.get_namespaces()) do
      if vim.startswith(v.name, "nvim.lsp.codebook") then
        -- we need to reset specific namespace to not break any other warning from LSP
        vim.diagnostic.reset(i)
        vim.diagnostic.hide(i)
      end
    end
    vim.notify("Disabled codebook", vim.log.levels.WARN, { title = "Spelling" })
  else
    vim.lsp.enable("codebook", true)
    vim.notify("Enabled codebook", { title = "Spelling" })
  end
end, { desc = "Toggle Codebook Sp[e]lling" })

-- Tear down snacks' doc-image attach state for a buffer (placements + autocmd
-- groups + attach flag) so the next doc.attach() re-renders from scratch.
-- NOTE: inline.new() registers an un-stored nvim_buf_attach(on_lines) with no
-- public detach, and inline:update() ignores config.doc.inline -- so switching
-- inline->float can re-show inline images on the next text edit. Reload the
-- buffer (:e) if it's acting up.
local function snacks_image_detach(buf)
  pcall(vim.api.nvim_del_augroup_by_name, "snacks.image.inline." .. buf)
  pcall(vim.api.nvim_del_augroup_by_name, "snacks.image.doc." .. buf)
  if vim.api.nvim_buf_is_valid(buf) then
    vim.b[buf].snacks_image_attached = false
  end
end

-- Shadows LazyVim's "Inspect Pos", use :Inspect instead
vim.keymap.set("n", "<leader>ui", function()
  local image_mode = require("util.image_mode")
  local doc = Snacks.image.doc
  local cfg = Snacks.image.config.doc
  local inline = not cfg.inline
  for key, value in pairs(image_mode.doc_opts(inline)) do
    cfg[key] = value
  end
  image_mode.save_inline(inline)

  local buf = vim.api.nvim_get_current_buf()
  doc.hover_close()
  Snacks.image.placement.clean(buf)
  snacks_image_detach(buf)
  doc.attach(buf)
  vim.notify("Doc images: " .. (cfg.inline and "inline" or "float"), vim.log.levels.INFO, { title = "Snacks image" })
end, { desc = "Toggle image inline/float render" })

-- Shadows LazyVim's "Inspect Tree", use :InspectTree instead
vim.keymap.set("n", "<leader>uI", function()
  local cfg = Snacks.image.config
  cfg.enabled = not cfg.enabled
  Snacks.image.doc.hover_close()
  if cfg.enabled then
    -- re-attach current buffer; the FileType autocmd registered at setup handles
    -- any others as they're opened.
    local buf = vim.api.nvim_get_current_buf()
    snacks_image_detach(buf)
    Snacks.image.doc.attach(buf)
  else
    -- clear every buffer; doc.attach() now early-returns on enabled == false.
    Snacks.image.placement.clean()
    for _, buf in ipairs(vim.api.nvim_list_bufs()) do
      snacks_image_detach(buf)
    end
  end
  vim.notify("Image rendering: " .. (cfg.enabled and "on" or "off"), vim.log.levels.INFO, { title = "Snacks image" })
end, { desc = "Toggle image rendering" })

--------------------------------------------------------------------------------
-- Drop LazyVim's git-log binds: most are just shadowed by diffview, but gL we remove explicitly
-- vim.keymap.del("n", "<leader>gl") -- Git Log
vim.keymap.del("n", "<leader>gL") -- Git Log (CWD)
-- vim.keymap.del("n", "<leader>gb") -- Git Blame Line
-- vim.keymap.del("n", "<leader>gf") -- Git Current File History
local function copy_git_link(what)
  return function()
    Snacks.gitbrowse {
      what = what,
      open = function(url)
        vim.fn.setreg("+", url)
        vim.notify(url, vim.log.levels.INFO, { title = "Github link" })
      end,
      notify = false,
    }
  end
end
vim.keymap.set({ "n", "x" }, "<leader>gy", copy_git_link("file"), { desc = "Copy Github Line Link" })
-- permalink pins the file's last commit, so the link survives later edits
vim.keymap.set({ "n", "x" }, "<leader>gY", copy_git_link("permalink"), { desc = "Copy Github Permalink" })

-- Scratch buffers with a filetype. The temp file name exists only so LSP
-- attaches: a nameless buffer has an empty `file://` URI servers can't use,
-- and :enew doesn't fire BufNewFile, so lspconfig may not even be loaded.
local function new_scratch(ext)
  return function()
    vim.cmd.edit(vim.fn.tempname() .. "." .. ext)
  end
end
vim.keymap.set("n", "<leader>fm", new_scratch("md"), { desc = "New Markdown Buffer" })
vim.keymap.set("n", "<leader>fj", new_scratch("json"), { desc = "New JSON Buffer" })
vim.keymap.set("n", "<leader>fJ", new_scratch("js"), { desc = "New JavaScript Buffer" })

vim.keymap.set("n", "<A-/>", function()
  require("util.ast_search").prompt()
end, { desc = "ast-grep search in buffer" })
-- tmux csi-u sends alt+? with explicit shift
for _, lhs in ipairs { "<A-?>", "<M-S-?>" } do
  vim.keymap.set("n", lhs, function()
    require("util.ast_search").prompt(true)
  end, { desc = "ast-grep search backward in buffer" })
end

-- <Tab>: org-style fold cycle on the innermost fold at the cursor, like Emacs:
-- folded -> children (nested folds closed) -> subtree (all open) -> folded.
-- Needs csi-u in the terminal/tmux, otherwise <Tab> is <C-i> and this shadows jumplist forward.
-- In markdown tables and on headings mdorg takes it, with the same cycle; <S-Tab> there folds it all.
vim.keymap.set("n", "<Tab>", function()
  local lnum = vim.fn.line(".")
  if vim.fn.foldlevel(lnum) == 0 then
    return
  end
  if vim.fn.foldclosed(lnum) ~= -1 then
    local first, last = vim.fn.foldclosed(lnum), vim.fn.foldclosedend(lnum)
    vim.cmd("normal! zo")
    -- close each child; a ranged :foldclose would close this fold too
    local level, l = vim.fn.foldlevel(first), first + 1
    while l <= last do
      if vim.fn.foldclosed(l) == -1 and vim.fn.foldlevel(l) > level then
        vim.cmd(l .. "foldclose")
      end
      l = math.max(l, vim.fn.foldclosedend(l)) + 1
    end
    return
  end
  -- closing it is the only way to read the open fold's range
  vim.cmd("normal! zc")
  local first, last = vim.fn.foldclosed(lnum), vim.fn.foldclosedend(lnum)
  vim.cmd("normal! zo")
  for l = first + 1, last do
    if vim.fn.foldclosed(l) ~= -1 then
      vim.cmd(string.format("%d,%dfoldopen!", first, last))
      return
    end
  end
  vim.cmd("normal! zc")
end, { desc = "Cycle Fold" })
