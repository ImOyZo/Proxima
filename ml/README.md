# Skill recommender model

The job-title → required-skills feature on the Career Simulation page runs on
the phone. It's the hybrid recommender (TF-IDF content-based filtering plus a
Keras neural collaborative filtering model) built by the Wirakarsa AI team,
which used to be served as an API from a Hugging Face Space.

| Path | What it is |
| --- | --- |
| `ml/model/` | The original model files, identical to the ones published on the Space (checked by SHA-256). |
| `ml/export_model.py` | Converts them into data the app can use. |
| `assets/ml/skill_recommender.json` | The exported data, bundled into the app. |
| `lib/core/ml/skill_recommender.dart` | Dart port of the recommender. |
| `test/fixtures/skill_recommender_golden.json` | Answers from the original model; `test/skill_recommender_test.dart` requires the Dart port to match them. |

## Re-running the export

Only needed if the model files change. TensorFlow doesn't support the newest
Python yet, so the export uses its own Python 3.12 environment:

```sh
uv venv ml/.venv --python 3.12
uv pip install --python ml/.venv "tensorflow>=2.20,<3" "scikit-learn==1.7.2" numpy joblib
ml/.venv/Scripts/python -I ml/export_model.py      # Windows
flutter test test/skill_recommender_test.dart
```

The script refuses to run if a model file's hash differs from the published
version. It loads `hybrid_assets.pkl` with an allow-list of classes, because
unpickling an untrusted file can run arbitrary code. It writes nothing unless
its Python copy of the Dart logic reproduces the original model exactly.
