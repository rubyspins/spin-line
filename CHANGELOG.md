# Changelog

## Unreleased

- Needs Ruby 3.4 or later. Ruby 3.2 has reached the end of its life, and 3.3 does in March 2027.

## 0.1.1

- The gem's files have no `# frozen_string_literal: true`: run Ruby with `--enable-frozen-string-literal` to freeze string literals, as Spinel does.

## 0.1.0

- Sign people in with LINE Login: required state, nonce and PKCE, and errors that tell an outage from a bad code.
- Check webhook signatures and read events.
- Reply, push, multicast, broadcast and validate messages, and read quotas, profiles and groups with the Messaging API.
