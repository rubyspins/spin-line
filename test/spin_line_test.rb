require "spin_line"

def check(actual, expected)
  raise "Expected #{expected.inspect}, got #{actual.inspect}" unless actual == expected
end

def refused
  yield
  "nothing"
rescue ArgumentError => e
  e.message
end

# RFC 7636, appendix B.
challenge = "E9Melhoa2OwvFrEMTJguCHaoeK1t8URWbuGJSstw-cM"
line = SpinLine::SignIn.new("1234567890", "test-secret")
page = "https://access.line.me/oauth2/v2.1/authorize?response_type=code&client_id=1234567890" \
       "&redirect_uri=https%3A%2F%2Fapp.example%2Fback%3Fa%3Db&scope=openid%20profile&state=s%2B1&nonce=n%201" \
       "&code_challenge=#{challenge}&code_challenge_method=S256"
back = "https://app.example/back?a=b"
check(line.address(redirect_uri: back, state: "s+1", nonce: "n 1", challenge:), page)
check(line.address(redirect_uri: back, state: "s+1", nonce: "n 1", challenge:, disable_auto_login: true), "#{page}&disable_auto_login=true")

check(refused { line.address(redirect_uri: back, state: "", nonce: "n", challenge:) }, "state must not be empty")
check(refused { line.address(redirect_uri: back, state: "s", nonce: "", challenge:) }, "nonce must not be empty")
["", "short", "#{challenge}=", "#{challenge}\n"].each do |bad|
  check(refused { line.address(redirect_uri: back, state: "s", nonce: "n", challenge: bad) },
    "challenge must be a SHA-256 in Base64URL without padding")
end

moved = SpinLine::SignIn.new("1", "test-secret", authorize: "http://127.0.0.1:1/authorize")
check(moved.address(redirect_uri: back, state: "s", nonce: "n", challenge:).start_with?("http://127.0.0.1:1/authorize?response_type=code&"), true)
check([line.inspect, line.to_s].any? { |text| text.include?("test-secret") }, false)

puts "Address checks passed"

# An app's own transport.
class Canned
  attr_reader :urls

  def initialize(status, bodies)
    @status = status
    @bodies = bodies
    @urls = []
  end

  def request(_method, url, _headers, _body)
    @urls << url
    SpinLine::Answer.new(@status, @bodies.fetch(@urls.size - 1))
  end
end

id = "U#{"0a" * 16}"
claims = %({"iss":"https://access.line.me","aud":"1","nonce":"n","sub":"#{id}","name":" ユイ ","picture":"https://p.example/y"})
canned = Canned.new(200, ['{"id_token":"t"}', claims])
person = SpinLine::SignIn.new("1", "test-secret", api: "https://line.example", transport: canned)
  .verify(code: "c", redirect_uri: back, verifier: "v", nonce: "n")
check([person.id, person.name, person.picture], [id, "ユイ", "https://p.example/y"])
check(canned.urls, ["https://line.example/oauth2/v2.1/token", "https://line.example/oauth2/v2.1/verify"])

# Nothing is sent without a secret, or when the browser came back without its part.
silent = Canned.new(200, [])
[["", "n", "v", "c"], ["test-secret", "", "v", "c"], ["test-secret", "n", nil, "c"], ["test-secret", "n", "v", ""]].each do |secret, nonce, verifier, code|
  SpinLine::SignIn.new("1", secret, transport: silent).verify(code:, redirect_uri: back, verifier:, nonce:)
  raise "Expected a refusal"
rescue SpinLine::SignIn::NotConfigured
  check(secret, "")
rescue SpinLine::SignIn::BadCredential => e
  check([secret, e.status], ["test-secret", 0])
end
check(silent.urls, [])

puts "Verify checks passed"

# Signed with Python's hmac.
body = '{"destination":"U1","events":[{"type":"message","message":{"type":"text","text":"こんにちは😀"}},{"type":"brandNew"}]}'
signature = "poOjZnlpost6OqFlmuzbPy2M4VSlNydyTqwqbTQUqBM="
check(SpinLine::Webhook.signed?("test-secret", signature, body), true)
check(SpinLine::Webhook.signed?("test-secret", signature, body.b), true)
[["other", signature, body], ["", signature, body], ["test-secret", nil, body], ["test-secret", "", body], ["test-secret", signature[1..], body],
 ["test-secret", signature.swapcase, body], ["test-secret", signature, body.sub("U1", "U2")]].each do |secret, given, text|
  check(SpinLine::Webhook.signed?(secret, given, text), false)
  SpinLine::Webhook.events(secret, given, text)
  raise "Expected a refusal"
rescue SpinLine::Webhook::BadSignature => e
  check(e.message, "The webhook's signature is wrong")
end
events = SpinLine::Webhook.events("test-secret", signature, body.b)
check(events.map { |event| event["type"] }, %w[message brandNew])
check(events[0]["message"]["text"], "こんにちは😀")
check(SpinLine::Webhook.events("test-secret", "Va12JSFB+Fs03rxzdvh7icVLk546dmNGSrPkkClJW/U=", '{"events":[]}'), [])
check(SpinLine::Webhook.events("test-secret", "ail9oa8r2s+op+b+3Qc7R36QJ9q8HDiY/6EX0uhxm8w=", "[]"), [])

puts "Webhook checks passed"
