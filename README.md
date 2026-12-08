# TruthSpeaks

TruthSpeaks is a French-first Flutter app for media literacy and constructive dialogue in Burundi. It reconstructs the screens in the June 2026 Pitch presentation from the supplied master prompt and its six reference screenshots. The bundled logo was extracted from the supplied splash screenshot.

## Run the offline demo

Use Flutter stable with Dart 3.12 or newer and an Android SDK. The checked-in lockfile was resolved with Flutter 3.50 and Dart 3.14.

```sh
flutter pub get
flutter run
```

Select **Entrer dans la démo**. The demo needs no account, internet connection or configuration. Changes are stored on the device. Use **Profil → Effacer mes données locales** to restore the seed examples. **Quitter la démo** returns to the welcome screen and preserves local changes.

Build and verify with:

```sh
flutter analyze
flutter test
flutter build apk --debug
```

The APK is at [build/app/outputs/flutter-apk/app-debug.apk](build/app/outputs/flutter-apk/app-debug.apk). The browser build is optional. Run `flutter run -d chrome` for a local preview. Android sharing opens the system share sheet. The browser demo copies contextual share text to the clipboard.

## Démonstration en français

1. Ouvre TruthSpeaks et choisis **Entrer dans la démo**. Sur **Accueil**, montre **Ton Impact**.
2. Ouvre **Alertes Info - Burundi**, filtre **Fausses** et choisis **Une bibliothèque de nuages ?**. Explique que c’est un exercice fictif et montre les éléments de vérification.
3. Dans **Débats**, ouvre la discussion sur la vérification des informations. Publie un commentaire, au besoin en mode **Anonyme**.
4. Dans **Sondages**, ouvre le sondage, sélectionne une réponse et montre les résultats et la mention **Tu as voté**.
5. Dans **TruthBot**, écris « Comment vérifier cette photo ? ». Montre les étapes proposées et la mention **Réponses simulées**.
6. Dans **Accueil → Défi du jour**, propose une étape de vérification. Consulte l’explication, puis ouvre **Profil** pour montrer le point et l’exercice enregistrés.

## Configure the online preview

Create a Supabase project and enable email/password authentication. Configure the email confirmation destination in Supabase Auth. Apply every file under [supabase/migrations](supabase/migrations) in filename order. Optionally run [supabase/seed.sql](supabase/seed.sql) for clearly labeled fictional content.

The [TruthBot Edge Function](supabase/functions/truthbot/index.ts) uses the Supabase runtime URL and public anon key to validate the bearer token and then uses a per-user database quota. Set `GROQ_API_KEY`, `GROQ_MODEL` and `TRUTHBOT_SIGNING_KEY` as Edge Function secrets. Generate the signing key with `openssl rand -base64 48`; the function refuses requests without a key of at least 32 characters. TruthBot signs each answer, and the server ignores any assistant turn in the history that it did not sign, so a client cannot put words in TruthBot’s mouth. Rotating the key only drops earlier answers from the conversation context. Each account may send 6 TruthBot messages per minute and 100 per day. Select a Groq model that supports JSON output. The function performs its own authentication. Its gateway JWT check is disabled in [supabase/config.toml](supabase/config.toml). No evidence search is connected, so responses always carry an unverified state and an empty sources list.

Supply only the project URL and public publishable key to Flutter. The debug APK linked above has no online configuration.

```sh
flutter run \
  --dart-define=SUPABASE_URL=https://your-project.supabase.co \
  --dart-define=SUPABASE_PUBLISHABLE_KEY=your-public-key
```

With those values set, the welcome screen offers **Se connecter en ligne**. The Android preview supports email/password sign-up and sign-in, sign-out, account deletion, published alerts and sources, debates and comments, likes, reports, poll creation and voting, profile name editing, a role-gated review queue, and the server-backed TruthBot chat. Sessions and chat in the preview are held in memory. The browser build is for the offline demo. Deploy the [account deletion function](supabase/functions/delete-account/index.ts) if you enable this preview. It derives the deletion target from the authenticated session and requires a sign-in within five minutes. The service-role secret belongs only in the Edge Function runtime.

