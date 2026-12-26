"
I read what ONNX Runtime says of a type: the one of a value, or the one that a model declares. I answer an ORTValueType, with the types that it holds, and release what the C API gave me on the way.

Example:

	(ORTTypeReader on: ORTRuntime current) typeOfValueAt: anAddress

Instance variables:
- runtime: the ORTRuntime to call
"
Class {
	#name : 'ORTTypeReader',
	#superclass : 'Object',
	#instVars : [
		'runtime'
	],
	#category : 'ONNXRuntime-Sessions',
	#package : 'ONNXRuntime',
	#tag : 'Sessions'
}

{ #category : 'instance creation' }
ORTTypeReader class >> on: aRuntime [

	^ self new
		  runtime: aRuntime;
		  yourself
]

{ #category : 'private' }
ORTTypeReader class >> readers [
	"The message that reads each kind of type of the C API."

	^ Dictionary newFromPairs:
		  #( 'ONNX_TYPE_TENSOR' #tensorTypeOf: 'ONNX_TYPE_SPARSETENSOR' #sparseTensorTypeOf: 'ONNX_TYPE_SEQUENCE' #sequenceTypeOf:
		     'ONNX_TYPE_MAP' #mapTypeOf: 'ONNX_TYPE_OPTIONAL' #optionalTypeOf: )
]

{ #category : 'private' }
ORTTypeReader >> addressFrom: aName of: anAddress [

	^ runtime addressFrom: [ :out |
			  runtime call: aName with: {
					  anAddress.
					  out } ]
]

{ #category : 'reading' }
ORTTypeReader >> elementCountAt: anAddress [
	"How many elements a native tensor has, without reading the rest of its type."

	^ runtime
		  use: [ :out |
				  runtime call: 'GetTensorTypeAndShape' with: {
						  anAddress.
						  out } ]
		  releasedBy: 'ReleaseTensorTypeAndShapeInfo'
		  during: [ :info |
				  runtime sizeFrom: [ :out |
						  runtime call: 'GetTensorShapeElementCount' with: {
								  info.
								  out } ] ]
]

{ #category : 'testing' }
ORTTypeReader >> hasValueAt: anAddress [
	"Whether an optional value is present. Any other question about an absent one ends the VM."

	^ (self intFrom: 'HasValue' of: anAddress) ~= 0
]

{ #category : 'private' }
ORTTypeReader >> intFrom: aName of: anAddress [

	^ runtime intFrom: [ :out |
			  runtime call: aName with: {
					  anAddress.
					  out } ]
]

{ #category : 'private' }
ORTTypeReader >> kindOf: aType [

	^ ORTApiDeclarations nameOf: (self intFrom: 'GetOnnxTypeFromTypeInfo' of: aType) in: 'ONNXType'
]

{ #category : 'private' }
ORTTypeReader >> mapTypeOf: aType [

	| info |
	info := self addressFrom: 'CastTypeInfoToMapTypeInfo' of: aType.
	^ ORTMapType keyCode: (self intFrom: 'GetMapKeyType' of: info) itemType: (self typeFrom: 'GetMapValueType' of: info)
]

{ #category : 'private' }
ORTTypeReader >> optionalTypeOf: aType [

	^ ORTOptionalType of:
		  (self typeFrom: 'GetOptionalContainedTypeInfo' of: (self addressFrom: 'CastTypeInfoToOptionalTypeInfo' of: aType))
]

{ #category : 'initialization' }
ORTTypeReader >> runtime: aRuntime [

	runtime := aRuntime
]

{ #category : 'private' }
ORTTypeReader >> sequenceTypeOf: aType [

	^ ORTSequenceType of:
		  (self typeFrom: 'GetSequenceElementType' of: (self addressFrom: 'CastTypeInfoToSequenceTypeInfo' of: aType))
]

{ #category : 'private' }
ORTTypeReader >> shapeOf: aTensorInfo [
	"Nil when the model declares no shape at all."

	| count sizes names |
	(runtime call: 'TensorTypeAndShape_HasShape' with: { aTensorInfo }) = 0 ifTrue: [ ^ nil ].
	count := runtime sizeFrom: [ :out |
			         runtime call: 'GetDimensionsCount' with: {
					         aTensorInfo.
					         out } ].
	count = 0 ifTrue: [ ^ #(  ) ].
	sizes := ByteArray new: count * 8.
	runtime call: 'GetDimensions' with: {
			aTensorInfo.
			sizes.
			count }.
	names := ByteArray new: count * ExternalAddress wordSize.
	runtime call: 'GetSymbolicDimensions' with: {
			aTensorInfo.
			names.
			count }.
	^ (1 to: count)
		  collect: [ :index |
				  | size |
				  size := sizes int64AtOffset: index - 1 << 3.
				  size >= 0
					  ifTrue: [ size ]
					  ifFalse: [
					  (ORTInvalidStringError decodeCString: (names pointerAt: index - 1 * ExternalAddress wordSize + 1)) ifEmpty: [ nil ] ] ]
		  as: Array
]

{ #category : 'private' }
ORTTypeReader >> sparseTensorTypeOf: aType [

	| info |
	info := self tensorInfoOf: aType.
	^ ORTSparseTensorType code: (self intFrom: 'GetTensorElementType' of: info) shape: (self shapeOf: info)
]

{ #category : 'private' }
ORTTypeReader >> tensorInfoOf: aType [
	"It lives in the type: there is nothing to release."

	^ self addressFrom: 'CastTypeInfoToTensorInfo' of: aType
]

{ #category : 'private' }
ORTTypeReader >> tensorTypeOf: aType [

	| info |
	info := self tensorInfoOf: aType.
	^ ORTTensorType code: (self intFrom: 'GetTensorElementType' of: info) shape: (self shapeOf: info)
]

{ #category : 'reading' }
ORTTypeReader >> typeFrom: aBlock [
	"The block makes a call that writes the address of a type where its argument points."

	^ runtime use: aBlock releasedBy: 'ReleaseTypeInfo' during: [ :type | self typeOf: type ]
]

{ #category : 'private' }
ORTTypeReader >> typeFrom: aName of: anAddress [
	"The type that this function answers for the type or the value at the address. The C API gives a copy to release."

	^ self typeFrom: [ :out |
			  runtime call: aName with: {
					  anAddress.
					  out } ]
]

{ #category : 'private' }
ORTTypeReader >> typeOf: aType [

	| kind reader |
	kind := self kindOf: aType.
	reader := self class readers
		          at: kind
		          ifAbsent: [
		          ^ ORTOtherType named: (kind ifNil: [ 'unknown' ] ifNotNil: [ (kind withoutPrefix: 'ONNX_TYPE_') asLowercase ]) ].
	^ self perform: reader with: aType
]

{ #category : 'reading' }
ORTTypeReader >> typeOfValueAt: anAddress [
	"The type of a native value, which is present: see #hasValueAt:."

	^ self typeFrom: 'GetTypeInfo' of: anAddress
]
