# frozen_string_literal: true

module Nfce
  class Result
    FIELDS = %i[status codigo motivo chave chave_existente protocolo autorizada_em xml request_xml http_status].freeze
    attr_reader(*FIELDS)

    def initialize(status:, **values)
      unknown = values.keys - FIELDS
      raise ArgumentError, "Campos desconhecidos: #{unknown.join(", ")}" unless unknown.empty?

      values = values.merge(status: status)
      FIELDS.each do |field|
        value = values[field]
        value = value.dup.freeze if value.is_a?(String) || value.is_a?(Time)
        instance_variable_set("@#{field}", value)
      end
      freeze
    end

    def retryable?
      status == :error
    end

    def inspect
      "#<#{self.class} status=#{status.inspect} codigo=#{codigo.inspect} http_status=#{http_status.inspect}>"
    end
    alias_method :to_s, :inspect
  end
end
