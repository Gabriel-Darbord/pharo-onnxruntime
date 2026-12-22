"
I am a dense tensor in the memory of ONNX Runtime: elements of one type, and a shape. My elements are in row-major order, the last dimension varies first. A shape without a dimension, #(), is the one of a single value.

Example:

	| tensor |
	tensor := ORTTensor from: #( #( 1 2 3 ) #( 4 5 6 ) ) type: #float.
	tensor shape.           ""#(2 3)""
	tensor values.          ""#(1.0 2.0 3.0 4.0 5.0 6.0)""
	tensor asNestedArray.   ""#(#(1.0 2.0 3.0) #(4.0 5.0 6.0))""
	tensor close

Close me when you no longer need me: my memory is not in the image. Once I am closed, asking for my values signals an ORTClosedError, and so does closing me again. If you forget, the garbage collector releases my memory some time later.

Instance variables:
- handle: the ORTHandle of my native value
- type: my ORTElementType
- shape: an array of integers
"
Class {
	#name : 'ORTTensor',
	#superclass : 'Object',
	#instVars : [
		'handle',
		'type',
		'shape'
	],
	#category : 'ONNXRuntime-Tensors',
	#package : 'ONNXRuntime',
	#tag : 'Tensors'
}

{ #category : 'private' }
ORTTensor class >> checkBytes: anObject [
	"The copy reads as many bytes as the size of the object says. Only a byte array has them: an element of another array may be larger, and an ExternalAddress, although it is a subclass, points to memory of an unknown size."

	(anObject isMemberOf: ByteArray) ifFalse: [
			ORTInvalidTensorError signal:
				('The bytes of a tensor must be a ByteArray, not {1}.' format: { (anObject printStringLimitedTo: 100) }) ]
]

{ #category : 'private' }
ORTTensor class >> checkShape: aShape count: aCount [

	(self countIn: aShape) = aCount ifFalse: [
			ORTInvalidTensorError signal: ('The shape {1} needs {2} elements, not {3}.' format: {
						 aShape printString.
						 (self countIn: aShape).
						 aCount }) ]
]

{ #category : 'private' }
ORTTensor class >> countIn: aShape [
	"How many elements a shape has: 1 without a dimension."

	((self isNested: aShape) and: [ aShape allSatisfy: [ :each | each isInteger and: [ each between: 0 and: 16r7FFFFFFFFFFFFFFF ] ] ])
		ifFalse: [
		ORTInvalidTensorError signal: ('The shape {1} must be made of integers that are not negative.' format: { aShape printString }) ].
	^ aShape inject: 1 into: [ :product :each | product * each ]
]

{ #category : 'private' }
ORTTensor class >> flatten: anObject from: aDepth in: aShape to: aCollection [

	aDepth > aShape size ifTrue: [
			(self isNested: anObject) ifTrue: [ self refuseRagged: anObject at: aDepth ].
			aCollection add: anObject.
			^ self ].
	((self isNested: anObject) and: [ anObject size = (aShape at: aDepth) ]) ifFalse: [ self refuseRagged: anObject at: aDepth ].
	anObject do: [ :each |
			self
				flatten: each
				from: aDepth + 1
				in: aShape
				to: aCollection ]
]

{ #category : 'instance creation' }
ORTTensor class >> from: anObject type: aSymbol [
	"A tensor that has the shape of nested arrays, or of a single value. A string is a value."

	^ self from: anObject type: aSymbol in: ORTRuntime current
]

{ #category : 'instance creation' }
ORTTensor class >> from: anObject type: aSymbol do: aBlock [
	"Evaluate the block with a tensor that is closed afterwards."

	^ (self from: anObject type: aSymbol) closeAfter: aBlock
]

{ #category : 'private' }
ORTTensor class >> from: anObject type: aSymbol in: aRuntime [
	"The same in the memory of this runtime, which may not be the current one: a session goes on with the library that opened it."

	| shape values |
	shape := OrderedCollection new.
	values := OrderedCollection new.
	self shapeOf: anObject to: shape.
	self
		flatten: anObject
		from: 1
		in: shape
		to: values.
	^ self
		  fromArray: values
		  shape: shape asArray
		  type: aSymbol
		  in: aRuntime
]

{ #category : 'instance creation' }
ORTTensor class >> fromArray: aCollection shape: aShape type: aSymbol [
	"A tensor with these elements, in row-major order."

	^ self
		  fromArray: aCollection
		  shape: aShape
		  type: aSymbol
		  in: ORTRuntime current
]

{ #category : 'instance creation' }
ORTTensor class >> fromArray: aCollection shape: aShape type: aSymbol do: aBlock [
	"Evaluate the block with a tensor that is closed afterwards."

	^ (self fromArray: aCollection shape: aShape type: aSymbol) closeAfter: aBlock
]

{ #category : 'private' }
ORTTensor class >> fromArray: aCollection shape: aShape type: aSymbol in: aRuntime [

	| type |
	type := ORTElementType named: aSymbol.
	(self isNested: aCollection) ifFalse: [
			ORTInvalidTensorError signal:
				('The elements of a tensor must be in an array, not in {1}.' format: { (aCollection printStringLimitedTo: 100) }) ].
	self checkShape: aShape count: aCollection size.
	^ self new
		  type: type
		  shape: aShape
		  content: (type encode: aCollection)
		  in: aRuntime;
		  yourself
]

{ #category : 'instance creation' }
ORTTensor class >> fromBytes: aByteArray shape: aShape type: aSymbol [
	"A tensor whose elements are already bytes as the C API wants them: in row-major order, each one in little-endian order."

	| type expected |
	type := ORTElementType named: aSymbol.
	type name = #string ifTrue: [ type refuseBytes ].
	self checkBytes: aByteArray.
	expected := type byteSizeFor: (self countIn: aShape).
	expected = aByteArray size ifFalse: [
			ORTInvalidTensorError signal: ('The shape {1} of {2} needs {3} bytes, not {4}.' format: {
						 aShape printString.
						 type name.
						 expected.
						 aByteArray size }) ].
	^ self new
		  type: type
		  shape: aShape
		  content: aByteArray
		  in: ORTRuntime current;
		  yourself
]

{ #category : 'instance creation' }
ORTTensor class >> fromBytes: aByteArray shape: aShape type: aSymbol do: aBlock [
	"Evaluate the block with a tensor that is closed afterwards."

	^ (self fromBytes: aByteArray shape: aShape type: aSymbol) closeAfter: aBlock
]

{ #category : 'private' }
ORTTensor class >> isNested: anObject [
	"Whether the object holds elements in an order."

	^ anObject isCollection and: [ anObject isSequenceable and: [ anObject isString not ] ]
]

{ #category : 'instance creation' }
ORTTensor class >> onAddress: anAddress of: aRuntime [
	"The tensor that a run answered. It takes the native value, and releases it when it is no dense tensor."

	^ self new
		  address: anAddress of: aRuntime;
		  yourself
]

{ #category : 'private' }
ORTTensor class >> refuseRagged: anObject at: aDepth [

	ORTInvalidTensorError signal:
		('The arrays of a tensor must all have the same size. At level {1} this one differs from the first: {2}' format: {
				 aDepth.
				 (anObject printStringLimitedTo: 100) })
]

{ #category : 'private' }
ORTTensor class >> shapeOf: anObject to: aStream [
	"The first element says the shape of the others."

	(self isNested: anObject) ifFalse: [ ^ self ].
	aStream add: anObject size.
	anObject ifNotEmpty: [ self shapeOf: anObject first to: aStream ]
]

{ #category : 'initialization' }
ORTTensor >> address: anAddress of: aRuntime [

	aRuntime critical: [
			[ self readTypeAndShapeAt: anAddress of: aRuntime ] ifCurtailed: [ aRuntime call: 'ReleaseValue' with: { anAddress } ].
			self own: anAddress of: aRuntime ]
]

{ #category : 'calling' }
ORTTensor >> addressFor: aRuntime [
	"My address for a call of this runtime. The caller holds its mutex."

	handle runtime == aRuntime ifTrue: [ ^ handle address ].
	self withAddress: [ :address :runtime | address ].
	ORTInvalidTensorError signal: 'This tensor was made by another library than this session.'
]

{ #category : 'private' }
ORTTensor >> allocateIn: aRuntime [

	| dimensions |
	dimensions := shape
		              ifNotEmpty: [
				              | bytes |
				              bytes := ByteArray new: shape size * 8.
				              shape withIndexDo: [ :each :index | bytes int64AtOffset: index - 1 << 3 put: each ].
				              bytes ]
		              ifEmpty: [ nil ].
	^ aRuntime addressFrom: [ :out |
			  aRuntime call: 'CreateTensorAsOrtValue' with: {
					  aRuntime allocator.
					  dimensions.
					  shape size.
					  type code.
					  out } ]
]

{ #category : 'converting' }
ORTTensor >> asNestedArray [
	"My elements in arrays of arrays, one level for each dimension. Without a dimension, my only element."

	^ self nest: self values readStream level: 1
]

{ #category : 'accessing' }
ORTTensor >> bytes [
	"A copy of my memory. Strings have no bytes there: use #values."

	^ self withAddress: [ :address :runtime | type bytesOf: address of: runtime ]
]

{ #category : 'closing' }
ORTTensor >> close [
	"Release my memory. After that I hold nothing, and closing me again is an error."

	handle release
]

{ #category : 'closing' }
ORTTensor >> closeAfter: aBlock [
	"Evaluate the block with me, then close me, unless the block did it."

	^ [ aBlock value: self ] ensure: [ handle releaseIfOpen ]
]

{ #category : 'accessing' }
ORTTensor >> elementType [

	^ type
]

{ #category : 'closing' }
ORTTensor >> isClosed [
	"Whether my memory is gone: I was closed, or the image was started again."

	^ handle isOpen not
]

{ #category : 'private' }
ORTTensor >> nest: aStream level: aLevel [

	aLevel > shape size ifTrue: [ ^ aStream next ].
	^ (1 to: (shape at: aLevel)) collect: [ :each | self nest: aStream level: aLevel + 1 ] as: Array
]

{ #category : 'private' }
ORTTensor >> own: anAddress of: aRuntime [

	handle := aRuntime
		          own: anAddress
		          releasedBy: 'ReleaseValue'
		          named: 'tensor'
		          for: self
]

{ #category : 'printing' }
ORTTensor >> printOn: aStream [

	super printOn: aStream.
	type ifNil: [ ^ self ].
	aStream
		nextPut: $(;
		nextPutAll: type name;
		space;
		print: shape.
	self isClosed ifTrue: [ aStream nextPutAll: ' closed' ].
	aStream nextPut: $)
]

{ #category : 'private' }
ORTTensor >> readTypeAndShapeAt: anAddress of: aRuntime [

	| info |
	info := (ORTTypeReader on: aRuntime) infoOfValueAt: anAddress.
	type := info elementType.
	shape := info shape
]

{ #category : 'accessing' }
ORTTensor >> shape [

	^ shape copy
]

{ #category : 'accessing' }
ORTTensor >> size [
	"How many elements I have."

	^ shape inject: 1 into: [ :product :each | product * each ]
]

{ #category : 'accessing' }
ORTTensor >> type [
	"The name of the type of my elements, such as #float."

	^ type name
]

{ #category : 'initialization' }
ORTTensor >> type: anElementType shape: aShape content: anObject in: aRuntime [
	"Make the native tensor with what #encode: of the type answered, and release it when it cannot be filled. The shape is copied: the caller may change its own."

	type := anElementType.
	shape := Array withAll: aShape.
	aRuntime critical: [
			| address |
			address := self allocateIn: aRuntime.
			[ type fill: address with: anObject of: aRuntime ] ifCurtailed: [ aRuntime call: 'ReleaseValue' with: { address } ].
			self own: address of: aRuntime ]
]

{ #category : 'accessing' }
ORTTensor >> values [
	"A copy of my elements in an array, in row-major order."

	^ self withAddress: [ :address :runtime | type valuesOf: address count: self size of: runtime ]
]

{ #category : 'calling' }
ORTTensor >> withAddress: aBlock [
	"Evaluate the block with my address and my runtime, while nobody can close me."

	| runtime |
	runtime := handle runtime.
	^ runtime critical: [ aBlock value: handle address value: runtime ]
]
