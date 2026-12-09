import 'dart:async';
import 'dart:convert';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:http/http.dart' as http;
import '../../features/simulation/data/models/jobdesk_analysis_result.dart';
import '../ai/ai_guard.dart';
import '../career/jobdesk_analyzer.dart';
import '../devhub/code_reviewer.dart';
import '../devhub/project_catalog.dart';
import '../devhub/project_reviewer.dart';
import '../devhub/submission_inspector.dart';
import '../ml/skill_recommender.dart';
import '../models/career_simulation_model.dart';
import '../models/chat_message_model.dart';
import '../models/transcript_screening_model.dart';
import '../readiness/readiness_engine.dart';
import '../screening/document_screener.dart';
import '../screening/document_text.dart';
import '../simulation/simulation_coach.dart';

/// The app's data layer.
///
/// Accounts and profiles are handled by Firebase Auth and Cloud Firestore
/// (`users/{uid}`). Return values keep the shapes of the old REST backend
/// (`{'result': {...}}`, snake_case keys) so the screens did not have to change.
///
/// Nothing here talks to the original Wirapath REST backend any more: data
/// lives in Firestore under the user's own document, and AI features run on
/// the device through LlmService (with on-device validation of every reply).
class ApiService {
  // ── Firebase helpers ─────────────────────────────────────────────────────

  FirebaseAuth get _auth => FirebaseAuth.instance;

  /// Whether a Firebase session exists right now (no network needed).
  bool get isSignedIn => _auth.currentUser != null;

  CollectionReference<Map<String, dynamic>> get _users =>
      FirebaseFirestore.instance.collection('users');

  /// google_sign_in 7 must be initialized exactly once per app run.
  static Future<void>? _googleInit;

  Future<void> _initGoogle() async {
    final init = _googleInit ??= GoogleSignIn.instance.initialize();
    try {
      await init;
    } catch (_) {
      _googleInit = null; // allow a retry on the next attempt
      rethrow;
    }
  }

  String _now() => DateTime.now().toUtc().toIso8601String();

  /// The signed-in user. Throws if nobody is signed in, or if [userId] is
  /// given and belongs to someone else (a screen may only touch its own data).
  User _requireUser([String? userId]) {
    final user = _auth.currentUser;
    if (user == null) {
      throw Exception('You need to be signed in.');
    }
    if (userId != null && userId != user.uid) {
      throw Exception('You can only change your own account.');
    }
    return user;
  }

  /// Reads `users/{uid}`, creating it on first sign-in.
  Future<Map<String, dynamic>> _ensureUserDoc(User user) async {
    final ref = _users.doc(user.uid);
    try {
      final snap = await ref.get();
      if (snap.exists) {
        return {...?snap.data(), 'id': user.uid, 'email': user.email ?? ''};
      }
      final names = (user.displayName ?? '').trim().split(RegExp(r'\s+'));
      final now = _now();
      final data = <String, dynamic>{
        'id': user.uid,
        'email': await _tokenEmail(user),
        'first_name': names.first,
        'last_name': names.skip(1).join(' '),
        'onboarding_completed': false,
        'created_at': now,
        'updated_at': now,
      };
      await ref.set(data);
      return data;
    } on FirebaseException catch (e) {
      throw _firestoreError(e);
    }
  }

  /// The email inside the user's current ID token. The Firestore rules compare
  /// the profile's `email` with this value, so the profile can't claim an
  /// address the account doesn't own.
  Future<String> _tokenEmail(User user) async {
    final token = await user.getIdTokenResult();
    return (token.claims?['email'] as String?) ?? '';
  }

  /// Merges [fields] into the signed-in user's profile and returns the
  /// updated profile as `{'result': user}`.
  Future<Map<String, dynamic>> _updateUser(
    String userId,
    Map<String, dynamic> fields,
  ) async {
    final user = _requireUser(userId);
    await _ensureUserDoc(user);
    try {
      await _users.doc(user.uid).set({
        ...fields,
        'id': user.uid,
        'email': await _tokenEmail(user),
        'updated_at': _now(),
      }, SetOptions(merge: true));
    } on FirebaseException catch (e) {
      throw _firestoreError(e);
    }
    return {'result': await _ensureUserDoc(user)};
  }

  Exception _firestoreError(FirebaseException e) {
    debugPrint('Firestore error: ${e.code}');
    switch (e.code) {
      case 'permission-denied':
        return Exception('You do not have permission to change this data.');
      case 'unavailable':
        return Exception('No connection to the server. Please try again.');
      default:
        return Exception(e.message ?? 'Could not save your changes.');
    }
  }

