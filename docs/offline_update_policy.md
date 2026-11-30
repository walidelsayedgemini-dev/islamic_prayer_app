# Offline update policy

`AppUpdateService` keeps the most recently validated remote update policy in local preferences so an already-published mandatory update can still be enforced when the policy endpoint is unreachable. The policy cache is an injectable `UpdatePolicyCache`, which lets tests exercise online and offline behavior without platform storage.

A remote response is cached only when it is valid JSON with a supported numeric version, a non-negative build number, and an HTTPS update URL whose host is exactly `github.com`, `play.google.com`, or `apps.apple.com`. Only those three normalized policy fields are persisted; unknown response fields, credentials, and device or account information are not stored.

On a request timeout, network exception, or non-200 response, the service validates and applies the saved policy. If there is no readable, valid cached policy, it fails open and allows app startup. A malformed cache also fails open. A successful HTTP response containing an invalid policy is not treated as an offline response: it is not applied, does not overwrite a prior cache, and fails open. Cache writes are best-effort and do not prevent applying a valid online policy.
