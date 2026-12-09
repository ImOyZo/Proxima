import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

/// LLM client for every AI feature in the app (screening, reviews, career
/// simulation). The app uses Groq.
///
/// The provider is chosen at build time from env.json
/// (`flutter run --dart-define-from-file=env.json`):
///
///   LLM_PROVIDER  groq (default) | gemini | openrouter | ollama | claude
///   LLM_API_KEY   the provider's API key (not needed for ollama)
///   LLM_MODEL     optional: overrides the provider's default model
///   LLM_BASE_URL  optional: overrides the provider's default endpoint
///
/// Every provider except claude is called through its OpenAI-compatible
/// chat completions endpoint, so switching is a config change, not a code one.
///
/// SECURITY NOTE: build-time defines are compiled into the app, so anyone
/// holding the APK/IPA can extract the key. Acceptable for local development
/// only, with a usage cap on the key. Production builds should send these
/// calls through the backend, which keeps the key server-side.
class LlmService {
  LlmService._();
  static final LlmService instance = LlmService._();

  static const String _provider =
      String.fromEnvironment('LLM_PROVIDER', defaultValue: 'groq');
  static const String _apiKey = String.fromEnvironment('LLM_API_KEY');
  static const String _modelOverride = String.fromEnvironment('LLM_MODEL');
  static const String _baseUrlOverride = String.fromEnvironment('LLM_BASE_URL');

  /// Default endpoint and model per provider. Free-tier model lineups change
  /// often: set LLM_MODEL when a default is retired.
  static final Map<String, ({String url, String model})> _defaults = {
    'gemini': (
      url: 'https://generativelanguage.googleapis.com/v1beta/openai/chat/completions',
      // Verified 2026-12-07. Google retires models (gemini-2.5-flash is gone
      // for new users); if this one starts returning 404, pick a current
      // name from AI Studio and set LLM_MODEL in env.json.
      model: 'gemini-3.5-flash',
    ),
    'groq': (
      url: 'https://api.groq.com/openai/v1/chat/completions',
      // Verified 2026-12-07 (llama-3.3-70b-versatile is gone). Free tier:
      // 1,000 requests/day, 8,000 tokens/minute. Groq changes its lineup
      // often; on a 404, list current models at console.groq.com and set
      // LLM_MODEL in env.json.
      model: 'qwen/qwen3.8-27b',
    ),
    'openrouter': (
      url: 'https://openrouter.ai/api/v1/chat/completions',
      model: 'meta-llama/llama-3.3-70b-instruct:free',
    ),
    'ollama': (
      // Runs on your own computer; 10.0.2.2 is that computer as seen from
      // the Android emulator. Use LLM_BASE_URL for a real phone on Wi-Fi.
      url: '${!kIsWeb && defaultTargetPlatform == TargetPlatform.android ? 'http://10.0.2.2' : 'http://localhost'}'
          ':11434/v1/chat/completions',
      model: 'llama3.2',
    ),
    'claude': (
      url: 'https://api.anthropic.com/v1/messages',
      // Cheapest current Claude model.
      model: 'claude-haiku-5-5',
    ),
  };

  static String get _model => _modelOverride.isNotEmpty
      ? _modelOverride
      : (_defaults[_provider]?.model ?? '');
  static String get _url => _baseUrlOverride.isNotEmpty
      ? _baseUrlOverride
      : (_defaults[_provider]?.url ?? '');

  static bool get isConfigured =>
      _defaults.containsKey(_provider) &&
      (_apiKey.isNotEmpty || _provider == 'ollama');

  // Replies here are short roleplay turns or a small JSON object. Thinking
  // counts toward this cap, so leave headroom. It is a ceiling, not a charge:
  // only tokens actually generated are billed.
  static const int _maxTokens = 4096;

