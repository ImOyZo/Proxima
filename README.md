# Proxima

Proxima is a Flutter mobile application designed to help students evaluate their tech-readiness, practice coding projects, and prepare for internship-level roles. It features a polished, multi-screen experience with skill assessments, a developer hub, CV screening, and simulation flows.

Proxima started as **Wirapath**, built by the Wirapath team for the **MBKM Wirakarsa program**. It now runs standalone on Firebase, with the AI features on-device or through your own LLM API key.

---

## 🚀 Features

### 🔐 Authentication
- **Splash Screen** — Animated entry screen on app launch.
- **Onboarding** — Step-by-step introduction for new users.
- **Sign In / Create Account** — Secure auth with social login support (Google, Facebook).
- **GitHub Integration** — Connect GitHub account via the assessment flow.

### 🏠 Home
- Dashboard with quick access to all main features.

### 📋 Readiness Center
Track and improve readiness for internship roles through structured tests:
- **Initial Test** — Baseline skill assessment with review.
- **Data Analysis Test** — Task-based data analysis challenges with review.
- **UX Design Test** — UX/UI design challenges with review.
- **Testing Test** — Software QA & testing challenges with review.
- **CV & Transcript Screening** — Upload a PDF or Word file; the text is read on the device and scored by the AI against a fixed rubric. Only the result is saved.
- **Job Description Analyzer** — Paste a job post to see how your measured skills match it.

### 💻 DevHub
19 mini projects across Frontend, Backend, Data Science, UI/UX and Flutter, recommended from your skill gaps. Submit a `.zip` or a public GitHub repository and get an AI review against the project's criteria.

### 🎮 Simulation
Interview and salary-negotiation role-play with an AI interviewer. Sessions are saved to your account and end with a rubric-based evaluation (pass mark 70).

### 👤 Profile
Full user account management:
- **Personal Information** — View and edit user profile data.
- **Password & Security** — Update credentials and security settings.
- **Notifications** — Manage notification preferences.
- **Language & Appearance** — Localization and theme settings.
- **Integrations** — Third-party service connections.
- **Help & Support** — FAQs and support contact.

---

## 🛠️ Tech Stack

