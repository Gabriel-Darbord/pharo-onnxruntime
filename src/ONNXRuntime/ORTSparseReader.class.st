"
I copy values and indices from a sparse OrtValue while its owner holds it. I use the dimensions of the stored data to size my copies.

Example:

	ORTSparseReader new read: anAddress type: aSparseType in: ORTRuntime current
"
Class {
	#name : 'ORTSparseReader',
	#superclass : 'Object',
	#instVars : [
		'runtime',
		'address',
		'declaration'
	],
	#category : 'ONNXRuntime-Tensors',
	#package : 'ONNXRuntime',
	#tag : 'Tensors'
}

{ #category : 'private' }
ORTSparseReader >> copy: pointer count: count type: type [

	| bytes |
	count = 0 ifTrue: [ ^ #(  ) ].
	pointer isNull ifTrue: [ ORTInvalidTensorError signal: 'Missing sparse data' ].
	bytes := ByteArray new: (type byteSizeFor: count).
	LibC memCopy: pointer to: bytes tfPointerAddress size: bytes size.
	^ type decode: bytes count: count
]

{ #category : 'private' }
ORTSparseReader >> dimensionsFor: indexKind [

	^ runtime
		  use: [ :out |
				  indexKind
					  ifNil: [
							  runtime call: 'GetSparseTensorValuesTypeAndShape' with: {
									  address.
									  out } ]
					  ifNotNil: [
							  runtime call: 'GetSparseTensorIndicesTypeShape' with: {
									  address.
									  indexKind.
									  out } ] ]
		  releasedBy: 'ReleaseTensorTypeAndShapeInfo'
		  during: [ :info | (ORTTypeReader on: runtime) shapeOf: info ]
]

{ #category : 'private' }
ORTSparseReader >> indices: kind [

	| count pointer |
	pointer := runtime addressFrom: [ :out |
			           count := runtime sizeFrom: [ :size |
					                    runtime call: 'GetSparseTensorIndices' with: {
							                    address.
							                    kind.
							                    size.
							                    out } ] ].
	^ self copy: pointer count: count type: (ORTElementType named: (kind = 3
				    ifTrue: [ #int32 ]
				    ifFalse: [ #int64 ]))
]

{ #category : 'reading' }
ORTSparseReader >> read: anAddress type: aType in: aRuntime [

	| format dims entries coordinates |
	runtime := aRuntime.
	address := anAddress.
	declaration := aType.
	format := runtime intFrom: [ :out |
			          runtime call: 'GetSparseTensorFormat' with: {
					          address.
					          out } ].
	dims := self dimensionsFor: nil.
	entries := self values: (ORTTensor countIn: dims).
	format = 1 ifTrue: [
			coordinates := self indices: 0.
			^ (self dimensionsFor: 0) size = 1
				  ifTrue: [
						  ORTSparseData
							  coo: declaration shape
							  type: declaration type
							  values: entries
							  linear: coordinates ]
				  ifFalse: [
						  ORTSparseData
							  coo: declaration shape
							  type: declaration type
							  values: entries
							  pairs: coordinates ] ].
	format = 2 ifTrue: [
			^ ORTSparseData
				  csr: declaration shape
				  type: declaration type
				  values: entries
				  columns: (self indices: 1)
				  offsets: (self indices: 2) ].
	format = 4 ifTrue: [
			^ ORTSparseData
				  blocks: declaration shape
				  type: declaration type
				  values: entries
				  blockShape: (entries ifEmpty: [ #(  ) ] ifNotEmpty: [ dims first: 2 ])
				  indices: (self indices: 3) ].
	ORTUnsupportedTypeError signal: 'Unknown sparse format ' , format printString
]

{ #category : 'private' }
ORTSparseReader >> values: count [

	declaration checkSupported.
	declaration type = #string ifTrue: [ ^ declaration elementType valuesOf: address count: count of: runtime ].
	count = 0 ifTrue: [ ^ #(  ) ].
	^ self
		  copy: (runtime addressFrom: [ :out |
					   runtime call: 'GetSparseTensorValues' with: {
							   address.
							   out } ])
		  count: count
		  type: declaration elementType
]
