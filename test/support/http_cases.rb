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

def refusal(bot, path, retry_key: nil)
  bot.call("POST", path, {}, retry_key:)
  raise "Expected #{path} to fail"
rescue SpinLine::Client::Error => e
  raise "An error for #{path} leaked request data" if "#{e.message} #{e.inspect} #{e.full_message}".include?("fixture-") || e.cause

  e
end

bot = SpinLine::Client.new("fixture-token", api:)
check(bot.inspect.include?("fixture-token"), false)
text = { "type" => "text", "text" => "やあ😀" }
sticker = { "type" => "sticker", "packageId" => "1", "stickerId" => "2" }
check(bot.reply("r", "やあ😀"), ["POST", "/v2/bot/message/reply", { "replyToken" => "r", "messages" => [text] }, nil])
check(bot.push("U1", ["やあ😀", sticker], silent: true, retry_key: "k"),
  ["POST", "/v2/bot/message/push", { "to" => "U1", "messages" => [text, sticker], "notificationDisabled" => true }, "k"])
check(bot.multicast(%w[U1 U2], sticker), ["POST", "/v2/bot/message/multicast", { "to" => %w[U1 U2], "messages" => [sticker] }, nil])
check(bot.broadcast("やあ😀", retry_key: "k"), ["POST", "/v2/bot/message/broadcast", { "messages" => [text] }, "k"])
check(bot.validate("push", "やあ😀"), ["POST", "/v2/bot/message/validate/push", { "messages" => [text] }, nil])
check(bot.info, ["GET", "/v2/bot/info", nil, nil])
check(bot.quota, ["GET", "/v2/bot/message/quota", nil, nil])
check(bot.quota_used, 7)
check(bot.profile("U/1")[1], "/v2/bot/profile/U%2F1")
check(bot.group("C1")[1], "/v2/bot/group/C1/summary")
check(bot.group_member("C1", "U1")[1], "/v2/bot/group/C1/member/U1")

invalid = refusal(bot, "/invalid")
check([invalid.status, invalid.reason, invalid.details[0]["property"]], [400, "Bad fixture-secret", "messages[0].text"])
{ "/unauthorized" => 401, "/again" => 409, "/limit" => 429, "/broken" => 500, "/no-json" => 200 }.each do |path, status|
  check(refusal(bot, path).status, status)
end
# With a retry key, 409 says that LINE took the first request.
check(bot.call("POST", "/again", {}, retry_key: "k")["sentMessages"], [{ "id" => "1" }])
check(refusal(SpinLine::Client.new("fixture-token", api:, transport: short), "/slow", retry_key: "k").status, 0)
puts "Fake Messaging API checks passed"
