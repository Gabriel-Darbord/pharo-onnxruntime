"
I check that an operator case tells the differences: a comparison that finds nothing must be able to find something. I write small cases of my own, with a model of ORTTestModels.
"
Class {
	#name : 'ORTOperatorCaseTest',
	#superclass : 'ORTTestCase',
	#instVars : [
		'directory',
		'content'
	],
	#category : 'ONNXRuntime-Tests-Operators',
	#package : 'ONNXRuntime-Tests',
	#tag : 'Operators'
}

{ #category : 'private' }
ORTOperatorCaseTest >> absentNamed: aName type: aType [

	^ {
		  ('name' -> aName).
		  ('type' -> aType).
		  ('absent' -> true) } asDictionary
]

{ #category : 'private' }
ORTOperatorCaseTest >> breakTheModel [

	(directory / 'model.onnx')
		ensureDelete;
		binaryWriteStreamDo: [ :stream | stream nextPutAll: #[ 1 2 3 ] ]
]

{ #category : 'private' }
ORTOperatorCaseTest >> caseOf: aModel inputs: inputs outputs: outputs [
	"A case of my own, where Python gave these outputs. It is checked."

	#( 'model.onnx' 'tensors.bin' 'case.json' ) do: [ :each | (directory / each) ensureDelete ].
	directory / 'model.onnx' binaryWriteStreamDo: [ :stream | stream nextPutAll: aModel ].
	directory / 'tensors.bin' binaryWriteStreamDo: [ :stream | stream nextPutAll: content ].
	directory / 'case.json' writeStreamDo: [ :stream |
			stream nextPutAll: (STONJSON toString: (Dictionary new
						  at: 'name' put: 'small';
						  at: 'options' put: {
								  ('intraOpThreads' -> 1).
								  ('interOpThreads' -> 1).
								  ('optimization' -> 'all') } asDictionary;
						  at: 'nested' put: 'a value';
						  at: 'inputs' put: inputs;
						  at: 'expected' put: (outputs collect: [ :each | { ('name' -> (each at: 'name')) } asDictionary ]);
						  at: 'python' put: { ('outputs' -> outputs) } asDictionary;
						  yourself)) ].
	^ (ORTOperatorCase in: directory)
		  check;
		  yourself
]

{ #category : 'private' }
ORTOperatorCaseTest >> differencesWith: aDictionary [
	"The model adds and multiplies (1 2) and (1 2). The file holds the input, then the sum."

	directory / 'tensors.bin' binaryWriteStreamDo: [ :stream | stream nextPutAll: #[ 0 0 128 63 0 0 0 64 0 0 0 64 0 0 128 64 ] ].
	directory / 'case.json' writeStreamDo: [ :stream |
			stream nextPutAll: (STONJSON toString: (Dictionary new
						  at: 'name' put: 'small';
						  at: 'options' put: {
								  ('intraOpThreads' -> 1).
								  ('interOpThreads' -> 1).
								  ('optimization' -> 'all') } asDictionary;
						  at: 'inputs' put: {
								  (self tensorNamed: 'a' shape: #( 1 2 ) offset: 0).
								  (self tensorNamed: 'b' shape: #( 1 2 ) offset: 0) };
						  at: 'expected' put: { (self tensorNamed: 'sum' shape: #( 1 2 ) offset: 8) };
						  at: 'python' put: aDictionary;
						  yourself)) ].
	^ (ORTOperatorCase in: directory)
		  check;
		  differences
]

{ #category : 'private' }
ORTOperatorCaseTest >> differencesWithOutput: aDictionary [

	^ self differencesWith: { ('outputs' -> { aDictionary }) } asDictionary
]

{ #category : 'private' }
ORTOperatorCaseTest >> kindsOfDifferencesOf: aCase [
	"What comes before the values that differ."

	^ aCase differences collect: [ :each | each copyUpTo: $: ] as: Array
]

{ #category : 'private' }
ORTOperatorCaseTest >> mapNamed: aName type: aType keys: keys values: values [

	^ {
		  ('name' -> aName).
		  ('type' -> aType).
		  ('keys' -> (self valueNamed: aName , ' keys' type: #int64 values: keys)).
		  ('values' -> (self valueNamed: aName , ' values' type: #float values: values)) } asDictionary
]

{ #category : 'private' }
ORTOperatorCaseTest >> scoresCaseWithKeys: keys values: values [
	"The model answers a sequence with one map: 0.25 for 2 ** 53 + 1, and 0.75 for -4. Its keys are in their order."

	| scores |
	scores := self valueNamed: 'scores' type: #float values: #( 0.25 0.75 ).
	scores at: 'shape' put: #( 1 2 ) copy.
	^ self caseOf: ORTTestModels scoresByClass inputs: { scores } outputs: { {
			  ('name' -> 'byNumber').
			  ('type' -> 'seq(map(int64,tensor(float)))').
			  ('sequence' -> { (self
				    mapNamed: 'byNumber[1]'
				    type: 'map(int64,tensor(float))'
				    keys: keys
				    values: values) }) } asDictionary }
]

{ #category : 'private' }
ORTOperatorCaseTest >> sequenceNamed: aName from: arrays [
	"A sequence of tensors of floats."

	^ {
		  ('name' -> aName).
		  ('type' -> 'seq(tensor(float))').
		  ('sequence' -> (arrays withIndexCollect: [ :each :index |
				    self
					    valueNamed: ('{1}[{2}]' format: {
								     aName.
								     index })
					    type: #float
					    values: each ])) } asDictionary
]

{ #category : 'private' }
ORTOperatorCaseTest >> sequencesCaseWith: arrays [
	"The model answers the sequence that it takes, a tensor (1 2) and a tensor (3 4)."

	^ self
		  caseOf: ORTTestModels sequences
		  inputs: { (self sequenceNamed: 'tensors' from: #( #( 1 2 ) #( 3 4 ) )) }
		  outputs: { (self sequenceNamed: 'same' from: arrays) }
]

{ #category : 'running' }
ORTOperatorCaseTest >> setUp [

	super setUp.
	self needLibrary.
	content := #[  ].
	directory := FileLocator temp asFileReference / UUID new asString.
	directory createDirectory.
	directory / 'model.onnx' binaryWriteStreamDo: [ :stream | stream nextPutAll: ORTTestModels arithmetic ]
]

{ #category : 'running' }
ORTOperatorCaseTest >> tearDown [

	directory ifNotNil: [ :temporary | temporary ensureDeleteAll ].
	super tearDown
]

{ #category : 'private' }
ORTOperatorCaseTest >> tensorNamed: aName shape: aShape offset: anOffset [
	"The shape is copied, as STON refuses to write a literal twice."

	^ {
		  ('name' -> aName).
		  ('type' -> 'float').
		  ('shape' -> aShape copy).
		  ('offset' -> anOffset).
		  ('length' -> 8) } asDictionary
]

{ #category : 'tests - nested values' }
ORTOperatorCaseTest >> testAbsentAndEmptyAreNotTheSame [
	"Neither one passes for the other."

	| several absent empty checked |
	several := [ :name | self absentNamed: name type: 'optional(seq(tensor(float)))' ].
	empty := [ :name | self sequenceNamed: name from: #(  ) ].
	absent := self absentNamed: 'pair' type: 'optional(tensor(float))'.
	checked := self
		           caseOf: ORTTestModels optionals
		           inputs: {
				           absent.
				           (several value: 'several') }
		           outputs: { (several value: 'sameSeveral') }.
	self assertEmpty: checked differences.
	checked := self
		           caseOf: ORTTestModels optionals
		           inputs: {
				           absent.
				           (several value: 'several') }
		           outputs: { (empty value: 'sameSeveral') }.
	self assert: checked differences asArray equals: #( 'kind of sameSeveral: ''absent'' in Pharo, ''sequence'' in Python' ).
	checked := self
		           caseOf: ORTTestModels optionals
		           inputs: {
				           absent.
				           (empty value: 'several') }
		           outputs: { (several value: 'sameSeveral') }.
	self assert: checked differences asArray equals: #( 'kind of sameSeveral: ''sequence'' in Pharo, ''absent'' in Python' )
]

{ #category : 'tests - nested values' }
ORTOperatorCaseTest >> testEmptyInputIsNamed [
	"The C API cannot make it. The case runs with another one, and never counts as a good one."

	| checked |
	checked := self
		           caseOf: ORTTestModels sequences
		           inputs: { (self sequenceNamed: 'tensors' from: #(  )) }
		           outputs: { (self sequenceNamed: 'same' from: #(  )) }.
	self assertEmpty: checked differences.
	self assert: checked limitation equals: 'the input tensors is an empty seq(tensor(float))'.
	self deny: checked isAsExpected.
	"A difference still shows."
	checked := self
		           caseOf: ORTTestModels sequences
		           inputs: { (self sequenceNamed: 'tensors' from: #(  )) }
		           outputs: { (self sequenceNamed: 'same' from: #( #( 1 2 ) )) }.
	self assert: (self kindsOfDifferencesOf: checked) equals: #( 'size of same' )
]

{ #category : 'tests' }
ORTOperatorCaseTest >> testOnlyPharoFails [

	| differences |
	self breakTheModel.
	differences := self differencesWithOutput: (self tensorNamed: 'sum' shape: #( 1 2 ) offset: 8).
	self assert: differences size equals: 1.
	self assert: (differences first beginsWith: 'only Pharo fails')
]

{ #category : 'tests' }
ORTOperatorCaseTest >> testOnlyPythonFails [

	| differences error |
	error := {
		         ('step' -> 'run').
		         ('code' -> 1).
		         ('message' -> 'no') } asDictionary.
	differences := self differencesWith: { ('error' -> error) } asDictionary.
	self assert: differences asArray equals: #( 'only Python fails: no' )
]

{ #category : 'tests' }
ORTOperatorCaseTest >> testOtherBytes [

	| differences |
	differences := self differencesWithOutput: (self tensorNamed: 'sum' shape: #( 1 2 ) offset: 0).
	self assert: differences size equals: 1.
	self assert: (differences first beginsWith: 'bytes of sum')
]

{ #category : 'tests' }
ORTOperatorCaseTest >> testOtherError [

	| differences error |
	self breakTheModel.
	error := {
		         ('step' -> 'run').
		         ('code' -> 1).
		         ('message' -> 'no') } asDictionary.
	differences := self differencesWith: { ('error' -> error) } asDictionary.
	self
		assert: (differences collect: [ :each | each copyUpTo: $: ] as: Array)
		equals: #( 'step of the error' 'code of the error' 'message of the error' )
]

{ #category : 'tests' }
ORTOperatorCaseTest >> testOtherInTheBackgroundOnly [
	"The second way is compared too: here it gets another input."

	| checked |
	checked := self
		           caseOf: ORTTestModels sequences
		           inputs: { (self sequenceNamed: 'tensors' from: #( #( 1 2 ) )) }
		           outputs: { (self sequenceNamed: 'same' from: #( #( 1 2 ) )) }.
	self assertEmpty: checked differences.
	self assert: checked reached asArray equals: #( #run: #runAsync: ).
	checked check: #runAsync: with: [ :session :inputs :names |
		ORTSequence from: #( #( 1 3 ) ) type: #float do: [ :other | (session runAsync: { ('tensors' -> other) } outputs: names) wait ] ].
	self assert: (self kindsOfDifferencesOf: checked) equals: #( 'with #runAsync' ).
	self assert: (checked differences first includesSubstring: 'bytes of same[1]')
]

{ #category : 'tests - nested values' }
ORTOperatorCaseTest >> testOtherMap [

	| number checked |
	number := 2 ** 53 + 1.
	checked := self
		           scoresCaseWithKeys: {
				           -4.
				           number }
		           values: #( 0.75 0.25 ).
	self assertEmpty: checked differences.
	self assert: checked isAsExpected.
	"An entry is not there."
	checked := self scoresCaseWithKeys: { number } values: #( 0.25 ).
	self
		assert: checked differences first
		equals: 'keys of byNumber[1]: #(-4 9007199254740993) in Pharo, #(9007199254740993) in Python'.
	"The nearest double of the number."
	checked := self
		           scoresCaseWithKeys: {
				           -4.
				           (number - 1) }
		           values: #( 0.75 0.25 ).
	self assert: (self kindsOfDifferencesOf: checked) equals: #( 'keys of byNumber[1]' ).
	"The values of the two keys are exchanged."
	checked := self
		           scoresCaseWithKeys: {
				           -4.
				           number }
		           values: #( 0.25 0.75 ).
	self assert: (self kindsOfDifferencesOf: checked) equals: #( 'bytes of byNumber[1] values' )
]

{ #category : 'tests - nested values' }
ORTOperatorCaseTest >> testOtherSequence [

	| checked |
	checked := self sequencesCaseWith: #( #( 1 2 ) #( 3 4 ) ).
	self assertEmpty: checked differences.
	self assert: checked isAsExpected.
	{
		(#( #( 3 4 ) #( 1 2 ) ) -> #( 'bytes of same[1]' 'bytes of same[2]' )).
		(#( #( 1 2 ) ) -> #( 'size of same' )).
		(#( #( 1 2 ) #( 3 4 ) #( 5 6 ) ) -> #( 'size of same' )).
		(#( #( 1 2 ) #( 3 4 5 ) ) -> #( 'shape of same[2]' 'bytes of same[2]' )).
		(#(  ) -> #( 'size of same' )) } do: [ :each |
		self assert: (self kindsOfDifferencesOf: (self sequencesCaseWith: each key)) equals: each value ]
]

{ #category : 'tests' }
ORTOperatorCaseTest >> testOtherShape [

	| differences |
	differences := self differencesWithOutput: (self tensorNamed: 'sum' shape: #( 2 1 ) offset: 8).
	self assert: differences size equals: 1.
	self assert: (differences first beginsWith: 'shape of sum')
]

{ #category : 'tests' }
ORTOperatorCaseTest >> testOtherType [

	| differences |
	differences := self differencesWithOutput: ((self tensorNamed: 'sum' shape: #( 1 2 ) offset: 8)
			                at: 'type' put: 'int32';
			                yourself).
	self assert: differences size equals: 1.
	self assert: (differences first beginsWith: 'type of sum')
]

{ #category : 'tests - nested values' }
ORTOperatorCaseTest >> testOtherTypeOfSequence [

	| other checked |
	other := (self sequenceNamed: 'same' from: #(  ))
		         at: 'type' put: 'seq(tensor(double))';
		         yourself.
	checked := self caseOf: ORTTestModels sequences inputs: { (self sequenceNamed: 'tensors' from: #(  )) } outputs: { other }.
	self assert: (self kindsOfDifferencesOf: checked) equals: #( 'type of same' )
]

{ #category : 'tests' }
ORTOperatorCaseTest >> testSame [

	self assertEmpty: (self differencesWithOutput: (self tensorNamed: 'sum' shape: #( 1 2 ) offset: 8))
]

{ #category : 'private' }
ORTOperatorCaseTest >> valueNamed: aName type: aSymbol values: values [
	"A tensor with one dimension. Its bytes go to the end of the file."

	| bytes offset |
	bytes := (ORTElementType named: aSymbol) encode: values.
	offset := content size.
	content := content , bytes.
	^ {
		  ('name' -> aName).
		  ('type' -> aSymbol asString).
		  ('shape' -> { values size }).
		  ('offset' -> offset).
		  ('length' -> bytes size) } asDictionary
]
