"
I check the types of the values: what a model declares, and what a type says of itself.
"
Class {
	#name : 'ORTValueTypeTest',
	#superclass : 'ORTTestCase',
	#category : 'ONNXRuntime-Tests-Values',
	#package : 'ONNXRuntime-Tests',
	#tag : 'Values'
}

{ #category : 'running' }
ORTValueTypeTest >> setUp [

	super setUp.
	self needLibrary
]

{ #category : 'tests' }
ORTValueTypeTest >> testDeclaredTypes [

	ORTSession onBytes: ORTTestModels otherOutputs do: [ :session |
			| types |
			types := session outputs collect: [ :each | each valueType ].
			self assert: (types collect: [ :each | each isTensor ]) equals: #( true false false false ).
			self assert: (types collect: [ :each | each isSequence ]) equals: #( false true true false ).
			self assert: (types collect: [ :each | each isOptional ]) equals: #( false false false true ).
			self assert: (types collect: [ :each | each isMap ]) equals: #( false false false false ).
			self assert: types first type equals: #float.
			self assert: types first shape equals: #( 1 2 ).
			self assert: types second itemType type equals: #float.
			self assert: types second itemType shape isNil.
			self assert: types third itemType isMap.
			self assert: types third itemType keyType equals: #int64.
			self assert: types third itemType itemType type equals: #float.
			self assert: types fourth itemType isTensor.
			self assert: (session outputs collect: [ :each | each isOptional ]) equals: #( false false false true ) ]
]

{ #category : 'tests' }
ORTValueTypeTest >> testDescriptions [
	"They are the ones of ONNX Runtime, which the Python binding prints."

	ORTSession onBytes: ORTTestModels otherOutputs do: [ :session |
			self
				assert: (session outputs collect: [ :each | each typeDescription ])
				equals: #( 'tensor(float)' 'seq(tensor(float))' 'seq(map(int64,tensor(float)))' 'optional(tensor(float))' ) ].
	self assert: (ORTMapType from: #string to: #double) description equals: 'map(string,tensor(double))'.
	self
		assert: (ORTOptionalType of: (ORTSequenceType of: (ORTTensorType named: #int8))) printString
		equals: 'an ORTOptionalType(optional(seq(tensor(int8))))'
]

{ #category : 'tests' }
ORTValueTypeTest >> testOnlyATensorHasAnElementType [

	ORTSession onBytes: ORTTestModels otherOutputs do: [ :session |
			self assert: session outputs first type equals: #float.
			self assert: session outputs first shape equals: #( 1 2 ).
			session outputs allButFirstDo: [ :each |
					self deny: each isTensor.
					self assert: each shape isNil.
					self
						should: [ each type ]
						raise: ORTUnsupportedTypeError
						whoseDescriptionIncludes: ('{1} has the type {2}' format: {
									 each name.
									 each typeDescription })
						description: 'It names the output and the type' ] ]
]

{ #category : 'tests' }
ORTValueTypeTest >> testOptionalTypeReadsAPresentValue [

	| type |
	type := ORTOptionalType of: (ORTTensorType named: #float).
	ORTTensor
		from: #( 1 2 )
		type: #float
		do: [ :tensor |
		self assert: (tensor withAddress: [ :address :runtime | type readFrom: address of: runtime ]) equals: #( 1.0 2.0 ) ].
	self should: [ (ORTAbsentValue of: type) withAddress: [ :address :runtime | address ] ] raise: ORTInvalidValueError
]

{ #category : 'tests' }
ORTValueTypeTest >> testShapeOfTheTensorsInside [
	"A model may declare what is common to the tensors of a sequence, or the shape of an optional one."

	ORTSession onBytes: ORTTestModels sequenceOfPairs do: [ :session |
			self assert: session inputs first shape isNil.
			self assert: session inputs first valueType itemType shape equals: #( 'rows' 2 ) ].
	ORTSession onBytes: ORTTestModels optionals do: [ :session |
			self assert: session inputs first valueType itemType shape equals: #( 2 ).
			self assert: session inputs second valueType itemType isSequence.
			self assert: session inputs second valueType itemType itemType type equals: #float ]
]

{ #category : 'tests' }
ORTValueTypeTest >> testShapesThatAreAccepted [

	| type |
	type := ORTTensorType code: 1 shape: #( 'rows' 2 nil ).
	#( #( 1 2 3 ) #( 5 2 0 ) #( 'n' 2 nil ) ) , { nil } do: [ :shape | self assert: (type acceptsShape: shape) ].
	#( #( 1 3 3 ) #( 1 2 ) #(  ) #( 1 2 3 4 ) ) do: [ :shape | self deny: (type acceptsShape: shape) ].
	self assert: (type withoutShape acceptsShape: #( 9 )).
	self deny: ((ORTTensorType code: 1 shape: #(  )) acceptsShape: #( 1 ))
]

{ #category : 'tests' }
ORTValueTypeTest >> testSparseInputRefusesDenseValues [
	"The model opens and its other parts can be read."

	ORTSession onBytes: ORTTestModels sparseInput do: [ :session |
			| type |
			type := session inputs first valueType.
			self assert: type isSupported.
			self assert: session inputs first isSparseTensor.
			self assert: session inputs first type equals: #float.
			self assert: session inputs first shape equals: #( 2 2 ).
			self assert: type description equals: 'sparse_tensor(float)'.
			self assert: session inputs second shape equals: #( 2 2 ).
			ORTTensor from: #( #( 1 0 ) #( 0 1 ) ) type: #float do: [ :tensor |
					{
						[
							session evaluate: {
									('sparse' -> #( #( 1 0 ) #( 0 1 ) )).
									('dense' -> #( #( 1 0 ) #( 0 1 ) )) } ].
						[
							session run: {
									('sparse' -> tensor).
									('dense' -> tensor) } ] } do: [ :use |
							self
								should: use
								raise: ORTInvalidValueError
								whoseDescriptionIncludes: 'input sparse: It must be sparse_tensor(float)'
								description: 'It names the input and the type' ] ] ]
]

{ #category : 'tests' }
ORTValueTypeTest >> testTypesOfValues [
	"A value says what it is, with the shape that it has."

	ORTSequence from: #( #( 1 2 ) #( 3 ) ) type: #float do: [ :sequence |
			self assert: sequence valueType description equals: 'seq(tensor(float))'.
			self assert: sequence itemShapes equals: #( #( 2 ) #( 1 ) ).
			(sequence at: 2) closeAfter: [ :tensor |
					self assert: tensor valueType shape equals: #( 1 ).
					self assert: tensor valueType description equals: 'tensor(float)' ] ].
	ORTMap
		from: { (1 -> 'a') } asDictionary
		keyType: #int64
		valueType: #string
		do: [ :map | self assert: map valueType description equals: 'map(int64,tensor(string))' ]
]
