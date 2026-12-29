require "json"
require "openssl"
require "socket"
require "timeout"
require "uri"

# Runs one CRuby or native client against a fake LINE and against a server with a certificate nobody trusts.
class LineFixture
  ID = "U#{"0a" * 16}".freeze
  CLAIMS = { "iss" => "https://access.line.me", "aud" => "fixture-id", "nonce" => "fixture-nonce", "sub" => ID,
             "name" => "ユイ", "picture" => "https://profile.example/y" }.freeze
  # What the id token of a code says instead.
  CHANGES = {
    "good" => {}, "bare" => { "name" => nil, "picture" => nil }, "blank" => { "name" => " ", "picture" => "http://profile.example/y" },
    "wrong-iss" => { "iss" => "https://line.example" }, "wrong-aud" => { "aud" => "other" }, "wrong-nonce" => { "nonce" => "other" },
    "no-nonce" => { "nonce" => nil }, "wrong-sub" => { "sub" => "U123" }, "long-sub" => { "sub" => "#{ID}\n" }, "no-sub" => { "sub" => nil }
  }.freeze
  # What LINE answers a code with, when that is no id token.
  TOKENS = {
    "used" => [400, '{"error":"invalid_grant","error_description":"fixture-secret"}'], "busy" => [429, "{}"],
    "down" => [503, "fixture-secret"], "no-json" => [200, "fixture-secret"], "list" => [200, "[]"], "no-text" => [200, "{\"id_token\":\"\xFF\"}"],
    "no-token" => [200, '{"access_token":"fixture-token"}']
  }.freeze
  # The same for an id token.
  CHECKS = { "unverified" => [400, '{"error_description":"Invalid IdToken. fixture-token"}'], "verify-down" => [500, "fixture-token"] }.freeze

  # What LINE answers a bot with on some paths.
  BOT = {
    "/invalid" => [400, '{"message":"Bad fixture-secret","details":[{"message":"May not be empty","property":"messages[0].text"}]}'],
    "/unauthorized" => [401, '{"message":"Authentication failed"}'], "/again" => [409, '{"message":"Accepted","sentMessages":[{"id":"1"}]}'],
    "/limit" => [429, "{}"], "/broken" => [500, "fixture-secret"], "/no-json" => [200, "fixture-secret"],
    "/v2/bot/message/quota/consumption" => [200, '{"totalUsage":7}']
  }.freeze

  def initialize
    @server = TCPServer.new("127.0.0.1", 0)
    @tls = TCPServer.new("127.0.0.1", 0)
    @slow = 0
    @sent = []
    @errors = Queue.new
  end

  def run(command)
    workers = [Thread.new { serve }, Thread.new { reject_tls }]
    ok = Timeout.timeout(20) { system(*command, address("http", @server), address("https", @tls)) }
    raise @errors.pop unless @errors.empty?
    raise "Fake-server client failed" unless ok
    raise "A code was sent #{@slow} times after a timeout" unless @slow == 1
    raise "A message was sent again after a timeout" unless @sent.count("/slow") == 1
    raise "TLS connection was never attempted" unless workers.last.join(5) && @tls_attempted
  ensure
    workers&.each(&:kill)
    @server.close
    @tls.close
  end

  private

  def address(scheme, socket) = "#{scheme}://127.0.0.1:#{socket.addr[1]}"

  def serve
    loop do
      socket = @server.accept
      answer(socket)
    ensure
      socket&.close
    end
  rescue StandardError => e
    @errors << e
  end

  def answer(socket)
    method, path = socket.gets.to_s.split
    headers = read_headers(socket)
    body = socket.read(headers.fetch("content-length", "0").to_i)
    return bot(socket, method, path, headers, body) if headers["authorization"]

    form = URI.decode_www_form(body).to_h
    raise "Not a form" unless method == "POST" && headers["content-type"] == "application/x-www-form-urlencoded"

    if form["code"] == "slow"
      @slow += 1
      return sleep(0.4)
    end
    write(socket, *(path == "/oauth2/v2.1/token" ? token(form) : verify(path, form)))
  end

  def write(socket, status, body)
    head = "HTTP/1.1 #{status} Fixture\r\nConnection: close\r\nContent-Length: #{body.bytesize}"
    socket.write("#{head}\r\n\r\n#{body}")
  end

  # Answers with the request itself, except on the paths of BOT.
  def bot(socket, method, path, headers, body)
    raise "Wrong bot headers" unless headers["authorization"] == "Bearer fixture-token" && headers["user-agent"].start_with?("spin-line/")
    raise "Wrong content type" unless body.empty? || headers["content-type"] == "application/json"

    @sent << path
    return sleep(0.4) if path == "/slow"

    seen = [method, path, body.empty? ? nil : JSON.parse(body), headers["x-line-retry-key"]]
    write(socket, *BOT.fetch(path) { [200, JSON.generate(seen)] })
  end

  def read_headers(socket)
    headers = {}
    while (line = socket.gets) && line != "\r\n"
      key, value = line.split(":", 2)
      headers[key.downcase] = value.strip
    end
    headers
  end

  def token(form)
    code = form.delete("code")
    expected = { "grant_type" => "authorization_code", "redirect_uri" => "https://app.example/back?a=b", "code_verifier" => "fixture-verifier",
                 "client_id" => "fixture-id", "client_secret" => "fixture-secret" }
    raise "Wrong token form" unless form == expected

    TOKENS.fetch(code) { [200, JSON.generate("id_token" => "fixture-token #{code}", "access_token" => "fixture-token")] }
  end

  def verify(path, form)
    code = form["id_token"].to_s.delete_prefix("fixture-token ")
    expected = { "id_token" => "fixture-token #{code}", "client_id" => "fixture-id", "nonce" => "fixture-nonce" }
    raise "Wrong verify request" unless path == "/oauth2/v2.1/verify" && form == expected

    CHECKS.fetch(code) { [200, JSON.generate(CLAIMS.merge(CHANGES.fetch(code)).compact)] }
  end

  def reject_tls
    context = OpenSSL::SSL::SSLContext.new
    context.key = OpenSSL::PKey::RSA.generate(2048)
    context.cert = certificate(context.key)
    OpenSSL::SSL::SSLServer.new(@tls, context).accept.close
    @errors << RuntimeError.new("Client accepted an untrusted certificate")
  rescue OpenSSL::SSL::SSLError
    @tls_attempted = true
  rescue StandardError => e
    @errors << e
  end

  def certificate(key)
    cert = OpenSSL::X509::Certificate.new
    cert.version = 2
    cert.serial = 1
    cert.subject = cert.issuer = OpenSSL::X509::Name.parse("/CN=127.0.0.1")
    cert.public_key = key.public_key
    cert.not_before = Time.now - 60
    cert.not_after = Time.now + 60
    cert.add_extension(OpenSSL::X509::ExtensionFactory.new.create_extension("subjectAltName", "IP:127.0.0.1"))
    cert.sign(key, OpenSSL::Digest.new("SHA256"))
  end
end

LineFixture.new.run(ARGV)
