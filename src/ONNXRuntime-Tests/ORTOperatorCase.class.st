"
I am one operator test case of ONNX, as scripts/operator_cases.py writes it: a model, its inputs, and what the official Python binding gave for them. I run the model from Pharo in two ways, with #run: and with #runAsync:, and say how each result differs from the one of Python. A sequence, a map and an optional value are compared down to each tensor that they hold.

Example:

	(ORTOperatorCase in: 'cases/test_add' asFileReference) check differences ""nothing: Pharo gives the same""

The C API cannot make every input that Python can. Then I say which one, and run the model with the same value made in another way.

Instance variables:
- directory: where my files are
- description: the content of case.json
- content: the content of tensors.bin, the elements of my tensors
- differences: strings, filled by #check
- limitation: what the C API cannot make, filled by #check, or nil
- way: the message that runs the model now
- reached: the ways in which ONNX Runtime got as far as running the model, filled by #check
"
Class {
	#name : 'ORTOperatorCase',
	#superclass : 'Object',
	#instVars : [
		'directory',
		'description',
		'content',
		'differences',
		'limitation',
		'way',
		'reached'
	],
	#category : 'ONNXRuntime-Tests-Operators',
	#package : 'ONNXRuntime-Tests',
	#tag : 'Operators'
}

{ #category : 'instance creation' }
ORTOperatorCase class >> in: aDirectory [

	^ self new
		  directory: aDirectory;
		  yourself
]

{ #category : 'private' }
ORTOperatorCase >> bytesOf: aDictionary [

	| offset |
	offset := aDictionary at: 'offset'.
	^ content copyFrom: offset + 1 to: offset + (aDictionary at: 'length')
]

{ #category : 'checking' }
ORTOperatorCase >> check [
	"Run the model as Python did, in both ways. Each one has a session of its own: some operators take random numbers, and go on with the next ones in the next run."

	self
		check: #run: with: [ :session :inputs :names | session run: inputs outputs: names ];
		check: #runAsync: with: [ :session :inputs :names | (session runAsync: inputs outputs: names) wait ]
]

{ #category : 'checking' }
ORTOperatorCase >> check: aSelector with: aBlock [

	way := aSelector.
	[ (ORTSession onBytes: self model options: self options) closeAfter: [ :session | self checkRunOf: session with: aBlock ] ]
		on: ORTStatusError
		do: [ :error | self checkError: error ]
]

{ #category : 'checking' }
ORTOperatorCase >> checkError: anError [
	"Python must have failed at the same step, for the same reason."

	| expected |
	anError function = 'Run' ifTrue: [ reached add: way ].
	expected := self pythonError.
	expected ifNil: [ ^ self differ: 'only Pharo fails: ' , anError messageText ].
	self
		compare: (anError function = 'Run'
				 ifTrue: [ 'run' ]
				 ifFalse: [ 'open' ])
		with: (expected at: 'step')
		as: 'step of the error'.
	self compare: anError code with: (expected at: 'code') as: 'code of the error'.
	self compare: anError runtimeMessage with: (expected at: 'message') as: 'message of the error'
]

{ #category : 'checking' }
ORTOperatorCase >> checkMap: aMap from: aDictionary [
	"The same keys, and the same bytes for the value of each one. Python and I read the entries in the order of the library."

	self compare: aMap keys with: (self elementsOf: (aDictionary at: 'keys')) as: 'keys of ' , (aDictionary at: 'name').
	ORTTensor
		fromArray: aMap values
		shape: { aMap values size }
		type: aMap valueType itemType type
		do: [ :values | self checkTensor: values from: (aDictionary at: 'values') ]
]

{ #category : 'checking' }
ORTOperatorCase >> checkOutputs: aDictionary [
	"The names too: an output that is not there is a difference."

	| outputs |
	outputs := (description at: 'python') at: 'outputs' ifAbsent: [ ^ self ].
	self compare: aDictionary keys asArray with: (outputs collect: [ :each | each at: 'name' ] as: Array) as: 'names of the outputs'.
	outputs do: [ :each | aDictionary at: (each at: 'name') ifPresent: [ :value | self checkValue: value from: each ] ]
]

{ #category : 'checking' }
ORTOperatorCase >> checkRunOf: aSession with: aBlock [

	| inputs results |
	inputs := OrderedDictionary new.
	results := [
		           (description at: 'inputs') do: [ :each |
				           inputs at: (each at: 'name') put: (self valueFrom: each for: aSession).
				           self checkValue: (inputs at: (each at: 'name')) from: each ].
		           aBlock value: aSession value: inputs value: ((description at: 'expected') collect: [ :each | each at: 'name' ]) ]
		           ensure: [ inputs do: [ :each | each close ] ].
	reached add: way.
	self pythonError ifNotNil: [ :error | self differ: 'only Python fails: ' , (error at: 'message') ].
	[ self checkOutputs: results ] ensure: [ results do: [ :each | each close ] ]
]

{ #category : 'checking' }
ORTOperatorCase >> checkSequence: aSequence from: aDictionary [
	"The same number of values, and the same value at each place."

	| items |
	items := aDictionary at: 'sequence'.
	self compare: aSequence size with: items size as: 'size of ' , (aDictionary at: 'name').
	1 to: (aSequence size min: items size) do: [ :index |
	(aSequence at: index) closeAfter: [ :value | self checkValue: value from: (items at: index) ] ]
]

{ #category : 'checking' }
ORTOperatorCase >> checkTensor: aTensor from: aDictionary [
	"The same type, the same shape and the same bytes as in Python."

	| name |
	name := aDictionary at: 'name'.
	self compare: aTensor type asString with: (aDictionary at: 'type') as: 'type of ' , name.
	self compare: aTensor shape with: (aDictionary at: 'shape') asArray as: 'shape of ' , name.
	aTensor type = #string
		ifTrue: [ self compare: aTensor values with: (aDictionary at: 'strings' ifAbsent: [ #(  ) ]) asArray as: 'strings of ' , name ]
		ifFalse: [ self compare: aTensor bytes with: (self bytesOf: aDictionary) as: 'bytes of ' , name ].
	self checkValuesOf: aTensor from: aDictionary
]

{ #category : 'checking' }
ORTOperatorCase >> checkValue: anORTValue from: aDictionary [
	"The same value as in Python: of the same kind, then the same in all that it holds."

	| kind |
	kind := self kindOf: aDictionary.
	kind = (self kindOfValue: anORTValue) ifFalse: [
		^ self compare: (self kindOfValue: anORTValue) with: kind as: 'kind of ' , (aDictionary at: 'name') ].
	kind = 'absent' ifTrue: [ ^ self ].
	kind = 'shape' ifTrue: [ ^ self checkTensor: anORTValue from: aDictionary ].
	self compare: anORTValue valueType description with: (aDictionary at: 'type') as: 'type of ' , (aDictionary at: 'name').
	kind = 'sequence'
		ifTrue: [ self checkSequence: anORTValue from: aDictionary ]
		ifFalse: [ self checkMap: anORTValue from: aDictionary ]
]

{ #category : 'checking' }
ORTOperatorCase >> checkValuesOf: aTensor from: aDictionary [
	"The elements read as Pharo values make the same tensor again. The bits of a NaN are lost, as Pharo has only one: tensors that hold some are compared by what their elements print."

	| values aspect |
	values := aTensor values.
	aspect := (aTensor type = #string or: [ values anySatisfy: [ :each | each isFloat and: [ each isNaN ] ] ])
		          ifTrue: [ [ :tensor | tensor values collect: [ :each | each printString ] ] ]
		          ifFalse: [ [ :tensor | tensor bytes ] ].
	ORTTensor
		fromArray: values
		shape: aTensor shape
		type: aTensor type
		do: [ :copy |
			self compare: (aspect value: copy) with: (aspect value: aTensor) as: 'values written again of ' , (aDictionary at: 'name') ]
]

{ #category : 'private' }
ORTOperatorCase >> compare: anObject with: expected as: aString [

	anObject = expected ifFalse: [
			self differ: ('{1}: {2} in Pharo, {3} in Python' format: {
						 aString.
						 (anObject printStringLimitedTo: 100).
						 (expected printStringLimitedTo: 100) }) ]
]

{ #category : 'private' }
ORTOperatorCase >> differ: aString [
	"What differs in both ways is there once."

	way = #run: ifTrue: [ ^ differences add: aString ].
	(differences includes: aString) ifFalse: [
			differences add: ('with #{1}, {2}' format: {
						 way.
						 aString }) ]
]

{ #category : 'accessing' }
ORTOperatorCase >> differences [

	^ differences
]

{ #category : 'initialization' }
ORTOperatorCase >> directory: aDirectory [

	directory := aDirectory.
	description := STONJSON fromString: (directory / 'case.json') contents.
	content := directory / 'tensors.bin' binaryReadStreamDo: [ :stream | stream upToEnd ]
]

{ #category : 'private' }
ORTOperatorCase >> elementsOf: aDictionary [
	"The elements of a tensor of the file, as Pharo objects."

	^ (self tensorFrom: aDictionary) closeAfter: [ :tensor | tensor values ]
]

{ #category : 'initialization' }
ORTOperatorCase >> initialize [

	super initialize.
	differences := OrderedCollection new.
	reached := OrderedCollection new
]

{ #category : 'testing' }
ORTOperatorCase >> isAsExpected [
	"Whether the model runs with the inputs of ONNX and gives what ONNX expects."

	^ limitation isNil and: [ self pythonError isNil and: [ self unexpected isEmpty ] ]
]

{ #category : 'testing' }
ORTOperatorCase >> isDense [
	"Whether all my values are dense tensors."

	^ self nested isNil
]

{ #category : 'testing' }
ORTOperatorCase >> isRefusedAt: aString [
	"Whether the runtime refuses me at this step, 'open' or 'run', from Python too."

	^ self pythonError isNotNil and: [ (self pythonError at: 'step') = aString ]
]

{ #category : 'private' }
ORTOperatorCase >> kindOf: aDictionary [
	"The key that only this kind of value has in the file."

	^ #( 'absent' 'sequence' 'keys' 'shape' ) detect: [ :each | aDictionary includesKey: each ]
]

{ #category : 'private' }
ORTOperatorCase >> kindOfValue: anORTValue [
	"The same for a native value."

	| type |
	anORTValue isAbsent ifTrue: [ ^ 'absent' ].
	type := anORTValue valueType.
	type isSequence ifTrue: [ ^ 'sequence' ].
	^ type isMap
		  ifTrue: [ 'keys' ]
		  ifFalse: [ 'shape' ]
]

{ #category : 'accessing' }
ORTOperatorCase >> limitation [
	"Which of my inputs the C API cannot make, or nil."

	^ limitation
]

{ #category : 'accessing' }
ORTOperatorCase >> model [

	^ directory / 'model.onnx' binaryReadStreamDo: [ :stream | stream upToEnd ]
]

{ #category : 'accessing' }
ORTOperatorCase >> name [

	^ description at: 'name'
]

{ #category : 'accessing' }
ORTOperatorCase >> nested [
	"The first value of the model that is no dense tensor, with its type, or nil."

	^ description at: 'nested' ifAbsent: [ nil ]
]

{ #category : 'accessing' }
ORTOperatorCase >> options [

	| options |
	options := description at: 'options'.
	^ ORTSessionOptions new
		  intraOpThreads: (options at: 'intraOpThreads');
		  interOpThreads: (options at: 'interOpThreads');
		  optimizationLevel: (options at: 'optimization') asSymbol;
		  yourself
]

{ #category : 'accessing' }
ORTOperatorCase >> outcome [
	"What became of me, in a few words."

	differences ifNotEmpty: [ ^ 'Pharo and Python differ' ].
	self pythonError ifNotNil: [ :error |
			^ 'refused in both, step {1}, code {2}' format: {
					  (error at: 'step').
					  (error at: 'code') } ].
	limitation ifNotNil: [ ^ 'the C API cannot make an input, see above' ].
	^ self unexpected
		  ifEmpty: [ 'the same as Python, and what ONNX expects' ]
		  ifNotEmpty: [ 'the same as Python, but not what ONNX expects' ]
]

{ #category : 'accessing' }
ORTOperatorCase >> pythonError [
	"A dictionary with the step, the code and the message, or nil when Python ran the model."

	^ (description at: 'python') at: 'error' ifAbsent: [ nil ]
]

{ #category : 'accessing' }
ORTOperatorCase >> reached [
	"The messages, #run: and #runAsync:, with which ONNX Runtime got as far as running my model. Its run can have failed."

	^ reached
]

{ #category : 'private' }
ORTOperatorCase >> sequenceFrom: aDictionary for: aSession [
	"The C API makes no empty sequence. I check that it is so, and take one that a model makes."

	| items type |
	(aDictionary at: 'sequence') ifEmpty: [
			type := (aSession inputs detect: [ :each | each name = (aDictionary at: 'name') ]) valueType.
			type isOptional ifTrue: [ type := type itemType ].
			[
				type valueFrom: #(  ) in: ORTRuntime current.
				^ self differ: 'an empty sequence was made' ]
				on: ORTEmptySequenceError
				do: [ :error |
						limitation := 'the input {1} is an empty {2}' format: {
								              (aDictionary at: 'name').
								              type description } ].
			^ ORTSequence emptyOf: type itemType type ].
	items := OrderedCollection new.
	^ [
		  (aDictionary at: 'sequence') do: [ :each | items add: (self valueFrom: each for: aSession) ].
		  ORTSequence withAll: items ] ensure: [ items do: [ :each | each close ] ]
]

{ #category : 'private' }
ORTOperatorCase >> tensorFrom: aDictionary [

	| shape type |
	shape := aDictionary at: 'shape'.
	type := (aDictionary at: 'type') asSymbol.
	^ type = #string
		  ifTrue: [ ORTTensor fromArray: (aDictionary at: 'strings') shape: shape type: type ]
		  ifFalse: [ ORTTensor fromBytes: (self bytesOf: aDictionary) shape: shape type: type ]
]

{ #category : 'accessing' }
ORTOperatorCase >> unexpected [
	"How the outputs of Python differ from the ones that ONNX expects, by its own tolerances."

	^ description at: 'unexpected' ifAbsent: [ #(  ) ]
]

{ #category : 'private' }
ORTOperatorCase >> valueFrom: aDictionary for: aSession [
	"The native value that the file describes."

	| kind |
	kind := self kindOf: aDictionary.
	kind = 'shape' ifTrue: [ ^ self tensorFrom: aDictionary ].
	kind = 'sequence' ifTrue: [ ^ self sequenceFrom: aDictionary for: aSession ].
	kind = 'absent' ifTrue: [
		^ ORTAbsentValue of: (aSession inputs detect: [ :each | each name = (aDictionary at: 'name') ]) valueType ].
	^ ORTMap
		  from:
		  (Dictionary newFromKeys: (self elementsOf: (aDictionary at: 'keys')) andValues: (self elementsOf: (aDictionary at: 'values')))
		  keyType: ((aDictionary at: 'keys') at: 'type') asSymbol
		  valueType: ((aDictionary at: 'values') at: 'type') asSymbol
]
