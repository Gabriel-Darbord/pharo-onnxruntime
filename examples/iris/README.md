# Iris

A small model that tells the species of an iris flower from four measures. The
class `ORTIris` holds the same model, so that the examples need no file.

| File | What it is |
| --- | --- |
| `iris.py` | trains the model with scikit-learn and writes the two other files |
| `iris.py.lock` | the versions of all the Python packages it uses |
| `iris.onnx` | the model |
| `predictions.json` | 50 flowers that the model did not learn from, and what Python answers for them |

To make the files again:

```sh
uv run --locked --script examples/iris/iris.py
```

When `iris.onnx` changes, put its bytes in Base64 in the method `model` of
`ORTIris`: a test compares the two.

## Licence

The script and the model have the licence of this repository, [MIT](../../LICENSE).

The measures in `predictions.json` come from the Iris data set:

> Fisher, R. (1936). Iris [Dataset]. UCI Machine Learning Repository.
> https://doi.org/10.24432/C56C76

It is published under the
[Creative Commons Attribution 4.0](https://creativecommons.org/licenses/by/4.0/)
licence. The script takes the copy that scikit-learn 1.10.0 holds. The model
learned from 100 of its 150 flowers, and `predictions.json` holds the 50 others.
