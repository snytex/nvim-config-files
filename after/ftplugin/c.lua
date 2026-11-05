-- Make cindent (used for C/C++ instead of treesitter indent) agree with
-- ~/.clang-format, so `=` and typing don't fight format-on-save:
--   g0  public:/private: flush with the class        (AccessModifierOffset: -4)
--   l1  `case 1: {` bodies indent from the label     (IndentCaseBlocks: false)
--   (s  continuation lines get one block indent      (AlignAfterOpenBracket: false)
--   m1  `)` on its own line closes back to the start (BreakBeforeCloseBracketFunction)
--   j1  `});` closing a lambda argument lines up     (LambdaBodyIndentation: Signature)
--   t0  no extra indent for a wrapped return type    (IndentWrappedFunctionNames: false)
-- Namespace, case and extern "C" bodies are indented by cindent's defaults.
vim.opt_local.cinoptions = "g0,l1,(s,m1,j1,t0"

-- Comment lines stop at 80 columns while typing, like rustfmt's comment_width.
-- clang-format can't enforce this itself, ColumnLimit is its only wrap limit.
vim.opt_local.textwidth = 80
