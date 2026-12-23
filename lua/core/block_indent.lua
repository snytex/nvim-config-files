-- 'indentexpr' for everything clang-format formats (C, C++, C#, GLSL, Java), and
-- a patch for Rust's at the end.
--
-- With the options below cindent agrees with ~/.clang-format in most places, so
-- `=` and typing don't fight format-on-save. The expression wraps it and answers
-- itself where the two part ways:
--
--   * bodies after a constructor initializer or base class list were indented
--     from the last entry of the list instead of from the declaration
--   * nested calls that open on one line, `foo(bar(`, are one step, not two,
--     but `if (foo(` is two, away from the body below it
--   * items of a braced list line up with each other, not with the last `=`
--   * `template <typename T = int>`, `[Attribute]` and `@Annotation` lines don't
--     indent the declaration below them
--   * `.call()` and `<<` chains keep one column, also after a multi-line lambda
--   * the `:` of a wrapped `a ? b : c` goes below the `?`
--   * a comment below `x = 1; // note` belongs to the code, not to the note

local M = {}

--   g0  public:/private: flush with the class        (AccessModifierOffset: -4)
--   l1  `case 1: {` bodies indent from the label     (IndentCaseBlocks: false)
--   (s  continuation lines get one block indent      (AlignAfterOpenBracket: false)
--   m1  `)` on its own line closes back to the start (BreakBeforeCloseBracketFunction)
--   j1  `});` closing a lambda argument lines up     (LambdaBodyIndentation: Signature)
--   t0  no extra indent for a wrapped return type    (IndentWrappedFunctionNames: false)
--   Ls  `label:` one step left of the code           (IndentGotoLabels: true)
-- Namespace, case and extern "C" bodies are indented by cindent's defaults.
local CINOPTIONS = "g0,l1,(s,m1,j1,t0,Ls"

-- Lines to look back for an open bracket. Plenty for a list of arguments or
-- initializers; bodies longer than this are cindent's alone.
local MAX_LINES = 400

local CLOSERS = { [")"] = true, ["]"] = true, ["}"] = true }

---@class core.block_indent.Line
---@field code string without comment and trailing space, "" for comments and #directives
---@field brackets { char: string, col: integer }[] those outside strings and character literals
---@field comment? "opens"|"closes" what the line leaves behind for the next one
---@field closes_only? boolean has a `*/` whose `/*` is further up

---@param text string
---@return core.block_indent.Line
local function scan(text)
  local brackets, pos, stop = {}, 1, #text
  if text:find("^%s*[*#]") then
    return { code = "", brackets = brackets }
  end
  while true do
    local at = text:find("[\"'/%(%)%[%]{}]", pos)
    if not at then
      break
    end
    local char, following = text:sub(at, at), text:sub(at + 1, at + 1)
    pos = at + 1
    if char == "'" then
      -- A character, not a digit separator or a Rust lifetime
      local literal = not text:sub(at - 1, at - 1):find("%x")
        and (text:match("^'\\.[^']*'", at) or text:match("^'[^\\'][\128-\191]*'", at))
      pos = at + (literal and #literal or 1)
    elseif char == '"' then
      while pos <= #text and text:sub(pos, pos) ~= char do
        pos = pos + (text:sub(pos, pos) == "\\" and 2 or 1)
      end
      pos = pos + 1
    elseif char == "/" and following == "/" then
      stop = at - 1
      break
    elseif char == "/" and following == "*" then
      local _, close = text:find("*/", pos + 1, true)
      if not close then
        stop = at - 1
        break
      end
      pos = close + 1
    elseif char ~= "/" then
      brackets[#brackets + 1] = { char = char, col = at }
    end
  end
  return { code = (text:sub(1, stop):gsub("%s+$", "")), brackets = brackets }
end

-- Lines above the one being indented, fetched in chunks. Reset on every call.
local lines = {}
local CHUNK = 64
local function text_at(lnum)
  if not lines[lnum] then
    local first = math.max(1, lnum - CHUNK + 1)
    for i, text in ipairs(vim.api.nvim_buf_get_lines(0, first - 1, lnum, false)) do
      lines[first + i - 1] = text
    end
  end
  return lines[lnum] or ""
end

-- `=` over a whole file looks at the same lines again and again.
local scanned, count = {}, 0
local function scan_line(lnum)
  local text = text_at(lnum)
  local result = scanned[text]
  if not result then
    if count > 5000 then
      scanned, count = {}, 0
    end
    result = scan(text)
    -- Which of `/*` and `*/` comes last on the line
    local open, close = text:match(".*()/%*"), text:match(".*()%*/")
    result.comment = (open or close) and ((open or 0) > (close or 0) and "opens" or "closes") or nil
    result.closes_only = close ~= nil and not text:sub(1, close):find("/*", 1, true)
    scanned[text], count = result, count + 1
  end
  return result
end

-- The line above, or the one a block comment there starts on.
local function line_above(lnum)
  local l = lnum - 1
  if l > 0 and scan_line(l).closes_only then
    repeat
      l = l - 1
    until l <= 1 or text_at(l):find("/*", 1, true)
  end
  return l
end

local function in_comment(lnum)
  for l = lnum - 1, math.max(1, lnum - MAX_LINES), -1 do
    local comment = scan_line(l).comment
    if comment then
      return comment == "opens"
    end
  end
  return false
end

local function code_above(lnum)
  local l, stop = line_above(lnum), lnum - MAX_LINES
  while l > 0 and l > stop do
    local line = scan_line(l)
    if line.code:find("%S") then
      return l, line.code
    end
    l = line_above(l)
  end
end

-- The bracket still open before column `col` of line `lnum`, or before the
-- line if there is no `col`.
local function open_bracket(lnum, col)
  local depth = 0
  local l, stop = col and lnum or line_above(lnum), lnum - MAX_LINES
  while l > 0 and l > stop do
    local line = scan_line(l)
    for i = #line.brackets, 1, -1 do
      local bracket = line.brackets[i]
      if l == lnum and bracket.col >= col then
        -- behind the starting point
      elseif CLOSERS[bracket.char] then
        depth = depth + 1
      elseif depth > 0 then
        depth = depth - 1
      else
        return l, bracket, line.code
      end
    end
    l = line_above(l)
  end
  return nil, nil, l > 0 and "too far" or nil
end

-- `Foo::Foo(int a) :` or `class Foo final :`
local function opens_list(code)
  if not code:find(":$") or code:find("^%s*case%f[%W]") then
    return false
  end
  return code:find("%)[%w%s]*:$") ~= nil or code:find("%f[%w]class%s") ~= nil or code:find("%f[%w]struct%s") ~= nil
end

-- The line that what comes before the `{` at the end of line `lnum` starts on.
-- That is further up after a wrapped condition, and after initializers, base
-- classes or a C# `where` on lines of their own.
local function block_start(lnum)
  local l, start, depth = lnum, nil, 1 -- 1: leaves out the `{`
  local where = scan_line(lnum).code:find("^%s*where%s") ~= nil
  while true do
    for _, bracket in ipairs(scan_line(l).brackets) do
      depth = depth + (CLOSERS[bracket.char] and 1 or -1)
    end
    start = start or depth <= 0 and l or nil
    local code
    l, code = code_above(l)
    if not l or lnum - l > MAX_LINES then
      return start or lnum
    elseif where then
      if not code:find("^%s*where%s") then
        return l
      end
    elseif depth <= 0 then
      if opens_list(code) then
        return l
      elseif not code:find(",$") then
        return start
      end
    end
  end
end

-- Whether the `{` ending `code` starts a list of values rather than statements.
local function is_value_list(code)
  local before = vim.trim(code:sub(1, -2))
  return before == ""
    or code:find("[%w_>]{$") ~= nil -- `Type name{`, blocks have a space there
    or before:find("[=(,{%[]$") ~= nil
    or before:find("%f[%w]return$") ~= nil
    or before:find("%f[%w]switch$") ~= nil -- C# switch expression
    or before:find("%f[%w]enum%s") ~= nil
    or before:find("%f[%w]new%s*[%w_.<>,%s]*%b()$") ~= nil
    or before:find("%f[%w]new%s+[%w_.<>,%[%]%s]+$") ~= nil
end

-- Whether the bracket at `col` sits in the parentheses of an `if (` or the like.
local function in_condition(lnum, col)
  local l, outer, code = open_bracket(lnum, col)
  local keyword = l == lnum and code:sub(1, outer.col):match("%f[%a](%a+)%s*%($")
  return keyword == "if" or keyword == "while" or keyword == "for" or keyword == "switch"
end

local function is_call(code)
  return code:find("^%s*%??%.") ~= nil or code:find("^%s*%->") ~= nil
end

-- For a line starting with a closing bracket: the line that opened it.
local function opened_at(lnum, code)
  if CLOSERS[code:match("^%s*(.)")] then
    local l, _, open_code = open_bracket(lnum, #code:match("^%s*") + 1)
    return l, open_code
  end
end

-- Column the value of `name = value` starts at.
local function value_column(code)
  local _, column = code:find("^[^=(]*[^=!<>(]=%s+%f[^%s=]")
  return column
end

-- Column a `.call()` on a line of its own goes to.
local function call_indent(above, code, in_arguments, step)
  local start, start_code = opened_at(above, code)
  if is_call(code) then
    return vim.fn.indent(above)
  elseif start and is_call(start_code) then
    return vim.fn.indent(start)
  elseif in_arguments then
    return vim.fn.indent(above) + 2 * step
  end
  return (value_column(code) or vim.fn.indent(above)) + step
end

---@return integer
function M.expr()
  local lnum = vim.v.lnum
  lines = {}
  local text = text_at(lnum)
  local indent = vim.fn.cindent(lnum)
  if text:find("^%s*[*#]") then
    return indent
  elseif in_comment(lnum) then
    return text:find("%S") and -1 or indent -- drawings and commented-out code stay put
  end
  local above, above_code = code_above(lnum)
  if not above then
    return 0
  end

  local step = vim.fn.shiftwidth()
  local above_indent = vim.fn.indent(above)
  local first = text:match("^%s*(.)") or ""
  local open_line, open, open_code = open_bracket(lnum)

  -- Lines that go on with the one above
  if is_call(text) and not above_code:find("[,;{(]$") then
    return call_indent(above, above_code, open and open.char ~= "{", step)
  elseif text:find("^%s*<<") and above_code:find("<<") then
    return above_code:find("<<") - 1
  elseif text:find("^%s*:") and not text:find("^%s*::") and above_code:find("%s%?%s") then
    if not text:find("%s%?%s") then
      return above_code:find("%s%?%s") -- the last one
    end
    return above_indent + (above_code:find("^%s*:") and 0 or step)
  end

  -- Arguments, if they start on their own line. cindent has the others right.
  if open and open.char ~= "{" then
    if open.col ~= #open_code then
      return indent
    end
    local base = vim.fn.indent(open_line) + (in_condition(open_line, open.col) and step or 0)
    if first == ")" or first == "]" then
      return base
    elseif above == open_line or above_code:find(",$") then
      return base + step
    elseif above_code:find('"$') then
      return above_indent -- adjacent string literals
    end
    return base + 2 * step -- the argument goes on
  end

  if above_code:find("^%s*template%s*<.*>$") then
    return above_indent + (text:find("^%s*requires%f[%W]") and step or 0)
  elseif above_code:find("^%s*requires%f[%W].*[^{;]$") then
    local template, code = code_above(above)
    return template and code:find("^%s*template%s*<.*>$") and vim.fn.indent(template) or indent
  elseif above_code:find("^%s*%[[%a].*%]$") or above_code:find("^%s*@[%w_.]+$") then
    return above_indent
  elseif above_code:find("^%s*%)%]$") then
    return above_indent -- an attribute over several lines
  elseif text:find("^%s*where%f[%W]") and not above_code:find("[;{}]$") then
    return above_indent + (above_code:find("^%s*where%s") and 0 or step)
  elseif first == "{" and above_code:find("=$") then
    return above_indent + step
  elseif text:find("^%s*//") and above == lnum - 1 and text_at(above):find("%S.-//") then
    return above_indent + (above_code:find("[{(%[]$") and step or 0)
  end

  -- Directly inside a block, or at file scope: a list item, a statement after a
  -- finished one, `}` or `public:`. The rest is for cindent: statements that go
  -- on, bodies without braces, everything in a switch.
  if open and open.col ~= #open_code or open_code == "too far" then
    return indent
  end
  local base = open and vim.fn.indent(block_start(open_line)) or -step
  local access = text:match("^%s*(%a+)%s*:%s*$")
  if open and (first == "}" or access == "public" or access == "protected" or access == "private") then
    return base
  elseif above == open_line then
    return base + step
  elseif open and above_code:find(",$") and is_value_list(open_code) then
    return base + step
  elseif above_code:find("[;}]$") and not text:find("^%s*[%w_]+%s*:%s*$") then
    if not (open and open_code:find("%f[%w]switch%s*%(.*{$")) then
      return base + step
    end
  end
  return indent
end

--- Rust has its own script, on top of cindent as well. It only gets lost around
--- `.call()` lines.
---@return integer
function M.rust()
  local lnum = vim.v.lnum
  lines = {}
  local above, above_code = code_above(lnum)
  if above and is_call(text_at(lnum)) and not above_code:find("[,;{(]$") then
    local goes_on = is_call(above_code) or CLOSERS[above_code:match("^%s*(.)")]
    return vim.fn.indent(above) + (goes_on and 0 or vim.fn.shiftwidth())
  elseif above and is_call(above_code) and above_code:find(",$") then
    -- Next match arm or argument: where the chain began
    local l, code = above, above_code
    while l and (is_call(code) or CLOSERS[code:match("^%s*(.)")]) do
      local start, start_code = opened_at(l, code)
      if start then
        l, code = start, start_code
      else
        l, code = code_above(l)
      end
    end
    return l and vim.fn.indent(l) or -1
  end
  return vim.fn.GetRustIndent(lnum)
end

---@param buf integer
function M.attach(buf)
  local bo = vim.bo[buf]
  bo.cinoptions = CINOPTIONS
  bo.indentexpr = "v:lua.require'core.block_indent'.expr()"
  bo.indentkeys = bo.cinkeys .. ",0.,0=?.,0=->,0=<<,0=:,0=where,0=requires"
end

return M
