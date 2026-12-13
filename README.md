# AI Wardrobe

A Flutter app with offline demo and private account modes for tracking your wardrobe, building outfits, and planning what to wear.

## Run locally

Use Flutter 3.47.9 stable (Dart 3.13.7) or a compatible SDK. From the project root:

```sh
flutter doctor
flutter pub get
flutter run
```

Select an Android device or iOS simulator with its platform toolchain installed. For the browser preview run `flutter run -d chrome --web-port=58473 --no-web-resources-cdn`. Reuse the same browser profile and port to see your saved data. Initial SDK and dependency setup requires internet access.

The first launch seeds sample garments, outfits, and wear history. You can add a photo from your device or use a bundled sample, then edit the garment in Wardrobe. Build an outfit from Wardrobe or an open calendar date. Replacing or removing a scheduled outfit asks for confirmation. From a garment's details, select **Mark worn today** to add one record for the local date.

Choose a **Weather city** in Settings to see Open-Meteo forecasts and use temperatures in outfit suggestions. In Calendar, **Fill 10 days** uses saved outfits to fill empty dates starting from the selected date. Add a purchase price when editing a garment to see **Cost per wear**. Photo intake can remove plain or evenly lit (including gradient) backgrounds on-device and lets you keep the original when the background is cluttered. It also suggests the garment's dominant colour in the review form.

Open **Settings → Wardrobe backup** to create a password-protected file or restore one. Restore replaces the wardrobe on that device after confirmation. The backup includes garments, photos, outfits, plans, and wear history.

Sembast keeps garments, photos, outfits, calendar plans, and wear history in the app's local storage on mobile and in IndexedDB on the web. Clearing app storage or the browser's site data resets the wardrobe. Photos are resized to at most 1,000 pixels on the longest side. Deleting a garment also removes its wear history and any outfits and plans that use it. To change the category of a garment used in an outfit, first edit or delete that outfit.

Run `dart format .`, `flutter analyze`, and `flutter test` for verification. The Phase 0 visual review covers the original four screens at [320 × 568](docs/qa/phase-0-320.png) and [394 × 852](docs/qa/phase-0-394.png). The twelve original demo cutouts in `assets/demo/` were generated for this project.

## Account mode and development backend

The default build opens the existing offline wardrobe. In an account-mode build, the Vest AI welcome screen offers email sign-in, **Continue with Google**, and **Continue as guest**. A guest wardrobe stays on the device. Use **Settings → Guest wardrobe · Sign in** to return to the welcome screen. Signed-in users open their private cloud wardrobe. To move local items to an account, create an encrypted backup and explicitly restore it in the account. Restore replaces that account's wardrobe on every device.

For a disposable local backend, run `supabase start` with Docker available in the project root. The CLI applies the versioned migrations. For a hosted development project, apply `supabase/migrations/202611270001_wardrobe.sql` to a fresh project and enable email/password authentication. Use the project's URL and **public publishable key** to start the app:

```sh
flutter run --dart-define=APP_ENV=dev --dart-define=SUPABASE_URL=<development-url> --dart-define=SUPABASE_PUBLISHABLE_KEY=<public-key>
```

If those settings are already in your local `.env.dev.json`, launch the same account build with `flutter run --dart-define-from-file=.env.dev.json`.

For Google sign-in, enable Google in Supabase Auth and enter the Google web OAuth client ID and secret there. Register the Supabase provider callback URL shown in the dashboard as an authorized redirect URI in Google Cloud. The consent page opens in the system browser on mobile because an in-app browser cannot follow the `aiwardrobe://login-callback` redirect. For local Supabase, `[auth.external.google]` is enabled in `supabase/config.toml`; export `SUPABASE_AUTH_EXTERNAL_GOOGLE_CLIENT_ID` and `SUPABASE_AUTH_EXTERNAL_GOOGLE_SECRET` before `supabase start`, then restart the stack. Hosted builds must also enable Google in the project dashboard with those same Google credentials.