  /// Turns Firebase / Google sign-in failures into messages for the user.
  /// Wrong email and wrong password get the same message on purpose, so the
  /// login form doesn't reveal which emails have accounts.
  Exception _authError(Object e) {
    if (e is FirebaseAuthException) {
      debugPrint('Auth error: ${e.code}');
      switch (e.code) {
        case 'invalid-email':
          return Exception('That email address is not valid.');
        case 'user-disabled':
          return Exception('This account has been disabled.');
        case 'user-not-found':
        case 'wrong-password':
        case 'invalid-credential':
        case 'INVALID_LOGIN_CREDENTIALS':
          return Exception('Incorrect email or password.');
        case 'email-already-in-use':
          return Exception('An account already exists for that email.');
        case 'weak-password':
          return Exception('That password is too weak. Use at least 8 characters with letters and numbers.');
        case 'too-many-requests':
          return Exception('Too many attempts. Please wait a few minutes and try again.');
        case 'account-exists-with-different-credential':
          return Exception('This email already uses a different sign-in method. Sign in with that method first.');
        case 'network-request-failed':
          return Exception('No internet connection. Please try again.');
        case 'requires-recent-login':
          return Exception('For your security, please sign out, sign in again, and retry.');
        case 'operation-not-allowed':
          return Exception('This sign-in method is not enabled.');
        case 'popup-closed-by-user':
        case 'cancelled-popup-request':
        case 'web-context-canceled':
        case 'canceled':
          return Exception('Sign-in was cancelled.');
        default:
          return Exception(e.message ?? 'Authentication failed. Please try again.');
      }
    }
    if (e is GoogleSignInException) {
      debugPrint('Google sign-in error: ${e.code}');
      return Exception(e.code == GoogleSignInExceptionCode.canceled
          ? 'Sign-in was cancelled.'
          : 'Google sign-in failed. Please try again.');
    }
    if (e is FirebaseException) return _firestoreError(e);
    return e is Exception ? e : Exception(e.toString());
  }

  /// Keeps only the base name of a picked file, without folders.
  String _safeFileName(String name) {
    final base = name.split(RegExp(r'[\\/]')).last.trim();
    return base.length > 200 ? base.substring(base.length - 200) : base;
  }

  /// Matches a pasted job description against the user's target role and
  /// measured skill levels (core/career/jobdesk_analyzer.dart). Nothing is
  /// stored. Throws when the AI is unavailable instead of inventing a match.
  Future<JobdeskAnalysisResult> analyzeJobDescription(String jobDescription) async {
    final text = jobDescription.trim();
    if (text.length < JobdeskAnalyzer.minDescriptionChars) {
      throw Exception('Paste the full job description (at least a few sentences).');
    }
    final profile = await _ensureUserDoc(_requireUser());
    final readiness = await _readinessData();
    final result = await JobdeskAnalyzer.analyze(
      jobDescription: text,
      targetRole: readiness.role,
      fieldOfStudy: profile['field_of_study'] as String?,
      measuredSkills: ReadinessEngine.categoryMap(readiness.records, readiness.role),
    );
    if (result == null) {
      throw Exception('The AI analysis is unavailable right now. Please try again later.');
    }
    return JobdeskAnalysisResult.fromJson(result);
  }

  // ── Authentication ───────────────────────────────────────────────────────

  /// Creates an email/password account and sends a verification email.
  Future<Map<String, dynamic>> register({
    required String email,
    required String password,
  }) async {
    try {
      final cred = await _auth.createUserWithEmailAndPassword(
        email: email.trim(),
        password: password,
      );
      final user = cred.user!;
      unawaited(user.sendEmailVerification().catchError(
            (Object e) => debugPrint('Verification email failed: $e'),
          ));
      return {
        'result': {'user': await _ensureUserDoc(user)},
      };
    } catch (e) {
      throw _authError(e);
    }
  }

  /// Signs in with email and password.
  Future<Map<String, dynamic>> login({
    required String email,
    required String password,
  }) async {
    try {
      final cred = await _auth.signInWithEmailAndPassword(
        email: email.trim(),
        password: password,
      );
      return {
        'result': {'user': await _ensureUserDoc(cred.user!)},
      };
    } catch (e) {
      throw _authError(e);
    }
  }

  /// Sends a password-reset email. Succeeds whether or not the address has an
  /// account, so this form can't be used to find out which emails exist.
  Future<void> requestPasswordReset(String email) async {
    try {
      await _auth.sendPasswordResetEmail(email: email.trim());
    } on FirebaseAuthException catch (e) {
      if (e.code == 'user-not-found') return;
      throw _authError(e);
    }
  }

  /// Signs in (or signs up) with Google. On Android/iOS this uses the system
  /// account picker and hands Google's ID token to Firebase; on web, a popup.
  Future<Map<String, dynamic>> signInWithGoogle() async {
    try {
      final UserCredential cred;
      if (kIsWeb) {
        cred = await _auth.signInWithPopup(GoogleAuthProvider());
      } else {
        await _initGoogle();
        final account = await GoogleSignIn.instance.authenticate();
        final idToken = account.authentication.idToken;
        if (idToken == null) {
          throw Exception('Google did not return a sign-in token.');
        }
        cred = await _auth.signInWithCredential(
          GoogleAuthProvider.credential(idToken: idToken),
        );
      }
      return {
        'result': {'user': await _ensureUserDoc(cred.user!)},
      };
    } catch (e) {
      throw _authError(e);
    }
  }

  /// Signs in (or signs up) with GitHub through Firebase's OAuth flow, and
  /// links the GitHub username to the profile. No extra scopes are requested:
  /// the app only needs the public profile.
  Future<Map<String, dynamic>> signInWithGithub() async {
    try {
      final provider = GithubAuthProvider();
      final cred = kIsWeb
          ? await _auth.signInWithPopup(provider)
          : await _auth.signInWithProvider(provider);
      final user = cred.user!;
      final info = cred.additionalUserInfo;
      final username = info?.username;
      if (username == null || username.isEmpty) {
        return {
          'result': {'user': await _ensureUserDoc(user)},
        };
      }
      final githubId = info?.profile?['id'];
      final updated = await _updateUser(user.uid, {
        'github_username': username,
        if (githubId != null) 'github_id': githubId.toString(),
      });
      return {
        'result': {'user': updated['result']},
      };
    } catch (e) {
      throw _authError(e);
    }
  }

