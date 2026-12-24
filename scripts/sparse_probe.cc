// CPU probe for the C API via its inline C++ wrappers. See docs/sparse.md.
#include <onnxruntime_cxx_api.h>
#include <cassert>
#include <iostream>

template <class F>
void probe(const char* label, F f) {
    std::cout << " " << label << "=" << std::flush;
    try {
        f();
        std::cout << "ok";
    } catch (const Ort::Exception& e) {
        std::cout << e.GetOrtErrorCode() << " " << e.what();
    }
}

void inspect(const Ort::Value& v, size_t count, bool strings) {
    assert(v.IsSparseTensor());
    assert(v.GetSparseTensorValuesTypeAndShapeInfo().GetElementCount() == count);
    auto format = v.GetSparseFormat();
    if (count) {
        if (strings) assert(v.GetStringTensorElement(0) == "word");
        else assert(v.GetSparseTensorValues<float>()[0] == 3);
    }
    size_t n;
    if (format == ORT_SPARSE_BLOCK_SPARSE) {
        auto i = v.GetSparseTensorIndicesData<int32_t>(ORT_SPARSE_BLOCK_SPARSE_INDICES, n);
        assert(n == 2 * count && (!n || i[0] == 0));
    } else if (format == ORT_SPARSE_CSRC) {
        v.GetSparseTensorIndicesData<int64_t>(ORT_SPARSE_CSR_INNER_INDICES, n);
        assert(n == count);
        v.GetSparseTensorIndicesData<int64_t>(ORT_SPARSE_CSR_OUTER_INDICES, n);
        assert(n == (count ? 3 : 0));
    } else {
        v.GetSparseTensorIndicesData<int64_t>(ORT_SPARSE_COO_INDICES, n);
        assert(n == count || n == 2 * count);
    }
}

int main() {
    Ort::Env env(ORT_LOGGING_LEVEL_FATAL, "probe");
    env.DisableTelemetryEvents();
    Ort::SessionOptions options;
    options.SetIntraOpNumThreads(1).SetInterOpNumThreads(1);
    Ort::Session product(env, "product.onnx", options);
    Ort::Session constant(env, "constant.onnx", options);
    Ort::AllocatorWithDefaultOptions allocator;
    auto cpu = Ort::MemoryInfo::CreateCpu(OrtArenaAllocator, OrtMemTypeDefault);
    for (bool strings : {false, true}) {
        Ort::Session echo(env, strings ? "echo8.onnx" : "echo1.onnx", options);
        auto type = strings ? ONNX_TENSOR_ELEMENT_DATA_TYPE_STRING : ONNX_TENSOR_ELEMENT_DATA_TYPE_FLOAT;
        for (int kind = 0; kind < 4; ++kind) {
            for (int trial = 0; trial < 4; ++trial) {
                int64_t n = trial == 0;
                int64_t shape[] = {trial == 2 ? 0 : 2, trial == 3 ? 0 : 2};
                std::cout << "\n" << (strings ? "string " : "float ") << kind << " trial " << trial;
                auto a = Ort::Value::CreateSparseTensor(allocator, {shape, 2}, type);
                int64_t index[] = {0, 0}, outer[] = {0, 1, 1}, block[] = {1, 1, 1}, grid[] = {2, 1};
                int32_t coord[] = {0, 0};
                float numbers[] = {3, 3};
                const char* words[] = {"word"};
                Ort::Value::OrtSparseValuesParam p{&n, 1, {nullptr}};
                if (n && strings) p.data.str = words;
                if (n && !strings) p.data.p_data = numbers;
                bool filled = false;
                probe("fill/read", [&] {
                    if (kind < 2) a.FillSparseTensorCoo(cpu, p, n ? index : nullptr, n * (kind + 1));
                    if (kind == 2) a.FillSparseTensorCsr(cpu, p, n ? index : nullptr, n, n ? outer : nullptr, n ? 3 : 0);
                    if (kind == 3) {
                        if (n) {
                            p.values_shape = block;
                            p.values_shape_len = 3;
                        }
                        a.FillSparseTensorBlockSparse(cpu, p, {n ? grid : &n, n ? 2u : 1u}, n ? coord : nullptr);
                    }
                    inspect(a, n, strings);
                    filled = true;
                });
                if (!filled) continue;
                const char* name = "A";
                probe("echo", [&] {
                    auto result = echo.Run({}, &name, &a, 1, &name, 1);
                    inspect(result.front(), n, strings);
                });
                probe("bound echo", [&] {
                    Ort::IoBinding binding(echo);
                    binding.BindInput(name, a);
                    binding.BindOutput(name, cpu);
                    echo.Run({}, binding);
                    inspect(binding.GetOutputValues().front(), n, strings);
                });
                if (strings) continue;
                int64_t right[] = {shape[1], 1}, out[] = {shape[0], 1};
                auto b = Ort::Value::CreateTensor<float>(cpu, numbers, shape[1], right, 2);
                for (bool fixed : {false, true}) {
                    probe(fixed ? "fixed" : "allocated", [&] {
                        auto y = Ort::Value::CreateTensor<float>(allocator, out, 2);
                        Ort::IoBinding binding(product);
                        binding.BindInput("A", a);
                        binding.BindInput("B", b);
                        if (fixed) binding.BindOutput("Y", y);
                        else binding.BindOutput("Y", cpu);
                        product.Run({}, binding);
                        auto result = binding.GetOutputValues();
                        auto ptr = result.front().GetTensorData<float>();
                        if (fixed && shape[0]) assert(ptr == y.GetTensorData<float>());
                        if (shape[0]) assert(ptr[0] == n * 9);
                    });
                }
            }
        }
    }
    for (bool fixed : {false, true}) {
        probe(fixed ? "constant fixed" : "constant allocated", [&] {
            Ort::IoBinding binding(constant);
            int64_t shape[] = {3, 3};
            auto output = Ort::Value::CreateSparseTensor<float>(allocator, {shape, 2});
            if (fixed) binding.BindOutput("values", output);
            else binding.BindOutput("values", cpu);
            constant.Run({}, binding);
            auto result = binding.GetOutputValues();
            std::cout << "format " << result.front().GetSparseFormat()
                      << " target " << output.GetSparseFormat() << " ";
        });
    }
    std::cout << std::endl;
}