New online contributions remain pending for human review. An authorized database operator can assign reviewer roles via `public.team_roles`. Authenticated reviewers can call `pending_reviews` and `review_content` with their user JWT. Verifiers can call `publish_alert` with evidence and a rationale. Publication and reviewer decisions are audited. Apply the SQL privacy checks on a disposable database using a database owner connection.

```sh
psql "$TRUTHSPEAKS_TEST_DATABASE_URL" -v ON_ERROR_STOP=1 -f supabase/tests/privacy.sql
```

## Blocking and anonymity

Online, a participant can block the author of a debate or comment published under a name, and unblock them from **Profil → Comptes bloqués**. A block hides named contributions in both directions. It never affects anonymous contributions or polls, whose authors are never shown: if it did, the content that disappeared would reveal who wrote it. Display names may not be `Anonyme`, `Participant` or other labels the app uses for unnamed authors.

## Tests

```sh
flutter analyze && flutter test
node --test supabase/functions/_shared/truthbot.test.ts   # Node 23.6+ or: deno test supabase/functions/_shared/
(cd tools/sql-tests && npm ci && npm test)               # migrations, seed and SQL privacy tests in PGlite
```

The SQL harness in [tools/sql-tests](tools/sql-tests) applies the migrations to an in-memory PostgreSQL with a minimal Supabase Auth stand-in, including Supabase’s default grants, then runs every file in [supabase/tests](supabase/tests). [CI](.github/workflows/ci.yml) runs all of the above and type-checks the Edge Functions with Deno.

## Android release signing

Create an upload keystore once and keep it and its passwords outside the repository:

```sh
keytool -genkey -v -keystore ~/truthspeaks-upload.jks -keyalg RSA -keysize 2048 -validity 10000 -alias upload
```

Then create `android/key.properties` (ignored by Git):

```properties
storeFile=/Users/you/truthspeaks-upload.jks
storePassword=…
keyAlias=upload
keyPassword=…
```

Without this file, release builds fall back to the debug key and Gradle prints a warning. Such builds are for local testing only and cannot be published or updated on Google Play.

## Production checklist

These steps need your accounts and cannot be done from the repository:

- [ ] Android: create the upload keystore and `android/key.properties`, enrol in Play App Signing, and back up the keystore.
- [ ] iOS: set the signing team and a bundle identifier you own in Xcode.
- [ ] Groq: set a monthly spend limit on the project whose key TruthBot uses.
- [ ] Vercel (if you ship `TRUTHBOT_URL`): add a Firewall rate limit on `/api/truthbot`, and set `GROQ_API_KEY` and `TRUTHBOT_SIGNING_KEY`. The endpoint is public by design; anyone can extract its URL from the app.
- [ ] Supabase: apply all migrations, set the Edge Function secrets, deploy `truthbot` and `delete-account`, enable email confirmation, configure custom SMTP and Auth rate limits, and assign reviewer roles in `public.team_roles`.
- [ ] Run the end-to-end path once against the production project: sign up, post, review, vote, block, TruthBot, delete account.
- [ ] Publish a privacy policy that covers the TruthBot data sent to Groq, then fill in the store data-safety forms.

## Verification and remaining work