  /// The signed-in user's profile as `{'result': user}`. Waits for Firebase to
  /// restore a saved session on startup; throws if nobody is signed in.
  Future<Map<String, dynamic>> getCurrentUser() async {
    final user = _auth.currentUser ?? await _auth.authStateChanges().first;
    if (user == null) {
      throw Exception('Session expired or unauthorized.');
    }
    return {'result': await _ensureUserDoc(user)};
  }

  // ── Onboarding ───────────────────────────────────────────────────────────

  Future<Map<String, dynamic>> updateOnboardingProfile({
    required String userId,
    required String firstName,
    required String lastName,
    required String university,
    required String fieldOfStudy,
    required String graduationYear,
  }) {
    return _updateUser(userId, {
      'first_name': firstName.trim(),
      'last_name': lastName.trim(),
      'university': university.trim(),
      'field_of_study': fieldOfStudy.trim(),
      'graduation_year': int.tryParse(graduationYear.trim()) ?? 0,
    });
  }

  Future<Map<String, dynamic>> updateOnboardingGoal({
    required String userId,
    required String goal,
  }) {
    return _updateUser(userId, {'achievement_goal': goal.trim()});
  }

  Future<Map<String, dynamic>> updateOnboardingRole({
    required String userId,
    required String role,
  }) {
    return _updateUser(userId, {'target_role': role.trim()});
  }

  // CV and transcript files are not uploaded anywhere: Cloud Storage needs a
  // paid Firebase plan, and keeping personal documents off a server is the
  // safer default. Only the file name is saved, so the profile can show which
  // document was provided.

  Future<Map<String, dynamic>> uploadOnboardingCv({
    required String userId,
    required String cvName,
    String? cvPath,
    List<int>? cvBytes,
  }) {
    return _updateUser(userId, {'cv_url': _safeFileName(cvName)});
  }

  Future<Map<String, dynamic>> uploadOnboardingTranscript({
    required String userId,
    required String transcriptName,
    String? transcriptPath,
    List<int>? transcriptBytes,
  }) {
    return _updateUser(userId, {'transcript_url': _safeFileName(transcriptName)});
  }

  // ── CV & transcript screening ────────────────────────────────────────────
  //
  // The document is read on the device (core/screening/document_text.dart),
  // its text is screened by the LLM (document_screener.dart), and only the
  // result is saved, in users/{uid}/cv_screenings and
  // users/{uid}/transcript_screenings. Neither the file nor its text is
  // stored or uploaded.

  CollectionReference<Map<String, dynamic>> _screenings(String uid, ScreeningKind kind) =>
      _users.doc(uid).collection(kind == ScreeningKind.cv ? 'cv_screenings' : 'transcript_screenings');

  Future<Map<String, dynamic>> _screenDocument(ScreeningKind kind, String fileName, List<int>? bytes) async {
    if (bytes == null) throw Exception('Could not read the selected file. Pick it again.');
    final user = _requireUser();
    final name = _safeFileName(fileName);
    final text = await DocumentText.extract(
      bytes is Uint8List ? bytes : Uint8List.fromList(bytes),
      name,
    );
    final profile = await _ensureUserDoc(user);
    final result = await DocumentScreener.screen(
      kind,
      documentText: text,
      targetRole: profile['target_role'] as String?,
      fieldOfStudy: profile['field_of_study'] as String?,
      university: profile['university'] as String?,
      graduationYear: profile['graduation_year'],
    );
    if (result == null) {
      throw Exception('The AI review is unavailable right now. Please try again later.');
    }
    final ref = _screenings(user.uid, kind).doc();
    try {
      await ref.set({
        'file_name': name,
        ...result.toFirestore(),
        'created_at': FieldValue.serverTimestamp(),
      });
    } on FirebaseException catch (e) {
      throw _firestoreError(e);
    }
    await _updateUser(user.uid, {kind == ScreeningKind.cv ? 'cv_url' : 'transcript_url': name});
    return {
      'id': ref.id,
      'user_id': user.uid,
      'file_name': name,
      'file_url': '',
      ...result.toFirestore(),
      'created_at': DateTime.now().toIso8601String(),
    };
  }

  /// Screens a CV (PDF or DOCX). Returns { id, file_name, overall_score,
  /// rubric, strengths, weaknesses, recommendations, ai_summary, created_at }.
  Future<Map<String, dynamic>> uploadCvScreening({
    required String fileName,
    String? filePath,
    List<int>? bytes,
  }) =>
      _screenDocument(ScreeningKind.cv, fileName, bytes);

  /// Screens an academic transcript (PDF or DOCX) and returns the saved result.
  Future<TranscriptScreening> screenTranscript({
    required String fileName,
    List<int>? bytes,
  }) async =>
      TranscriptScreening.fromMap(await _screenDocument(ScreeningKind.transcript, fileName, bytes));

  static Map<String, dynamic> _screeningMap(String uid, DocumentSnapshot<Map<String, dynamic>> doc) {
    final data = doc.data() ?? const {};
    return {
      ...data,
      'id': doc.id,
      'user_id': uid,
      'file_url': '',
      'created_at': _isoTime(data['created_at']) ?? '',
    };
  }

  /// The user's transcript screenings, newest first.
  Future<List<TranscriptScreening>> getTranscriptScreeningHistory() async {
    final user = _requireUser();
    try {
      final snap = await _screenings(user.uid, ScreeningKind.transcript)
          .orderBy('created_at', descending: true)
          .limit(20)
          .get();
      return [for (final d in snap.docs) TranscriptScreening.fromMap(_screeningMap(user.uid, d))];
    } on FirebaseException catch (e) {
      throw _firestoreError(e);
    }
  }

