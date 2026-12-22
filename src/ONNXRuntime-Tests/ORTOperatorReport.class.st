"
I run all the operator test cases of a directory that scripts/operator_cases.py wrote, and say what happened to each of them. No case disappears: the ones that are not compared are named with their reason.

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
	"The cases with dense tensors only that the runtime itself refuses, from Python too."

	^ cases select: [ :each | each isDense and: [ each pythonError isNotNil ] ]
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
				  list: self unexpected
				  titled: 'The runtime gives something else than ONNX expects'
				  describedBy: [ :each | '; ' join: each unexpected ]
				  on: stream;
				  list: self failing
				  titled: 'The runtime refuses the case'
				  describedBy: [ :each | each pythonError at: 'message' ]
				  on: stream;
				  list: self notCompared
				  titled: 'Not compared: a value is no dense tensor'
				  describedBy: [ :each | each reason ]
				  on: stream ]
]

{ #category : 'accessing' }
ORTOperatorReport >> notCompared [

	^ cases reject: [ :each | each isDense ]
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
		('All' -> cases).
		('Only dense tensors, so compared with Python' -> (cases select: [ :each | each isDense ])).
		('... that give what ONNX expects' -> self asExpected).
		('... that give something else than ONNX expects' -> self unexpected).
		('... that the runtime refuses' -> self failing).
		('Other values, so not compared' -> self notCompared).
		('**Pharo and Python differ**' -> self different) } do: [ :each |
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
