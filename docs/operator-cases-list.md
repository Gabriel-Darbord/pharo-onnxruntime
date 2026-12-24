# The operator cases of ONNX 1.23.2

Run with ONNX Runtime 1.32.0 on Darwin arm64.

| Cases | Number |
| --- | --- |
| All, each one compared with Python in both ways | 1884 |
| Only dense tensors | 1855 |
| ... that give what ONNX expects | 1696 |
| ... that give something else than ONNX expects | 47 |
| ... whose model the runtime refuses to open | 109 |
| ... whose run fails in the runtime | 3 |
| ... with an input that the C API cannot make | 0 |
| Sequences and optional values | 29 |
| ... that give what ONNX expects | 22 |
| ... that give something else than ONNX expects | 0 |
| ... whose model the runtime refuses to open | 6 |
| ... whose run fails in the runtime | 0 |
| ... with an input that the C API cannot make | 1 |
| Run with `run:` | 1769 |
| Run with `runAsync:` | 1769 |
| **Pharo and Python differ** | 0 |

## The C API cannot make an input

- `test_loop13_seq`: the input seq_empty is an empty seq(tensor(float)). With an empty sequence that a model makes, the output is the same as in Python.

## Sequences and optional values

- `test_identity_sequence`: x is seq(tensor(float)): the same as Python, and what ONNX expects
- `test_identity_opt`: opt_in is optional(seq(tensor(float))): the same as Python, and what ONNX expects
- `test_if_seq`: res is seq(tensor(float)): the same as Python, and what ONNX expects
- `test_if_opt`: sequence is optional(seq(tensor(float))): the same as Python, and what ONNX expects
- `test_loop13_seq`: seq_empty is seq(tensor(float)): the C API cannot make an input, see above
- `test_loop16_seq_none`: opt_seq is optional(seq(tensor(float))): the same as Python, and what ONNX expects
- `test_optional_get_element_optional_tensor`: optional_input is optional(tensor(float)): refused in both, step open, code 9
- `test_optional_get_element_optional_sequence`: optional_input is optional(seq(tensor(int32))): refused in both, step open, code 9
- `test_optional_get_element_sequence`: optional_input is seq(tensor(int32)): refused in both, step open, code 9
- `test_optional_has_element_tensor_input`: optional_input is optional(tensor(float)): refused in both, step open, code 9
- `test_optional_has_element_optional_input`: optional_input is optional(tensor(float)): refused in both, step open, code 9
- `test_optional_has_element_empty_optional_input`: optional_input is optional(tensor(int32)): refused in both, step open, code 9
- `test_sequence_map_identity_1_sequence`: x is seq(tensor(float)): the same as Python, and what ONNX expects
- `test_sequence_map_identity_1_sequence_expanded`: x is seq(tensor(float)): the same as Python, and what ONNX expects
- `test_sequence_map_identity_2_sequences`: x0 is seq(tensor(float)): the same as Python, and what ONNX expects
- `test_sequence_map_identity_2_sequences_expanded`: x0 is seq(tensor(float)): the same as Python, and what ONNX expects
- `test_sequence_map_identity_1_sequence_1_tensor`: x0 is seq(tensor(float)): the same as Python, and what ONNX expects
- `test_sequence_map_identity_1_sequence_1_tensor_expanded`: x0 is seq(tensor(float)): the same as Python, and what ONNX expects
- `test_sequence_map_add_2_sequences`: x0 is seq(tensor(float)): the same as Python, and what ONNX expects
- `test_sequence_map_add_2_sequences_expanded`: x0 is seq(tensor(float)): the same as Python, and what ONNX expects
- `test_sequence_map_add_1_sequence_1_tensor`: x0 is seq(tensor(float)): the same as Python, and what ONNX expects
- `test_sequence_map_add_1_sequence_1_tensor_expanded`: x0 is seq(tensor(float)): the same as Python, and what ONNX expects
- `test_sequence_map_extract_shapes`: in_seq is seq(tensor(float)): the same as Python, and what ONNX expects
- `test_sequence_map_extract_shapes_expanded`: in_seq is seq(tensor(float)): the same as Python, and what ONNX expects
- `test_sequence_insert_at_back`: sequence is seq(tensor(int64)): the same as Python, and what ONNX expects
- `test_sequence_insert_at_front`: sequence is seq(tensor(int64)): the same as Python, and what ONNX expects
- `test_split_to_sequence_1`: seq is seq(tensor(float)): the same as Python, and what ONNX expects
- `test_split_to_sequence_2`: seq is seq(tensor(float)): the same as Python, and what ONNX expects
- `test_split_to_sequence_nokeepdims`: seq is seq(tensor(float)): the same as Python, and what ONNX expects

