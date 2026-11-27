$LOAD_PATH.unshift File.expand_path("../lib", __dir__)
require "openssl"
require "minitest/autorun"
require "minitest/mock"
require "webmock/minitest"
require "nfce"
require_relative "support/test_certificate"

WebMock.disable_net_connect!