In the hosted Supabase project's **Authentication → URL Configuration**, set **Site URL** to the deployed Flutter web app's HTTPS URL. Add the exact web return URL (including its path and trailing slash) and `aiwardrobe://login-callback` for mobile to **Redirect URLs**. Supabase uses Site URL as a fallback. The localhost setting in `supabase/config.toml` serves local development. [Supabase redirect configuration](https://supabase.com/docs/guides/auth/redirect-urls)

For a public release, configure the production OAuth client's project in **Google Auth Platform → Branding** with the app name **Vest AI**, verify and publish the branding, and check the production audience under **Audience**. Google controls the wording of its security emails. A Supabase custom domain can also give the OAuth callback a branded hostname wherever Google displays the domain. [Google brand verification](https://developers.google.com/identity/verification/authentication-verification) · [Supabase Google sign-in](https://supabase.com/docs/guides/auth/social-login/auth-google)

Configure email delivery and keep the recovery email template's confirmation link. Open reset links on the same device and browser or app that requested them so Supabase can complete the PKCE exchange.

After signup, open the confirmation link and return to the app. The open confirmation screen checks again when you return. For a missing email, match the request time to the hosted Auth logs and check for address restrictions or rate limits. Then inspect the SMTP provider's delivery record for a bounce, suppression, or acceptance by the receiving mail server. Supabase's default mail service restricts recipients to team addresses. Configure custom SMTP for public signups. [Supabase email configuration](https://supabase.com/docs/guides/auth/auth-smtp)

Use a development URL reachable from the target device. Create an account, confirm its email, and sign in. Cloud data and selected photo uploads are protected by database/storage ownership policies and transport encryption. Only the manual backup is encrypted with a user-held password. Account mode requires a connection to open and write the wardrobe. Open **Settings → account → Sync now** to load changes made on another device; that screen also refreshes when it opens or when the app resumes and shows the last successful sync. Concurrent writes are checked against the last loaded revision. Orphaned uploads older than one day are collected on a subsequent account launch.

Account deletion runs through the `delete-account` Edge Function and the account screen's confirmed **Delete account** action. Deploy it once per project (it needs the service role key that Supabase provides to functions automatically):

```sh
supabase functions deploy delete-account
```

The function verifies the caller's JWT, removes that user's private photos, then deletes the Auth user, so wardrobe tables cascade and nothing remains readable. If the function is not deployed, the screen reports that deletion is unavailable and keeps the account signed in.

Run the transactional assertions in `supabase/tests/ownership.sql` as postgres in a disposable migrated development database. To verify real email sessions, short-lived signed URLs and private storage, use two dedicated confirmed accounts (account A must be empty). Put SUPABASE_URL, SUPABASE_PUBLISHABLE_KEY, TEST_EMAIL_A, TEST_PASSWORD_A, TEST_EMAIL_B and TEST_PASSWORD_B in a private JSON file outside the repository, then run:

```sh
flutter test tool/cloud_acceptance_test.dart --dart-define-from-file=<private-test-config.json>
```

## Server-assisted clothing intake

In account mode, **Add → Choose from Photos** or **Take Photo** opens a private draft. **Upload and process photo** sends the image for segmentation. Review the returned cutout, tap individual suggestions to apply them, and choose **Save item**. Subcategory, coverage, season and style suggestions are editable garment tags. Choosing the original, continuing manually, or leaving the form never automatically saves a processed garment.

Apply the versioned migrations to the intended Supabase project and deploy `supabase functions deploy process-clothing`. Set the following Edge Function secrets using the project's secrets manager.

| Setting | Purpose |
| --- | --- |
| `CLOTHING_PROCESSING_ENABLED=true` | Enable new processing attempts on the server. |
| `REMOVE_BG_API_KEY` | Server credential for remove.bg. Optionally set `REMOVE_BG_URL` for a compatible HTTPS endpoint. |
| `CLOTHING_VISION_API_KEY`, `CLOTHING_VISION_MODEL` | Enable thumbnail labeling with an image-capable chat-completions model supporting JSON output. Set `CLOTHING_VISION_URL` to use a compatible HTTPS endpoint. Omitting these settings leaves the cutout available for manual labeling. |

Add `--dart-define=CLOTHING_PROCESSING_ENABLED=true` to the account-mode Flutter run or build. When using different providers, set the public build define `CLOTHING_PROCESSOR_DISCLOSURE` to identify who receives the image and thumbnail. Provider credentials belong only in function secrets.

Each account can run two concurrent jobs and ten attempts per UTC day, with three attempts per draft. Generated images and originals use private storage. Unused media becomes eligible for cleanup after one day and is collected in batches on subsequent account launches. The selected image stays with the wardrobe item. External services apply their own retention settings. Account deletion also removes stored processing jobs.

Run `deno test --frozen --config=supabase/functions/process-clothing/deno.json supabase/functions/process-clothing` for offline processing tests. For hosted acceptance, process a garment-only photo, edit a label, save the cutout, reopen the wardrobe and check the item from a second session of the same account. Verify the image and job are inaccessible to a different account.

## Outfit suggestions

In Settings choose styling, coverage, colors, comfort and time zone. On Home, select **Suggest an outfit** to combine owned pieces and inspect why they were selected. Pin a piece or swap it before saving. Suggestions read each garment's seasons and warmth: on a clearly cold or hot day they use pieces that suit the season, pick the layer that fits the forecast, and say so when nothing in season is available. Calendar fills available dates in a ten-day window and preserves existing plans. Missing or stale forecasts use weather-independent scoring.

## In-app updates

On Android and iOS the app checks for updates at launch. **Settings → App update** shows the result and lets you check again or reopen an available update. If the store does not respond within 20 seconds, choose **Try again**.

- **Standard Android builds** use a background download when Google Play allows it, then offer a restart. Vest AI requires the full-screen Play flow for a priority-5 release when immediate updates are allowed. It also resumes an interrupted immediate update.
- **iOS** opens the App Store sheet inside the app. You can postpone the update.

**Not now** suppresses automatic reminders for that optional version on this device. Web and desktop skip store checks.

For end-to-end testing, install an older Android build from Google Play and make a newer release available to the same test account. On iOS, use a device with an older build whose bundle ID has a newer App Store listing in the selected storefront. The iOS check sends the bundle ID and storefront country to `itunes.apple.com`.

### Standalone Android APKs

Install the first standalone APK manually. It checks the [latest public GitHub release](https://github.com/YKareemadel24/vest-ai-flutter-agent-kit/releases/latest) without a token. Standard builds keep using Play even when installed manually. Never upload a standalone build to Google Play.

1. Configure a stable private signing key outside source control before public distribution. The current Gradle release configuration uses debug signing for testing. Keep the same application ID and signing key for every upgrade.
2. For a local test build, run `flutter build apk --debug --build-number=42 --dart-define=VEST_STANDALONE=true`. Increase the build number for each new APK. Use release mode with production signing for distribution.
3. Attach one universal APK named `vest-ai-42.apk` to a stable GitHub release such as `v1.2.3`. Replace 42 with the actual Android version code. The updater requires GitHub's SHA-256 asset digest and accepts files up to 300 MB.
4. Tap **Update** in Vest AI. If prompted, review Android's install permission for Vest AI, return and tap **Update** again. Vest AI verifies the download, package, signer and version before opening Android's confirmation screen. Canceling leaves the update available in Settings.

## What is grounded in the supplied reference

- **Home:** “Today's Outfit”, weather-dependent subtitle, outfit composition, week date selector, detail link, bottom navigation.
- **Calendar:** monthly grid with clothing previews or add indicators and month navigation.
- **Wardrobe:** two-column item grid, images, labels/descriptions, wear counts, small color indicators, search and filter controls.
- **Add Clothing Item:** camera frame, Take Photo and Choose from Photos actions.
- **Creator's description:** AI considers owned items, temperature including future days, color harmony, established outfits/trends; support for men, women and hijab/modest styles; basics library; camera/gallery with automatic background removal and categorization; manual outfits, AI suggestions and 10-day scheduling.

Everything else is a **proposed implementation decision**, not a feature verified from a running app. Brand/logo, original clothing imagery, exact icons, proprietary AI prompts, backend, transitions and other hidden screens are **not available** from the screenshots.

## Proposed technology choices

| Concern | Decision | Why |
|---|---|---|
| App | Flutter + Dart + Material 3 | One iOS/Android app, custom pixel-aligned UI |
| State | Riverpod | Clear testable providers |
| Routing | go_router | Explicit tab and nested routes |
| Networking | Dio | HTTP + interceptors |
| Image picking | image_picker | Camera/gallery MVP |
| Data | Supabase Auth + Postgres + Storage | Managed user data and image storage |
| Server-side processing | Supabase Edge Functions | Keep AI/provider keys off devices |
| Weather | Swappable `WeatherRepository` | Provider-specific forecast availability varies |
| AI | **Deterministic scoring first**, external vision later | Shippable MVP, explainable recommendations |
| Local data | Sembast with sample starter data | Offline wardrobe, outfits, scheduling, and wear history |

Don't pin dependency versions in this kit: use compatible current stable releases and let the agent record the resolved versions in the Flutter lockfile. If an API changes, prefer vendor docs and adjust the implementation without changing product behavior.

## Reading order

1. [`AGENTS.md`](AGENTS.md) — instructions for any coding agent.
2. [`docs/01_PRODUCT_SPEC.md`](docs/01_PRODUCT_SPEC.md) — product scope, users, behaviors, constraints.
3. [`docs/02_SCREEN_SPECS.md`](docs/02_SCREEN_SPECS.md) — screen-by-screen UI and interactions.
4. [`docs/03_DESIGN_SYSTEM.md`](docs/03_DESIGN_SYSTEM.md) — visual tokens and responsiveness.
5. [`docs/04_ARCHITECTURE.md`](docs/04_ARCHITECTURE.md) — code organization and boundaries.
6. [`docs/05_DATA_MODEL.md`](docs/05_DATA_MODEL.md) — entity definitions and database plan.
7. [`docs/06_RECOMMENDATION_ENGINE.md`](docs/06_RECOMMENDATION_ENGINE.md) — outfit selection and 10-day scheduling.
8. [`docs/07_IMAGE_PIPELINE.md`](docs/07_IMAGE_PIPELINE.md) — photo → background removal → confirmation.
9. [`docs/08_API_CONTRACTS.md`](docs/08_API_CONTRACTS.md) — server contracts and failure cases.
10. [`docs/09_IMPLEMENTATION_PLAN.md`](docs/09_IMPLEMENTATION_PLAN.md) — sequential tasks, acceptance gates.
11. [`docs/10_TESTING_AND_SECURITY.md`](docs/10_TESTING_AND_SECURITY.md) — QA, privacy and nonfunctional goals.
12. [`docs/11_DECISIONS_AND_OPEN_QUESTIONS.md`](docs/11_DECISIONS_AND_OPEN_QUESTIONS.md) — assumptions to resolve as you build.

## Phase 0 definition of done

The first deliverable is a **running Flutter app with the four reference screens, navigation and deterministic mock data**, not a live AI product. Screens should load without a backend, support key taps, and have widget tests. External services and authentication come later.

## Reference images

`reference_images/01_home.png`, `02_calendar.png`, `03_wardrobe.png`, `04_add_clothing.png` are copies of the screenshots provided in the conversation for private implementation reference. They are **not licensed product assets**; do not ship them or extract/redistribute original app clothing images, brand mark, or UI as bundled app assets. Replace with your own images and branding before distribution.

## Project naming

Product name: **Vest AI** (decided 2026-12-11; the shipped UI and Google branding already use it). The package name, app title, and parts of these docs still say “AI Wardrobe” pending a rename sweep — see `docs/11_DECISIONS_AND_OPEN_QUESTIONS.md`. Visual style may be inspired by the reference; avoid shipping the original brand as your own.
