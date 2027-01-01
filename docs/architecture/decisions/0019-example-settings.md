# 0019. Keep public setup examples out of service requests

Proposed on December 30, 2026. Clarifies [0008](0008-app-attest-gateway-tokens.md)
and [0012](0012-cloudkit-and-service-controls.md).

## Context

Someone can build the app to try a manual move by copying the
[example settings](../../../ios/Config/Secrets.example.xcconfig).
The example has a local address and a nonempty public token. The
[gateway example](../../../.env.example) uses different placeholders.
Checking only one exact string on the server left the other usable
as a configuration value. The phone also treated an unfinished
example as a configured client.

## Decision

Reserve the prefix `replace-with-` for examples. Never use it in
a real credential.

- Read the processed [build settings](https://developer.apple.com/documentation/xcode/adding-a-build-configuration-file-to-your-project)
  once. If the [app configuration](../../../ios/Packages/HomerGateway/Sources/HomerGateway/GatewayClient.swift)
  is unavailable, keep the local record usable. Do not construct a
  gateway authenticator or substitute a default address. The app's
  normal and walkthrough clients both use that decision.
- Without a configured service, show the manual options, leave the
  retry budget alone and decline new PDF permissions. Keep pause and
  individual revocation available. On a later build with service,
  any earlier permission that the person has left in place may still
  allow a retry. A pause survives that change. Resuming never restores
  permissions cleared by a pause.
- Use an absolute service URL with a host, no login, query or fragment.
  Debug accepts HTTP for development and HTTPS. Release requires HTTPS
  and an absent or empty development token. A nonempty Debug token
  must be one entry of at least 32 UTF-16 code units without whitespace
  or a comma. Use a separate development credential for local tests.
- For a configured client, keep the [App Attest support check](https://developer.apple.com/documentation/devicecheck/dcappattestservice/issupported)
  and existing authorization rules. Leave the token empty for App
  Attest alone. Supplying a URL and a token does not grant permission
  to send a document or image. The simulator rehearsal has its own
  app identifier and fake services.
- At [gateway startup](../../../services/gateway/src/env.ts), reject
  example values in the required provider key, every development
  token and every gateway secret. Leave the optional FMCSA lookup
  unavailable with an example key. Never echo a rejected credential.
- In the [evaluation command](../../../packages/evals/src/run-command.ts),
  treat an example as an absent provider key. Validate the requested
  models before opening a folder. An explicit `fake:smoke-1` replay
  only reads the checked-in cases even on a configured machine.
  The [evaluation defaults](../ai-layer.md#evals) can send private
  cases when a real key is supplied.

## Alternatives considered

Removing the token from the example would leave existing copies of
it in local projects. Only checking a development credential at
request time would still let an unfinished project try to set up
App Attest. The service decision comes before either path.

## Consequences

Copying the example is enough to build for offline work. To use the
gateway, review the endpoint, set up the server separately and replace
or remove the placeholder in the private Debug configuration. Keep
example files in version control and real settings out. Do not share
a Debug app containing a credential.

The [client tests](../../../ios/Packages/HomerGateway/Tests/HomerGatewayTests/AppServiceConfigurationTests.swift)
and [service tests](../../../services/gateway/test/env.test.ts)
exercise settings in isolation. The [product check](../../testing/ios-resources.md)
inspects actual Release and rehearsal settings. None can establish
control of the service, validate a live credential, confirm a
recipient or replace an independent security review. Maps, iCloud,
outside links and system sharing have separate controls.
