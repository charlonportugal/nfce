# frozen_string_literal: true

require "base64"
require "stringio"
require "zlib"
require_relative "transporte"
require_relative "evento"
require_relative "signer"
require_relative "schema"

module Nfce
  # NF-e recebidas, pelo Ambiente Nacional: a Distribuição DF-e (NT 2014.002 v1.40, leiaute distDFeInt 1.01) e a
  # manifestação do destinatário (eventos 2102x0, cOrgao 91). Só a NF-e (modelo 55) é distribuída.
  #
  # Uso indevido (NT 2014.002, item 3.11.4): no máximo 20 consultas por chave ou por NSU por hora por CNPJ; no distNSU,
  # esperar 1 hora depois de 137 e seguir o ultNSU. A 656 bloqueia o CNPJ por 1 hora, e consultar antes zera o tempo.
  # Controlar isso é de quem chama: a gema só devolve :blocked.
  class AmbienteNacional
    include Transporte

    # Endereços: https://github.com/nfephp-org/sped-nfe/blob/main/storage/wsnfe_4.00_mod55.xml (seção AN), consultado
    # em 03/12/2026. O quarto item é o elemento que embrulha o nfeDadosMsg na Distribuição.
    ENDPOINTS = {
      homologacao: {
        distribuicao: ["NFeDistribuicaoDFe", "nfeDistDFeInteresse", "https://hom1.nfe.fazenda.gov.br/NFeDistribuicaoDFe/NFeDistribuicaoDFe.asmx", "nfeDistDFeInteresse"],
        evento: ["NFeRecepcaoEvento4", "nfeRecepcaoEvento", "https://hom1.nfe.fazenda.gov.br/NFeRecepcaoEvento4/NFeRecepcaoEvento4.asmx"]
      },
      producao: {
        distribuicao: ["NFeDistribuicaoDFe", "nfeDistDFeInteresse", "https://www1.nfe.fazenda.gov.br/NFeDistribuicaoDFe/NFeDistribuicaoDFe.asmx", "nfeDistDFeInteresse"],
        evento: ["NFeRecepcaoEvento4", "nfeRecepcaoEvento", "https://www.nfe.fazenda.gov.br/NFeRecepcaoEvento4/NFeRecepcaoEvento4.asmx"]
      }
    }.transform_values { |routes| routes.transform_values(&:freeze).freeze }.freeze
    # Os servidores do Ambiente Nacional usam a AC SERPRO AR46 OV TLS CA 2025 (GlobalSign Root R46), fora da cadeia
    # ICP-Brasil da SVRS, e não mandam a intermediária.
    CA_FILE = File.expand_path("ca/ambiente_nacional.pem", __dir__)
    UF_AUTOR = "53"
    # Tamanho máximo de um documento descompactado: o maior XML de NF-e fica bem abaixo disso.
    MAXIMO_DOCUMENTO = 5 * 1024 * 1024
    # A chave pode trazer o CNPJ alfanumérico do emitente (TChNFe do PL_NFeDistDFe_104).
    CHAVE = /\A\d{6}[0-9A-Z]{12}\d{26}\z/
    TIPOS = {"resNFe" => :resumo, "nfeProc" => :completa, "resEvento" => :resumo_evento, "procEventoNFe" => :evento}.freeze

    Documento = Data.define(:nsu, :tipo, :schema, :chave, :xml) do
      def inspect = "#<#{self.class} nsu=#{nsu.inspect} tipo=#{tipo.inspect} chave=#{chave.inspect}>"
      alias_method :to_s, :inspect
    end

    # status: :found (138), :none (137), :blocked (656), :rejected (outra recusa, com codigo e motivo) ou :error (rede).
    Resposta = Data.define(:status, :codigo, :motivo, :ultimo_nsu, :maximo_nsu, :documentos, :request_xml, :http_status) do
      def retryable? = status == :error
      def inspect = "#<#{self.class} status=#{status.inspect} codigo=#{codigo.inspect} documentos=#{documentos.size}>"
      alias_method :to_s, :inspect
    end

    def initialize(certificado:, ambiente: :homologacao, open_timeout: 5, read_timeout: 30)
      @routes = ENDPOINTS.fetch(ambiente) { raise ArgumentError, "Ambiente inválido" }
      @certificado = certificado
      @ambiente = ambiente
      @open_timeout = open_timeout
      @read_timeout = read_timeout
    end

    # A NF-e da chave, se o CNPJ for destinatário (ou transportador, ou autorizado no XML). Antes da manifestação, o
    # destinatário recebe só o resumo (resNFe); depois, o nfeProc completo.
    def por_chave(chave:, cnpj:)
      raise ArgumentError, "Chave inválida" unless chave.to_s.match?(CHAVE)
      raise ArgumentError, "Chave inválida: a Distribuição só entrega NF-e (modelo 55)" unless chave.to_s[20, 2] == "55"

      distribuir(cnpj, "<consChNFe><chNFe>#{chave}</chNFe></consChNFe>")
    end

    # Os documentos depois do último NSU recebido (0 na primeira vez). Sem mais nada (137, ou ultimo_nsu igual a
    # maximo_nsu), esperar 1 hora antes da próxima.
    def por_nsu(ultimo_nsu:, cnpj:)
      distribuir(cnpj, "<distNSU><ultNSU>#{nsu(ultimo_nsu)}</ultNSU></distNSU>")
    end

    # status: :registered (135 ou 136, com o procEventoNFe em xml), :duplicate (573), :rejected ou :error.
    def manifestar(tipo:, chave:, cnpj:, justificativa: nil, quando: Time.now)
      unsigned = Evento.manifestacao(tipo: tipo, chave: chave, cnpj: cnpj, justificativa: justificativa, quando: quando, ambiente: @ambiente)
      xml = Soap.compact(Signer.new(@certificado).sign(unsigned, node: "infEvento"))
      Schema.validate!(xml, :env_evento)
      Schema.validate!(Soap.fragment(Soap.find(Nokogiri::XML(xml), "detEvento")), :"evento_#{Evento::MANIFESTACOES.fetch(tipo).first}")
      doc, failure = perform(:evento, xml)
      return failure if failure

      root = Soap.find(doc, "retEnvEvento")
      response_event = Soap.find(root, "retEvento")
      info = Soap.find(response_event, "infEvento")
      return invalid_response(xml, root) unless info
      code = response_code(info)
      return invalid_response(xml) unless code
      if [135, 136].include?(code) && info.xpath(".//*[local-name()='chNFe']").any? { |key| key.text != chave.to_s }
        return error_result(xml, "chave da resposta difere da enviada", 200)
      end

      attrs = {codigo: code, motivo: Soap.text(info, "xMotivo"), chave: chave, request_xml: xml, http_status: 200}
      case code
      when 135, 136
        event = Soap.find(Nokogiri::XML(xml), "evento")
        proc = %(<procEventoNFe xmlns="#{Soap::NFE}" versao="1.00">#{Soap.fragment(event)}#{Soap.fragment(response_event)}</procEventoNFe>)
        Result.new(**attrs, status: :registered, protocolo: Soap.text(info, "nProt"), xml: proc)
      when 573 then Result.new(**attrs, status: :duplicate)
      else Result.new(**attrs, status: :rejected)
      end
    end

    private

    def ca_file
      CA_FILE
    end

    def nsu(value)
      raise ArgumentError, "NSU inválido" unless value.is_a?(Integer) && value.between?(0, 999_999_999_999_999)

      value.to_s.rjust(15, "0")
    end

    def distribuir(cnpj, consulta)
      cnpj = cnpj.to_s
      raise ArgumentError, "CNPJ inválido" unless cnpj.match?(/\A[0-9A-Z]{12}\d{2}\z/)

      xml = %(<distDFeInt xmlns="#{Soap::NFE}" versao="1.01"><tpAmb>#{tp_amb}</tpAmb><cUFAutor>#{UF_AUTOR}</cUFAutor><CNPJ>#{cnpj}</CNPJ>#{consulta}</distDFeInt>)
      Schema.validate!(xml, :dist_dfe)
      doc, failure = perform(:distribuicao, xml)
      return resposta_de(failure, xml) if failure

      root = Soap.find(doc, "retDistDFeInt")
      code = response_code(root)
      return resposta(:error, xml, motivo: "Resposta SOAP incompleta") unless code

      status = case code
      when 138 then :found
      when 137 then :none
      when 656 then :blocked
      else :rejected
      end
      documentos = (status == :found) ? documentos(root) : []
      return resposta(:error, xml, codigo: code, motivo: "Documento da resposta inválido") unless documentos

      resposta(status, xml, codigo: code, motivo: Soap.text(root, "xMotivo"), documentos: documentos,
        ultimo_nsu: integer(Soap.text(root, "ultNSU")), maximo_nsu: integer(Soap.text(root, "maxNSU")))
    end

    def documentos(root)
      root.xpath(".//*[local-name()='docZip']").map do |zip|
        xml = descompactar(zip.text)
        return nil unless xml

        doc = Nokogiri::XML(xml) { |config| config.strict.nonet }
        tipo = TIPOS[doc.root&.name]
        return nil unless tipo

        chave = doc.at_xpath("//*[local-name()='chNFe']")&.text ||
          doc.at_xpath("//*[local-name()='infNFe']")&.[]("Id")&.delete_prefix("NFe")
        Documento.new(nsu: integer(zip["NSU"]), tipo: tipo, schema: zip["schema"], chave: chave, xml: xml)
      end
    rescue Nokogiri::XML::SyntaxError
      nil
    end

    def descompactar(base64)
      data = Base64.strict_decode64(base64.to_s.gsub(/\s+/, ""))
      xml = Zlib::GzipReader.new(StringIO.new(data)).read(MAXIMO_DOCUMENTO + 1)
      xml.force_encoding(Encoding::UTF_8) if xml && xml.bytesize <= MAXIMO_DOCUMENTO
    rescue ArgumentError, Zlib::Error
      nil
    end

    def integer(value)
      Integer(value, 10) if value&.match?(/\A\d{1,15}\z/)
    end

    def resposta(status, xml, codigo: nil, motivo: nil, ultimo_nsu: nil, maximo_nsu: nil, documentos: [], http_status: 200)
      Resposta.new(status: status, codigo: codigo, motivo: motivo, ultimo_nsu: ultimo_nsu, maximo_nsu: maximo_nsu,
        documentos: documentos.freeze, request_xml: xml, http_status: http_status)
    end

    def resposta_de(failure, xml)
      resposta(:error, xml, codigo: failure.codigo, motivo: failure.motivo, http_status: failure.http_status)
    end
  end
end
