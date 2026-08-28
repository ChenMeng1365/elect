# frozen_string_literal: true

lib = File.expand_path("lib", __dir__)
$LOAD_PATH.unshift(lib) unless $LOAD_PATH.include?(lib)
require "elect/version"

Gem::Specification.new do |spec|
  spec.name          = "elect"
  spec.version       = Elect::VERSION
  spec.authors       = ["arc-v"]
  spec.email         = ["arc-v@example.com"]

  spec.summary       = "AIGC 水印干掉器 — 从代码/文档中移除 AIGC 水印块"
  spec.description   = <<~DESC
    elect 是一个 Ruby gem，用于从代码和文档文件中检测并移除 AIGC 水印块。
    支持目录/文件级扫描，提供 dry-run、自定义扩展名、目录排除等功能。
    零运行时依赖，纯标准库实现。
  DESC
  spec.homepage      = "https://github.com/arc-v/elect"
  spec.license       = "MIT"
  spec.required_ruby_version = Gem::Requirement.new(">= 2.5.0")

  spec.metadata["homepage_uri"] = spec.homepage
  spec.metadata["source_code_uri"] = "https://github.com/arc-v/elect"

  # 文件列表
  spec.files = Dir.chdir(File.expand_path(__dir__)) do
    Dir["lib/**/*", "exe/*", "README.md", "LICENSE", "elect.gemspec"]
  end

  spec.bindir    = "exe"
  spec.executables = spec.files.grep(%r{\Aexe/}) { |f| File.basename(f) }
  spec.require_paths = ["lib"]

  spec.add_development_dependency "bundler", "~> 2.0"
  spec.add_development_dependency "rake", "~> 13.0"
  spec.add_development_dependency "rspec", "~> 3.0"
end
