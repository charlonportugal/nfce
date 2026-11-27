# frozen_string_literal: true

require_relative "test_helper"

class TlsTest < Minitest::Test
  def test_ca_file_tem_raiz_icp_brasil_v10
    assert_path_exists Nfce::CA_FILE
    assert_equal File.expand_path(Nfce::CA_FILE), Nfce::CA_FILE
    assert_includes ca_certificates.map { |cert| cert.subject.to_a.assoc("CN")[1] },
      "Autoridade Certificadora Raiz Brasileira v10"
  end

  def test_ca_file_contem_apenas_as_autoridades_selecionadas
    assert_equal [
      "Autoridade Certificadora Raiz Brasileira v5",
      "Autoridade Certificadora Raiz Brasileira v10",
      "Autoridade Certificadora Raiz Brasileira v11",
      "Autoridade Certificadora Raiz Brasileira v12",
      "Autoridade Certificadora do SERPRO SSLv1"
    ].sort, ca_certificates.map { |cert| cert.subject.to_a.assoc("CN")[1] }.sort
  end

  def test_ca_file_verifica_cadeia_publica_da_svrs_sem_rede
    leaf = OpenSSL::X509::Certificate.new(File.read(File.expand_path("fixtures/svrs_homologacao_leaf.pem", __dir__)))
    store = OpenSSL::X509::Store.new
    store.add_file(Nfce::CA_FILE)
    # Data fixa dentro da validade da captura: o teste não depende da renovação do servidor.
    store.time = Time.utc(2026, 11, 27, 12)
    store.purpose = OpenSSL::X509::PURPOSE_SSL_SERVER
    assert store.verify(leaf), store.error_string
    assert OpenSSL::SSL.verify_certificate_identity(leaf, "nfce-homologacao.svrs.rs.gov.br")
    assert_equal 3, store.chain.length
  end

  private

  def ca_certificates
    File.read(Nfce::CA_FILE).scan(/-----BEGIN CERTIFICATE-----.*?-----END CERTIFICATE-----/m).map do |pem|
      OpenSSL::X509::Certificate.new(pem)
    end
  end
end