  Future<TranscriptScreening> getTranscriptScreeningById(String id) async {
    final user = _requireUser();
    try {
      final doc = await _screenings(user.uid, ScreeningKind.transcript).doc(id).get();
      if (!doc.exists) throw Exception('Screening not found.');
      return TranscriptScreening.fromMap(_screeningMap(user.uid, doc));
    } on FirebaseException catch (e) {
      throw _firestoreError(e);
    }
  }

  Future<Map<String, dynamic>> deleteTranscriptScreening(String id) async {
    final user = _requireUser();
    try {
      await _screenings(user.uid, ScreeningKind.transcript).doc(id).delete();
    } on FirebaseException catch (e) {
      throw _firestoreError(e);
    }
    return {'message': 'Screening deleted.'};
  }

  // ── Profile ──────────────────────────────────────────────────────────────

  Future<Map<String, dynamic>> completeOnboarding({
    required String userId,
    String? githubId,
    String? githubUsername,
  }) {
    return _updateUser(userId, {
      'onboarding_completed': true,
      if (githubId != null) 'github_id': githubId,
      if (githubUsername != null) 'github_username': githubUsername,
    });
  }

  /// Saves the account settings. A new email address only takes effect after
  /// the user clicks the confirmation link Firebase sends to it; the result
  /// then has `email_change_pending: true`.
  Future<Map<String, dynamic>> updateProfileSettings({
    required String userId,
    required String firstName,
    required String lastName,
    required String email,
    required String university,
    String? fieldOfStudy,
  }) async {
    final user = _requireUser(userId);
    final result = await _updateUser(userId, {
      'first_name': firstName.trim(),
      'last_name': lastName.trim(),
      'university': university.trim(),
      if (fieldOfStudy != null) 'field_of_study': fieldOfStudy.trim(),
    });

    final newEmail = email.trim();
    if (newEmail.isEmpty ||
        newEmail.toLowerCase() == (user.email ?? '').toLowerCase()) {
      return result;
    }
    try {
      await user.verifyBeforeUpdateEmail(newEmail);
    } catch (e) {
      throw _authError(e);
    }
    return {...result, 'email_change_pending': true};
  }

  /// The user's profile (unwrapped), including `github_username`.
  Future<Map<String, dynamic>> getUserProfile(String userId) {
    return _ensureUserDoc(_requireUser(userId));
  }

  // GitHub usernames: 1-39 letters, digits or single hyphens, not starting or
  // ending with a hyphen. Checked before the name goes into a URL.
  static final RegExp _githubUsernamePattern =
      RegExp(r'^[A-Za-z0-9](?:[A-Za-z0-9]|-(?=[A-Za-z0-9])){0,38}$');

  /// Links a GitHub account by username, using GitHub's public API to check
  /// that it exists and to count its public repositories.
  Future<Map<String, dynamic>> connectGithub({
    required String userId,
    required String githubUsername,
  }) async {
    _requireUser(userId);
    final username = githubUsername.trim().replaceFirst(RegExp(r'^@'), '');
    if (!_githubUsernamePattern.hasMatch(username)) {
      throw Exception('That is not a valid GitHub username.');
    }

    final http.Response response;
    try {
      response = await http.get(
        Uri.https('api.github.com', '/users/$username'),
        headers: const {
          'Accept': 'application/vnd.github+json',
          'X-GitHub-Api-Version': '2022-11-28',
        },
      ).timeout(const Duration(seconds: 15));
    } catch (_) {
      throw Exception('Could not reach GitHub. Check your connection and try again.');
    }

    switch (response.statusCode) {
      case 200:
        break;
      case 404:
        throw Exception('GitHub user not found. Check the username and try again.');
      case 403:
      case 429:
        throw Exception('GitHub is limiting requests right now. Try again in a few minutes.');
      default:
        throw Exception('GitHub returned an error (${response.statusCode}). Please try again.');
    }

    final body = jsonDecode(response.body) as Map<String, dynamic>;
    final login = (body['login'] as String?) ?? username;
    final repos = (body['public_repos'] as num?)?.toInt() ?? 0;
    await _updateUser(userId, {
      'github_username': login,
      if (body['id'] != null) 'github_id': body['id'].toString(),
      'github_repos_count': repos,
    });
    return {'github_username': login, 'github_repos_count': repos};
  }

  /// Changes the password after re-checking the current one.
  Future<Map<String, dynamic>> updatePassword({
    required String userId,
    required String currentPassword,
    required String newPassword,
  }) async {
    final user = _requireUser(userId);
    final email = user.email;
    final hasPassword = user.providerData.any((p) => p.providerId == 'password');
    if (email == null || !hasPassword) {
      throw Exception('This account signs in with Google or GitHub, so it has no password to change.');
    }
    try {
      await user.reauthenticateWithCredential(
        EmailAuthProvider.credential(email: email, password: currentPassword),
      );
    } on FirebaseAuthException catch (e) {
      if (e.code == 'wrong-password' || e.code == 'invalid-credential') {
        throw Exception('Your current password is incorrect.');
      }
      throw _authError(e);
    }
    try {
      await user.updatePassword(newPassword);
    } catch (e) {
      throw _authError(e);
    }
    return {'message': 'Password updated successfully.'};
  }

