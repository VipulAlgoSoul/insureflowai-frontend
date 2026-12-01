# InsureFlowAI — Flutter mobile app

Flutter client for the existing InsureFlowAI Django backend. **Sign-in** and the
**home dashboard** are implemented; everything else is deliberately stubbed
behind a single placeholder so the app's shape is visible without pretending
screens exist.

## It has no database of its own

Users, members and subscriptions live in the backend's **PostgreSQL** instance —
the same one the Django site uses. This app is a pure API client.

The only thing stored on-device is the SimpleJWT access/refresh pair, in
platform secure storage (`lib/core/network/token_store.dart`): Keystore-backed
on Android, Keychain on iOS. That is a cache of a server-issued credential, not
app data.

Sign-in uses **the same email and password as the web/mobile UI** — the
backend's `USERNAME_FIELD` is `email`, and both clients authenticate the same
`users_customuser` row. There is no separate app account.

## Running it against the local backend

1. Start the backend (Postgres on `localhost:5433` per its `.env`):
   ```bash
   cd ../insureflowai && source .venv/bin/activate && python manage.py runserver
   ```
2. Run the app:
   ```bash
   flutter run
   ```

The base URL is resolved per platform in `lib/core/config/app_config.dart`:

| Target                  | Base URL                 | Why                                        |
| ----------------------- | ------------------------ | ------------------------------------------ |
| Android emulator        | `http://10.0.2.2:8000`   | Host loopback alias as seen by the emulator |
| iOS simulator / desktop | `http://localhost:8000`  | Shares the host network stack               |
| Physical device         | override (below)         | Neither alias resolves to your machine      |

For a physical device, pass your LAN IP:

```bash
flutter run --dart-define=IFA_API_BASE_URL=http://192.168.1.20:8000
```

Cleartext HTTP is scoped to dev hosts only — `android/app/src/main/res/xml/network_security_config.xml`
and the `NSExceptionDomains` entry in `ios/Runner/Info.plist`. It is **not**
enabled app-wide, so a real deployment must be HTTPS.

## API contract

Verified against the running backend, not inferred from the code:

| Method | Path                       | Request              | Response                        |
| ------ | -------------------------- | -------------------- | ------------------------------- |
| POST   | `/api/v1/auth/login/`      | `{email, password}`  | `200 {access, refresh}` / `401 {detail}` |
| POST   | `/api/v1/auth/token/refresh/` | `{refresh}`       | `200 {access, refresh}`         |
| GET    | `/api/v1/auth/profile/`    | Bearer               | `{status, user{…}}`             |
| GET    | `/api/v1/dashboard/stats/` | Bearer               | `{status, data{…}}`             |

Two backend behaviours the client has to respect:

- **`ROTATE_REFRESH_TOKENS: True`** — refreshing returns a *new* refresh token.
  Both halves are persisted; dropping the new one strands the session at the
  old token's expiry.
- **No token blacklist** (`BLACKLIST_AFTER_ROTATION: False`, `token_blacklist`
  not installed) — so there is nothing to revoke against and sign-out is
  local-only. If a revoke endpoint is added, call it in
  `AuthRepository.signOut`.

Token refresh and replay-on-401 live in `lib/core/network/api_client.dart`.
Concurrent 401s are coalesced onto one refresh call, and a replayed request
carries a loop guard so a second 401 surfaces as a real error.

## Matching the mobile web UI

The design is transcribed from the Django side rather than reinvented:

- **Colours** — `lib/core/theme/app_colors.dart` copies the `:root` tokens from
  `apps/core/static/core/css/style.css`. The web UI boots dark
  (`localStorage.ifa_theme || 'dark'`), so the app is dark by default; a light
  theme is built and ready for when a toggle is added.
- **Sign-in** — follows the `@media (max-width: 768px)` block of
  `auth_public.css`: the desktop two-column split collapses to a brand strip
  above the form card, with the feature list and status badge dropped (they are
  `display: none` at that breakpoint).
- **Home** — mirrors `.mobile-dashboard-wrapper` in
  `apps/dashboard/templates/dashboard/agent.html`: quote hero, search, "All
  Tools" grid with the five tile tints, Quick Actions, the metrics deck, and the
  AI Portfolio Health dial.
