"
I am the type of strings. The library owns the memory of its strings, so their bytes are not in the tensor: they are given and read through functions of their own, all of them in one call. They are in UTF-8.

Example:

	(ORTTensor from: #( 'one' 'two' ) type: #string) values
"
Class {
	#name : 'ORTStringType',
	#superclass : 'ORTElementType',
	#category : 'ONNXRuntime-Tensors',
	#package : 'ONNXRuntime',
	#tag : 'Tensors'
}

{ #category : 'tensors' }
ORTStringType >> bytesOf: anAddress of: aRuntime [

	self refuseBytes
]

{ #category : 'converting' }
ORTStringType >> decode: bytes count: aCount [

	self refuseBytes
]

{ #category : 'converting' }
ORTStringType >> encode: aCollection [
	"The strings themselves: the library copies them, see #fill:with:of:."

	aCollection do: [ :each | (each isString and: [ self holds: each ]) ifFalse: [ self refuse: each ] ].
	^ aCollection asArray
]

{ #category : 'tensors' }
ORTStringType >> fill: anAddress with: strings of: aRuntime [

	strings ifEmpty: [ ^ self ].
	aRuntime withCStrings: strings do: [ :pointers |
			aRuntime call: 'FillStringTensor' with: {
					anAddress.
					pointers.
					strings size } ]
]

{ #category : 'private' }
ORTStringType >> holds: aString [
	"The library takes strings that a null character ends. UTF-8 has no surrogates and nothing after 16r10FFFF, although a Pharo character can be one of these."

	(aString includes: Character null) ifTrue: [ ^ false ].
	^ aString isByteString or: [
		  aString noneSatisfy: [ :each | (each codePoint between: 16rD800 and: 16rDFFF) or: [ each codePoint > 16r10FFFF ] ] ]
]

{ #category : 'private' }
ORTStringType >> refuseBytes [

	ORTUnsupportedTypeError signal: 'The strings of a tensor are not in its memory: use its values, not its bytes.'
]

{ #category : 'private' }
ORTStringType >> valuesDescription [

	^ 'strings that UTF-8 can hold, without a null character'
]

{ #category : 'tensors' }
ORTStringType >> valuesOf: anAddress count: aCount of: aRuntime [
	"The library copies all the strings one after the other, and says where each one begins."

	| size content offsets |
	aCount = 0 ifTrue: [ ^ #(  ) ].
	size := aRuntime sizeFrom: [ :out |
			        aRuntime call: 'GetStringTensorDataLength' with: {
					        anAddress.
					        out } ].
	content := ByteArray new: (size max: 1).
	offsets := ByteArray new: aCount * 8.
	aRuntime call: 'GetStringTensorContent' with: {
			anAddress.
			content.
			size.
			offsets.
			aCount }.
	^ (1 to: aCount)
		  collect: [ :index |
				  | start stop |
				  start := offsets uint64AtOffset: index - 1 << 3.
				  stop := index = aCount
					          ifTrue: [ size ]
					          ifFalse: [ offsets uint64AtOffset: index << 3 ].
				  ORTInvalidStringError decode: (content copyFrom: start + 1 to: stop) called: 'The string ' , index printString ]
		  as: Array
]
