require_relative "test_helper"
require "open3"
require "json"
require "tempfile"

class NfceCertificadoTest < Minitest::Test
  def test_certificado_le_pfx_de_teste
    expiry = Time.utc(2030, 1, 1)
    cert = Nfce::Certificado.new(pfx: NfceTestCertificate.pfx(not_after: expiry), senha: "teste")
    assert_instance_of OpenSSL::X509::Certificate, cert.certificate
    assert_instance_of OpenSSL::PKey::RSA, cert.key
    assert cert.certificate.check_private_key(cert.key)
    assert_equal "12345678000195", cert.cnpj
    assert_equal expiry, cert.valid_until
    refute cert.expired?(expiry - 1)
    assert cert.expired?(expiry)
  end

  def test_certificado_senha_errada_levanta_invalid
    error = assert_raises(Nfce::Certificado::Invalid) do
      Nfce::Certificado.new(pfx: NfceTestCertificate.pfx, senha: "segredo-incorreto")
    end
    assert_match(/certificado|senha/i, error.message)
    refute_includes error.message, "segredo-incorreto"
  end

  def test_certificado_reconhece_cnpj_alfanumerico_e_recusa_subject_invalido
    cert = Nfce::Certificado.new(pfx: NfceTestCertificate.pfx(cnpj: "12ABC34501DE35"), senha: "teste")
    assert_equal "12ABC34501DE35", cert.cnpj
    cert = Nfce::Certificado.new(pfx: NfceTestCertificate.pfx(cnpj: "12abc34501de35"), senha: "teste")
    assert_nil cert.cnpj
  end

  def test_certificado_recusa_chave_incompativel
    original = OpenSSL::PKCS12.new(NfceTestCertificate.pfx, "teste")
    mismatch = Struct.new(:certificate, :key).new(original.certificate, OpenSSL::PKey::RSA.new(2048))
    OpenSSL::PKCS12.stub(:new, mismatch) do
      error = assert_raises(Nfce::Certificado::Invalid) { Nfce::Certificado.new(pfx: "simulado", senha: "teste") }
      assert_match(/não combinam/, error.message)
    end
  end

  def test_certificado_legado_rc2_carrega_no_provider
    result = load_legacy_in_subprocess(legacy_pfx)
    assert_nil result["error"]
    assert_equal "12345678000195", result["cnpj"]
    assert result["key_matches"]
    assert_includes result["providers"], "legacy"
  end

  def test_certificado_legado_respeita_modulos_explicitos
    output, stderr, status = Open3.capture3("openssl", "info", "-modulesdir")
    assert status.success?, stderr
    result = load_legacy_in_subprocess(legacy_pfx, modules: output.strip)
    assert_nil result["error"]
    assert_equal output.strip, result["modules"]
  end

  def test_certificado_legado_senha_errada_permanece_erro_de_senha
    result = load_legacy_in_subprocess(legacy_pfx, password: "incorreta")
    assert_equal "Não foi possível abrir o certificado A1: arquivo inválido ou senha incorreta", result["error"]
  end

  def test_certificado_legado_provider_indisponivel_exige_reexportacao
    result = load_legacy_in_subprocess(legacy_pfx, provider_unavailable: true)
    assert_match(/formato antigo/, result["error"])
  end

  private

  def legacy_pfx
    original = OpenSSL::PKCS12.new(NfceTestCertificate.pfx, "teste")
    OpenSSL::PKCS12.create("teste", "Legado teste", original.key, original.certificate,
      nil, "PBE-SHA1-RC2-40", "PBE-SHA1-RC2-40").to_der
  rescue OpenSSL::OpenSSLError
    Tempfile.create(["nfce-cert", ".pem"]) do |cert_file|
      Tempfile.create(["nfce-key", ".pem"]) do |key_file|
        cert_file.write(original.certificate.to_pem)
        key_file.write(original.key.to_pem)
        cert_file.flush
        key_file.flush
        output, error, status = Open3.capture3("openssl", "pkcs12", "-export", "-legacy",
          "-keypbe", "PBE-SHA1-RC2-40", "-certpbe", "PBE-SHA1-RC2-40",
          "-in", cert_file.path, "-inkey", key_file.path, "-passout", "pass:teste", stdin_data: "")
        assert status.success?, "Não foi possível gerar PFX sintético legado: #{error}"
        output
      end
    end
  end

  def load_legacy_in_subprocess(pfx, password: "teste", modules: nil, provider_unavailable: false)
    script = <<~RUBY
      require "json"
      require "minitest/mock"
      require "nfce/certificado"
      load_certificate = lambda do
        begin
          cert = Nfce::Certificado.new(pfx: STDIN.read, senha: ARGV.fetch(0))
          result = {cnpj: cert.cnpj, key_matches: cert.certificate.check_private_key(cert.key)}
        rescue Nfce::Certificado::Invalid => e
          result = {error: e.message}
        end
        puts JSON.generate(result.merge(modules: ENV["OPENSSL_MODULES"], providers: OpenSSL::Provider.provider_names))
      end
      if ARGV.fetch(1) == "true"
        OpenSSL::Provider.stub(:load, ->(*) { raise OpenSSL::Provider::ProviderError, "indisponível" }) do
          load_certificate.call
        end
      else
        load_certificate.call
      end
    RUBY
    output, error, status = Open3.capture3({"OPENSSL_MODULES" => modules}, RbConfig.ruby,
      "-I#{File.expand_path("../lib", __dir__)}", "-e", script, password, provider_unavailable.to_s, stdin_data: pfx)
    assert status.success?, error
    JSON.parse(output)
  end
end
