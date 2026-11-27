# frozen_string_literal: true

require_relative "test_helper"

class ClientTest < Minitest::Test
  CHAVE = "53261112345678000195650010000000011123456782"
  NFE = "http://www.portalfiscal.inf.br/nfe"
  SOAP = "http://www.w3.org/2003/05/soap-envelope"
  URL = "https://nfce-homologacao.svrs.rs.gov.br/ws/NfeStatusServico/NfeStatusServico4.asmx"
  AUTH_URL = "https://nfce-homologacao.svrs.rs.gov.br/ws/NfeAutorizacao/NFeAutorizacao4.asmx"
  CONSULT_URL = "https://nfce-homologacao.svrs.rs.gov.br/ws/NfeConsulta/NfeConsulta4.asmx"
  EVENT_URL = "https://nfce-homologacao.svrs.rs.gov.br/ws/recepcaoevento/recepcaoevento4.asmx"
  INUT_URL = "https://nfce-homologacao.svrs.rs.gov.br/ws/nfeinutilizacao/nfeinutilizacao4.asmx"

  def certificado
    @certificado ||= Nfce::Certificado.new(pfx: NfceTestCertificate.pfx, senha: "teste")
  end

  def client(**opts)
    Nfce::Client.new(certificado: certificado, **opts)
  end

  def soap(inner)
    %(<soap:Envelope xmlns:soap="#{SOAP}"><soap:Body><nfeResultMsg xmlns="http://www.portalfiscal.inf.br/nfe/wsdl/NFeStatusServico4">#{inner}</nfeResultMsg></soap:Body></soap:Envelope>)
  end

  def fixture(name, chave: CHAVE)
    File.read(File.expand_path("fixtures/svrs/#{name}.xml", __dir__)).gsub("{{CHAVE}}", chave)
  end

  def test_autorizar_150_equivale_a_100
    nfe = signed_nfe
    body = fixture("autorizacao_100", chave: "53261112345678000195650010000000011123456786").sub("<cStat>100</cStat>", "<cStat>150</cStat>")
    stub_request(:post, AUTH_URL).to_return(status: 200, body: body)
    result = client.autorizar(nfe)
    assert_equal :authorized, result.status
    assert_equal 150, result.codigo
    assert_equal "153260000000001", result.protocolo
    assert_instance_of Time, result.autorizada_em
    doc = Nokogiri::XML(result.xml)
    assert_equal "150", doc.at_xpath("//*[local-name()='infProt']/*[local-name()='cStat']").text
    assert_equal "53261112345678000195650010000000011123456786", result.chave
  end

  def test_autorizar_110_denegada_preserva_protocolo
    nfe = signed_nfe
    chave = Nokogiri::XML(nfe).at_xpath("//*[local-name()='infNFe']")["Id"].delete_prefix("NFe")
    body = fixture("autorizacao_100", chave: chave).sub("<cStat>100</cStat>", "<cStat>110</cStat>").sub("Autorizado o uso da NF-e", "Uso Denegado")
    stub_request(:post, AUTH_URL).to_return(status: 200, body: body)

    result = client.autorizar(nfe)

    assert_equal :denied, result.status
    assert_equal 110, result.codigo
    assert_equal "153260000000001", result.protocolo
    assert_instance_of Time, result.autorizada_em
    doc = Nokogiri::XML(result.xml)
    assert_equal "nfeProc", doc.root.name
    assert_equal "110", doc.at_xpath("//*[local-name()='infProt']/*[local-name()='cStat']").text
    assert_equal chave, doc.at_xpath("//*[local-name()='infProt']/*[local-name()='chNFe']").text
  end

  def test_autorizar_302_denegada_preserva_protocolo
    nfe = signed_nfe
    chave = Nokogiri::XML(nfe).at_xpath("//*[local-name()='infNFe']")["Id"].delete_prefix("NFe")
    body = fixture("autorizacao_100", chave: chave).sub("<cStat>100</cStat>", "<cStat>302</cStat>").sub("Autorizado o uso da NF-e", "Uso Denegado")
    stub_request(:post, AUTH_URL).to_return(status: 200, body: body)

    result = client.autorizar(nfe)

    assert_equal :denied, result.status
    assert_equal 302, result.codigo
    assert_equal "153260000000001", result.protocolo
    doc = Nokogiri::XML(result.xml)
    assert_equal "nfeProc", doc.root.name
    assert_equal "302", doc.at_xpath("//*[local-name()='infProt']/*[local-name()='cStat']").text
  end

  def test_consultar_150_equivale_a_100
    chave = "53261112345678000195650010000000011123456786"
    protocol = %(<protNFe><infProt><chNFe>#{chave}</chNFe><cStat>150</cStat><nProt>153260000000001</nProt><dhRecbto>2026-11-27T12:01:00-03:00</dhRecbto></infProt></protNFe>)
    body = response("NFeConsultaProtocolo4", %(<retConsSitNFe xmlns="#{NFE}"><cStat>150</cStat>#{protocol}</retConsSitNFe>))
    stub_request(:post, CONSULT_URL).to_return(status: 200, body: body)
    result = client.consultar(chave, xml_enviado: signed_nfe)
    assert_equal :authorized, result.status
    assert_equal 150, result.codigo
    assert_equal "153260000000001", result.protocolo
    assert_instance_of Time, result.autorizada_em
    assert_equal "nfeProc", Nokogiri::XML(result.xml).root.name
    assert_nil client.consultar(chave).xml
  end

  def test_consultar_301_denegada_preserva_protocolo_e_xml_enviado
    nfe = signed_nfe
    chave = Nokogiri::XML(nfe).at_xpath("//*[local-name()='infNFe']")["Id"].delete_prefix("NFe")
    protocol = %(<protNFe><infProt><chNFe>#{chave}</chNFe><cStat>301</cStat><nProt>153260000000001</nProt><dhRecbto>2026-11-27T12:01:00-03:00</dhRecbto></infProt></protNFe>)
    body = response("NFeConsultaProtocolo4", %(<retConsSitNFe xmlns="#{NFE}"><cStat>301</cStat><chNFe>#{chave}</chNFe><xMotivo>Uso Denegado</xMotivo>#{protocol}</retConsSitNFe>))
    stub_request(:post, CONSULT_URL).to_return(status: 200, body: body)

    result = client.consultar(chave, xml_enviado: nfe)

    assert_equal :denied, result.status
    assert_equal 301, result.codigo
    assert_equal "153260000000001", result.protocolo
    assert_instance_of Time, result.autorizada_em
    doc = Nokogiri::XML(result.xml)
    assert_equal "nfeProc", doc.root.name
    assert_equal "301", doc.at_xpath("//*[local-name()='infProt']/*[local-name()='cStat']").text
    assert_equal chave, doc.at_xpath("//*[local-name()='infProt']/*[local-name()='chNFe']").text
  end

  def test_consultar_rejeita_xml_enviado_de_outra_chave
    protocol = %(<protNFe><infProt><chNFe>#{CHAVE}</chNFe><cStat>301</cStat><nProt>153260000000001</nProt></infProt></protNFe>)
    body = response("NFeConsultaProtocolo4", %(<retConsSitNFe xmlns="#{NFE}"><cStat>301</cStat><chNFe>#{CHAVE}</chNFe>#{protocol}</retConsSitNFe>))
    stub_request(:post, CONSULT_URL).to_return(status: 200, body: body)

    assert_raises(ArgumentError) { client.consultar(CHAVE, xml_enviado: signed_nfe) }
    assert_not_requested(:post, CONSULT_URL)
  end

  def test_consultar_aceita_chave_numerica_com_xml_enviado_correspondente
    nfe = signed_nfe
    chave = Nokogiri::XML(nfe).at_xpath("//*[local-name()='infNFe']")["Id"].delete_prefix("NFe")
    protocol = %(<protNFe><infProt><chNFe>#{chave}</chNFe><cStat>301</cStat><nProt>153260000000001</nProt></infProt></protNFe>)
    body = response("NFeConsultaProtocolo4", %(<retConsSitNFe xmlns="#{NFE}"><cStat>301</cStat><chNFe>#{chave}</chNFe>#{protocol}</retConsSitNFe>))
    stub_request(:post, CONSULT_URL).to_return(status: 200, body: body)

    result = client.consultar(chave.to_i, xml_enviado: nfe)

    assert_equal :denied, result.status
    assert_equal 301, result.codigo
    assert_equal "153260000000001", result.protocolo
    assert_equal "nfeProc", Nokogiri::XML(result.xml).root.name
  end

  def test_consultar_150_com_cancelamento_equivale_a_100
    event = %(<procEventoNFe><evento><infEvento><tpEvento>110111</tpEvento></infEvento></evento><retEvento><infEvento><cStat>135</cStat><nProt>153260000000002</nProt></infEvento></retEvento></procEventoNFe>)
    body = response("NFeConsultaProtocolo4", %(<retConsSitNFe xmlns="#{NFE}"><cStat>150</cStat>#{event}</retConsSitNFe>))
    stub_request(:post, CONSULT_URL).to_return(status: 200, body: body)
    result = client.consultar(CHAVE)
    assert_equal :canceled, result.status
    assert_equal "153260000000002", result.protocolo
  end

  def test_539_expoe_chave_existente_do_motivo
    outra_chave = "53261112345678000195650010000000021123456780"
    motivo = "Rejeição: Duplicidade de NF-e com diferença na Chave de Acesso [chNFe:#{outra_chave}][nRec:123456789012345]"
    body = fixture("autorizacao_100", chave: outra_chave).sub("<cStat>100</cStat>", "<cStat>539</cStat>").sub("Autorizado o uso da NF-e", motivo)
    stub_request(:post, AUTH_URL).to_return(status: 200, body: body)
    result = client.autorizar(signed_nfe)
    assert_equal :rejected, result.status
    assert_equal 539, result.codigo
    assert_equal "53261112345678000195650010000000011123456786", result.chave
    assert_equal outra_chave, result.chave_existente
    assert_equal motivo, result.motivo
    refute result.retryable?
    assert result.chave_existente.frozen?
  end

  def test_539_sem_chave_existente_valida_retorna_nil
    ["Duplicidade", "Duplicidade [chNFe:123]", "Duplicidade [chNFe:#{CHAVE}0]"].each do |motivo|
      body = fixture("autorizacao_100").sub("<cStat>100</cStat>", "<cStat>539</cStat>").sub("Autorizado o uso da NF-e", motivo)
      stub_request(:post, AUTH_URL).to_return(status: 200, body: body)
      result = client.autorizar(signed_nfe)
      assert_equal :rejected, result.status
      assert_nil result.chave_existente
    end
  end

  def test_autorizar_rejeita_ambiente_diferente_antes_da_rede
    [:producao, :homologacao].each do |ambiente|
      stub_request(:post, Nfce::Client::ENDPOINTS[ambiente][:autorizacao].last).to_return(status: 503)
      outro = (ambiente == :producao) ? :homologacao : :producao
      error = assert_raises(ArgumentError) { client(ambiente: ambiente).autorizar(signed_nfe(ambiente: outro)) }
      assert_match(/ambiente/i, error.message)
    end
    assert_not_requested(:post, AUTH_URL)
    assert_not_requested(:post, Nfce::Client::ENDPOINTS[:producao][:autorizacao].last)
  end

  def test_status_107_uses_soap12_and_secure_mtls
    stub_request(:post, URL).to_return(status: 200, body: fixture("status_107"))
    result = client.status_servico
    assert_equal :ok, result.status
    assert_equal 107, result.codigo
    assert_requested(:post, URL) do |req|
      req.headers["Content-Type"].start_with?("application/soap+xml; charset=utf-8; action=") &&
        req.body.include?("<nfeDadosMsg xmlns=\"http://www.portalfiscal.inf.br/nfe/wsdl/NFeStatusServico4\">") &&
        !req.body.match?(/>\s+</) && !req.body.include?("<?xml")
    end
  end

  def signed_nfe(ambiente: :homologacao)
    @signed_nfes ||= {}
    @signed_nfes[ambiente] ||= begin
      nota = Nfce::Nota.new(ambiente: ambiente,
        emitente: {cnpj: "12345678000195", ie: "0730000100109", razao_social: "Loja Teste", logradouro: "Rua Um", numero: "1", bairro: "Centro", cep: "70000000"},
        serie: 1, numero: 1, emitida_em: Time.new(2026, 11, 27, 12, 0, 0, "-03:00"), codigo_numerico: "12345678",
        itens: [{codigo: "1", descricao: "Jogo", ncm: "95049090", cfop: "5102", csosn: "102", unidade: "UN", quantidade: "1", valor_unitario: "10.00"}],
        pagamentos: [{forma: :pix, valor: "10.00"}])
      Nfce::QrCode.anexar(Nfce::Signer.new(certificado).sign(nota.to_xml, node: "infNFe"), ambiente: ambiente)
    end
  end

  def response(service, inner)
    %(<soap:Envelope xmlns:soap="#{SOAP}"><soap:Body><nfeResultMsg xmlns="http://www.portalfiscal.inf.br/nfe/wsdl/#{service}">#{inner}</nfeResultMsg></soap:Body></soap:Envelope>)
  end

  def test_authorization_uses_protocol_status_and_builds_nfe_proc
    nfe = signed_nfe
    key = Nokogiri::XML(nfe).at_xpath("//*[local-name()='infNFe']")["Id"].delete_prefix("NFe")
    url = AUTH_URL
    stub_request(:post, url).to_return(status: 200, body: fixture("autorizacao_100", chave: key))
    result = client.autorizar(nfe)
    assert_equal :authorized, result.status
    assert_equal 100, result.codigo
    assert_equal "153260000000001", result.protocolo
    assert_equal key, result.chave
    assert_includes result.xml, "<nfeProc"
    assert_includes result.xml, "<protNFe"
    assert_includes result.request_xml, "<indSinc>1</indSinc>"
    assert_equal 1, Nokogiri::XML(result.request_xml).xpath("//*[local-name()='NFe']").size
    refute_match(/>\s+</, result.request_xml)
  end

  def test_authorization_rejection_and_duplicate
    url = AUTH_URL
    [778, 539, 204].zip([:rejected, :rejected, :duplicate]).each do |code, status|
      body = response("NFeAutorizacao4", %(<retEnviNFe xmlns="#{NFE}"><cStat>104</cStat><protNFe><infProt><cStat>#{code}</cStat><xMotivo>Rejeitado</xMotivo></infProt></protNFe></retEnviNFe>))
      stub_request(:post, url).to_return(status: 200, body: body)
      result = client.autorizar(signed_nfe)
      assert_equal status, result.status
      assert_equal code, result.codigo
    end
  end

  def test_lote_104_sem_protnfe_vira_error
    stub_request(:post, AUTH_URL).to_return(status: 200, body: response("NFeAutorizacao4", %(<retEnviNFe xmlns="#{NFE}"><cStat>104</cStat></retEnviNFe>)))
    assert_equal :error, client.autorizar(signed_nfe).status
  end

  def test_consultation_217_and_cancellation_event
    url = CONSULT_URL
    stub_request(:post, url).to_return(status: 200, body: fixture("consulta_217"))
    assert_equal :not_found, client.consultar(CHAVE).status
    event = %(<procEventoNFe xmlns="#{NFE}"><evento><infEvento><tpEvento>110111</tpEvento></infEvento></evento><retEvento><infEvento><cStat>135</cStat><nProt>153260000000002</nProt></infEvento></retEvento></procEventoNFe>)
    stub_request(:post, url).to_return(status: 200, body: response("NFeConsultaProtocolo4", %(<retConsSitNFe xmlns="#{NFE}"><cStat>100</cStat>#{event}</retConsSitNFe>)))
    result = client.consultar(CHAVE)
    assert_equal :canceled, result.status
    assert_equal "153260000000002", result.protocolo
  end

  def test_cancel_event_135_and_duplicate_573
    url = EVENT_URL
    [135, 155, 573, 501].zip([:canceled, :canceled, :duplicate, :rejected]).each do |code, status|
      body = if code == 135
        fixture("evento_135")
      else
        response("NFeRecepcaoEvento4", %(<retEnvEvento xmlns="#{NFE}"><cStat>128</cStat><retEvento versao="1.00"><infEvento><cStat>#{code}</cStat><xMotivo>Evento</xMotivo><nProt>153260000000002</nProt></infEvento></retEvento></retEnvEvento>))
      end
      stub_request(:post, url).to_return(status: 200, body: body)
      result = client.cancelar(chave: CHAVE, protocolo: "153260000000001", cnpj: "12345678000195", justificativa: "Erro no pedido original")
      assert_equal status, result.status
      assert_includes result.request_xml, "ID110111#{CHAVE}01"
      if code == 135
        doc = Nokogiri::XML(result.xml)
        assert_equal "procEventoNFe", doc.root.name
        info = doc.at_xpath("//*[local-name()='infEvento']")
        digest = Base64.strict_encode64(OpenSSL::Digest::SHA1.digest(info.canonicalize(Nokogiri::XML::XML_C14N_1_0)))
        assert_equal digest, doc.at_xpath("//*[local-name()='DigestValue']").text
      end
    end
  end

  def test_inutilization_102_and_number_in_use
    url = INUT_URL
    [102, 241].zip([:inutilized, :number_in_use]).each do |code, status|
      body = if code == 102
        fixture("inutilizacao_102")
      else
        response("NFeInutilizacao4", %(<retInutNFe xmlns="#{NFE}"><infInut><cStat>#{code}</cStat><xMotivo>Resposta</xMotivo><nProt>153260000000003</nProt></infInut></retInutNFe>))
      end
      stub_request(:post, url).to_return(status: 200, body: body)
      result = client.inutilizar(cnpj: "12345678000195", serie: 1, numero_inicial: 1, numero_final: 2, justificativa: "Falha na sequencia", ano: 2026)
      assert_equal status, result.status
    end
  end

  def test_justifications_normalize_typography_before_schema_validation
    cancel_url = EVENT_URL
    stub_request(:post, cancel_url).to_return(status: 200, body: response("NFeRecepcaoEvento4", %(<retEnvEvento xmlns="#{NFE}"><retEvento><infEvento><cStat>573</cStat></infEvento></retEvento></retEnvEvento>)))
    result = client.cancelar(chave: CHAVE, protocolo: "153260000000001", cnpj: "12345678000195", justificativa: "  Nota\u00a0emitida — ‘errada’  ")
    assert_includes result.request_xml, "Nota emitida - 'errada'"
  end

  def test_authorized_nfe_proc_preserves_signature
    url = AUTH_URL
    protocol = %(<protNFe><infProt><cStat>100</cStat><nProt>153260000000001</nProt><dhRecbto>2026-11-27T12:01:00-03:00</dhRecbto></infProt></protNFe>)
    stub_request(:post, url).to_return(status: 200, body: response("NFeAutorizacao4", %(<retEnviNFe xmlns="#{NFE}"><cStat>104</cStat>#{protocol}</retEnviNFe>)))
    result = client.autorizar(signed_nfe)
    doc = Nokogiri::XML(result.xml)
    assert_equal NFE, doc.at_xpath("//*[local-name()='protNFe']").namespace.href
    signed = doc.at_xpath("//*[local-name()='infNFe']")
    digest = Base64.strict_encode64(OpenSSL::Digest::SHA1.digest(signed.canonicalize(Nokogiri::XML::XML_C14N_1_0)))
    assert_equal digest, doc.at_xpath("//*[local-name()='DigestValue']").text
  end

  def test_xml_enviado_validado_no_xsd_antes_de_enviar
    invalid = signed_nfe.sub("</NFe>", "<extra/></NFe>")
    assert_raises(Nfce::Schema::Invalid) { client.autorizar(invalid) }
    assert_not_requested(:post, AUTH_URL)
  end

  def test_status_production_uses_production_url_and_environment
    url = "https://nfce.svrs.rs.gov.br/ws/NfeStatusServico/NfeStatusServico4.asmx"
    stub_request(:post, url).to_return(status: 200, body: soap(%(<retConsStatServ xmlns="#{NFE}"><cStat>107</cStat><xMotivo>Operando</xMotivo></retConsStatServ>)))
    assert_equal :ok, client(ambiente: :producao).status_servico.status
    assert_requested(:post, url) { |req| req.body.include?("<tpAmb>1</tpAmb>") }
  end

  def test_soap_fault_vira_error
    fault = %(<soap:Envelope xmlns:soap="#{SOAP}"><soap:Body><soap:Fault><soap:Reason><soap:Text>Falha</soap:Text></soap:Reason></soap:Fault></soap:Body></soap:Envelope>)
    stub_request(:post, URL).to_return(status: 200, body: fault)
    result = client.status_servico
    assert_equal :error, result.status
    assert_equal 200, result.http_status
  end

  def test_non_xml_vira_error
    stub_request(:post, URL).to_return(status: 200, body: "not xml")
    assert_equal :error, client.status_servico.status
  end

  def test_tls_configuration_uses_ca_file_and_client_certificate
    http = Net::HTTP.new(URI(URL).host, 443)
    response = Struct.new(:code, :body).new("200", '<soap:Envelope xmlns:soap="http://www.w3.org/2003/05/soap-envelope"><soap:Body><retConsStatServ xmlns="http://www.portalfiscal.inf.br/nfe"><cStat>107</cStat></retConsStatServ></soap:Body></soap:Envelope>')
    instance = client(open_timeout: 3, read_timeout: 7)
    http.stub(:request, response) do
      instance.stub(:build_http, http) { assert_equal :ok, instance.status_servico.status }
    end
    assert http.use_ssl?
    assert_equal certificado.certificate, http.cert
    assert_equal certificado.key, http.key
    assert_equal Nfce::CA_FILE, http.ca_file
    assert_equal OpenSSL::SSL::VERIFY_PEER, http.verify_mode
    assert_equal 3, http.open_timeout
    assert_equal 7, http.read_timeout
    assert_equal 0, http.max_retries
  end

  def test_signed_xml_is_never_logged_on_transport_failure
    stub_request(:post, AUTH_URL).to_timeout
    stdout, stderr = capture_io { assert_equal :error, client.autorizar(signed_nfe).status }
    assert_empty stdout
    assert_empty stderr
  end

  def test_cancelar_justificativa_curta_levanta_argumenterror
    assert_raises(ArgumentError) do
      client.cancelar(chave: CHAVE, protocolo: "153260000000001", cnpj: "12345678000195", justificativa: "curta")
    end
    assert_not_requested(:post, EVENT_URL)
  end

  def test_inutilizar_563_e_256_viram_inutilized
    [256, 563].each do |code|
      body = response("NFeInutilizacao4", %(<retInutNFe xmlns="#{NFE}"><infInut><cStat>#{code}</cStat><xMotivo>Já inutilizado</xMotivo></infInut></retInutNFe>))
      stub_request(:post, INUT_URL).to_return(status: 200, body: body)
      result = client.inutilizar(cnpj: "12345678000195", serie: 1, numero_inicial: 1, numero_final: 2, justificativa: "Falha na sequencia", ano: 2026)
      assert_equal :inutilized, result.status
      assert_equal code, result.codigo
    end
  end

  def test_consultation_100_builds_nfe_proc_with_saved_xml
    nfe = signed_nfe
    chave = Nokogiri::XML(nfe).at_xpath("//*[local-name()='infNFe']")["Id"].delete_prefix("NFe")
    protocol = %(<protNFe><infProt><chNFe>#{chave}</chNFe><cStat>100</cStat><nProt>153260000000001</nProt><dhRecbto>2026-11-27T12:01:00-03:00</dhRecbto></infProt></protNFe>)
    stub_request(:post, CONSULT_URL).to_return(status: 200, body: response("NFeConsultaProtocolo4", %(<retConsSitNFe xmlns="#{NFE}"><cStat>100</cStat><chNFe>#{chave}</chNFe>#{protocol}</retConsSitNFe>)))
    result = client.consultar(chave, xml_enviado: nfe)
    assert_equal :authorized, result.status
    assert_equal "nfeProc", Nokogiri::XML(result.xml).root.name
    assert_includes result.xml, "<protNFe"
    assert_instance_of Time, result.autorizada_em
  end

  def test_101_consultation_is_canceled
    stub_request(:post, CONSULT_URL).to_return(status: 200, body: response("NFeConsultaProtocolo4", %(<retConsSitNFe xmlns="#{NFE}"><cStat>101</cStat><xMotivo>Cancelada</xMotivo></retConsSitNFe>)))
    assert_equal :canceled, client.consultar(CHAVE).status
  end

  def test_corpo_enviado_sem_espacos_entre_tags
    stubs = {
      URL => fixture("status_107"), AUTH_URL => fixture("autorizacao_100", chave: Nokogiri::XML(signed_nfe).at_xpath("//*[local-name()='infNFe']")["Id"].delete_prefix("NFe")),
      CONSULT_URL => fixture("consulta_217"), EVENT_URL => fixture("evento_135"), INUT_URL => fixture("inutilizacao_102")
    }
    stubs.each { |url, body| stub_request(:post, url).to_return(status: 200, body: body) }
    client.status_servico
    client.autorizar("#{signed_nfe}\n")
    client.consultar(CHAVE)
    client.cancelar(chave: CHAVE, protocolo: "153260000000001", cnpj: "12345678000195", justificativa: "Erro no pedido original")
    client.inutilizar(cnpj: "12345678000195", serie: 1, numero_inicial: 1, numero_final: 2, justificativa: "Falha na sequencia", ano: 2026)
    stubs.each_key do |url|
      assert_requested(:post, url) { |request| !request.body.match?(/>\s+</) && !request.body.include?("<?xml") }
    end
  end

  def test_production_routes_all_five_operations_to_svrs
    routes = {
      "https://nfce.svrs.rs.gov.br/ws/NfeStatusServico/NfeStatusServico4.asmx" => fixture("status_107"),
      "https://nfce.svrs.rs.gov.br/ws/NfeAutorizacao/NFeAutorizacao4.asmx" => fixture("autorizacao_100", chave: Nokogiri::XML(signed_nfe(ambiente: :producao)).at_xpath("//*[local-name()='infNFe']")["Id"].delete_prefix("NFe")),
      "https://nfce.svrs.rs.gov.br/ws/NfeConsulta/NfeConsulta4.asmx" => fixture("consulta_217"),
      "https://nfce.svrs.rs.gov.br/ws/recepcaoevento/recepcaoevento4.asmx" => fixture("evento_135"),
      "https://nfce.svrs.rs.gov.br/ws/nfeinutilizacao/nfeinutilizacao4.asmx" => fixture("inutilizacao_102")
    }
    routes.each { |url, body| stub_request(:post, url).to_return(status: 200, body: body.gsub("<tpAmb>2</tpAmb>", "<tpAmb>1</tpAmb>")) }
    production = client(ambiente: :producao)
    production.status_servico
    production.autorizar(signed_nfe(ambiente: :producao))
    production.consultar(CHAVE)
    production.cancelar(chave: CHAVE, protocolo: "153260000000001", cnpj: "12345678000195", justificativa: "Erro no pedido original")
    production.inutilizar(cnpj: "12345678000195", serie: 1, numero_inicial: 1, numero_final: 2, justificativa: "Falha na sequencia", ano: 2026)
    routes.each_key { |url| assert_requested(:post, url) { |request| request.body.include?("<tpAmb>1</tpAmb>") } }
  end

  def test_eof_ssl_and_refused_connection_are_retryable_errors
    [EOFError, OpenSSL::SSL::SSLError, Errno::ECONNREFUSED].each do |error_class|
      stub_request(:post, URL).to_raise(error_class.new("private transport detail"))
      result = client.status_servico
      assert_equal :error, result.status
      assert result.retryable?
      refute_includes result.motivo, "private transport detail"
    end
  end

  def test_unrelated_event_does_not_cancel_consulted_note
    protocol = %(<protNFe><infProt><cStat>100</cStat><nProt>153260000000001</nProt></infProt></protNFe>)
    event = %(<procEventoNFe><evento><infEvento><tpEvento>110110</tpEvento></infEvento></evento><retEvento><infEvento><cStat>135</cStat></infEvento></retEvento></procEventoNFe>)
    stub_request(:post, CONSULT_URL).to_return(status: 200, body: response("NFeConsultaProtocolo4", %(<retConsSitNFe xmlns="#{NFE}"><cStat>100</cStat>#{protocol}#{event}</retConsSitNFe>)))
    assert_equal :authorized, client.consultar(CHAVE).status
  end

  def test_rejected_legacy_cancellation_does_not_cancel_consulted_note
    protocol = %(<protNFe><infProt><cStat>100</cStat><nProt>153260000000001</nProt></infProt></protNFe>)
    canceled = %(<retCancNFe><infCanc><cStat>501</cStat></infCanc></retCancNFe>)
    stub_request(:post, CONSULT_URL).to_return(status: 200, body: response("NFeConsultaProtocolo4", %(<retConsSitNFe xmlns="#{NFE}"><cStat>100</cStat>#{protocol}#{canceled}</retConsSitNFe>)))
    assert_equal :authorized, client.consultar(CHAVE).status
  end

  def test_consulta_cancelada_usa_protocolo_do_retorno_e_xml_autossuficiente
    event = %(<procEventoNFe versao="1.00"><evento versao="1.00"><infEvento Id="ID110111#{CHAVE}01"><tpEvento>110111</tpEvento><detEvento><nProt>153260000000001</nProt></detEvento></infEvento></evento><retEvento versao="1.00"><infEvento><cStat>135</cStat><nProt>153260000000002</nProt></infEvento></retEvento></procEventoNFe>)
    body = response("NFeConsultaProtocolo4", %(<retConsSitNFe xmlns="#{NFE}" versao="4.00"><cStat>100</cStat>#{event}</retConsSitNFe>))
    stub_request(:post, CONSULT_URL).to_return(status: 200, body: body)
    result = client.consultar(CHAVE)
    assert_equal :canceled, result.status
    assert_equal "153260000000002", result.protocolo
    standalone = Nokogiri::XML(result.xml) { |config| config.strict.nonet }
    assert_equal NFE, standalone.root.namespace&.href
    assert_equal NFE, standalone.at_xpath("//*[local-name()='retEvento']")&.namespace&.href
  end

  def test_evento_nao_sobrepoe_cstat_de_erro_da_consulta
    event = %(<procEventoNFe><evento><infEvento><tpEvento>110111</tpEvento></infEvento></evento><retEvento><infEvento><cStat>135</cStat><nProt>153260000000002</nProt></infEvento></retEvento></procEventoNFe>)
    body = response("NFeConsultaProtocolo4", %(<retConsSitNFe xmlns="#{NFE}"><cStat>999</cStat>#{event}</retConsSitNFe>))
    stub_request(:post, CONSULT_URL).to_return(status: 200, body: body)
    assert_equal :error, client.consultar(CHAVE).status
  end

  def test_transport_errors_return_safe_result
    stub_request(:post, URL).to_timeout
    result = client.status_servico
    assert_equal :error, result.status
    assert result.retryable?
    refute_nil result.motivo
  end

  def test_http_500_vira_error
    stub_request(:post, URL).to_return(status: 500, body: "maintenance")
    result = client.status_servico
    assert_equal :error, result.status
    assert_equal 500, result.http_status
  end

  def test_html_de_manutencao_vira_error
    stub_request(:post, URL).to_return(status: 200, body: "<html>down</html>")
    assert_equal :error, client.status_servico.status
  end

  def fix_round_cancelar
    client.cancelar(chave: CHAVE, protocolo: "153260000000001", cnpj: "12345678000195", justificativa: "Erro no pedido original")
  end

  def fix_round_inutilizar
    client.inutilizar(cnpj: "12345678000195", serie: 1, numero_inicial: 1, numero_final: 2, justificativa: "Falha na sequencia", ano: 2026)
  end

  def test_econnaborted_vira_error_sem_expor_detalhes
    stub_request(:post, URL).to_raise(Errno::ECONNABORTED.new("detalhe privado"))
    result = client.status_servico
    assert_equal :error, result.status
    assert result.retryable?
    refute_includes result.motivo, "detalhe privado"
  end

  {
    autorizar: [AUTH_URL, "NFeAutorizacao4", "retEnviNFe"],
    cancelar: [EVENT_URL, "NFeRecepcaoEvento4", "retEnvEvento"],
    inutilizar: [INUT_URL, "NFeInutilizacao4", "retInutNFe"]
  }.each do |operation, (url, service, root)|
    [656, 225].each do |code|
      define_method("test_#{operation}_sem_resultado_preserva_codigo_do_lote_#{code}") do
        body = response(service, %(<#{root} xmlns="#{NFE}"><cStat>#{code}</cStat><xMotivo>Rejeicao do lote</xMotivo></#{root}>))
        stub_request(:post, url).to_return(status: 200, body: body)
        result = case operation
        when :autorizar then client.autorizar(signed_nfe)
        when :cancelar then fix_round_cancelar
        when :inutilizar then fix_round_inutilizar
        end
        assert_equal :error, result.status
        assert_equal code, result.codigo
        assert_equal "Rejeicao do lote", result.motivo
        assert_equal 200, result.http_status
        assert result.retryable?
        refute_nil result.request_xml
      end
    end
  end

  {
    autorizar: [AUTH_URL, "NFeAutorizacao4", "retEnviNFe", ["protNFe", "infProt"]],
    consultar: [CONSULT_URL, "NFeConsultaProtocolo4", "retConsSitNFe", []],
    cancelar: [EVENT_URL, "NFeRecepcaoEvento4", "retEnvEvento", ["retEvento", "infEvento"]],
    inutilizar: [INUT_URL, "NFeInutilizacao4", "retInutNFe", ["infInut"]],
    status: [URL, "NFeStatusServico4", "retConsStatServ", []]
  }.each do |operation, (url, service, root, wrappers)|
    [nil, "", "abc", "100extra", "10", "0100", " 100", "１００"].each_with_index do |code, index|
      define_method("test_#{operation}_cstat_invalido_#{index}_vira_error_sem_codigo_zero") do
        content = code.nil? ? "" : "<cStat>#{code}</cStat>"
        content += "<protNFe><infProt><cStat>100</cStat></infProt></protNFe>" if operation == :consultar
        wrappers.reverse_each { |tag| content = "<#{tag}>#{content}</#{tag}>" }
        stub_request(:post, url).to_return(status: 200, body: response(service, %(<#{root} xmlns="#{NFE}">#{content}</#{root}>)))
        result = case operation
        when :autorizar then client.autorizar(signed_nfe)
        when :consultar then client.consultar(CHAVE)
        when :cancelar then fix_round_cancelar
        when :inutilizar then fix_round_inutilizar
        when :status then client.status_servico
        end
        assert_equal :error, result.status
        assert_nil result.codigo
        assert result.retryable?
        assert_equal 200, result.http_status
      end
    end
  end

  def test_100_com_outra_chave_continua_error
    outra_chave = "53261112345678000195650010000000021123456780"
    stub_request(:post, AUTH_URL).to_return(status: 200, body: fixture("autorizacao_100", chave: outra_chave))
    result = client.autorizar(signed_nfe)
    assert_equal :error, result.status
    assert_equal "chave da resposta difere da enviada", result.motivo
    assert result.retryable?
  end

  def test_denegacao_com_outra_chave_continua_error
    nfe = signed_nfe
    outra_chave = "53261112345678000195650010000000021123456780"
    [110, 301, 302].each do |code|
      body = fixture("autorizacao_100", chave: outra_chave).sub("<cStat>100</cStat>", "<cStat>#{code}</cStat>")
      stub_request(:post, AUTH_URL).to_return(status: 200, body: body)

      result = client.autorizar(nfe)

      assert_equal :error, result.status, "cStat #{code} deve validar a chave da resposta"
      assert_equal "chave da resposta difere da enviada", result.motivo
    end
  end

  def test_539_com_outra_chave_no_infprot_vira_rejected
    outra_chave = "53261112345678000195650010000000021123456780"
    body = fixture("autorizacao_100", chave: outra_chave).sub("<cStat>100</cStat>", "<cStat>539</cStat>").sub("Autorizado o uso da NF-e", "Duplicidade de NF-e com diferença na Chave de Acesso")
    stub_request(:post, AUTH_URL).to_return(status: 200, body: body)

    result = client.autorizar(signed_nfe)

    assert_equal :rejected, result.status
    assert_equal 539, result.codigo
    refute result.retryable?
  end

  [217, 100].each do |code|
    [:raiz, :protocolo].each do |location|
      define_method("test_consultar_#{code}_chave_diferente_no_#{location}_vira_error") do
        outra_chave = "53261112345678000195650010000000021123456780"
        root_key = (location == :raiz) ? outra_chave : CHAVE
        protocol_key = (location == :protocolo) ? outra_chave : CHAVE
        protocol = %(<protNFe><infProt><chNFe>#{protocol_key}</chNFe><cStat>100</cStat><nProt>153260000000001</nProt></infProt></protNFe>)
        body = response("NFeConsultaProtocolo4", %(<retConsSitNFe xmlns="#{NFE}"><cStat>#{code}</cStat><chNFe>#{root_key}</chNFe>#{protocol}</retConsSitNFe>))
        stub_request(:post, CONSULT_URL).to_return(status: 200, body: body)
        result = client.consultar(CHAVE)
        assert_equal :error, result.status
        assert_equal "chave da resposta difere da enviada", result.motivo
        assert result.retryable?
      end
    end
  end

  def test_consultar_cancelamento_por_substituicao_110112
    event = %(<procEventoNFe><evento><infEvento><tpEvento>110112</tpEvento></infEvento></evento><retEvento><infEvento><cStat>135</cStat><nProt>153260000000002</nProt></infEvento></retEvento></procEventoNFe>)
    body = response("NFeConsultaProtocolo4", %(<retConsSitNFe xmlns="#{NFE}"><cStat>100</cStat><chNFe>#{CHAVE}</chNFe>#{event}</retConsSitNFe>))
    stub_request(:post, CONSULT_URL).to_return(status: 200, body: body)
    result = client.consultar(CHAVE)
    assert_equal :canceled, result.status
    assert_equal "153260000000002", result.protocolo
  end

  def test_cancelar_218_vira_duplicate_para_consultar
    body = response("NFeRecepcaoEvento4", %(<retEnvEvento xmlns="#{NFE}"><cStat>128</cStat><retEvento><infEvento><cStat>218</cStat><xMotivo>NF-e ja cancelada</xMotivo></infEvento></retEvento></retEnvEvento>))
    stub_request(:post, EVENT_URL).to_return(status: 200, body: body)
    result = fix_round_cancelar
    assert_equal :duplicate, result.status
    assert_equal 218, result.codigo
    refute result.retryable?
  end
end
