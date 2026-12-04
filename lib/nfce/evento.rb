# frozen_string_literal: true

require "nokogiri"
require "time"
require_relative "soap"

module Nfce
  module Evento
    CANCELAMENTO = "110111"
    CARTA_CORRECAO = "110110"
    # Texto fixo do e110110_v1.00.xsd (Evento CCe v1.01); o schema só aceita esta frase ou a mesma sem acentos.
    CONDICAO_USO_CCE = "A Carta de Correção é disciplinada pelo § 1º-A do art. 7º do Convênio S/N, de 15 de dezembro " \
      "de 1970 e pode ser utilizada para regularização de erro ocorrido na emissão de documento fiscal, desde que o erro " \
      "não esteja relacionado com: I - as variáveis que determinam o valor do imposto tais como: base de cálculo, " \
      "alíquota, diferença de preço, quantidade, valor da operação ou da prestação; II - a correção de dados " \
      "cadastrais que implique mudança do remetente ou do destinatário; III - a data de emissão ou de saída."
    MAXIMO_CORRECOES = 20
    # Manifestação do destinatário (Pacote Evento Manifesta Destinatário v1.01): recebida pelo Ambiente Nacional
    # (cOrgao 91), sempre com nSeqEvento 1. A ciência libera o XML completo na Distribuição DF-e (NT 2014.002).
    MANIFESTACOES = {
      confirmacao: ["210200", "Confirmacao da Operacao"],
      ciencia: ["210210", "Ciencia da Operacao"],
      desconhecimento: ["210220", "Desconhecimento da Operacao"],
      nao_realizada: ["210240", "Operacao nao Realizada"]
    }.transform_values(&:freeze).freeze
    AMBIENTE_NACIONAL = "91"

    def self.cancelamento(chave:, protocolo:, cnpj:, justificativa:, quando:, ambiente:)
      just = texto(justificativa)
      raise ArgumentError, "Justificativa deve ter de 15 a 255 caracteres" unless just.length.between?(15, 255)

      envelope(tipo: CANCELAMENTO, sequencia: 1, chave: chave, cnpj: cnpj, quando: quando, ambiente: ambiente) do |xml|
        xml.descEvento "Cancelamento"
        xml.nProt protocolo
        xml.xJust just
      end
    end

    # Carta de correção eletrônica (só NF-e modelo 55). A sequência começa em 1 e cresce a cada carta da mesma nota;
    # a carta nova substitui as anteriores, então o texto deve trazer todas as correções.
    def self.carta_correcao(chave:, cnpj:, correcao:, sequencia:, quando:, ambiente:)
      texto_correcao = texto(correcao)
      raise ArgumentError, "Correção deve ter de 15 a 1000 caracteres" unless texto_correcao.length.between?(15, 1000)
      raise ArgumentError, "Correção contém caracteres não permitidos" unless texto_correcao.match?(/\A[!-ÿ](?:[ -ÿ]*[!-ÿ])?\z/)
      raise ArgumentError, "Chave inválida: carta de correção só para NF-e (modelo 55)" unless chave.to_s[20, 2] == "55"
      unless sequencia.is_a?(Integer) && sequencia.between?(1, MAXIMO_CORRECOES)
        raise ArgumentError, "Sequência da carta de correção deve ir de 1 a #{MAXIMO_CORRECOES}"
      end

      envelope(tipo: CARTA_CORRECAO, sequencia: sequencia, chave: chave, cnpj: cnpj, quando: quando, ambiente: ambiente) do |xml|
        xml.descEvento "Carta de Correção"
        xml.xCorrecao texto_correcao
        xml.xCondUso CONDICAO_USO_CCE
      end
    end

    # justificativa: obrigatória na operação não realizada, opcional no desconhecimento, ausente nas outras duas.
    def self.manifestacao(tipo:, chave:, cnpj:, quando:, ambiente:, justificativa: nil)
      codigo, descricao = MANIFESTACOES.fetch(tipo) { raise ArgumentError, "Manifestação desconhecida: #{tipo.inspect}" }
      raise ArgumentError, "Chave inválida: manifestação só para NF-e (modelo 55)" unless chave.to_s[20, 2] == "55"

      just = texto(justificativa) unless justificativa.nil?
      if tipo == :nao_realizada && just.nil?
        raise ArgumentError, "Justificativa obrigatória na operação não realizada"
      elsif just && !%i[nao_realizada desconhecimento].include?(tipo)
        raise ArgumentError, "Esta manifestação não leva justificativa"
      elsif just && !just.length.between?(15, 255)
        raise ArgumentError, "Justificativa deve ter de 15 a 255 caracteres"
      elsif just && !just.match?(/\A[!-ÿ](?:[ -ÿ]*[!-ÿ])?\z/)
        raise ArgumentError, "Justificativa contém caracteres não permitidos"
      end

      envelope(tipo: codigo, sequencia: 1, chave: chave, cnpj: cnpj, quando: quando, ambiente: ambiente, orgao: AMBIENTE_NACIONAL) do |xml|
        xml.descEvento descricao
        xml.xJust just if just
      end
    end

    def self.texto(valor)
      valor.to_s.tr("‘’“”", %q(''"")).gsub(/[–—]/, "-").gsub(/[[:space:]]+/, " ").strip
    end

    def self.envelope(tipo:, sequencia:, chave:, cnpj:, quando:, ambiente:, orgao: "53", &detalhe)
      # TChNFe aceita o CNPJ alfanumérico do emitente: a NF-e recebida pode vir de um fornecedor com ele.
      raise ArgumentError, "Chave inválida" unless chave.to_s.match?(/\A\d{6}[0-9A-Z]{12}\d{26}\z/)
      raise ArgumentError, "CNPJ inválido" unless cnpj.to_s.match?(/\A[0-9A-Z]{12}\d{2}\z/)

      Nokogiri::XML::Builder.new do |xml|
        xml.envEvento(xmlns: Soap::NFE, versao: "1.00") do
          xml.idLote "#{Time.now.to_i}#{rand(1000)}"[0, 15]
          xml.evento(versao: "1.00") do
            xml.infEvento(Id: format("ID%s%s%02d", tipo, chave, sequencia)) do
              xml.cOrgao orgao
              xml.tpAmb (ambiente == :producao) ? "1" : "2"
              xml.CNPJ cnpj
              xml.chNFe chave
              xml.dhEvento quando.getlocal("-03:00").iso8601
              xml.tpEvento tipo
              xml.nSeqEvento sequencia.to_s
              xml.verEvento "1.00"
              xml.detEvento(versao: "1.00") { detalhe.call(xml) }
            end
          end
        end
      end.to_xml(save_with: Soap::SAVE).strip
    end
    private_class_method :texto, :envelope
  end
end
