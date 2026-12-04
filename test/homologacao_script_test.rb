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
    autorizar_teste
  end

  def test_serie_e_numero_com_zero_inicial_sao_decimais
    autorizar_teste(serie: "008", numero: "009", serie_esperada: "8", numero_esperado: "9")
  end

  def autorizar_teste(serie: "1", numero: "1", serie_esperada: "1", numero_esperado: "1")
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
            doc = Nokogiri::XML(xml)
            raise "Série incorreta" unless doc.at_xpath("//*[local-name()='serie']").text == #{serie_esperada.inspect}
            raise "Número incorreto" unless doc.at_xpath("//*[local-name()='nNF']").text == #{numero_esperado.inspect}
            Nfce::Result.new(status: :authorized, codigo: 100, motivo: "Autorizado")
          end
        end
      RUBY
      env = {
        "NFCE_PFX" => pfx, "NFCE_SENHA_FILE" => password, "RUBYOPT" => "-r#{preload}",
        "NFCE_CNPJ" => "12345678000195", "NFCE_IE" => "0730000100109", "NFCE_RAZAO_SOCIAL" => "Loja Teste",
        "NFCE_SERIE" => serie, "NFCE_NUMERO_NFE" => numero,
        "NFCE_LOGRADOURO" => "Rua Um", "NFCE_NUMERO" => "1", "NFCE_BAIRRO" => "Centro", "NFCE_CEP" => "70000000"
      }
      stdout, stderr, status = Open3.capture3(env, RbConfig.ruby, SCRIPT, "autorizar-teste")
      assert status.success?, stderr
      assert_match(/\A100 \| Autorizado \| \d{44}\n\z/, stdout)
      assert_empty stderr
    end
  end

  def test_recebida_mostra_so_codigo_nsu_tipo_e_chave
    Dir.mktmpdir do |dir|
      pfx = File.join(dir, "test.pfx")
      password = File.join(dir, "password")
      preload = File.join(dir, "stub.rb")
      File.binwrite(pfx, NfceTestCertificate.pfx)
      File.write(password, "teste\n")
      File.write(preload, <<~RUBY)
        require #{File.expand_path("../lib/nfce", __dir__).inspect}
        class Nfce::AmbienteNacional
          def por_chave(chave:, cnpj:)
            raise "CNPJ" unless cnpj == "12ABC34501DE35"
            doc = Documento.new(nsu: 42, tipo: :resumo, schema: "resNFe_v1.01.xsd", chave: chave, xml: "<resNFe>SEGREDO</resNFe>")
            Resposta.new(status: :found, codigo: 138, motivo: "Documento localizado", ultimo_nsu: 42, maximo_nsu: 42,
              documentos: [doc], request_xml: "", http_status: 200)
          end
        end
      RUBY
      chave = "5" * 44
      env = {"NFCE_PFX" => pfx, "NFCE_SENHA_FILE" => password, "RUBYOPT" => "-r#{preload}", "NFCE_CNPJ" => "12ABC34501DE35"}
      stdout, stderr, status = Open3.capture3(env, RbConfig.ruby, SCRIPT, "recebida", chave)
      assert status.success?, stderr
      assert_equal "138 | Documento localizado\nultNSU 42 | maxNSU 42\n42 | resumo | #{chave}\n", stdout
      refute_includes stdout, "SEGREDO"

      stdout, stderr, status = Open3.capture3(env, RbConfig.ruby, SCRIPT, "recebida")
      refute status.success?
      assert_empty stdout
      assert_includes stderr, "Informe a chave"
    end
  end
end
