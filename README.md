# spin-line

LINE Login, webhooks and the Messaging API for CRuby and Spinel, without gem dependencies.
Install with `gem install spin-line`.

Unofficial: LINE is a trademark of LY Corporation, which has no part in this gem. For every type of
LINE's API as a class, use its own [line-bot-sdk-ruby](https://github.com/line/line-bot-sdk-ruby) on CRuby.

## Sign-in

```ruby
require "spin_line"
require "securerandom"

line = SpinLine::SignIn.new(channel_id, channel_secret)

# Make these anew for each sign-in and keep them in the session.
state, nonce, verifier = Array.new(3) { SecureRandom.hex(32) }
challenge = [OpenSSL::Digest::SHA256.digest(verifier)].pack("m0").tr("+/", "-_").delete("=")
url = line.address(redirect_uri: callback, state:, nonce:, challenge:)

# Back at the callback, compare the state first.
person = line.verify(code:, redirect_uri: callback, verifier:, nonce:)
person.id      # "U" and 32 hex digits
person.name    # or nil
person.picture # an https address, or nil
```

`address` also takes `disable_auto_login: true`. `verify` lets LINE check the id token, then checks the issuer,
channel, nonce and id again. It raises:

- `SignIn::BadCredential`: the person did not prove who they are (401 in most apps).
- `SignIn::Unavailable`: LINE is down, busy or answers nonsense (503).
- `SignIn::NotConfigured`: the channel id or secret is empty.

## Messages

```ruby
bot = SpinLine::Client.new(channel_access_token)
bot.push(user_id, ["Hi", { "type" => "sticker", "packageId" => "446", "stickerId" => "1988" }], retry_key: SecureRandom.uuid)
bot.profile(user_id)["displayName"]
bot.call("POST", "/v2/bot/chat/loading/start", { "chatId" => user_id })
```

| Method | |
| --- | --- |
| `reply(token, messages)` | Free |
| `push(to, messages)`, `multicast(ids, messages)`, `broadcast(messages)` | Count towards the monthly quota for each person. `broadcast` reaches every friend |
| `validate(way, messages)` | Checks messages without sending: `way` is `reply`, `push`, `multicast` or `broadcast` |
| `quota`, `quota_used`, `info`, `profile(user)`, `group(id)`, `group_member(group, user)` | |
| `call(method, path, body)` | Any other request to `api.line.me` |

Messages are texts or LINE's [message objects](https://developers.line.biz/en/reference/messaging-api/#message-objects).
`silent: true` sends without a notification. `Client::Error` has LINE's `status` (0 for no answer), `reason` and `details`.
Nothing is sent twice by itself. After no answer or a 5xx, send again with the same `retry_key` and LINE delivers once.

Uploads, downloads and channel access tokens are not covered yet.

## Webhooks

```ruby
SpinLine::Webhook.events(channel_secret, x_line_signature, raw_body).each do |event|
  bot.reply(event["replyToken"], "Hello") if event["type"] == "message"
end
```

Events are Hashes as in LINE's JSON, new types included. A wrong signature raises `Webhook::BadSignature`;
`Webhook.signed?` takes the same arguments and answers true or false.

## Your own transport

`SignIn` and `Client` take `api:` and `transport:`, an object with `request(method, url, headers, body)` that returns
something with a `status` and a `body`. The default is Net::HTTP with timeouts and TLS checks.
Errors and `inspect` never show a secret, token or code; `reason` and `details` are LINE's own words.

Run `bin/verify --spinel-root /path/to/spinel` and `bin/lint`.
