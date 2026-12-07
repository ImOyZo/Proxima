"""Export the hybrid skill recommender so the app can run it on the phone.

The original model (from the Wirakarsa AI team, served by a Flask app on a
Hugging Face Space) has three parts:

  1. Content-based: TF-IDF of the job title, cosine similarity against the 264
     known job titles, then a similarity-weighted sum of their skill rows.
  2. Neural collaborative filtering (Keras): scores every skill for the single
     best-matching known job.
  3. Hybrid: 0.6 * NCF + 0.4 * content-based, top 10 skills.

The NCF model is only ever asked about one of the 264 known jobs, so all of
its outputs (264 x 210) are computed here once. Everything left is plain
arithmetic that the Dart code in lib/core/ml/skill_recommender.dart repeats,
so the app needs no TensorFlow and no server.

Outputs:
  assets/ml/skill_recommender.json                 data the app loads
  test/fixtures/skill_recommender_golden.json      original model's answers,
                                                   used by the Dart unit test

Run from the repository root:
  ml/.venv/Scripts/python -I ml/export_model.py
"""
from __future__ import annotations

import hashlib
import json
import math
import pickle
import re
import sys
from pathlib import Path

import numpy as np

ROOT = Path(__file__).resolve().parent.parent
MODEL_DIR = ROOT / "ml" / "model"
ASSETS_PKL = MODEL_DIR / "hybrid_assets.pkl"
MODEL_KERAS = MODEL_DIR / "hybrid_ncf_model.keras"
OUT_ASSET = ROOT / "assets" / "ml" / "skill_recommender.json"
OUT_GOLDEN = ROOT / "test" / "fixtures" / "skill_recommender_golden.json"

# Same constants as the original app.py.
ALPHA = 0.6
TOP_K = 10
THRESHOLD = 0.1

# SHA-256 of the files published on huggingface.co/spaces/dianpurbow/wirakarsa.
EXPECTED_SHA256 = {
    ASSETS_PKL.name: "b0bee7a5220820ce2b6f38b9bddc13c97b97dbf4c2e8855f9dce5f40501df895",
    MODEL_KERAS.name: "e5345f26f6a49596194739281a95b8f97c8d5f6175b38627f3c1bb62d92e6523",
}

# The only classes hybrid_assets.pkl may create. Unpickling runs code, so
# anything else (os.system, builtins.eval, ...) is refused.
ALLOWED_GLOBALS = {
    ("numpy", "ndarray"), ("numpy", "dtype"), ("numpy", "float64"),
    ("numpy._core.multiarray", "_reconstruct"), ("numpy._core.multiarray", "scalar"),
    ("numpy.core.multiarray", "_reconstruct"), ("numpy.core.multiarray", "scalar"),
    ("sklearn.feature_extraction.text", "TfidfVectorizer"),
    ("sklearn.feature_extraction.text", "TfidfTransformer"),
}

# Queries for the golden file: all known titles, variations, and inputs with
# few or no matches (to cover the fallback paths).
EXTRA_QUERIES = [
    "software engineer", "Senior Backend Developer", "frontend dev (React)",
    "data scientist", "Machine Learning Engineer", "devops", "cloud architect",
    "UI/UX designer", "mobile developer flutter", "android developer",
    "QA tester", "cyber security analyst", "network administrator",
    "database administrator", "product manager", "business analyst",
    "full stack web developer", "game developer", "IT support",
    "penetration tester", "data engineer big data", "AI researcher",
    "Pengembang Perangkat Lunak", "analis data", "zzzz qqqq", "a", "123",
    "chef", "Ingénieur logiciel", "SECURITY ENGINEER!!!",
]


class _SafeUnpickler(pickle.Unpickler):
    def find_class(self, module: str, name: str):
        if (module, name) not in ALLOWED_GLOBALS:
            raise pickle.UnpicklingError(f"refusing to load {module}.{name}")
        return super().find_class(module, name)


def _sha256(path: Path) -> str:
    return hashlib.sha256(path.read_bytes()).hexdigest()


def _check_inputs() -> None:
    for path in (ASSETS_PKL, MODEL_KERAS):
        if not path.exists():
            sys.exit(f"Missing {path}. Put the original model files in ml/model/.")
        actual = _sha256(path)
        if actual != EXPECTED_SHA256[path.name]:
            sys.exit(f"{path.name} does not match the published model (sha256 {actual}).")


def _load_assets() -> dict:
    with ASSETS_PKL.open("rb") as f:
        assets = _SafeUnpickler(f).load()
    for key in ("tfidf", "tfidf_matrix", "job_skill_matrix", "job_titles", "skills"):
        if key not in assets:
            sys.exit(f"hybrid_assets.pkl has no '{key}'")
    return assets


