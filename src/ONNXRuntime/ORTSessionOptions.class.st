"
I say how a session runs its model. What you do not set is left to ONNX Runtime, which takes one thread for each core and every optimization.

Example:

	ORTSession
		onFile: 'model.onnx'
		options: (ORTSessionOptions new
				 intraOpThreads: 2;
				 optimizationLevel: #basic;
				 yourself)

The optimization levels are #none, #basic, #extended, #layout and #all. Each one adds to the one before.

Instance variables:
- intraOpThreads: how many threads share the work of one operator, or nil
- interOpThreads: how many operators run at the same time, or nil
- optimizationLevel: a symbol, or nil
"
Class {
	#name : 'ORTSessionOptions',
	#superclass : 'Object',
	#instVars : [
		'intraOpThreads',
		'interOpThreads',
		'optimizationLevel'
	],
	#category : 'ONNXRuntime-Sessions',
	#package : 'ONNXRuntime',
	#tag : 'Sessions'
}

{ #category : 'private' }
ORTSessionOptions >> checkThreads: aNumber [

	(aNumber isInteger and: [ aNumber between: 0 and: 16r7FFFFFFF ]) ifFalse: [
		ORTError signal: ('A number of threads is an integer, 0 or more, not {1}' format: { aNumber printString }) ]
]

{ #category : 'calling' }
ORTSessionOptions >> createIn: aRuntime [
	"The address of native options that say what I say. The caller releases them."

	| address |
	(self isSingleThreadAsked and: [ intraOpThreads ~= 1 or: [ interOpThreads ~= 1 ] ]) ifTrue: [
			^ self copy
				  intraOpThreads: 1;
				  interOpThreads: 1;
				  createIn: aRuntime ].
	address := aRuntime addressFrom: [ :out | aRuntime call: 'CreateSessionOptions' with: { out } ].
	[ self setAllAt: address in: aRuntime ] ifCurtailed: [ aRuntime call: 'ReleaseSessionOptions' with: { address } ].
	^ address
]

{ #category : 'private' }
ORTSessionOptions >> executionMode [
	"More than one thread between operators is of use only in the parallel mode."

	| isParallel |
	isParallel := interOpThreads isNotNil and: [ interOpThreads > 1 ].
	^ ORTApiDeclarations
		  valueOf: (isParallel
				   ifTrue: [ 'ORT_PARALLEL' ]
				   ifFalse: [ 'ORT_SEQUENTIAL' ])
		  in: 'ExecutionMode'
]

{ #category : 'accessing' }
ORTSessionOptions >> interOpThreads [

	^ interOpThreads
]

{ #category : 'accessing' }
ORTSessionOptions >> interOpThreads: aNumber [
	"How many operators run at the same time. With more than one, the model runs in the parallel mode of ONNX Runtime."

	self checkThreads: aNumber.
	interOpThreads := aNumber
]

{ #category : 'accessing' }
ORTSessionOptions >> intraOpThreads [

	^ intraOpThreads
]

{ #category : 'accessing' }
ORTSessionOptions >> intraOpThreads: aNumber [
	"How many threads share the work of one operator. 0 leaves the choice to ONNX Runtime."

	self checkThreads: aNumber.
	intraOpThreads := aNumber
]

{ #category : 'testing' }
ORTSessionOptions >> isSingleThreadAsked [
	"The environment can ask it for every session, whatever its options say."

	^ (OSEnvironment current at: 'ONNXRUNTIME_SINGLE_THREAD' ifAbsent: [ '0' ]) = '1'
]

{ #category : 'private' }
ORTSessionOptions >> levelCode [

	^ optimizationLevel ifNotNil: [ ORTApiDeclarations valueOf: (self levels at: optimizationLevel) in: 'GraphOptimizationLevel' ]
]

{ #category : 'private' }
ORTSessionOptions >> levels [

	^ {
		  (#none -> 'ORT_DISABLE_ALL').
		  (#basic -> 'ORT_ENABLE_BASIC').
		  (#extended -> 'ORT_ENABLE_EXTENDED').
		  (#layout -> 'ORT_ENABLE_LAYOUT').
		  (#all -> 'ORT_ENABLE_ALL') } asDictionary
]

{ #category : 'accessing' }
ORTSessionOptions >> optimizationLevel [

	^ optimizationLevel
]

{ #category : 'accessing' }
ORTSessionOptions >> optimizationLevel: aSymbol [
	"One of #none, #basic, #extended, #layout and #all."

	(self levels includesKey: aSymbol) ifFalse: [
			ORTError signal: ('There is no optimization level {1}. The levels are: {2}.' format: {
						 aSymbol printString.
						 (', ' join: #( none basic extended layout all )) }) ].
	optimizationLevel := aSymbol
]

{ #category : 'private' }
ORTSessionOptions >> set: aFunction to: aNumber at: anAddress in: aRuntime [

	aNumber ifNil: [ ^ self ].
	aRuntime call: aFunction with: {
			anAddress.
			aNumber }
]

{ #category : 'private' }
ORTSessionOptions >> setAllAt: anAddress in: aRuntime [

	self
		set: 'SetIntraOpNumThreads'
		to: intraOpThreads
		at: anAddress
		in: aRuntime;
		set: 'SetInterOpNumThreads'
		to: interOpThreads
		at: anAddress
		in: aRuntime;
		set: 'SetSessionExecutionMode'
		to: self executionMode
		at: anAddress
		in: aRuntime;
		set: 'SetSessionGraphOptimizationLevel'
		to: self levelCode
		at: anAddress
		in: aRuntime
]
