# Iris

Small models that tell the species of an iris flower from four measures. The class
`ORTIris` holds two of them, so that the examples need no file.

| File | What it is |
| --- | --- |
| `iris.py` | trains the models with scikit-learn and writes the other files |
| `iris.py.lock` | the versions of all the Python packages it uses |
| `iris.onnx` | the model that answers the probabilities in a tensor |
| `predictions.json` | 50 flowers that the model did not learn from, and what Python answers for them |
| `zipmap/strings.onnx` | the same model, converted without any option: it answers a map for each flower, from the name of a species to its probability |
| `zipmap/integers.onnx` | the same, with the labels 0, 1 and 2 |
| `zipmap/large_integers.onnx` | the same, with integers that a 64-bit float cannot hold |
| `zipmap/unicode.onnx` | the same, with names outside ASCII |
| `zipmap/predictions.json` | what Python answers with these four models for the same 50 flowers, all at once and one by one |

To make the files again:

```sh
uv run --locked --script examples/iris/iris.py
```

When `iris.onnx` changes, put its bytes in Base64 in the method `model` of
`ORTIris`. Do the same with `zipmap/strings.onnx` and `modelWithZipMap`. A test
compares them.

## Licence

The script and the models have the licence of this repository, [MIT](../../LICENSE).

The measures in `predictions.json` come from the Iris data set:

> Fisher, R. (1936). Iris [Dataset]. UCI Machine Learning Repository.
> https://doi.org/10.24432/C56C76

It is published under the
[Creative Commons Attribution 4.0](https://creativecommons.org/licenses/by/4.0/)
licence. The script takes the copy that scikit-learn 1.10.0 holds. The models
learned from 100 of its 150 flowers, and `predictions.json` holds the 50 others.
