# geolink

A new Flutter project.

## Getting Started

This project is a starting point for a Flutter application.

A few resources to get you started if this is your first Flutter project:

- [Lab: Write your first Flutter app](https://docs.flutter.dev/get-started/codelab)
- [Cookbook: Useful Flutter samples](https://docs.flutter.dev/cookbook)

For help getting started with Flutter development, view the
[online documentation](https://docs.flutter.dev/), which offers tutorials,
samples, guidance on mobile development, and a full API reference.

## Deploy to Firebase Hosting (Flutter Web)

This repo is preconfigured for deploying the Flutter web build to Firebase Hosting.

Prerequisites:
- A Firebase project (note your Project ID)
- Flutter SDK installed
- Node.js installed (for Firebase CLI)

Quick deploy from your machine:
1) Install Firebase CLI and log in
   - Windows (cmd):
     - npm install -g firebase-tools
     - firebase login
2) Set your Firebase project
   - Edit `.firebaserc` and replace YOUR_FIREBASE_PROJECT_ID with your real project id
     or run: firebase use YOUR_FIREBASE_PROJECT_ID
3) Build the web app
   - flutter pub get
   - flutter build web --release --no-tree-shake-icons \
       --dart-define=SUPABASE_URL=... \
       --dart-define=SUPABASE_ANON_KEY=...
4) Deploy to Hosting
   - firebase deploy --only hosting

Common mistake:
- `firebase deploy web` is not a valid command. Use `firebase deploy --only hosting`.

Notes:
- This uses `firebase.json` with SPA rewrites to `index.html` and long-term caching for static assets.
- If hosting at a subpath (e.g., /app/), build with: flutter build web --base-href /app/

CI/CD with GitHub Actions:
- A workflow is included at `.github/workflows/firebase-hosting.yml`.
- Steps to enable:
  1) In GitHub repo Settings → Secrets and variables → Actions, add FIREBASE_TOKEN
     - Generate one locally with: firebase login:ci
   2) In GitHub repo Settings → Secrets and variables → Actions → Variables, add:
       - SUPABASE_URL
       - SUPABASE_ANON_KEY
  2) Edit `.firebaserc` to set your project id.
  3) Push to the main branch to trigger build and deploy.

Supabase configuration (production):
- This app reads `SUPABASE_URL` and `SUPABASE_ANON_KEY` via compile-time Dart defines.
- For production web builds, pass them with `--dart-define=...` (see build step above).
- Do not ship private keys (like Supabase service role) to the client.

Service role key warning:
- Never put `SUPABASE_SERVICE_ROLE_KEY` in this Flutter app (including `.env`). Service-role bypasses RLS and must only be used server-side (Edge Function, backend API, CI job, etc.).
