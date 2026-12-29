# frozen_string_literal: true

require "json"
require "openssl"

module SpinLine
  # What LINE sends to a bot's webhook.
  module Webhook
    class BadSignature < StandardError; end

    extend self

    # Whether LINE signed these bytes. `signature` is the X-Line-Signature header, `body` the raw request body.
    def signed?(channel_secret, signature, body)
      return false unless signature.is_a?(String) && !channel_secret.empty?

      expected = [OpenSSL::HMAC.digest("SHA256", channel_secret, body)].pack("m0")
      same?(expected, signature)
    end

    # The events of a signed body, as LINE's JSON has them. LINE's test of a webhook has none.
    def events(channel_secret, signature, body)
      raise BadSignature, "The webhook's signature is wrong" unless signed?(channel_secret, signature, body)

      record = JSON.parse(body.dup.force_encoding(Encoding::UTF_8))
      events = record["events"] if record.is_a?(Hash)
      events.is_a?(Array) ? events : []
    end

    private

    # Takes as long for a wrong signature as for a right one.
    def same?(expected, given)
      return false unless expected.bytesize == given.bytesize

      expected.bytes.zip(given.bytes).sum { |mine, theirs| mine ^ theirs }.zero?
    end
  end
end
