-- Run after bootstrap and Mason's first install, using the deployed configuration.
local function verify()
  assert(vim.fn.py3eval '6 * 7' == 42, 'Python provider failed')
  assert(vim.fn.has 'node' == 1, 'Node provider missing')
  local node = vim.system({ 'node', vim.g.node_host_prog, '--version' }, { text = true }):wait(10000)
  assert(node.code == 0, 'Node provider failed')
  assert(vim.system({ 'npm', '--version' }):wait(10000).code == 0, 'npm launch failed')
  assert(vim.system({ 'lazygit', '--version' }):wait(10000).code == 0, 'LazyGit launch failed')
  for _, lang in ipairs { 'bash', 'c', 'diff', 'html', 'lua', 'luadoc', 'markdown', 'markdown_inline', 'query', 'vim', 'vimdoc', 'yaml' } do
    assert(vim.treesitter.language.add(lang), lang)
  end
  assert(vim.treesitter.query.get('diff', 'highlights'), 'Missing diff highlights')
  assert(require 'blink.cmp')
  assert(require 'telescope')
  vim.api.nvim_buf_set_name(0, vim.fn.tempname() .. '.lua')
  vim.api.nvim_buf_set_lines(0, 0, -1, false, { 'local answer={1,2}' })
  vim.bo.filetype = 'lua'
  assert(vim.wait(20000, function()
    local ready = {}
    for _, client in ipairs(vim.lsp.get_clients { bufnr = 0 }) do
      if client.initialized then ready[client.name] = true end
    end
    return ready.lua_ls and ready.stylua
  end, 100), 'LuaLS or StyLua did not initialize')
  require('conform').format { async = false, timeout_ms = 5000 }
  assert(vim.api.nvim_get_current_line():find('answer = ', 1, true), 'StyLua failed')
  print('Neovim smoke test passed')
end

local ok, err = pcall(verify)
if not ok then
  vim.api.nvim_err_writeln(tostring(err))
  vim.cmd 'cquit 1'
end
vim.cmd 'qa!'
