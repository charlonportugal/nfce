# frozen_string_literal: true

require_relative "test_helper"
require "open3"
require "rbconfig"
require "tmpdir"

class HomologacaoScriptTest < Minitest::Test
  SCRIPT = File.expand_path("../script/homologacao", __dir__)

  def test_unknown_command_does_not_read_credentials_or_expose_environment
    stdout, stderr, status = Open3.capture3({"NFCE_PFX" => "PRIVATE-PATH", "NFCE_SENHA_FILE" => "PRIVATE-PASSWORD"}, RbConfig.ruby, SCRIPT, "unknown")
    refute status.success?
    assert_empty stdout
    refute_includes stderr, "PRIVATE"
  end

  def test_status_without_certificate_has_safe_error
    stdout, stderr, status = Open3.capture3({"NFCE_PFX" => nil, "NFCE_SENHA_FILE" => nil}, RbConfig.ruby, SCRIPT, "status")
    refute status.success?
    assert_empty stdout
    assert_includes stderr, "NFCE_PFX"
  end

  def test_status_reads_password_file_and_prints_only_status_and_reason
    Dir.mktmpdir do |dir|
      pfx = File.join(dir, "test.pfx")
      password = File.join(dir, "password")
      preload = File.join(dir, "stub.rb")
      File.binwrite(pfx, NfceTestCertificate.pfx(password: " secret "))
      File.write(password, " secret \n")
      File.write(preload, <<~RUBY)
        require #{File.expand_path("../lib/nfce", __dir__).inspect}
        class Nfce::Client
          def status_servico
            Nfce::Result.new(status: :ok, codigo: 107, motivo: "Servico em Operacao")
          end
        end
      RUBY
      stdout, stderr, status = Open3.capture3({"NFCE_PFX" => pfx, "NFCE_SENHA_FILE" => password, "RUBYOPT" => "-r#{preload}"}, RbConfig.ruby, SCRIPT, "status")
      assert status.success?, stderr
      assert_equal "107 | Servico em Operacao\n", stdout
      assert_empty stderr
    end
  end

  def test_autorizar_teste_prints_only_status_reason_and_key
    Dir.mktmpdir do |dir|
      pfx = File.join(dir, "test.pfx")
      password = File.join(dir, "password")
      preload = File.join(dir, "stub.rb")
      File.binwrite(pfx, NfceTestCertificate.pfx)
      File.write(password, "teste\n")
      File.write(preload, <<~RUBY)
        require #{File.expand_path("../lib/nfce", __dir__).inspect}
        class Nfce::Client
          def autorizar(xml)
            raise "QR ausente" unless xml.include?("infNFeSupl")
            Nfce::Result.new(status: :authorized, codigo: 100, motivo: "Autorizado")
          end
        end
      RUBY
      env = {
        "NFCE_PFX" => pfx, "NFCE_SENHA_FILE" => password, "RUBYOPT" => "-r#{preload}",
        "NFCE_CNPJ" => "12345678000195", "NFCE_IE" => "0730000100109", "NFCE_RAZAO_SOCIAL" => "Loja Teste",
        "NFCE_LOGRADOURO" => "Rua Um", "NFCE_NUMERO" => "1", "NFCE_BAIRRO" => "Centro", "NFCE_CEP" => "70000000"
      }
      stdout, stderr, status = Open3.capture3(env, RbConfig.ruby, SCRIPT, "autorizar-teste")
      assert status.success?, stderr
      assert_match(/\A100 \| Autorizado \| \d{44}\n\z/, stdout)
      assert_empty stderr
    end
  end
end