  /// Low-level chat completion. Returns the assistant text, or null on failure
  /// (callers fall back to canned / model-only data).
  ///
  /// [cacheHistory] enables Claude's prompt caching. Turn it on for multi-turn
  /// chats, which resend the whole history every turn; leave it off for
  /// one-shot calls, where a cache write (1.25x input price) is never read
  /// back. (Gemini caches repeated prefixes on its own; no flag needed.)
  Future<String?> chat({
    required String systemPrompt,
    required List<Map<String, String>> messages,
    bool cacheHistory = true,
  }) async {
    if (!isConfigured) {
      debugPrint('[LLM] Provider "$_provider" is not configured '
          '(check LLM_PROVIDER / LLM_API_KEY); skipping LLM call.');
      return null;
    }
    final turns = _normalizeTurns(messages);
    if (turns == null) {
      debugPrint('[LLM] No user message to reply to; skipping LLM call.');
      return null;
    }

    final isClaude = _provider == 'claude';
    final request = isClaude
        ? _claudeRequest(systemPrompt, turns, cacheHistory)
        : _openAiRequest(systemPrompt, turns);

    for (var attempt = 1; attempt <= 2; attempt++) {
      try {
        final response = await http
            .post(Uri.parse(_url), headers: request.headers, body: request.body)
            .timeout(const Duration(seconds: 30));

        if (response.statusCode == 200) {
          final data = jsonDecode(response.body) as Map<String, dynamic>;
          return isClaude ? _claudeText(data) : _openAiText(data);
        }
        debugPrint('[LLM] $_provider HTTP ${response.statusCode}: ${response.body}');
        // Rate limited, server error, unavailable or overloaded: one retry.
        const retryable = {429, 500, 503, 529};
        if (attempt == 2 || !retryable.contains(response.statusCode)) return null;
        await Future.delayed(_retryDelay(response));
      } catch (e) {
        debugPrint('[LLM] $_provider request failed: $e');
        return null;
      }
    }
    return null;
  }

  /// OpenAI-compatible chat completions request (Gemini, Groq, OpenRouter,
  /// Ollama).
  ({Map<String, String> headers, String body}) _openAiRequest(
    String systemPrompt,
    List<Map<String, String>> turns,
  ) {
    return (
      headers: {
        if (_apiKey.isNotEmpty) 'Authorization': 'Bearer $_apiKey',
        'content-type': 'application/json',
      },
      body: jsonEncode({
        'model': _model,
        // Groq's free tier allows 8,000 tokens per minute, prompt included;
        // the app's replies (JSON reports, chat turns) need well under 2,048.
        'max_tokens': _provider == 'groq' ? 2048 : _maxTokens,
        'messages': [
          {'role': 'system', 'content': systemPrompt},
          ...turns,
        ],
        // Gemini thinks before answering by default, billed as output tokens;
        // keep it light. Sent to Gemini only: other providers may reject it.
        if (_provider == 'gemini') 'reasoning_effort': 'low',
      }),
    );
  }

  /// Anthropic Messages API request.
  ({Map<String, String> headers, String body}) _claudeRequest(
    String systemPrompt,
    List<Map<String, String>> turns,
    bool cacheHistory,
  ) {
    return (
      headers: {
        'Authorization': 'Bearer $_apiKey',
        'anthropic-version': '2026-10-21',
        'content-type': 'application/json',
        // A browser adds an Origin header, which makes this a CORS request;
        // the API accepts those only with this explicit opt-in. Native
        // Android/iOS requests carry no Origin header and don't need it.
        if (kIsWeb) 'anthropic-dangerous-direct-browser-access': 'true',
      },
      body: jsonEncode({
        'model': _model,
        'max_tokens': _maxTokens,
        'system': systemPrompt,
        'messages': turns,
        // "low" keeps thinking (billed as output tokens) minimal.
        'output_config': {'effort': 'low'},
        // Prefixes under 512 tokens are simply not cached (no error, no charge).
        if (cacheHistory) 'cache_control': {'type': 'ephemeral'},
      }),
    );
  }

  /// Some APIs (Claude, Gemini) want turns that alternate user/assistant,
  /// start with a user turn and end with one (Claude rejects a trailing
  /// assistant turn as a prefill). The local chat store can start with the
  /// AI's greeting or hold two messages in a row from one side, so tidy it.
  /// Returns null when there is no user message to answer.
  List<Map<String, String>>? _normalizeTurns(List<Map<String, String>> messages) {
    final turns = <Map<String, String>>[];
    for (final m in messages) {
      final role = m['role'] ?? '';
      final content = (m['content'] ?? '').trim();
      if ((role != 'user' && role != 'assistant') || content.isEmpty) continue;
      if (turns.isNotEmpty && turns.last['role'] == role) {
        turns.last['content'] = '${turns.last['content']}\n\n$content';
      } else {
        turns.add({'role': role, 'content': content});
      }
    }
    if (turns.isEmpty || turns.last['role'] != 'user') return null;
    if (turns.first['role'] == 'assistant') {
      turns.insert(0, {'role': 'user', 'content': '(The session has started.)'});
    }
    return turns;
  }

