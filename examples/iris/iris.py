# /// script
# requires-python = ">=3.12"
# dependencies = [
#   "numpy==2.5.5",
#   "onnx==1.23.2",
#   "onnxruntime==1.32.0",
#   "scikit-learn==1.10.0",
#   "skl2onnx==1.21.0",
# ]
# ///
"""Train small models on the Iris data set, and write them for Pharo.

    uv run --locked --script examples/iris/iris.py

It writes these files beside itself:

    iris.onnx           the model with its probabilities in a tensor
    predictions.json    the flowers it did not learn from, with their species
                        and what the official Python binding of ONNX Runtime
                        answers for them
    zipmap/*.onnx       the same model for each entry of LABELS, converted
                        without any option: it answers a sequence of maps
    zipmap/predictions.json
                        what Python answers for the same flowers with these
                        models, all the flowers at once and one by one

The models take the four measures of each flower in centimetres: the length
and the width of the sepal, then the length and the width of the petal. They
answer the species and the probability of each species.
"""

import json
import pathlib

import numpy
import onnx
import onnxruntime
from skl2onnx import to_onnx
from skl2onnx.common.data_types import FloatTensorType
from sklearn.datasets import load_iris
from sklearn.linear_model import LogisticRegression
from sklearn.model_selection import train_test_split
from sklearn.pipeline import make_pipeline
from sklearn.preprocessing import StandardScaler

DIRECTORY = pathlib.Path(__file__).parent

# How each model names setosa, versicolor and virginica. A Float cannot hold the
# large integers: 2 ** 53 + 1 is the first one that it rounds.
LABELS = {
    "strings": ["setosa", "versicolor", "virginica"],
    "integers": [0, 1, 2],
    "large_integers": [2**53 + 1, -7, 2**63 - 1],
    "unicode": ["s\u00e9tosa", "\u30d0\u30fc\u30b8\u30ab\u30e9\u30fc", "\U0001f33a virginica"],
}


def train(flowers, species):
    classifier = make_pipeline(StandardScaler(), LogisticRegression())
    classifier.fit(flowers, species)
    return classifier


def convert(classifier, path, doc_string, **settings):
    """Writes the model, and answers a session on it."""
    model = to_onnx(
        classifier,
        name="iris",
        initial_types=[("flowers", FloatTensorType([None, 4]))],
        target_opset={"": 21, "ai.onnx.ml": 3},
        **settings)
    model.doc_string = doc_string
    # The converter writes the operator sets in an order that changes from one run
    # to the next.
    model.opset_import.sort(key=lambda each: each.domain, reverse=True)
    onnx.checker.check_model(model, full_check=True)
    path.write_bytes(model.SerializeToString(deterministic=True))
    return onnxruntime.InferenceSession(path, providers=["CPUExecutionProvider"])


def named_answers(session, flowers):
    """The labels, and the probabilities of each flower as pairs of a key and a
    number: JSON has no integer keys."""
    labels, maps = session.run(["output_label", "output_probability"], {"flowers": flowers})
    return {
        "label": labels.tolist(),
        "probabilities": [[[key, float(value)] for key, value in each.items()] for each in maps],
    }


def write_json(path, value):
    text = json.dumps(value, ensure_ascii=False)
    path.write_text(
        text.replace("], [", "],\n[").replace(', "', ',\n"') + "\n", encoding="utf-8")


def main():
    iris = load_iris()
    flowers = iris.data.astype(numpy.float32)
    species = iris.target_names[iris.target]
    learned, asked, learned_target, asked_target = train_test_split(
        flowers, iris.target, test_size=50, random_state=0, stratify=species)

    session = convert(
        train(learned, iris.target_names[learned_target]),
        DIRECTORY / "iris.onnx",
        "The species of iris flowers, from four measures in cm",
        options={"zipmap": False})
    labels, probabilities = session.run(["label", "probabilities"], {"flowers": asked})
    asked_species = iris.target_names[asked_target]
    right = int((labels == asked_species).sum())
    print(f"{right} of {len(asked)} flowers are classified right")
    write_json(DIRECTORY / "predictions.json", {
        "flowers": [[round(float(each), 1) for each in row] for row in asked],
        "species": asked_species.tolist(),
        "label": labels.tolist(),
        "probabilities": [[float(each) for each in row] for row in probabilities],
    })

    (DIRECTORY / "zipmap").mkdir(exist_ok=True)
    answers = {}
    for name, species_labels in LABELS.items():
        session = convert(
            train(learned, numpy.array(species_labels)[learned_target]),
            DIRECTORY / "zipmap" / f"{name}.onnx",
            f"The species of iris flowers, with ZipMap and these labels: {name}")
        answers[name] = {
            "together": named_answers(session, asked),
            "alone": [named_answers(session, asked[index : index + 1]) for index in range(len(asked))],
        }
    write_json(DIRECTORY / "zipmap" / "predictions.json", answers)


if __name__ == "__main__":
    main()
