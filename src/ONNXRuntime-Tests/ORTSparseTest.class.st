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
ORTSparseTest >> testLarge [
	"One stored element. A dense copy would take four terabytes."

	self roundTrip: (ORTSparseData
			 coo: #( 1000000 1000000 )
			 type: #float
			 values: #( 1 )
			 linear: #( 999999999999 ))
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