def _tfidf_config(tfidf) -> dict:
    """The vectorizer settings the Dart side has to reproduce."""
    unsupported = {
        "analyzer": (tfidf.analyzer, "word"),
        "strip_accents": (tfidf.strip_accents, None),
        "preprocessor": (tfidf.preprocessor, None),
        "tokenizer": (tfidf.tokenizer, None),
        "token_pattern": (tfidf.token_pattern, r"(?u)\b\w\w+\b"),
        "norm": (tfidf.norm, "l2"),
        "use_idf": (tfidf.use_idf, True),
    }
    for name, (actual, supported) in unsupported.items():
        if actual != supported:
            sys.exit(f"TfidfVectorizer.{name}={actual!r} is not supported by the Dart port")

    stop_words = tfidf.get_stop_words()
    return {
        "lowercase": bool(tfidf.lowercase),
        "ngram_range": [int(n) for n in tfidf.ngram_range],
        "stop_words": sorted(stop_words) if stop_words else [],
        "binary": bool(tfidf.binary),
        "sublinear_tf": bool(tfidf.sublinear_tf),
        "vocabulary": {term: int(i) for term, i in sorted(tfidf.vocabulary_.items())},
        "idf": [float(x) for x in tfidf.idf_],
    }


def _sparse_rows(matrix: np.ndarray) -> list[list[list]]:
    """Each row as [[column indices], [values]]: most entries are zero."""
    rows = []
    for row in np.asarray(matrix, dtype=np.float64):
        idx = np.flatnonzero(row)
        rows.append([idx.tolist(), [float(row[i]) for i in idx]])
    return rows


def _ncf_table(model, num_jobs: int, num_skills: int) -> np.ndarray:
    jobs = np.repeat(np.arange(num_jobs), num_skills)
    skills = np.tile(np.arange(num_skills), num_jobs)
    scores = model.predict([jobs, skills], batch_size=4096, verbose=0)
    return scores.reshape(num_jobs, num_skills).astype(np.float32)


def _original_recommend(assets, model, query: str) -> dict:
    """The /predict logic of the original app.py, unchanged, for the golden file."""
    from sklearn.metrics.pairwise import cosine_similarity

    tfidf, tfidf_matrix = assets["tfidf"], assets["tfidf_matrix"]
    job_skill_matrix, skills = assets["job_skill_matrix"], assets["skills"]
    num_skills = len(skills)

    query_vec = tfidf.transform([query]).toarray()
    job_similarities = cosine_similarity(query_vec, tfidf_matrix)[0]
    cbf_scores = job_similarities.dot(job_skill_matrix)
    if cbf_scores.max() > 0:
        cbf_scores = cbf_scores / cbf_scores.max()
    best = int(np.argmax(job_similarities)) if job_similarities.max() > 0 else 0
    ncf_scores = model.predict(
        [np.full(num_skills, best), np.arange(num_skills)], verbose=0
    ).flatten()
    hybrid = (ALPHA * ncf_scores) + ((1 - ALPHA) * cbf_scores)
    # The one change from app.py: np.argsort(hybrid)[-TOP_K:][::-1] leaves the
    # order of exactly tied skills unspecified (it can differ between CPUs),
    # and ties are common because the NCF output saturates at 1.0. Break ties
    # by skill index so the result is deterministic and reproducible.
    top = sorted(range(num_skills), key=lambda i: (-hybrid[i], i))[:TOP_K]
    recs = [
        {
            "skill": skills[i],
            "confidence": round(float(hybrid[i]), 4),
            "confidence_pct": round(float(hybrid[i]) * 100, 1),
        }
        for i in top
    ]
    best_sim = float(job_similarities[best])
    return {
        "job_title": query,
        "matched_job_similarity": round(best_sim, 4),
        "matched_job_similarity_pct": round(best_sim * 100, 1),
        "skills": [r for r in recs if r["confidence"] >= THRESHOLD],
    }


def _port_recommend(data: dict, query: str) -> dict:
    """Pure-Python twin of the Dart code, run only on the exported JSON."""
    cfg = data["tfidf"]
    text = query.lower() if cfg["lowercase"] else query
    tokens = re.findall(r"(?u)\b\w\w+\b", text)
    stop = set(cfg["stop_words"])
    tokens = [t for t in tokens if t not in stop]
    lo, hi = cfg["ngram_range"]
    terms = []
    for n in range(lo, hi + 1):
        terms += [" ".join(tokens[i:i + n]) for i in range(len(tokens) - n + 1)]

    counts: dict[int, float] = {}
    for term in terms:
        col = cfg["vocabulary"].get(term)
        if col is not None:
            counts[col] = counts.get(col, 0) + 1
    vec = {}
    for col, tf in counts.items():
        if cfg["binary"]:
            tf = 1.0
        elif cfg["sublinear_tf"]:
            tf = 1.0 + math.log(tf)
        vec[col] = tf * cfg["idf"][col]
    qnorm = math.sqrt(sum(v * v for v in vec.values()))

    sims = []
    for idx, vals in data["job_tfidf"]:
        row_norm = math.sqrt(sum(v * v for v in vals))
        dot = sum(vec.get(c, 0.0) * v for c, v in zip(idx, vals))
        sims.append(dot / (qnorm * row_norm) if qnorm > 0 and row_norm > 0 else 0.0)

    num_skills = len(data["skills"])
    cbf = [0.0] * num_skills
    for sim, (idx, vals) in zip(sims, data["job_skill"]):
        if sim:
            for c, v in zip(idx, vals):
                cbf[c] += sim * v
    top_cbf = max(cbf)
    if top_cbf > 0:
        cbf = [c / top_cbf for c in cbf]
    best = max(range(len(sims)), key=lambda j: (sims[j], -j)) if max(sims) > 0 else 0
    hybrid = [n + (1 - ALPHA) * c for n, c in zip(data["ncf_term"][best], cbf)]
    order = sorted(range(num_skills), key=lambda i: (-hybrid[i], i))[:TOP_K]
    recs = [{"skill": data["skills"][i], "confidence": round(hybrid[i], 4)} for i in order]
    return {
        "matched_job_similarity": round(sims[best], 4),
        "skills": [r for r in recs if r["confidence"] >= THRESHOLD],
    }


