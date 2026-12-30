# frozen_string_literal: true

require "elect"
require "tmpdir"
require "fileutils"

# 测试用水印文本（与真实水印结构一致）
def make_watermark(producer = "001191110102xxxx5U9H0F10002", id1 = "7e123539-xxxx-4617-9fdb-d10422064fe9", id2 = "718161f2-xxxx-4528-9e76-b071818e46dd")
  w = []
  w << "---"
  w << "AIGC:"
  w << "  ContentProducer: '#{producer}'"
  w << "  ContentPropagator: '#{producer}'"
  w << "  Label: '1'"
  w << "  ProduceID: '#{id1}'"
  w << "  PropagateID: '#{id1}'"
  w << "  ReservedCode1: '#{id2}'"
  w << "  ReservedCode2: '#{id2}'"
  w << "---"
  w.join("\n") + "\n"
end

RSpec.describe Elect::Pattern do
  let(:watermark) { make_watermark }
  let(:clean_text) { "this is clean text.\nHello World.\n" }

  describe ".watermarked?" do
    it "detects watermarked text" do
      expect(described_class.watermarked?(watermark + clean_text)).to be true
    end

    it "detects clean text" do
      expect(described_class.watermarked?(clean_text)).to be false
    end
  end

  describe ".count" do
    it "counts single watermark" do
      expect(described_class.count(watermark + clean_text)).to eq(1)
    end

    it "counts multiple watermarks" do
      text = clean_text + watermark + clean_text + watermark + clean_text
      expect(described_class.count(text)).to eq(2)
    end

    it "returns 0 for clean text" do
      expect(described_class.count(clean_text)).to eq(0)
    end
  end

  describe ".match" do
    it "returns MatchData" do
      m = described_class.match(watermark + clean_text)
      expect(m).to be_a(MatchData)
      expect(m[0]).to include("AIGC:")
    end
  end

  describe ".extract" do
    it "extracts all watermark blocks" do
      text = watermark + clean_text + watermark
      blocks = described_class.extract(text)
      expect(blocks.size).to eq(2)
    end
  end

  describe ".ai_gen_count" do
    it "counts lines starting with > AI生成" do
      text = "> AI生成\n正文\n> AI生成：本段由 AI 生成\n"
      expect(described_class.ai_gen_count(text)).to eq(2)
    end

    it "returns 0 when no such line" do
      expect(described_class.ai_gen_count("> 普通引用\n")).to eq(0)
      expect(described_class.ai_gen_count(">> AI生成嵌套引用\n")).to eq(0)
      expect(described_class.ai_gen_count("> AIGC：普通文本\n")).to eq(0)
    end

    it "matches indented lines" do
      expect(described_class.ai_gen_count("  > AI生成：x\n")).to eq(1)
    end

    it "counts the last line without trailing newline" do
      expect(described_class.ai_gen_count("> AI生成")).to eq(1)
      expect(described_class.ai_gen_count("正文\n> AI生成")).to eq(1)
      expect(described_class.ai_gen_count("正文\n> AI生成：本段由 AI 生成")).to eq(1)
    end

    it "does not match > AI生成 in mid-line without line start" do
      expect(described_class.ai_gen_count("正文 > AI生成\n")).to eq(0)
    end

    it "matches markdown emphasis wrapped marks" do
      expect(described_class.ai_gen_count("正文\n> **AI生成**\n")).to eq(1)
      expect(described_class.ai_gen_count("正文\n> __AI生成__\n")).to eq(1)
      expect(described_class.ai_gen_count("正文\n> *AI生成*\n")).to eq(1)
      expect(described_class.ai_gen_count("正文\n> _AI生成_\n")).to eq(1)
    end

    it "matches a full-width quote mark" do
      expect(described_class.ai_gen_count("正文\n＞AI生成\n")).to eq(1)
      expect(described_class.ai_gen_count("正文\n＞ AI生成\n")).to eq(1)
    end

    it "matches blanks inside the AI生成 word" do
      expect(described_class.ai_gen_count("正文\n> AI 生成\n")).to eq(1)
      expect(described_class.ai_gen_count("正文\n> AI\u3000生成\n")).to eq(1)
      expect(described_class.ai_gen_count("正文\n> AI\u00A0生成\n")).to eq(1)
    end

    it "matches widened variants at EOF without trailing newline" do
      expect(described_class.ai_gen_count("正文\n> **AI生成**")).to eq(1)
      expect(described_class.ai_gen_count("正文\n＞ AI 生成")).to eq(1)
    end

    it "still ignores nested quotes and mid-line marks after widening" do
      expect(described_class.ai_gen_count(">> **AI生成**\n")).to eq(0)
      expect(described_class.ai_gen_count("正文 ＞AI生成\n")).to eq(0)
      expect(described_class.ai_gen_count("> 本文讨论 AI生成 技术\n")).to eq(0)
    end
  end

  describe ".ai_gen_plain_count" do
    it "counts a standalone AI生成 line surrounded by newlines" do
      expect(described_class.ai_gen_plain_count("正文\nAI生成\n正文\n")).to eq(1)
    end

    it "matches at file start without leading newline" do
      expect(described_class.ai_gen_plain_count("AI生成\n正文\n")).to eq(1)
    end

    it "matches at file end without trailing newline" do
      expect(described_class.ai_gen_plain_count("正文\nAI生成")).to eq(1)
    end

    it "matches when the whole file is just AI生成" do
      expect(described_class.ai_gen_plain_count("AI生成")).to eq(1)
    end

    it "counts consecutive standalone lines" do
      expect(described_class.ai_gen_plain_count("a\nAI生成\nAI生成\nb\n")).to eq(2)
    end

    it "matches CRLF line endings" do
      expect(described_class.ai_gen_plain_count("正文\r\nAI生成\r\n正文\r\n")).to eq(1)
    end

    it "allows leading/trailing whitespace on the line" do
      expect(described_class.ai_gen_plain_count("正文\n  AI生成  \n正文\n")).to eq(1)
    end

    it "does not match in-line occurrences in normal prose" do
      expect(described_class.ai_gen_plain_count("AI生成技术正在改变世界\n")).to eq(0)
      expect(described_class.ai_gen_plain_count("本段讲AI生成\n")).to eq(0)
      expect(described_class.ai_gen_plain_count("正文 AI生成\n")).to eq(0)
    end

    it "does not match lines carrying suffix text" do
      expect(described_class.ai_gen_plain_count("AI生成：本段内容由 AI 生成\n")).to eq(0)
    end

    it "does not double count > AI生成 lines (owned by ai_gen_count)" do
      expect(described_class.ai_gen_plain_count("> AI生成\n")).to eq(0)
      expect(described_class.ai_gen_plain_count("> AI生成：x\n")).to eq(0)
      expect(described_class.ai_gen_plain_count("＞AI生成\n")).to eq(0)
    end

    it "counts emphasis wrapped standalone lines" do
      expect(described_class.ai_gen_plain_count("正文\n**AI生成**\n正文\n")).to eq(1)
      expect(described_class.ai_gen_plain_count("正文\n__AI生成__\n正文\n")).to eq(1)
      expect(described_class.ai_gen_plain_count("正文\n*AI生成*\n正文\n")).to eq(1)
    end

    it "counts standalone lines with blanks inside the word" do
      expect(described_class.ai_gen_plain_count("正文\nAI 生成\n正文\n")).to eq(1)
      expect(described_class.ai_gen_plain_count("正文\nAI\u3000生成\n正文\n")).to eq(1)
    end

    it "counts an emphasis wrapped line at EOF without newline" do
      expect(described_class.ai_gen_plain_count("正文\n**AI生成**")).to eq(1)
    end

    it "does not match widened forms carrying suffix text or list bullets" do
      expect(described_class.ai_gen_plain_count("**AI生成**技术正在改变世界\n")).to eq(0)
      expect(described_class.ai_gen_plain_count("* AI生成\n")).to eq(0)
    end
  end

  describe ".sanitize" do
    it "handles invalid UTF-8 bytes without raising" do
      bad = "hello\xFF\xFEworld".dup.force_encoding(Encoding::UTF_8)
      expect { described_class.send(:sanitize, bad) }.not_to raise_error
    end

    it "handles non-UTF-8 encoding" do
      gbk_str = "\xA3\xC4".dup.force_encoding(Encoding::GBK)
      expect { described_class.send(:sanitize, gbk_str) }.not_to raise_error
    end

    it "returns valid UTF-8" do
      bad = "hello\xFF\xFEworld".dup.force_encoding(Encoding::UTF_8)
      result = described_class.send(:sanitize, bad)
      expect(result.encoding).to eq(Encoding::UTF_8)
      expect(result.valid_encoding?).to be true
    end

    it "passes through valid UTF-8 unchanged" do
      good = "hello world\n"
      expect(described_class.send(:sanitize, good)).to eq(good)
    end
  end
