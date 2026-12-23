"
I am the type of the elements of a tensor. I turn Pharo objects into the bytes of the C API and back. A value that I cannot hold is an ORTInvalidTensorError: I never cut it to fit. A number between two values that I can hold becomes the nearest of them.

My name is the one of ONNX in lowercase, such as #float, #int64, #bool or #string.

Example:

	(ORTElementType named: #int16) encode: #( 1 -2 ).                ""#[1 0 254 255]""
	(ORTElementType named: #float16) decode: #[ 0 60 ] count: 1.    ""#(1.0)""

Instance variables:
- name: my name
- code: my number in the C API
- bits: how many bits an element takes. Elements of 2 and 4 bits share a byte, the first one in the low bits
"
Class {
	#name : 'ORTElementType',
	#superclass : 'Object',
	#instVars : [
		'name',
		'code',
		'bits'
	],
	#classInstVars : [
		'types'
	],
	#category : 'ONNXRuntime-Tensors',
	#package : 'ONNXRuntime',
	#tag : 'Tensors'
}

{ #category : 'accessing' }
ORTElementType class >> code: anInteger [
	"The type with this number in the C API."

	^ self types
		  detect: [ :each | each code = anInteger ]
		  ifNone: [ ORTUnsupportedTypeError signal: ('The element type {1} is not supported.' format: { (self nameOfCode: anInteger) }) ]
]

{ #category : 'private' }
ORTElementType class >> constantPrefix [

	^ 'ONNX_TENSOR_ELEMENT_DATA_TYPE_'
]

{ #category : 'private' }
ORTElementType class >> createTypes [

	^ Array streamContents: [ :stream |
			  stream
				  nextPut: (ORTFloatType name: #float bits: 32);
				  nextPut: (ORTFloatType name: #double bits: 64);
				  nextPutAll: ORTSmallFloatType createTypes;
				  nextPut: (ORTPowerOfTwoType name: #float8e8m0 bits: 8);
				  nextPutAll: ORTIntegerType createTypes;
				  nextPut: (ORTBooleanType name: #bool bits: 8);
				  nextPut: (ORTStringType name: #string bits: 0) ]
]

{ #category : 'instance creation' }
ORTElementType class >> name: aSymbol bits: anInteger [

	^ self new
		  name: aSymbol
		  code: (ORTApiDeclarations valueOf: self constantPrefix , aSymbol asUppercase in: 'ONNXTensorElementDataType')
		  bits: anInteger;
		  yourself
]

{ #category : 'accessing' }
ORTElementType class >> nameOfCode: anInteger [
	"The name in lowercase of any type of the C API, supported or not."

	| constant |
	constant := ORTApiDeclarations nameOf: anInteger in: 'ONNXTensorElementDataType'.
	^ constant
		  ifNil: [ 'number {1}' format: { anInteger } ]
		  ifNotNil: [ (constant withoutPrefix: self constantPrefix) asLowercase asSymbol ]
]

{ #category : 'accessing' }
ORTElementType class >> named: aSymbol [

	^ self types detect: [ :each | each name = aSymbol ] ifNone: [
			  ORTUnsupportedTypeError signal: ('There is no element type {1}. The types are: {2}.' format: {
						   aSymbol printString.
						   (', ' join: (self types collect: [ :each | each name ])) }) ]
]

{ #category : 'class initialization' }
ORTElementType class >> reset [

	types := nil
]

{ #category : 'accessing' }
ORTElementType class >> types [

	^ types ifNil: [ types := self createTypes ]
]

{ #category : 'accessing' }
ORTElementType >> bits [

	^ bits
]

{ #category : 'accessing' }
ORTElementType >> byteSizeFor: aCount [
	"How many bytes that many elements take."

	^ aCount * bits + 7 // 8
]

{ #category : 'tensors' }
ORTElementType >> bytesOf: anAddress of: aRuntime [
	"A copy of the bytes of the native tensor at the address."

	| bytes |
	bytes := ByteArray new: (aRuntime sizeFrom: [ :out |
				          aRuntime call: 'GetTensorSizeInBytes' with: {
						          anAddress.
						          out } ]).
	bytes ifEmpty: [ ^ bytes ].
	LibC memCopy: (self dataOf: anAddress of: aRuntime) to: bytes tfPointerAddress size: bytes size.
	^ bytes
]

{ #category : 'converting' }
ORTElementType >> check: aValue [
	"Signal an error when I cannot hold this value."

	self encode: { aValue }
]

{ #category : 'accessing' }
ORTElementType >> code [

	^ code
]

{ #category : 'private' }
ORTElementType >> dataOf: anAddress of: aRuntime [

	^ aRuntime addressFrom: [ :out |
			  aRuntime call: 'GetTensorMutableData' with: {
					  anAddress.
					  out } ]
]

{ #category : 'converting' }
ORTElementType >> decode: bytes count: aCount [
	"The elements that the bytes hold."

	self subclassResponsibility
]

{ #category : 'converting' }
ORTElementType >> encode: aCollection [
	"The elements as the C API wants them, for #fill:with:of:. An error when I cannot hold one of them."

	self subclassResponsibility
]

{ #category : 'tensors' }
ORTElementType >> fill: anAddress with: bytes of: aRuntime [
	"Copy what #encode: answered into the native tensor at the address, all at once, and never more than it holds."

	| size |
	size := aRuntime sizeFrom: [ :out |
			        aRuntime call: 'GetTensorSizeInBytes' with: {
					        anAddress.
					        out } ].
	size = bytes size ifFalse: [
			ORTInvalidTensorError signal: ('The tensor takes {1} bytes, not {2}.' format: {
						 size.
						 bytes size }) ].
	size = 0 ifTrue: [ ^ self ].
	LibC memCopy: bytes tfPointerAddress to: (self dataOf: anAddress of: aRuntime) size: size
]

{ #category : 'private' }
ORTElementType >> floatToRoundFrom: aNumber [
	"A Float that rounds to a shorter type as the exact number does. The Float nearest to a number may be in the middle between two shorter values when the number itself is not. A Float whose last bit is 1 is never there, so I take the neighbour that has one."

	| float exact |
	float := aNumber asFloat.
	(aNumber isFloat or: [ float isFinite not or: [ float asIEEE64BitWord odd ] ]) ifTrue: [ ^ float ].
	exact := float asTrueFraction.
	exact = aNumber ifTrue: [ ^ float ].
	^ exact < aNumber
		  ifTrue: [ float successor ]
		  ifFalse: [ float predecessor ]
]

{ #category : 'accessing' }
ORTElementType >> name [

	^ name
]

{ #category : 'initialization' }
ORTElementType >> name: aSymbol code: aCode bits: anInteger [

	name := aSymbol.
	code := aCode.
	bits := anInteger
]

{ #category : 'printing' }
ORTElementType >> printOn: aStream [

	super printOn: aStream.
	aStream
		nextPut: $(;
		print: name;
		nextPut: $)
]

{ #category : 'private' }
ORTElementType >> refuse: aValue [

	ORTInvalidTensorError signal: ('{1} does not fit in the element type {2}: it takes {3}.' format: {
				 (aValue printStringLimitedTo: 100).
				 name.
				 self valuesDescription })
]

{ #category : 'private' }
ORTElementType >> valuesDescription [
	"What I take, for my errors."

	self subclassResponsibility
]

{ #category : 'tensors' }
ORTElementType >> valuesOf: anAddress count: aCount of: aRuntime [

	^ self decode: (self bytesOf: anAddress of: aRuntime) count: aCount
]
