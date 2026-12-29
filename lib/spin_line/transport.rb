# frozen_string_literal: true

require "net/http"
require "openssl"
require "uri"

module SpinLine
  # The status and raw body of an HTTP response.
  class Answer
    attr_reader :status, :body

    def initialize(status, body)
      @status = status.to_i
      @body = body.to_s
    end

    # The body may hold a token.
    def inspect = "#<SpinLine::Answer status=#{@status}>"
  end

  # The default HTTP transport: a connection for each request, checked against the system's certificates.
  class Transport
    def initialize(seconds = 10) = @seconds = seconds

    def request(method, url, headers, body)
      uri = URI(url)
      request = Net::HTTPGenericRequest.new(method, !body.empty?, method != "HEAD", uri.request_uri, headers)
      request.body = body unless body.empty?
      answer = connection(uri).request(request)
      Answer.new(answer.code.to_i, answer.body.to_s)
    end

    private

    def connection(uri)
      http = Net::HTTP.new(uri.host, uri.port)
      http.use_ssl = uri.scheme == "https"
      http.open_timeout = @seconds
      http.read_timeout = @seconds
      http.write_timeout = @seconds
      http.max_retries = 0 # a code works once
      http
    end
  end
end
