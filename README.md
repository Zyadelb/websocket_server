```
# websocket_server

A chat and calling server written in Odin. Beta: built to prove the design and
learn the concurrency, not to run in production.

- websocket-server/ - JWT auth, Argon2 password hashing via libsodium, OpenSSL,
  Postgres access, routing, and WebRTC signalling for the calling side. Includes
  login and registration tests.
- websocket-blocking/ and websocket-threading/ - the same server built both ways,
  to compare the two concurrency models.
- websocket-test1/, websocket-test2/ - earlier experiments.
- Test.html - a small browser client for manual testing.
```
