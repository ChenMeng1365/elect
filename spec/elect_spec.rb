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
  let(:clean_text) { "这是正文内容。\nHello World。\n" }

  describe ".watermarked?" do
    it "检测含水印的文本" do
      expect(described_class.watermarked?(watermark + clean_text)).to be true
    end

    it "检测无水印的文本" do
      expect(described_class.watermarked?(clean_text)).to be false
    end
  end

  describe ".count" do
    it "统计单个水印" do
      expect(described_class.count(watermark + clean_text)).to eq(1)
    end

    it "统计多个水印" do
      text = clean_text + watermark + clean_text + watermark + clean_text
      expect(described_class.count(text)).to eq(2)
    end

    it "无水印返回0" do
      expect(described_class.count(clean_text)).to eq(0)
    end
  end

  describe ".match" do
    it "返回 MatchData" do
      m = described_class.match(watermark + clean_text)
      expect(m).to be_a(MatchData)
      expect(m[0]).to include("AIGC:")
    end
  end

  describe ".extract" do
    it "提取所有水印块" do
      text = watermark + clean_text + watermark
      blocks = described_class.extract(text)
      expect(blocks.size).to eq(2)
    end
  end
end

RSpec.describe Elect::Cleaner do
  let(:watermark) { make_watermark("AAA111", "id-001", "rc1-001") }
  let(:watermark2) { make_watermark("CCC333", "id-003", "rc1-002") }
  let(:before_text) { "# 标题\n\n正文。正文。\n" }
  let(:after_text) { "## 另一段\n\n更多正文。\n" }

  describe ".clean" do
    it "移除水印并保留正文" do
      text = before_text + watermark + after_text
      cleaned, n = described_class.clean(text)
      expect(n).to eq(1)
      expect(cleaned).to include("正文。")
      expect(cleaned).to include("更多正文。")
      expect(cleaned).not_to include("AIGC")
    end

    it "处理多个水印" do
      text = before_text + watermark + after_text + watermark2
      cleaned, n = described_class.clean(text)
      expect(n).to eq(2)
      expect(cleaned).not_to include("AIGC")
    end

    it "无水印时返回原文" do
      cleaned, n = described_class.clean(before_text)
      expect(n).to eq(0)
      expect(cleaned.strip).to eq(before_text.strip)
    end

    it "水印在文件开头时正确移除" do
      text = watermark + after_text
      cleaned, n = described_class.clean(text)
      expect(n).to eq(1)
      expect(cleaned).to start_with("## 另一段")
    end

    it "水印在文件末尾时正确移除" do
      text = before_text + watermark
      cleaned, n = described_class.clean(text)
      expect(n).to eq(1)
      expect(cleaned).to include("# 标题")
      expect(cleaned).not_to include("AIGC")
    end

    it "压缩移除后产生的多余空行" do
      text = "正文一\n\n" + watermark + "\n\n正文二\n"
      cleaned, _ = described_class.clean(text)
      expect(cleaned).not_to match(/\n{3,}/)
      expect(cleaned).to include("正文一")
      expect(cleaned).to include("正文二")
    end

    it "处理字段值含特殊字符的情况" do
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
  end

  describe ".detect" do
    it "返回水印数" do
      expect(described_class.detect(watermark)).to eq(1)
    end
  end

  describe ".watermarked?" do
    it "含水印返回 true" do
      expect(described_class.watermarked?(watermark)).to be true
    end

    it "无水印返回 false" do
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

    it "检测含水印的文件" do
      path = File.join(tmpdir, "test.md")
      File.write(path, "正文\n" + make_watermark + "更多正文\n")
      r = described_class.process_file(path, dry_run: true)
      expect(r.removed).to eq(1)
      expect(r.status).to eq(:found)
    end

    it "无水印文件返回 :clean" do
      path = File.join(tmpdir, "clean.py")
      File.write(path, "print('hello')\n")
      r = described_class.process_file(path, dry_run: true)
      expect(r.status).to eq(:clean)
      expect(r.removed).to eq(0)
    end

    it "实际清理文件" do
      path = File.join(tmpdir, "test.md")
      File.write(path, "正文\n" + make_watermark + "更多正文\n")
      r = described_class.process_file(path, dry_run: false)
      expect(r.status).to eq(:cleaned)
      expect(r.removed).to eq(1)
      content = File.read(path)
      expect(content).not_to include("AIGC")
      expect(content).to include("正文")
    end
  end
end
