# frozen_string_literal: true

require_relative "test_helper"

class ResultTest < Minitest::Test
  def test_result_inspect_nao_mostra_xml
    request = +"<signed>SECRET</signed>"
    result = Nfce::Result.new(status: :error, request_xml: request, xml: request, motivo: "timeout")
    assert result.retryable?
    refute_includes result.inspect, "SECRET"
    refute_includes result.to_s, "SECRET"
    request.replace("changed")
    assert_equal "<signed>SECRET</signed>", result.request_xml
    assert_raises(FrozenError) { result.xml.replace("changed") }
    assert result.frozen?
  end

  def test_only_error_is_retryable
    [:authorized, :rejected, :duplicate, :canceled, :not_found, :inutilized, :number_in_use, :ok].each do |status|
      refute Nfce::Result.new(status: status).retryable?, status.to_s
    end
  end
end
