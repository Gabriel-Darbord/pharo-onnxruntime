"
I am one of the two types that the processor computes with: #float, of 32 bits, and #double, of 64 bits, which is what a Pharo Float is. I take every number, and round it to the nearest value that I hold. A finite number that would become infinite is an error.

Example:

	(ORTElementType named: #float) encode: { 1. (1 / 3). Float nan }
"
Class {
	#name : 'ORTFloatType',
	#superclass : 'ORTElementType',
	#category : 'ONNXRuntime-Tensors',
	#package : 'ONNXRuntime',
	#tag : 'Tensors'
}

{ #category : 'converting' }
ORTFloatType >> decode: bytes count: aCount [

	^ bits = 32
		  ifTrue: [ (0 to: aCount - 1) collect: [ :index | bytes float32AtOffset: index << 2 ] as: Array ]
		  ifFalse: [ (0 to: aCount - 1) collect: [ :index | bytes float64AtOffset: index << 3 ] as: Array ]
]

{ #category : 'converting' }
ORTFloatType >> encode: aCollection [

	| bytes |
	bytes := ByteArray new: (self byteSizeFor: aCollection size).
	bits = 32
		ifTrue: [ aCollection withIndexDo: [ :each :index | bytes float32AtOffset: index - 1 << 2 put: (self floatFrom: each) ] ]
		ifFalse: [ aCollection withIndexDo: [ :each :index | bytes float64AtOffset: index - 1 << 3 put: (self floatFrom: each) ] ].
	^ bytes
]

{ #category : 'private' }
ORTFloatType >> floatFrom: aValue [
	"From 2^128 - 2^103 on, a number rounds to infinity in 32 bits."

	| float |
	aValue isNumber ifFalse: [ self refuse: aValue ].
	float := bits = 32
		         ifTrue: [ self floatToRoundFrom: aValue ]
		         ifFalse: [ aValue asFloat ].
	float isFinite
		ifTrue: [ (bits = 32 and: [ float abs >= 3.4028235677973366e38 ]) ifTrue: [ self refuse: aValue ] ]
		ifFalse: [ aValue isFloat ifFalse: [ self refuse: aValue ] ].
	^ float
]

{ #category : 'private' }
ORTFloatType >> valuesDescription [

	^ bits = 32
		  ifTrue: [ 'numbers up to about 3.4e38' ]
		  ifFalse: [ 'numbers up to about 1.8e308' ]
]
