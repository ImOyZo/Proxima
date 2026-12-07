import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show rootBundle;

/// Recommends the IT skills a job title needs, entirely on the device.
///
/// This is a port of the Wirakarsa AI team's hybrid recommender, which used to
/// run as a Flask API on a Hugging Face Space:
///
/// 1. Content-based: the job title's TF-IDF vector is compared (cosine
///    similarity) with the 264 known job titles, and their skill rows are
///    summed, weighted by that similarity.
/// 2. Neural collaborative filtering: a Keras model's score of every skill for
///    the single best-matching known job. Those scores were computed for all
///    known jobs by `ml/export_model.py`, so no TensorFlow is needed here.
/// 3. Hybrid: `alpha * ncf + (1 - alpha) * content`, top [topK] skills (exact
///    ties broken by skill order, so results are deterministic).
///
/// The data is bundled with the app ([assetPath]), so job titles never leave
/// the phone and the feature works offline.
class SkillRecommender {
  SkillRecommender._({
    required this.alpha,
    required this.topK,
    required this.threshold,
    required bool lowercase,
    required int minN,
    required int maxN,
    required Set<String> stopWords,
    required bool binary,
    required bool sublinearTf,
    required Map<String, int> vocabulary,
    required Float64List idf,
    required this.jobs,
    required this.skills,
    required List<_SparseRow> jobTfidf,
    required List<_SparseRow> jobSkill,
    required List<Float64List> ncfTerm,
  })  : _lowercase = lowercase,
        _minN = minN,
        _maxN = maxN,
        _stopWords = stopWords,
        _binary = binary,
        _sublinearTf = sublinearTf,
        _vocabulary = vocabulary,
        _idf = idf,
        _jobTfidf = jobTfidf,
        _jobSkill = jobSkill,
        _ncfTerm = ncfTerm;

  static const String assetPath = 'assets/ml/skill_recommender.json';

  /// Longest job title accepted; anything longer is cut off.
  static const int maxQueryLength = 200;

  final double alpha;
  final int topK;
  final double threshold;
  final List<String> jobs;
  final List<String> skills;

  final bool _lowercase;
  final int _minN;
  final int _maxN;
  final Set<String> _stopWords;
  final bool _binary;
  final bool _sublinearTf;
  final Map<String, int> _vocabulary;
  final Float64List _idf;
  final List<_SparseRow> _jobTfidf;
  final List<_SparseRow> _jobSkill;
  final List<Float64List> _ncfTerm;

  // scikit-learn's default token_pattern `(?u)\b\w\w+\b`: runs of two or more
  // Unicode letters, digits or underscores.
  static final RegExp _token = RegExp(r'[\p{L}\p{N}_]{2,}', unicode: true);

  static Future<SkillRecommender>? _loading;

  /// The bundled recommender, loaded once (JSON parsing runs off the UI thread).
  static Future<SkillRecommender> load() {
    return _loading ??= () async {
      try {
        final text = await rootBundle.loadString(assetPath);
        final json = await compute(_decode, text);
        return SkillRecommender.fromJson(json);
      } catch (_) {
        _loading = null; // let a later call retry
        rethrow;
      }
    }();
  }

  static Map<String, dynamic> _decode(String text) =>
      jsonDecode(text) as Map<String, dynamic>;

  factory SkillRecommender.fromJson(Map<String, dynamic> json) {
    if (json['format'] != 1) {
      throw FormatException('Unsupported skill recommender format: ${json['format']}');
    }
    final tfidf = json['tfidf'] as Map<String, dynamic>;
    final ngram = (tfidf['ngram_range'] as List).cast<num>();
    final skills = (json['skills'] as List).cast<String>();

    return SkillRecommender._(
      alpha: (json['alpha'] as num).toDouble(),
      topK: (json['top_k'] as num).toInt(),
      threshold: (json['threshold'] as num).toDouble(),
      lowercase: tfidf['lowercase'] as bool,
      minN: ngram[0].toInt(),
      maxN: ngram[1].toInt(),
      stopWords: (tfidf['stop_words'] as List).cast<String>().toSet(),
      binary: tfidf['binary'] as bool,
      sublinearTf: tfidf['sublinear_tf'] as bool,
      vocabulary: (tfidf['vocabulary'] as Map).map(
        (term, index) => MapEntry(term as String, (index as num).toInt()),
      ),
      idf: _doubles(tfidf['idf'] as List),
      jobs: (json['jobs'] as List).cast<String>(),
      skills: skills,
      jobTfidf: [for (final row in json['job_tfidf'] as List) _SparseRow.fromJson(row as List)],
      jobSkill: [for (final row in json['job_skill'] as List) _SparseRow.fromJson(row as List)],
      ncfTerm: [for (final row in json['ncf_term'] as List) _doubles(row as List)],
    );
  }

  static Float64List _doubles(List values) =>
      Float64List.fromList([for (final v in values) (v as num).toDouble()]);