## The runtime gives something else than ONNX expects

- `test_attention_4d_with_past_and_present_qk_matmul_bias_3d_mask_causal`: qk_matmul_output: Not equal to tolerance rtol=0.001, atol=1e-07; inf location mismatch:
- `test_attention_4d_with_past_and_present_qk_matmul_bias_4d_mask_causal`: qk_matmul_output: Not equal to tolerance rtol=0.001, atol=1e-07; inf location mismatch:
- `test_attention_4d_causal_fp16`: Y: Not equal to tolerance rtol=0.001, atol=1e-07; Mismatched elements: 1 / 192 (0.521%)
- `test_attention_4d_causal_fp16_expanded`: Y: Not equal to tolerance rtol=0.001, atol=1e-07; Mismatched elements: 4 / 192 (2.08%)
- `test_cast_FLOAT_to_UINT4`: output: Not equal to tolerance rtol=0.001, atol=1e-07; Mismatched elements: 9 / 25 (36%)
- `test_cast_FLOAT16_to_UINT4`: output: Not equal to tolerance rtol=0.001, atol=1e-07; Mismatched elements: 9 / 25 (36%)
- `test_cast_FLOAT_to_INT4`: output: Not equal to tolerance rtol=0.001, atol=1e-07; Mismatched elements: 9 / 25 (36%)
- `test_cast_FLOAT16_to_INT4`: output: Not equal to tolerance rtol=0.001, atol=1e-07; Mismatched elements: 9 / 25 (36%)
- `test_cast_FLOAT_to_UINT2`: output: Not equal to tolerance rtol=0.001, atol=1e-07; Mismatched elements: 3 / 7 (42.9%)
- `test_cast_FLOAT16_to_UINT2`: output: Not equal to tolerance rtol=0.001, atol=1e-07; Mismatched elements: 3 / 7 (42.9%)
- `test_cast_FLOAT_to_INT2`: output: Not equal to tolerance rtol=0.001, atol=1e-07; Mismatched elements: 3 / 7 (42.9%)
- `test_cast_FLOAT16_to_INT2`: output: Not equal to tolerance rtol=0.001, atol=1e-07; Mismatched elements: 3 / 7 (42.9%)
- `test_castlike_FLOAT_to_UINT4`: output: Not equal to tolerance rtol=0.001, atol=1e-07; Mismatched elements: 9 / 25 (36%)
- `test_castlike_FLOAT_to_UINT4_expanded`: output: Not equal to tolerance rtol=0.001, atol=1e-07; Mismatched elements: 9 / 25 (36%)
- `test_castlike_FLOAT16_to_UINT4`: output: Not equal to tolerance rtol=0.001, atol=1e-07; Mismatched elements: 9 / 25 (36%)
- `test_castlike_FLOAT16_to_UINT4_expanded`: output: Not equal to tolerance rtol=0.001, atol=1e-07; Mismatched elements: 9 / 25 (36%)
- `test_castlike_FLOAT_to_INT4`: output: Not equal to tolerance rtol=0.001, atol=1e-07; Mismatched elements: 9 / 25 (36%)
- `test_castlike_FLOAT_to_INT4_expanded`: output: Not equal to tolerance rtol=0.001, atol=1e-07; Mismatched elements: 9 / 25 (36%)
- `test_castlike_FLOAT16_to_INT4`: output: Not equal to tolerance rtol=0.001, atol=1e-07; Mismatched elements: 9 / 25 (36%)
- `test_castlike_FLOAT16_to_INT4_expanded`: output: Not equal to tolerance rtol=0.001, atol=1e-07; Mismatched elements: 9 / 25 (36%)
- `test_castlike_FLOAT_to_UINT2`: output: Not equal to tolerance rtol=0.001, atol=1e-07; Mismatched elements: 3 / 7 (42.9%)
- `test_castlike_FLOAT_to_UINT2_expanded`: output: Not equal to tolerance rtol=0.001, atol=1e-07; Mismatched elements: 3 / 7 (42.9%)
- `test_castlike_FLOAT16_to_UINT2`: output: Not equal to tolerance rtol=0.001, atol=1e-07; Mismatched elements: 3 / 7 (42.9%)
- `test_castlike_FLOAT16_to_UINT2_expanded`: output: Not equal to tolerance rtol=0.001, atol=1e-07; Mismatched elements: 3 / 7 (42.9%)
- `test_castlike_FLOAT_to_INT2`: output: Not equal to tolerance rtol=0.001, atol=1e-07; Mismatched elements: 3 / 7 (42.9%)
- `test_castlike_FLOAT_to_INT2_expanded`: output: Not equal to tolerance rtol=0.001, atol=1e-07; Mismatched elements: 3 / 7 (42.9%)
- `test_castlike_FLOAT16_to_INT2`: output: Not equal to tolerance rtol=0.001, atol=1e-07; Mismatched elements: 3 / 7 (42.9%)
- `test_castlike_FLOAT16_to_INT2_expanded`: output: Not equal to tolerance rtol=0.001, atol=1e-07; Mismatched elements: 3 / 7 (42.9%)
- `test_dft_opset19`: y: Not equal to tolerance rtol=0.001, atol=1e-07; Mismatched elements: 20 / 200 (10%)
- `test_dft_axis_opset19`: y: Not equal to tolerance rtol=0.001, atol=1e-07; Mismatched elements: 20 / 200 (10%)
- `test_dft_inverse_opset19`: y: Not equal to tolerance rtol=0.001, atol=1e-07; Mismatched elements: 20 / 200 (10%)
- `test_dft_rfft_opset19`: y: Not equal to tolerance rtol=0.001, atol=1e-07; Mismatched elements: 20 / 120 (16.7%)
- `test_dft_irfft_opset19`: y: Not equal to tolerance rtol=0.001, atol=1e-07; Mismatched elements: 1 / 100 (1%)
- `test_dft`: y: Not equal to tolerance rtol=0.001, atol=1e-07; Mismatched elements: 20 / 200 (10%)
- `test_dft_axis`: y: Not equal to tolerance rtol=0.001, atol=1e-07; Mismatched elements: 20 / 200 (10%)
- `test_dft_inverse`: y: Not equal to tolerance rtol=0.001, atol=1e-07; Mismatched elements: 20 / 200 (10%)
- `test_dft_rfft`: y: Not equal to tolerance rtol=0.001, atol=1e-07; Mismatched elements: 20 / 120 (16.7%)
- `test_dft_irfft`: y: Not equal to tolerance rtol=0.001, atol=1e-07; Mismatched elements: 1 / 100 (1%)
- `test_training_dropout_default`: y: Not equal to tolerance rtol=0.001, atol=1e-07; Mismatched elements: 29 / 60 (48.3%)
- `test_training_dropout_default_mask`: y: Not equal to tolerance rtol=0.001, atol=1e-07; Mismatched elements: 29 / 60 (48.3%); z: Arrays are not equal; Mismatched elements: 29 / 60 (48.3%)
- `test_training_dropout`: y: Not equal to tolerance rtol=0.001, atol=1e-07; Mismatched elements: 24 / 60 (40%)
- `test_training_dropout_mask`: y: Not equal to tolerance rtol=0.001, atol=1e-07; Mismatched elements: 24 / 60 (40%); z: Arrays are not equal; Mismatched elements: 24 / 60 (40%)
- `test_maxunpool_export_with_output_shape`: y: Not equal to tolerance rtol=0.001, atol=1e-07; Mismatched elements: 8 / 25 (32%)
- `test_resize_downsample_scales_linear_align_corners`: Y: Not equal to tolerance rtol=0.001, atol=1e-07; Mismatched elements: 1 / 2 (50%)
- `test_resize_downsample_scales_cubic_align_corners`: Y: Not equal to tolerance rtol=0.001, atol=1e-07; Mismatched elements: 8 / 9 (88.9%)
- `test_stft`: output: Not equal to tolerance rtol=0.001, atol=1e-07; Mismatched elements: 15 / 270 (5.56%)
- `test_stft_with_window`: output: Not equal to tolerance rtol=0.001, atol=1e-07; Mismatched elements: 15 / 270 (5.56%)