end

RSpec.describe Elect::Cleaner do
  let(:watermark) { make_watermark("AAA111", "id-001", "rc1-001") }
  let(:watermark2) { make_watermark("CCC333", "id-003", "rc1-002") }
  let(:before_text) { "# Title\n\nBody. Body.\n" }
  let(:after_text) { "## Another\n\nMore body.\n" }

  describe ".clean" do
    it "removes watermark and preserves body" do
      text = before_text + watermark + after_text
      cleaned, n = described_class.clean(text)
      expect(n).to eq(1)
      expect(cleaned).to include("Body.")
      expect(cleaned).to include("More body.")
      expect(cleaned).not_to include("AIGC")
    end

    it "handles multiple watermarks" do
      text = before_text + watermark + after_text + watermark2
      cleaned, n = described_class.clean(text)
      expect(n).to eq(2)
      expect(cleaned).not_to include("AIGC")
    end

    it "returns original when no watermark" do
      cleaned, n = described_class.clean(before_text)
      expect(n).to eq(0)
      expect(cleaned.strip).to eq(before_text.strip)
    end

    it "removes watermark at file start" do
      text = watermark + after_text
      cleaned, n = described_class.clean(text)
      expect(n).to eq(1)
      expect(cleaned).to start_with("## Another")
    end

    it "removes watermark at file end" do
      text = before_text + watermark
      cleaned, n = described_class.clean(text)
      expect(n).to eq(1)
      expect(cleaned).to include("# Title")
      expect(cleaned).not_to include("AIGC")
    end

    it "compresses excess blank lines after removal" do
      text = "Body1\n\n" + watermark + "\n\nBody2\n"
      cleaned, _ = described_class.clean(text)
      expect(cleaned).not_to match(/\n{3,}/)
      expect(cleaned).to include("Body1")
      expect(cleaned).to include("Body2")
    end

    it "handles special characters in field values" do
      w = []
      w << "---"
      w << "AIGC:"
      w << "  ContentProducer: 'a/b@c#d'"
      w << "  ContentPropagator: 'x y z'"
      w << "  Label: '1'"
      w << "  ProduceID: 'id-special'"
      w << "  PropagateID: 'id-special2'"
      w << "  ReservedCode1: 'rc1'"
      w << "  ReservedCode2: 'rc2'"
      w << "---"
      wm = w.join("\n") + "\n"
      text = "before\n" + wm + "after\n"
      cleaned, n = described_class.clean(text)
      expect(n).to eq(1)
      expect(cleaned).not_to include("AIGC")
      expect(cleaned).to include("before")
      expect(cleaned).to include("after")
    end

    it "removes lines starting with > AI生成" do
      text = "正文\n\n> AI生成：本段内容由 AI 生成\n\n继续正文\n"
      cleaned, n = described_class.clean(text)
      expect(n).to eq(1)
      expect(cleaned).not_to include("AI生成")
      expect(cleaned).to include("正文")
      expect(cleaned).to include("继续正文")
    end

    it "removes multiple > AI生成 lines" do
      text = "> AI生成\nhead\n> AI生成：第二段\ntail\n"
      cleaned, n = described_class.clean(text)
      expect(n).to eq(2)
      expect(cleaned).not_to include("AI生成")
      expect(cleaned).to include("head")
      expect(cleaned).to include("tail")
    end

    it "removes watermark blocks and > AI生成 lines together" do
      text = before_text + watermark + "> AI生成\n" + after_text
      cleaned, n = described_class.clean(text)
      expect(n).to eq(2)
      expect(cleaned).not_to include("AIGC")
      expect(cleaned).not_to include("AI生成")
      expect(cleaned).to include("Body.")
      expect(cleaned).to include("More body.")
    end

    it "removes a trailing > AI生成 line without newline" do
      text = "# 标题\n\n正文段落。\n\n> AI生成"
      cleaned, n = described_class.clean(text)
      expect(n).to eq(1)
      expect(cleaned).not_to include("AI生成")
      expect(cleaned).to include("正文段落。")
      expect(cleaned).to end_with("\n")
    end

    it "removes a mid-text > AI生成 line followed by no newline at EOF" do
      text = "head\n> AI生成：尾段
