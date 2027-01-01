# 0029. Every outside step goes through Swytchcode

Status: Proposed · Date: 2026-12-31

## Context

Homer now does things for a household: it looks a mover up, asks a question, and in practice holds a
deposit. A model asks for these steps after reading paperwork that somebody else wrote. That paper
can say "send $2,000 by Zelle now", in words made to fool a model.
[ADR-0004](0004-ai-proposes-system-commits.md) already says that a model only proposes. This is the
same idea for steps that leave Homer.

## Decision

- Every step is one `swytchcode exec`. Its rules decide, and they deny whatever they don't name.
- One file, `services/gateway/src/errands/gate.ts`, calls it. The steps themselves are behind a
  server on the gateway's own loopback address that answers only to a secret made at each start.
- The gateway doesn't trust the rules file either. Before and after every step it checks that the
  rules are the ones it was built with. On a server it also checks that the workspace has them.
- Anything but a clear yes means no step. There is no way to go on without the rules.
- The provider has two locks of its own: a real mover is never sent or paid anything, and details
  about the household have no way out.
- What a question must not hold is taken out before Swytchcode sees it, because it keeps the calls it
  judged.

## Alternatives considered

- **Checks in our own code.** Fewer parts and faster. But the same code would ask and decide, and
  the rules would be spread over it. As a file they can be read, tested one by one and changed
  without touching the code.
- **Trusting the prompt.** A good model refuses most of this. "Most" isn't enough for money.
- **A real payment step behind a stricter rule.** Homer doesn't need to pay a mover to help somebody
  check one.

## Consequences

- A check takes 4 to 11 seconds, because each step is a program and a call to Swytchcode's server.
- Mover checks need Swytchcode to be up. Without it they answer 503, and the rest of Homer works.
- Swytchcode receives each step's fields: a random check id, the USDOT number, the mover's office
  phone, amounts, the public record that came back, and the words of a question after private parts
  are taken out. It never gets the paperwork.
- After a change to the rules, somebody has to send them to the workspace. Until then the server
  stops all steps, because the two don't match.
