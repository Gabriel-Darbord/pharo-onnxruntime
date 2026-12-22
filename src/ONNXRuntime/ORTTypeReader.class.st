"
I read what ONNX Runtime says of a type: the one of a value, or the one that a model declares. I answer an ORTValueInfo and release what the C API gave me on the way.

Example:

	(ORTTypeReader on: ORTRuntime current) infoOfValueAt: anAddress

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
ORTTypeReader >> addressFrom: aName of: anAddress [

	^ runtime addressFrom: [ :out |
			  runtime call: aName with: {
					  anAddress.
					  out } ]
]

{ #category : 'private' }
ORTTypeReader >> descriptionFrom: aName of: anInfo [
	"The description of a type inside another one. The C API gives a copy to release."

	^ runtime
		  use: [ :out |
				  runtime call: aName with: {
						  anInfo.
						  out } ]
		  releasedBy: 'ReleaseTypeInfo'
		  during: [ :type | self descriptionOf: type ]
]

{ #category : 'private' }
ORTTypeReader >> descriptionOf: aType [
	"The type as the Python binding of ONNX Runtime writes it."

	| kind |
	kind := self kindOf: aType.
	kind = 'ONNX_TYPE_TENSOR' ifTrue: [ ^ 'tensor({1})' format: { (self elementNameOf: aType) } ].
	kind = 'ONNX_TYPE_SPARSETENSOR' ifTrue: [ ^ 'sparse_tensor({1})' format: { (self elementNameOf: aType) } ].
	kind = 'ONNX_TYPE_SEQUENCE' ifTrue: [
			^ 'seq({1})' format:
				  { (self descriptionFrom: 'GetSequenceElementType' of: (self addressFrom: 'CastTypeInfoToSequenceTypeInfo' of: aType)) } ].
	kind = 'ONNX_TYPE_OPTIONAL' ifTrue: [
			^ 'optional({1})' format:
				  { (self descriptionFrom: 'GetOptionalContainedTypeInfo' of: (self addressFrom: 'CastTypeInfoToOptionalTypeInfo' of: aType)) } ].
	kind = 'ONNX_TYPE_MAP' ifTrue: [ ^ self mapDescriptionOf: (self addressFrom: 'CastTypeInfoToMapTypeInfo' of: aType) ].
	^ kind ifNil: [ 'unknown' ] ifNotNil: [ (kind withoutPrefix: 'ONNX_TYPE_') asLowercase ]
]

{ #category : 'private' }
ORTTypeReader >> elementCodeOf: aTensorInfo [

	^ self intFrom: 'GetTensorElementType' of: aTensorInfo
]

{ #category : 'private' }
ORTTypeReader >> elementNameOf: aType [

	^ ORTElementType nameOfCode: (self elementCodeOf: (self tensorInfoOf: aType))
]

{ #category : 'reading' }
ORTTypeReader >> infoNamed: aString from: aBlock [
	"The block makes a call that writes the address of a type where its argument points."

	^ runtime use: aBlock releasedBy: 'ReleaseTypeInfo' during: [ :type |
			  | info isTensor |
			  isTensor := (self kindOf: type) = 'ONNX_TYPE_TENSOR'.
			  info := isTensor ifTrue: [ self tensorInfoOf: type ].
			  ORTValueInfo new
				  name: aString
				  typeDescription: (self descriptionOf: type)
				  code: (info ifNotNil: [ self elementCodeOf: info ])
				  shape: (info ifNotNil: [ self shapeOf: info ]);
				  yourself ]
]

{ #category : 'reading' }
ORTTypeReader >> infoOfValueAt: anAddress [

	^ self infoNamed: 'This value' from: [ :out |
			  runtime call: 'GetTypeInfo' with: {
					  anAddress.
					  out } ]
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
ORTTypeReader >> mapDescriptionOf: aMapInfo [

	^ 'map({1},{2})' format: {
			  (ORTElementType nameOfCode: (self intFrom: 'GetMapKeyType' of: aMapInfo)).
			  (self descriptionFrom: 'GetMapValueType' of: aMapInfo) }
]

{ #category : 'initialization' }
ORTTypeReader >> runtime: aRuntime [

	runtime := aRuntime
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
					  ifFalse: [ (names pointerAt: index - 1 * ExternalAddress wordSize + 1) utf8StringFromCString ifEmpty: [ nil ] ] ]
		  as: Array
]

{ #category : 'private' }
ORTTypeReader >> tensorInfoOf: aType [
	"It lives in the type: there is nothing to release."

	^ self addressFrom: 'CastTypeInfoToTensorInfo' of: aType
]