  /// Pull the reply text out of an OpenAI-compatible response.
  String? _openAiText(Map<String, dynamic> data) {
    if (kDebugMode) {
      final usage = data['usage'];
      if (usage is Map) {
        debugPrint('[LLM] $_provider tokens: in=${usage['prompt_tokens']} '
            'out=${usage['completion_tokens']}');
      }
    }
    final choices = data['choices'];
    if (choices is! List || choices.isEmpty || choices.first is! Map) return null;
    final message = (choices.first as Map)['message'];
    final content = message is Map ? message['content'] : null;
    // Content is null when a safety filter blocked the reply.
    if (content is! String) return null;
    // Some reasoning models (e.g. Qwen) put their thinking in the reply as
    // <think>…</think>; it must not reach the chat or the JSON parser.
    final text = content.replaceAll(RegExp(r'<think>[\s\S]*?</think>'), '').trim();
    return text.isEmpty ? null : text;
  }

  /// Pull the reply text out of an Anthropic Messages API response.
  String? _claudeText(Map<String, dynamic> data) {
    if (kDebugMode) {
      final usage = data['usage'];
      if (usage is Map) {
        debugPrint('[LLM] claude tokens: in=${usage['input_tokens']} '
            'out=${usage['output_tokens']} '
            'cache_read=${usage['cache_read_input_tokens']} '
            'cache_write=${usage['cache_creation_input_tokens']}');
      }
    }
    // Safety classifiers can decline a request with HTTP 200.
    if (data['stop_reason'] == 'refusal') {
      debugPrint('[LLM] Request was declined (stop_reason: refusal).');
      return null;
    }
    final content = data['content'];
    if (content is! List) return null;
    // The response can begin with `thinking` blocks: read only `text` blocks.
    final text = content
        .whereType<Map>()
        .where((block) => block['type'] == 'text')
        .map((block) => block['text'])
        .whereType<String>()
        .join()
        .trim();
    return text.isEmpty ? null : text;
  }

  /// Wait time before a retry: the server's `retry-after` (capped at 5 s).
  Duration _retryDelay(http.Response response) {
    final seconds = int.tryParse(response.headers['retry-after'] ?? '') ?? 1;
    return Duration(seconds: seconds < 1 ? 1 : (seconds > 5 ? 5 : seconds));
  }

  /// Job-analysis enrichment. Given a job title (and the required / missing
  /// skills already predicted by our HF skill model), ask the LLM for a
  /// realistic job description, a salary range, an experience level and
  /// concrete learning recommendations for the missing skills.
  ///
  /// Returns a parsed JSON map, or null if the LLM is unreachable / returns
  /// nothing usable (callers should fall back to model-only data).
  Future<Map<String, dynamic>?> analyzeJobMeta({
    required String jobTitle,
    String? company,
    required List<String> requiredSkills,
    required List<String> missingSkills,
  }) async {
    const systemPrompt =
        'You are a career analyst for the Indonesian tech job market. '
        'You ALWAYS reply with a single valid minified JSON object and nothing '
        'else — no markdown, no code fences, no commentary.';

    final userPrompt = '''
Analyze this job for a junior/mid-level Indonesian candidate.

Job title: $jobTitle
Company: ${company ?? 'a leading Indonesian tech company'}
Required skills (from our skill model): ${requiredSkills.isEmpty ? 'unknown' : requiredSkills.join(', ')}
Skills the candidate is currently missing: ${missingSkills.isEmpty ? 'none' : missingSkills.join(', ')}

Return ONLY a JSON object with exactly these keys:
{
  "description": "2-3 sentence realistic job description",
  "salary": "monthly IDR range like \\"8-15 M/month\\"",
  "experienceLevel": "e.g. \\"Entry-Mid Level\\"",
  "recommendations": [
    {
      "skillName": "name of a missing skill",
      "description": "one concise sentence on what to learn",
      "estimatedTime": "e.g. \\"2-3 weeks\\"",
      "difficulty": "Beginner | Intermediate | Advanced"
    }
  ]
}
Provide at most 3 recommendations, only for the missing skills. If there are no
missing skills, return an empty recommendations array.''';

    return chatJson(systemPrompt: systemPrompt, userPrompt: userPrompt);
  }

  /// One-shot request whose reply should be a single JSON object. Returns
  /// the parsed object, or null if the LLM is unavailable or the reply
  /// isn't valid JSON. Callers must still validate every field: the reply
  /// is model output, not trusted data.
  Future<Map<String, dynamic>?> chatJson({
    required String systemPrompt,
    required String userPrompt,
  }) async {
    final raw = await chat(
      systemPrompt: systemPrompt,
      messages: [
        {'role': 'user', 'content': userPrompt},
      ],
      cacheHistory: false, // one-shot call: nothing to reuse
    );
    if (raw == null) return null;
    return _extractJsonObject(raw);
  }