- The debug APK built and launched on a Pixel 9 emulator with Wi-Fi and mobile data disabled. The smoke test opened all five tabs, inspected a fictional alert and voted in a poll.
- Flutter static analysis and seven Flutter tests pass. The tests exercise the five tabs, fictional alert filtering and detail, polls and duplicate-vote handling, local persistence, TruthBot uncertainty, anonymous comments, likes, reporting, the local review queue and signed TruthBot history.
- The SQL migrations, seed and privacy tests passed in PGlite with a minimal Supabase Auth schema and simulated JWT claims. The tests cover cross-user reads, reviewer permissions, anonymity, blocking and closed, duplicate and cross-poll votes.
- Seven TruthBot unit tests cover request limits, signed and forged history, link removal and provider failures. The shared module and the Vercel function type-check with TypeScript; CI type-checks the Edge Functions with Deno.
- The online preview still needs an end-to-end test against a Supabase project and Groq. Online sessions are not persisted: participants sign in again after restarting the app. The mobile UI has no online alert editor, automated moderation, appeals, account data export, password reset, realtime subscriptions, durable online chat, or full live notifications and challenges. Kirundi and English translations have yet to be implemented and reviewed.
- The local reviewer queue can resolve reports about demo debates, comments and polls. The fictional alert catalogue is bundled with the app.

## Test Groq on the Android emulator

This debug-only path keeps the Groq key in a loopback server on your Mac. TruthBot sends chat messages to Groq in this mode. Other demo features continue to use local data.

In a terminal at the project root, enter your Groq key at the hidden prompt and leave the server running:

```zsh
read -rs 'GROQ_API_KEY?Groq API key: '
export GROQ_API_KEY
deno run --allow-env=GROQ_API_KEY,GROQ_MODEL --allow-net=127.0.0.1:8877,api.groq.com tools/truthbot-local.ts
```

In another terminal with the emulator running:

```sh
flutter run --dart-define=TRUTHBOT_LOCAL=true
```

The Android emulator uses its host loopback alias to reach the server. Open the demo and select **TruthBot**. Set `GROQ_MODEL` in the server environment to override the default model ID `openai/gpt-oss-20b`. The local server generates a signing key for each run unless `TRUTHBOT_SIGNING_KEY` is set.

## Host only TruthBot for shared mobile builds

The Vercel function in [api/truthbot.ts](api/truthbot.ts) serves `/api/truthbot`. The Android and iOS app can use this HTTPS endpoint from demo mode without a Supabase account. Sending a message requires internet access and shares recent messages from that online conversation with Groq. The other demo screens continue to work offline.

Deploy the API and shared Groq module as a Vercel project. From the repository root:

```sh
truthbot_deploy_dir="$(mktemp -d)/truthbot-api"
mkdir -p "$truthbot_deploy_dir/api" "$truthbot_deploy_dir/supabase/functions/_shared" "$truthbot_deploy_dir/public"
cp api/truthbot.ts "$truthbot_deploy_dir/api/"
cp supabase/functions/_shared/truthbot.ts "$truthbot_deploy_dir/supabase/functions/_shared/"
printf 'User-agent: *\nDisallow: /\n' > "$truthbot_deploy_dir/public/robots.txt"
cd "$truthbot_deploy_dir"
vercel link --yes
vercel env add GROQ_API_KEY production --sensitive
openssl rand -base64 48 | vercel env add TRUTHBOT_SIGNING_KEY production --sensitive
vercel deploy --prod --yes
```

Enter the Groq key at the Vercel prompt. The endpoint uses `openai/gpt-oss-20b` unless you also add a server-side `GROQ_MODEL`. The demo endpoint applies in-memory rate limits per client and per running function instance, including a daily cap per instance (`TRUTHBOT_DAILY_LIMIT`, default 1000). For broader public distribution, configure a Vercel Firewall rate limit and usage limits in the Groq project.

From the Flutter project root, build the Android APK with the production endpoint URL:

```sh
flutter build apk --release \
  --dart-define=TRUTHBOT_URL=https://your-vercel-domain.vercel.app/api/truthbot
```

Builds without `TRUTHBOT_URL` use simulated replies by default. For iOS, open `ios/Runner.xcworkspace` in Xcode and select your Apple Developer team under **Signing & Capabilities**. Use an available bundle identifier for your team. Then build and export or distribute through Xcode for the intended devices:

```sh
flutter build ipa --release \
  --dart-define=TRUTHBOT_URL=https://truthbot-api.vercel.app/api/truthbot
```

An unsigned Xcode archive must be signed before it can be installed on an iPhone.
