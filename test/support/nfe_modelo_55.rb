# frozen_string_literal: true

# A NF-e modelo 55 de venda dentro do DF, assinada com o certificado de teste, e o nfeProc com um protocolo fictício.
module NfeModelo55
  DESTINATARIO = {documento: "12.ABC.345/01DE-35", nome: "Ludoteca Exemplo Ltda", indicador_ie: :contribuinte,
                  ie: "0730000100109", email: "compras@example.org", logradouro: "SCS Quadra 2", numero: "S/N",
                  complemento: "Bloco C", bairro: "Asa Sul", municipio_ibge: "5300108", uf: "DF", cep: "70.302-000",
                  telefone: "6133334444"}.freeze

  def dados_nfe(**kw)
    {modelo: 55, ambiente: :homologacao,
     emitente: {cnpj: "12345678000195", ie: "0730000100109", razao_social: "Loja Teste", nome_fantasia: "Loja",
                logradouro: "Rua Um", numero: "1", complemento: "Sala 2", bairro: "Centro", cep: "70000000",
                telefone: "6133334444"},
     serie: 1, numero: 1, emitida_em: Time.new(2026, 11, 26, 12, 0, 0, "-03:00"), codigo_numerico: "12345678",
     itens: [item_nfe, item_nfe(codigo: "2", descricao: "Cerveja artesanal", ncm: "22030000", csosn: "500",
       cfop: "5405", cest: "0302100", quantidade: "6", valor_unitario: "12.50", desconto: "5.00")],
     pagamentos: [{forma: :pix, valor: "90.00"}], destinatario: DESTINATARIO.dup, consumidor_final: false,
     resp_tec: {cnpj: "12345678000195", contato: "Suporte", email: "suporte@example.org", fone: "6133334444"}}.merge(kw)
  end

  def item_nfe(**kw)
    {codigo: "1", descricao: "Jogo de tabuleiro", ncm: "95049090", cfop: "5102", csosn: "102", unidade: "UN",
     quantidade: "1", valor_unitario: "20.00", desconto: "0"}.merge(kw)
  end

  def nfe(**kw) = Nfce::Nota.new(**dados_nfe(**kw))

  def certificado_teste
    @certificado_teste ||= Nfce::Certificado.new(pfx: NfceTestCertificate.pfx, senha: "teste")
  end

  def nfe_assinada(nota = nfe) = Nfce::Signer.new(certificado_teste).sign(nota.to_xml, node: "infNFe")

  def nfe_proc(nota = nfe, cstat: "100")
    %(<nfeProc xmlns="http://www.portalfiscal.inf.br/nfe" versao="4.00">#{Nfce::Soap.compact(nfe_assinada(nota))}) +
      %(<protNFe versao="4.00"><infProt><tpAmb>2</tpAmb><verAplic>SVRS20261127</verAplic><chNFe>#{nota.chave}</chNFe>) +
      %(<dhRecbto>2026-11-26T12:01:00-03:00</dhRecbto><nProt>153260000000001</nProt><digVal>AAAA</digVal>) +
      %(<cStat>#{cstat}</cStat><xMotivo>Autorizado o uso da NF-e</xMotivo></infProt></protNFe></nfeProc>)
  end
end