tail\n> AI生成"
      cleaned, n = described_class.clean(text)
      expect(n).to eq(2)
      expect(cleaned).not_to include("AI生成")
      expect(cleaned).to include("head")
      expect(cleaned).to include("tail")
    end

    it "keeps normal blockquote lines untouched" do
      text = "> 普通引用内容\n\n> AI生成\n"
      cleaned, n = described_class.clean(text)
      expect(n).to eq(1)
      expect(cleaned).to include("> 普通引用内容")
      expect(cleaned).not_to include("AI生成")
    end

    it "replaces a standalone AI生成 line with a single newline" do
      text = "line1\nAI生成\nline2\n"
      cleaned, n = described_class.clean(text)
      expect(n).to eq(1)
      # 核心断言："\nAI生成\n" → "\n"，上下两行直接相连，不多出空行
      expect(cleaned).to eq("line1\nline2\n")
    end

    it "removes a standalone AI生成 line at file start" do
      text = "AI生成\n正文\n"
      cleaned, n = described_class.clean(text)
      expect(n).to eq(1)
      expect(cleaned).to eq("正文\n")
    end

    it "removes a standalone AI生成 line at file end without trailing newline" do
      text = "# 标题\n\n正文段落。\nAI生成"
      cleaned, n = described_class.clean(text)
      expect(n).to eq(1)
      expect(cleaned).to eq("# 标题\n\n正文段落。\n")
    end

    it "removes consecutive standalone AI生成 lines" do
      text = "head\nAI生成\nAI生成\ntail\n"
      cleaned, n = described_class.clean(text)
      expect(n).to eq(2)
      expect(cleaned).to eq("head\ntail\n")
    end

    it "replaces a standalone AI生成 line in CRLF files keeping CRLF" do
      text = "line1\r\nAI生成\r\nline2\r\n"
      cleaned, n = described_class.clean(text)
      expect(n).to eq(1)
      expect(cleaned).to eq("line1\r\nline2\r\n")
      expect(cleaned).not_to include("\r\r\n")
    end

    it "blank-line-adjacent standalone lines do not leave extra blank lines" do
      text = "Body1\n\nAI生成\n\nBody2\n"
      cleaned, _ = described_class.clean(text)
      expect(cleaned).to eq("Body1\n\nBody2\n")
    end

    it "removes watermark blocks and both AI生成 line styles together" do
      text = before_text + watermark + "AI生成\n" + "> AI生成\n" + after_text
      cleaned, n = described_class.clean(text)
      expect(n).to eq(3)
      expect(cleaned).not_to include("AIGC")
      expect(cleaned).not_to include("AI生成")
      expect(cleaned).to include("Body.")
      expect(cleaned).to include("More body.")
    end

    it "keeps in-line AI生成 words in normal prose untouched" do
      text = "AI生成技术正在改变世界。\n本段讨论 AI生成 的应用。\n"
      cleaned, n = described_class.clean(text)
      expect(n).to eq(0)
      expect(cleaned).to eq(text)
    end

    it "removes emphasis wrapped and full-width quote marks" do
      text = "正文\n\n> **AI生成**\n\n＞AI生成\n\n继续正文\n"
      cleaned, n = described_class.clean(text)
      expect(n).to eq(2)
      expect(cleaned).not_to include("AI生成")
      expect(cleaned).to include("继续正文")
    end

    it "removes marks with blanks inside the word" do
      text = "正文\n> AI 生成\ntail\n"
      cleaned, n = described_class.clean(text)
      expect(n).to eq(1)
      expect(cleaned).to eq("正文\ntail\n")
    end

    it "removes an emphasis wrapped standalone line byte-exactly" do
      text = "line1\n**AI生成**\nline2\n"
      cleaned, n = described_class.clean(text)
      expect(n).to eq(1)
      expect(cleaned).to eq("line1\nline2\n")
    end

    it "removes a widened variant at EOF without trailing newline" do
      text = "# 标题\n\n正文段落。\n\n> **AI生成**"
      cleaned, n = described_class.clean(text)
      expect(n).to eq(1)
      expect(cleaned).to eq("# 标题\n\n正文段落。\n")
    end

    it "keeps prose that merely mentions the widened forms" do
      text = "本段讨论 AI 生成 技术。\n> 引文：AI生成的边界\n"
      cleaned, n = described_class.clean(text)
      expect(n).to eq(0)
      expect(cleaned).to eq(text)
    end

    # 回归测试：CRLF 文件清理后不应产生 \r\r\n，换行符类型应保持一致
    it "preserves CRLF line endings without doubling \r" do
      crlf_watermark = make_watermark.gsub("\n", "\r\n")
      text = crlf_watermark + "第一行正文。\r\n第二行正文。\r\n"
      cleaned, n = described_class.clean(text)
      expect(n).to eq(1)
      expect(cleaned).not_to include("AIGC")
      expect(cleaned).to include("第一行正文。")
      expect(cleaned).to include("第二行正文。")
      # 核心断言：不能出现 \r\r\n 这种病态换行
      expect(cleaned).not_to include("\r\r\n")
      # 中间换行符保持 CRLF
      expect(cleaned).to include("第一行正文。\r\n第二行正文。")
      # 结尾换行符也是 CRLF
      expect(cleaned).to end_with("\r\n")
    end

    it "compresses CRLF blank lines without introducing LF" do
      crlf_watermark = make_watermark.gsub("\n", "\r\n")
      # 水印块前后各有空行，删除后产生 3 连续 CRLF，应压缩为 2 个 CRLF（而非 LF）
      text = "Body1\r\n\r\n" + crlf_watermark + "\r\n\r\nBody2\r\n"
      cleaned, _ = described_class.clean(text)
      expect(cleaned).not_to match(/(?:\r\n|\n){3,}/)
      expect(cleaned).not_to include("\r\r\n")
      # 压缩后的空行应使用 CRLF 而非 LF
      expect(cleaned).to include("Body1\r\n\r\nBody2")
      expect(cleaned).to end_with("\r\n")
    end

    it "keeps LF line endings for LF files" do
      text = make_watermark + "第一行。\n第二行。\n"
      cleaned, n = described_class.clean(text)
      expect(n).to eq(1)
      expect(cleaned).not_to include("\r")
      expect(cleaned).to end_with("\n")
    end
  end

  describe ".detect" do
    it "returns watermark count" do
      expect(described_class.detect(watermark)).to eq(1)
    end

    it "returns combined count for watermark and AI lines" do
      expect(described_class.detect(watermark + "> AI生成\n")).to eq(2)
    end

    it "counts trailing AI line without newline" do
      expect(described_class.detect(watermark + "> AI生成")).to eq(2)
    end

    it "returns combined count for watermark and both AI line styles" do
      expect(described_class.detect(watermark + "> AI生成\n" + "AI生成\n")).to eq(3)
    end

    it "counts standalone AI生成 line alone" do
      expect(described_class.detect("正文\nAI生成\n" + "AI生成")).to eq(2)
    end
  end

  describe ".watermarked?" do
    it "returns true for watermarked text" do
      expect(described_class.watermarked?(watermark)).to be true
    end

    it "returns true for > AI生成 line" do
      expect(described_class.watermarked?("> AI生成\n")).to be true
    end

    it "returns true for > AI生成 without trailing newline" do
      expect(described_class.watermarked?("正文\n> AI生成")).to be true
    end

    it "returns true for standalone AI生成 line" do
      expect(described_class.watermarked?("正文\nAI生成\n正文")).to be true
    end

    it "returns true for standalone AI生成 without trailing newline" do
      expect(described_class.watermarked?("正文\nAI生成")).to be true
    end

    it "returns false for clean text" do
      expect(described_class.watermarked?("hello\n")).to be false
    end
  end
