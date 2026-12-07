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

Create a Supabase project and enable email/password authentication. Configure the email confirmation destination in Supabase Auth. Apply both files under [supabase/migrations](supabase/migrations). Optionally run [supabase/seed.sql](supabase/seed.sql) for clearly labeled fictional content.

The [TruthBot Edge Function](supabase/functions/truthbot/index.ts) uses the Supabase runtime URL and public anon key to validate the bearer token and then uses a per-user database quota. Set `GROQ_API_KEY` and `GROQ_MODEL` as Edge Function secrets. Select a Groq model that supports JSON output. The function performs its own authentication. Its gateway JWT check is disabled in [supabase/config.toml](supabase/config.toml). No evidence search is connected, so responses always carry an unverified state and an empty sources list.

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

## Verification and remaining work

- The debug APK built and launched on a Pixel 9 emulator with Wi-Fi and mobile data disabled. The smoke test opened all five tabs, inspected a fictional alert and voted in a poll.
- Flutter static analysis and five Flutter tests passed. The tests exercise the five tabs, fictional alert filtering and detail, polls and duplicate-vote handling, local persistence, TruthBot uncertainty, anonymous comments, likes, reporting and the local review queue.
- The SQL migrations, seed and privacy tests passed in PGlite with a minimal Supabase Auth schema and simulated JWT claims. The tests cover cross-user reads, reviewer permissions, anonymity, blocking and closed, duplicate and cross-poll votes.
- Both Edge Functions passed Deno type checking.
- The online preview still needs an end-to-end test against a Supabase project and Groq. The mobile UI has no online alert editor, automated moderation, appeals, account data export, password reset, realtime subscriptions, durable online chat, or full live notifications and challenges. Kirundi and English translations have yet to be implemented and reviewed.
- The local reviewer queue can resolve reports about demo debates, comments and polls. The fictional alert catalogue is bundled with the app.
