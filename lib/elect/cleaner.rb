# encoding: utf-8
# frozen_string_literal: true

require_relative "pattern"

module Elect
  # 清理器：接收文本，移除 AIGC 水印块、`> AI生成` 提示行
  # 以及独占一行的裸 `AI生成` 行（txt 等纯文本水印形态）。
  #
  module Cleaner
    # 从文本中移除所有水印块与 AI 生成提示行。
    #
    # 策略:
    #   1. 用 Pattern::REGEX 全局替换为空串（水印块）
    #   2. 用 Pattern::AI_GEN_LINE 全局替换为空串（> AI生成 行）
    #   3. 用 Pattern::AI_GEN_PLAIN_LINE 全局替换为空串（裸 AI生成 行，
    #      效果等价于把 "\nAI生成\n" 替换为 "\n"）
    #   4. 清理因移除产生的连续空行（>2 连续空行压缩为 2）
    #   5. 清理文件首尾多余空白
    #
    # 返回 [清理后文本, 移除数量]
    #
    def self.clean(text)
      n = detect(text)
      return [text, 0] if n.zero?

      # 探测原始换行符类型，压缩空行与补尾换行时保持一致，
      # 避免 CRLF 文件被混入 LF（反之亦然）。
      nl = text.include?("\r\n") ? "\r\n" : "\n"

      cleaned = text.gsub(Pattern::REGEX, "")
      cleaned = cleaned.gsub(Pattern::AI_GEN_LINE, "")
      cleaned = cleaned.gsub(Pattern::AI_GEN_PLAIN_LINE, "")

      # 压缩连续空行（保留最多 2 换行 = 1 空行），兼容 CRLF
      cleaned.gsub!(/(?:\r\n|\n){3,}/, nl + nl)

      # 移除首尾多余空白
      cleaned.strip!

      # 确保文件结尾有且仅有一个换行
      cleaned << nl unless cleaned.empty?

      [cleaned, n]
    end

    # 仅检测不修改，返回水印块 + AI 生成行（引用式/裸行）总数
    #
    def self.detect(text)
      Pattern.count(text) + Pattern.ai_gen_count(text) + Pattern.ai_gen_plain_count(text)
    end

    # 判断文本是否含水印或 AI 生成提示行
    #
    def self.watermarked?(text)
      Pattern.watermarked?(text) ||
        Pattern.ai_gen_count(text).positive? ||
        Pattern.ai_gen_plain_count(text).positive?
    end
  end
end
