"
I run the operator test cases of ONNX from Pharo and compare each one with what Python gives on the same machine.

The environment variable ONNXRUNTIME_CASES names the directory where scripts/operator_cases.py wrote them. When ONNXRUNTIME_REPORT names a file, I write there what happened to each case.
"
Class {
	#name : 'ORTOperatorCasesTest',
	#superclass : 'ORTTestCase',
	#category : 'ONNXRuntime-Tests-Operators',
	#package : 'ONNXRuntime-Tests',
	#tag : 'Operators'
}

{ #category : 'private' }
ORTOperatorCasesTest >> casesDirectory [

	^ OSEnvironment current
		  at: 'ONNXRUNTIME_CASES'
		  ifPresent: [ :path | path asFileReference ]
		  ifAbsent: [ self skipFor: 'ONNXRUNTIME_CASES must name the directory where scripts/operator_cases.py wrote the cases' ]
]

{ #category : 'tests' }
ORTOperatorCasesTest >> testSameAsPython [
	"The script writes 1,884 cases, and at least 1,591 of them give what ONNX expects. Fewer means that it loses some. Each model that opens is run in both ways. The C API lacks one thing that Python has: it cannot make an empty sequence."

	| report opened |
	self timeLimit: 10 minutes.
	self needLibrary.
	report := ORTOperatorReport on: self casesDirectory.
	self write: report markdown.
	self assertEmpty: (report different collect: [ :each | each name -> each differences first ]).
	self assert: report cases size equals: 1884.
	self assert: (report cases collect: [ :each | each name ] as: Set) size equals: 1884.
	self assert: report nested size equals: 29.
	self assert: (report limited collect: [ :each | each name ]) equals: #( 'test_loop13_seq' ).
	self assert: report asExpected size >= 1591.
	opened := 1884 - (report refusedAt: 'open') size.
	self assert: (report reachedWith: #run:) size equals: opened.
	self assert: (report reachedWith: #runAsync:) size equals: opened
]

{ #category : 'private' }
ORTOperatorCasesTest >> write: aString [

	OSEnvironment current at: 'ONNXRUNTIME_REPORT' ifPresent: [ :path |
			path asFileReference
				ensureDelete;
				writeStreamDo: [ :stream | stream nextPutAll: aString ] ]
]
