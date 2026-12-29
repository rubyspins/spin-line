require_relative "../../lib/spin_line"

BACK = "https://app.example/back?a=b"

def check(actual, expected)
  raise "Expected #{expected.inspect}, got #{actual.inspect}" unless actual == expected
end

def sign_in(line, code) = line.verify(code:, redirect_uri: BACK, verifier: "fixture-verifier", nonce: "fixture-nonce")

# "bad" or "down", with the status. No error may show the secret, a token, the code or the verifier.
def failure(line, code)
  sign_in(line, code)
  "nothing"
rescue SpinLine::SignIn::Error => e
  shown = "#{e.message} #{e.inspect} #{e.full_message}"
  raise "An error for #{code} leaked request data" if shown.include?("fixture-") || e.cause

  "#{e.is_a?(SpinLine::SignIn::BadCredential) ? "bad" : "down"} #{e.status}"
end

api = ARGV.fetch(0)
line = SpinLine::SignIn.new("fixture-id", "fixture-secret", api:)
id = "U#{"0a" * 16}"
good = sign_in(line, "good")
check([good.id, good.name, good.picture], [id, "ユイ", "https://profile.example/y"])
%w[bare blank].each do |code|
  person = sign_in(line, code)
  check([person.id, person.name, person.picture], [id, nil, nil])
end

%w[wrong-iss wrong-aud wrong-nonce no-nonce wrong-sub long-sub no-sub no-token].each { |code| check([code, failure(line, code)], [code, "bad 200"]) }
%w[used unverified].each { |code| check([code, failure(line, code)], [code, "bad 400"]) }
%w[no-json list no-text].each { |code| check([code, failure(line, code)], [code, "down 200"]) }
{ "busy" => 429, "down" => 503, "verify-down" => 500 }.each { |code, status| check(failure(line, code), "down #{status}") }

short = SpinLine::Transport.new(0.15)
check(failure(SpinLine::SignIn.new("fixture-id", "fixture-secret", api:, transport: short), "slow"), "down 0")
untrusted = SpinLine::SignIn.new("fixture-id", "fixture-secret", api: ARGV.fetch(1))
check(failure(untrusted, "good"), "down 0")
check(SpinLine::Answer.new(200, "fixture-token").inspect.include?("fixture-token"), false)
puts "Fake LINE checks passed"
