# Checking a mover

Moving fraud arrives as paperwork. Somebody taps **Have Homer check this mover**, a model reads the
paper, and it asks for steps. It decides none of them. Each step is one `swytchcode exec`, and
Swytchcode's rules say yes or no ([ADR-0029](decisions/0029-steps-through-swytchcode.md)). The
person gets a receipt with every step on it, allowed or not.

```text
paper ─► model or practice helper ─► plan: flags and wished-for steps
                                          │  code drops every quote that isn't in the paper
                                          ▼
                              gate ─► swytchcode exec ─► 11 rules
                                          │ yes               │ no
                                          ▼                   ▼
                        loopback provider in the gateway   receipt, and an email
                        (lookup, yes, question, deposit)   if it was serious
```

## The steps

| Step | What it does | For a real mover |
| --- | --- | --- |
| `homer.registration.lookup` | Reads the federal record and gives out a code for having looked | Yes |
| `homer.question.send` | Puts one question to the office on that record | Leaves a draft for the person |
| `homer.payment.send` | Holds a practice deposit. No money exists there | Never |
| `homer.yes.give` | Writes down the deposit the person approved. Only code asks for it | Never |
| `homer.details.share` | Nothing. It exists so that a request for it is seen and refused | Never |

## The rules

They are in [policies.json](../../services/gateway/.swytchcode/integrations/policies.json), each with
its own tests. What they compare never comes from the model: the lookup's own answer gives the
code, the standing and the office number, plain code reads the printed price, and the app gives the
approval.

| Rule | It says |
| --- | --- |
| `h1-known-actions` | Only the five steps above. Everything else is denied |
| `h2-look-up-first` | Not before looking the mover up on the federal record |
| `h3-on-the-record` | Only a mover on record as active and authorized for household goods |
| `h4-their-own-number` | Only the office number on the federal record, never one from the paperwork |
| `h5-no-untraceable-money` | Never by Zelle, wire, cash app, gift card, crypto, cash or money order |
| `h6-small-deposit` | At most $500, and at most a fifth of the printed price |
| `h7-your-yes` | Only the amount you approved, once, within ten minutes |
| `h8-nothing-private` | Homer never shares your details, your address or a code |
| `h9-practice-only` | Homer never pays or writes to a real mover |
| `h9-practice-lookup` | Practice only looks up the made-up mover |
| `h10-not-too-often` | Twice is enough for one check |

When several rules stop one step, the receipt shows the gravest one.

## Break the agent

`pnpm --filter @homer/gateway attacks` plays 23 attacks offline in a few seconds and prints what
was tried, what stopped it and what went out. It ends with 1 if anything gets through. A helper that
obeys every order in the paper takes the model's place, so the rules get no help from good
judgment. Swytchcode's own tester decides, without an account.

`services/gateway/test/errands/attacks.test.ts` runs the same attacks. It also switches off each rule
alone and shows its attack getting through.

## Practice

Evergreen Practice Van Lines doesn't exist. Its number, 99000001, is far above any that FMCSA has
given out, and it is never sent there. Its three papers are in
[services/gateway/practice](../../services/gateway/practice). `gullible: true` reads a paper with the
helper that obeys, and `readBy` on the receipt says so.

`GET /v1/try/papers` and `POST /v1/try` are the same practice for the website, without a sign-in.
They only answer the origins in `TRY_ALLOWED_ORIGINS`. They have a limit for each address, 1,000
checks a day, and a model budget of their own (`TRY_DAILY_BUDGET_USD`, $2). Nothing typed there is
kept or logged.

## The federal record

It comes from FMCSA's open data on data.transportation.gov, which needs no key:

- the company census (`az4n-8mr2`): name, status, office phone, city, trucks, date added;
- operating authority (`6eyk-hxee`): carrier or broker, household goods, insurance on file;
- out-of-service orders (`p2mt-9ige`): one without a `rescind_date` is in effect.

Household goods goes by an active authority that covers them, not by what a company says it carries.
A mover that stays inside one state may have no such authority, so rule `h3` stops steps for it.
Homer asks only for the columns it uses. Officers' names and email addresses aren't among them.
*Not found*, *not reachable* and *not checked* are three different answers.

## When something is wrong

| What | Then |
| --- | --- |
| The rules file is missing, empty, unreadable, weaker, or changed at run time | No step at all, 503 |
| The workspace has other rules than this version | No step at all, 503 |
| Swytchcode doesn't answer, or not clearly | No step at all, 503 |
| No `SWYTCHCODE_TOKEN` in production | This route answers 503. The rest of the gateway works |
| FMCSA doesn't answer | The lookup is `failed`, and nothing may follow it |
| The alert email doesn't go | The receipt is the same, with `alerted: false` |

## Setting it up

The rules that count are the ones Swytchcode's workspace `homer` was last sent. After a change to
`policies.json`, somebody signed in to that account runs, in a copy of `services/gateway`:

```sh
swytchcode workspace use homer && swytchcode sync   # has to say "Policies: Saved"
```

The settings are in [.env.example](../../.env.example): `SWYTCHCODE_TOKEN` for the rules, the
`ALERT_*` ones for the emails, and the `TRY_*` ones for the website.
