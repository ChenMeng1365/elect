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
    # 换行兼容：用 \r?\n 同时匹配 LF 和 CRLF。
    #
    REGEX = /
      (?:
        ^---[ \t]*\r?\n
        [ \t]*AIGC:[ \t]*\r?\n
        (?:[ \t]+[A-Za-z_][A-Za-z0-9_]*:[ \t]*[^\r\n]*\r?\n)+
        [ \t]*---[ \t]*\r?\n?
      )
    /x.freeze

    # `AI生成` 词形。
    #
    # 允许 `AI` 与 `生成` 之间出现空白：半角空格/制表符、不换行空格
    # U+00A0、全角空格 U+3000。不同工具写出的 `AI 生成`、`AI　生成`
    # 与 `AI生成` 视为同一水印词。
    #
    AI_GEN_WORD = /AI[ \t\u00A0\u3000]*生成/.freeze

    # Markdown 强调包裹（可选）：`**AI生成**`、`__AI生成__`、
    # `*AI生成*`、`_AI生成_`。只允许紧贴词形，不允许中间带空格，
    # 避免把 `* AI生成` 这类普通列表项误判为水印。
    #
    EMPHASIS = /(?:\*{1,2}|_{1,2})?/.freeze

    # 行内空白：半角空格/制表符 + 不换行空格 + 全角空格。
    #
    BLANK = /[ \t\u00A0\u3000]/.freeze

    # 以 `> AI生成` 开头的行（Markdown 块引用格式的 AI 生成提示标记）。
    #
    # 形如:
    #   > AI生成
    #   > AI生成：本节内容由 AI 生成
    #   >AI生成            （引用符后无空格）
    #   ＞AI生成           （全角引用符）
    #   > **AI生成**       （Markdown 加粗/斜体包裹）
    #   > AI 生成          （词内带空格）
    #
    # 匹配整行并连同换行符一起删除，兼容 LF / CRLF。
    # 行尾换行可选：`> AI生成` 为最后一行且不带结尾换行时同样命中，
    # 只要顶头（行首，允许空白缩进）出现即捕捉。
    #
    # 约束：只认单个引用符，`>> AI生成` 这类嵌套引用不命中。
    #
    AI_GEN_LINE = /^[ \t]*[>＞]#{BLANK}*#{EMPHASIS}#{AI_GEN_WORD}[^\r\n]*\r?\n?/.freeze

    # 独占一整行的裸 `AI生成` 文本（txt 等纯文本文件的常见水印形态）。
    #
    # 形如（前后都是换行符，即字符串 "\nAI生成\n"）:
    #   AI生成
    #   **AI生成**         （Markdown 加粗/斜体包裹）
    #   AI 生成            （词内带空格）
    #
    # 匹配整行并连同结尾换行符一起删除——上一行的换行保留、本行及其
    # 换行删除，上下两行直接相连，效果等价于把 "\nAI生成\n" 替换为
    # "\n"，避免干扰项目配套文件的内容结构。
    #
    # 约束（防止误伤正文）:
    #   - 整行内容必须恰好是 `AI生成`（允许行首/行尾空白与强调包裹）
    #   - `AI生成技术`、`本段讲AI生成` 等行内文字不命中
    #     —— `AI生成` 之后若不是换行或文件末尾，整体匹配失败
    #   - `> AI生成` 行由 AI_GEN_LINE 负责，二者互不重叠
    #   - 兼容 LF / CRLF；行处文件末尾无结尾换行时同样命中
    #
    AI_GEN_PLAIN_LINE = /^[ \t]*#{EMPHASIS}#{AI_GEN_WORD}#{EMPHASIS}#{BLANK}*(?:\r?\n|\z)/.freeze

    # 匹配水印块，返回 MatchData 或 nil
    #
    def self.match(text)
      s = sanitize(text)
      REGEX.match(s)
    end

    # 判断是否包含水印
    #
    def self.watermarked?(text)
      s = sanitize(text)
      REGEX.match?(s)
    end

    # 统计水印块数量
    #
    def self.count(text)
      s = sanitize(text)
      s.scan(REGEX).size
    end

    # 统计以 `> AI生成` 开头的行数
    #
    def self.ai_gen_count(text)
      s = sanitize(text)
      s.scan(AI_GEN_LINE).size
    end

    # 统计独占一整行的裸 `AI生成` 行数
    #
    def self.ai_gen_plain_count(text)
      s = sanitize(text)
      s.scan(AI_GEN_PLAIN_LINE).size
    end

    # 提取所有水印块的文本（供调试用）
    #
    def self.extract(text)
      s = sanitize(text)
      s.scan(REGEX)
    end

    # 对非 UTF-8 合法字节做替换，避免 scan/match 抛 ArgumentError。
    # 如果传入的 String 编码不是 utf-8，先强制转码再清洗非法字节。
    #
    def self.sanitize(text)
      return text if text.encoding == Encoding::UTF_8 && text.valid_encoding?
      if text.encoding != Encoding::UTF_8
        begin
          text = text.encode(Encoding::UTF_8, invalid: :replace, undef: :replace)
          return text if text.valid_encoding?
        rescue Encoding::UndefinedConversionError, Encoding::ConverterNotFoundError
          # 走 fallback
        end
      end
      # encoding 是 utf-8 但有非法字节，或转码失败：直接 force + clean
      text.dup.force_encoding(Encoding::UTF_8).encode(Encoding::UTF_8, invalid: :replace, undef: :replace, replace: "?")
    end

    private_class_method :sanitize
  end
end
