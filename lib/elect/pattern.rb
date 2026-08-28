# encoding: utf-8
# frozen_string_literal: true

module Elect
  # 水印模式定义与匹配逻辑。
  #
  # AIGC 水印结构如下（YAML front-matter 风格，用三横线包裹）:
  #
  #   ---
  #   AIGC:
  #     ContentProducer: '001191110102xxxx5U9H0F10002'
  #     ContentPropagator: '001191110102xxxx5U9H0F10002'
  #     Label: '1'
  #     ProduceID: '7e123539-xxxx-4617-9fdb-d10422064fe9'
  #     PropagateID: '7e123539-xxxx-4617-9fdb-d10422064fe9'
  #     ReservedCode1: '718161f2-xxxx-4528-9e76-b071818e46dd'
  #     ReservedCode2: '718161f2-xxxx-4528-9e76-b071818e46dd'
  #   ---
  #
  # 字段值的内容是动态的，因此以结构模式匹配，而非硬编码值。
  #
  module Pattern
    # 水印块匹配的正则。
    #
    # 约束:
    #   - 以 `---` 开头（行首）
    #   - 后面跟着 `AIGC:` 键
    #   - 包含若干缩进的子字段行
    #   - 以 `---` 结尾
    #   - 支持前后空白行
    #
    # 允许的子字段名（不限制值内容）：
    #   ContentProducer / ContentPropagator / Label /
    #   ProduceID / PropagateID / ReservedCode1 / ReservedCode2
    #
    # 对非列表中字段同样宽容——只要 AIGC: dict 下有任意子键即匹配，
    # 这样未来新增字段也可被自动识别。
    #
    REGEX = /
      (?:
        ^---[ \t]*\n
        [ \t]*AIGC:[ \t]*\n
        (?:[ \t]+[A-Za-z_][A-Za-z0-9_]*:[ \t]*[^\n]*\n)+
        [ \t]*---[ \t]*\n?
      )
    /x.freeze

    # 匹配水印块，返回 MatchData 或 nil
    #
    def self.match(text)
      REGEX.match(text)
    end

    # 判断是否包含水印
    #
    def self.watermarked?(text)
      REGEX.match?(text)
    end

    # 统计水印块数量
    #
    def self.count(text)
      text.scan(REGEX).size
    end

    # 提取所有水印块的文本（供调试用）
    #
    def self.extract(text)
      text.scan(REGEX)
    end
  end
end
