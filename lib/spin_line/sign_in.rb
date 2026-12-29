# frozen_string_literal: true

require "uri"

module SpinLine
  # LINE Login for a server that knows its channel's secret.
  class SignIn
    AUTHORIZE = "https://access.line.me/oauth2/v2.1/authorize"
    CHALLENGE = /\A[A-Za-z0-9\-_]{43}\z/

    def initialize(channel_id, secret, authorize: AUTHORIZE)
      @channel_id = channel_id
      @secret = secret
      @authorize = authorize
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
  end
end
