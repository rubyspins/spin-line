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
