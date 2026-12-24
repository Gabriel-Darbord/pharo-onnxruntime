"
I exercise CPU binding with both runtime allocation and reusable output buffers.

Example:

	ORTBindingTest suite run
"
Class {
	#name : 'ORTBindingTest',
	#superclass : 'ORTTestCase',
	#category : 'ONNXRuntime-Tests-Tests',
	#package : 'ONNXRuntime-Tests',
	#tag : 'Tests'
}

{ #category : 'private' }
ORTBindingTest >> addressOf: tensor [

	^ tensor withAddress: [ :address :library | (tensor elementType dataOf: address of: library) asInteger ]
]

{ #category : 'private' }
ORTBindingTest >> checkIdentity: row [

	| type shape bytes |
	type := (ORTElementType code: row first) name.
	shape := row second.
	bytes := row third asByteArray.
	ORTSession onBytes: row fourth base64Decoded do: [ :session |
			ORTTensor
				fromBytes: bytes
				shape: shape
				type: type
				do: [ :x |
						ORTTensor
							fromBytes: (ByteArray new: bytes size)
							shape: shape
							type: type
							do: [ :y |
									session binding closeAfter: [ :io |
											io
												bindInput: 'X' to: x;
												bindOutput: 'Y' to: y.
											self assert: (io evaluate at: 'Y') equals: x asPharoValue.
											self assert: y bytes equals: bytes.
											io rebindOutput: 'Y' to: nil.
											self assert: (io evaluate at: 'Y') equals: x asPharoValue ] ] ] ]
]

{ #category : 'running' }
ORTBindingTest >> setUp [

	super setUp.
	self needLibrary
]

{ #category : 'tests' }
ORTBindingTest >> testBadBuffers [

	self withSquares: [ :io :x :y |
			#( string float double ) with: #( #( 'a' ) #( 1 2 ) #( #( 1 2 ) #( 3 4 ) #( 5 6 ) ) ) do: [ :type :data |
					ORTTensor from: data type: type do: [ :bad |
							self should: [ io rebindInput: 'X' to: bad ] raise: ORTInvalidValueError.
							self should: [ io rebindOutput: 'Y' to: bad ] raise: ORTInvalidValueError ] ].
			ORTLibrary path: self needLibrary library file.
			ORTTensor
				fromArray: (1 to: 6)
				shape: #( 3 2 )
				type: #float
				do: [ :other |
						self should: [ io rebindInput: 'X' to: other ] raise: ORTInvalidValueError.
						self should: [ io rebindOutput: 'Y' to: other ] raise: ORTInvalidValueError ] ]
]

{ #category : 'tests' }
ORTBindingTest >> testDynamicOutput [

	ORTSession onBytes: ORTTestModels arithmetic do: [ :session |
			session binding closeAfter: [ :io |
					io bindOutput: 'sum'.
					#( #( #( 1 2 ) ) #( #( 1 2 ) #( 3 4 ) ) ) do: [ :data |
							ORTTensor from: data type: #float do: [ :x |
									io
										clearInputs;
										bindInput: 'a' to: x;
										bindInput: 'b' to: x.
									self assert: (io evaluate at: 'sum') equals: (data collect: [ :row | row collect: [ :each | each * 2 ] ]) ] ] ] ]
]

{ #category : 'tests' }
ORTBindingTest >> testFailedWrite [

	ORTSession onBytes: ORTTestModels arithmetic do: [ :session |
			ORTTensor from: #( #( 1 2 ) ) type: #float do: [ :x |
					ORTTensor from: #( #( 0 0 ) ) type: #float do: [ :y |
							session binding closeAfter: [ :io |
									io
										bindInput: 'a' to: x;
										bindInput: 'b' to: x;
										bindOutput: 'sum' to: y;
										bindOutput: 'product'.
									self assert: (io evaluate at: 'sum') equals: #( #( 2 4 ) ).
									ORTTensor from: #( #( 1 2 ) #( 3 4 ) ) type: #float do: [ :large |
											io rebindInput: 'a' to: large.
											self should: [ io evaluate ] raise: ORTStatusError.
											self should: [ y values ] raise: ORTInvalidValueError ].
									x refill: #( 3 4 ).
									io rebindInput: 'a' to: x.
									self assert: (io evaluate at: 'product') equals: #( #( 9 16 ) ).
									self assert: y values equals: #( 6 8 ) ] ] ] ]
]

{ #category : 'tests' }
ORTBindingTest >> testRebind [

	self withSquares: [ :io :x :y |
			self should: [ io bindInput: 'X' to: x ] raise: ORTInvalidValueError.
			self should: [ io bindOutput: 'Y' ] raise: ORTInvalidValueError.
			self should: [ io rebindOutput: 'Y' to: x ] raise: ORTInvalidValueError.
			self should: [ io rebindInput: 'X' to: y ] raise: ORTInvalidValueError.
			io clearOutputs.
			self should: [ io evaluate ] raise: ORTInvalidValueError.
			io bindOutput: 'Y'.
			self assert: (io evaluate at: 'Y') equals: #( #( 1 4 ) #( 9 16 ) #( 25 36 ) ).
			ORTTensor from: #( #( 2 4 ) #( 6 8 ) #( 10 12 ) ) type: #float do: [ :second |
					io rebindInput: 'X' to: second.
					self assert: (io evaluate at: 'Y') equals: #( #( 2 8 ) #( 18 32 ) #( 50 72 ) ) ].
			io clearInputs.
			self should: [ io evaluate ] raise: ORTInvalidValueError ]
]

{ #category : 'tests' }
ORTBindingTest >> testRefill [

	self withSquares: [ :io :x :y |
			| first a b |
			a := self addressOf: x.
			b := self addressOf: y.
			first := io evaluate.
			x refill: #( 2 4 6 8 10 12 ).
			self assert: (io evaluate at: 'Y') equals: #( #( 2 8 ) #( 18 32 ) #( 50 72 ) ).
			self assert: y values equals: #( 2 8 18 32 50 72 ).
			self assert: (first at: 'Y') equals: #( #( 1 4 ) #( 9 16 ) #( 25 36 ) ).
			self assert: (self addressOf: x) equals: a.
			self assert: (self addressOf: y) equals: b.
			self should: [ x refill: #( 0 ) ] raise: ORTInvalidTensorError.
			self assert: x values equals: #( 2 4 6 8 10 12 ) ]
]

{ #category : 'tests' }
ORTBindingTest >> testSparse [

	ORTSession onFile: self referenceDirectory / 'constant.onnx' do: [ :s |
			s binding closeAfter: [ :io |
					io bindOutput: 'values'.
					self assert: (io evaluate at: 'values') indices equals: #( 2 3 5 ) ] ].
	ORTSession onBytes: ORTFeatureScores model do: [ :s |
			(ORTSparseData
				 coo: #( 2 2 )
				 type: #float
				 values: #( 2 )
				 pairs: #( 1 0 )) asNative closeAfter: [ :a |
					ORTTensor from: #( #( 2 ) #( 3 ) ) type: #float do: [ :b |
							s binding closeAfter: [ :io |
									io
										bindInput: 'A' to: a;
										bindInput: 'B' to: b;
										bindOutput: 'Y'.
									self assert: (io evaluate at: 'Y') equals: #( #( 0 ) #( 4 ) ) ] ] ] ]
]

{ #category : 'tests' }
ORTBindingTest >> testUpstreamTypes [

	| rows |
	rows := STONJSON fromString: (self referenceDirectory / 'bindings.json') contents.
	self assert: rows size equals: 15.
	rows do: [ :row | self checkIdentity: row ]
]

{ #category : 'private' }
ORTBindingTest >> withSquares: aBlock [

	ORTSession onBytes: ORTTestModels squares do: [ :session |
			ORTTensor
				fromArray: (1 to: 6)
				shape: #( 3 2 )
				type: #float
				do: [ :x |
						ORTTensor
							fromArray: #( 0 0 0 0 0 0 )
							shape: #( 3 2 )
							type: #float
							do: [ :y |
									session binding closeAfter: [ :io |
											io
												bindInput: 'X' to: x;
												bindOutput: 'Y' to: y.
											aBlock value: io value: x value: y ] ] ] ]
]
