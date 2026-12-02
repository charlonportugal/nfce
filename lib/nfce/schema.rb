# frozen_string_literal: true

require_relative "error"
require "nokogiri"

module Nfce
  module Schema
    class Invalid < Error
      attr_reader :errors

      def initialize(errors)
        @errors = errors
        super(errors.join("\n"))
      end
    end

    ROOT = "schemas/PL_010h_v1.03"
    SCHEMAS = {
      nfe: "NFe/nfe_v4.00.xsd",
      envi_nfe: "NFe/enviNFe_v4.00.xsd",
      cons_sit: "NFe/consSitNFe_v4.00.xsd",
      cons_stat: "NFe/consStatServ_v4.00.xsd",
      env_evento_canc: "Evento/envEventoCancNFe_v1.00.xsd",
      env_evento: "Evento/envEvento_v1.00.xsd",
      evento_cce: "Evento/e110110_v1.00.xsd",
      inut: "NFe/inutNFe_v4.00.xsd"
    }.freeze

    def self.validate!(xml, kind)
      schema = schema_for(kind)
      document = Nokogiri::XML(xml) { |config| config.strict.nonet }
      errors = schema.validate(document)
      raise Invalid.new(errors) unless errors.empty?
    rescue Nokogiri::XML::SyntaxError => error
      raise Invalid.new([error])
    end

    def self.schema_for(kind)
      path = SCHEMAS.fetch(kind) { raise ArgumentError, "Schema desconhecido: #{kind.inspect}" }
      @schemas ||= {}
      @schemas[kind] ||= File.open(File.expand_path("#{ROOT}/#{path}", __dir__)) do |file|
        Nokogiri::XML::Schema(file, Nokogiri::XML::ParseOptions::DEFAULT_SCHEMA | Nokogiri::XML::ParseOptions::NONET)
      end
    end
    private_class_method :schema_for
  end
end
