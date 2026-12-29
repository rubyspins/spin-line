# frozen_string_literal: true

require "json"
require "uri"
require_relative "transport"
require_relative "version"

module SpinLine
  # The Messaging API, as a bot. Messages are texts or Hashes as in LINE's reference.
  # `silent` sends without a notification.
  # :reek:BooleanParameter
  class Client
    API = "https://api.line.me"

    # `status` is LINE's HTTP status, or 0 when there was no answer: the message may have been sent then. `reason` and
    # `details` are LINE's words, and stay out of the message.
    class Error < StandardError
      attr_reader :status, :reason, :details

      def initialize(status, reason = "", details = [])
        @status = status
        @reason = reason
        @details = details
        super(status.zero? ? "LINE did not answer" : "LINE answered HTTP #{status}")
      end
    end

    def initialize(token, api: API, transport: Transport.new)
      @token = token
      @api = api
      @transport = transport
    end

    def inspect = "#<SpinLine::Client>"
    alias to_s inspect

    # Free, and works once, soon after the event with the token.
    def reply(token, messages, silent: false) = send_messages("reply", { "replyToken" => token }, messages, silent, nil)

    # These three count towards the monthly quota, once for each person. To try one again after an error, give both calls
    # the same `retry_key`, a UUID: LINE then sends it once.
    def push(to, messages, silent: false, retry_key: nil) = send_messages("push", { "to" => to }, messages, silent, retry_key)
    def multicast(ids, messages, silent: false, retry_key: nil) = send_messages("multicast", { "to" => ids }, messages, silent, retry_key)

    # To every friend of the bot.
    def broadcast(messages, silent: false, retry_key: nil) = send_messages("broadcast", {}, messages, silent, retry_key)

    # Raises Error with `details` unless LINE would take the messages. `way` is reply, push, multicast or broadcast.
    def validate(way, messages) = call("POST", "/v2/bot/message/validate/#{way}", { "messages" => listed(messages) })

    def info = call("GET", "/v2/bot/info")
    def quota = call("GET", "/v2/bot/message/quota")
    def quota_used = call("GET", "/v2/bot/message/quota/consumption").fetch("totalUsage")
    def profile(user) = call("GET", "/v2/bot/profile/#{part(user)}")
    def group(id) = call("GET", "/v2/bot/group/#{part(id)}/summary")
    def group_member(group, user) = call("GET", "/v2/bot/group/#{part(group)}/member/#{part(user)}")

    # Any other request of the API. Returns the parsed JSON.
    def call(method, path, body = nil, retry_key: nil)
      answer = send_once(method, "#{@api}#{path}", headers(body, retry_key), body ? JSON.generate(body) : "")
      status = answer.status
      record = decode(answer.body)
      # 409: LINE took the first request with this key.
      return record if (status >= 200 && status < 300 && record) || (status == 409 && retry_key)

      raise refusal(status, record)
    end

    private

    def headers(body, retry_key)
      headers = { "authorization" => "Bearer #{@token}", "user-agent" => "spin-line/#{VERSION}" }
      headers["content-type"] = "application/json" if body
      headers["x-line-retry-key"] = retry_key if retry_key
      headers
    end

    def send_messages(way, to, messages, silent, retry_key)
      body = to.merge("messages" => listed(messages))
      body["notificationDisabled"] = true if silent
      call("POST", "/v2/bot/message/#{way}", body, retry_key:)
    end

    def listed(messages)
      list = messages.is_a?(Array) ? messages : [messages]
      list.map { |message| message.is_a?(String) ? { "type" => "text", "text" => message } : message }
    end

    def part(id) = URI.encode_www_form_component(id)

    def refusal(status, record)
      return Error.new(status) unless record.is_a?(Hash)

      details = record["details"]
      Error.new(status, record["message"].to_s, details.is_a?(Array) ? details : [])
    end

    # nil when that is no JSON.
    def decode(body)
      JSON.parse(body.dup.force_encoding(Encoding::UTF_8))
    rescue JSON::ParserError
      nil
    end

    def send_once(method, url, headers, body)
      answer = @transport.request(method, url, headers, body)
      Answer.new(answer.status, answer.body)
    rescue StandardError
      raise Error.new(0), cause: nil
    end
  end
end