## The runtime refuses to open the model

- `test_adagrad`: Fatal error: ai.onnx.preview.training:Adagrad(-1) is not a registered function/op
- `test_adagrad_multiple`: Fatal error: ai.onnx.preview.training:Adagrad(-1) is not a registered function/op
- `test_adam`: Fatal error: ai.onnx.preview.training:Adam(-1) is not a registered function/op
- `test_adam_multiple`: Fatal error: ai.onnx.preview.training:Adam(-1) is not a registered function/op
- `test_attention_4d_causal_bf16`: Could not find an implementation for Expand(13) node with name ''
- `test_attention_4d_causal_bf16_expanded`: Could not find an implementation for Mul(14) node with name ''
- `test_attention_4d_padded_kv_bf16`: Could not find an implementation for Add(14) node with name ''
- `test_attention_4d_padded_kv_bf16_expanded`: Could not find an implementation for Add(14) node with name ''
- `test_attention_4d_causal_padded_kv_bf16`: Could not find an implementation for Add(14) node with name ''
- `test_attention_4d_causal_padded_kv_bf16_expanded`: Could not find an implementation for Add(14) node with name ''
- `test_attention_4d_attn_mask_causal_bf16`: Could not find an implementation for Add(14) node with name ''
- `test_attention_4d_attn_mask_causal_bf16_expanded`: Could not find an implementation for Add(14) node with name ''
- `test_attention_3d_causal_bf16`: Could not find an implementation for Expand(13) node with name ''
- `test_attention_3d_causal_bf16_expanded`: Could not find an implementation for Mul(14) node with name ''
- `test_bernoulli`: Could not find an implementation for RandomUniformLike(22) node with name ''
- `test_bernoulli_expanded`: Could not find an implementation for RandomUniformLike(22) node with name ''
- `test_bernoulli_double`: Could not find an implementation for RandomUniformLike(22) node with name ''
- `test_bernoulli_double_expanded`: Could not find an implementation for RandomUniformLike(22) node with name ''
- `test_bernoulli_seed`: Could not find an implementation for RandomUniformLike(22) node with name ''
- `test_bernoulli_seed_expanded`: Could not find an implementation for RandomUniformLike(22) node with name ''
- `test_bitcast_bool_to_uint8`: Could not find an implementation for BitCast(26) node with name ''
- `test_cast_FLOAT4E2M1_to_FLOAT`: Could not find an implementation for Cast(28) node with name ''
- `test_cast_FLOAT4E2M1_to_FLOAT16`: Could not find an implementation for Cast(28) node with name ''
- `test_cast_FLOAT_to_FLOAT4E2M1`: Could not find an implementation for Cast(28) node with name ''
- `test_cast_FLOAT16_to_FLOAT4E2M1`: Failed to find kernel for Cast(28) (node:'' ep:'CPUExecutionProvider'). Op with name () domain () and type (Cast) kernel is not supported in CPUExecutionProvider. Encountered following errors: ( Ve...
- `test_castlike_FLOAT4E2M1_to_FLOAT`: Could not find an implementation for Cast(25) node with name ''
- `test_castlike_FLOAT4E2M1_to_FLOAT_expanded`: Could not find an implementation for Cast(25) node with name ''
- `test_castlike_FLOAT4E2M1_to_FLOAT16`: Could not find an implementation for Cast(25) node with name ''
- `test_castlike_FLOAT4E2M1_to_FLOAT16_expanded`: Could not find an implementation for Cast(25) node with name ''
- `test_castlike_FLOAT_to_FLOAT4E2M1`: Could not find an implementation for Cast(25) node with name ''
- `test_castlike_FLOAT_to_FLOAT4E2M1_expanded`: Could not find an implementation for Cast(25) node with name ''
- `test_castlike_FLOAT16_to_FLOAT4E2M1`: Failed to find kernel for Cast(25) (node:'' ep:'CPUExecutionProvider'). Op with name () domain () and type (Cast) kernel is not supported in CPUExecutionProvider. Encountered following errors: ( Ve...
- `test_castlike_FLOAT16_to_FLOAT4E2M1_expanded`: Failed to find kernel for Cast(25) (node:'' ep:'CPUExecutionProvider'). Op with name () domain () and type (Cast) kernel is not supported in CPUExecutionProvider. Encountered following errors: ( Ve...
- `test_celu_bfloat16_expanded`: Could not find an implementation for Div(14) node with name ''
- `test_dequantizelinear`: Could not find an implementation for DequantizeLinear(28) node with name ''
- `test_dequantizelinear_axis`: Could not find an implementation for DequantizeLinear(28) node with name ''
- `test_dequantizelinear_e4m3fn`: Could not find an implementation for DequantizeLinear(28) node with name ''
- `test_dequantizelinear_e4m3fn_float16`: Failed to find kernel for DequantizeLinear(28) (node:'' ep:'CPUExecutionProvider'). Op with name () domain () and type (DequantizeLinear) kernel is not supported in CPUExecutionProvider. Encountere...
- `test_dequantizelinear_e4m3fn_zero_point`: Could not find an implementation for DequantizeLinear(28) node with name ''
- `test_dequantizelinear_e5m2`: Could not find an implementation for DequantizeLinear(28) node with name ''
- `test_dequantizelinear_uint16`: Could not find an implementation for DequantizeLinear(28) node with name ''
- `test_dequantizelinear_int16`: Could not find an implementation for DequantizeLinear(28) node with name ''
- `test_dequantizelinear_uint4`: Could not find an implementation for DequantizeLinear(28) node with name ''
- `test_dequantizelinear_int4`: Could not find an implementation for DequantizeLinear(28) node with name ''
- `test_dequantizelinear_uint2`: Could not find an implementation for DequantizeLinear(28) node with name ''
- `test_dequantizelinear_int2`: Could not find an implementation for DequantizeLinear(28) node with name ''
- `test_dequantizelinear_float4e2m1`: Could not find an implementation for DequantizeLinear(28) node with name ''
- `test_dequantizelinear_blocked`: Could not find an implementation for DequantizeLinear(28) node with name ''
- `test_flexattention`: Fatal error: ai.onnx.preview:FlexAttention(-1) is not a registered function/op
- `test_flexattention_scaled`: Fatal error: ai.onnx.preview:FlexAttention(-1) is not a registered function/op
- `test_flexattention_gqa`: Fatal error: ai.onnx.preview:FlexAttention(-1) is not a registered function/op
- `test_flexattention_diff_head_sizes`: Fatal error: ai.onnx.preview:FlexAttention(-1) is not a registered function/op
- `test_flexattention_score_mod`: Fatal error: ai.onnx.preview:FlexAttention(-1) is not a registered function/op
- `test_flexattention_prob_mod`: Fatal error: ai.onnx.preview:FlexAttention(-1) is not a registered function/op
- `test_flexattention_fp16`: Fatal error: ai.onnx.preview:FlexAttention(-1) is not a registered function/op
- `test_flexattention_double`: Fatal error: ai.onnx.preview:FlexAttention(-1) is not a registered function/op
- `test_flexattention_causal_mask`: Fatal error: ai.onnx.preview:FlexAttention(-1) is not a registered function/op
- `test_flexattention_soft_cap`: Fatal error: ai.onnx.preview:FlexAttention(-1) is not a registered function/op
- `test_flexattention_relative_positional`: Fatal error: ai.onnx.preview:FlexAttention(-1) is not a registered function/op
- `test_gru_batchwise`: Exception during initialization: onnxruntime/core/providers/cpu/rnn/deep_cpu_gru.h:57 onnxruntime::DeepCpuGruOp::DeepCpuGruOp(const OpKernelInfo &) layout_ == 0 was false. Batchwise recurrent opera...
- `test_image_decoder_decode_jpeg_rgb`: Could not find an implementation for ImageDecoder(20) node with name ''
- `test_image_decoder_decode_jpeg_grayscale`: Could not find an implementation for ImageDecoder(20) node with name ''
- `test_image_decoder_decode_jpeg_bgr`: Could not find an implementation for ImageDecoder(20) node with name ''
- `test_image_decoder_decode_jpeg2k_rgb`: Could not find an implementation for ImageDecoder(20) node with name ''
- `test_image_decoder_decode_bmp_rgb`: Could not find an implementation for ImageDecoder(20) node with name ''
- `test_image_decoder_decode_png_rgb`: Could not find an implementation for ImageDecoder(20) node with name ''
- `test_image_decoder_decode_tiff_rgb`: Could not find an implementation for ImageDecoder(20) node with name ''
- `test_image_decoder_decode_webp_rgb`: Could not find an implementation for ImageDecoder(20) node with name ''
- `test_image_decoder_decode_pnm_rgb`: Could not find an implementation for ImageDecoder(20) node with name ''
- `test_lstm_batchwise`: Exception during initialization: onnxruntime/core/providers/cpu/rnn/lstm_base.h:54 onnxruntime::LSTMBase::LSTMBase(const OpKernelInfo &) layout_ == 0 was false. Batchwise recurrent operations (layo...
- `test_max_int16`: Could not find an implementation for Max(13) node with name ''
- `test_max_uint16`: Could not find an implementation for Max(13) node with name ''
- `test_min_int16`: Could not find an implementation for Min(13) node with name ''
- `test_min_uint16`: Could not find an implementation for Min(13) node with name ''
- `test_momentum`: Fatal error: ai.onnx.preview.training:Momentum(-1) is not a registered function/op
- `test_nesterov_momentum`: Fatal error: ai.onnx.preview.training:Momentum(-1) is not a registered function/op
- `test_momentum_multiple`: Fatal error: ai.onnx.preview.training:Momentum(-1) is not a registered function/op
- `test_onehot_with_bfloat16_values`: Could not find an implementation for OneHot(28) node with name ''
- `test_optional_get_element_optional_tensor`: Could not find an implementation for OptionalGetElement(28) node with name ''
- `test_optional_get_element_tensor`: Could not find an implementation for OptionalGetElement(28) node with name ''
- `test_optional_get_element_optional_sequence`: Could not find an implementation for OptionalGetElement(28) node with name ''
- `test_optional_get_element_sequence`: Could not find an implementation for OptionalGetElement(28) node with name ''
- `test_optional_has_element_tensor_input`: Could not find an implementation for OptionalHasElement(28) node with name ''
- `test_optional_has_element_optional_input`: Could not find an implementation for OptionalHasElement(28) node with name ''
- `test_optional_has_element_empty_no_input_name_tensor_input`: Could not find an implementation for OptionalHasElement(28) node with name ''
- `test_optional_has_element_empty_no_input_tensor_input`: Could not find an implementation for OptionalHasElement(28) node with name ''
- `test_optional_has_element_empty_optional_input`: Could not find an implementation for OptionalHasElement(28) node with name ''
- `test_optional_has_element_empty_no_input_name_optional_input`: Could not find an implementation for OptionalHasElement(28) node with name ''
- `test_optional_has_element_empty_no_input_optional_input`: Could not find an implementation for OptionalHasElement(28) node with name ''
- `test_pow_types_float32_uint64`: Could not find an implementation for Pow(15) node with name ''
- `test_pow_types_float32_uint32`: Could not find an implementation for Pow(15) node with name ''
- `test_quantizelinear`: Could not find an implementation for QuantizeLinear(28) node with name ''
- `test_quantizelinear_axis`: Could not find an implementation for QuantizeLinear(28) node with name ''
- `test_quantizelinear_e4m3fn`: Could not find an implementation for QuantizeLinear(28) node with name ''
- `test_quantizelinear_e5m2`: Could not find an implementation for QuantizeLinear(28) node with name ''
- `test_quantizelinear_uint16`: Could not find an implementation for QuantizeLinear(28) node with name ''
- `test_quantizelinear_int16`: Could not find an implementation for QuantizeLinear(28) node with name ''
- `test_quantizelinear_uint4`: Could not find an implementation for QuantizeLinear(28) node with name ''
- `test_quantizelinear_int4`: Could not find an implementation for QuantizeLinear(28) node with name ''
- `test_quantizelinear_uint2`: Could not find an implementation for QuantizeLinear(28) node with name ''
- `test_quantizelinear_int2`: Could not find an implementation for QuantizeLinear(28) node with name ''
- `test_quantizelinear_float4e2m1`: Could not find an implementation for QuantizeLinear(28) node with name ''
- `test_quantizelinear_blocked_asymmetric`: Could not find an implementation for QuantizeLinear(28) node with name ''
- `test_quantizelinear_blocked_symmetric`: Could not find an implementation for QuantizeLinear(28) node with name ''
- `test_simple_rnn_batchwise`: Exception during initialization: onnxruntime/core/providers/cpu/rnn/rnn.h:49 onnxruntime::RNN<float>::RNN(const OpKernelInfo &) [T = float] layout_ == 0 was false. Batchwise recurrent operations (l...
- `test_roialign_aligned_false`: Could not find an implementation for RoiAlign(22) node with name ''
- `test_roialign_aligned_true`: Could not find an implementation for RoiAlign(22) node with name ''
- `test_roialign_mode_max`: Could not find an implementation for RoiAlign(22) node with name ''
- `test_swiglu`: Could not find an implementation for Swish(24) node with name ''
- `test_swiglu_expanded`: Could not find an implementation for Swish(24) node with name ''
- `test_swiglu_alpha`: Could not find an implementation for Swish(24) node with name ''
- `test_swiglu_alpha_expanded`: Could not find an implementation for Swish(24) node with name ''
- `test_swiglu_float16`: Failed to find kernel for Swish(24) (node:'' ep:'CPUExecutionProvider'). Kernel not found
- `test_swiglu_float16_expanded`: Failed to find kernel for Swish(24) (node:'' ep:'CPUExecutionProvider'). Kernel not found
- `test_top_k_uint64`: Could not find an implementation for TopK(24) node with name ''

## The runtime opens the model, and its run fails

- `test_attention_4d_diff_heads_mask4d_padded_kv`: Non-zero status code returned while running Attention node. Name:'' Status Message: onnxruntime/core/providers/cpu/llm/attention_helper.h:165 Status onnxruntime::attention_helper::ComputeOutputShap...
- `test_convinteger_with_padding`: Non-zero status code returned while running ConvInteger node. Name:'' Status Message: onnxruntime/core/providers/cpu/quantization/conv_integer.cc:52 virtual Status onnxruntime::ConvInteger::Compute...
- `test_reduce_max_empty_set_bool`: Non-zero status code returned while running ReduceMax node. Name:'' Status Message: ReduceMax is not defined for empty set with bool type