  /// The recommended skills for [jobTitle], in the same shape the old
  /// `/predict` API returned (so `JobAnalysisResponse.fromJson` reads it):
  /// `{status, job_title, matched_job_similarity, matched_job_similarity_pct,
  /// threshold_applied, skills: [{skill, confidence, confidence_pct}]}`.
  Map<String, dynamic> recommend(String jobTitle, {int? topK, double? threshold}) {
    var query = jobTitle.trim();
    if (query.isEmpty) {
      throw ArgumentError('Job title cannot be empty.');
    }
    if (query.length > maxQueryLength) {
      query = query.substring(0, maxQueryLength);
    }
    final k = math.max(1, math.min(topK ?? this.topK, skills.length));
    final minConfidence = threshold ?? this.threshold;

    // 1. Content-based scores.
    final queryVector = _tfidf(query);
    final queryNorm = _norm(queryVector.values);
    final similarities = Float64List(jobs.length);
    for (var j = 0; j < jobs.length; j++) {
      final row = _jobTfidf[j];
      if (queryNorm == 0 || row.norm == 0) continue;
      var dot = 0.0;
      for (var i = 0; i < row.indices.length; i++) {
        final q = queryVector[row.indices[i]];
        if (q != null) dot += q * row.values[i];
      }
      similarities[j] = dot / (queryNorm * row.norm);
    }

    final content = Float64List(skills.length);
    for (var j = 0; j < jobs.length; j++) {
      final sim = similarities[j];
      if (sim == 0) continue;
      final row = _jobSkill[j];
      for (var i = 0; i < row.indices.length; i++) {
        content[row.indices[i]] += sim * row.values[i];
      }
    }
    final maxContent = content.reduce(math.max);
    if (maxContent > 0) {
      for (var s = 0; s < content.length; s++) {
        content[s] /= maxContent;
      }
    }

    // 2. Best-matching known job (first one on ties, like numpy.argmax).
    var best = 0;
    for (var j = 1; j < jobs.length; j++) {
      if (similarities[j] > similarities[best]) best = j;
    }

    // 3. Hybrid score and top-k. The stored NCF term is already alpha * NCF,
    // computed in float32 like the original, so the same skills tie. Exact
    // ties (common: the NCF output saturates at 1.0) go to the lower index.
    final ncfTerm = _ncfTerm[best];
    final hybrid = Float64List(skills.length);
    for (var s = 0; s < skills.length; s++) {
      hybrid[s] = ncfTerm[s] + (1 - alpha) * content[s];
    }
    final order = List<int>.generate(skills.length, (s) => s)
      ..sort((a, b) {
        final byScore = hybrid[b].compareTo(hybrid[a]);
        return byScore != 0 ? byScore : a.compareTo(b);
      });

    final results = <Map<String, dynamic>>[];
    for (final s in order.take(k)) {
      final confidence = _round(hybrid[s], 4);
      if (confidence < minConfidence) continue;
      results.add({
        'skill': skills[s],
        'confidence': confidence,
        'confidence_pct': _round(hybrid[s] * 100, 1),
      });
    }

    final bestSimilarity = similarities[best];
    return {
      'status': 'success',
      'job_title': query,
      'matched_job_similarity': _round(bestSimilarity, 4),
      'matched_job_similarity_pct': _round(bestSimilarity * 100, 1),
      'threshold_applied': minConfidence,
      'skills': results,
    };
  }

  /// TF-IDF vector of [text] as {column: weight}, like TfidfVectorizer.transform
  /// before its L2 normalization (cosine similarity normalizes anyway).
  Map<int, double> _tfidf(String text) {
    final source = _lowercase ? text.toLowerCase() : text;
    final tokens = [
      for (final m in _token.allMatches(source))
        if (!_stopWords.contains(m[0])) m[0]!,
    ];

    final counts = <int, int>{};
    for (var n = _minN; n <= _maxN; n++) {
      for (var i = 0; i + n <= tokens.length; i++) {
        final term = n == 1 ? tokens[i] : tokens.sublist(i, i + n).join(' ');
        final column = _vocabulary[term];
        if (column != null) counts[column] = (counts[column] ?? 0) + 1;
      }
    }

    return counts.map((column, count) {
      final tf = _binary ? 1.0 : (_sublinearTf ? 1 + math.log(count) : count.toDouble());
      return MapEntry(column, tf * _idf[column]);
    });
  }

  static double _norm(Iterable<double> values) {
    var sum = 0.0;
    for (final v in values) {
      sum += v * v;
    }
    return math.sqrt(sum);
  }

  // Python's round(x, digits): correctly rounded decimal, like toStringAsFixed.
  static double _round(double value, int digits) =>
      double.parse(value.toStringAsFixed(digits));
}

class _SparseRow {
  _SparseRow(this.indices, this.values) : norm = SkillRecommender._norm(values);

  factory _SparseRow.fromJson(List json) => _SparseRow(
        Int32List.fromList((json[0] as List).cast<num>().map((n) => n.toInt()).toList()),
        SkillRecommender._doubles(json[1] as List),
      );

  final Int32List indices;
  final Float64List values;
  final double norm;
}
