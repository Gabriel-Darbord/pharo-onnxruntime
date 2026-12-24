"
I check sparse storage, validation and native round trips.

Example:

	ORTSparseTest suite run
"
Class {
	#name : 'ORTSparseTest',
	#superclass : 'ORTTestCase',
	#category : 'ONNXRuntime-Tests-Tests',
	#package : 'ONNXRuntime-Tests',
	#tag : 'Tests'
}

{ #category : 'private' }
ORTSparseTest >> checkConstant: a [

	self assert: a shape equals: #( 3 3 ).
	self assert: a type equals: #float.
	self assert: a format equals: #linear.
	self assert: a indices equals: #( 2 3 5 ).
	self assert: a values equals: #( 1.764052391052246 0.40015721321105957 0.978738009929657 )
]

{ #category : 'private' }
ORTSparseTest >> compare: row using: session [

	| shape values pairs csr |
	shape := row first.
	values := row second.
	pairs := ORTSparseData
		         coo: shape
		         type: #float
		         values: values
		         pairs: row third.
	csr := ORTSparseData
		       csr: shape
		       type: #float
		       values: values
		       columns: row fifth
		       offsets: row sixth.
	self roundTrip: pairs.
	self roundTrip: csr.
	self roundTrip: (ORTSparseData
			 blocks: shape
			 type: #float
			 values: values
			 blockShape: (values ifEmpty: [ #(  ) ] ifNotEmpty: [ #( 1 1 ) ])
			 indices: row seventh).
	self
		assert: ((session evaluate: {
					  ('A' -> pairs).
					  ('B' -> row eighth) }) at: 'Y')
		equals: row last.
	values ifNotEmpty: [
			self roundTrip: (ORTSparseData
					 coo: shape
					 type: #float
					 values: values
					 linear: row fourth).
			self
				assert: ((session evaluate: {
							  ('A' -> csr).
							  ('B' -> row eighth) }) at: 'Y')
				equals: row last ]
]

{ #category : 'private' }
ORTSparseTest >> compareMatrices [

	| count |
	count := 0.
	ORTSession onBytes: ORTFeatureScores model do: [ :session |
			self referenceDirectory / 'matrices.jsonl' readStreamDo: [ :stream |
					[ stream atEnd ] whileFalse: [
							count := count + 1.
							self compare: (STONJSON fromString: stream nextLine) using: session ] ] ].
	^ count
]

{ #category : 'private' }
ORTSparseTest >> roundTrip: data [

	| copy |
	copy := data asNative closeAfter: [ :native | native asPharoValue ].
	self assert: copy shape equals: data shape.
	self assert: copy type equals: data type.
	self assert: copy values equals: data values.
	self assert: copy indices equals: data indices.
	self assert: copy offsets equals: data offsets.
	self assert: copy blockShape equals: data blockShape.
	self assert: copy format equals: data format
]

{ #category : 'running' }
ORTSparseTest >> setUp [

	super setUp.
	self needLibrary
]

{ #category : 'tests' }
ORTSparseTest >> testBadBlocks [

	#( #( 0 1 ) #( 2 1 ) #( 1 ) #( 1 3 ) ) do: [ :dims |
			self
				should: [
						ORTSparseData
							blocks: #( 2 2 )
							type: #float
							values: #( 1 )
							blockShape: dims
							indices: #( 0 0 ) ]
				raise: ORTInvalidTensorError ].
	#( #( 0 0 0 ) #( 0 2 ) #( 2 0 ) #( 0 -1 ) ) do: [ :ix |
			self
				should: [
						ORTSparseData
							blocks: #( 2 2 )
							type: #float
							values: #( 1 )
							blockShape: #( 1 1 )
							indices: ix ]
				raise: ORTInvalidTensorError ].
	self
		should: [
				ORTSparseData
					blocks: #( 4294967296 1 )
					type: #float
					values: #( 1 )
					blockShape: #( 1 1 )
					indices: #( 2147483648 0 ) ]
		raise: ORTInvalidTensorError
]

{ #category : 'tests' }
ORTSparseTest >> testEmpty [

	#( #( 0 3 ) #( 3 0 ) #( 2 2 ) ) do: [ :dims |
			#( float string ) do: [ :type |
					self roundTrip: (ORTSparseData
							 coo: dims
							 type: type
							 values: #(  )
							 pairs: #(  )).
					self roundTrip: (ORTSparseData
							 csr: dims
							 type: type
							 values: #(  )
							 columns: #(  )
							 offsets: #(  )).
					self roundTrip: (ORTSparseData
							 blocks: dims
							 type: type
							 values: #(  )
							 blockShape: #(  )
							 indices: #(  )).
					(ORTSparseData
						 coo: dims
						 type: type
						 values: #(  )
						 linear: #(  )) asNative closeAfter: [ :a | self assert: a format equals: #pairs ] ] ]
]

{ #category : 'tests' }
ORTSparseTest >> testEmptyDimensions [

	ORTSession onBytes: ORTFeatureScores model do: [ :session |
			#( #( 0 2 ) #( 2 0 ) ) do: [ :dims |
					(ORTSparseData
						 coo: dims
						 type: #float
						 values: #(  )
						 pairs: #(  )) asNative closeAfter: [ :a |
							ORTTensor
								fromArray: (Array new: dims last withAll: 1)
								shape: {
										dims last.
										1 }
								type: #float
								do: [ :b |
										((session run: {
												  ('A' -> a).
												  ('B' -> b) }) at: 'Y') closeAfter: [ :y |
												self assert: y shape equals: {
														dims first.
														1 }.
												self assert: y values equals: (Array new: dims first withAll: 0) ] ] ] ] ]
]

{ #category : 'tests' }
ORTSparseTest >> testFeatureScores [

	self assert: ORTFeatureScores scores equals: ORTFeatureScores denseScores
]

{ #category : 'tests' }
ORTSparseTest >> testInvalid [

	#( #( 2 ) #( 2 2 1 ) #( 2 -1 ) #( 2 1.5 ) #( 9223372036854775807 2 ) ) do: [ :dims |
			self
				should: [
						ORTSparseData
							coo: dims
							type: #float
							values: #(  )
							linear: #(  ) ]
				raise: ORTInvalidTensorError ].
	#( #( -1 0 ) #( 0 4 ) #( 3 2 ) #( 1 1 ) #( 0 1.0 ) #( 0 ) #( 0 1 2 ) ) do: [ :ix |
			self
				should: [
						ORTSparseData
							coo: #( 2 2 )
							type: #float
							values: #( 1 2 )
							linear: ix ]
				raise: ORTInvalidTensorError ].
	#( #( 0 0 0 0 ) #( 0 0 2 0 ) #( 0 0 1 ) #( 0 0 0 -1 ) ) do: [ :ix |
			self
				should: [
						ORTSparseData
							coo: #( 2 2 )
							type: #float
							values: #( 1 2 )
							pairs: ix ]
				raise: ORTInvalidTensorError ].
	#( #( 0 1 ) #( 1 1 2 ) #( 0 0 1 ) #( 0 3 2 ) #( 0 -1 2 ) #( 0 0.5 2 ) ) do: [ :ix |
			self
				should: [
						ORTSparseData
							csr: #( 2 2 )
							type: #float
							values: #( 1 2 )
							columns: #( 0 1 )
							offsets: ix ]
				raise: ORTInvalidTensorError ].
	self
		should: [
				ORTSparseData
					csr: #( 2 2 )
					type: #float
					values: #( 1 2 )
					columns: #( 1 1 )
					offsets: #( 0 2 2 ) ]
		raise: ORTInvalidTensorError.
	self
		should: [
				ORTSparseData
					coo: #( 2 2 )
					type: #uint8
					values: #( 1 256 )
					linear: #( 0 1 ) ]
		raise: ORTInvalidTensorError
		whoseDescriptionIncludes: 'values[2]'
		description: 'Name the bad member'
]

{ #category : 'tests' }
ORTSparseTest >> testKernelLimits [

	| empty |
	empty := ORTSparseData
		         coo: #( 2 2 )
		         type: #float
		         values: #(  )
		         pairs: #(  ).
	ORTSession onBytes: ORTTestModels sparseInput do: [ :session |
			| feed |
			feed := [ :value |
				        {
					        ('sparse' -> value).
					        ('dense' -> #( #( 1 2 ) #( 3 4 ) )) } ].
			self assert: ((session evaluate: (feed value: empty)) at: 'product') equals: #( #( 0 0 ) #( 0 0 ) ).
			{
				nil.
				(ORTSparseData
					 coo: #( 2 1 )
					 type: #float
					 values: #(  )
					 pairs: #(  )).
				(ORTSparseData
					 coo: #( 2 2 )
					 type: #double
					 values: #(  )
					 pairs: #(  )) } do: [ :bad | self should: [ session evaluate: (feed value: bad) ] raise: ORTInvalidValueError ].
			{
				(ORTSparseData
					 coo: #( 2 2 )
					 type: #float
					 values: #( 1 )
					 linear: #( 1 )).
				(ORTSparseData
					 csr: #( 2 2 )
					 type: #float
					 values: #(  )
					 columns: #(  )
					 offsets: #(  )).
				(ORTSparseData
					 blocks: #( 2 2 )
					 type: #float
					 values: #( 1 )
					 blockShape: #( 1 1 )
					 indices: #( 0 1 )) } do: [ :bad | self should: [ session evaluate: (feed value: bad) ] raise: ORTStatusError ] ]
]

{ #category : 'tests' }
ORTSparseTest >> testLarge [
	"One stored element. A dense copy would take four terabytes."

	self assert: ORTProcessMemory new residentBytes < 4294967296.
	self roundTrip: (ORTSparseData
			 coo: #( 1000000 1000000 )
			 type: #float
			 values: #( 1 )
			 linear: #( 999999999999 )).
	self assert: ORTProcessMemory new residentBytes < 4294967296
]

{ #category : 'tests' }
ORTSparseTest >> testRoundTrips [

	#( float double int64 int32 uint64 uint32 string ) do: [ :type |
			| entries |
			entries := type = #string
				           ifTrue: [ #( 'é' '' ) ]
				           ifFalse: [ #( 3 0 ) ].
			self roundTrip: (ORTSparseData
					 coo: #( 2 3 )
					 type: type
					 values: entries
					 linear: #( 1 3 )).
			self roundTrip: (ORTSparseData
					 coo: #( 2 3 )
					 type: type
					 values: entries
					 pairs: #( 0 1 1 0 )).
			self roundTrip: (ORTSparseData
					 csr: #( 2 3 )
					 type: type
					 values: entries
					 columns: #( 1 0 )
					 offsets: #( 0 1 2 )).
			self roundTrip: (ORTSparseData
					 blocks: #( 2 4 )
					 type: type
					 values: entries
					 blockShape: #( 1 2 )
					 indices: #( 1 1 )) ].
	self roundTrip: (ORTSparseData
			 blocks: #( 4 6 )
			 type: #float
			 values: (1 to: 12)
			 blockShape: #( 2 2 )
			 indices: #( 0 0 1 1 2 0 ))
]

{ #category : 'tests' }
ORTSparseTest >> testSeededMatrices [

	self timeLimit: 5 minutes.
	self assert: self compareMatrices equals: 5000
]

{ #category : 'tests' }
ORTSparseTest >> testSparseConstant [

	ORTSession onFile: self referenceDirectory / 'constant.onnx' do: [ :session |
			| outputs |
			outputs := session run: #(  ).
			self assert: outputs keys asArray equals: #( 'values' ).
			(outputs at: 'values') closeAfter: [ :native | self checkConstant: native ].
			self checkConstant: ((session evaluateAsync: #(  )) wait at: 'values') ]
]

{ #category : 'tests' }
ORTSparseTest >> testUpstreamProduct [

	| row matrix |
	row := STONJSON fromString: (self referenceDirectory / 'upstream.json') contents.
	matrix := ORTSparseData
		          coo: #( 9 9 )
		          type: #float
		          values: row first
		          pairs: row second.
	ORTSession onFile: self referenceDirectory / 'upstream.onnx' do: [ :session |
			matrix asNative closeAfter: [ :a |
					ORTTensor from: row third type: #float do: [ :b |
							| feed |
							feed := {
								        ('sparse_A' -> a).
								        ('dense_B' -> b) }.
							((session runAsync: feed) wait at: 'dense_Y') closeAfter: [ :y |
									self assert: y shape equals: #( 9 9 ).
									self assert: y type equals: #float.
									self assert: y asNestedArray equals: row fourth ] ] ].
			self
				assert: ((session evaluate: {
							  ('sparse_A' -> matrix).
							  ('dense_B' -> row third) }) at: 'dense_Y')
				equals: row fourth ]
]
