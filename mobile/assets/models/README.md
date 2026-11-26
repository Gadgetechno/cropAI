# Bundled model

Copy the output of `python -m cropcare_ml.export` and `python -m cropcare_ml.parity` here:

```
assets/models/model.tflite
assets/models/model_meta.json      (overwrites the placeholder)
assets/models/parity/expected.json (+ the image files next to it)
```

The committed `model_meta.json` is a placeholder (`is_placeholder: true`). While it is in place the app
shows "No validated model installed" and does not return any diagnosis.
