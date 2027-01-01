# 0008. App Attest, then short-lived gateway tokens

Status: Accepted · Date: 2026-10-11 · Implements the gateway authorization in ADR-0007

## Context
The gateway spends money on every task and has no accounts (ADR-0007). Internal builds use a shared
development token, and a token baked into an app bundle can't protect a public gateway. App Attest
proves that a request comes from a genuine install of our app on a real Apple device. The gateway
must stay stateless: no database of attested keys.

## Decision
- **Attest once per install.** The app generates an App Attest key (`DCAppAttestService`), asks the
  gateway for a challenge, attests the key over `SHA256(challenge)`, and registers. The gateway
  checks the attestation the way Apple documents: the certificate chain up to the pinned Apple App
  Attestation root, the nonce extension, the key id against the credential certificate's public key,
  the App ID hash (`U7ZH28L48F.fm.svetim.homer`), a zero counter, and the environment (`aaguid`).
- **Challenges are stateless and short-lived.** A challenge is a random nonce plus an expiry (5
  minutes), MACed with a gateway secret. The single instance also remembers used challenges until
  they expire, so a challenge works once.
- **The gateway returns two credentials, both MACed and neither stored:**
  - an **access token** (30 minutes) that every task and lookup route accepts as
    `Authorization: Bearer`. It names the install by a hash of the key id, which also keys the rate
    limiter.
  - a **refresh credential** that carries the attested public key, the key id and the last seen
    counter. The app keeps it in the Keychain. To refresh, the app sends it with an App Attest
    *assertion* over a fresh challenge. The gateway checks the MAC, verifies the assertion signature
    with the carried public key, and requires a higher counter. It then returns a new access token and
    a new refresh credential.
- **Keys are separated by purpose.** One secret (`GATEWAY_TOKEN_SECRET`, a Fly secret, a
  comma-separated list for rotation) derives separate MAC keys for challenges, access tokens and
  refresh credentials (HKDF with distinct labels).
- **Environments.** Release and TestFlight builds use the production App Attest environment. Debug
  builds on a device use development. The gateway accepts development attestations only when
  `GATEWAY_APP_ATTEST_ALLOW_DEVELOPMENT` is set.
- **The dev token remains only for local work.** The simulator has no App Attest, so simulator builds
  use the dev token against a local gateway. A deployed gateway leaves `GATEWAY_DEV_TOKEN` unset once
  App Attest ships, and Release builds never carry a dev token (CI checks this).
- **Paid tasks** later also carry a StoreKit 2 signed transaction (Phase 3). App Attest proves the
  app; StoreKit proves the purchase.

## Alternatives considered
- **An assertion on every request**: strongest binding, but every call pays for an assertion and
  the gateway needs the public key on every request (a store, or a large credential on each call).
- **A database of attested keys**: lets us revoke a single install and enforce counters exactly, at
  the cost of the gateway's statelessness. We can add it if abuse appears.
- **DeviceCheck bits only**: two bits per device. Useful for one-time grants, not for authorization.

## Consequences
- A stolen access token works for up to 30 minutes. A refresh credential is useless without the
  install's Secure Enclave key.
- The counter is enforced only against the credential presented, not globally. Replaying an old
  credential still needs a fresh assertion from the device's key, so the gap is small. It is named in
  the threat model.
- The used-challenge memory is per instance and lost on restart. The 5-minute expiry bounds that gap.
- Reinstalling the app or restoring to a new device means a new key and a new attestation, which
  the app handles automatically.
