# frozen_string_literal: true

require_relative "test_helper"
require "fileutils"
require "open3"
require "json"
require "rbconfig"
require "tmpdir"

class PackagingTest < Minitest::Test
  def test_gemspec_inclui_somente_arquivos_versionados_de_distribuicao
    Dir.mktmpdir do |dir|
      root = File.expand_path("..", __dir__)
      FileUtils.cp(File.join(root, "nfce.gemspec"), dir)
      FileUtils.mkdir_p(File.join(dir, "lib/nfce"))
      FileUtils.cp(File.join(root, "lib/nfce/version.rb"), File.join(dir, "lib/nfce/version.rb"))
      tracked = %w[lib/nfce/version.rb lib/nfce.rb assets/fonts/LICENSE LICENSE README.md CHANGELOG.md docs/privado.md test/exemplo_test.rb]
      (tracked + %w[lib/segredo.pfx assets/certificado.p12]).each do |path|
        FileUtils.mkdir_p(File.dirname(File.join(dir, path)))
        File.write(File.join(dir, path), "exemplo") unless path == "lib/nfce/version.rb"
      end
      _, stderr, status = Open3.capture3("git", "init", "--quiet", dir)
      assert status.success?, stderr
      _, stderr, status = Open3.capture3("git", "-C", dir, "add", "--", *tracked)
      assert status.success?, stderr
      stdout, stderr, status = Open3.capture3({"RUBYOPT" => nil, "RUBYLIB" => nil, "BUNDLE_GEMFILE" => nil, "BUNDLE_BIN_PATH" => nil}, RbConfig.ruby, "-rjson", "-e", "puts Gem::Specification.load(ARGV.fetch(0)).files.sort.to_json", File.join(dir, "nfce.gemspec"), chdir: dir)
      assert status.success?, stderr
      assert_empty stderr
      assert_equal %w[CHANGELOG.md LICENSE README.md assets/fonts/LICENSE lib/nfce.rb lib/nfce/version.rb], JSON.parse(stdout)
    end
  end
end
