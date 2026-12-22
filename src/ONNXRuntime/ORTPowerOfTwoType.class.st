"
I am #float8e8m0: a byte that holds only an exponent, for scales. My values are the powers of two from 2^-127 to 2^127, and NaN. There is no rounding: another number is an error.

Example:

	(ORTElementType named: #float8e8m0) decode: #[ 127 128 ] count: 2. ""#(1.0 2.0)""
"
Class {
	#name : 'ORTPowerOfTwoType',
	#superclass : 'ORTBitsType',
	#category : 'ONNXRuntime-Tensors',
	#package : 'ONNXRuntime',
	#tag : 'Tensors'
}

{ #category : 'converting' }
ORTPowerOfTwoType >> bitsOf: aValue [

	| float |
	aValue isNumber ifFalse: [ self refuse: aValue ].
	float := aValue asFloat.
	float isNaN ifTrue: [ ^ 255 ].
	(float > 0 and: [
		 float isFinite and: [ float = aValue and: [ float significand = 1.0 and: [ float exponent between: -127 and: 127 ] ] ] ])
		ifFalse: [ self refuse: aValue ].
	^ float exponent + 127
]

{ #category : 'converting' }
ORTPowerOfTwoType >> valueOf: anInteger [

	^ anInteger = 255
		  ifTrue: [ Float nan ]
		  ifFalse: [ 1.0 timesTwoPower: anInteger - 127 ]
]

{ #category : 'private' }
ORTPowerOfTwoType >> valuesDescription [

	^ 'powers of two from 2^-127 to 2^127, and NaN'
]
