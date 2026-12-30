"
I am signaled to whoever waits for an ORTRun or an ORTOpening that was cancelled. After a run, the session is as before, and can run again. After an opening, there is no session, and nothing to close.

Example:

	run := session evaluateAsync: { 'x' -> #( 1 2 ) }.
	run cancel.
	[ run wait ]
		on: ORTRunCancelledError
		do: [ :error | error hasStarted ]

Instance variables:
- hasStarted: whether ONNX Runtime had begun the work
- runtimeError: the ORTStatusError with which ONNX Runtime gave up the work, or nil when it had nothing left to give up
"
Class {
	#name : 'ORTRunCancelledError',
	#superclass : 'ORTError',
	#instVars : [
		'hasStarted',
		'runtimeError'
	],
	#category : 'ONNXRuntime-Errors',
	#package : 'ONNXRuntime',
	#tag : 'Errors'
}

{ #category : 'initialization' }
ORTRunCancelledError >> description: aString hasStarted: aBoolean runtimeError: anError reason: anotherString [
	"The first string names the work, and the last one says why it was cancelled. That one can be empty."

	hasStarted := aBoolean.
	runtimeError := anError.
	self messageText: (String streamContents: [ :stream |
				 stream << 'The ' << aString << ' was cancelled '.
				 stream nextPutAll: (hasStarted
						  ifFalse: [ 'before it started' ]
						  ifTrue: [ runtimeError ifNil: [ 'after ONNX Runtime had done its work' ] ifNotNil: [ 'while ONNX Runtime was working' ] ]).
				 anotherString ifNotEmpty: [ stream << ': ' << anotherString ].
				 stream nextPut: $. ])
]

{ #category : 'testing' }
ORTRunCancelledError >> hasStarted [
	"Whether ONNX Runtime had begun the work."

	^ hasStarted
]

{ #category : 'accessing' }
ORTRunCancelledError >> runtimeError [
	"The error of ONNX Runtime when it gave up the work. Nil when the run did not start, or when it had done everything."

	^ runtimeError
]
