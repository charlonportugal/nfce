# frozen_string_literal: true

require "net/http"
require "openssl"
require "securerandom"
require "timeout"
require_relative "result"
require_relative "soap"
require_relative "evento"
require_relative "inutilizacao"

module Nfce
  class Client
    # SVRS: https://dfe-portal.svrs.rs.gov.br/Nfce/Servicos (NFC-e) e https://dfe-portal.svrs.rs.gov.br/Nfe/Servicos (NF-e).
    # O DF usa a SVRS para a NF-e: Portal Nacional, "Relação de Serviços Web" (consultado em 01/12/2026).
    # Service URLs: https://github.com/nfephp-org/sped-nfe/blob/bc862a89ad89408d52c741bb0c9bebbfe6daf6aa/storage/wsnfe_4.00_mod65.xml
    # Namespace/operation mapping: https://github.com/nfephp-org/sped-nfe/blob/bc862a89ad89408d52c741bb0c9bebbfe6daf6aa/src/Common/Tools.php
    # nfeDadosMsg body: https://github.com/nfephp-org/sped-nfe/blob/bc862a89ad89408d52c741bb0c9bebbfe6daf6aa/src/Tools.php
    ENDPOINTS_NFCE = {
      homologacao: {
        autorizacao: ["NFeAutorizacao4", "nfeAutorizacaoLote", "https://nfce-homologacao.svrs.rs.gov.br/ws/NfeAutorizacao/NFeAutorizacao4.asmx"],
        ret_autorizacao: ["NFeRetAutorizacao4", "nfeRetAutorizacaoLote", "https://nfce-homologacao.svrs.rs.gov.br/ws/NfeRetAutorizacao/NFeRetAutorizacao4.asmx"],
        consulta: ["NFeConsultaProtocolo4", "nfeConsultaNF", "https://nfce-homologacao.svrs.rs.gov.br/ws/NfeConsulta/NfeConsulta4.asmx"],
        status: ["NFeStatusServico4", "nfeStatusServicoNF", "https://nfce-homologacao.svrs.rs.gov.br/ws/NfeStatusServico/NfeStatusServico4.asmx"],
        evento: ["NFeRecepcaoEvento4", "nfeRecepcaoEvento", "https://nfce-homologacao.svrs.rs.gov.br/ws/recepcaoevento/recepcaoevento4.asmx"],
        inutilizacao: ["NFeInutilizacao4", "nfeInutilizacaoNF", "https://nfce-homologacao.svrs.rs.gov.br/ws/nfeinutilizacao/nfeinutilizacao4.asmx"]
      },
      producao: {
        autorizacao: ["NFeAutorizacao4", "nfeAutorizacaoLote", "https://nfce.svrs.rs.gov.br/ws/NfeAutorizacao/NFeAutorizacao4.asmx"],
        ret_autorizacao: ["NFeRetAutorizacao4", "nfeRetAutorizacaoLote", "https://nfce.svrs.rs.gov.br/ws/NfeRetAutorizacao/NfeRetAutorizacao4.asmx"],
        consulta: ["NFeConsultaProtocolo4", "nfeConsultaNF", "https://nfce.svrs.rs.gov.br/ws/NfeConsulta/NfeConsulta4.asmx"],
        status: ["NFeStatusServico4", "nfeStatusServicoNF", "https://nfce.svrs.rs.gov.br/ws/NfeStatusServico/NfeStatusServico4.asmx"],
        evento: ["NFeRecepcaoEvento4", "nfeRecepcaoEvento", "https://nfce.svrs.rs.gov.br/ws/recepcaoevento/recepcaoevento4.asmx"],
        inutilizacao: ["NFeInutilizacao4", "nfeInutilizacaoNF", "https://nfce.svrs.rs.gov.br/ws/nfeinutilizacao/nfeinutilizacao4.asmx"]
      }
    }.transform_values { |routes| routes.transform_values(&:freeze).freeze }.freeze
    ENDPOINTS = ENDPOINTS_NFCE
    # URLs da página de serviços da NF-e da SVRS (01/12/2026); serviços e operações iguais aos da NFC-e.
    ENDPOINTS_NFE = {homologacao: "nfe-homologacao.svrs.rs.gov.br", producao: "nfe.svrs.rs.gov.br"}.to_h do |ambiente, host|
      routes = {
        autorizacao: ["NFeAutorizacao4", "nfeAutorizacaoLote", "https://#{host}/ws/NfeAutorizacao/NFeAutorizacao4.asmx"],
        ret_autorizacao: ["NFeRetAutorizacao4", "nfeRetAutorizacaoLote", "https://#{host}/ws/NfeRetAutorizacao/NFeRetAutorizacao4.asmx"],
        consulta: ["NFeConsultaProtocolo4", "nfeConsultaNF", "https://#{host}/ws/NfeConsulta/NfeConsulta4.asmx"],
        status: ["NFeStatusServico4", "nfeStatusServicoNF", "https://#{host}/ws/NfeStatusServico/NfeStatusServico4.asmx"],
        evento: ["NFeRecepcaoEvento4", "nfeRecepcaoEvento", "https://#{host}/ws/recepcaoevento/recepcaoevento4.asmx"],
        inutilizacao: ["NFeInutilizacao4", "nfeInutilizacaoNF", "https://#{host}/ws/nfeinutilizacao/nfeinutilizacao4.asmx"]
      }
      [ambiente, routes.transform_values(&:freeze).freeze]
    end.freeze
    NETWORK_ERRORS = [Timeout::Error, SocketError, OpenSSL::SSL::SSLError, IOError, EOFError,
      SystemCallError, Net::HTTPBadResponse, Net::ProtocolError].freeze

    def initialize(certificado:, ambiente: :homologacao, open_timeout: 5, read_timeout: 20, modelo: 65)
      endpoints = {65 => ENDPOINTS_NFCE, 55 => ENDPOINTS_NFE}.fetch(modelo) { raise ArgumentError, "Modelo deve ser 55 ou 65" }
      @routes = endpoints.fetch(ambiente) { raise ArgumentError, "Ambiente inválido" }
      @modelo = modelo
      @certificado = certificado
      @ambiente = ambiente
      @open_timeout = open_timeout
      @read_timeout = read_timeout
    end

    def status_servico
      xml = %(<consStatServ xmlns="#{Soap::NFE}" versao="4.00"><tpAmb>#{tp_amb}</tpAmb><cUF>53</cUF><xServ>STATUS</xServ></consStatServ>)
      Schema.validate!(xml, :cons_stat)
      doc, failure = perform(:status, xml)
      return failure if failure

      root = Soap.find(doc, "retConsStatServ")
      return invalid_response(xml) unless root

      code = response_code(root)
      return invalid_response(xml) unless code
      Result.new(status: (code == 107) ? :ok : :error, codigo: code, motivo: Soap.text(root, "xMotivo"), request_xml: xml, http_status: 200)
    end

    def autorizar(xml_assinado_com_qrcode)
      nfe = Soap.compact(xml_assinado_com_qrcode)
      source = Nokogiri::XML(nfe) { |config| config.strict.nonet }
      chave = source.at_xpath("/*[local-name()='NFe']/*[local-name()='infNFe']")&.[]("Id")&.delete_prefix("NFe")
      # The NFC-e client already demands the QR Code, which an NF-e lacks; the NF-e client checks the key's model.
      raise ArgumentError, "NF-e assinada inválida: a chave não é do modelo 55" if @modelo == 55 && chave && chave[20, 2] != "55"
      qr_code = @modelo == 55 || Soap.find(source, "infNFeSupl")
      raise ArgumentError, "NFe assinada com QR Code inválida" unless chave&.match?(/\A\d{44}\z/) && qr_code && Soap.find(source, "Signature")

      ambiente_nota = source.at_xpath("/*[local-name()='NFe']/*[local-name()='infNFe']/*[local-name()='ide']/*[local-name()='tpAmb']")&.text
      raise ArgumentError, "Ambiente da nota difere do ambiente do cliente" unless ambiente_nota == tp_amb

      lot = "#{Time.now.to_i}#{SecureRandom.random_number(100_000).to_s.rjust(5, "0")}"[-15, 15]
      xml = %(<enviNFe xmlns="#{Soap::NFE}" versao="4.00"><idLote>#{lot}</idLote><indSinc>1</indSinc>#{nfe}</enviNFe>)
      Schema.validate!(xml, :envi_nfe)
      doc, failure = perform(:autorizacao, xml)
      return failure if failure

      root = Soap.find(doc, "retEnviNFe")
      protocol = Soap.find(root, "protNFe")
      info = Soap.find(protocol, "infProt")
      return invalid_response(xml, root) unless info
      code = response_code(info)
      return invalid_response(xml) unless code
      return error_result(xml, "chave da resposta difere da enviada", 200) if [100, 150, 204, 110, 301, 302].include?(code) && response_key_mismatch?(info, chave)

      attrs = {codigo: code, motivo: Soap.text(info, "xMotivo"), chave: chave, request_xml: xml, http_status: 200}
      case code
      when 100, 150, 110, 301, 302
        status = [100, 150].include?(code) ? :authorized : :denied
        Result.new(**attrs, status: status, protocolo: Soap.text(info, "nProt"), autorizada_em: parse_time(Soap.text(info, "dhRecbto")), xml: nfe_proc(nfe, protocol))
      when 204 then Result.new(**attrs, status: :duplicate)
      when 539
        existente = attrs[:motivo]&.match(/\[chNFe:([0-9]{44})\]/)&.[](1)
        Result.new(**attrs, status: :rejected, chave_existente: existente)
      else Result.new(**attrs, status: :rejected)
      end
    rescue Nokogiri::XML::SyntaxError
      raise ArgumentError, "NFe inválida"
    end

    def consultar(chave, xml_enviado: nil)
      raise ArgumentError, "Chave inválida" unless chave.to_s.match?(/\A\d{44}\z/)
      nfe_enviado = if xml_enviado
        source = Nokogiri::XML(xml_enviado) { |config| config.strict.nonet }
        chave_enviada = source.at_xpath("/*[local-name()='NFe']/*[local-name()='infNFe']")&.[]("Id")&.delete_prefix("NFe")
        raise ArgumentError, "chave do XML enviado difere da consultada" unless chave_enviada == chave.to_s

        Soap.compact(xml_enviado)
      end

      xml = %(<consSitNFe xmlns="#{Soap::NFE}" versao="4.00"><tpAmb>#{tp_amb}</tpAmb><xServ>CONSULTAR</xServ><chNFe>#{chave}</chNFe></consSitNFe>)
      Schema.validate!(xml, :cons_sit)
      doc, failure = perform(:consulta, xml)
      return failure if failure

      root = Soap.find(doc, "retConsSitNFe")
      return invalid_response(xml) unless root
      return error_result(xml, "chave da resposta difere da enviada", 200) if response_key_mismatch?(root, chave)

      code = response_code(root)
      return invalid_response(xml) unless code
      attrs = {codigo: code, motivo: Soap.text(root, "xMotivo"), chave: chave, request_xml: xml, http_status: 200}
      return Result.new(**attrs, status: :not_found) if code == 217

      cancel = cancellation_from_consult(root)
      if code == 101 || ([100, 150].include?(code) && cancel)
        cancel_info = if cancel&.name == "procEventoNFe"
          Soap.find(Soap.find(cancel, "retEvento"), "infEvento")
        else
          Soap.find(cancel, "infCanc")
        end
        Result.new(**attrs, status: :canceled, protocolo: Soap.text(cancel_info, "nProt"), xml: cancel && Soap.fragment(cancel))
      elsif [100, 150, 110, 301, 302].include?(code)
        protocol = Soap.find(root, "protNFe")
        info = Soap.find(protocol, "infProt")
        return invalid_response(xml) unless info
        status = [100, 150].include?(code) ? :authorized : :denied
        Result.new(**attrs, status: status, protocolo: Soap.text(info, "nProt"), autorizada_em: parse_time(Soap.text(info, "dhRecbto")), xml: nfe_enviado && nfe_proc(nfe_enviado, protocol))
      else
        Result.new(**attrs, status: :error)
      end
    end

    def cancelar(chave:, protocolo:, cnpj:, justificativa:, quando: Time.now)
      unsigned = Evento.cancelamento(chave: chave, protocolo: protocolo, cnpj: cnpj, justificativa: justificativa, quando: quando, ambiente: @ambiente)
      xml = Soap.compact(Signer.new(@certificado).sign(unsigned, node: "infEvento"))
      Schema.validate!(xml, :env_evento_canc)
      doc, failure = perform(:evento, xml)
      return failure if failure

      root = Soap.find(doc, "retEnvEvento")
      info = Soap.find(Soap.find(root, "retEvento"), "infEvento")
      return invalid_response(xml, root) unless info
      code = response_code(info)
      return invalid_response(xml) unless code
      attrs = {codigo: code, motivo: Soap.text(info, "xMotivo"), chave: chave, request_xml: xml, http_status: 200}
      case code
      when 135, 155
        response_event = Soap.find(root, "retEvento")
        event = Soap.find(Nokogiri::XML(xml), "evento")
        proc = %(<procEventoNFe xmlns="#{Soap::NFE}" versao="1.00">#{Soap.fragment(event)}#{Soap.fragment(response_event)}</procEventoNFe>)
        Result.new(**attrs, status: :canceled, protocolo: Soap.text(info, "nProt"), xml: proc)
      when 218, 573 then Result.new(**attrs, status: :duplicate)
      else Result.new(**attrs, status: :rejected)
      end
    end

    # Carta de correção (evento 110110), só na NF-e. :corrected traz o procEventoNFe em xml e o protocolo.
    def corrigir(chave:, cnpj:, correcao:, sequencia:, quando: Time.now)
      raise ArgumentError, "Carta de correção só existe na NF-e (modelo 55)" unless @modelo == 55

      unsigned = Evento.carta_correcao(chave: chave, cnpj: cnpj, correcao: correcao, sequencia: sequencia, quando: quando, ambiente: @ambiente)
      xml = Soap.compact(Signer.new(@certificado).sign(unsigned, node: "infEvento"))
      Schema.validate!(xml, :env_evento)
      Schema.validate!(Soap.fragment(Soap.find(Nokogiri::XML(xml), "detEvento")), :evento_cce)
      doc, failure = perform(:evento, xml)
      return failure if failure

      root = Soap.find(doc, "retEnvEvento")
      response_event = Soap.find(root, "retEvento")
      info = Soap.find(response_event, "infEvento")
      return invalid_response(xml, root) unless info
      code = response_code(info)
      return invalid_response(xml) unless code
      return error_result(xml, "chave da resposta difere da enviada", 200) if code == 135 && response_key_mismatch?(info, chave)

      attrs = {codigo: code, motivo: Soap.text(info, "xMotivo"), chave: chave, request_xml: xml, http_status: 200}
      case code
      when 135
        event = Soap.find(Nokogiri::XML(xml), "evento")
        proc = %(<procEventoNFe xmlns="#{Soap::NFE}" versao="1.00">#{Soap.fragment(event)}#{Soap.fragment(response_event)}</procEventoNFe>)
        Result.new(**attrs, status: :corrected, protocolo: Soap.text(info, "nProt"), xml: proc)
      when 573 then Result.new(**attrs, status: :duplicate)
      else Result.new(**attrs, status: :rejected)
      end
    end

    def inutilizar(cnpj:, serie:, numero_inicial:, numero_final:, justificativa:, ano:)
      unsigned = Inutilizacao.xml(cnpj: cnpj, serie: serie, numero_inicial: numero_inicial, numero_final: numero_final, justificativa: justificativa, ano: ano, ambiente: @ambiente, modelo: @modelo)
      xml = Soap.compact(Signer.new(@certificado).sign(unsigned, node: "infInut"))
      Schema.validate!(xml, :inut)
      doc, failure = perform(:inutilizacao, xml)
      return failure if failure

      root = Soap.find(doc, "retInutNFe")
      info = Soap.find(root, "infInut")
      return invalid_response(xml, root) unless info
      code = response_code(info)
      return invalid_response(xml) unless code
      status = case code
      when 102, 256, 563 then :inutilized
      when 241 then :number_in_use
      else :rejected
      end
      Result.new(status: status, codigo: code, motivo: Soap.text(info, "xMotivo"), protocolo: Soap.text(info, "nProt"), request_xml: xml, http_status: 200)
    end

    private

    def tp_amb
      (@ambiente == :producao) ? "1" : "2"
    end

    def perform(kind, xml)
      service, operation, url = @routes.fetch(kind)
      uri = URI(url)
      http = build_http(uri)
      http.use_ssl = true
      http.cert = @certificado.certificate
      http.key = @certificado.key
      http.ca_file = CA_FILE
      http.verify_mode = OpenSSL::SSL::VERIFY_PEER
      http.open_timeout = @open_timeout
      http.read_timeout = @read_timeout
      http.max_retries = 0
      action = "#{Soap::NFE}/wsdl/#{service}/#{operation}"
      request = Net::HTTP::Post.new(uri, "Content-Type" => %(application/soap+xml; charset=utf-8; action="#{action}"))
      request.body = Soap.envelope(xml, service)
      response = http.request(request)
      code = Integer(response.code, 10)
      return [nil, error_result(xml, "HTTP #{code}", code)] unless code == 200

      doc = Soap.parse(response.body.to_s)
      return [nil, error_result(xml, "Resposta SOAP inválida", code)] unless doc

      [doc, nil]
    rescue *NETWORK_ERRORS => error
      [nil, error_result(xml, "Falha de comunicação (#{error.class})")]
    end

    def error_result(xml, message, code = nil)
      Result.new(status: :error, motivo: message, request_xml: xml, http_status: code)
    end

    def build_http(uri)
      Net::HTTP.new(uri.host, uri.port)
    end

    def invalid_response(xml, root = nil)
      Result.new(status: :error, codigo: response_code(root), motivo: Soap.text(root, "xMotivo") || "Resposta SOAP incompleta", request_xml: xml, http_status: 200)
    end

    def response_code(node)
      value = node&.at_xpath("./*[local-name()='cStat']")&.text
      Integer(value, 10) if value&.match?(/\A[0-9]{3}\z/)
    end

    def response_key_mismatch?(node, chave)
      node.xpath(".//*[local-name()='chNFe']").any? { |key| key.text != chave.to_s }
    end

    def nfe_proc(nfe, protocol)
      %(<nfeProc xmlns="#{Soap::NFE}" versao="4.00">#{nfe}#{Soap.fragment(protocol)}</nfeProc>)
    end

    def parse_time(value)
      Time.iso8601(value) if value
    rescue ArgumentError
      nil
    end

    def cancellation_from_consult(root)
      direct = Soap.find(root, "retCancNFe")
      return direct if direct && Soap.text(Soap.find(direct, "infCanc"), "cStat") == "101"

      root.xpath(".//*[local-name()='procEventoNFe']").find do |event|
        %w[110111 110112].include?(Soap.text(event, "tpEvento")) && %w[135 155].include?(Soap.text(Soap.find(event, "retEvento"), "cStat"))
      end
    end
  end
end