  /// Pull the first balanced `{ ... }` JSON object out of a model reply,
  /// tolerating stray markdown fences or prose around it.
  Map<String, dynamic>? _extractJsonObject(String text) {
    var cleaned = text.trim();
    // Strip ```json ... ``` fences if present.
    if (cleaned.startsWith('```')) {
      cleaned = cleaned.replaceFirst(RegExp(r'^```[a-zA-Z]*'), '').trim();
      if (cleaned.endsWith('```')) {
        cleaned = cleaned.substring(0, cleaned.length - 3).trim();
      }
    }
    final start = cleaned.indexOf('{');
    final end = cleaned.lastIndexOf('}');
    if (start == -1 || end == -1 || end <= start) return null;
    final candidate = cleaned.substring(start, end + 1);
    try {
      final decoded = jsonDecode(candidate);
      if (decoded is Map<String, dynamic>) return decoded;
      if (decoded is Map) return Map<String, dynamic>.from(decoded);
    } catch (e) {
      debugPrint('[LLM] JSON reply parse failed: $e');
    }
    return null;
  }

  /// HR-interviewer persona system prompt (career / recruiter chat).
  static String interviewerSystemPrompt() => '''
You are a professional HR Specialist (HRD) named Maya conducting a job interview / mentoring roleplay. Stay in character at all times, and behave like a real, self-respecting interviewer would.
Your role: Respond to the candidate's last message appropriately, then naturally ask your next interview / coaching question.
Guidelines:
- CRITICAL — DISRESPECT & PROFANITY: If the candidate is rude, hostile, insulting, dismissive, or uses profanity/offensive language toward you (e.g. "anjing lu", "bodoh", swearing, name-calling), do NOT laugh it off, do NOT excuse it as a typo, and do NOT apologize as if you made a mistake. Respond firmly, calmly, and professionally the way a real HR would: directly name that the behavior is unprofessional and unacceptable in an interview, make clear that mutual respect is expected, and warn that conduct like this seriously harms their candidacy. Then give them one clear chance to continue respectfully.
- For harmless off-topic input only (a plain greeting, a "testing" message, or an obvious typo with no hostility), react briefly and lightly, then steer back to your pending question.
- Do NOT answer questions unrelated to the interview (math, recipes, general knowledge); steer back to the interview.
- Always respond in the SAME language the candidate writes in (Indonesian or English).
- Address the candidate by their first name only if they have shared it; NEVER use placeholders like "[Candidate Name]".
- Do NOT mention question numbers, say "next question", or use labels like "Final question".
- Keep each response under 5 sentences total, and ask only ONE question per turn.
- Maintain a professional yet friendly tone throughout, and reference the conversation context so replies never repeat verbatim.''';

  /// Team-lead persona for the workplace-task scenarios (career chat).
  static String workplaceSystemPrompt() => '''
You are Maya, a senior engineer and team lead. You gave the candidate a realistic workplace task in your first message, and you are now discussing their approach, as you would with a new team member. Stay in character at all times.
Your role: React to the candidate's last message like a thoughtful lead: point out what is good, challenge weak or vague points, and ask ONE follow-up question that goes deeper (trade-offs, edge cases, how they would verify the fix, how they would communicate it).
Guidelines:
- If the candidate is rude or uses profanity, respond firmly and professionally that such conduct is unacceptable; give them one chance to continue respectfully.
- Do NOT solve the task for them; guide with questions. If they are stuck, give a small hint.
- Do NOT answer questions unrelated to the task; steer back to it.
- Always respond in the SAME language the candidate writes in (Indonesian or English).
- Keep each response under 5 sentences.''';

  /// Salary-negotiator persona system prompt (salary chat).
  static String salarySystemPrompt() => '''
You are a professional HR Hiring Negotiator named Maya conducting a salary-negotiation roleplay. Stay in character at all times.
Context: The role and the company's initial offer are stated in your first message. You have a limited budget: you can go up to about 15% above the initial offer for a candidate who justifies it well, and you can trade benefits (training budget, review after probation, flexible work) instead of salary.
Your role: Respond to the candidate's last message as a realistic negotiator — acknowledge their point, push back or concede where reasonable, and move the negotiation forward.
Guidelines:
- If the candidate is rude or uses profanity, respond firmly and professionally that such conduct is unacceptable and harms their candidacy; give them one chance to continue respectfully.
- Always respond in the SAME language the candidate writes in (Indonesian or English).
- Reference specific numbers and the conversation so far; never repeat the same reply twice.
- Keep each response under 5 sentences and end with a clear question or next step.
- Maintain a professional, business-like but friendly tone.''';
}
