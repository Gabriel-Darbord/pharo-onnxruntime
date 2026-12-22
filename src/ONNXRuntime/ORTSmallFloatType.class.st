"
I am a floating-point type of 4 to 16 bits. A sign, an exponent and a mantissa follow each other in the bits, as in the larger types. The smallest types give up some values: infinity, NaN or the negative zero.

I take every number, and round it to the nearest value that I hold, to the even one when two are as near. A finite number beyond my largest value is an error, and so is an infinity or a NaN that I do not have.

Example:

	(ORTElementType named: #float16) encode: #( 65504 ).
	(ORTElementType named: #float16) encode: #( 65520 ). ""an ORTInvalidTensorError""

Instance variables:
- exponentBits, mantissaBits: how many bits each one takes
- bias: what is subtracted from the exponent in the bits
- largest: the bits of my largest finite value
- nan: the bits of NaN, or nil
- infinity: the bits of infinity, or nil
- hasNegativeZero: whether zero has a sign
"
Class {
	#name : 'ORTSmallFloatType',
	#superclass : 'ORTBitsType',
	#instVars : [
		'exponentBits',
		'mantissaBits',
		'bias',
		'largest',
		'nan',
		'infinity',
		'hasNegativeZero'
	],
	#category : 'ONNXRuntime-Tensors',
	#package : 'ONNXRuntime',
	#tag : 'Tensors'
}

{ #category : 'private' }
ORTSmallFloatType class >> createTypes [
	"The header also has #float6e2m3 and #float6e3m2, but the runtime makes no tensor of them."

	^ {
		  (self name: #float16 exponent: 5 mantissa: 10) beLikeLargeTypes.
		  (self name: #bfloat16 exponent: 8 mantissa: 7) beLikeLargeTypes.
		  ((self name: #float8e4m3fn exponent: 4 mantissa: 3) largest: 16r7E nan: 16r7F).
		  (self name: #float8e4m3fnuz exponent: 4 mantissa: 3) beWithoutNegativeZero.
		  (self name: #float8e5m2 exponent: 5 mantissa: 2) beLikeLargeTypes.
		  (self name: #float8e5m2fnuz exponent: 5 mantissa: 2) beWithoutNegativeZero.
		  ((self name: #float4e2m1 exponent: 2 mantissa: 1) largest: 16r7 nan: nil) }
]

{ #category : 'private' }
ORTSmallFloatType class >> name: aSymbol exponent: anExponentSize mantissa: aMantissaSize [

	^ (self name: aSymbol bits: 1 + anExponentSize + aMantissaSize)
		  exponentBits: anExponentSize mantissaBits: aMantissaSize;
		  yourself
]

{ #category : 'initialization' }
ORTSmallFloatType >> beLikeLargeTypes [
	"The largest exponent is for infinity and NaN, as the standard IEEE 754 says."

	infinity := (1 bitShift: exponentBits) - 1 bitShift: mantissaBits.
	largest := infinity - 1.
	nan := infinity + (1 bitShift: mantissaBits - 1)
]

{ #category : 'initialization' }
ORTSmallFloatType >> beWithoutNegativeZero [
	"The bits of the negative zero are those of NaN, and the exponents go down by one more."

	bias := bias + 1.
	hasNegativeZero := false.
	self largest: self signBit - 1 nan: self signBit
]

{ #category : 'converting' }
ORTSmallFloatType >> bitsOf: aValue [

	| float magnitude |
	aValue isNumber ifFalse: [ self refuse: aValue ].
	float := self floatToRoundFrom: aValue.
	float isNaN ifTrue: [ ^ nan ifNil: [ self refuse: aValue ] ].
	float isFinite ifFalse: [ ^ self infinityFrom: aValue ].
	magnitude := self magnitudeOf: float abs.
	magnitude > largest ifTrue: [ self refuse: aValue ].
	^ (float signBit = 0 or: [ magnitude = 0 and: [ hasNegativeZero not ] ])
		  ifTrue: [ magnitude ]
		  ifFalse: [ magnitude + self signBit ]
]

{ #category : 'initialization' }
ORTSmallFloatType >> exponentBits: anExponentSize mantissaBits: aMantissaSize [

	exponentBits := anExponentSize.
	mantissaBits := aMantissaSize.
	bias := (1 bitShift: exponentBits - 1) - 1.
	hasNegativeZero := true
]

{ #category : 'private' }
ORTSmallFloatType >> finiteValueOf: aMagnitude [
	"The leading 1 of the mantissa is not written, except in the smallest exponent, where it is 0."

	| exponent mantissa |
	exponent := aMagnitude bitShift: mantissaBits negated.
	mantissa := aMagnitude bitAnd: (1 bitShift: mantissaBits) - 1.
	exponent > 0 ifTrue: [ mantissa := mantissa + (1 bitShift: mantissaBits) ].
	^ mantissa asFloat timesTwoPower: (exponent max: 1) - bias - mantissaBits
]

{ #category : 'private' }
ORTSmallFloatType >> infinityFrom: aValue [
	"The value may also be an integer too large for a Float."

	(infinity isNotNil and: [ aValue isFloat ]) ifFalse: [ self refuse: aValue ].
	^ aValue > 0
		  ifTrue: [ infinity ]
		  ifFalse: [ infinity + self signBit ]
]

{ #category : 'initialization' }
ORTSmallFloatType >> largest: aLargest nan: aCode [

	largest := aLargest.
	nan := aCode
]

{ #category : 'private' }
ORTSmallFloatType >> magnitudeOf: aFloat [
	"The bits without the sign of a finite number that is not negative. The mantissa may round up to the next exponent: then the sum gives the right bits too."

	| exponent mantissa floor rest |
	aFloat = 0.0 ifTrue: [ ^ 0 ].
	exponent := aFloat exponent max: 1 - bias.
	mantissa := aFloat timesTwoPower: mantissaBits - exponent.
	floor := mantissa truncated.
	rest := mantissa - floor.
	(rest > 0.5 or: [ rest = 0.5 and: [ floor odd ] ]) ifTrue: [ floor := floor + 1 ].
	^ (exponent - 1 + bias bitShift: mantissaBits) + floor
]

{ #category : 'private' }
ORTSmallFloatType >> signBit [

	^ 1 bitShift: exponentBits + mantissaBits
]

{ #category : 'converting' }
ORTSmallFloatType >> valueOf: anInteger [

	| magnitude value |
	magnitude := anInteger bitAnd: self signBit - 1.
	(anInteger = nan or: [ magnitude = nan ]) ifTrue: [ ^ Float nan ].
	value := (infinity isNotNil and: [ magnitude >= infinity ])
		         ifTrue: [
				         magnitude = infinity
					         ifTrue: [ Float infinity ]
					         ifFalse: [ Float nan ] ]
		         ifFalse: [ self finiteValueOf: magnitude ].
	^ (anInteger bitAnd: self signBit) = 0
		  ifTrue: [ value ]
		  ifFalse: [ value negated ]
]

{ #category : 'private' }
ORTSmallFloatType >> valuesDescription [

	^ 'numbers up to {1}{2}{3}' format: {
			  (self valueOf: largest) printString.
			  (infinity ifNil: [ ', no infinity' ] ifNotNil: [ ', infinity' ]).
			  (nan ifNil: [ ', no NaN' ] ifNotNil: [ ', NaN' ]) }
]
