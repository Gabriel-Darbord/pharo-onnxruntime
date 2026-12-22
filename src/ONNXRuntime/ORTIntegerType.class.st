"
I am an integer type of 2 to 64 bits, signed or not. I take integers only: 1.0 is an error, and so is an integer out of my range.

Example:

	(ORTElementType named: #uint8) encode: #( 256 ). ""an ORTInvalidTensorError""

Instance variables:
- minimum: the smallest integer that I hold
- maximum: the largest one
"
Class {
	#name : 'ORTIntegerType',
	#superclass : 'ORTBitsType',
	#instVars : [
		'minimum',
		'maximum'
	],
	#category : 'ONNXRuntime-Tensors',
	#package : 'ONNXRuntime',
	#tag : 'Tensors'
}

{ #category : 'private' }
ORTIntegerType class >> createTypes [

	^ Array streamContents: [ :stream |
			  #( 2 4 8 16 32 64 ) do: [ :size |
					  stream
						  nextPut: ((self name: (#int , size asString) asSymbol bits: size)
								   minimum: (1 bitShift: size - 1) negated maximum: (1 bitShift: size - 1) - 1;
								   yourself);
						  nextPut: ((self name: (#uint , size asString) asSymbol bits: size)
								   minimum: 0 maximum: (1 bitShift: size) - 1;
								   yourself) ] ]
]

{ #category : 'converting' }
ORTIntegerType >> bitsOf: aValue [

	(aValue isInteger and: [ aValue between: minimum and: maximum ]) ifFalse: [ self refuse: aValue ].
	^ aValue < 0
		  ifTrue: [ (1 bitShift: bits) + aValue ]
		  ifFalse: [ aValue ]
]

{ #category : 'accessing' }
ORTIntegerType >> maximum [

	^ maximum
]

{ #category : 'accessing' }
ORTIntegerType >> minimum [

	^ minimum
]

{ #category : 'initialization' }
ORTIntegerType >> minimum: aMinimum maximum: aMaximum [

	minimum := aMinimum.
	maximum := aMaximum
]

{ #category : 'converting' }
ORTIntegerType >> valueOf: anInteger [

	^ anInteger > maximum
		  ifTrue: [ anInteger - (1 bitShift: bits) ]
		  ifFalse: [ anInteger ]
]

{ #category : 'private' }
ORTIntegerType >> valuesDescription [

	^ 'integers from {1} to {2}' format: {
			  minimum.
			  maximum }
]
