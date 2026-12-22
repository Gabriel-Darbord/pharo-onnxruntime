"
I am one operator test case of ONNX, as scripts/operator_cases.py writes it: a model, its inputs, and what the official Python binding gave for them. I run the model from Pharo and say how the result differs from the one of Python.

Example:

	(ORTOperatorCase in: 'cases/test_add' asFileReference) check differences ""nothing: Pharo gives the same""

Instance variables:
- directory: where my files are
- description: the content of case.json
- content: the content of tensors.bin, the elements of my tensors
- differences: strings, filled by #check
"
Class {
	#name : 'ORTOperatorCase',
	#superclass : 'Object',
	#instVars : [
		'directory',
		'description',
		'content',
		'differences'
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
	"Run the model as Python did."

	[
		(ORTSession onBytes: self model options: self options) closeAfter: [ :session |
				self isDense
					ifTrue: [ self checkRunOf: session ]
					ifFalse: [ self checkRefusalOf: session ] ] ]
		on: ORTStatusError
		do: [ :error | self checkError: error ]
]

{ #category : 'checking' }
ORTOperatorCase >> checkError: anError [
	"Python must have failed at the same step, for the same reason."

	| expected |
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
ORTOperatorCase >> checkOutput: aTensor from: aDictionary [
	"The same type, the same shape and the same bytes as in Python."

	| name |
	name := aDictionary at: 'name'.
	self compare: aTensor type asString with: (aDictionary at: 'type') as: 'type of ' , name.
	self compare: aTensor shape with: (aDictionary at: 'shape') asArray as: 'shape of ' , name.
	aTensor type = #string
		ifTrue: [ self compare: aTensor values with: (aDictionary at: 'strings') asArray as: 'strings of ' , name ]
		ifFalse: [ self compare: aTensor bytes with: (self bytesOf: aDictionary) as: 'bytes of ' , name ].
	self checkValuesOf: aTensor from: aDictionary
]

{ #category : 'checking' }
ORTOperatorCase >> checkRefusalOf: aSession [
	"A value that is no dense tensor: Pharo says so, with its type."

	| type |
	type := self reason copyAfterLast: Character space.
	[
		aSession inputs , aSession outputs do: [ :each | each elementType ].
		self differ: 'no error for ' , type ]
		on: ORTUnsupportedTypeError
		do: [ :error | (error messageText includesSubstring: type) ifFalse: [ self differ: 'the error does not name ' , type ] ]
]

{ #category : 'checking' }
ORTOperatorCase >> checkRunOf: aSession [

	| inputs results |
	inputs := (description at: 'inputs') collect: [ :each | (each at: 'name') -> (self tensorFrom: each) ].
	inputs with: (description at: 'inputs') do: [ :input :each | self checkValuesOf: input value from: each ].
	results := [ aSession run: inputs outputs: ((description at: 'expected') collect: [ :each | each at: 'name' ]) ] ensure: [
		           inputs do: [ :each | each value close ] ].
	self pythonError ifNotNil: [ :error | self differ: 'only Python fails: ' , (error at: 'message') ].
	((description at: 'python') at: 'outputs' ifAbsent: [ #(  ) ]) do: [ :each |
		self checkOutput: (results at: (each at: 'name')) from: each ].
	results do: [ :each | each close ]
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

	differences add: aString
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

{ #category : 'initialization' }
ORTOperatorCase >> initialize [

	super initialize.
	differences := OrderedCollection new
]

{ #category : 'testing' }
ORTOperatorCase >> isAsExpected [
	"Whether the model runs and gives what ONNX expects."

	^ self isDense and: [ self pythonError isNil and: [ self unexpected isEmpty ] ]
]

{ #category : 'testing' }
ORTOperatorCase >> isDense [

	^ self reason isNil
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
ORTOperatorCase >> pythonError [
	"A dictionary with the step, the code and the message, or nil when Python ran the model."

	^ (description at: 'python') at: 'error' ifAbsent: [ nil ]
]

{ #category : 'accessing' }
ORTOperatorCase >> reason [
	"Why my outputs are not compared, or nil."

	^ description at: 'notDense' ifAbsent: [ nil ]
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