  // ── Mini Projects (DevHub) ───────────────────────────────────────────────
  //
  // The catalog ships with the app (core/devhub/project_catalog.dart). Each
  // user's progress is one document per project at
  // users/{uid}/mini_projects/{projectId}. Submissions are inspected on the
  // device and reviewed by the LLM; the files themselves are not uploaded
  // (only the file name or repo URL is stored).

  CollectionReference<Map<String, dynamic>> _miniProjects(String uid) =>
      _users.doc(uid).collection('mini_projects');

  MiniProjectSpec _requireProject(String id) {
    final spec = miniProjectById(id);
    if (spec == null) throw Exception('Project not found.');
    return spec;
  }

  Future<Map<String, Map<String, dynamic>>> _miniProjectStates(String uid) async {
    try {
      final snap = await _miniProjects(uid).get();
      return {for (final d in snap.docs) d.id: d.data()};
    } on FirebaseException catch (e) {
      throw _firestoreError(e);
    }
  }

  static String? _isoTime(Object? value) =>
      value is Timestamp ? value.toDate().toIso8601String() : null;

  /// Catalog entry plus the user's progress, in MiniProject.fromMap's shape.
  static Map<String, dynamic> _projectWithState(MiniProjectSpec spec, Map<String, dynamic>? state) {
    final submitted = state?['submitted_at'] != null;
    return {
      ...spec.toMap(),
      'submission_status': state?['status'] ?? 'not_started',
      'submission_id': submitted ? spec.id : null,
      'overall_score': state?['overall_score'],
      'submitted_at': _isoTime(state?['submitted_at']),
      'reviewed_at': _isoTime(state?['reviewed_at']),
    };
  }

  /// Projects recommended for the user's role, biggest skill gap first.
  /// Projects the user has already started are always included.
  Future<List<dynamic>> fetchMiniProjects() async {
    final user = _requireUser();
    final readiness = await _readinessData();
    final states = await _miniProjectStates(user.uid);
    final gaps = <String, num>{
      for (final g in ReadinessEngine.skillGap(readiness.records, readiness.role))
        g['slug'] as String: g['gap'] as num,
    };
    return [
      for (final spec in recommendProjects(readiness.role, gaps, alwaysInclude: states.keys.toSet()))
        _projectWithState(spec, states[spec.id]),
    ];
  }

  /// { project, submission } for the detail and workspace pages.
  Future<Map<String, dynamic>> fetchMiniProjectDetail(String id) async {
    final spec = _requireProject(id);
    final user = _requireUser();
    final Map<String, dynamic>? state;
    try {
      state = (await _miniProjects(user.uid).doc(spec.id).get()).data();
    } on FirebaseException catch (e) {
      throw _firestoreError(e);
    }
    Map<String, dynamic>? submission;
    if (state != null && state['submitted_at'] != null) {
      final isGithub = state['submission_type'] == 'github';
      submission = {
        'id': spec.id,
        'user_id': user.uid,
        'mini_project_id': spec.id,
        'status': state['status'],
        'file_name': state['file_name'],
        'file_url': isGithub ? state['github_url'] : null,
        'file_type': isGithub ? 'github' : 'zip',
        'overall_score': state['overall_score'],
        'strengths': state['strengths'],
        'improvements': state['improvements'],
        'objectives_met': state['objectives_met'],
        'ai_summary': state['ai_summary'],
        'submitted_at': _isoTime(state['submitted_at']),
        'reviewed_at': _isoTime(state['reviewed_at']),
        'created_at': _isoTime(state['started_at']),
      };
    }
    return {'project': _projectWithState(spec, state), 'submission': submission};
  }

  /// Marks a project as started. Does nothing if it already was.
  Future<Map<String, dynamic>> startMiniProject(String id) async {
    final spec = _requireProject(id);
    final ref = _miniProjects(_requireUser().uid).doc(spec.id);
    try {
      final existing = await ref.get();
      if (!existing.exists) {
        await ref.set({
          'status': 'in_progress',
          'started_at': FieldValue.serverTimestamp(),
          'updated_at': FieldValue.serverTimestamp(),
        });
      }
    } on FirebaseException catch (e) {
      throw _firestoreError(e);
    }
    return {'id': spec.id, 'status': 'in_progress'};
  }

  /// Submits a ZIP archive. Only the file name is stored; the archive is
  /// read on the device (README, manifests, a few source files) for review.
  Future<Map<String, dynamic>> submitMiniProjectFile(
    String id,
    String? filePath,
    String fileName, {
    List<int>? bytes,
  }) async {
    final spec = _requireProject(id);
    if (bytes == null) throw Exception('Could not read the selected file. Pick it again.');
    final name = _safeFileName(fileName);
    final snapshot = await SubmissionInspector.fromZip(
      bytes is Uint8List ? bytes : Uint8List.fromList(bytes),
      name,
    );
    return _saveMiniProjectSubmission(spec, snapshot, {
      'submission_type': 'file',
      'file_name': name,
      'github_url': FieldValue.delete(),
    });
  }

  /// Submits a public GitHub repository, read through GitHub's public API.
  Future<Map<String, dynamic>> submitMiniProjectGitHub(String id, String githubUrl) async {
    final spec = _requireProject(id);
    final repo = GitHubRepo.parse(githubUrl);
    if (repo == null) {
      throw Exception('Enter a repository link like https://github.com/username/repo');
    }
    final snapshot = await SubmissionInspector.fromGitHub(repo);
    return _saveMiniProjectSubmission(spec, snapshot, {
      'submission_type': 'github',
      'github_url': repo.url,
      'file_name': FieldValue.delete(),
    });
  }

