"
I am the superclass of the types that turn each value into an integer, its bits, and back. I write that integer in the 2 to 64 bits that an element takes. My subclasses say which bits a value has.

Example:

	(ORTElementType named: #float16) bitsOf: 1.0.       ""15360""
	(ORTElementType named: #float16) valueOf: 15360.    ""1.0""
"
Class {
	#name : 'ORTBitsType',
	#superclass : 'ORTElementType',
	#category : 'ONNXRuntime-Tensors',
	#package : 'ONNXRuntime',
	#tag : 'Tensors'
}

{ #category : 'converting' }
ORTBitsType >> bitsOf: aValue [
	"The bits of a value, as an integer that is not negative. An error when I cannot hold the value."

	self subclassResponsibility
]

{ #category : 'converting' }
ORTBitsType >> decode: bytes count: aCount [

	^ (1 to: aCount) collect: [ :index | self valueOf: (self loadAt: index from: bytes) ] as: Array
]

{ #category : 'converting' }
ORTBitsType >> encode: aCollection [

	| bytes |
	bytes := ByteArray new: (self byteSizeFor: aCollection size).
	aCollection withIndexDo: [ :each :index | self store: (self bitsOf: each) at: index in: bytes ].
	^ bytes
]

{ #category : 'private' }
ORTBitsType >> loadAt: index from: bytes [

	| offset |
	bits = 8 ifTrue: [ ^ bytes at: index ].
	bits < 8 ifTrue: [ ^ self loadPackedAt: index from: bytes ].
	offset := index - 1 * (bits // 8).
	bits = 16 ifTrue: [ ^ bytes uint16AtOffset: offset ].
	bits = 32 ifTrue: [ ^ bytes uint32AtOffset: offset ].
	^ bytes uint64AtOffset: offset
]

{ #category : 'private' }
ORTBitsType >> loadPackedAt: index from: bytes [

	| position |
	position := index - 1 * bits.
	^ ((bytes at: position // 8 + 1) bitShift: (position \\ 8) negated) bitAnd: (1 bitShift: bits) - 1
]

{ #category : 'private' }
ORTBitsType >> store: anInteger at: index in: bytes [

	| offset |
	bits = 8 ifTrue: [ ^ bytes at: index put: anInteger ].
	bits < 8 ifTrue: [ ^ self storePacked: anInteger at: index in: bytes ].
	offset := index - 1 * (bits // 8).
	bits = 16 ifTrue: [ ^ bytes uint16AtOffset: offset put: anInteger ].
	bits = 32 ifTrue: [ ^ bytes uint32AtOffset: offset put: anInteger ].
	^ bytes uint64AtOffset: offset put: anInteger
]

{ #category : 'private' }
ORTBitsType >> storePacked: anInteger at: index in: bytes [

	| position byte |
	position := index - 1 * bits.
	byte := position // 8 + 1.
	bytes at: byte put: ((bytes at: byte) bitOr: (anInteger bitShift: position \\ 8))
]

{ #category : 'converting' }
ORTBitsType >> valueOf: anInteger [
	"The value that has these bits."

	self subclassResponsibility
]
