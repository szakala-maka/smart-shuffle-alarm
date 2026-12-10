# Releasing

The [v0.1.0 prerelease](https://github.com/szakala-maka/smart-shuffle-alarm/releases/tag/v0.1.0)
is published. Its tagged workflow and actual downloaded artifacts passed the
[acceptance audit](ACCEPTANCE.md). Release-signed Android APK/AAB files were added
on2026-12-10 and verified after download. Use `SHA256SUMS-signed.txt` for these
files. Original debug/unsigned artifacts and their `SHA256SUMS.txt` are retained.
The iOS ZIP remains a simulator app; physical ringing remains not tested.

## Verification gates

`main` must pass formatting, strict analysis and tests. PRs add native Android
and macOS iOS builds. Device acceptance must substantiate the claimed behavior;
never equate a build with ringing reliability. Record exact commands, commit,
CI URLs and verification levels in `docs/PROGRESS.md`. Real iOS ring behavior
requires physical hardware and remains **not tested** until performed.

Create one milestone per version. Release tags are `v<version>` and must match
the version before `+build` in pubspec.yaml. Pre-1.0 releases are prereleases.
The release workflow verifies first, then requires Android and iOS build jobs
before it can publish artifacts. The script refuses stable publication.

## Unsigned artifacts

PR and branch CI without signing secrets emits a debug APK, **unsigned** release
APK and AAB, and an **unsigned simulator .app ZIP**. Tagged publication requires
signed Android release APK/AAB files and fails if signing secrets are missing or
partially configured. The publisher also refuses unsigned or mixed signing
variants. An unsigned APK is not installable until signed. A simulator ZIP is
never an IPA and cannot be installed on a real iPhone.
Names follow `smart-shuffle-alarm-<platform>-<variant>-<version>+<build>.<ext>`.
Never commit generated build artifacts to source control.

## Android signing

Use the existing Gradle environment-only signing contract:

- `ANDROID_KEYSTORE_PATH`
- `ANDROID_KEYSTORE_PASSWORD`
- `ANDROID_KEY_ALIAS`
- `ANDROID_KEY_PASSWORD`

Gradle and CI never generate a release keystore. Provision a permanent key once,
keep its private backup outside the repository, and reuse it for every update.
Never commit the keystore or passwords. To sign locally,
supply those environment variables for `flutter build apk --release` or
`flutter build appbundle --release`. In GitHub, store a base64-encoded keystore
as `ANDROID_KEYSTORE_BASE64` and the three corresponding password/alias values
as repository Secrets. CI decodes it to the runner's temporary directory only.
Artifact names must identify whether signing actually occurred. CI verifies the
APK signature and verifies the AAB against the provisioned keystore and alias
before packaging. `android/release-signing-certificate.sha256` pins the permanent
certificate. Both the supplied keystore and the actual APK signer must match it;
a changed key fails the build. APK16KB native page alignment is checked too.
The public certificate SHA-256 is:

```text
82e839c0440ed55208eacd2973851d771bb3e8b2559b50d71b05a67626c08dad
```

The private key is provisioned in the four repository Actions secrets. Its
private backup stays outside Git, with the credential backup encrypted to the
Windows user profile. The public fingerprint is safe to share; the keystore and
passwords must remain private. Any future identity change needs an explicit
Android signing-key migration, rather than silently replacing this key.

A CI debug preview uses a different signing identity. Android cannot install a
release-signed build over that preview; switching from it requires removing the
preview first, which removes its local alarms/settings. Subsequent release-signed versions can update in place when they
use the permanent key and an increasing version code.

## iOS signing

Unsigned simulator builds require no signing credentials. A real IPA needs the
Apple development team, provisioning profile, certificate and private key on
a macOS runner. Do not generate or claim an IPA without those inputs. Ask for
credentials through the private secret-entry tool when distribution is needed;
do not place them in issues, logs, project memory or source.

## Final checks

After tagged CI, inspect the GitHub Release's prerelease flag, exact target
commit, assets and checksums. Download and inspect artifacts to verify their
platform/signing claims. Never mark an unexecuted build, push or release as
successful. A draft PR or green unit suite is not a released mobile app.
