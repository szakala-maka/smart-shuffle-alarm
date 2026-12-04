# Online Random Alarm backend (P2)

This backend downloads while the application is open. It hands verified local
file URIs to the schedule-time planner. Native ringing consumes the persisted
plan and its local/bundled fallback chain; it must never invoke this downloader.
Discover sounds provides opt-in search and downloads, registering verified files
in the sound library and Online finds collection. Initial main quality CI passed
before presentation implementation began.

## Public API and wiring

Import `lib/features/online/online.dart`. Construct one `OnlineAudioService` per
cache/store and inject its provider list, `OnlineHttp`, `OnlineAudioFiles`,
`OnlineAudioValidator`, `OnlineAudioStore`, and optional clock.

Production adapters:

- `WikimediaCommonsProvider(transport)`: keyless official Commons Action API.
- `OnlineHttp(client: http.Client(), userAgent: descriptiveAppAndContact)`:
  caller owns and closes the client. Supply an identifying version and a real
  project/contact URL, as required by Wikimedia's User-Agent policy. The
  production client must honor `AbortableRequest` (`http`'s IOClient does).
- `LocalOnlineAudioFiles.open()`: durable application-support `online-audio/`
  directory; caller may instead inject a dedicated `Directory`.
- `JustAudioOnlineValidator()`: loads the staged local file in a separate
  `just_audio` player, requires positive duration and disposes it. No playback
  starts. Codec support is platform dependent.
- `DriftOnlineAudioStore(database)`: existing document API; separate
  `online_cache`, `online_settings`, `online_played` collections, no migration.
  Records retain full source, creator, credit and license metadata. It does not
  automatically add cache entries to the shared sound library; the caller uses
  the returned verified `Sound` and includes its ID in planning.
- `SecureProviderCredentials(FlutterSecureStorage())`: optional user-supplied
  credentials for future providers; `read(providerId)` and
  `write(providerId, keyOrNull)` (null deletes). Commons does not use a key.

Service operations:

| API | Behavior |
| --- | --- |
| `settings()`, `saveSettings(settings)` | Durable opt-in, provider ID, cache byte budget, download cap, exclude-played. Saving applies eviction. Default networking disabled. |
| `search(query, limit: 10, cancellation: token)` | Foreground provider search; removes unsupported and played results. Commons permits 1–10 results and a nonempty query of at most 200 characters. |
| `download(track, pinned: false, cancellation: token)` | Download, verify and cache; returns metadata. Intact cache hits avoid HTTP. |
| `list()` | Cache metadata (not a promise that an externally deleted file still exists). |
| `resolveCachedOrFallback(id, fallback: sound)` | **Always offline**: size/hash verification and local URI, or local/bundled fallback. Works when network opt-in is off. Updates LRU access time. |
| `prefetchOrFallback(track, fallback: sound, cancellation: token)` | Foreground convenience; download failures select local/bundled fallback. Cancellation propagates. Never use as a ring-time API. |
| `markPlayed(cacheId)` | Persist provider/track identity independently of file eviction; replay native ring events through this before replenishing the pool. |
| `pin(id, bool)`, `protectScheduled(ids)` | Pin user-retained audio or persist scheduled/active sound protection. |
| `evict()` | Apply the shared `CachePolicy`; returns IDs, remaining bytes and `withinBudget`. Protected files may legitimately keep usage above a reduced budget. |
| `remove(id)` | Delete unprotected, unpinned cache entry/file; refuses scheduled or pinned audio. |

`OnlineCancellation.cancel()` interrupts requests and backoff and cancels local
validation. Operations waiting in the mutation queue check cancellation when
started. Once final persistence begins, it completes to maintain coherent
metadata/files. Cache mutations are serialized within one service instance;
multiple writers/isolates must coordinate externally.

Before publishing a native plan, call `protectScheduled` with the union of its
online IDs, all still-pending old plan IDs, and active playback IDs. Remove old
protection only after native replacement/acknowledgment confirms those files
are no longer needed. Online sounds require the same final bundled fallback as
all other sounds. `CacheAwareAlarmPlatform` now protects desired and still-pending
or active files before publishing schedules, retaining protection on failure.
Desired references include both regular entries and alarm definition programs,
including disabled alarms whose pending snoozes may consume another cached
choice. URI references are also matched to durable `online_cache.fileKey`
basenames, so deleting a library `Sound` cannot release native snooze/active
protection or prevent its later playback from being marked played.
Actual cached playback is marked after the application's event transaction,
before native acknowledgment. A shared `OnlineAudioGate` serializes cache
mutations with native schedule publication against the same database object.

## Provider and licensing policy

`OnlineAudioProvider` is pluggable and declares its ID, exact HTTPS media hosts,
source hosts and bounded `search` implementation. The application service
rechecks returned metadata at download time. Future keyed providers must obtain
user keys through the credentials interface; never embed keys or store them in
Drift, settings, logs, or attribution.

Commons calls `https://commons.wikimedia.org/w/api.php` with `generator=search`,
file namespace 6, `filetype:audio`, `prop=imageinfo`, and
`url|size|mime|mediatype|extmetadata`. It requests one revision and at most ten
files, since extended metadata is an expensive API property. Only media type
`AUDIO` and supported audio MIME types survive filtering. There is deliberately
no pagination loop or unbounded attempt to fill a result quota.

Licensing is a strict, conservative allowlist of explicit `LicenseShortName`
and matching `LicenseUrl` pairs, plus nonempty artist metadata:

- `CC0` / `CC0 1.0`: `https://creativecommons.org/publicdomain/zero/1.0/`.
- `Public domain`: `https://creativecommons.org/publicdomain/mark/1.0/`.
- `CC BY 1.0`, `2.0`, `2.5`, `3.0`, or `4.0`: corresponding canonical
  `https://creativecommons.org/licenses/by/<version>/`.

CC BY-SA, NC, ND, unknown, missing, mismatched and insecure URLs are excluded.
No license is inferred from Commons hosting, categories, filenames, uploader,
or a generic website license. Genuine public-domain files lacking explicit
allowlisted metadata are therefore omitted. Multi-license/unrecognized variants
are omitted too. Creator/credit markup becomes bounded plain text; the record
retains creator, credit, exact license name/URL and source page URL. Consumers
must display the returned attribution when presenting the downloaded work.

## Download and cache guarantees

Requests use HTTPS and exact provider-owned host allowlists. User-info,
nonstandard ports, URL fragments and every redirect are rejected. The Commons
download host is only `upload.wikimedia.org`; the source/API host is only
`commons.wikimedia.org`. A trusted-to-local redirect is never followed.

Metadata responses are capped at 512 KiB. Audio defaults to 20 MiB per file
(configurable 1 byte–64 MiB); cache defaults to 128 MiB (configurable up to
1 GiB). Both advertised Content-Length and actual streamed bytes are bounded.
Downloads must match provider-declared byte size when supplied. Requests have a
20-second total deadline per attempt, including headers and body (configurable
up to 60 seconds). Network failures, truncation, HTTP 408/429/5xx retry at most
three total attempts, with 250 ms and 500 ms backoff; permanent errors do not.
Dart IOClient can decompress gzip while preserving the original transfer-length
header. Exact length comparison therefore applies to identity responses; both
advertised transfer size and the actual decoded stream remain bounded. This
avoids rejecting intact compressed metadata or accepting oversized expansion.
MediaWiki JSON-level API errors are surfaced without an additional retry loop.

SHA-256 is calculated and stored for every accepted download. If a provider
supplies expected SHA-256, it must match. Commons' imageinfo does not supply
SHA-256; a locally measured digest detects subsequent corruption, but does not
claim independent publisher authenticity. SHA-1 is not relabeled SHA-256.

The service validates MIME, writes/flushed staged bytes, validates the local
audio through an injected decoder, then renames within the cache filesystem
and publishes metadata. Failed validation and ordinary commit/metadata failures
clean staged/new files. Paths use generated SHA-256 names, never remote names.
Only files staged by the file adapter can be committed/discarded. Read sizes
are bounded too, and offline resolution hashes the file again before planning.
`AlarmService` repeats offline eligibility and size/SHA-256 verification before
every new plan, including refreshes and publication-conflict replans. Previously
registered library entries do not bypass metadata checks. Played identities are
excluded according to the current policy before the planner sees available
sounds; disabling networking still allows intact offline files. Invalid files
remain retained when protected, but are ineligible for new plans.

The shared domain `CachePolicy` supplies LRU eviction and played priority.
Persisted scheduled IDs and pins override eviction and explicit removal. A new
download is rejected before deleting existing files when protected content
leaves insufficient space. Exclude-played history survives file eviction;
pinned played files remain retained but are not selected for new plans.

SQLite and filesystem rename cannot be one cross-resource transaction. A hard
process/power failure between rename and metadata can leave an orphaned file or
staging directory. Opening Discover reconciles metadata, library and native
pending/active references under the shared gate, then sweeps only unreferenced
generated cache filenames and abandoned staging audio. Links, unknown files
and active staging files are retained. Cleanup is skipped when reconciliation
reports an error. Orphans remain outside the metadata budget until that safe
reconciliation runs. Missing/corrupt
published files resolve to bundled fallback. Files can still disappear after
planning, so native fallback is mandatory. Storing an audio file does not make
it compatible with iOS notification sound limits/conversion; the caller must
apply the platform scheduling policy.

## Official sources

Fetched 2026-12-04 using public-page retrieval (not a live audio download):

- [MediaWiki API:Imageinfo](https://www.mediawiki.org/wiki/API:Imageinfo):
  `url`, `size`, MIME, media type, extended metadata and metadata filters;
  cautions about requesting only a few extended-metadata results.
- [MediaWiki API:Search](https://www.mediawiki.org/wiki/API:Search): generator
  search, namespace and result limit parameters.
- [Commons:Licensing](https://commons.wikimedia.org/wiki/Commons:Licensing):
  file licensing context; individual metadata still controls acceptance.
- [Wikimedia User-Agent policy](https://foundation.wikimedia.org/wiki/Policy:Wikimedia_Foundation_User-Agent_Policy):
  descriptive application identity and contact information.

## Validation status

Executed 2026-12-04 on the Windows workstation:

- **Unit-tested:** `flutter test --no-pub test/online --concurrency=1` —
  **34 passed**, exit 0. Injected clients/decoders exercise strict licensing,
  malicious URLs, redirect rejection, response and file limits, expected
  checksum validation (including cache hits), corruption, fallback, cancellation,
  bounded retries, LRU, played history and pinned/scheduled protection.
- **Integration-tested (local storage, injected network/decoder):** the same
  suite includes real filesystem staging/rename/removal, real SQLite metadata
  reopen, and service + filesystem + in-memory Drift cache verification. Secure
  storage is mocked, so its native security properties are not tested.
- **Static validation:** direct Dart SDK `dart.exe analyze
  lib/features/online test/online` — no issues, exit 0; `dart.exe format
  --output=none --set-exit-if-changed lib/features/online test/online` —
  11 files checked, zero changes, exit 0.

**Integration-tested (live API search only):** `dart run tool/commons_smoke.dart`
completed successfully, returning one compatible, licensed result on 2026-12-04.
No live audio file was downloaded by that smoke check.

**Unit/integration-tested:** the parent cache-aware platform, gate, orphan sweep,
publication-conflict protection and actual-fallback tracking pass as part of the
combined120-backend-test run on2026-12-04. The earlier disk interruption remains a
failed attempt; the later executed run supersedes it.

**Integration-tested:** the later scoped `flutter test test/application test/online
--no-pub --concurrency=1 --reporter expanded` run passed **72 tests** on2026-12-04.
Five new application/cache integration cases verify played-policy replanning,
same-length valid PCM mutation, absent metadata/size mismatch, retained snooze
protection and played acknowledgment after catalog deletion, and program-only
cached choices on disabled definitions. Tests use real files/SQLite and fake
native scheduling; PCM samples are decoded in-process, without platform audio.

**Integration-tested (live transport and desktop decoder):**
`dart run tool/commons_smoke.dart --download <directory> beep` downloaded2176890
bytes of permitted CC BY4.0 audio with attribution and SHA256 metadata. Full
FFmpeg decode succeeded. This verifies live retrieval and desktop decoding,
separately from the injected cache tests and mobile just_audio playback.

Production just_audio codec preparation, OS secure
storage, Android/iOS builds and
physical-device alarm behavior are **not tested** by this backend's injected
tests. Tests never use live networking or platform audio plugins.

## Opt-in live mobile verification

**Emulator integration-tested API36:** the live Commons/cache/native-ring flow
passed on 2026-12-04 (98 seconds after build/install). It downloaded 2,176,890
bytes of permitted CC BY 4.0 Ogg audio by Meyd?n; production just_audio validation,
SHA-256 and stored attribution passed. The test closed its HTTP client and disabled
online discovery before scheduling, observed the actual cached file URI in the
native ring event, then verified dismiss/history, cache protection and played
exclusion. Log: `build/qa/device-live-online-installed-granted.log`.

This test is intentionally opt-in because it uses the public service. It does
not replace deterministic transport/cache tests or establish iOS codec support.
Run it with an installed matching test APK and granted exact/notification access:

```powershell
flutter test integration_test/live_online_audio_test.dart -d emulator-5554 --no-pub --no-uninstall --timeout 240s --dart-define=LIVE_COMMONS=true
```

Flutter 3.50.1 removes integration packages by default on completion. If a prior
run removed this package, install the exact built test target before granting its
permissions; `--no-uninstall` retains it for subsequent checks. Granting before
the package exists fails. Initial runs exposed the compressed-length defect and
this setup error; only the later executed run passed.
