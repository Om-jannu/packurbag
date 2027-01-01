# Security policy

## Reporting a vulnerability

Please report security problems privately, not in a public issue or discussion.

1. Open the repository's **Security** tab and choose **Report a vulnerability** ([direct link](https://github.com/Om-jannu/packurbag/security/advisories/new)). This is GitHub private vulnerability reporting.
2. If that is not possible, email [omjannu2002@gmail.com](mailto:omjannu2002@gmail.com).

Include what you found, the steps to reproduce it, and the version of the app or the part of the server or website affected. Please do not include real personal data, documents or recovery codes.

## What to expect

Packurbag is maintained by one person. I aim to acknowledge a report within about 7 days. Fixing it can take longer, depending on severity and complexity. I will tell you what I decide and, if you want, credit you in the fix. There is no bug bounty.

## Supported versions

Only the latest release receives security fixes. Please check that the problem exists in the [latest release](https://github.com/Om-jannu/packurbag/releases/latest) before reporting.

## Scope

In scope:

- The Android app (`mobile/`), including how it stores and encrypts data on the phone.
- The API server (`server/`): authentication, authorization, input validation, data exposure.
- The website (`web/`).
- The build and release workflows in `.github/`.

Out of scope:

- The server's URL being public. The app has to reach it, so the URL is not a secret. Protection comes from authentication, rate limits and input validation.
- Denial of service through heavy traffic or load testing. The server runs on a free plan, and please do not test it that way.
- Reports that need a rooted or already compromised phone, or physical access to an unlocked phone.
- Vulnerabilities in third-party services (GitHub, Render, Vercel, Groq) that do not come from how Packurbag uses them. Report those to the provider.
- Missing best-practice headers or settings with no demonstrated impact, and automated scanner output without a working proof.

Please test only with your own accounts and data.