  /// Reviews [snapshot] and saves the submission with one write. When no
  /// review is available (LLM not configured, offline, unusable reply) the
  /// work is saved as 'submitted' without a score.
  Future<Map<String, dynamic>> _saveMiniProjectSubmission(
    MiniProjectSpec spec,
    SubmissionSnapshot snapshot,
    Map<String, dynamic> fields,
  ) async {
    final user = _requireUser();
    final ref = _miniProjects(user.uid).doc(spec.id);
    final Map<String, dynamic>? existing;
    try {
      existing = (await ref.get()).data();
    } on FirebaseException catch (e) {
      throw _firestoreError(e);
    }

    final review = await ProjectReviewer.review(spec, snapshot);
    final now = FieldValue.serverTimestamp();
    final status = review == null ? 'submitted' : 'reviewed';
    try {
      await ref.set({
        ...fields,
        'status': status,
        if (existing == null) 'started_at': now,
        'updated_at': now,
        'submitted_at': now,
        'attempts': ((existing?['attempts'] as num?)?.toInt() ?? 0) + 1,
        if (review != null) ...{
          'overall_score': review.overallScore,
          'ai_summary': review.summary,
          'strengths': review.strengths,
          'improvements': review.improvements,
          'objectives_met': review.objectivesMet,
          'reviewed_at': now,
        } else ...{
          // A new submission replaces the previous review.
          'overall_score': FieldValue.delete(),
          'ai_summary': FieldValue.delete(),
          'strengths': FieldValue.delete(),
          'improvements': FieldValue.delete(),
          'objectives_met': FieldValue.delete(),
          'reviewed_at': FieldValue.delete(),
        },
      }, SetOptions(merge: true));
    } on FirebaseException catch (e) {
      throw _firestoreError(e);
    }
    return {
      'id': spec.id,
      'status': status,
      'reviewed': review != null,
      'overall_score': review?.overallScore,
    };
  }

  // ── Code review ──────────────────────────────────────────────────────────

  /// AI review of one source file the user picked (core/devhub/code_reviewer.dart).
  /// The file stays on the device and nothing is stored: only its redacted
  /// text goes to the LLM. Throws when the AI is unavailable instead of
  /// showing a made-up review.
  Future<CodeReview> reviewCode({required String fileName, required String code}) async {
    _requireUser();
    final review = await CodeReviewer.review(fileName: _safeFileName(fileName), code: code);
    if (review == null) {
      throw Exception('The AI review is unavailable right now. Please try again in a moment.');
    }
    return review;
  }

  // ── Career simulations ───────────────────────────────────────────────────
  //
  // Sessions are stored in users/{uid}/simulations/{id}, their messages in a
  // `messages` subcollection. Replies and the final evaluation come from the
  // LLM on the device (core/simulation/simulation_coach.dart).

  static const Set<String> _simulationTypes = {'career', 'recruiter', 'salary', 'jobdesk'};

  CollectionReference<Map<String, dynamic>> _simulations(String uid) =>
      _users.doc(uid).collection('simulations');

  CollectionReference<Map<String, dynamic>> _simulationMessages(String uid, String id) =>
      _simulations(uid).doc(id).collection('messages');

  static String _clip(String s, int max) => s.length <= max ? s : s.substring(0, max);

  Future<Map<String, dynamic>> _requireSimulation(String uid, String id) async {
    final data = (await _simulations(uid).doc(id).get()).data();
    if (data == null) throw Exception('Simulation session not found.');
    return data;
  }

  Future<List<({String sender, String text})>> _simulationTranscript(String uid, String id) async {
    final snap = await _simulationMessages(uid, id).orderBy('created_at').limit(300).get();
    return [
      for (final d in snap.docs)
        (sender: d.data()['sender'] == 'user' ? 'user' : 'ai', text: d.data()['text'] as String? ?? ''),
    ];
  }

  /// Starts a session and saves its opening message: the screen's scenario,
  /// or a standard opening. Returns { simulation: {id}, firstMessage: {text} }.
  Future<Map<String, dynamic>> startSimulation(
    String type, {
    String? companyName,
    String? role,
    String? scenario,
    String level = 'General',
    bool englishOnly = false,
  }) async {
    if (!_simulationTypes.contains(type)) throw ArgumentError.value(type, 'type');
    final user = _requireUser();
    final profile = await _ensureUserDoc(user);
    final company = _clip((companyName ?? '').trim().isEmpty ? 'the company' : companyName!.trim(), 100);
    final resolvedRole = _clip(
      [role, profile['target_role']]
          .whereType<String>()
          .map((r) => r.trim())
          .firstWhere((r) => r.isNotEmpty, orElse: () => 'Software Engineer'),
      100,
    );
    final scenarioText = AiGuard.cleanText(scenario, 3000);
    final opening = scenarioText.isNotEmpty
        ? scenarioText
        : SimulationCoach.defaultOpening(type, company: company, role: resolvedRole);

    final ref = _simulations(user.uid).doc();
    final now = FieldValue.serverTimestamp();
    final batch = _users.firestore.batch()
      ..set(ref, {
        'type': type,
        'company_name': company,
        'role': resolvedRole,
        'level': _clip(level, 50),
        'english_only': englishOnly,
        'status': 'active',
        'created_at': now,
        'updated_at': now,
      })
      ..set(_simulationMessages(user.uid, ref.id).doc(), {
        'sender': 'ai',
        'text': opening,
        'created_at': now,
      });
    try {
      await batch.commit();
    } on FirebaseException catch (e) {
      throw _firestoreError(e);
    }
    return {
      'simulation': {'id': ref.id, 'type': type},
      'firstMessage': {'text': opening},
    };
  }