def main() -> None:
    _check_inputs()
    assets = _load_assets()

    import keras  # imported late: slow, and not needed for the checks above

    model = keras.models.load_model(MODEL_KERAS, compile=False, safe_mode=True)

    job_titles = [str(t) for t in assets["job_titles"]]
    skills = [str(s) for s in assets["skills"]]
    tfidf_matrix = np.asarray(
        assets["tfidf_matrix"].toarray() if hasattr(assets["tfidf_matrix"], "toarray")
        else assets["tfidf_matrix"]
    )
    job_skill = np.asarray(assets["job_skill_matrix"], dtype=np.float64)
    print(f"jobs={len(job_titles)} skills={len(skills)} "
          f"vocab={len(assets['tfidf'].vocabulary_)} tfidf_matrix={tfidf_matrix.shape} "
          f"job_skill={job_skill.shape} job_skill_values={sorted(set(np.unique(job_skill).round(4)))[:8]}")

    ncf = _ncf_table(model, len(job_titles), len(skills))
    # app.py computes ALPHA * ncf_scores in float32 (numpy keeps the array's
    # dtype), which rounds some nearly equal scores to the same value. Store
    # that float32 product so the app's ties match the original exactly.
    ncf_term = (np.float32(ALPHA) * ncf).astype(np.float32)
    data = {
        "format": 1,
        "description": "Hybrid IT skill recommender (TF-IDF content-based + NCF), "
                       "exported by ml/export_model.py.",
        "source_sha256": {p.name: EXPECTED_SHA256[p.name] for p in (ASSETS_PKL, MODEL_KERAS)},
        "alpha": ALPHA,
        "top_k": TOP_K,
        "threshold": THRESHOLD,
        "tfidf": _tfidf_config(assets["tfidf"]),
        "jobs": job_titles,
        "skills": skills,
        "job_tfidf": _sparse_rows(tfidf_matrix),
        "job_skill": _sparse_rows(job_skill),
        # alpha * NCF score per [known job][skill], as float32 (%.9g keeps
        # every float32 digit).
        "ncf_term": [[float(f"{v:.9g}") for v in row] for row in ncf_term],
    }

    # Check the export against the original model before writing anything.
    queries = job_titles + EXTRA_QUERIES
    golden, mismatches = [], 0
    for q in queries:
        expected = _original_recommend(assets, model, q)
        got = _port_recommend(data, q)
        same_skills = [s["skill"] for s in got["skills"]] == [s["skill"] for s in expected["skills"]]
        same_conf = all(abs(a["confidence"] - b["confidence"]) <= 1e-4
                        for a, b in zip(got["skills"], expected["skills"]))
        same_sim = abs(got["matched_job_similarity"] - expected["matched_job_similarity"]) <= 1e-4
        if not (same_skills and same_conf and same_sim):
            mismatches += 1
            print(f"MISMATCH for {q!r}:\n  original {expected}\n  port     {got}")
        golden.append(expected)
    print(f"checked {len(queries)} queries, {mismatches} mismatches")
    if mismatches:
        sys.exit("Export does not reproduce the original model; nothing written.")

    OUT_ASSET.parent.mkdir(parents=True, exist_ok=True)
    OUT_ASSET.write_text(json.dumps(data, separators=(",", ":"), ensure_ascii=False), encoding="utf-8")
    OUT_GOLDEN.parent.mkdir(parents=True, exist_ok=True)
    golden_subset = golden[::8] + golden[len(job_titles):]  # every 8th title + all extras
    OUT_GOLDEN.write_text(json.dumps(golden_subset, indent=1, ensure_ascii=False), encoding="utf-8")
    print(f"wrote {OUT_ASSET.relative_to(ROOT)} ({OUT_ASSET.stat().st_size // 1024} KB)")
    print(f"wrote {OUT_GOLDEN.relative_to(ROOT)} ({len(golden_subset)} cases)")


if __name__ == "__main__":
    main()
