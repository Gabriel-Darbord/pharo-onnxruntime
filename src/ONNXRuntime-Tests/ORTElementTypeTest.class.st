"
I check how each element type turns values into bytes and back, without the library.
"
Class {
	#name : 'ORTElementTypeTest',
	#superclass : 'TestCase',
	#category : 'ONNXRuntime-Tests-Tensors',
	#package : 'ONNXRuntime-Tests',
	#tag : 'Tensors'
}

{ #category : 'asserting' }
ORTElementTypeTest >> assert: aSymbol holds: values [

	| type found |
	type := ORTElementType named: aSymbol asSymbol.
	found := type decode: (type encode: values) count: values size.
	"The printed form tells a negative zero, and a NaN equals itself."
	self assert: (found collect: [ :each | each printString ]) equals: (values collect: [ :each | each printString ])
]

{ #category : 'asserting' }
ORTElementTypeTest >> assert: aSymbol refuses: aValue [

	self
		should: [ (ORTElementType named: aSymbol asSymbol) encode: { aValue } ]
		raise: ORTInvalidTensorError
		whoseDescriptionIncludes: aSymbol
		description: 'It names the type'
]

{ #category : 'private' }
ORTElementTypeTest >> smallFloatTypes [

	^ #( #float16 #bfloat16 #float8e4m3fn #float8e4m3fnuz #float8e5m2 #float8e5m2fnuz #float4e2m1 #float8e8m0 ) collect: [ :each |
		  ORTElementType named: each ]
]

{ #category : 'tests' }
ORTElementTypeTest >> testBooleans [

	self assert: ((ORTElementType named: #bool) encode: #( true false )) equals: #[ 1 0 ].
	self assert: ((ORTElementType named: #bool) decode: #[ 0 1 2 ] count: 3) equals: #( false true true ).
	{ 1. nil. 'true' } do: [ :value | self assert: #bool refuses: value ]
]

{ #category : 'tests - floats' }
ORTElementTypeTest >> testEverySmallFloatComesBack [
	"Decode all the bits that a type has, encode the values, and find the same bits. NaN has several."

	self smallFloatTypes do: [ :type |
			0 to: (1 bitShift: type bits) - 1 do: [ :bits |
					| value |
					value := type valueOf: bits.
					value isNaN
						ifTrue: [ self assert: (type valueOf: (type bitsOf: value)) isNaN ]
						ifFalse: [ self assert: (type bitsOf: value) equals: bits ] ] ]
]

{ #category : 'tests' }
ORTElementTypeTest >> testEveryTypeOfTheHeaderIsKnown [
	"All but these: the runtime makes no tensor of them."

	| missing |
	missing := (ORTApiDeclarations valuesOf: 'ONNXTensorElementDataType') values
		           reject: [ :code | ORTElementType types anySatisfy: [ :type | type code = code ] ]
		           thenCollect: [ :code | ORTElementType nameOfCode: code ].
	self assertCollection: missing hasSameElements: #( #undefined #complex64 #complex128 #float6e2m3 #float6e3m2 )
]

{ #category : 'tests - floats' }
ORTElementTypeTest >> testExactNumbersAreRoundedOnce [
	"Each number is so near to the middle between two values that the nearest Float is that middle. The number itself is on one side of it."

	| little |
	little := 2 raisedTo: -60.
	{
		{ #float. 24 }.
		{ #float16. 11 }.
		{ #bfloat16. 8 }.
		{ #float8e4m3fn. 4 }.
		{ #float8e5m2. 3 }.
		{ #float4e2m1. 2 } } do: [ :each |
			| type half next |
			type := ORTElementType named: each first.
			half := 2 raisedTo: each second negated.
			next := (1 + (2 * half)) asFloat.
			self
				assert: (type
						 decode: (type encode: {
									  (1 + half + little).
									  (1 + half).
									  (1 + half - little).
									  (1 + half + little) negated.
									  (1 + half - little) negated })
						 count: 5)
				equals: {
						next.
						1.0.
						1.0.
						next negated.
						-1.0 } ].
	"An integer, and the limits."
	self
		assert: ((ORTElementType named: #float)
				 decode: ((ORTElementType named: #float) encode: { ((2 raisedTo: 60) + (2 raisedTo: 36) + 1) })
				 count: 1)
		equals: { ((2 raisedTo: 60) + (2 raisedTo: 37)) asFloat }.
	self assert: ((ORTElementType named: #float16) bitsOf: 65520 - little) equals: ((ORTElementType named: #float16) bitsOf: 65504).
	self assert: #float refuses: (2 raisedTo: 128) - (2 raisedTo: 103).
	self
		assert: ((ORTElementType named: #float)
				 decode: ((ORTElementType named: #float) encode: { ((2 raisedTo: 128) - (2 raisedTo: 103) - 1) })
				 count: 1)
		equals: { ((2 raisedTo: 128) - (2 raisedTo: 104)) asFloat }
]

{ #category : 'tests - floats' }
ORTElementTypeTest >> testFloatBytes [

	self assert: ((ORTElementType named: #float) encode: #( 1 -2 )) equals: #[ 0 0 128 63 0 0 0 192 ].
	self assert: ((ORTElementType named: #double) encode: #( 1 )) equals: #[ 0 0 0 0 0 0 240 63 ]
]

{ #category : 'tests - floats' }
ORTElementTypeTest >> testFloatOverflow [

	| type largest |
	type := ORTElementType named: #float.
	largest := (2 raisedTo: 128) - (2 raisedTo: 104).
	self assert: (type decode: (type encode: { largest }) count: 1) first equals: largest asFloat.
	"Just below the middle between the largest value and the next power of two, a number still rounds down."
	self
		assert: (type decode: (type encode: { ((2 raisedTo: 128) - (2 raisedTo: 103)) asFloat predecessor }) count: 1) first
		equals: largest asFloat.
	self assert: #float refuses: (2 raisedTo: 128) - (2 raisedTo: 103).
	self assert: #float refuses: Float fmax.
	self assert: #double refuses: (2 raisedTo: 2000)
]

{ #category : 'tests - floats' }
ORTElementTypeTest >> testFloatsTakeEveryNumber [

	#( #double #float #float16 ) do: [ :type |
			self assert: type holds: {
					0.5.
					-0.0.
					Float infinity.
					Float negativeInfinity.
					Float nan }.
			self
				assert: ((ORTElementType named: type)
						 decode: ((ORTElementType named: type) encode: {
									  2.
									  (1 / 4).
									  0.25s2 })
						 count: 3)
				equals: #( 2.0 0.25 0.25 ).
			self assert: type refuses: nil.
			self assert: type refuses: true.
			self assert: type refuses: '1' ]
]

{ #category : 'tests - integers' }
ORTElementTypeTest >> testIntegersKeepTheirLimits [

	#( 2 4 8 16 32 64 ) do: [ :size |
			self assert: #int , size asString holds: {
					(2 raisedTo: size - 1) negated.
					-1.
					0.
					1.
					((2 raisedTo: size - 1) - 1) }.
			self assert: #uint , size asString holds: {
					0.
					1.
					(2 raisedTo: size - 1).
					((2 raisedTo: size) - 1) } ]
]

{ #category : 'tests - integers' }
ORTElementTypeTest >> testIntegersOnly [

	{
		1.0.
		(1 / 2).
		nil.
		true.
		$a.
		'1' } do: [ :value | self assert: #int32 refuses: value ]
]

{ #category : 'tests - integers' }
ORTElementTypeTest >> testIntegersOutOfRange [

	#( 2 4 8 16 32 64 ) do: [ :size |
			self assert: #int , size asString refuses: (2 raisedTo: size - 1).
			self assert: #int , size asString refuses: (2 raisedTo: size - 1) negated - 1.
			self assert: #uint , size asString refuses: (2 raisedTo: size).
			self assert: #uint , size asString refuses: -1 ]
]

{ #category : 'tests - floats' }
ORTElementTypeTest >> testLargestSmallFloats [
	"The values are those of the specification of each type."

	{
		(#float16 -> 65504).
		(#bfloat16 -> (255 * (2 raisedTo: 120))).
		(#float8e4m3fn -> 448).
		(#float8e4m3fnuz -> 240).
		(#float8e5m2 -> 57344).
		(#float8e5m2fnuz -> 57344).
		(#float4e2m1 -> 6) } do: [ :each |
			self assert: each key holds: {
					each value asFloat.
					each value asFloat negated }.
			self assert: each key refuses: each value * 5 / 4 ]
]

{ #category : 'tests - floats' }
ORTElementTypeTest >> testPowersOfTwo [

	| type |
	type := ORTElementType named: #float8e8m0.
	self assert: (type encode: #( 1 2 0.5 )) equals: #[ 127 128 126 ].
	self assert: (type bitsOf: (1.0 timesTwoPower: -127)) equals: 0.
	self assert: (type valueOf: 255) isNaN.
	{
		0.
		-1.
		3.
		(2 raisedTo: 128).
		Float infinity.
		nil } do: [ :value | self assert: #float8e8m0 refuses: value ]
]

{ #category : 'tests - floats' }
ORTElementTypeTest >> testSmallFloatsRoundToTheNearestEvenValue [

	| type |
	type := ORTElementType named: #float16.
	"The step after 2048 is 2, and the smallest step is 2^-24."
	self assert: (type decode: (type encode: #( 2049 2051 2049.5 65519 )) count: 4) equals: #( 2048.0 2052.0 2050.0 65504.0 ).
	self assert: (type bitsOf: (1.0 timesTwoPower: -24)) equals: 1.
	self assert: (type bitsOf: (1.0 timesTwoPower: -25)) equals: 0.
	self assert: (type bitsOf: (3.0 timesTwoPower: -25)) equals: 2.
	self assert: #float16 refuses: 65520
]

{ #category : 'tests - floats' }
ORTElementTypeTest >> testSmallFloatsWithoutSomeValues [

	#( #float8e4m3fn #float8e4m3fnuz #float8e5m2fnuz #float4e2m1 ) do: [ :type | self assert: type refuses: Float infinity ].
	self assert: #float4e2m1 refuses: Float nan.
	#( #float8e4m3fnuz #float8e5m2fnuz ) do: [ :type |
			self assert: ((ORTElementType named: type) bitsOf: -0.0) equals: 0.
			self assert: ((ORTElementType named: type) bitsOf: (-1.0 timesTwoPower: -100)) equals: 0.
			self assert: ((ORTElementType named: type) bitsOf: Float nan) equals: 128 ]
]

{ #category : 'tests - integers' }
ORTElementTypeTest >> testSmallIntegersShareAByte [

	self assert: ((ORTElementType named: #int4) encode: #( 1 -2 7 )) equals: #[ 16rE1 16r07 ].
	self assert: ((ORTElementType named: #uint2) encode: #( 1 2 3 0 2 )) equals: #[ 2r00111001 2r10 ].
	self assert: ((ORTElementType named: #uint2) decode: #[ 2r00111001 2r10 ] count: 5) equals: #( 1 2 3 0 2 )
]

{ #category : 'tests' }
ORTElementTypeTest >> testStrings [
	"A Pharo string can hold characters that UTF-8 does not have."

	{
		1.
		nil.
		('a' , Character null asString).
		(Character codePoint: 16rD800) asString.
		(Character codePoint: 16rDFFF) asString.
		(Character codePoint: 16r110000) asString } do: [ :value | self assert: #string refuses: value ].
	#( 16rD7FF 16rE000 16r10FFFF ) do: [ :each | (ORTElementType named: #string) check: (Character codePoint: each) asString ]
]

{ #category : 'tests' }
ORTElementTypeTest >> testStringsAreReadExactly [
	"The first and the last character of each size in UTF-8, those around the surrogates, and the mark of the byte order, which Zinc drops."

	#( 16r1 16r7F 16r80 16r7FF 16r800 16rD7FF 16rE000 16rFEFE 16rFEFF 16rFF00 16rFFFF 16r10000 16r10FFFF ) do: [ :codePoint |
			| character |
			character := (Character codePoint: codePoint) asString.
			{
				character.
				(character , 'a').
				('a' , character).
				('a' , character , character , 'b') } do: [ :string |
				self assert: (ORTInvalidStringError decode: string utf8Encoded) equals: string ] ]
]

{ #category : 'tests' }
ORTElementTypeTest >> testStringsThatAreNotInUTF8 [
	"A wrong byte, one that is missing beside a mark of the byte order, a surrogate, and characters in more bytes than they need: Zinc takes the last one."

	#( #[ 255 ] #[ 97 195 ] #[ 225 239 187 191 ] #[ 239 187 191 128 ] #[ 239 187 ] #[ 237 160 128 ] #[ 192 128 ] #[ 240 143 191 191 ] )
		do: [ :bytes |
				self
					should: [ ORTInvalidStringError decode: bytes ]
					raise: ORTInvalidStringError
					withExceptionDo: [ :error | self assert: error bytes equals: bytes ] ]
]

{ #category : 'tests' }
ORTElementTypeTest >> testUnknownTypes [

	self should: [ ORTElementType named: #float128 ] raise: ORTUnsupportedTypeError.
	self
		should: [ ORTElementType code: 14 ]
		raise: ORTUnsupportedTypeError
		whoseDescriptionIncludes: 'complex64'
		description: 'It names the type'.
	self should: [ ORTElementType code: 1000 ] raise: ORTUnsupportedTypeError
]
