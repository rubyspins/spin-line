# frozen_string_literal: true

require "json"
require "uri"
require_relative "transport"

module SpinLine
  # Who LINE says somebody is. The name and the picture are nil when LINE gave none.
  class Profile
    attr_reader :id, :name, :picture

    def initialize(id, name, picture)
      @id = id
      @name = name
      @picture = picture
    end
  end

  # LINE Login for a server that knows its channel's secret.
  class SignIn
    ISSUER = "https://access.line.me"
    AUTHORIZE = "#{ISSUER}/oauth2/v2.1/authorize"
    API = "https://api.line.me"
    CHALLENGE = /\A[A-Za-z0-9\-_]{43}\z/
    ID = /\AU[0-9a-f]{32}\z/

    # `status` is LINE's HTTP status, or 0 when there was no answer. No message shows a secret, a code or a token.
    class Error < StandardError
      attr_reader :status

      def initialize(status, message)
        @status = status
        super(message)
      end
    end

    # The person did not prove who they are.
    class BadCredential < Error; end
    # LINE is down, busy or answers nonsense: nothing is known about the person.
    class Unavailable < Error; end
    class NotConfigured < Error; end

    def initialize(channel_id, secret, api: API, authorize: AUTHORIZE, transport: Transport.new)
      @channel_id = channel_id
      @secret = secret
      @api = api
      @authorize = authorize
      @transport = transport
    end

    def inspect = "#<SpinLine::SignIn>"
    alias to_s inspect

    # LINE's page to send a person to. The caller makes the state, the nonce and the PKCE verifier (S256) anew for each
    # sign-in, keeps them for the way back, and compares the state then.
    # :reek:BooleanParameter
    def address(redirect_uri:, state:, nonce:, challenge:, disable_auto_login: false)
      raise ArgumentError, "state must not be empty" if state.empty?
      raise ArgumentError, "nonce must not be empty" if nonce.empty?
      raise ArgumentError, "challenge must be a SHA-256 in Base64URL without padding" unless challenge.match?(CHALLENGE)

      query = { "response_type" => "code", "client_id" => @channel_id, "redirect_uri" => redirect_uri, "scope" => "openid profile",
                "state" => state, "nonce" => nonce, "code_challenge" => challenge, "code_challenge_method" => "S256" }
      query["disable_auto_login"] = "true" if disable_auto_login
      # LINE asks for %20 between scopes. A plus sign of a value is %2B by now.
      "#{@authorize}?#{URI.encode_www_form(query).gsub("+", "%20")}"
    end

    # The Profile of who came back with a code. `verifier` and `nonce` are those that the sign-in started with.
    def verify(code:, redirect_uri:, verifier:, nonce:)
      raise NotConfigured.new(0, "LINE sign-in is not configured") if @channel_id.empty? || @secret.empty?
      raise refused(0) if [code, verifier, nonce].any? { |value| value.to_s.empty? }

      token = id_token({ "grant_type" => "authorization_code", "code" => code, "redirect_uri" => redirect_uri,
                         "code_verifier" => verifier, "client_id" => @channel_id, "client_secret" => @secret })
      claims = post("/oauth2/v2.1/verify", { "id_token" => token, "client_id" => @channel_id, "nonce" => nonce })
      expected = { "iss" => ISSUER, "aud" => @channel_id, "nonce" => nonce }
      raise refused(200) unless expected.all? { |claim, value| claims[claim] == value }

      profile(claims)
    end

    private

    def refused(status) = BadCredential.new(status, "LINE credential was refused")

    def id_token(form)
      token = text(post("/oauth2/v2.1/token", form), "id_token")
      token.empty? ? raise(refused(200)) : token
    end

    def profile(claims)
      id = text(claims, "sub")
      raise refused(200) unless id.match?(ID)

      name = text(claims, "name").strip
      picture = text(claims, "picture")
      Profile.new(id, name.empty? ? nil : name, picture.start_with?("https://") ? picture : nil)
    end

    # A member that is a text, or an empty text.
    def text(record, member)
      value = record[member]
      value.is_a?(String) ? value : ""
    end

    # The JSON object that LINE answers a form with.
    def post(path, form)
      answer = send_form("#{@api}#{path}", URI.encode_www_form(form))
      status = answer.status
      raise Unavailable.new(status, "LINE sign-in is unavailable") if status == 0 || status == 429 || status >= 500
      raise refused(status) unless status >= 200 && status < 300

      read(status, answer.body)
    end

    def read(status, body)
      text = body.dup.force_encoding(Encoding::UTF_8)
      record = JSON.parse(text) if text.valid_encoding?
      return record if record.is_a?(Hash)

      raise Unavailable.new(status, "LINE sign-in returned an invalid response")
    rescue JSON::ParserError
      raise Unavailable.new(status, "LINE sign-in returned an invalid response"), cause: nil
    end

    def send_form(url, body)
      answer = @transport.request("POST", url, { "content-type" => "application/x-www-form-urlencoded" }, body)
      Answer.new(answer.status, answer.body)
    rescue StandardError
      raise Unavailable.new(0, "LINE sign-in is unavailable"), cause: nil
    end
  end
end
