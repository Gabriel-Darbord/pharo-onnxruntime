"
I hold what the C header of ONNX Runtime declares: the entries of its function table in their order, and the values of its enumerations.

My methods in the protocol 'generated' are written by ORTHeaderReader, in the package ONNXRuntime-Development, from the header of the pinned release. Never edit them by hand.

- #entries has one line per function pointer of the struct OrtApi: its name, what it returns, and its arguments. ORTApiEntry explains the words.
- #enumerations has, for each enumeration, the names of the header with their values.

Example:

	ORTApiDeclarations valueOf: 'ORT_ENABLE_ALL' in: 'GraphOptimizationLevel'. ""99""
"
Class {
	#name : 'ORTApiDeclarations',
	#superclass : 'Object',
	#category : 'ONNXRuntime-Native',
	#package : 'ONNXRuntime',
	#tag : 'Native'
}

{ #category : 'generated' }
ORTApiDeclarations class >> apiVersion [
	"Written by ORTHeaderReader: do not edit."

	^ 32
]

{ #category : 'generated' }
ORTApiDeclarations class >> baseEntries [
	"Written by ORTHeaderReader: do not edit."

	^ 'GetApi * uint32
GetVersionString *'
]

{ #category : 'generated' }
ORTApiDeclarations class >> entries [
	"Written by ORTHeaderReader: do not edit."

	^ 'CreateStatus status int32 *
GetErrorCode int32 *
GetErrorMessage * *
CreateEnv status int32 * *8
CreateEnvWithCustomLogger status * * int32 * *8
EnableTelemetryEvents status *
DisableTelemetryEvents status *
CreateSession status * * * *8
CreateSessionFromArray status * * uint64 * *8
Run status * * *8 *8 uint64 *8 uint64 *8
CreateSessionOptions status *8
SetOptimizedModelFilePath status * *
CloneSessionOptions status * *8
SetSessionExecutionMode status * int32
EnableProfiling status * *
DisableProfiling status *
EnableMemPattern status *
DisableMemPattern status *
EnableCpuMemArena status *
DisableCpuMemArena status *
SetSessionLogId status * *
SetSessionLogVerbosityLevel status * int32
SetSessionLogSeverityLevel status * int32
SetSessionGraphOptimizationLevel status * int32
SetIntraOpNumThreads status * int32
SetInterOpNumThreads status * int32
CreateCustomOpDomain status * *8
CustomOpDomain_Add status * *
AddCustomOpDomain status * *
RegisterCustomOpsLibrary status * * *8
SessionGetInputCount status * *8
SessionGetOutputCount status * *8
SessionGetOverridableInitializerCount status * *8
SessionGetInputTypeInfo status * uint64 *8
SessionGetOutputTypeInfo status * uint64 *8
SessionGetOverridableInitializerTypeInfo status * uint64 *8
SessionGetInputName status * uint64 * *8
SessionGetOutputName status * uint64 * *8
SessionGetOverridableInitializerName status * uint64 * *8
CreateRunOptions status *8
RunOptionsSetRunLogVerbosityLevel status * int32
RunOptionsSetRunLogSeverityLevel status * int32
RunOptionsSetRunTag status * *
RunOptionsGetRunLogVerbosityLevel status * *4
RunOptionsGetRunLogSeverityLevel status * *4
RunOptionsGetRunTag status * *8
RunOptionsSetTerminate status *
RunOptionsUnsetTerminate status *
CreateTensorAsOrtValue status * *8 uint64 int32 *8
CreateTensorWithDataAsOrtValue status * * uint64 *8 uint64 int32 *8
IsTensor status * *4
GetTensorMutableData status * *8
FillStringTensor status * *8 uint64
GetStringTensorDataLength status * *8
GetStringTensorContent status * * uint64 *8 uint64
CastTypeInfoToTensorInfo status * *8
GetOnnxTypeFromTypeInfo status * *4
CreateTensorTypeAndShapeInfo status *8
SetTensorElementType status * int32
SetDimensions status * *8 uint64
GetTensorElementType status * *4
GetDimensionsCount status * *8
GetDimensions status * *8 uint64
GetSymbolicDimensions status * *8 uint64
GetTensorShapeElementCount status * *8
GetTensorTypeAndShape status * *8
GetTypeInfo status * *8
GetValueType status * *4
CreateMemoryInfo status * int32 int32 int32 *8
CreateCpuMemoryInfo status int32 int32 *8
CompareMemoryInfo status * * *4
MemoryInfoGetName status * *8
MemoryInfoGetId status * *4
MemoryInfoGetMemType status * *4
MemoryInfoGetType status * *4
AllocatorAlloc status * uint64 *8
AllocatorFree status * *
AllocatorGetInfo status * *8
GetAllocatorWithDefaultOptions status *8
AddFreeDimensionOverride status * * int64
GetValue status * int32 * *8
GetValueCount status * *8
CreateValue status *8 uint64 int32 *8
CreateOpaqueValue status * * * uint64 *8
GetOpaqueValue status * * * * uint64
KernelInfoGetAttribute_float status * * *4
KernelInfoGetAttribute_int64 status * * *8
KernelInfoGetAttribute_string status * * * *8
KernelContext_GetInputCount status * *8
KernelContext_GetOutputCount status * *8
KernelContext_GetInput status * uint64 *8
KernelContext_GetOutput status * uint64 *8 uint64 *8
ReleaseEnv void *
ReleaseStatus void *
ReleaseMemoryInfo void *
ReleaseSession void *
ReleaseValue void *
ReleaseRunOptions void *
ReleaseTypeInfo void *
ReleaseTensorTypeAndShapeInfo void *
ReleaseSessionOptions void *
ReleaseCustomOpDomain void *
GetDenotationFromTypeInfo status * *8 *8
CastTypeInfoToMapTypeInfo status * *8
CastTypeInfoToSequenceTypeInfo status * *8
GetMapKeyType status * *4
GetMapValueType status * *8
GetSequenceElementType status * *8
ReleaseMapTypeInfo void *
ReleaseSequenceTypeInfo void *
SessionEndProfiling status * * *8
SessionGetModelMetadata status * *8
ModelMetadataGetProducerName status * * *8
ModelMetadataGetGraphName status * * *8
ModelMetadataGetDomain status * * *8
ModelMetadataGetDescription status * * *8
ModelMetadataLookupCustomMetadataMap status * * * *8
ModelMetadataGetVersion status * *8
ReleaseModelMetadata void *
CreateEnvWithGlobalThreadPools status int32 * * *8
DisablePerSessionThreads status *
CreateThreadingOptions status *8
ReleaseThreadingOptions void *
ModelMetadataGetCustomMetadataMapKeys status * * *8 *8
AddFreeDimensionOverrideByName status * * int64
GetAvailableProviders status *8 *4
ReleaseAvailableProviders status *8 int32
GetStringTensorElementLength status * uint64 *8
GetStringTensorElement status * uint64 uint64 *
FillStringTensorElement status * * uint64
AddSessionConfigEntry status * * *
CreateAllocator status * * *8
ReleaseAllocator void *
RunWithBinding status * * *
CreateIoBinding status * *8
ReleaseIoBinding void *
BindInput status * * *
BindOutput status * * *
BindOutputToDevice status * * *
GetBoundOutputNames status * * *8 *8 *8
GetBoundOutputValues status * * *8 *8
ClearBoundInputs void *
ClearBoundOutputs void *
TensorAt status * *8 uint64 *8
CreateAndRegisterAllocator status * * *
SetLanguageProjection status * int32
SessionGetProfilingStartTimeNs status * *8
SetGlobalIntraOpNumThreads status * int32
SetGlobalInterOpNumThreads status * int32
SetGlobalSpinControl status * int32
AddInitializer status * * *
CreateEnvWithCustomLoggerAndGlobalThreadPools status * * int32 * * *8
SessionOptionsAppendExecutionProvider_CUDA status * *
SessionOptionsAppendExecutionProvider_ROCM status * *
SessionOptionsAppendExecutionProvider_OpenVINO status * *
SetGlobalDenormalAsZero status *
CreateArenaCfg status uint64 int32 int32 int32 *8
ReleaseArenaCfg void *
ModelMetadataGetGraphDescription status * * *8
SessionOptionsAppendExecutionProvider_TensorRT status * *
SetCurrentGpuDeviceId status int32
GetCurrentGpuDeviceId status *4
KernelInfoGetAttributeArray_float status * * *4 *8
KernelInfoGetAttributeArray_int64 status * * *8 *8
CreateArenaCfgV2 status *8 *8 uint64 *8
AddRunConfigEntry status * * *
CreatePrepackedWeightsContainer status *8
ReleasePrepackedWeightsContainer void *
CreateSessionWithPrepackedWeightsContainer status * * * * *8
CreateSessionFromArrayWithPrepackedWeightsContainer status * * uint64 * * *8
SessionOptionsAppendExecutionProvider_TensorRT_V2 status * *
CreateTensorRTProviderOptions status *8
UpdateTensorRTProviderOptions status * *8 *8 uint64
GetTensorRTProviderOptionsAsString status * * *8
ReleaseTensorRTProviderOptions void *
EnableOrtCustomOps status *
RegisterAllocator status * *
UnregisterAllocator status * *
IsSparseTensor status * *4
CreateSparseTensorAsOrtValue status * *8 uint64 int32 *8
FillSparseTensorCoo status * * *8 uint64 * *8 uint64
FillSparseTensorCsr status * * *8 uint64 * *8 uint64 *8 uint64
FillSparseTensorBlockSparse status * * *8 uint64 * *8 uint64 *4
CreateSparseTensorWithValuesAsOrtValue status * * *8 uint64 *8 uint64 int32 *8
UseCooIndices status * *8 uint64
UseCsrIndices status * *8 uint64 *8 uint64
UseBlockSparseIndices status * *8 uint64 *4
GetSparseTensorFormat status * *4
GetSparseTensorValuesTypeAndShape status * *8
GetSparseTensorValues status * *8
GetSparseTensorIndicesTypeShape status * int32 *8
GetSparseTensorIndices status * int32 *8 *8
HasValue status * *4
KernelContext_GetGPUComputeStream status * *8
GetTensorMemoryInfo status * *8
GetExecutionProviderApi status * uint32 *8
SessionOptionsSetCustomCreateThreadFn status * *
SessionOptionsSetCustomThreadCreationOptions status * *
SessionOptionsSetCustomJoinThreadFn status * *
SetGlobalCustomCreateThreadFn status * *
SetGlobalCustomThreadCreationOptions status * *
SetGlobalCustomJoinThreadFn status * *
SynchronizeBoundInputs status *
SynchronizeBoundOutputs status *
SessionOptionsAppendExecutionProvider_CUDA_V2 status * *
CreateCUDAProviderOptions status *8
UpdateCUDAProviderOptions status * *8 *8 uint64
GetCUDAProviderOptionsAsString status * * *8
ReleaseCUDAProviderOptions void *
SessionOptionsAppendExecutionProvider_MIGraphX status * *
AddExternalInitializers status * *8 *8 uint64
CreateOpAttr status * * int32 int32 *8
ReleaseOpAttr void *
CreateOp status * * * int32 *8 *4 int32 *8 int32 int32 int32 *8
InvokeOp status * * *8 int32 *8 int32
ReleaseOp void *
SessionOptionsAppendExecutionProvider status * * *8 *8 uint64
CopyKernelInfo status * *8
ReleaseKernelInfo void *
GetTrainingApi * uint32
SessionOptionsAppendExecutionProvider_CANN status * *
CreateCANNProviderOptions status *8
UpdateCANNProviderOptions status * *8 *8 uint64
GetCANNProviderOptionsAsString status * * *8
ReleaseCANNProviderOptions void *
MemoryInfoGetDeviceType void * *4
UpdateEnvWithCustomLogLevel status * int32
SetGlobalIntraOpThreadAffinity status * *
RegisterCustomOpsLibrary_V2 status * *
RegisterCustomOpsUsingFunction status * *
KernelInfo_GetInputCount status * *8
KernelInfo_GetOutputCount status * *8
KernelInfo_GetInputName status * uint64 * *8
KernelInfo_GetOutputName status * uint64 * *8
KernelInfo_GetInputTypeInfo status * uint64 *8
KernelInfo_GetOutputTypeInfo status * uint64 *8
KernelInfoGetAttribute_tensor status * * * *8
HasSessionConfigEntry status * * *4
GetSessionConfigEntry status * * * *8
SessionOptionsAppendExecutionProvider_Dnnl status * *
CreateDnnlProviderOptions status *8
UpdateDnnlProviderOptions status * *8 *8 uint64
GetDnnlProviderOptionsAsString status * * *8
ReleaseDnnlProviderOptions void *
KernelInfo_GetNodeName status * * *8
KernelInfo_GetLogger status * *8
KernelContext_GetLogger status * *8
Logger_LogMessage status * int32 * * int32 *
Logger_GetLoggingSeverityLevel status * *4
KernelInfoGetConstantInput_tensor status * uint64 *4 *8
CastTypeInfoToOptionalTypeInfo status * *8
GetOptionalContainedTypeInfo status * *8
GetResizedStringTensorElementBuffer status * uint64 uint64 *8
KernelContext_GetAllocator status * * *8
GetBuildInfoString *
CreateROCMProviderOptions status *8
UpdateROCMProviderOptions status * *8 *8 uint64
GetROCMProviderOptionsAsString status * * *8
ReleaseROCMProviderOptions void *
CreateAndRegisterAllocatorV2 status * * * * *8 *8 uint64
RunAsync status * * *8 *8 uint64 *8 uint64 *8 * *
UpdateTensorRTProviderOptionsWithValue status * * *
GetTensorRTProviderOptionsByName status * * *8
UpdateCUDAProviderOptionsWithValue status * * *
GetCUDAProviderOptionsByName status * * *8
KernelContext_GetResource status * int32 int32 *8
SetUserLoggingFunction status * * *
ShapeInferContext_GetInputCount status * *8
ShapeInferContext_GetInputTypeShape status * uint64 *8
ShapeInferContext_GetAttribute status * * *8
ShapeInferContext_SetOutputTypeShape status * uint64 *
SetSymbolicDimensions status * *8 uint64
ReadOpAttr status * int32 * uint64 *8
SetDeterministicCompute status * bool
KernelContext_ParallelFor status * * uint64 uint64 *
SessionOptionsAppendExecutionProvider_OpenVINO_V2 status * *8 *8 uint64
SessionOptionsAppendExecutionProvider_VitisAI status * *8 *8 uint64
KernelContext_GetScratchBuffer status * * uint64 *8
KernelInfoGetAllocator status * int32 *8
AddExternalInitializersFromFilesInMemory status * *8 *8 *8 uint64
CreateLoraAdapter status * * *8
CreateLoraAdapterFromArray status * uint64 * *8
ReleaseLoraAdapter void *
RunOptionsAddActiveLoraAdapter status * *
SetEpDynamicOptions status * *8 *8 uint64
ReleaseValueInfo void *
ReleaseNode void *
ReleaseGraph void *
ReleaseModel void *
GetValueInfoName status * *8
GetValueInfoTypeInfo status * *8
GetModelEditorApi *
CreateTensorWithDataAndDeleterAsOrtValue status * * uint64 *8 uint64 int32 *8
SessionOptionsSetLoadCancellationFlag status * bool
GetCompileApi *
CreateKeyValuePairs void *8
AddKeyValuePair void * * *
GetKeyValue * * *
GetKeyValuePairs void * *8 *8 *8
RemoveKeyValuePair void * *
ReleaseKeyValuePairs void *
RegisterExecutionProviderLibrary status * * *
UnregisterExecutionProviderLibrary status * *
GetEpDevices status * *8 *8
SessionOptionsAppendExecutionProvider_V2 status * * *8 uint64 *8 *8 uint64
SessionOptionsSetEpSelectionPolicy status * int32
SessionOptionsSetEpSelectionPolicyDelegate status * * *
HardwareDevice_Type int32 *
HardwareDevice_VendorId uint32 *
HardwareDevice_Vendor * *
HardwareDevice_DeviceId uint32 *
HardwareDevice_Metadata * *
EpDevice_EpName * *
EpDevice_EpVendor * *
EpDevice_EpMetadata * *
EpDevice_EpOptions * *
EpDevice_Device * *
GetEpApi *
GetTensorSizeInBytes status * *8
AllocatorGetStats status * *8
CreateMemoryInfo_V2 status * int32 uint32 int32 int32 uint64 int32 *8
MemoryInfoGetDeviceMemType int32 *
MemoryInfoGetVendorId uint32 *
ValueInfo_GetValueProducer status * *8 *8
ValueInfo_GetValueNumConsumers status * *8
ValueInfo_GetValueConsumers status * *8 *8 uint64
ValueInfo_GetInitializerValue status * *8
ValueInfo_GetExternalInitializerInfo status * *8
ValueInfo_IsRequiredGraphInput status * *1
ValueInfo_IsOptionalGraphInput status * *1
ValueInfo_IsGraphOutput status * *1
ValueInfo_IsConstantInitializer status * *1
ValueInfo_IsFromOuterScope status * *1
Graph_GetName status * *8
Graph_GetModelPath status * *8
Graph_GetOnnxIRVersion status * *8
Graph_GetNumOperatorSets status * *8
Graph_GetOperatorSets status * *8 *8 uint64
Graph_GetNumInputs status * *8
Graph_GetInputs status * *8 uint64
Graph_GetNumOutputs status * *8
Graph_GetOutputs status * *8 uint64
Graph_GetNumInitializers status * *8
Graph_GetInitializers status * *8 uint64
Graph_GetNumNodes status * *8
Graph_GetNodes status * *8 uint64
Graph_GetParentNode status * *8
Graph_GetGraphView status * *8 uint64 *8
Node_GetId status * *8
Node_GetName status * *8
Node_GetOperatorType status * *8
Node_GetDomain status * *8
Node_GetSinceVersion status * *4
Node_GetNumInputs status * *8
Node_GetInputs status * *8 uint64
Node_GetNumOutputs status * *8
Node_GetOutputs status * *8 uint64
Node_GetNumImplicitInputs status * *8
Node_GetImplicitInputs status * *8 uint64
Node_GetNumAttributes status * *8
Node_GetAttributes status * *8 uint64
Node_GetAttributeByName status * * *8
OpAttr_GetTensorAttributeAsOrtValue status * *8
OpAttr_GetType status * *4
OpAttr_GetName status * *8
Node_GetNumSubgraphs status * *8
Node_GetSubgraphs status * *8 uint64 *8
Node_GetGraph status * *8
Node_GetEpName status * *8
ReleaseExternalInitializerInfo void *
ExternalInitializerInfo_GetFilePath * *
ExternalInitializerInfo_GetFileOffset int64 *
ExternalInitializerInfo_GetByteSize uint64 *
GetRunConfigEntry * * *
EpDevice_MemoryInfo * * int32
CreateSharedAllocator status * * int32 int32 * *8
GetSharedAllocator status * * *8
ReleaseSharedAllocator status * * int32
GetTensorData status * *8
GetSessionOptionsConfigEntries status * *8
SessionGetMemoryInfoForInputs status * *8 uint64
SessionGetMemoryInfoForOutputs status * *8 uint64
SessionGetEpDeviceForInputs status * *8 uint64
CreateSyncStreamForEpDevice status * * *8
SyncStream_GetHandle * *
ReleaseSyncStream void *
CopyTensors status * *8 *8 * uint64
Graph_GetModelMetadata status * *8
GetModelCompatibilityForEpDevices status *8 uint64 * *4
CreateExternalInitializerInfo status * int64 uint64 *8
TensorTypeAndShape_HasShape bool *
KernelInfo_GetConfigEntries status * *8
KernelInfo_GetOperatorDomain status * * *8
KernelInfo_GetOperatorType status * * *8
KernelInfo_GetOperatorSinceVersion status * *4
GetInteropApi *
SessionGetEpDeviceForOutputs status * *8 uint64
GetNumHardwareDevices status * *8
GetHardwareDevices status * *8 uint64
GetHardwareDeviceEpIncompatibilityDetails status * * * *8
DeviceEpIncompatibilityDetails_GetReasonsBitmask status * *4
DeviceEpIncompatibilityDetails_GetNotes status * *8
DeviceEpIncompatibilityDetails_GetErrorCode status * *4
ReleaseDeviceEpIncompatibilityDetails void *
GetCompatibilityInfoFromModel status * * * *8
GetCompatibilityInfoFromModelBytes status * uint64 * * *8
CreateEnvWithOptions status * *8
Session_GetEpGraphAssignmentInfo status * *8 *8
EpAssignedSubgraph_GetEpName status * *8
EpAssignedSubgraph_GetNodes status * *8 *8
EpAssignedNode_GetName status * *8
EpAssignedNode_GetDomain status * *8
EpAssignedNode_GetOperatorType status * *8
RunOptionsSetSyncStream void * *
GetTensorElementTypeAndShapeDataReference status * *4 *8 *8
RunOptionsEnableProfiling status * *
RunOptionsDisableProfiling status *
KernelInfoGetAttributeArray_string status * * * *8 *8
SetPerSessionThreadPoolCallbacks status * *
GetMemPatternEnabled status * *4
GetSessionExecutionMode status * *4
SessionReleaseCapturedGraph status * int32
GetExperimentalFunction * *
KernelContext_GetSyncStream status * *8
SessionOptionsSetWeightlessSourceModelBuffer status * * uint64
KernelContext_GetPreallocatedOutput status * uint64 *8
SessionOptionsSetEpContextDataReadFunc status * * *
GetModelPackageApi *
EpDevice_GetMemoryCapacity status * int32 *8 *8'
]

{ #category : 'generated' }
ORTApiDeclarations class >> enumerations [
	"Written by ORTHeaderReader: do not edit."

	^ #(
		('ONNXTensorElementDataType'
			'ONNX_TENSOR_ELEMENT_DATA_TYPE_UNDEFINED' 0
			'ONNX_TENSOR_ELEMENT_DATA_TYPE_FLOAT' 1
			'ONNX_TENSOR_ELEMENT_DATA_TYPE_UINT8' 2
			'ONNX_TENSOR_ELEMENT_DATA_TYPE_INT8' 3
			'ONNX_TENSOR_ELEMENT_DATA_TYPE_UINT16' 4
			'ONNX_TENSOR_ELEMENT_DATA_TYPE_INT16' 5
			'ONNX_TENSOR_ELEMENT_DATA_TYPE_INT32' 6
			'ONNX_TENSOR_ELEMENT_DATA_TYPE_INT64' 7
			'ONNX_TENSOR_ELEMENT_DATA_TYPE_STRING' 8
			'ONNX_TENSOR_ELEMENT_DATA_TYPE_BOOL' 9
			'ONNX_TENSOR_ELEMENT_DATA_TYPE_FLOAT16' 10
			'ONNX_TENSOR_ELEMENT_DATA_TYPE_DOUBLE' 11
			'ONNX_TENSOR_ELEMENT_DATA_TYPE_UINT32' 12
			'ONNX_TENSOR_ELEMENT_DATA_TYPE_UINT64' 13
			'ONNX_TENSOR_ELEMENT_DATA_TYPE_COMPLEX64' 14
			'ONNX_TENSOR_ELEMENT_DATA_TYPE_COMPLEX128' 15
			'ONNX_TENSOR_ELEMENT_DATA_TYPE_BFLOAT16' 16
			'ONNX_TENSOR_ELEMENT_DATA_TYPE_FLOAT8E4M3FN' 17
			'ONNX_TENSOR_ELEMENT_DATA_TYPE_FLOAT8E4M3FNUZ' 18
			'ONNX_TENSOR_ELEMENT_DATA_TYPE_FLOAT8E5M2' 19
			'ONNX_TENSOR_ELEMENT_DATA_TYPE_FLOAT8E5M2FNUZ' 20
			'ONNX_TENSOR_ELEMENT_DATA_TYPE_UINT4' 21
			'ONNX_TENSOR_ELEMENT_DATA_TYPE_INT4' 22
			'ONNX_TENSOR_ELEMENT_DATA_TYPE_FLOAT4E2M1' 23
			'ONNX_TENSOR_ELEMENT_DATA_TYPE_UINT2' 24
			'ONNX_TENSOR_ELEMENT_DATA_TYPE_INT2' 25
			'ONNX_TENSOR_ELEMENT_DATA_TYPE_FLOAT8E8M0' 26
			'ONNX_TENSOR_ELEMENT_DATA_TYPE_FLOAT6E2M3' 27
			'ONNX_TENSOR_ELEMENT_DATA_TYPE_FLOAT6E3M2' 28)
		('ONNXType'
			'ONNX_TYPE_UNKNOWN' 0
			'ONNX_TYPE_TENSOR' 1
			'ONNX_TYPE_SEQUENCE' 2
			'ONNX_TYPE_MAP' 3
			'ONNX_TYPE_OPAQUE' 4
			'ONNX_TYPE_SPARSETENSOR' 5
			'ONNX_TYPE_OPTIONAL' 6)
		('OrtErrorCode'
			'ORT_OK' 0
			'ORT_FAIL' 1
			'ORT_INVALID_ARGUMENT' 2
			'ORT_NO_SUCHFILE' 3
			'ORT_NO_MODEL' 4
			'ORT_ENGINE_ERROR' 5
			'ORT_RUNTIME_EXCEPTION' 6
			'ORT_INVALID_PROTOBUF' 7
			'ORT_MODEL_LOADED' 8
			'ORT_NOT_IMPLEMENTED' 9
			'ORT_INVALID_GRAPH' 10
			'ORT_EP_FAIL' 11
			'ORT_MODEL_LOAD_CANCELED' 12
			'ORT_MODEL_REQUIRES_COMPILATION' 13
			'ORT_NOT_FOUND' 14
			'ORT_DEVICE_RESET' 15)
		('OrtLoggingLevel'
			'ORT_LOGGING_LEVEL_VERBOSE' 0
			'ORT_LOGGING_LEVEL_INFO' 1
			'ORT_LOGGING_LEVEL_WARNING' 2
			'ORT_LOGGING_LEVEL_ERROR' 3
			'ORT_LOGGING_LEVEL_FATAL' 4)
		('GraphOptimizationLevel'
			'ORT_DISABLE_ALL' 0
			'ORT_ENABLE_BASIC' 1
			'ORT_ENABLE_EXTENDED' 2
			'ORT_ENABLE_LAYOUT' 3
			'ORT_ENABLE_ALL' 99)
		('ExecutionMode'
			'ORT_SEQUENTIAL' 0
			'ORT_PARALLEL' 1))
]

{ #category : 'generated' }
ORTApiDeclarations class >> headerDigest [
	"Written by ORTHeaderReader: do not edit."

	^ '4a8df643e1667147db6a9de16570aac452cc17fb2423984530c964363d6ff5f8'
]

{ #category : 'accessing' }
ORTApiDeclarations class >> nameOf: aValue in: anEnumeration [
	"The name that the header gives to a value, or nil: a newer library may have values that this header lacks."

	^ (self valuesOf: anEnumeration) keyAtValue: aValue ifAbsent: [ nil ]
]

{ #category : 'accessing' }
ORTApiDeclarations class >> valueOf: aName in: anEnumeration [
	"The value of a name of an enumeration, as the header gives it."

	^ (self valuesOf: anEnumeration) at: aName ifAbsent: [
			  ORTError signal: ('{1} is not in the enumeration {2}' format: {
						   aName.
						   anEnumeration }) ]
]

{ #category : 'accessing' }
ORTApiDeclarations class >> valuesOf: anEnumeration [

	| declaration |
	declaration := self enumerations detect: [ :each | each first = anEnumeration ].
	^ (declaration allButFirst groupsOf: 2 atATimeCollect: [ :constant :value | constant -> value ]) asDictionary
]
