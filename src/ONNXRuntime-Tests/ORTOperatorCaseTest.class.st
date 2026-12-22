"
I check that an operator case tells the differences: a comparison that finds nothing must be able to find something. I write small cases of my own, with a model of ORTTestModels.
"
Class {
	#name : 'ORTOperatorCaseTest',
	#superclass : 'ORTTestCase',
	#instVars : [
		'directory'
	],
	#category : 'ONNXRuntime-Tests-Operators',
	#package : 'ONNXRuntime-Tests',
	#tag : 'Operators'
}

{ #category : 'private' }
ORTOperatorCaseTest >> breakTheModel [

	(directory / 'model.onnx')
		ensureDelete;
		binaryWriteStreamDo: [ :stream | stream nextPutAll: #[ 1 2 3 ] ]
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

{ #category : 'running' }
ORTOperatorCaseTest >> setUp [

	super setUp.
	self needLibrary.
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

{ #category : 'tests' }
ORTOperatorCaseTest >> testSame [

	self assertEmpty: (self differencesWithOutput: (self tensorNamed: 'sum' shape: #( 1 2 ) offset: 8))
]
