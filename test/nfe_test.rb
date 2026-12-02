# frozen_string_literal: true

require_relative "test_helper"
require_relative "support/nfe_modelo_55"
require "pdf-reader"
require "stringio"

# NF-e modelo 55: nota, cliente SVRS da NF-e, carta de correção, inutilização e DANFE A4.
class NfeTest < Minitest::Test
  include NfeModelo55

  NFE = "http://www.portalfiscal.inf.br/nfe"
  SOAP = "http://www.w3.org/2003/05/soap-envelope"
  HOST = "https://nfe-homologacao.svrs.rs.gov.br/ws"

  def xml(nota = nfe)
    doc = Nokogiri::XML(Nfce::Soap.compact(nfe_assinada(nota)))
    Nfce::Schema.validate!(doc.to_xml, :nfe)
    doc.remove_namespaces!
  end

  def rejeita(texto, **kw)
    error = assert_raises(Nfce::Nota::Invalid) { nfe(**kw) }
    assert_includes error.erros.join("\n"), texto
  end

  def destinatario(**kw) = DESTINATARIO.merge(kw)

  def client(**kw) = Nfce::Client.new(certificado: certificado_teste, modelo: 55, **kw)

  def response(service, inner)
    %(<soap:Envelope xmlns:soap="#{SOAP}"><soap:Body><nfeResultMsg xmlns="#{NFE}/wsdl/#{service}">#{inner}</nfeResultMsg></soap:Body></soap:Envelope>)
  end

  # --- nota ---

  # Na SVRS de homologação, a NF-e sem os grupos recebe a rejeição 745 (NF-e sem grupo do PIS); a NFC-e segue sem eles.
  def test_nfe_leva_pis_e_cofins_cst_49_e_nfce_nao
    doc = xml
    doc.xpath("//det").each do |det|
      assert_equal %w[49 0.00 0.0000 0.00], det.xpath("imposto/PIS/PISOutr/*").map(&:text)
      assert_equal %w[49 0.00 0.0000 0.00], det.xpath("imposto/COFINS/COFINSOutr/*").map(&:text)
    end
    nfce = Nfce::Nota.new(**dados_nfe(modelo: 65, destinatario: nil, consumidor_final: true))
    assert_empty Nokogiri::XML(nfce.to_xml).remove_namespaces!.xpath("//PIS | //COFINS")
  end

  def test_nfe_assinada_valida_no_xsd_sem_qr_code
    nota = nfe
    doc = xml(nota)
    assert_equal "55", nota.chave[20, 2]
    {mod: "55", tpImp: "1", indFinal: "0", indPres: "1", idDest: "1", cMunFG: "5300108", finNFe: "1", tpNF: "1"}.each do |tag, valor|
      assert_equal valor, doc.at_xpath("//ide/#{tag}").text, tag
    end
    assert_nil doc.at_xpath("//infNFeSupl")
    assert_equal "9", doc.at_xpath("//transp/modFrete").text
  end

  def test_destinatario_com_cnpj_alfanumerico_endereco_ie_e_email
    dest = xml.at_xpath("//dest")
    assert_equal %w[CNPJ xNome enderDest indIEDest IE email], dest.element_children.map(&:name)
    assert_equal "12ABC34501DE35", dest.at_xpath("CNPJ").text
    assert_equal "NF-E EMITIDA EM AMBIENTE DE HOMOLOGACAO - SEM VALOR FISCAL", dest.at_xpath("xNome").text
    assert_equal %w[SCS\ Quadra\ 2 S/N Bloco\ C Asa\ Sul 5300108 BRASILIA DF 70302000 1058 BRASIL 6133334444],
      dest.at_xpath("enderDest").element_children.map(&:text)
    assert_equal %w[1 0730000100109 compras@example.org], %w[indIEDest IE email].map { dest.at_xpath(it).text }
  end

  def test_producao_leva_o_nome_do_destinatario_e_nao_troca_o_produto
    doc = Nokogiri::XML(nfe(ambiente: :producao).to_xml).remove_namespaces!
    assert_equal "Ludoteca Exemplo Ltda", doc.at_xpath("//dest/xNome").text
    assert_equal "Jogo de tabuleiro", xml.at_xpath("//det[1]/prod/xProd").text
  end

  def test_destinatario_isento_ou_nao_contribuinte_sem_ie
    doc = xml(nfe(destinatario: destinatario(indicador_ie: :isento, ie: nil)))
    assert_equal "2", doc.at_xpath("//dest/indIEDest").text
    assert_nil doc.at_xpath("//dest/IE")

    doc = xml(nfe(destinatario: destinatario(indicador_ie: :nao_contribuinte, ie: nil, documento: "529.982.247-25"),
      consumidor_final: true, presenca: :internet))
    assert_equal "52998224725", doc.at_xpath("//dest/CPF").text
    assert_equal "9", doc.at_xpath("//dest/indIEDest").text
    assert_equal %w[1 2], %w[indFinal indPres].map { doc.at_xpath("//ide/#{it}").text }
  end

  def test_recusas_do_destinatario
    rejeita("Destinatário obrigatório na NF-e", destinatario: nil)
    rejeita("CNPJ do destinatário inválido", destinatario: destinatario(documento: "12ABC34501DE36"))
    rejeita("CPF do destinatário inválido", destinatario: destinatario(documento: "12345678901"))
    rejeita("Destinatário fora do DF", destinatario: destinatario(municipio_ibge: "3550308", uf: "SP"))
    rejeita("Destinatário fora do DF", destinatario: destinatario(uf: "GO"))
    rejeita("Inscrição estadual do destinatário inválida", destinatario: destinatario(ie: "0730000100100"))
    rejeita("Inscrição estadual só vai com destinatário contribuinte", destinatario: destinatario(indicador_ie: :isento))
    rejeita("Indicador da IE do destinatário inválido", destinatario: destinatario(indicador_ie: "1"))
    rejeita("Destinatário não contribuinte exige consumidor final",
      destinatario: destinatario(indicador_ie: :nao_contribuinte, ie: nil), consumidor_final: false)
    rejeita("Email do destinatário inválido", destinatario: destinatario(email: "compras"))
    rejeita("CEP do destinatário deve ter 8 dígitos", destinatario: destinatario(cep: "7030"))
    rejeita("Logradouro do destinatário deve ter de 2 a 60 caracteres", destinatario: destinatario(logradouro: ""))
    rejeita("Comprador é só da NFC-e", comprador: {cpf: "52998224725"})
    rejeita("Presença inválida", presenca: :loja)
  end

  def test_nfce_nao_aceita_campos_da_nfe
    nfce = dados_nfe.except(:destinatario, :consumidor_final).merge(modelo: 65)
    assert_includes assert_raises(Nfce::Nota::Invalid) { Nfce::Nota.new(**nfce, destinatario: DESTINATARIO) }.message,
      "Destinatário completo só na NF-e"
    assert_includes assert_raises(Nfce::Nota::Invalid) { Nfce::Nota.new(**nfce, presenca: :internet) }.message,
      "Presença deve ser presencial na NFC-e"
    assert_includes assert_raises(Nfce::Nota::Invalid) { Nfce::Nota.new(**dados_nfe(modelo: 57)) }.message,
      "Modelo deve ser 55 (NF-e) ou 65 (NFC-e)"
  end

  def test_nfe_acima_de_dez_mil_nao_pede_cpf_de_comprador
    nota = nfe(itens: [item_nfe(valor_unitario: "10000")], pagamentos: [{forma: :pix, valor: "10000"}])
    assert_equal BigDecimal(10000), nota.totais[:v_nf]
  end

  # --- cliente ---

  def test_enderecos_da_nfe_na_svrs
    {homologacao: "nfe-homologacao.svrs.rs.gov.br", producao: "nfe.svrs.rs.gov.br"}.each do |ambiente, host|
      assert_equal({autorizacao: "https://#{host}/ws/NfeAutorizacao/NFeAutorizacao4.asmx",
        ret_autorizacao: "https://#{host}/ws/NfeRetAutorizacao/NFeRetAutorizacao4.asmx",
        consulta: "https://#{host}/ws/NfeConsulta/NfeConsulta4.asmx",
        status: "https://#{host}/ws/NfeStatusServico/NfeStatusServico4.asmx",
        evento: "https://#{host}/ws/recepcaoevento/recepcaoevento4.asmx",
        inutilizacao: "https://#{host}/ws/nfeinutilizacao/nfeinutilizacao4.asmx"},
        Nfce::Client::ENDPOINTS_NFE.fetch(ambiente).transform_values(&:last))
    end
    assert_same Nfce::Client::ENDPOINTS_NFCE, Nfce::Client::ENDPOINTS
    assert_raises(ArgumentError) { Nfce::Client.new(certificado: certificado_teste, modelo: 57) }
  end

  def test_autorizar_nfe_sem_qr_code_no_host_da_nfe
    nota = nfe
    body = File.read(File.expand_path("fixtures/svrs/autorizacao_100.xml", __dir__)).gsub("{{CHAVE}}", nota.chave)
    stub_request(:post, "#{HOST}/NfeAutorizacao/NFeAutorizacao4.asmx").to_return(status: 200, body: body)

    result = client.autorizar(nfe_assinada(nota))

    assert_equal :authorized, result.status
    assert_equal "nfeProc", Nokogiri::XML(result.xml).root.name
    assert_raises(ArgumentError, "NF-e no cliente da NFC-e, sem QR Code") { Nfce::Client.new(certificado: certificado_teste).autorizar(nfe_assinada(nota)) }
    nfce = Nfce::Nota.new(**dados_nfe.except(:destinatario, :consumidor_final).merge(modelo: 65))
    error = assert_raises(ArgumentError) { client.autorizar(Nfce::QrCode.anexar(nfe_assinada(nfce), ambiente: :homologacao)) }
    assert_includes error.message, "modelo 55"
  end

  def test_carta_de_correcao_registrada
    chave = nfe.chave
    stub = stub_request(:post, "#{HOST}/recepcaoevento/recepcaoevento4.asmx").with do |request|
      body = Nokogiri::XML(request.body).remove_namespaces!
      body.at_xpath("//infEvento")["Id"] == "ID110110#{chave}02" && body.at_xpath("//tpEvento").text == "110110" &&
        body.at_xpath("//nSeqEvento").text == "2" && body.at_xpath("//xCorrecao").text == "Bairro do destinatário: Asa Norte"
    end.to_return(status: 200, body: response("NFeRecepcaoEvento4", %(<retEnvEvento xmlns="#{NFE}" versao="1.00"><cStat>128</cStat><retEvento versao="1.00"><infEvento><cStat>135</cStat><xMotivo>Evento registrado e vinculado a NF-e</xMotivo><chNFe>#{chave}</chNFe><tpEvento>110110</tpEvento><nSeqEvento>2</nSeqEvento><nProt>153260000000009</nProt></infEvento></retEvento></retEnvEvento>)))

    result = client.corrigir(chave: chave, cnpj: "12345678000195", correcao: " Bairro do destinatário:  Asa Norte ",
      sequencia: 2, quando: Time.new(2026, 11, 26, 13, 0, 0, "-03:00"))

    assert_requested stub
    assert_equal :corrected, result.status
    assert_equal "153260000000009", result.protocolo
    proc = Nokogiri::XML(result.xml)
    assert_equal "procEventoNFe", proc.root.name
    assert_equal Nfce::Evento::CONDICAO_USO_CCE, proc.at_xpath("//*[local-name()='xCondUso']").text
  end

  def test_carta_de_correcao_duplicada_ou_recusada
    {573 => :duplicate, 594 => :rejected}.each do |code, status|
      stub_request(:post, "#{HOST}/recepcaoevento/recepcaoevento4.asmx").to_return(status: 200,
        body: response("NFeRecepcaoEvento4", %(<retEnvEvento xmlns="#{NFE}"><cStat>128</cStat><retEvento><infEvento><cStat>#{code}</cStat><xMotivo>x</xMotivo></infEvento></retEvento></retEnvEvento>)))
      assert_equal status, client.corrigir(chave: nfe.chave, cnpj: "12345678000195", correcao: "Correção do complemento", sequencia: 1).status
    end
  end

  def test_carta_de_correcao_recusa_antes_de_enviar
    chave = nfe.chave
    {{correcao: "curta"} => "Correção deve ter de 15 a 1000 caracteres",
     {sequencia: 21} => "Sequência da carta de correção deve ir de 1 a 20",
     {sequencia: "1"} => "Sequência da carta de correção deve ir de 1 a 20",
     {chave: chave.sub(/\A(.{20})55/, '\165')} => "carta de correção só para NF-e"}.each do |kw, message|
      args = {chave: chave, cnpj: "12345678000195", correcao: "Correção do complemento", sequencia: 1}.merge(kw)
      assert_includes assert_raises(ArgumentError) { client.corrigir(**args) }.message, message
    end
    error = assert_raises(ArgumentError) do
      Nfce::Client.new(certificado: certificado_teste).corrigir(chave: chave, cnpj: "12345678000195",
        correcao: "Correção do complemento", sequencia: 1)
    end
    assert_includes error.message, "só existe na NF-e"
  end

  def test_inutilizacao_da_nfe_leva_o_modelo_55
    doc = Nokogiri::XML(Nfce::Inutilizacao.xml(cnpj: "12345678000195", serie: 1, numero_inicial: 3, numero_final: 4,
      justificativa: "Falha na sequencia", ano: 2026, ambiente: :homologacao, modelo: 55)).remove_namespaces!
    assert_equal "ID53261234567800019555001000000003000000004", doc.at_xpath("//infInut")["Id"]
    assert_equal "55", doc.at_xpath("//mod").text

    stub = stub_request(:post, "#{HOST}/nfeinutilizacao/nfeinutilizacao4.asmx")
      .with { |request| request.body.include?("<mod>55</mod>") }
      .to_return(status: 200, body: response("NFeInutilizacao4", %(<retInutNFe xmlns="#{NFE}"><infInut><cStat>102</cStat><xMotivo>Inutilizado</xMotivo></infInut></retInutNFe>)))
    result = client.inutilizar(cnpj: "12345678000195", serie: 1, numero_inicial: 3, numero_final: 4,
      justificativa: "Falha na sequencia", ano: 2026)
    assert_requested stub
    assert_equal :inutilized, result.status
  end

  # --- DANFE ---

  def test_danfe_a4_com_os_dados_da_nota
    pdf = Nfce::Danfe.new(nfe_proc).render
    leitor = PDF::Reader.new(StringIO.new(pdf))
    assert_equal 1, leitor.pages.size
    assert_equal [595.28, 841.89], leitor.pages.first.attributes[:MediaBox].last(2).map { it.round(2) }
    texto = leitor.pages.first.text.gsub(/\s+/, " ")
    ["DANFE", "Nº 000.000.001", "SÉRIE 001", "FOLHA 1/1", nfe.chave.scan(/\d{4}/).join(" "),
      "153260000000001 - 26/11/2026 12:01:00", "12.ABC.345/01DE-35", "Jogo de tabuleiro", "Cerveja artesanal",
      "9-Sem Ocorrência de Transporte", "90,00", "NF-e EMITIDA EM AMBIENTE DE HOMOLOGAÇÃO - SEM VALOR FISCAL"].each do |trecho|
      assert_includes texto, trecho
    end
  end

  def test_danfe_continua_os_itens_nas_folhas_seguintes
    itens = (1..70).map { |i| item_nfe(codigo: "P#{i}", descricao: "Produto número #{i} com descrição longa para ocupar duas linhas na tabela") }
    pdf = Nfce::Danfe.new(nfe_proc(nfe(itens: itens, pagamentos: [{forma: :pix, valor: "1400"}]))).render
    paginas = PDF::Reader.new(StringIO.new(pdf)).pages.map { it.text.gsub(/\s+/, " ") }
    assert_operator paginas.size, :>, 1
    paginas.each_with_index { |texto, i| assert_includes texto, "FOLHA #{i + 1}/#{paginas.size}" }
    codigos = paginas.join(" ").scan(/\bP(\d+)\b/).flatten.map(&:to_i)
    assert_equal (1..70).to_a, codigos.uniq.sort
    assert_includes paginas.first, "DADOS ADICIONAIS"
    refute_includes paginas.last, "RECEBEMOS DE"
  end

  def test_danfe_so_para_nfe_autorizada
    assert_includes assert_raises(Nfce::Error) { Nfce::Danfe.new(nfe_proc(cstat: "110")) }.message, "não autorizada"
    nfce = File.read(File.expand_path("fixtures/nfeproc_autorizada.xml", __dir__))
    assert_includes assert_raises(Nfce::Error) { Nfce::Danfe.new(nfce) }.message, "modelo 55"
  end

  def test_codigo_de_barras_code_128c
    assert_equal 107, Nfce::CodigoBarras::LARGURAS.size
    assert_equal 106, Nfce::CodigoBarras::LARGURAS.first(106).uniq.size
    assert Nfce::CodigoBarras::LARGURAS.first(106).all? { it.chars.sum(&:to_i) == 11 }
    assert_equal [105, 12, 34, 56, 44, 106], Nfce::CodigoBarras.simbolos("123456")
    assert_equal 10 + 11 * 24 + 13 + 10, Nfce::CodigoBarras.modulos(nfe.chave)
    assert_raises(Nfce::Error) { Nfce::CodigoBarras.simbolos("123") }
  end
end
