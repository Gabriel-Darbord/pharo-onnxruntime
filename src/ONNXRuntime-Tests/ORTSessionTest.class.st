"
I check the sessions: what they say of a model, and what they answer when they run it.
"
Class {
	#name : 'ORTSessionTest',
	#superclass : 'ORTTestCase',
	#category : 'ONNXRuntime-Tests-Sessions',
	#package : 'ONNXRuntime-Tests',
	#tag : 'Sessions'
}

{ #category : 'private' }
ORTSessionTest >> expected [

	^ OrderedDictionary newFromPairs: #( 'sum' #( #( 6.0 8.0 ) #( 10.0 12.0 ) ) 'product' #( #( 5.0 12.0 ) #( 21.0 32.0 ) ) )
]

{ #category : 'private' }
ORTSessionTest >> rows [

	^ {
		  ('a' -> #( #( 1 2 ) #( 3 4 ) )).
		  ('b' -> #( #( 5 6 ) #( 7 8 ) )) }
]

{ #category : 'running' }
ORTSessionTest >> setUp [

	super setUp.
	self needLibrary
]

{ #category : 'tests - model' }
ORTSessionTest >> testBytesThatAreNoByteArray [
	"Native code would read them where they are not."

	{
		(WordArray new: 4).
		#( 1 2 ).
		ExternalAddress null.
		'abc'.
		nil } do: [ :bytes |
			self
				should: [ ORTSession onBytes: bytes ]
				raise: ORTError
				whoseDescriptionIncludes: 'must be a ByteArray'
				description: 'It says what is needed' ]
]

{ #category : 'tests - model' }
ORTSessionTest >> testBytesThatAreNoModel [

	{
		#[  ].
		#[ 1 2 3 ].
		(ORTTestModels arithmetic first: 100) } do: [ :bytes | self should: [ ORTSession onBytes: bytes ] raise: ORTStatusError ]
]

{ #category : 'tests - running' }
ORTSessionTest >> testDenseOutputBesideOthers [

	ORTSession onBytes: ORTTestModels otherOutputs do: [ :session |
			| rows |
			rows := { ('x' -> #( #( 1 2 ) )) }.
			self assert: ((session evaluate: rows outputs: #( 'dense' )) at: 'dense') equals: #( #( 1.0 2.0 ) ).
			self
				should: [ session evaluate: rows ]
				raise: ORTUnsupportedTypeError
				whoseDescriptionIncludes: 'sequence has the type seq(tensor(float))'
				description: 'It names the output and the type' ]
]

{ #category : 'tests - model' }
ORTSessionTest >> testDimensionsWithoutAName [

	ORTSession onBytes: ORTTestModels reshape do: [ :session |
			self assert: (session inputs collect: [ :each | each type ]) equals: #( #float #int64 ).
			self assert: session inputs first shape equals: #( nil ).
			self assert: session outputs first shape isNil ]
]

{ #category : 'tests - running' }
ORTSessionTest >> testErrorDuringTheRun [

	ORTSession onBytes: ORTTestModels reshape do: [ :session |
			self
				should: [
						session evaluate: {
								('data' -> #( 1 2 3 )).
								('shape' -> #( 2 2 )) } ]
				raise: ORTStatusError
				withExceptionDo: [ :error |
						self assert: error function equals: 'Run'.
						self assert: (error runtimeMessage includesSubstring: 'Reshape') ].
			self
				assert: ((session evaluate: {
							  ('data' -> #( 1 2 3 4 )).
							  ('shape' -> #( 2 2 )) }) at: 'reshaped')
				equals: #( #( 1.0 2.0 ) #( 3.0 4.0 ) ) ]
]

{ #category : 'tests - running' }
ORTSessionTest >> testEvaluate [

	ORTSession onBytes: ORTTestModels arithmetic do: [ :session |
			| results |
			results := session evaluate: self rows.
			self assert: results equals: self expected.
			self assert: results keys asArray equals: #( 'sum' 'product' ) ]
]

{ #category : 'tests - running' }
ORTSessionTest >> testEvaluateSomeOutputs [

	ORTSession onBytes: ORTTestModels arithmetic do: [ :session |
			self assert: (session evaluate: self rows outputs: #( 'product' )) equals: (OrderedDictionary newFromPairs: {
						 'product'.
						 (self expected at: 'product') }) ]
]

{ #category : 'tests - model' }
ORTSessionTest >> testFile [

	self withModelFile: [ :file |
			ORTSession onFile: file fullName do: [ :session |
					self assert: session file equals: file.
					self assert: (session evaluate: self rows) equals: self expected ] ]
]

{ #category : 'tests - running' }
ORTSessionTest >> testInputOfAnotherTypeOrShape [
	"The runtime checks these itself, before it runs the model."

	ORTSession onBytes: ORTTestModels arithmetic do: [ :session |
			#( #( #double #( #( 1 2 ) ) ) #( #float #( 1 2 ) ) #( #float #( #( 1 2 3 ) ) ) ) do: [ :each |
					ORTTensor from: each second type: each first do: [ :tensor |
							self
								should: [
										session run: {
												('a' -> tensor).
												('b' -> tensor) } ]
								raise: ORTStatusError
								withExceptionDo: [ :error | self assert: error codeName equals: 'ORT_INVALID_ARGUMENT' ] ] ] ]
]

{ #category : 'tests - running' }
ORTSessionTest >> testInputThatIsNotSupported [

	ORTSession onBytes: ORTTestModels sequenceInput do: [ :session |
			self
				should: [ session evaluate: { ('sequence' -> #( #( 1 ) )) } ]
				raise: ORTUnsupportedTypeError
				whoseDescriptionIncludes: 'seq(tensor(float))'
				description: 'It names the type' ]
]

{ #category : 'tests - running' }
ORTSessionTest >> testInputWithADefaultValue [
	"The model computes x * 2 + offset, and gives a value to offset."

	ORTSession onBytes: ORTTestModels defaultInput do: [ :session |
			| input |
			self assert: (session inputs collect: [ :each | each name ]) equals: #( 'x' ).
			self assert: (session inputsWithDefault collect: [ :each | each name ]) equals: #( 'offset' ).
			self assert: session inputsWithDefault first type equals: #float.
			self assert: session inputsWithDefault first shape equals: #( 2 ).
			input := 'x' -> #( 1 2 ).
			self assert: ((session evaluate: { input }) at: 'y') equals: #( 12.0 24.0 ).
			self
				assert: ((session evaluate: {
							  input.
							  ('offset' -> #( 5 6 )) }) at: 'y')
				equals: #( 7.0 10.0 ).
			self
				should: [ session evaluate: { ('offset' -> #( 5 6 )) } ]
				raise: ORTInvalidTensorError
				whoseDescriptionIncludes: 'also needs these inputs: x'
				description: 'Only the other input is needed'.
			self
				should: [
						session evaluate: {
								input.
								('scale' -> #( 3 )) } ]
				raise: ORTInvalidTensorError
				whoseDescriptionIncludes: 'It has: x, offset'
				description: 'A constant is no input' ]
]

{ #category : 'tests - model' }
ORTSessionTest >> testInputsAndOutputs [

	ORTSession onBytes: ORTTestModels arithmetic do: [ :session |
			self assert: (session inputs collect: [ :each | each name ]) equals: #( 'a' 'b' ).
			self assert: (session outputs collect: [ :each | each name ]) equals: #( 'sum' 'product' ).
			session inputs , session outputs do: [ :each |
					self assert: each type equals: #float.
					self assert: each typeDescription equals: 'tensor(float)'.
					self assert: each shape equals: #( 'rows' 2 ) ] ]
]

{ #category : 'tests - model' }
ORTSessionTest >> testInputsAreACopy [
	"The check for missing inputs relies on them."

	ORTSession onBytes: ORTTestModels arithmetic do: [ :session |
			session inputs at: 2 put: session inputs first.
			self assert: (session inputs collect: [ :each | each name ]) equals: #( 'a' 'b' ) ]
]

{ #category : 'tests - running' }
ORTSessionTest >> testInputsAreChecked [

	ORTSession onBytes: ORTTestModels arithmetic do: [ :session |
			self
				should: [ session evaluate: { ('a' -> #( #( 1 2 ) )) } ]
				raise: ORTInvalidTensorError
				whoseDescriptionIncludes: 'also needs these inputs: b'
				description: 'It names the missing input'.
			self
				should: [ session evaluate: self rows , { ('c' -> 1) } ]
				raise: ORTInvalidTensorError
				whoseDescriptionIncludes: 'no input named ''c'''
				description: 'It names the unknown input'.
			self
				should: [ session run: self rows ]
				raise: ORTInvalidTensorError
				whoseDescriptionIncludes: 'evaluate:'
				description: 'It says what takes arrays'.
			self
				should: [ session evaluate: self rows outputs: #( 'total' ) ]
				raise: ORTInvalidTensorError
				whoseDescriptionIncludes: 'no output named ''total'''
				description: 'It names the unknown output'.
			self should: [ session evaluate: self rows outputs: #(  ) ] raise: ORTInvalidTensorError.
			self should: [ session evaluate: self rows outputs: #( 'sum' 'sum' ) ] raise: ORTInvalidTensorError ]
]

{ #category : 'tests - model' }
ORTSessionTest >> testMetadata [

	| metadata |
	metadata := ORTSession onBytes: ORTTestModels arithmetic do: [ :session | session metadata ].
	self assert: metadata producer equals: 'test_models.py'.
	self assert: metadata graphName equals: 'arithmetic'.
	self assert: metadata domain equals: 'org.example'.
	self assert: metadata description equals: 'Adds and multiplies'.
	self assert: metadata graphDescription equals: 'Two nodes'.
	self assert: metadata version equals: 7.
	self assert: metadata custom size equals: 2.
	self assert: (metadata custom at: 'author') equals: 'nobody'.
	self assert: (metadata custom at: 'place') utf8Encoded equals: #[ 100 195 169 106 195 160 32 118 117 ]
]

{ #category : 'tests - model' }
ORTSessionTest >> testMissingFile [

	self
		should: [ ORTSession onFile: '/no/such/model.onnx' ]
		raise: ORTStatusError
		whoseDescriptionIncludes: '/no/such/model.onnx'
		description: 'It names the file'
]

{ #category : 'tests - model' }
ORTSessionTest >> testModelWithoutMetadata [

	| metadata |
	metadata := ORTSession onBytes: ORTTestModels strings do: [ :session | session metadata ].
	self assertEmpty: metadata producer.
	self assertEmpty: metadata description.
	self assertEmpty: metadata custom
]

{ #category : 'tests - options' }
ORTSessionTest >> testOptions [

	#( #none #basic #extended #layout #all ) do: [ :level |
			| options |
			options := ORTSessionOptions new
				           intraOpThreads: 1;
				           interOpThreads: 2;
				           optimizationLevel: level;
				           yourself.
			(ORTSession onBytes: ORTTestModels arithmetic options: options) closeAfter: [ :session |
					self assert: session options optimizationLevel equals: level.
					self assert: (session evaluate: self rows) equals: self expected ] ]
]

{ #category : 'tests - options' }
ORTSessionTest >> testOptionsThatDoNotExist [

	| options |
	options := ORTSessionOptions new.
	self
		should: [ options optimizationLevel: #most ]
		raise: ORTError
		whoseDescriptionIncludes: 'extended'
		description: 'It gives the levels'.
	self should: [ options intraOpThreads: -1 ] raise: ORTError.
	self should: [ options interOpThreads: 'two' ] raise: ORTError
]

{ #category : 'tests - running' }
ORTSessionTest >> testRunWithTensors [

	ORTSession onBytes: ORTTestModels arithmetic do: [ :session |
			ORTTensor from: #( #( 1 2 ) ) type: #float do: [ :tensor |
					| results |
					results := session
						           run: {
								           ('a' -> tensor).
								           ('b' -> tensor) }
						           outputs: #( 'product' 'sum' ).
					self assert: results keys asArray equals: #( 'product' 'sum' ).
					self assert: (results at: 'product') values equals: #( 1.0 4.0 ).
					self assert: (results at: 'sum') values equals: #( 2.0 4.0 ).
					self assert: (results at: 'sum') shape equals: #( 1 2 ).
					self assert: (results at: 'sum') type equals: #float.
					results do: [ :each | each close ] ] ]
]

{ #category : 'tests - running' }
ORTSessionTest >> testStrings [

	ORTSession onBytes: ORTTestModels strings do: [ :session |
		self
			assert: ((session evaluate: { ('text' -> #( #( 'a' '' ) #( 'b' 'c' ) )) }) at: 'same')
			equals: #( #( 'a' '' ) #( 'b' 'c' ) ) ]
]

{ #category : 'tests - model' }
ORTSessionTest >> testTypesThatAreNotSupportedAreDescribed [

	ORTSession onBytes: ORTTestModels otherOutputs do: [ :session |
			self
				assert: (session outputs collect: [ :each | each typeDescription ])
				equals: #( 'tensor(float)' 'seq(tensor(float))' 'seq(map(int64,tensor(float)))' 'optional(tensor(float))' ).
			self assert: (session outputs collect: [ :each | each isTensor ]) equals: #( true false false false ).
			self
				should: [ session outputs second type ]
				raise: ORTUnsupportedTypeError
				whoseDescriptionIncludes: 'seq(tensor(float))'
				description: 'It names the type' ]
]