  /// Saves the candidate's message and the interviewer's reply. Returns
  /// { botMessage: {text}, from_ai }: from_ai is false when a standard
  /// question was used because the AI was unavailable.
  Future<Map<String, dynamic>> sendSimulationMessage(String simulationId, String text) async {
    final user = _requireUser();
    final message = _clip(text.trim(), SimulationCoach.maxMessageChars);
    if (message.isEmpty) throw Exception('Type a message first.');
    try {
      final sim = await _requireSimulation(user.uid, simulationId);
      if (sim['status'] == 'completed') throw Exception('This session has already ended.');
      final messages = _simulationMessages(user.uid, simulationId);
      await messages.add({'sender': 'user', 'text': message, 'created_at': FieldValue.serverTimestamp()});
      final transcript = await _simulationTranscript(user.uid, simulationId);
      final reply = await SimulationCoach.reply(
        type: sim['type'] as String? ?? 'recruiter',
        englishOnly: sim['english_only'] == true,
        history: [
          for (final m in transcript)
            {'role': m.sender == 'user' ? 'user' : 'assistant', 'content': m.text},
        ],
      );
      await messages.add({'sender': 'ai', 'text': reply.text, 'created_at': FieldValue.serverTimestamp()});
      return {
        'botMessage': {'text': reply.text},
        'from_ai': reply.fromAi,
      };
    } on FirebaseException catch (e) {
      throw _firestoreError(e);
    }
  }

  /// Ends the session with an AI evaluation and returns { result: { is_passed,
  /// score, feedback, rubric, negotiated_salary? } }. Calling it again returns
  /// the saved result. When the AI is unavailable it throws and the session
  /// stays open, so the user can retry: there is no made-up report.
  Future<Map<String, dynamic>> endSimulation(String simulationId) async {
    final user = _requireUser();
    try {
      final sim = await _requireSimulation(user.uid, simulationId);
      if (sim['status'] == 'completed' && sim['result'] is Map) {
        return {'result': Map<String, dynamic>.from(sim['result'] as Map)};
      }
      final transcript = await _simulationTranscript(user.uid, simulationId);
      if (!transcript.any((m) => m.sender == 'user')) {
        throw Exception('Answer at least one question before ending the session.');
      }
      final report = await SimulationCoach.evaluate(
        type: sim['type'] as String? ?? 'recruiter',
        role: sim['role'] as String? ?? 'Software Engineer',
        company: sim['company_name'] as String? ?? 'the company',
        englishOnly: sim['english_only'] == true,
        messages: transcript,
      );
      if (report == null) {
        throw Exception('The AI evaluation is unavailable right now. Try ending the session again in a moment.');
      }
      await _simulations(user.uid).doc(simulationId).update({
        'status': 'completed',
        'result': report,
        'completed_at': FieldValue.serverTimestamp(),
        'updated_at': FieldValue.serverTimestamp(),
      });
      return {'result': report};
    } on FirebaseException catch (e) {
      throw _firestoreError(e);
    }
  }

  /// { simulation, messages: [{sender, text}], result }.
  Future<Map<String, dynamic>> getSimulationDetails(String simulationId) async {
    final user = _requireUser();
    try {
      final sim = await _requireSimulation(user.uid, simulationId);
      final transcript = await _simulationTranscript(user.uid, simulationId);
      return {
        'simulation': {
          for (final e in sim.entries)
            if (e.key != 'result') e.key: e.value is Timestamp ? _isoTime(e.value) : e.value,
          'id': simulationId,
        },
        'messages': [for (final m in transcript) {'sender': m.sender, 'text': m.text}],
        'result': sim['result'],
      };
    } on FirebaseException catch (e) {
      throw _firestoreError(e);
    }
  }

  static DateTime _estimatedTime(Object? value) =>
      value is Timestamp ? value.toDate() : DateTime.now();

  /// Live messages of a session, oldest first. Each call opens a new
  /// listener, so screens should keep the stream for as long as they show
  /// the same session.
  Stream<List<ChatMessage>> simulationMessages(String simulationId) {
    final user = _requireUser();
    return _simulationMessages(user.uid, simulationId)
        .orderBy('created_at')
        .limit(300)
        .snapshots()
        .map((snap) => [
              for (final d in snap.docs)
                ChatMessage(
                  id: d.id,
                  sender: d.data()['sender'] == 'user' ? 'user' : 'ai',
                  text: d.data()['text'] as String? ?? '',
                  // A message still being written has no server time yet.
                  timestamp: _estimatedTime(d.data()['created_at']),
                ),
            ]);
  }

  /// The user's sessions, newest first.
  Stream<List<CareerSimulationSession>> simulationSessions() {
    final user = _requireUser();
    return _simulations(user.uid)
        .orderBy('created_at', descending: true)
        .limit(30)
        .snapshots()
        .map((snap) => [
              for (final d in snap.docs)
                () {
                  final data = d.data();
                  return CareerSimulationSession(
                    id: d.id,
                    userId: user.uid,
                    type: data['type'] as String? ?? '',
                    companyName: data['company_name'] as String? ?? '',
                    role: data['role'] as String? ?? '',
                    level: data['level'] as String? ?? '',
                    status: data['status'] as String? ?? 'active',
                    createdAt: _estimatedTime(data['created_at']),
                    updatedAt: _estimatedTime(data['updated_at']),
                    score: data['result'] is Map
                        ? ((data['result'] as Map)['score'] as num?)?.toInt()
                        : null,
                    englishOnly: data['english_only'] == true,
                  );
                }(),
            ]);
  }