| Layer | Technology |
|---|---|
| **Framework** | [Flutter](https://flutter.dev/) |
| **Language** | [Dart](https://dart.dev/) |
| **State Management** | [Flutter Riverpod](https://riverpod.dev/) `^3.3.1` |
| **Navigation** | [Go Router](https://pub.dev/packages/go_router) `^15.1.2` |
| **UI** | Material 3, [Google Fonts](https://pub.dev/packages/google_fonts) (Poppins), [Flutter SVG](https://pub.dev/packages/flutter_svg) |
| **Networking** | [http](https://pub.dev/packages/http) `^1.2.0` |
| **Backend** | Firebase Authentication + Cloud Firestore (rules in `firestore.rules`); no custom server |
| **AI** | Gemini by default; Groq, OpenRouter, Ollama or Claude via `env.json` (`lib/core/services/llm_service.dart`) |
| **Documents** | [syncfusion_flutter_pdf](https://pub.dev/packages/syncfusion_flutter_pdf) (PDF text, Syncfusion Community License), [archive](https://pub.dev/packages/archive) (DOCX / zip) |
| **Architecture** | Feature-based folder structure |

---

## 📁 Project Structure

```
lib/
├── main.dart               # App entry point
├── app.dart                # Root MaterialApp config
├── core/
│   ├── models/             # Shared data models
│   ├── providers/          # Global Riverpod providers
│   ├── router/             # Go Router configuration
│   ├── services/           # API & business logic services
│   ├── theme/              # App theme & design tokens
│   └── widgets/            # Shared/reusable widgets
└── features/
    ├── splash/             # Splash screen
    ├── onboarding/         # Onboarding flow
    ├── auth/               # Sign in & create account
    ├── assessment/         # Skill assessment & GitHub connect
    ├── main/               # Main shell with bottom navigation
    ├── home/               # Home dashboard
    ├── readiness/          # Readiness Center tests & CV screening
    ├── devhub/             # DevHub coding projects
    ├── simulation/         # Simulation feature
    ├── profile/            # User profile & settings
    └── initial_test/       # Initial test module
```

---

## 📋 Prerequisites

- **Flutter SDK:** `^3.11.5` — [Install Flutter](https://docs.flutter.dev/get-started/install)
- **Dart SDK:** Included with Flutter (`^3.10.0`)
- **IDE:** [VS Code](https://code.visualstudio.com/) with the Flutter extension, or [Android Studio](https://developer.android.com/studio)
- **Device:** Android Emulator, iOS Simulator, or a physical device

---

## ⚙️ Setup & Installation

1. **Clone the repository:**
   ```bash
   git clone https://github.com/your-username/wirakarsa-mobile.git
   cd wirakarsa-mobile
   ```

2. **Install dependencies:**
   ```bash
   flutter pub get
   ```

3. **Verify your environment:**
   ```bash
   flutter doctor
   ```

4. **Add Firebase config files** (required for backend features):
   - Android: place `google-services.json` in `android/app/`
   - iOS: place `GoogleService-Info.plist` in `ios/Runner/`

5. **Add your local secrets** (never committed):
   ```bash
   cp env.example.json env.json   # then paste your API key into env.json
   flutter run --dart-define-from-file=env.json
   ```
   `LLM_PROVIDER` can be `gemini` (default, free key at aistudio.google.com),
   `groq`, `openrouter`, `ollama` (local, no key) or `claude`. Optional:
   `LLM_MODEL` and `LLM_BASE_URL` override the provider's defaults (see
   `lib/core/services/llm_service.dart`). Without a key the app still runs:
   AI features say they are unavailable instead of showing made-up scores,
   and the simulation interviewer falls back to standard questions.

   For testing without spending the Gemini free quota, use Groq's free tier:
   `"LLM_PROVIDER": "groq"` with a key from console.groq.com.

---

## 🏃 Running the Project

**Debug mode:**
```bash
flutter run --dart-define-from-file=env.json
```

**Development entry point (with mock data):**
```bash
flutter run -t lib/main_dev.dart
```

**Release builds:**

```bash
# Android: R8-shrunk, Dart code obfuscated, symbols kept out of the APK
flutter build apk --release --obfuscate --split-debug-info=build/symbols --dart-define-from-file=env.json

# iOS
flutter build ios --release
```

Android release builds are signed with the key named in `android/key.properties`
(gitignored; the keystore is kept outside the project). Without that file the
build falls back to the public debug key and prints a warning: don't
distribute such an APK. Keep `build/symbols` to read obfuscated crash stack
traces (`flutter symbolize`).

---

## 🔒 Security

- **Data access:** Firestore rules deny everything by default. Each user can
  only read and write documents under `users/{their uid}`, and every write is
  checked for allowed fields, types, sizes and server timestamps. Assessment,
  screening and chat histories are append-only; a finished simulation can't be
  changed.
- **AI input is untrusted:** CVs, transcripts, job posts, project files and
  chat messages are wrapped in a random, unguessable tag and the model is told
  to treat them as data. Scores are summed from capped rubric parts instead of
  trusting a number the model writes, and an injection attempt caps the score
  at 50 (`lib/core/ai/ai_guard.dart`). If the AI is down, no fake score is
  shown.
- **Uploaded files:** the format is checked from the file's bytes, not its
  name; size, page, entry and character limits stop huge or zip-bomb files;
  parsing runs in a background isolate.
- **Data minimisation:** documents are read on the device and never stored;
  the candidate's name is not sent to the AI, and emails and phone numbers are
  masked first.
- **Android:** own release signing key; R8 and Dart obfuscation; no backups or
  device transfers of app data; HTTPS only with system CAs only (debug builds
  additionally allow the local Ollama host and user CAs for testing); no
  `debugPrint` output in release builds.
- **Known limitation:** the LLM API key is compiled into the app, so anyone
  with the APK can extract it. Restrict the key to the Generative Language API
  and cap its quota; the real fix is to call the model through a server or
  Firebase AI Logic with App Check.

---

## ✅ Code Quality

Run the analyzer before submitting a PR:
```bash
flutter analyze
```

Run tests:
```bash
flutter test
```

---

## 🤝 Contributing

1. **Fork** the repository.
2. **Create** a feature branch: `git checkout -b feature/your-feature-name`
3. **Commit** your changes: `git commit -m 'feat: add your feature'`
4. **Push** to your branch: `git push origin feature/your-feature-name`
5. **Open** a Pull Request.

> Please ensure `flutter analyze` passes with no errors before opening a PR.

---

## 📄 License

Based on Wirapath, developed by the Wirapath team for the **MBKM Wirakarsa program**. The package is set to `publish_to: none`.

---

Built on the work of the **Wirapath Team** ❤️
