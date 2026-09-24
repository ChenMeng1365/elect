# encoding: utf-8
# frozen_string_literal: true

require "optparse"
require "pathname"

module Elect
  # 命令行接口
  #
  # 用法:
  #   elect [选项] <文件或目录...>
  #
  # 选项:
  #   -d, --dry-run     仅检测，不修改文件
  #   -v, --verbose     详细输出
  #   -e, --exts x,y,z  自定义扩展名（逗号分隔）
  #   -x, --exclude a,b 排除目录名（逗号分隔）
  #   -h, --help        显示帮助
  #   -V, --version     显示版本
  #
  module CLI
    def self.run(argv = ARGV)
      opts = {
        dry_run: false,
        verbose: false,
        exts: nil,
        exclude: nil,
      }

      parser = build_parser(opts)
      paths = parser.parse(argv)

      if paths.empty?
        warn parser
        exit 1
      end

      all_results = []
      paths.each do |p|
        path = Pathname.new(p)
        if path.directory?
          results = Processor.process_dir(
            path,
            dry_run: opts[:dry_run],
            verbose: opts[:verbose],
            exts: opts[:exts],
            exclude: opts[:exclude],
          )
          all_results.concat(results)
        elsif path.file?
          r = Processor.process_file(path, dry_run: opts[:dry_run], verbose: opts[:verbose])
          all_results << r
        else
          warn "[elect] 路径不存在: #{p}"
        end
      end

      Processor.report(all_results)

      # 有错误时退出码非零
      exit 1 if all_results.any? { |r| r.status == :error }
    end

    def self.build_parser(opts)
      OptionParser.new do |o|
        o.banner = <<~BANNER
          elect — AIGC 水印干掉器

          用法:
            elect [选项] <文件或目录...>

          示例:
            elect ./src                  # 清理 src 目录下所有水印与 AI 标记
            elect -d ./docs              # 仅检测不修改（dry-run）
            elect -v main.py             # 清理单个文件，详细输出
            elect -e md,txt ./docs       # 只扫描 md 和 txt
            elect -x vendor,tmp ./src    # 排除 vendor 和 tmp 目录

          选项:
        BANNER

        o.on("-d", "--dry-run", "仅检测水印，不修改文件") do
          opts[:dry_run] = true
        end

        o.on("-v", "--verbose", "详细输出") do
          opts[:verbose] = true
        end

        o.on("-e", "--exts x,y,z", Array, "自定义扫描扩展名（逗号分隔）") do |v|
          opts[:exts] = v
        end

        o.on("-x", "--exclude a,b", Array, "排除目录名（逗号分隔）") do |v|
          opts[:exclude] = v
        end

        o.on("-h", "--help", "显示帮助") do
          puts o
          exit
        end

        o.on("-V", "--version", "显示版本") do
          puts "elect #{Elect::VERSION}"
          exit
        end
      end
    end
  end
end
