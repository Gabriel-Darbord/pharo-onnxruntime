"
I check the tensors in the memory of the library: what goes in comes out, for each element type.
"
Class {
	#name : 'ORTTensorTest',
	#superclass : 'ORTTestCase',
	#category : 'ONNXRuntime-Tests-Tensors',
	#package : 'ONNXRuntime-Tests',
	#tag : 'Tensors'
}

{ #category : 'running' }
ORTTensorTest >> setUp [

	super setUp.
	self needLibrary
]

{ #category : 'tests' }
ORTTensorTest >> testArraysOfDifferentSizes [

	#( #( #( 1 2 ) #( 3 ) ) #( #( 1 ) 2 ) #( 1 #( 2 ) ) #( #(  ) #( 1 ) ) ) do: [ :arrays |
		self should: [ ORTTensor from: arrays type: #float ] raise: ORTInvalidTensorError ]
]

{ #category : 'tests' }
ORTTensorTest >> testBytes [

	(ORTTensor fromBytes: #[ 1 0 255 255 ] shape: #( 2 1 ) type: #int16) closeAfter: [ :tensor |
			self assert: tensor values equals: #( 1 -1 ).
			self assert: tensor bytes equals: #[ 1 0 255 255 ] ]
]

{ #category : 'tests' }
ORTTensorTest >> testBytesThatAreNoByteArray [
	"Each of them would be read where its elements are not: the null address would end the VM."

	{
		(WordArray new: 4 withAll: 7).
		(Array new: 4 withAll: 7).
		(OrderedCollection new: 4 withAll: 7).
		'abcd'.
		nil } do: [ :bytes |
			self
				should: [ ORTTensor fromBytes: bytes shape: #( 4 ) type: #uint8 ]
				raise: ORTInvalidTensorError
				whoseDescriptionIncludes: 'must be a ByteArray'
				description: 'It says what is needed' ].
	self
		should: [ ORTTensor fromBytes: ExternalAddress null shape: { ExternalAddress wordSize } type: #uint8 ]
		raise: ORTInvalidTensorError
]

{ #category : 'tests' }
ORTTensorTest >> testElementsWithoutAnOrder [

	{
		#( 1 2 ) asSet.
		{ (1 -> 2) } asDictionary.
		'ab'.
		3.
		nil } do: [ :elements |
			self should: [ ORTTensor fromArray: elements shape: #( 2 ) type: #int32 ] raise: ORTInvalidTensorError.
			self should: [ ORTTensor fromArray: elements shape: #( 0 ) type: #int32 ] raise: ORTInvalidTensorError ].
	self should: [ ORTTensor from: #( 1 2 ) asSet type: #int32 ] raise: ORTInvalidTensorError.
	self should: [ ORTTensor fromArray: #( 1 2 ) shape: #( 2 1 ) asSet type: #int32 ] raise: ORTInvalidTensorError
]

{ #category : 'tests' }
ORTTensorTest >> testEmptyTensors [

	#( #float #string #uint4 ) do: [ :type |
			#( #( 0 ) #( 2 0 ) #( 0 3 ) ) do: [ :shape |
					ORTTensor
						fromArray: #(  )
						shape: shape
						type: type
						do: [ :tensor |
								self assert: tensor shape equals: shape.
								self assertEmpty: tensor values.
								self assert: tensor asNestedArray size equals: shape first ] ] ]
]

{ #category : 'tests' }
ORTTensorTest >> testEveryElementType [

	ORTElementType types do: [ :type |
			| values |
			values := self valuesFor: type.
			ORTTensor from: values type: type name do: [ :tensor |
					self assert: tensor type equals: type name.
					self assert: tensor shape equals: { values size }.
					self assert: tensor values equals: values.
					self assert: (self typeInTheLibraryOf: tensor) equals: type name.
					type name = #string ifFalse: [ self assert: tensor bytes size equals: (type byteSizeFor: values size) ] ] ]
]

{ #category : 'tests' }
ORTTensorTest >> testManyElements [

	| values |
	values := (1 to: 100000) asArray.
	ORTTensor
		fromArray: values
		shape: #( 100 1000 )
		type: #int32
		do: [ :tensor | self assert: tensor values equals: values ]
]

{ #category : 'tests' }
ORTTensorTest >> testPrinting [

	| tensor |
	tensor := ORTTensor from: #( 1 2 ) type: #float.
	self assert: tensor printString equals: 'an ORTTensor(float #(2))'.
	tensor close.
	self assert: tensor printString equals: 'an ORTTensor(float #(2) closed)'
]

{ #category : 'tests' }
ORTTensorTest >> testShapeIsACopy [

	| shape |
	shape := Array with: 1 with: 2.
	ORTTensor
		fromArray: #( 1 2 )
		shape: shape
		type: #float
		do: [ :tensor |
				shape at: 2 put: 1000000.
				tensor shape at: 1 put: 1000000.
				self assert: tensor shape equals: #( 1 2 ).
				self assert: tensor values equals: #( 1.0 2.0 ) ]
]

{ #category : 'tests' }
ORTTensorTest >> testShapeOfNestedArrays [

	ORTTensor from: #( #( #( 1 2 3 ) #( 4 5 6 ) ) ) type: #int64 do: [ :tensor |
			self assert: tensor shape equals: #( 1 2 3 ).
			self assert: tensor size equals: 6.
			self assert: tensor values equals: #( 1 2 3 4 5 6 ).
			self assert: tensor asNestedArray equals: #( #( #( 1 2 3 ) #( 4 5 6 ) ) ) ]
]

{ #category : 'tests' }
ORTTensorTest >> testShapeThatDoesNotFit [

	self
		should: [ ORTTensor fromArray: #( 1 2 3 ) shape: #( 2 2 ) type: #float ]
		raise: ORTInvalidTensorError
		whoseDescriptionIncludes: 'needs 4 elements, not 3'
		description: 'It gives both sizes'.
	self
		should: [ ORTTensor fromBytes: #[ 1 2 3 ] shape: #( 1 ) type: #float ]
		raise: ORTInvalidTensorError
		whoseDescriptionIncludes: 'needs 4 bytes, not 3'
		description: 'It gives both sizes'.
	{
		#( -1 -1 ).
		#( 1.0 ).
		#( nil ).
		1.
		{ (2 raisedTo: 63) } } do: [ :shape |
		self should: [ ORTTensor fromArray: #( 1 ) shape: shape type: #float ] raise: ORTInvalidTensorError ]
]

{ #category : 'tests' }
ORTTensorTest >> testSingleValue [

	{
		(#double -> 2.5).
		(#string -> 'text').
		(#bool -> true) } do: [ :each |
			ORTTensor from: each value type: each key do: [ :tensor |
					self assertEmpty: tensor shape.
					self assert: tensor size equals: 1.
					self assert: tensor values equals: { each value }.
					self assert: tensor asNestedArray equals: each value ] ]
]

{ #category : 'tests' }
ORTTensorTest >> testStringsHaveNoBytes [

	ORTTensor from: #( 'a' ) type: #string do: [ :tensor | self should: [ tensor bytes ] raise: ORTUnsupportedTypeError ].
	self should: [ ORTTensor fromBytes: #[ 97 ] shape: #( 1 ) type: #string ] raise: ORTUnsupportedTypeError
]

{ #category : 'tests' }
ORTTensorTest >> testStringsInSeveralAlphabets [
	"Characters that take 1, 2, 3 and 4 bytes in UTF-8."

	| strings |
	strings := #( #(  ) #( 97 98 ) #( 100 233 224 ) #( 26085 26412 ) #( 128512 ) #(  ) ) collect: [ :codePoints |
		           String withAll: (codePoints collect: [ :each | Character codePoint: each ]) ].
	ORTTensor from: strings type: #string do: [ :tensor | self assert: tensor values equals: strings ]
]

{ #category : 'tests' }
ORTTensorTest >> testValueThatDoesNotFitMakesNoTensor [

	self
		should: [ ORTTensor from: #( 1 256 ) type: #uint8 ]
		raise: ORTInvalidTensorError
		whoseDescriptionIncludes: '256 does not fit in the element type uint8'
		description: 'It names the value and the type'
]

{ #category : 'private' }
ORTTensorTest >> typeInTheLibraryOf: aTensor [

	^ aTensor withAddress: [ :address :runtime | ((ORTTypeReader on: runtime) typeOfValueAt: address) type ]
]

{ #category : 'private' }
ORTTensorTest >> valuesFor: aType [
	"Three values that every type of its kind holds."

	aType name = #string ifTrue: [ ^ #( 'one' '' 'three' ) ].
	aType name = #bool ifTrue: [ ^ #( true false true ) ].
	^ (aType name includesSubstring: 'int')
		  ifTrue: [
				  aType name = #int2
					  ifTrue: [ #( 1 0 -1 ) ]
					  ifFalse: [ #( 1 0 3 ) ] ]
		  ifFalse: [ #( 1.0 2.0 4.0 ) ]
]
