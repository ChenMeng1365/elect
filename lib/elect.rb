# encoding: utf-8
# frozen_string_literal: true

require_relative "elect/version"
require_relative "elect/pattern"
require_relative "elect/cleaner"
require_relative "elect/processor"
require_relative "elect/cli"

# elect — AIGC 水印干掉器
#
# 从代码/文档文件中移除智能体工具注入的 AIGC 水印块、
# 以 `> AI生成` 开头的 AI 提示标记行，
# 以及独占一整行的裸 `AI生成` 水印行（txt 常见形态）。
#
# 快速使用:
#
#   require 'elect'
#
#   # Ruby 代码中直接调用
#   cleaned, n = Elect::Cleaner.clean(text)
#   puts "移除 #{n} 处水印" if n > 0
#
# 命令行:
#
#   elect ./src        # 清理目录
#   elect -d ./docs    # 仅检测
#   elect -v main.py   # 单文件
#
module Elect
end
