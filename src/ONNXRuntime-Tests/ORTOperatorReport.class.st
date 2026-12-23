"
I run all the operator test cases of a directory that scripts/operator_cases.py wrote, and say what happened to each of them. No case disappears: each one is in one line of my table, and the ones with an input that the C API cannot make are named apart.

Example:

	report := ORTOperatorReport on: 'cases' asFileReference.
	report different. ""the cases for which Pharo and Python do not agree""
	report markdown

Instance variables:
- index: the content of cases.json
- cases: an array of ORTOperatorCase, checked
"
Class {
	#name : 'ORTOperatorReport',
	#superclass : 'Object',
	#instVars : [
		'index',
		'cases'
	],
	#category : 'ONNXRuntime-Tests-Operators',
	#package : 'ONNXRuntime-Tests',
	#tag : 'Operators'
}

{ #category : 'instance creation' }
ORTOperatorReport class >> on: aDirectory [
	"Run the cases of a directory."

	^ self new
		  runIn: aDirectory;
		  yourself
]

{ #category : 'accessing' }
ORTOperatorReport >> asExpected [
	"The cases that run and give what ONNX expects, by its own tolerances."

	^ cases select: [ :each | each isAsExpected ]
]

{ #category : 'accessing' }
ORTOperatorReport >> cases [

	^ cases
]

{ #category : 'accessing' }
ORTOperatorReport >> different [
	"The cases for which Pharo does not do what Python does. There should be none."

	^ cases reject: [ :each | each differences isEmpty ]
]

{ #category : 'accessing' }
ORTOperatorReport >> failing [
	"The cases that the runtime itself refuses, from Python too."

	^ cases select: [ :each | each pythonError isNotNil ]
]

{ #category : 'accessing' }
ORTOperatorReport >> limited [
	"The cases with an input that the C API cannot make. They count as nothing else."

	^ cases select: [ :each | each limitation isNotNil ]
]

{ #category : 'printing' }
ORTOperatorReport >> list: someCases titled: aTitle describedBy: aBlock on: aStream [

	someCases ifEmpty: [ ^ self ].
	aStream
		lf;
		nextPutAll: '## ';
		nextPutAll: aTitle;
		lf;
		lf.
	someCases do: [ :each |
			aStream
				nextPutAll: ('- `{1}`: {2}' format: {
								 each name.
								 (self shorten: (aBlock value: each)) });
				lf ]
]

{ #category : 'printing' }
ORTOperatorReport >> markdown [

	^ String streamContents: [ :stream |
			  self
				  summaryOn: stream;
				  list: self different
				  titled: 'Pharo and Python differ'
				  describedBy: [ :each | '; ' join: each differences ]
				  on: stream;
				  list: self limited
				  titled: 'The C API cannot make an input'
				  describedBy: [ :each |
						  '{1}. With an empty sequence that a model makes, the output is {2} Python.' format: {
									  each limitation.
									  (each differences isEmpty
										   ifTrue: [ 'the same as in' ]
										   ifFalse: [ 'not the one of' ]) } ]
				  on: stream;
				  list: self nested
				  titled: 'Sequences and optional values'
				  describedBy: [ :each |
						  '{1}: {2}' format: {
									  each nested.
									  each outcome } ]
				  on: stream;
				  list: self unexpected
				  titled: 'The runtime gives something else than ONNX expects'
				  describedBy: [ :each | '; ' join: each unexpected ]
				  on: stream;
				  list: self failing
				  titled: 'The runtime refuses the case'
				  describedBy: [ :each | each pythonError at: 'message' ]
				  on: stream ]
]

{ #category : 'accessing' }
ORTOperatorReport >> nested [
	"The cases with a value that is no dense tensor."

	^ cases reject: [ :each | each isDense ]
]

{ #category : 'private' }
ORTOperatorReport >> rowsFor: someCases [
	"Each case is in one of the last four rows."

	^ {
		  ('... that give what ONNX expects' -> (someCases select: [ :each | each isAsExpected ])).
		  ('... that give something else than ONNX expects' -> (someCases intersection: self unexpected)).
		  ('... that the runtime refuses' -> (someCases intersection: self failing)).
		  ('... with an input that the C API cannot make' -> (someCases intersection: self limited)) }
]

{ #category : 'initialization' }
ORTOperatorReport >> runIn: aDirectory [

	index := STONJSON fromString: (aDirectory / 'cases.json') contents.
	cases := (index at: 'cases')
		         collect: [ :name |
				         (ORTOperatorCase in: aDirectory / name)
					         check;
					         yourself ]
		         as: Array
]

{ #category : 'private' }
ORTOperatorReport >> shorten: aString [
	"One line, without the folders of the machine that built the library."

	^ (aString lines first copyWithRegex: '/[^ ]*/onnxruntime/core/' matchesReplacedWith: 'onnxruntime/core/')
		  truncateWithElipsisTo: 200
]

{ #category : 'printing' }
ORTOperatorReport >> summaryOn: aStream [

	| dense |
	dense := cases select: [ :each | each isDense ].
	{
		('# The operator cases of ONNX ' , (index at: 'onnx')).
		''.
		('Run with ONNX Runtime {1} on {2}.' format: {
				 (index at: 'onnxruntime').
				 (index at: 'platform') }).
		''.
		'| Cases | Number |'.
		'| --- | --- |' } do: [ :line |
			aStream
				nextPutAll: line;
				lf ].
	{
		('All, each one compared with Python' -> cases).
		('Only dense tensors' -> dense) } , (self rowsFor: dense) , { ('Sequences and optional values' -> self nested) }
	, (self rowsFor: self nested) , { ('**Pharo and Python differ**' -> self different) } do: [ :each |
			aStream
				nextPutAll: ('| {1} | {2} |' format: {
								 each key.
								 each value size });
				lf ]
]

{ #category : 'accessing' }
ORTOperatorReport >> unexpected [
	"The cases that run, and for which the runtime gives something else than ONNX expects."

	^ cases reject: [ :each | each unexpected isEmpty ]
]
