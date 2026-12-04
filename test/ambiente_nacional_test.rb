# frozen_string_literal: true

require_relative "test_helper"
require_relative "support/nfe_modelo_55"
require "base64"
require "zlib"

# NF-e recebidas: Distribuição DF-e e manifestação do destinatário no Ambiente Nacional.
class AmbienteNacionalTest < Minitest::Test
  include NfeModelo55

  NFE = "http://www.portalfiscal.inf.br/nfe"
  SOAP = "http://www.w3.org/2003/05/soap-envelope"
  DIST = "https://hom1.nfe.fazenda.gov.br/NFeDistribuicaoDFe/NFeDistribuicaoDFe.asmx"
  EVENTO = "https://hom1.nfe.fazenda.gov.br/NFeRecepcaoEvento4/NFeRecepcaoEvento4.asmx"
  DESTINATARIO_CNPJ = "12ABC34501DE35"

  def an(**kw) = Nfce::AmbienteNacional.new(certificado: certificado_teste, **kw)

  def chave = @chave ||= nfe.chave

  def zip(xml) = Base64.strict_encode64(Zlib.gzip(xml))

  def res_nfe(chave = self.chave)
    %(<resNFe xmlns="#{NFE}" versao="1.01"><chNFe>#{chave}</chNFe><CNPJ>12345678000195</CNPJ><xNome>Loja Teste</xNome>) +
      %(<IE>0730000100109</IE><dhEmi>2026-11-26T12:00:00-03:00</dhEmi><tpNF>1</tpNF><vNF>90.00</vNF>) +
      %(<dhRecbto>2026-11-26T12:01:00-03:00</dhRecbto><nProt>153260000000001</nProt><cSitNFe>1</cSitNFe></resNFe>)
  end

  def dist_response(cstat, motivo: "Documento localizado", docs: [], ult: "000000000000000", max: "000000000000000")
    lote = docs.empty? ? "" : "<loteDistDFeInt>#{docs.map { |nsu, schema, xml| %(<docZip NSU="#{nsu}" schema="#{schema}">#{zip(xml)}</docZip>) }.join}</loteDistDFeInt>"
    ret = %(<retDistDFeInt xmlns="#{NFE}" versao="1.01"><tpAmb>2</tpAmb><verAplic>1.7.6</verAplic><cStat>#{cstat}</cStat>) +
      %(<xMotivo>#{motivo}</xMotivo><dhResp>2026-12-03T10:00:00-03:00</dhResp><ultNSU>#{ult}</ultNSU><maxNSU>#{max}</maxNSU>#{lote}</retDistDFeInt>)
    %(<soap:Envelope xmlns:soap="#{SOAP}"><soap:Body><nfeDistDFeInteresseResponse xmlns="#{NFE}/wsdl/NFeDistribuicaoDFe">) +
      %(<nfeDistDFeInteresseResult>#{ret}</nfeDistDFeInteresseResult></nfeDistDFeInteresseResponse></soap:Body></soap:Envelope>)
  end

  def evento_response(cstat, tp_evento: "210210")
    %(<soap:Envelope xmlns:soap="#{SOAP}"><soap:Body><nfeResultMsg xmlns="#{NFE}/wsdl/NFeRecepcaoEvento4">) +
      %(<retEnvEvento xmlns="#{NFE}" versao="1.00"><idLote>1</idLote><tpAmb>2</tpAmb><verAplic>AN_1.0</verAplic><cOrgao>91</cOrgao>) +
      %(<cStat>128</cStat><xMotivo>Lote de evento processado</xMotivo><retEvento versao="1.00"><infEvento><tpAmb>2</tpAmb>) +
      %(<verAplic>AN_1.0</verAplic><cOrgao>91</cOrgao><cStat>#{cstat}</cStat><xMotivo>Evento registrado e vinculado a NF-e</xMotivo>) +
      %(<chNFe>#{chave}</chNFe><tpEvento>#{tp_evento}</tpEvento><nSeqEvento>1</nSeqEvento><nProt>891260000000001</nProt>) +
      %(</infEvento></retEvento></retEnvEvento></nfeResultMsg></soap:Body></soap:Envelope>)
  end

  # --- Distribuição por chave ---

  def test_por_chave_monta_o_pedido_valido_e_devolve_o_resumo
    stub = stub_request(:post, DIST).with do |request|
      body = Nokogiri::XML(request.body)
      wrapper = body.at_xpath("//*[local-name()='Body']/*")
      dist = Nokogiri::XML(body.at_xpath("//*[local-name()='distDFeInt']").to_xml)
      Nfce::Schema.validate!(dist.to_xml, :dist_dfe)
      request.headers["Content-Type"].include?(%(action="#{NFE}/wsdl/NFeDistribuicaoDFe/nfeDistDFeInteresse")) &&
        wrapper.name == "nfeDistDFeInteresse" && wrapper.namespace.href == "#{NFE}/wsdl/NFeDistribuicaoDFe" &&
        wrapper.element_children.map(&:name) == ["nfeDadosMsg"] &&
        dist.remove_namespaces!.root.element_children.map { [it.name, it.text.strip] } ==
          [["tpAmb", "2"], ["cUFAutor", "53"], ["CNPJ", DESTINATARIO_CNPJ], ["consChNFe", chave]] &&
        dist.at_xpath("//consChNFe/chNFe").text == chave
    end.to_return(status: 200, body: dist_response(138, docs: [["000000000000042", "resNFe_v1.01.xsd", res_nfe]]))

    resposta = an.por_chave(chave: chave, cnpj: DESTINATARIO_CNPJ)

    assert_requested stub
    assert_equal [:found, 138], [resposta.status, resposta.codigo]
    assert_equal 1, resposta.documentos.size
    documento = resposta.documentos.first
    assert_equal [42, :resumo, "resNFe_v1.01.xsd", chave], [documento.nsu, documento.tipo, documento.schema, documento.chave]
    assert_equal res_nfe, documento.xml
    assert_equal Encoding::UTF_8, documento.xml.encoding
    refute_includes documento.inspect, "Loja Teste"
  end

  def test_por_chave_depois_da_ciencia_traz_o_nfe_proc
    proc = nfe_proc
    stub_request(:post, DIST).to_return(status: 200, body: dist_response(138, docs: [["000000000000043", "procNFe_v4.00.xsd", proc]]))

    documento = an.por_chave(chave: chave, cnpj: DESTINATARIO_CNPJ).documentos.first

    assert_equal [:completa, chave], [documento.tipo, documento.chave]
    assert_equal proc, documento.xml
    assert_equal "Jogo de tabuleiro", Nokogiri::XML(documento.xml).remove_namespaces!.at_xpath("//det/prod/xProd").text
  end

  def test_por_chave_sem_nota_bloqueada_ou_recusada
    {
      [137, "Nenhum documento localizado"] => :none,
      [656, "Rejeicao: Consumo Indevido"] => :blocked,
      [640, "Rejeicao: CNPJ-Base do interessado difere"] => :rejected,
      [632, "Rejeicao: Solicitacao fora de prazo"] => :rejected
    }.each do |(cstat, motivo), status|
      stub_request(:post, DIST).to_return(status: 200, body: dist_response(cstat, motivo: motivo, ult: "000000000000007"))
      resposta = an.por_chave(chave: chave, cnpj: DESTINATARIO_CNPJ)
      assert_equal [status, cstat, motivo, []], [resposta.status, resposta.codigo, resposta.motivo, resposta.documentos]
      assert_equal 7, resposta.ultimo_nsu
      refute resposta.retryable?
    end
  end

  def test_falha_de_rede_e_http_sao_erro_que_pode_repetir
    stub_request(:post, DIST).to_timeout
    assert_equal :error, an.por_chave(chave: chave, cnpj: DESTINATARIO_CNPJ).status
    stub_request(:post, DIST).to_return(status: 500, body: "erro")
    resposta = an.por_chave(chave: chave, cnpj: DESTINATARIO_CNPJ)
    assert_equal [:error, 500], [resposta.status, resposta.http_status]
    assert resposta.retryable?
  end

  def test_soap_fault_traz_o_motivo_do_servidor
    fault = %(<soap:Envelope xmlns:soap="#{SOAP}"><soap:Body><soap:Fault><soap:Code><soap:Value>soap:Receiver</soap:Value></soap:Code>) +
      %(<soap:Reason><soap:Text xml:lang="pt">Server was unable to process request.  ---> Elemento inesperado</soap:Text></soap:Reason></soap:Fault></soap:Body></soap:Envelope>)
    stub_request(:post, DIST).to_return(status: 500, body: fault)
    resposta = an.por_chave(chave: chave, cnpj: DESTINATARIO_CNPJ)
    assert_equal [:error, 500, "HTTP 500: Server was unable to process request. ---> Elemento inesperado"],
      [resposta.status, resposta.http_status, resposta.motivo]
    stub_request(:post, DIST).to_return(status: 200, body: fault)
    assert_equal "Resposta SOAP inválida: Server was unable to process request. ---> Elemento inesperado", an.por_chave(chave: chave, cnpj: DESTINATARIO_CNPJ).motivo
  end

  def test_documento_invalido_ou_grande_demais_vira_erro
    grande = "<resNFe>#{"a" * (Nfce::AmbienteNacional::MAXIMO_DOCUMENTO + 1)}</resNFe>"
    [
      %(<docZip NSU="1" schema="resNFe_v1.01.xsd">não é base64</docZip>),
      %(<docZip NSU="1" schema="resNFe_v1.01.xsd">#{Base64.strict_encode64("sem gzip")}</docZip>),
      %(<docZip NSU="1" schema="x.xsd">#{zip("<outro/>")}</docZip>),
      %(<docZip NSU="1" schema="resNFe_v1.01.xsd">#{zip(grande)}</docZip>)
    ].each do |doc_zip|
      body = dist_response(138).sub("</maxNSU>", "</maxNSU><loteDistDFeInt>#{doc_zip}</loteDistDFeInt>")
      stub_request(:post, DIST).to_return(status: 200, body: body)
      assert_equal :error, an.por_chave(chave: chave, cnpj: DESTINATARIO_CNPJ).status
    end
  end

  def test_por_chave_recusa_chave_e_cnpj_invalidos_sem_enviar
    nfce = chave.sub(/\A(.{20})55/, '\165')
    assert_includes assert_raises(ArgumentError) { an.por_chave(chave: nfce, cnpj: DESTINATARIO_CNPJ) }.message, "modelo 55"
    assert_raises(ArgumentError) { an.por_chave(chave: "123", cnpj: DESTINATARIO_CNPJ) }
    assert_raises(ArgumentError) { an.por_chave(chave: chave, cnpj: "12.345.678/0001-95") }
    assert_raises(ArgumentError) { Nfce::AmbienteNacional.new(certificado: certificado_teste, ambiente: :teste) }
  end

  def test_chave_com_cnpj_alfanumerico_do_emitente
    alfanumerica = chave[0, 6] + "12ABC34501DE" + chave[18..]
    stub = stub_request(:post, DIST).with { |request| request.body.include?("<chNFe>#{alfanumerica}</chNFe>") }
      .to_return(status: 200, body: dist_response(137))
    assert_equal :none, an.por_chave(chave: alfanumerica, cnpj: DESTINATARIO_CNPJ).status
    assert_requested stub

    stub_request(:post, EVENTO).with { |request| request.body.include?("ID210210#{alfanumerica}01") }
      .to_return(status: 200, body: evento_response(135).sub(chave, alfanumerica))
    assert_equal :registered, an.manifestar(tipo: :ciencia, chave: alfanumerica, cnpj: DESTINATARIO_CNPJ).status
    assert_raises(ArgumentError) { an.por_chave(chave: "53261A" + chave[6..], cnpj: DESTINATARIO_CNPJ) }
  end

  # --- Distribuição por NSU ---

  def test_por_nsu_segue_o_ultimo_nsu_e_traz_varios_documentos
    stub_request(:post, DIST).with { |request| request.body.include?("<distNSU><ultNSU>000000000000041</ultNSU></distNSU>") }
      .to_return(status: 200, body: dist_response(138, ult: "000000000000043", max: "000000000000050", docs: [
        ["000000000000042", "resNFe_v1.01.xsd", res_nfe],
        ["000000000000043", "procNFe_v4.00.xsd", nfe_proc]
      ]))

    resposta = an.por_nsu(ultimo_nsu: 41, cnpj: DESTINATARIO_CNPJ)

    assert_equal [43, 50], [resposta.ultimo_nsu, resposta.maximo_nsu]
    assert_equal [[42, :resumo], [43, :completa]], resposta.documentos.map { [it.nsu, it.tipo] }
    assert_raises(ArgumentError) { an.por_nsu(ultimo_nsu: -1, cnpj: DESTINATARIO_CNPJ) }
    assert_raises(ArgumentError) { an.por_nsu(ultimo_nsu: "41", cnpj: DESTINATARIO_CNPJ) }
  end

  def test_producao_usa_os_enderecos_do_ambiente_nacional
    stub = stub_request(:post, "https://www1.nfe.fazenda.gov.br/NFeDistribuicaoDFe/NFeDistribuicaoDFe.asmx")
      .with { |request| request.body.include?("<tpAmb>1</tpAmb>") }
      .to_return(status: 200, body: dist_response(137))
    assert_equal :none, an(ambiente: :producao).por_nsu(ultimo_nsu: 0, cnpj: DESTINATARIO_CNPJ).status
    assert_requested stub
  end

  # --- Manifestação ---

  def test_ciencia_da_operacao_vai_ao_ambiente_nacional
    stub = stub_request(:post, EVENTO).with do |request|
      body = Nokogiri::XML(request.body).remove_namespaces!
      info = body.at_xpath("//infEvento")
      info["Id"] == "ID210210#{chave}01" &&
        %w[cOrgao tpAmb CNPJ chNFe tpEvento nSeqEvento].map { info.at_xpath(it).text } == ["91", "2", DESTINATARIO_CNPJ, chave, "210210", "1"] &&
        body.at_xpath("//detEvento").element_children.map { [it.name, it.text] } == [["descEvento", "Ciencia da Operacao"]] &&
        body.at_xpath("//Signature")
    end.to_return(status: 200, body: evento_response(135))

    result = an.manifestar(tipo: :ciencia, chave: chave, cnpj: DESTINATARIO_CNPJ, quando: Time.new(2026, 12, 3, 10, 0, 0, "-03:00"))

    assert_requested stub
    assert_equal [:registered, 135, "891260000000001"], [result.status, result.codigo, result.protocolo]
    proc = Nokogiri::XML(result.xml)
    assert_equal "procEventoNFe", proc.root.name
    assert_equal "210210", proc.at_xpath("//*[local-name()='evento']//*[local-name()='tpEvento']").text
  end

  def test_manifestacao_duplicada_recusada_ou_de_outra_chave
    {573 => :duplicate, 650 => :rejected, 596 => :rejected}.each do |cstat, status|
      stub_request(:post, EVENTO).to_return(status: 200, body: evento_response(cstat))
      assert_equal status, an.manifestar(tipo: :ciencia, chave: chave, cnpj: DESTINATARIO_CNPJ).status
    end
    stub_request(:post, EVENTO).to_return(status: 200, body: evento_response(135).sub(chave, chave.sub(/\d\z/) { ((it.to_i + 1) % 10).to_s }))
    result = an.manifestar(tipo: :ciencia, chave: chave, cnpj: DESTINATARIO_CNPJ)
    assert_equal :error, result.status
    assert_includes result.motivo, "chave da resposta"
  end

  def test_os_quatro_eventos_validam_no_xsd_com_a_justificativa_certa
    quando = Time.new(2026, 12, 3, 10, 0, 0, "-03:00")
    {
      confirmacao: [nil, "210200", "Confirmacao da Operacao"],
      ciencia: [nil, "210210", "Ciencia da Operacao"],
      desconhecimento: ["Mercadoria nunca encomendada", "210220", "Desconhecimento da Operacao"],
      nao_realizada: ["Pedido cancelado antes da entrega", "210240", "Operacao nao Realizada"]
    }.each do |tipo, (justificativa, codigo, descricao)|
      xml = Nfce::Signer.new(certificado_teste).sign(Nfce::Evento.manifestacao(tipo: tipo, chave: chave, cnpj: DESTINATARIO_CNPJ,
        justificativa: justificativa, quando: quando, ambiente: :homologacao), node: "infEvento")
      Nfce::Schema.validate!(xml, :env_evento)
      det = Nfce::Soap.find(Nokogiri::XML(xml), "detEvento")
      Nfce::Schema.validate!(Nfce::Soap.fragment(det), :"evento_#{codigo}")
      assert_equal [descricao, justificativa].compact, det.element_children.map(&:text), tipo
    end
    Nfce::Schema.validate!(Nfce::Evento.manifestacao(tipo: :desconhecimento, chave: chave, cnpj: DESTINATARIO_CNPJ, quando: quando,
      ambiente: :homologacao).then { Nfce::Soap.fragment(Nfce::Soap.find(Nokogiri::XML(it), "detEvento")) }, :evento_210220)
  end

  def test_manifestacao_recusa_antes_de_enviar
    base = {chave: chave, cnpj: DESTINATARIO_CNPJ, quando: Time.now, ambiente: :homologacao}
    {
      {tipo: :nao_realizada} => "Justificativa obrigatória",
      {tipo: :ciencia, justificativa: "Mercadoria nunca encomendada"} => "não leva justificativa",
      {tipo: :nao_realizada, justificativa: "curta"} => "de 15 a 255",
      {tipo: :nao_realizada, justificativa: "Pedido cancelado 🙂 na loja"} => "caracteres não permitidos",
      {tipo: :aceite} => "Manifestação desconhecida",
      {tipo: :ciencia, chave: chave.sub(/\A(.{20})55/, '\165')} => "modelo 55"
    }.each do |kw, message|
      assert_includes assert_raises(ArgumentError) { Nfce::Evento.manifestacao(**base.merge(kw)) }.message, message
    end
  end

  # --- TLS ---

  def test_ca_do_ambiente_nacional_verifica_a_cadeia_publica_sem_rede
    certificados = File.read(Nfce::AmbienteNacional::CA_FILE).scan(/-----BEGIN CERTIFICATE-----.*?-----END CERTIFICATE-----/m)
      .map { OpenSSL::X509::Certificate.new(it) }
    assert_equal ["AC SERPRO AR46 OV TLS CA 2025", "GlobalSign Root R46"], certificados.map { it.subject.to_a.assoc("CN")[1] }

    leaf = OpenSSL::X509::Certificate.new(File.read(File.expand_path("fixtures/an_homologacao_leaf.pem", __dir__)))
    store = OpenSSL::X509::Store.new
    store.add_file(Nfce::AmbienteNacional::CA_FILE)
    store.time = Time.utc(2026, 12, 3, 12)
    store.purpose = OpenSSL::X509::PURPOSE_SSL_SERVER
    assert store.verify(leaf), store.error_string
    assert OpenSSL::SSL.verify_certificate_identity(leaf, "hom1.nfe.fazenda.gov.br")

    icp = OpenSSL::X509::Store.new
    icp.add_file(Nfce::CA_FILE)
    icp.time = Time.utc(2026, 12, 3, 12)
    refute icp.verify(leaf), "a cadeia da SVRS não deve servir para o Ambiente Nacional"
  end

  def test_cliente_do_ambiente_nacional_usa_a_ca_propria
    http = Net::HTTP.new("hom1.nfe.fazenda.gov.br", 443)
    stub_request(:post, DIST).to_return(status: 200, body: dist_response(137))
    client = an
    client.stub(:build_http, http) { client.por_chave(chave: chave, cnpj: DESTINATARIO_CNPJ) }
    assert_equal Nfce::AmbienteNacional::CA_FILE, http.ca_file
    assert_equal OpenSSL::SSL::VERIFY_PEER, http.verify_mode
  end
end
