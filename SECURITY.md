# Security and privacy

Prizma can interact with desktop windows, local application history and system integrations. Treat all external text and locally supplied theme data as untrusted; keep integrations and outbound access opt-in and bound reads to the required files. Theme packs are declarative appearance data, not executable extensions.

## Reporting a problem

Report a potential vulnerability privately to the maintainer through a verified contact channel or GitHub's private vulnerability reporting if it is enabled. No public reporting email or advisory service has been established in this repository yet. Do not publish exploit details or user data in a public issue. Include affected version/commit, platform, a minimal sanitized reproduction and expected impact. Do not include real credentials, clipboard history, account identifiers, personal paths or logs unless sanitized.

## Scope and releases

There is no published support/EOL commitment or signed stable release yet. Test and preview builds may be incomplete. For development tests, use isolated fixture profiles and private virtual desktop sessions. Those helpers reduce accidental access to live providers; they are not an operating-system security sandbox. Report access violations, unsafe file imports, silent network or permission changes, or failure to restore changed desktop settings particularly promptly.