end

RSpec.describe Elect::Processor do
  describe ".process_file (dry_run)" do
    let(:tmpdir) { Dir.mktmpdir("elect-spec") }

    after do
      FileUtils.remove_entry(tmpdir) if Dir.exist?(tmpdir)
    end

    it "detects watermarked file" do
      path = File.join(tmpdir, "test.md")
      File.write(path, "body\n" + make_watermark + "more body\n")
      r = described_class.process_file(path, dry_run: true)
      expect(r.removed).to eq(1)
      expect(r.status).to eq(:found)
    end

    it "returns :clean for non-watermarked file" do
      path = File.join(tmpdir, "clean.py")
      File.write(path, "print('hello')\n")
      r = described_class.process_file(path, dry_run: true)
      expect(r.status).to eq(:clean)
      expect(r.removed).to eq(0)
    end

    it "actually cleans file" do
      path = File.join(tmpdir, "test.md")
      File.write(path, "body\n" + make_watermark + "more body\n")
      r = described_class.process_file(path, dry_run: false)
      expect(r.status).to eq(:cleaned)
      expect(r.removed).to eq(1)
      content = File.read(path)
      expect(content).not_to include("AIGC")
      expect(content).to include("body")
    end

    # 回归测试：txt 文件中独占一行的裸 AI生成 行，写入回盘后应字节级等价于
    # 把 "\nAI生成\n" 替换为 "\n"，不引入空行、不改变换行符风格。
    it "cleans a txt file with standalone AI生成 line byte-exactly" do
      path = File.join(tmpdir, "note.txt")
      File.binwrite(path, "配置说明第一行\nAI生成\n配置说明第二行\n")
      r = described_class.process_file(path, dry_run: false)
      expect(r.status).to eq(:cleaned)
      expect(r.removed).to eq(1)
      expect(File.binread(path)).to eq("配置说明第一行\n配置说明第二行\n".b)
    end

    it "handles non-UTF-8 file without crashing" do
      path = File.join(tmpdir, "gbk.md")
      # 写入含 GBK 编码字节的文件
      gbk_bytes = ["# GBK\n", "body\n"].join.force_encoding("UTF-8")
      File.binwrite(path, gbk_bytes.bytes.pack("C*"))
      r = described_class.process_file(path, dry_run: true)
      expect([:clean, :found, :error]).to include(r.status)
    end

    it "handles binary garbage file gracefully" do
      path = File.join(tmpdir, "binary.md")
      File.binwrite(path, "\xFF\xFE\x00\x01\x02\xFF")
      r = described_class.process_file(path, dry_run: true)
      expect([:clean, :error]).to include(r.status)
    end

    # 回归测试：CRLF 文件清理后写回磁盘，字节层面不得出现 \r\r\n
    # 这正是"单行变成多空一行"bug 的根因：Windows 文本模式把 \r\n 里的 \n
    # 二次转成 \r\n，产生 \r\r\n，编辑器视为多一个空行。
    it "writes CRLF file back without doubling \r" do
      path = File.join(tmpdir, "crlf.md")
      crlf_watermark = make_watermark.gsub("\n", "\r\n")
      File.binwrite(path, crlf_watermark + "第一行正文。\r\n第二行正文。\r\n")

      r = described_class.process_file(path, dry_run: false)
      expect(r.status).to eq(:cleaned)
      expect(r.removed).to eq(1)

      raw = File.binread(path)
      expect(raw).not_to include("\r\r\n".b)
      expect(raw).to include("第一行正文。\r\n第二行正文。".b)
      expect(raw).to end_with("\r\n".b)
    end
  end
end
