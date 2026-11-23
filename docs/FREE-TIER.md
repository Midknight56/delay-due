# Delay Due runs at $0

Project `delay-due` is on the Spark plan with no billing account linked. Read back 23 Nov 2026:
`cloudbilling v1 projects/delay-due/billingInfo` HTTP 200, `billingEnabled: false`, `billingAccountName` empty.
With no billing account there is nothing to charge. Past a free limit a call is refused (HTTP 429), never billed.
FP below means the Firebase pricing and quota pages as quoted in the build plan `DELAY-DUE-FIREBASE-PLAN.md`.

## Cloud model calls, read from this project

`python tools/read_quotas.py delay-due` in the kit, 23 Nov 2026 (Service Usage, generativelanguage free tier):

| Model | Requests a minute | Requests a day | Input tokens a minute |
| --- | --- | --- | --- |
| gemini-3.5-flash-lite | 15 | 500 | 250,000 |
| gemini-3.8-flash | 5 | 20 | 250,000 |
| gemini-4-hydrogen | 5 | 20 | 250,000 |

Per signed in person: 10 AI Logic requests a minute (consumer quota override, all 44 region buckets read back 10).
AI Logic needs a signed in person (`trafficFilter.firebaseAuthRequired: true`) and an App Check token (ENFORCED).

## The sums

| Piece | Free allowance | Delay Due use | Result |
| --- | --- | --- | --- |
| On device reads (photo, notice, booking, short letter) | runs on the phone's own chip | no cloud call | $0 |
| Cloud calls (second reader, tariff cards, letter) | 500 + 20 a day on the light list (table above) | about 3 calls per case | 520 / 3 = about 173 cases a day, then 429 and the device answer stays |
| Firestore writes | 20,000 a day (FP) | about 12 per case | 20,000 / 12 = about 1,666 cases a day |
| Firestore reads | 50,000 a day (FP) | about 100 per full sync of 20 cases | 500 full syncs a day |
| Firestore storage | 1 GiB (FP) | under 10 KB a case | about 100,000 cases |
| App Check web (reCAPTCHA Enterprise) | 10,000 assessments a month (FP) | one per token, token life 3600 s | about 10,000 browser hours a month |
| App Check Android (Play Integrity) | 10,000 calls a day (FP) | one per token, token life 3600 s | free tier only |
| Auth (guest and Google) | 50,000 monthly active people (FP) | | $0 |
| Remote Config | 100,000 fetches a day (FP) | one per start | $0 |
| Cloud Functions, Storage | need a paid plan (FP) | not used | photos stay on the phone |

## The check that runs

The kit `billing_gate --project delay-due` fails if a billing account is ever linked. It passed on 23 Nov 2026
(kit `docs/receipts/billing-delay-due-2026-11-23.txt`). Run it again before submit.

Not verified: what reCAPTCHA Enterprise does past 10,000 assessments a month on a project with no billing account.