  // ── Assessment & readiness ───────────────────────────────────────────────
  //
  // Questions are bundled with the app and graded on the device
  // (ReadinessEngine). Results are stored in users/{uid}/assessments, and the
  // dashboard numbers are calculated from them.

  CollectionReference<Map<String, dynamic>> _assessments(String uid) =>
      _users.doc(uid).collection('assessments');

  /// The signed-in user's target role and assessments (newest first).
  Future<({String? role, List<AssessmentRecord> records})> _readinessData() async {
    final user = _requireUser();
    final profile = await _ensureUserDoc(user);
    try {
      final snap = await _assessments(user.uid)
          .orderBy('completed_at', descending: true)
          .limit(50)
          .get();
      final records = <AssessmentRecord>[];
      for (final doc in snap.docs) {
        // A result saved offline has no server time yet; use the local clock.
        final data = doc.data();
        final ts = data['completed_at'];
        final completedAt = ts is Timestamp ? ts.toDate() : DateTime.now();
        records.add(AssessmentRecord.fromFirestore(doc.id, completedAt, data));
      }
      return (role: profile['target_role'] as String?, records: records);
    } on FirebaseException catch (e) {
      throw _firestoreError(e);
    }
  }

  /// Readiness score, trend, streak and growth progress for Home.
  Future<Map<String, dynamic>> getDashboardSummary() async {
    final data = await _readinessData();
    final states = await _miniProjectStates(_requireUser().uid);
    final done = states.values
        .where((s) => s['status'] == 'submitted' || s['status'] == 'reviewed')
        .length;
    return ReadinessEngine.dashboard(
      data.records,
      data.role,
      projectsDone: done,
      totalProjects: recommendProjects(data.role, const {}, alwaysInclude: states.keys.toSet()).length,
    );
  }

  /// Assessed skills with their gap to the role's required level, biggest first.
  Future<List<dynamic>> getSkillGap() async {
    final data = await _readinessData();
    return ReadinessEngine.skillGap(data.records, data.role);
  }

  /// { has_assessment, overall_score, skills_mapped, critical_gaps_count,
  /// strengths_count, categories: [{slug, name, score, required, gap, status}],
  /// plus the latest assessment's result and answer review }.
  Future<Map<String, dynamic>> getAssessmentAnalytics() async {
    final data = await _readinessData();
    return ReadinessEngine.analytics(data.records, data.role);
  }

  /// The initial-test questions for the user's target role (no answer key):
  /// [{ id, slug, name, questions: [{ id, question_type, question_text, options }] }].
  Future<List<dynamic>> getAssessmentQuestions() async {
    final profile = await _ensureUserDoc(_requireUser());
    return ReadinessEngine.questionsFor(profile['target_role'] as String?);
  }

  /// Grades the initial test on the device and saves the result.
  /// [answers] is a list of { 'question_id', 'user_answer' }. Callers must
  /// invalidate the dashboard/analytics providers afterwards.
  Future<Map<String, dynamic>> submitAssessment(
    List<Map<String, String>> answers, {
    int timeTakenSeconds = 0,
  }) async {
    final user = _requireUser();
    final profile = await _ensureUserDoc(user);
    final graded = ReadinessEngine.grade(
      answers,
      role: profile['target_role'] as String?,
      timeTakenSeconds: timeTakenSeconds,
    );
    final ref = _assessments(user.uid).doc();
    try {
      // completed_at is set by the server (the rules require it), so the
      // date can't be faked to build a streak.
      await ref.set({
        ...graded.toFirestore(),
        'completed_at': FieldValue.serverTimestamp(),
      });
    } on FirebaseException catch (e) {
      throw _firestoreError(e);
    }
    return ReadinessEngine.result(AssessmentRecord(
      id: ref.id,
      completedAt: DateTime.now(),
      role: graded.role,
      timeTakenSeconds: graded.timeTakenSeconds,
      categories: graded.categories,
      answers: graded.answers,
    ));
  }

  /// Top 10 skills for the user's target role, from the on-device skill model:
  /// [{ skill, trend_score (0-100) }].
  Future<List<dynamic>> getMarketDemand() async {
    final profile = await _ensureUserDoc(_requireUser());
    final role = (profile['target_role'] as String?)?.trim() ?? '';
    const queryFor = {
      '': 'Software Engineer',
      'Other / Exploring': 'Software Engineer',
      'Freelance': 'Full Stack Developer',
    };
    final recommender = await SkillRecommender.load();
    final result = recommender.recommend(queryFor[role] ?? role, topK: 10, threshold: 0);
    return [
      for (final s in result['skills'] as List)
        {'skill': s['skill'], 'trend_score': s['confidence_pct']},
    ];
  }

  /// Signs out of Firebase, and of Google too so the next Google sign-in
  /// shows the account picker again.
  Future<void> logout() async {
    final user = _auth.currentUser;
    final usedGoogle =
        user?.providerData.any((p) => p.providerId == 'google.com') ?? false;
    if (!kIsWeb && usedGoogle) {
      try {
        await _initGoogle();
        await GoogleSignIn.instance.signOut();
      } catch (e) {
        debugPrint('Google sign-out failed: $e');
      }
    }
    await _auth.signOut();
  }
}