- **Bottom nav** — `.mobile-bottom-nav`: HOME / CALC / QUOTES / RENEW / SCAN,
  with CALC and RENEW gated to non-customers exactly as the template does.

Brand assets in `assets/images/` are copied from
`apps/core/static/core/images/`.

## Permissions

Every permission the app's feature surface may need is declared up front — see
`android/app/src/main/AndroidManifest.xml` (44 merge into the built manifest)
and the `NS*UsageDescription` strings in `ios/Runner/Info.plist`.

Declaring is not holding: everything dangerous is still requested at runtime
through `lib/core/permissions/app_permissions.dart`.

**Nothing is requested at app start, on purpose.** Both stores reject apps that
prompt with no visible reason, and a wall of prompts before sign-in is the
fastest route to a permanent denial. Ask from the feature that needs it —
`requestForInspection()` when the camera screen opens, and so on.
`requestAll()` exists for QA and asserts in release builds.

### iOS setup note

`permission_handler` needs its features switched on with compiler flags, which
go in `ios/Podfile`. That file is generated on the first macOS build, so it does
not exist in this repo yet. On first build, add to `post_install`:

```ruby
config.build_settings['GCC_PREPROCESSOR_DEFINITIONS'] ||= [
  '$(inherited)',
  'PERMISSION_CAMERA=1', 'PERMISSION_MICROPHONE=1', 'PERMISSION_PHOTOS=1',
  'PERMISSION_LOCATION=1', 'PERMISSION_NOTIFICATIONS=1', 'PERMISSION_CONTACTS=1',
  'PERMISSION_EVENTS=1', 'PERMISSION_REMINDERS=1', 'PERMISSION_BLUETOOTH=1',
  'PERMISSION_SPEECH_RECOGNIZER=1', 'PERMISSION_APP_TRACKING_TRANSPARENCY=1',
]
```

## Subscriptions (next)

Scaffolded so tomorrow is a wiring job, not a redesign:

- `domain/subscription_plan.dart` — mirrors the Django `SubscriptionPlan`
  choices, including that `advanced` is labelled **"Pro+"**. Unknown values
  degrade to `basic`, so a plan added server-side can never accidentally unlock
  paid features in an older build.
- `domain/subscription.dart` — the richer object (status, dates, price, usage)
  with `SubscriptionUsage` already matching the backend's existing per-month
  `ai_chats` / `whatsapp_reminders` / `quotes_saved` counters.
- `domain/entitlements.dart` — the **only** place plan→feature rules and monthly
  caps are written down. Client gating is a UX affordance, not security; the
  backend must enforce the same rules independently.
- `data/subscription_repository.dart` — **the seam.** Today it derives the plan
  from the user profile, which is where it actually lives. The remote path is
  written and compiles, gated behind `useRemoteEndpoints = false`.

To go live: confirm the response shapes against `Subscription.fromJson`, flip
`useRemoteEndpoints` to `true`, and reconcile the `Entitlements` thresholds with
the real plan matrix. Nothing above the repository changes.

Prices are deliberately not hardcoded anywhere — a wrong price shown to a user
is worse than no price.

## Layout

```
lib/
  main.dart                     # orientation, system chrome
  app.dart                      # composition root + AuthGate
  core/
    config/app_config.dart      # base URL per platform, endpoints
    network/                    # Dio client, JWT refresh, token store, errors
    permissions/                # runtime permission requests
    theme/                      # colour tokens + ThemeData
    widgets/                    # brand mark, card
  features/
    auth/                       # sign-in
    home/                       # dashboard
    subscriptions/              # plans, entitlements (next)
    shell/                      # bottom nav
```

Each feature splits `domain/` (models) / `data/` (repository) /
`presentation/` (controller + widgets). Controllers are `ChangeNotifier` via
`provider`. One `ApiClient` and one `TokenStore` for the whole app — two would
mean two refresh paths racing, which with rotation on would invalidate
sessions.

## Checks

```bash
flutter analyze   # clean
flutter test      # 61 tests
```

Tests cover JSON parsing against the real payloads, the auth state machine
(expired vs. offline restore, session expiry, failed refresh keeping the user
signed in), error mapping, entitlement gating, and the sign-in screen's
validation and submit states.
