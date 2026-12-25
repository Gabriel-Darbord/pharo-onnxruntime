"
I am a sequence in the memory of ONNX Runtime: tensors with elements of one type, each with a shape of its own, or maps of one type.

Example:

	sequence := ORTSequence from: { #( 1 2 ). #( 3 ) } type: #float.
	sequence size.                             ""2""
	sequence do: [ :tensor | tensor values ].  ""closes each tensor""
	sequence asPharoValue.                     ""#(#(1.0 2.0) #(3.0))""
	sequence close

#at: answers a copy of one value, which the caller closes, even after me.

#withAll: makes a sequence from native values. It shares their memory: they stay the ones of the caller, who can close them at once.

The C API cannot make an empty sequence from nothing: see #emptyOf:.

Instance variables:
- valueType: my ORTSequenceType
- size: how many values I hold
- itemShapes: the shapes of my tensors, or nil when nobody asked for them yet
"
Class {
	#name : 'ORTSequence',
	#superclass : 'ORTValue',
	#instVars : [
		'valueType',
		'size',
		'itemShapes'
	],
	#category : 'ONNXRuntime-Values',
	#package : 'ONNXRuntime',
	#tag : 'Values'
}

{ #category : 'private' }
ORTSequence class >> checkItem: anObject [

	((anObject isKindOf: ORTValue) and: [ anObject valueType isTensor or: [ anObject valueType isMap ] ]) ifFalse: [
		ORTInvalidValueError signal:
			('A sequence holds ORTTensors or ORTMaps, not {1}.' format: { (anObject printStringLimitedTo: 100) }) ]
]

{ #category : 'instance creation' }
ORTSequence class >> emptyOf: aSymbol [
	"A sequence without a tensor, where a tensor would have elements of this type. The C API makes none, so a model of one node does, the operator SequenceEmpty."

	^ (ORTSession onBytes: (self modelOfEmptySequenceOf: aSymbol)) closeAfter: [ :session | (session run: #(  )) at: 'empty' ]
]

{ #category : 'instance creation' }
ORTSequence class >> emptyOf: aSymbol do: aBlock [
	"Evaluate the block with an empty sequence that is closed afterwards."

	^ (self emptyOf: aSymbol) closeAfter: aBlock
]

{ #category : 'instance creation' }
ORTSequence class >> from: aCollection type: aSymbol [
	"A sequence with a tensor for each element of the array: each one is made of nested arrays, or of a single value."

	^ self from: aCollection type: aSymbol in: ORTRuntime current
]

{ #category : 'instance creation' }
ORTSequence class >> from: aCollection type: aSymbol do: aBlock [
	"Evaluate the block with a sequence that is closed afterwards."

	^ (self from: aCollection type: aSymbol) closeAfter: aBlock
]

{ #category : 'private' }
ORTSequence class >> from: aCollection type: aSymbol in: aRuntime [

	^ (ORTSequenceType of: (ORTTensorType named: aSymbol)) valueFrom: aCollection in: aRuntime
]

{ #category : 'private' }
ORTSequence class >> modelOfEmptySequenceOf: aSymbol [
	"The bytes of a model in the format of ONNX, which protobuf defines. A field is its number and its kind in one byte, then its size when it has one, then its content. ONNX and the C API give the same number to an element type."

	| code field node type output graph |
	code := (ORTElementType named: aSymbol) code.
	field := [ :number :content | (ByteArray with: number << 3 + 2 with: content size) , content asByteArray ].
	node := (field value: 2 value: 'empty') , (field value: 4 value: 'SequenceEmpty')
	        , (field value: 5 value: (field value: 1 value: 'dtype') , (ByteArray with: 3 << 3 with: code) , #[ 160 1 2 ]).
	type := field value: 4 value: (field value: 1 value: (field value: 1 value: (ByteArray with: 1 << 3 with: code))).
	output := (field value: 1 value: 'empty') , (field value: 2 value: type).
	graph := (field value: 1 value: node) , (field value: 2 value: 'empty') , (field value: 12 value: output).
	^ #[ 8 8 ] , (field value: 7 value: graph) , (field value: 8 value: #[ 16 17 ])
]

{ #category : 'instance creation' }
ORTSequence class >> withAll: aCollection [
	"A sequence of native tensors, or of native maps of one type. They stay the ones of the caller, who can close them at once."

	(ORTTensor isNested: aCollection) ifFalse: [
			ORTInvalidValueError signal:
				('The values of a sequence must be in an array, not in {1}.' format: { (aCollection printStringLimitedTo: 100) }) ].
	aCollection ifEmpty: [
		ORTEmptySequenceError signal: 'A sequence needs at least one value. To make one without a tensor, use #emptyOf:.' ].
	aCollection withIndexDo: [ :each :index | ORTError atItem: index during: [ self checkItem: each ] ].
	^ self withAll: aCollection in: (aCollection first withAddress: [ :address :runtime | runtime ])
]

{ #category : 'instance creation' }
ORTSequence class >> withAll: aCollection do: aBlock [
	"Evaluate the block with a sequence that is closed afterwards."

	^ (self withAll: aCollection) closeAfter: aBlock
]

{ #category : 'private' }
ORTSequence class >> withAll: aCollection in: aRuntime [

	^ self new
		  items: aCollection in: aRuntime;
		  yourself
]

{ #category : 'converting' }
ORTSequence >> asPharoValue [

	^ self withAddress: [ :address :runtime | valueType readFrom: address of: runtime ]
]

{ #category : 'accessing' }
ORTSequence >> at: anIndex [
	"A copy of one of my values, the first one at 1. The caller closes it. It stays when I am closed."

	(anIndex isInteger and: [ anIndex between: 1 and: size ]) ifFalse: [ self errorSubscriptBounds: anIndex ].
	^ self withAddress: [ :address :runtime |
			  runtime complete: [
					  ORTValue
						  onAddress: (runtime addressFrom: [ :out | runtime itemAt: anIndex - 1 of: address to: out ])
						  of: runtime
						  declaredAs: valueType itemType ] ]
]

{ #category : 'accessing' }
ORTSequence >> do: aBlock [
	"Evaluate the block with a copy of each of my values. Each one is closed when the block returns."

	1 to: size do: [ :index | (self at: index) closeAfter: aBlock ]
]

{ #category : 'testing' }
ORTSequence >> isEmpty [

	^ size = 0
]

{ #category : 'accessing' }
ORTSequence >> itemShapes [
	"The shape of each of my tensors. The library copies the tensors to tell it."

	^ itemShapes ifNil: [
			  | shapes |
			  shapes := OrderedCollection new: size.
			  self do: [ :each | shapes add: each valueType shape ].
			  itemShapes := shapes asArray ]
]

{ #category : 'initialization' }
ORTSequence >> items: aCollection in: aRuntime [

	valueType := ORTSequenceType of: aCollection first valueType withoutShape.
	valueType checkSupported.
	aCollection withIndexDo: [ :each :index | ORTError atItem: index during: [ valueType itemType checkType: each valueType ] ].
	size := aCollection size.
	itemShapes := aCollection collect: [ :each | each valueType shape ] as: Array.
	aRuntime critical: [
			| handles |
			handles := OrderedCollection new: size.
			aCollection withIndexDo: [ :each :index | ORTError atItem: index during: [ handles add: (each handleFor: aRuntime) ] ].
			aRuntime complete: [
					self own: [ aRuntime makeValue: 'ONNX_TYPE_SEQUENCE' from: (handles collect: [ :each | each address ]) ] of: aRuntime.
					handles do: [ :each | each share ] ] ]
]

{ #category : 'private' }
ORTSequence >> kind [

	^ 'sequence'
]

{ #category : 'printing' }
ORTSequence >> printContentOn: aStream [

	super printContentOn: aStream.
	aStream
		space;
		print: size
]

{ #category : 'accessing' }
ORTSequence >> size [
	"How many values I hold."

	^ size
]

{ #category : 'initialization' }
ORTSequence >> take: aHandle type: aSequenceType [
	"Take a native sequence of this type."

	valueType := aSequenceType.
	size := aHandle runtime countItemsOf: aHandle address.
	self take: aHandle
]

{ #category : 'accessing' }
ORTSequence >> valueType [

	^ valueType
]
