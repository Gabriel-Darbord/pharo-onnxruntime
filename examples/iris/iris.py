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
"""Train a small model on the Iris data set, and write it for Pharo.

    uv run --locked --script examples/iris/iris.py

It writes two files beside itself:

    iris.onnx           the model
    predictions.json    the flowers it did not learn from, with their species
                        and what the official Python binding of ONNX Runtime
                        answers for them

The model takes the four measures of each flower in centimetres: the length
and the width of the sepal, then the length and the width of the petal. It
answers the species and the probability of each species.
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


def main():
    iris = load_iris()
    flowers = iris.data.astype(numpy.float32)
    species = iris.target_names[iris.target]
    learned, asked, learned_species, asked_species = train_test_split(
        flowers, species, test_size=50, random_state=0, stratify=species)

    classifier = make_pipeline(StandardScaler(), LogisticRegression())
    classifier.fit(learned, learned_species)

    model = to_onnx(
        classifier,
        name="iris",
        initial_types=[("flowers", FloatTensorType([None, 4]))],
        options={"zipmap": False},
        target_opset={"": 21, "ai.onnx.ml": 3})
    model.doc_string = "The species of iris flowers, from four measures in cm"
    onnx.checker.check_model(model, full_check=True)
    (DIRECTORY / "iris.onnx").write_bytes(model.SerializeToString(deterministic=True))

    session = onnxruntime.InferenceSession(
        DIRECTORY / "iris.onnx", providers=["CPUExecutionProvider"])
    labels, probabilities = session.run(["label", "probabilities"], {"flowers": asked})
    right = int((labels == asked_species).sum())
    print(f"{right} of {len(asked)} flowers are classified right")
    (DIRECTORY / "predictions.json").write_text(json.dumps({
        "flowers": [[round(float(each), 1) for each in row] for row in asked],
        "species": asked_species.tolist(),
        "label": labels.tolist(),
        "probabilities": [[float(each) for each in row] for row in probabilities],
    }).replace("], [", "],\n[").replace(', "', ',\n"') + "\n")


if __name__ == "__main__":
    main()
