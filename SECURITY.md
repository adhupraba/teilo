# Security Policy

## Supported versions

Teilo is in Phase 0 repository-foundation development and has no production release yet. Security
fixes are applied to the default branch and to the latest released minor version once releases
begin. The current development version is recorded in `VERSION`.

## Reporting a vulnerability

Do not open a public issue, discussion or pull request for a suspected vulnerability, and do not
include exploit details, secrets or personal data in public channels.

Report vulnerabilities privately through GitHub private security advisories for this repository:

<https://github.com/OWNER/teilo/security/advisories/new>

The `OWNER/teilo` placeholder is replaced with the real GitHub organization or owner when the
repository is published. If GitHub private advisories are unavailable, contact the repository
maintainers privately through the hosting organization rather than by public issue.

Please include:

- A description of the issue and its potential impact.
- Steps to reproduce or a proof of concept, using synthetic data only.
- Affected versions or commit, and any suggested mitigation.

## Scope

In scope includes, for example:

- Authentication and authorisation flaws in the Teilo server and sync API.
- Group membership, invitation or data-isolation bypasses.
- Exposure of tokens, credentials, personal data or secrets in logs, errors or repository files.
- Flaws in the Flutter app that leak local data or bypass local safeguards.
- Vulnerabilities in deployment and self-hosting configuration shipped by this repository.

Out of scope includes vulnerabilities in third-party services or dependencies that are already
reported upstream, and social-engineering or physical attacks. We still welcome a note so we can
track upstream fixes.

## Handling secrets and personal data

- Never commit secrets, tokens, credentials, `.env` files or private keys to the repository.
- Never paste secrets, tokens, personal data or production data into issues, pull requests, test
  fixtures, logs or screenshots.
- Use synthetic data and `example.com` addresses in reports and examples.
- Contributors and maintainers should rotate any credential that may have been exposed and remove
  it from history as appropriate.

We aim to acknowledge reports promptly and coordinate disclosure with the reporter. Please allow
time for a fix before public disclosure.
