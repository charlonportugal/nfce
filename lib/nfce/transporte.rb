# frozen_string_literal: true

require "net/http"
require "openssl"
require "timeout"
require_relative "result"
require_relative "soap"

module Nfce
  # Envio SOAP 1.2 com o certificado A1 da empresa (TLS mútuo). Quem inclui define @routes ({serviço => [service,
  # operation, url]}), @certificado, @ambiente, @open_timeout e @read_timeout; ca_file pode ser trocado (o Ambiente
  # Nacional usa outra cadeia que a SVRS).
  module Transporte
    NETWORK_ERRORS = [Timeout::Error, SocketError, OpenSSL::SSL::SSLError, IOError, EOFError,
      SystemCallError, Net::HTTPBadResponse, Net::ProtocolError].freeze

    private

    def tp_amb
      (@ambiente == :producao) ? "1" : "2"
    end

    def ca_file
      CA_FILE
    end

    def perform(kind, xml)
      service, operation, url, wrapper = @routes.fetch(kind)
      uri = URI(url)
      http = build_http(uri)
      http.use_ssl = true
      http.cert = @certificado.certificate
      http.key = @certificado.key
      http.ca_file = ca_file
      http.verify_mode = OpenSSL::SSL::VERIFY_PEER
      http.open_timeout = @open_timeout
      http.read_timeout = @read_timeout
      http.max_retries = 0
      action = "#{Soap::NFE}/wsdl/#{service}/#{operation}"
      request = Net::HTTP::Post.new(uri, "Content-Type" => %(application/soap+xml; charset=utf-8; action="#{action}"))
      request.body = Soap.envelope(xml, service, wrapper: wrapper)
      response = http.request(request)
      code = Integer(response.code, 10)
      fault = Soap.fault(response.body.to_s)
      return [nil, error_result(xml, ["HTTP #{code}", fault].compact.join(": "), code)] unless code == 200

      doc = Soap.parse(response.body.to_s)
      return [nil, error_result(xml, ["Resposta SOAP inválida", fault].compact.join(": "), code)] unless doc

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
  end
end
